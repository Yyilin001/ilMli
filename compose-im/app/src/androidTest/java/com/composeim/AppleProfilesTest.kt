package com.composeim

import android.graphics.Bitmap
import android.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class AppleProfilesTest : NativeUiFixture() {
    @Test fun liveProfileExchange() = fixture { context, _, account, _ ->
        val args = InstrumentationRegistry.getArguments()
        val nonce = checkNotNull(args.getString("applePeer"))
        require(nonce.matches(Regex("[a-f0-9]{16}")))
        val room = UUID.fromString(args.getString("swiftRoom"))
        val sender = UUID.fromString(args.getString("swiftUser"))
        val actor = runBlocking { account.signIn("android$nonce", "isolated-e2e-password") }
        val model = NativeModel(context, account)
        val profiles = account.profiles(actor)
        try {
            rule.setContent { NativeApp(model) }
            waitFor(hasText("swift"))
            rule.waitUntil(15000) { model.ui.value.online && model.ui.value.rooms.singleOrNull()?.details?.target == sender }
            val handle = checkNotNull(runBlocking { profiles.own().handle })
            check(handle == "android$nonce")
            val outgoing = context.filesDir.resolve("$nonce-card.png")
            val incoming = context.filesDir.resolve("$nonce-apple.png")
            val temp = context.filesDir.resolve("$nonce-card.tmp")
            temp.outputStream().use { check(qrBitmap(contactLink(handle)).compress(Bitmap.CompressFormat.PNG, 100, it)) }
            check(temp.renameTo(outgoing))
            rule.waitUntil(20000) { incoming.isFile }
            val png = checkNotNull(android.graphics.BitmapFactory.decodeFile(incoming.absolutePath))
            val decoded = try { readQr(png) } finally { png.recycle() }
            val appleHandle = checkNotNull(contactHandle(checkNotNull(decoded)))
            check(appleHandle == "swift$nonce")
            check(runBlocking { profiles.resolve(appleHandle).current?.id == sender })
            check(incoming.delete() && outgoing.delete())
            val portrait = rule.onNodeWithTag("direct-avatar-$room", useUnmergedTree = true)
            fun red(): Boolean {
                val pixels = portrait.captureToImage().toPixelMap()
                val color = pixels[pixels.width / 2, pixels.height / 2]
                return color.red > .90f && color.blue < .10f && color.green < .10f
            }
            check(!red())
            val original = model.ui.value.rooms.single().entry.room
            runBlocking {
                val image = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
                val blue = account.resources(actor).uploadAvatar(AvatarCrop().jpeg(image))
                check(profiles.update(ProfileChange(actor.user, profiles.own().revision, "blue-$nonce",
                    AvatarChange.Set(blue))) is ProfileOutcome.Updated)
            }
            waitFor(hasText("red-$nonce"))
            rule.waitUntil(15000) { red() }
            rule.onNodeWithText("swift").assertDoesNotExist()
            runBlocking {
                check(profiles.update(ProfileChange(actor.user, profiles.own().revision, "clear-$nonce",
                    AvatarChange.Remove)) is ProfileOutcome.Updated)
            }
            waitFor(hasText("done-$nonce"))
            rule.waitUntil(15000) { !red() }
            rule.onNodeWithText("red-$nonce").assertDoesNotExist()
            check(model.ui.value.rooms.single().entry.room == original && model.ui.value.selected == null)
            runBlocking {
                val result = profiles.directConversations(mapOf(sender to room)).getValue(sender)
                check(result is ProfileResult.Visible && result.name == "done-$nonce" && result.profile?.avatar == null)
            }
            rule.runOnUiThread { model.createGroup("资料互通群", listOf(sender)) }
            waitFor(hasText("member-$nonce"))
            val group = checkNotNull(model.ui.value.selected)
            check(group != original)
            val message = model.ui.value.messages.single { it.text == "member-$nonce" }
            check(message.sender == sender)
            waitFor(hasText("done-$nonce"))
            val names = account.nicknames(actor)
            runBlocking { names.update(NicknameChange(names.read(group), "安卓组员")) }
            waitFor(hasText("苹果组员"))
            rule.onNodeWithText("done-$nonce").assertDoesNotExist()
            check(model.ui.value.messages.single { it.id == message.id } == message)
            runBlocking {
                check((profiles.directConversations(mapOf(sender to room))[sender] as ProfileResult.Visible).name == "done-$nonce")
                check((profiles.contacts(listOf(sender))[sender] as ProfileResult.Visible).name == "done-$nonce")
                names.update(NicknameChange(names.read(group), ""))
            }
            waitFor(hasText("done-$nonce"))
            rule.onNodeWithText("苹果组员").assertDoesNotExist()
            check(model.ui.value.messages.single { it.id == message.id } == message)
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
