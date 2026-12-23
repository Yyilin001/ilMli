package com.composeim

import android.graphics.Bitmap
import android.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import com.composeim.protocol.InvalidFrame
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import org.junit.Test

class DirectProfileTest : GatewayUiFixture() {
    @Test fun directIdentity() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "查看人")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "初始名称")) }
        val profiles = peer.profiles(other)
        val aliases = account.aliases(viewer)
        val room = runBlocking {
            val first = account.contacts(viewer)
            val second = peer.contacts(other)
            first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(viewer.user), ContactAction.ACCEPT))
            val bitmap = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
            val media = peer.resources(other).uploadAvatar(AvatarCrop().jpeg(bitmap))
            check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Set(media))) is ProfileOutcome.Updated)
            val direct = first.openDirectRoom(ContactCommand(viewer.user, other.user, null, 0))
            aliases.update(AliasChange(aliases.read(other.user), "私聊备注"))
            val outbox = MessageOutbox(context, other)
            peer.withRealtime { check(outbox.deliver(it, outbox.enqueue(direct, "核对头像")) is Delivery.Sent) }
            direct
        }
        val api = account.profiles(viewer)
        runBlocking {
            val result = api.directConversations(mapOf(other.user to room)).getValue(other.user)
            check(result is ProfileResult.Visible && result.name == "私聊备注" && result.profile?.avatar != null)
            val mismatch = runCatching { api.directConversations(mapOf(other.user to UUID.randomUUID())) }
            check(mismatch.exceptionOrNull() is InvalidFrame)
        }
        val current = androidx.compose.runtime.mutableStateOf(NativeModel(context, account))
        val model = current.value
        try {
            rule.setContent { androidx.compose.runtime.key(current.value) { NativeApp(current.value) } }
            waitFor(hasText("私聊备注"))
            fun blue(tag: String = "direct-avatar-$room"): Boolean {
                val image = rule.onNodeWithTag(tag, useUnmergedTree = true).captureToImage().toPixelMap()
                val color = image[image.width / 2, image.height / 2]
                return color.blue > .9f && color.red < .1f
            }
            rule.waitUntil(15000) { blue() }
            tap("私聊备注")
            waitFor(hasTestTag("message"))
            waitFor(hasText("私聊备注"))
            waitFor(hasText("核对头像"))
            val tag = "message-avatar-${model.ui.value.messages.single().id}"
            rule.waitUntil(15000) { blue(tag) }
            rule.onNodeWithTag(tag).performClick()
            val sheet = hasAnyAncestor(hasTestTag("message-profile"))
            waitFor(hasText("私聊备注") and sheet)
            waitFor(hasText("初始名称") and sheet)
            waitFor(hasText("@to$name") and sheet)
            tap("关闭")
            rule.waitUntil(10000) { rule.onAllNodesWithTag("message-profile").fetchSemanticsNodes().isEmpty() }
            runBlocking {
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, "更新名称", AvatarChange.Remove)) is ProfileOutcome.Updated)
                aliases.update(AliasChange(aliases.read(other.user), ""))
            }
            waitFor(hasText("更新名称"))
            runBlocking {
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, "仅对方改名")) is ProfileOutcome.Updated)
            }
            waitFor(hasText("仅对方改名"))
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("仅对方改名"))
            check(!blue())
            runBlocking {
                val bitmap = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
                val media = peer.resources(other).uploadAvatar(AvatarCrop().jpeg(bitmap))
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Set(media))) is ProfileOutcome.Updated)
            }
            rule.waitUntil(15000) { blue() }
            runBlocking {
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Remove)) is ProfileOutcome.Updated)
            }
            rule.waitUntil(15000) { !blue() }
            waitFor(hasText("仅对方改名"))
            runBlocking { aliases.update(AliasChange(aliases.read(other.user), "新备注")) }
            waitFor(hasText("新备注"))
            blockGateway = true
            checkNotNull(gateway.get()).close()
            rule.waitUntil(10000) { !model.ui.value.online }
            rule.onNodeWithText("新备注").assertDoesNotExist()
            blockGateway = false
            waitFor(hasText("新备注"))
            check(!blue())
            runBlocking { model.viewModelScope.coroutineContext.job.cancelAndJoin() }
            val restored = rule.runOnUiThread { NativeModel(context, account).also { current.value = it } }
            rule.waitUntil(20000) { restored.ui.value.online }
            waitFor(hasText("新备注"))
            check(!blue())
            rule.onNodeWithContentDescription("搜索").performClick()
            waitFor(hasTestTag("query"))
            rule.onNodeWithTag("query").performTextInput("新备")
            val match = hasTestTag("search-room-$room") and hasText("新备注")
            waitFor(match)
            rule.onNodeWithTag("query").performTextReplacement("对方改名")
            waitFor(match)
            rule.onNodeWithTag("query").performTextReplacement("新备")
            runBlocking { aliases.update(AliasChange(aliases.read(other.user), "再次修改")) }
            rule.waitUntil(15000) { rule.onAllNodes(hasTestTag("search-room-$room")).fetchSemanticsNodes().isEmpty() }
            rule.onNodeWithTag("query").performTextReplacement("再次")
            waitFor(hasTestTag("search-room-$room") and hasText("再次修改"))
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("再次修改"))
            tap("再次修改")
            waitFor(hasTestTag("message"))
            runBlocking {
                val contacts = peer.contacts(other)
                contacts.change(contacts.prepare(contacts.state(viewer.user), ContactAction.BLOCK))
            }
            rule.onNodeWithTag("message").performTextInput("检查发送限制")
            rule.onNodeWithContentDescription("发送").performClick()
            val restrictedNotice = hasContentDescription("系统提示，当前无法向此会话发送消息")
            waitFor(restrictedNotice)
            rule.onNode(restrictedNotice).assertHasNoClickAction()
            // A viewer-only timeline entry and a capability change are separate sync records.
            waitFor(hasTestTag("message") and isNotEnabled())
            rule.onNodeWithTag("message").assertIsNotEnabled()
            for (label in listOf("发送", "发送附件", "录制语音", "表情包")) {
                rule.onNodeWithContentDescription(label).assertIsNotEnabled()
            }
            rule.onNodeWithContentDescription("返回").performClick()
            rule.waitUntil(10000) { restored.ui.value.selected == null }
            // Blocking also invalidates the peer profile. Reopen by room identity, independent of the display name.
            waitFor(hasTestTag("conversation-$room"))
            rule.onNodeWithTag("conversation-$room").performClick()
            waitFor(restrictedNotice)
            rule.onNodeWithContentDescription("返回").performClick()
            rule.waitUntil(10000) { restored.ui.value.selected == null }
            runBlocking {
                val contacts = account.contacts(viewer)
                contacts.change(contacts.prepare(contacts.state(other.user), ContactAction.BLOCK))
            }
            rule.waitUntil(20000) {
                restored.ui.value.rooms.none { it.entry.room == room && it.details.target == other.user }
            }
            rule.onNodeWithText("新备注").assertDoesNotExist()
            rule.onNodeWithText("再次修改").assertDoesNotExist()
            rule.onNodeWithText("仅对方改名").assertDoesNotExist()
            runBlocking { account.signOut() }
            waitFor(hasText("欢迎回来"))
            runBlocking { account.signIn("next_$name", UUID.randomUUID().toString(), Registration("new$name", "另一个账号")) }
            waitFor(hasText("暂无会话"))
            check(restored.ui.value.id?.user != viewer.user)
            rule.onNodeWithText("新备注").assertDoesNotExist()
        } finally {
            current.value.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
