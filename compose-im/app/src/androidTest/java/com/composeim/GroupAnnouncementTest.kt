package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import android.view.KeyEvent
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class GroupAnnouncementTest : GatewayUiFixture() {
    @Test fun draftSurvivesRefreshButNotRevocation() = fixture { context, name, account, peer ->
        val member = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "成员")) }
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主")) }
        val room = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "公告权限", listOf(member.user))) }
        fun policy() = runBlocking { peer.withRealtime { it.groupPolicy(room) } }
        val base = policy().permissions.getValue(MemberRole.MEMBER)
        val grant = base + GroupPermission.MANAGE_ANNOUNCEMENTS
        val model = NativeModel(context, account)
        fun change(values: Set<GroupPermission>) {
            val edit = GroupEdit.Policy(MemberRole.MEMBER, values, policy().revision)
            runBlocking { check(peer.groupAdmin(owner).apply(GroupCommand(room, edit)) is GroupResult.Saved) }
            val updated = policy()
            rule.waitUntil(20000) {
                val ui = model.ui.value
                ui.board.policyRevision == updated.revision && ui.policy?.revision == updated.revision &&
                    ui.memberPanel == MemberPanel.READY
            }
            rule.waitForIdle()
        }
        try {
            withMainActivity(context, model) { scenario ->
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                waitFor(hasTestTag("group-members"))
                change(grant)
                fun edit() {
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText("编辑公告"))
                    tap("编辑公告")
                    waitFor(hasTestTag("edit-value"))
                }
                val draft = "待审核的会议通知"
                edit()
                rule.onNodeWithTag("edit-value").performTextReplacement(draft)
                tap("保存")
                waitFor(hasText("发布公告"))
                change(grant + GroupPermission.PIN_MESSAGES)
                rule.onNodeWithText("确认").assertDoesNotExist()
                rule.onNodeWithTag("edit-value").assertTextContains(draft)
                blockGateway = true
                checkNotNull(gateway.get()).close()
                waitFor(hasText("连接恢复后将自动加载群成员"))
                rule.onNodeWithTag("edit-value").assertDoesNotExist()
                scenario.recreate()
                blockGateway = false
                waitFor(hasTestTag("edit-value"))
                rule.onNodeWithTag("edit-value").assertTextContains(draft)
                tap("保存")
                waitFor(hasText("发布公告"))
                change(base)
                rule.onNodeWithText("确认").assertDoesNotExist()
                rule.onNodeWithText("编辑公告").assertDoesNotExist()
                change(grant)
                rule.onNodeWithTag("edit-value").assertDoesNotExist()
                edit()
                rule.onNodeWithTag("edit-value").assertTextContains("")
                check(model.ui.value.board.body.isEmpty())
                runBlocking {
                    check(account.groupAdmin(member).pending().isEmpty())
                    val history = RoomHistory(context, owner)
                    peer.withRealtime { history.synchronize(it, room) }
                    check(history.board(room).body.isEmpty())
                }
            }
        } finally {
            blockGateway = false
            runBlocking { account.signOut() }
        }
    }

    @Test fun draftReviewConflictAndClear() = fixture { context, name, account, peer ->
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.uiAutomation
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        try {
            val member = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "成员")) }
            val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "项目讨论", listOf(member.user))) }
            val history = RoomHistory(context, member)
            fun read() = runBlocking {
                peer.withRealtime { history.synchronize(it, room) }
                history.board(room)
            }
            val model = NativeModel(context, account)
            withMainActivity(context, model) { scenario ->
                fun edit() {
                    waitFor(hasTestTag("group-members"))
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText("编辑公告"))
                    tap("编辑公告")
                    waitFor(hasTestTag("edit-value"))
                }
                fun field() = rule.onNodeWithTag("edit-value")
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                edit()
                val full = "群".repeat(1364) + "📢"
                field().performTextReplacement(full + "a")
                rule.onNodeWithText("4097 / 4096 字节").assertExists()
                rule.onNodeWithText("保存").assertIsNotEnabled()
                field().performTextReplacement(full)
                tap("保存")
                rule.onNodeWithText(full, substring = true).assertExists()
                tap("取消")
                field().assertTextContains(full)
                val draft = "周五下午两点开会，记得带上演示设备。"
                field().performTextReplacement(draft)
                scenario.recreate()
                waitFor(hasTestTag("edit-value"))
                field().assertTextContains(draft)
                tap("保存")
                check(automation.setRotation(UiAutomation.ROTATION_FREEZE_90))
                rule.waitUntil(15000) { context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE }
                waitFor(hasText("发布公告"))
                instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                waitFor(hasTestTag("edit-value"))
                field().assertTextContains(draft)
                check(automation.setRotation(UiAutomation.ROTATION_FREEZE_0))
                rule.waitUntil(15000) { context.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT }
                waitFor(hasTestTag("edit-value"))
                tap("保存")
                waitFor(hasText("发布公告"))
                val update = GroupCommand(room, GroupEdit.Announcement("会议改到下周一", 0))
                runBlocking { check(account.groupAdmin(owner).apply(update) is GroupResult.Saved) }
                waitFor(hasText("放弃草稿并刷新"))
                rule.onNodeWithText("确认").assertDoesNotExist()
                field().assertTextContains(draft)
                automation.waitForIdle(500, 5000)
                verifyDialogCapture(scenario, "group-announcement-conflict")
                tap("放弃草稿并刷新")
                field().assertTextContains("会议改到下周一")
                field().performTextReplacement("  ")
                rule.onNodeWithText("保存").assertIsNotEnabled()
                field().performTextReplacement("  $draft  ")
                tap("保存")
                tap("确认")
                rule.waitUntil(20000) { model.ui.value.board.body == draft && model.ui.value.pendingGroup == null }
                val published = read()
                check(published.body == draft)
                edit()
                tap("清除群公告")
                waitFor(hasText("清空公告"))
                tap("取消")
                field().assertTextContains(draft)
                check(read() == published)
                tap("清除群公告")
                tap("确认")
                rule.waitUntil(20000) { model.ui.value.board.body.isEmpty() && model.ui.value.pendingGroup == null }
                val cleared = read()
                check(cleared.body.isEmpty() && cleared.revision > published.revision)
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            runBlocking { account.signOut() }
        }
    }
}
