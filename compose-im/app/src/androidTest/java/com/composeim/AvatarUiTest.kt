package com.composeim

import android.content.ContentValues
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.provider.MediaStore
import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.*
import androidx.exifinterface.media.ExifInterface
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import com.composeim.media.oriented
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class AvatarUiTest : NativeUiFixture() {
    private fun choose(filename: String, uri: android.net.Uri, label: String = "更换头像") {
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val unique = android.os.ParcelFileDescriptor.AutoCloseInputStream(automation.executeShellCommand(
            "content query --uri content://media/external/images/media --projection _id"
        )).bufferedReader().use { it.readLines().singleOrNull() == "Row: 0 _id=${uri.lastPathSegment}" }
        tap(label)
        fun find(node: AccessibilityNodeInfo): Boolean {
            if (node.packageName?.endsWith(".documentsui") == true && node.contentDescription == "List view") {
                node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                return false
            }
            if (node.packageName?.endsWith(".documentsui") == true &&
                listOf(node.text, node.contentDescription).any { it?.contains(filename) == true }) {
                val rect = android.graphics.Rect()
                node.getBoundsInScreen(rect)
                if (rect.isEmpty) return false
                val screen = android.graphics.Rect()
                automation.rootInActiveWindow.getBoundsInScreen(screen)
                android.os.ParcelFileDescriptor.AutoCloseInputStream(automation.executeShellCommand(
                    "input tap ${screen.centerX()} ${rect.centerY()}"
                )).use { it.readBytes() }
                return true
            }
            if (unique && node.packageName?.endsWith(".photopicker") == true &&
                node.contentDescription?.startsWith("Photo taken") == true) {
                var item: AccessibilityNodeInfo? = node
                while (item != null) {
                    if (item.isClickable) return item.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                    item = item.parent
                }
            }
            return (0 until node.childCount).any { node.getChild(it)?.let(::find) == true }
        }
        val app = InstrumentationRegistry.getInstrumentation().targetContext.packageName
        var chosen = false
        rule.waitUntil(15000) {
            val root = automation.rootInActiveWindow ?: return@waitUntil false
            if (root.packageName == app) return@waitUntil chosen
            automation.waitForIdle(350, 5000)
            if (automation.rootInActiveWindow?.let(::find) == true) chosen = true
            false
        }
        waitFor(hasTestTag("avatar-crop"))
    }

    @Test fun orientationAndZoom() {
        val source = Bitmap.createBitmap(3, 2, Bitmap.Config.ARGB_8888)
        for (i in 0..5) source.setPixel(i % 3, i / 3, Color.rgb(i, 0, 0))
        val corners = listOf("0253", "2035", "5302", "3520", "0352", "3025", "5203", "2530")
        corners.forEachIndexed { index, expected ->
            val image = source.oriented(index + 1)
            val w = image.width - 1
            val h = image.height - 1
            val actual = listOf(image.getPixel(0, 0), image.getPixel(w, 0), image.getPixel(w, h),
                image.getPixel(0, h)).joinToString("") { Color.red(it).toString() }
            check(expected == actual) { "EXIF ${index + 1} produced $actual" }
        }
        val image = Bitmap.createBitmap(640, 480, Bitmap.Config.ARGB_8888)
        check(AvatarCrop().rect(image) == android.graphics.Rect(80, 0, 560, 480))
        check(AvatarCrop(4f, 1f, 1f).rect(image) == android.graphics.Rect(520, 360, 640, 480))
    }

    @Test fun photo() = fixture { context, name, account, peer ->
        val login = "user_$name"
        val password = UUID.randomUUID().toString()
        val id = runBlocking { account.signIn(login, password, Registration("id$name", "头像测试")) }
        val other = runBlocking { peer.signIn(login, password) }
        val model = NativeModel(context, account)
        val resolver = context.contentResolver
        val filename = "avatar-$name.jpg"
        val destination = if (android.os.Build.VERSION.SDK_INT <= 31) MediaStore.Downloads.EXTERNAL_CONTENT_URI
            else MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        val uri = checkNotNull(resolver.insert(destination, ContentValues().apply {
            if (android.os.Build.VERSION.SDK_INT <= 31) put(MediaStore.MediaColumns.RELATIVE_PATH, "Download/")
            put(MediaStore.MediaColumns.DISPLAY_NAME, filename)
            put(MediaStore.MediaColumns.MIME_TYPE, "image/jpeg")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }))
        try {
            val bitmap = Bitmap.createBitmap(800, 400, Bitmap.Config.ARGB_8888)
            bitmap.eraseColor(Color.BLUE)
            Canvas(bitmap).drawRect(0f, 0f, 400f, 400f, Paint().apply { color = Color.RED })
            resolver.openOutputStream(uri)!!.use { check(bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it)) }
            resolver.openFileDescriptor(uri, "rw")!!.use {
                ExifInterface(it.fileDescriptor).apply {
                    setAttribute(ExifInterface.TAG_ORIENTATION, "6")
                    saveAttributes()
                }
            }
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            val source = runBlocking { selectedAvatar(context, uri) }
            check(source.width == 400 && source.height == 800)
            rule.setContent { NativeApp(model) }
            tap("我的")
            rule.waitUntil(20000) { model.ui.value.profile != null && model.ui.value.online }
            choose(filename, uri)
            tap("取消")
            check(runBlocking { account.profiles(id).own().avatar } == null)
            choose(filename, uri)
            rule.onNodeWithTag("avatar-crop").performTouchInput { swipeUp() }
            tap("使用头像")
            rule.waitUntil(15000) { rule.onAllNodesWithTag("own-avatar", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
            fun center() = rule.onNodeWithTag("own-avatar", useUnmergedTree = true).captureToImage().toPixelMap().let { it[it.width / 2, it.height / 2] }
            check(center().blue > .9f)
            val api = peer.profiles(other)
            runBlocking {
                val current = api.own()
                check(current.avatar != null && current.avatar == model.ui.value.profile?.avatar)
                val view = api.contacts(listOf(id.user))[id.user] as ProfileResult.Visible
                val bytes = checkNotNull(peer.resources(other).avatar(view))
                val decoded = avatarBitmap(128) { bytes.inputStream() }
                check(Color.blue(decoded.getPixel(64, 12)) > 220)
                val red = peer.resources(other).uploadAvatar(AvatarCrop(y = 0f).jpeg(source))
                check(api.update(ProfileChange(id.user, current.revision, avatar = AvatarChange.Set(red))) is ProfileOutcome.Updated)
            }
            tap("联系人")
            waitFor(hasText("添加好友"))
            tap("我的")
            val remote = runBlocking { api.own().avatar }
            rule.waitUntil(20000) { model.ui.value.profile?.avatar == remote }
            rule.waitUntil(15000) { rule.onAllNodesWithTag("own-avatar", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
            check(center().red > .9f)
            choose(filename, uri)
            rule.onNodeWithTag("avatar-crop").performTouchInput { swipeUp() }
            val newer = runBlocking {
                check(api.update(ProfileChange(id.user, api.own().revision, "另一台设备")) is ProfileOutcome.Updated)
                api.own()
            }
            tap("使用头像")
            waitFor(hasText("另一台设备"))
            rule.waitUntil(15000) { !model.ui.value.savingPhoto }
            check(runBlocking { api.own() } == newer && newer.avatar == remote)
            tap("移除头像")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.profile?.let { it.avatar == null } == true }
            rule.onNodeWithTag("own-avatar", useUnmergedTree = true).assertDoesNotExist()
            check(runBlocking { api.own().avatar } == null)
            val (friend, room) = runBlocking {
                peer.signOut()
                val member = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群成员"))
                val first = account.contacts(id)
                val second = peer.contacts(member)
                first.change(first.prepare(first.state(member.user), ContactAction.REQUEST))
                second.change(second.prepare(second.state(id.user), ContactAction.ACCEPT))
                member to account.groups(id).create(GroupCreation(id.user, "群头像", listOf(member.user)))
            }
            rule.waitUntil(20000) { model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            waitFor(hasContentDescription("群成员"))
            rule.onNodeWithContentDescription("群成员").performClick()
            choose(filename, uri, "更换群头像")
            rule.onNodeWithTag("avatar-crop").performTouchInput { swipeDown() }
            tap("使用头像")
            waitFor(hasText("移除"))
            runBlocking {
                val view = peer.groupAvatars(friend).view(room)
                val bytes = checkNotNull(peer.resources(friend).groupAvatar(view))
                val decoded = avatarBitmap(128) { bytes.inputStream() }
                check(Color.red(decoded.getPixel(64, 110)) > 220)
            }
            tap("移除")
            tap("确认")
            rule.waitUntil(20000) { model.ui.value.avatarVersion >= 2 }
            check(runBlocking { peer.groupAvatars(friend).view(room).media } == null)
        } finally {
            resolver.delete(uri, null, null)
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
