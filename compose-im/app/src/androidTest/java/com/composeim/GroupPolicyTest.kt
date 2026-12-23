package com.composeim

import android.app.UiAutomation
import android.content.res.Configuration
import android.view.KeyEvent
import androidx.test.platform.app.InstrumentationRegistry
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.*
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class GroupPolicyTest : GatewayUiFixture() {
    @Test fun batchGrantsAndRevocation() = fixture { context, name, account, peer ->
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        val member = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "普通成员")) }
        val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "批量授权", listOf(member.user))) }
        fun read() = runBlocking { peer.withRealtime { it.groupPolicy(room) } }
        val initial = read()
        val base = initial.permissions.getValue(MemberRole.MEMBER)
        val extra = setOf(GroupPermission.MUTE_MEMBERS, GroupPermission.REMOVE_MEMBERS)
        check(base.intersect(extra).isEmpty())
        val model = NativeModel(context, account)
        try {
            withMainActivity(context, model) { scenario ->
                fun open(role: String) {
                    waitFor(hasTestTag("group-members"))
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText(role + "权限"))
                    tap(role + "权限")
                    waitFor(hasText("编辑" + role + "权限"))
                    rule.onNodeWithText("保存").assertIsNotEnabled()
                }
                fun toggle(title: String): SemanticsNodeInteraction {
                    val row = hasText(title) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Switch)
                    rule.onNodeWithTag("role-permissions").performScrollToNode(row)
                    return rule.onNode(row).assertHasClickAction().assertIsDisplayed()
                }
                fun committed(previous: GroupPolicy, expected: Set<GroupPermission>): GroupPolicy {
                    rule.waitUntil(20000) {
                        val state = model.ui.value
                        state.pendingGroup == null && state.policy?.revision == previous.revision + 1
                    }
                    val result = read()
                    check(result.revision == previous.revision + 1)
                    check(result.membership == initial.membership)
                    check(result.permissions == initial.permissions + (MemberRole.MEMBER to expected))
                    return result
                }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                open("管理员")
                toggle("发送消息").performClick()
                tap("放弃修改")
                open("成员")
                toggle("移除成员").assertIsOff().performClick()
                toggle("禁言成员").assertIsOff().performClick()
                scenario.recreate()
                waitFor(hasTestTag("role-permissions"))
                toggle("移除成员").assertIsOn()
                toggle("禁言成员").assertIsOn()
                verifyDialogCapture(scenario, "group-permissions")
                tap("保存")
                waitFor(hasText("更新成员权限"))
                tap("取消")
                toggle("禁言成员").assertIsOn()
                check(read() == initial)
                tap("保存")
                tap("确认")
                val granted = committed(initial, base + extra)
                open("成员")
                toggle("移除成员").assertIsOn().performClick()
                toggle("禁言成员").assertIsOn().performClick()
                tap("保存")
                tap("确认")
                val restored = committed(granted, base)
                open("成员")
                toggle("移除成员").assertIsOff()
                toggle("禁言成员").assertIsOff()
                check(base == setOf(GroupPermission.SEND_MESSAGES))
                toggle("发送消息").assertIsOn().performClick()
                scenario.recreate()
                waitFor(hasTestTag("role-permissions"))
                toggle("发送消息").assertIsOff()
                tap("保存")
                waitFor(hasText("允许的操作为 无", substring = true))
                // Another owner operation changes the policy while the confirmation is open.
                val updated = base + GroupPermission.INVITE_MEMBERS
                val change = GroupCommand(room, GroupEdit.Policy(MemberRole.MEMBER, updated, restored.revision))
                runBlocking { check(account.groupAdmin(owner).apply(change) is GroupResult.Saved) }
                val latest = committed(restored, updated)
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithText("更新成员权限").assertDoesNotExist()
                rule.onNodeWithTag("role-permissions").assertDoesNotExist()
                open("成员")
                toggle("邀请成员").assertIsOn().performClick()
                toggle("发送消息").assertIsOn().performClick()
                tap("保存")
                waitFor(hasText("允许的操作为 无", substring = true))
                tap("确认")
                committed(latest, emptySet())
            }
        } finally {
            runBlocking { account.signOut() }
        }
    }

    @Test fun reviewAcrossRotationAndBackAtLargeFont() = fixture { context, name, account, peer ->
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.uiAutomation
        fun setting(command: String) = android.os.ParcelFileDescriptor.AutoCloseInputStream(
            automation.executeShellCommand("settings $command")
        ).bufferedReader().use { it.readText().trim() }
        val original = setting("get system font_scale")
        check(original == "null" || original.toFloatOrNull() != null)
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        try {
            val member = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "成员")) }
            val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "大字号群权限核对", listOf(member.user))) }
            fun read() = runBlocking { peer.withRealtime { it.groupPolicy(room) } }
            val initial = read()
            setting("put system font_scale 1.8")
            rule.waitUntil(15000) { context.resources.configuration.fontScale == 1.8f }
            val model = NativeModel(context, account)
            withMainActivity(context, model) { scenario ->
                fun rotate(rotation: Int, orientation: Int) {
                    var before: MainActivity? = null
                    scenario.onActivity { before = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) {
                        before?.isDestroyed == true && context.resources.configuration.orientation == orientation
                    }
                    waitFor(hasTestTag("role-permissions"))
                }
                fun row(title: String): SemanticsNodeInteraction {
                    val match = hasText(title) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Switch)
                    rule.onNodeWithTag("role-permissions").performScrollToNode(match)
                    return rule.onNode(match).assertIsDisplayed()
                }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithTag("group-members").performScrollToNode(hasText("成员权限"))
                tap("成员权限")
                waitFor(hasTestTag("role-permissions"))
                val added = listOf("邀请成员", "移除成员", "管理成员角色", "置顶消息", "管理公告", "管理消息", "禁言成员")
                for (label in added) row(label).assertIsOff().performClick()
                tap("保存")
                waitFor(hasText("更新成员权限"))
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                waitFor(hasText("更新成员权限"))
                val summary = rule.onNodeWithText("允许的操作为", substring = true).assertIsDisplayed()
                val layouts = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
                summary.performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(layouts) }
                val layout = layouts.single()
                check(layout.layoutInput.density.fontScale == 1.8f && !layout.hasVisualOverflow)
                check(layout.layoutInput.text.text.endsWith("禁言成员"))
                val axis = summary.fetchSemanticsNode().config[SemanticsProperties.VerticalScrollAxisRange]
                if (axis.maxValue() > 0f) {
                    summary.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, axis.maxValue()) }
                    rule.waitUntil(5000) { axis.value() == axis.maxValue() }
                }
                automation.waitForIdle(500, 5000)
                verifyDialogCapture(scenario, "policy-review-landscape")
                rule.onNodeWithText("更新成员权限").assertIsDisplayed()
                rule.onNodeWithText("确认").assertIsDisplayed()
                instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                rule.waitUntil(10000) { rule.onAllNodesWithText("更新成员权限").fetchSemanticsNodes().isEmpty() }
                for (label in added.reversed()) row(label).assertIsOn()
                check(read() == initial)
                verifyDialogCapture(scenario, "policy-edit-landscape")
                rule.onNodeWithText("保存").assertIsDisplayed().performTouchInput { click() }
                waitFor(hasText("更新成员权限"))
                rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                rule.onNodeWithText("更新成员权限").assertIsDisplayed()
                rule.onNodeWithText("确认").assertIsDisplayed().performTouchInput { click() }
                rule.waitUntil(20000) { model.ui.value.policy?.revision == initial.revision + 1 }
                val updated = read()
                check(updated.revision == initial.revision + 1 && updated.permissions ==
                    initial.permissions + (MemberRole.MEMBER to GroupPermission.entries.toSet()))
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            if (original == "null") setting("delete system font_scale") else setting("put system font_scale $original")
            runBlocking { account.signOut() }
        }
    }

    @Test fun memberAndAdminSeeCurrentPolicyWithoutEditing() = fixture { context, name, reader, ownerClient ->
        val owner = runBlocking { ownerClient.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主")) }
        val member = runBlocking { reader.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "成员")) }
        try {
            val room = runBlocking { ownerClient.groups(owner).create(GroupCreation(owner.user, "查看群权限", listOf(member.user))) }
            fun read() = runBlocking { ownerClient.withRealtime { it.groupPolicy(room) } }
            val initial = read()
            val model = NativeModel(context, reader)
            withMainActivity(context, model) { scenario ->
                fun open(role: String) {
                    waitFor(hasTestTag("group-members"))
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText(role + "权限"))
                    tap(role + "权限")
                    waitFor(hasText("查看" + role + "权限"))
                    rule.onNodeWithText("只有群主可以修改权限。").assertIsDisplayed()
                    rule.onNodeWithText("保存").assertDoesNotExist()
                    rule.onNode(hasAnyAncestor(hasTestTag("role-permissions")) and isToggleable()).assertDoesNotExist()
                }
                fun grant(label: String, allowed: Boolean) {
                    val description = hasText(label) and hasText(if (allowed) "允许" else "不允许")
                    rule.onNodeWithTag("role-permissions").performScrollToNode(description)
                    rule.onNode(description).assertIsDisplayed().assertHasNoClickAction()
                }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                waitFor(hasContentDescription("群成员"))
                rule.onNodeWithContentDescription("群成员").performClick()
                open("成员")
                grant("发送消息", true)
                grant("邀请成员", false)
                scenario.recreate()
                waitFor(hasText("查看成员权限"))
                grant("邀请成员", false)
                verifyDialogCapture(scenario, "group-role-viewer")
                val next = GroupEdit.Policy(MemberRole.MEMBER, setOf(GroupPermission.INVITE_MEMBERS), initial.revision)
                runBlocking { check(ownerClient.groupAdmin(owner).apply(GroupCommand(room, next)) is GroupResult.Saved) }
                rule.waitUntil(25000) { model.ui.value.policy?.revision == initial.revision + 1 }
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithText("查看成员权限").assertDoesNotExist()
                open("成员")
                grant("发送消息", false)
                grant("邀请成员", true)
                val roster = checkNotNull(model.ui.value.roster)
                val promote = GroupEdit.Role(member.user, MemberRole.ADMIN, roster.revision)
                runBlocking { check(ownerClient.groupAdmin(owner).apply(GroupCommand(room, promote)) is GroupResult.Saved) }
                rule.waitUntil(25000) { model.ui.value.roster?.actorRole == MemberRole.ADMIN }
                waitFor(hasTestTag("group-members"))
                rule.onNodeWithText("查看成员权限").assertDoesNotExist()
                open("管理员")
                grant("禁言成员", GroupPermission.MUTE_MEMBERS in initial.permissions.getValue(MemberRole.ADMIN))
                tap("知道了")
                rule.onNodeWithTag("role-permissions").assertDoesNotExist()
                check(read().revision == initial.revision + 1)
            }
        } finally { runBlocking { reader.signOut() } }
    }
}
