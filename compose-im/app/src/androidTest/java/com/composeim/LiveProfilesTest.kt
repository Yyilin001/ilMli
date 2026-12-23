package com.composeim

import android.graphics.Bitmap
import android.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class LiveProfilesTest : GatewayUiFixture() {
    @Test fun independentContactAndGroupChanges() = fixture { context, name, account, peer ->
        val viewer = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "查看人")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "原联系人")) }
        val room = runBlocking {
            val first = account.contacts(viewer)
            val second = peer.contacts(other)
            first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(viewer.user), ContactAction.ACCEPT))
            val group = account.groups(viewer).create(GroupCreation(viewer.user, "实时名称群", listOf(other.user)))
            val outbox = MessageOutbox(context, other)
            peer.withRealtime { check(outbox.deliver(it, outbox.enqueue(group, "保留同一条群消息")) is Delivery.Sent) }
            group
        }
        fun rename(newName: String) = runBlocking {
            val profiles = peer.profiles(other)
            check(profiles.update(ProfileChange(other.user, profiles.own().revision, newName)) is ProfileOutcome.Updated)
        }
        fun nickname(value: String) = runBlocking {
            val nicknames = peer.nicknames(other)
            nicknames.update(NicknameChange(nicknames.read(room), value))
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            tap("联系人")
            waitFor(hasText("原联系人"))
            val profiles = peer.profiles(other)
            fun blue(tag: String = "contact-avatar-${other.user}"): Boolean {
                val pixels = rule.onNodeWithTag(tag, useUnmergedTree = true).captureToImage().toPixelMap()
                val color = pixels[pixels.width / 2, pixels.height / 2]
                return color.blue > .90f && color.red < .1f
            }
            fun setBlueAvatar() = runBlocking {
                val image = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
                val avatar = peer.resources(other).uploadAvatar(AvatarCrop().jpeg(image))
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Set(avatar))) is ProfileOutcome.Updated)
            }
            setBlueAvatar()
            rule.waitUntil(15000) { blue() }
            runBlocking {
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Remove)) is ProfileOutcome.Updated)
            }
            rule.waitUntil(15000) { !blue() }
            rule.waitUntil(15000) { model.ui.value.people.single().display?.profile?.let { it.avatar == null } == true }
            rename("改名联系人")
            waitFor(hasText("改名联系人"))
            rule.onNodeWithText("原联系人").assertDoesNotExist()
            enter("contact-search", "改名联系人")
            waitFor(hasText("改名联系人") and !hasTestTag("contact-search"))
            rule.onNodeWithContentDescription("清除搜索").performClick()
            tap("消息")
            tap("实时名称群")
            waitFor(hasText("保留同一条群消息"))
            waitFor(hasText("改名联系人"))
            val message = model.ui.value.messages.single().id
            setBlueAvatar()
            val avatar = "message-avatar-$message"
            rule.waitUntil(15000) { blue(avatar) }
            rule.onNodeWithTag(avatar).assertHasClickAction().performClick()
            val sheet = hasAnyAncestor(hasTestTag("message-profile"))
            waitFor(hasText("@to$name") and sheet)
            nickname("一号组员")
            waitFor(hasText("一号组员") and sheet)
            rename("群外新名称")
            waitFor(hasText("群外新名称") and sheet)
            tap("关闭")
            rule.waitUntil(10000) { rule.onAllNodesWithTag("message-profile").fetchSemanticsNodes().isEmpty() }
            waitFor(hasText("一号组员"))
            nickname("二号组员")
            waitFor(hasText("二号组员"))
            rule.onNodeWithText("一号组员").assertDoesNotExist()
            rule.onNodeWithText("群外新名称").assertDoesNotExist()
            rule.onNodeWithContentDescription("群成员").performClick()
            waitFor(hasTestTag("group-members"))
            val panel = hasAnyAncestor(hasTestTag("group-members"))
            rule.onNodeWithTag("group-members").performScrollToNode(hasText("转让群主"))
            waitFor(hasText("二号组员") and panel)
            nickname("三号组员")
            waitFor(hasText("三号组员") and panel)
            tap("关闭")
            waitFor(hasText("三号组员"))
            rule.onNodeWithContentDescription("查找聊天记录").performClick()
            rule.onNodeWithTag("query").performTextInput("同一条")
            waitFor(hasTestTag("sender-menu-$message"))
            rule.onNodeWithTag("sender-menu-$message").performClick()
            tap("只看此成员的消息")
            waitFor(hasText("已按成员筛选 · 三号组员"))
            nickname("四号组员")
            waitFor(hasText("已按成员筛选 · 四号组员"))
            rule.onNodeWithText("已按成员筛选 · 三号组员").assertDoesNotExist()
            nickname("")
            waitFor(hasText("已按成员筛选 · 群外新名称"))
            rule.onNodeWithTag("query").assertTextContains("同一条")
            rule.onNode(hasContentDescription("返回") and hasAnyAncestor(isDialog())).performClick()
            waitFor(hasText("群外新名称"))
            check(model.ui.value.messages.single().id == message)
            rule.onNodeWithText("群外新名称").performClick()
            waitFor(hasText("@to$name") and sheet)
            tap("关闭")
            rule.waitUntil(10000) { rule.onAllNodesWithTag("message-profile").fetchSemanticsNodes().isEmpty() }
            runBlocking {
                check(profiles.update(ProfileChange(other.user, profiles.own().revision, avatar = AvatarChange.Remove)) is ProfileOutcome.Updated)
            }
            rule.waitUntil(15000) { !blue(avatar) }
            rule.onNodeWithTag("message").performTextInput("我发的消息")
            rule.onNodeWithContentDescription("发送").performClick()
            rule.waitUntil(15000) { model.ui.value.messages.size == 2 }
            val mine = model.ui.value.messages.single { it.sender == viewer.user }
            rule.onNodeWithTag("message-avatar-${mine.id}").performClick()
            waitFor(hasText("@id$name") and sheet)
            tap("关闭")
            rule.waitUntil(10000) { rule.onAllNodesWithTag("message-profile").fetchSemanticsNodes().isEmpty() }
            rule.onNodeWithContentDescription("返回").performClick()
            tap("联系人")
            waitFor(hasText("群外新名称"))
            rule.onNodeWithText("三号组员").assertDoesNotExist()
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
