package com.composeim

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.app.UiAutomation
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import android.content.res.Configuration
import androidx.core.net.toUri
import android.view.accessibility.AccessibilityWindowInfo
import androidx.compose.ui.test.*
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Test

class InvitationRotationTest : NativeUiFixture() {
    @Test fun submitAfterRotation() = fixture { context, name, account, peer ->
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val flags = automation.serviceInfo.flags
        val owner = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主")) }
        val manager = peer.invitations(owner)
        val room = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "旋转测试群", emptyList())) }
        val link = runBlocking {
            check(manager.apply(InviteCommand(room, InviteAction.Create(manager.revision(room)))) is InviteResult.Saved)
            manager.links(room).single().secret.shareUrl()
        }
        val other = runBlocking { peer.groups(owner).create(GroupCreation(owner.user, "另一测试群", emptyList())) }
        val otherLink = runBlocking {
            check(manager.apply(InviteCommand(other, InviteAction.Create(manager.revision(other)))) is InviteResult.Saved)
            manager.links(other).single().secret.shareUrl()
        }
        val applicant = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "申请人")) }
        val model = NativeModel(context, account)
        try {
            automation.serviceInfo = automation.serviceInfo.apply {
                this.flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            }
            withMainActivity(context, model) { scenario ->
                fun keyboard(visible: Boolean) = rule.waitUntil(10000) {
                    automation.windows.any { it.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD } == visible
                }
                fun type(tag: String, text: String) {
                    waitFor(hasTestTag(tag))
                    rule.onNodeWithTag(tag).performClick().performTextInput(text)
                    keyboard(true)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                    keyboard(false)
                    rule.onNodeWithTag(tag).assertIsDisplayed()
                }
                fun rotateTwice(matcher: SemanticsMatcher) = rotateBothWays(scenario, automation) {
                    waitFor(matcher)
                    rule.onNode(matcher).assertIsDisplayed()
                }
                tap("联系人")
                tap("通过邀请加入群聊")
                type("invite-input", link)
                rotateTwice(hasText("预览邀请") and isEnabled())
                tap("预览邀请")
                val note = "申请说明-$name"
                type("join-note", note)
                rotateTwice(hasTestTag("join-note") and hasText(note))
                tap("刷新")
                rule.waitUntil(15000) { !model.ui.value.invitations.busy }
                waitFor(hasTestTag("join-note") and hasText(note))
                tap("申请加入")
                tap("确认")
                waitFor(hasText("等待管理员审批"))
                val request = runBlocking { manager.requests(room).requests.single() }
                check(request.applicant == applicant.user && request.note == note)
                tap("关闭")
                tap("通过邀请加入群聊")
                waitFor(hasText("预览邀请") and isNotEnabled())
                type("invite-input", link)
                tap("预览邀请")
                tap("撤销申请")
                tap("确认")
                waitFor(hasText("上次申请已撤销"))
                rule.onNodeWithTag("join-note").assertTextContains("")
                check(runBlocking { manager.requests(room).requests.isEmpty() })
                type("join-note", "仅限原群")
                scenario.onActivity { activity ->
                    activity.startActivity(Intent(Intent.ACTION_VIEW, otherLink.toUri())
                        .addCategory(Intent.CATEGORY_BROWSABLE).setPackage(context.packageName))
                }
                waitFor(hasText("另一测试群"))
                rule.onNodeWithTag("join-note").assertTextContains("")
                check(runBlocking { manager.requests(other).requests.isEmpty() })
                runBlocking {
                    val revoke = InviteAction.Revoke(manager.links(other).single().id, manager.revision(other))
                    check(manager.apply(InviteCommand(other, revoke)) is InviteResult.Saved)
                }
                tap("刷新")
                waitFor(hasText("邀请已失效或群聊不存在"))
                rule.onNodeWithText("申请加入").assertDoesNotExist()
                rule.onNodeWithTag("join-note").assertDoesNotExist()
                rule.onNodeWithText("另一测试群").assertDoesNotExist()
                tap("关闭")

                // Revoking a link does not revoke a pending applicant's right to cancel.
                tap("通过邀请加入群聊")
                type("invite-input", link)
                tap("预览邀请")
                tap("申请加入")
                tap("确认")
                waitFor(hasText("等待管理员审批"))
                runBlocking {
                    val revoke = InviteAction.Revoke(manager.links(room).single().id, manager.revision(room))
                    check(manager.apply(InviteCommand(room, revoke)) is InviteResult.Saved)
                }
                tap("刷新")
                waitFor(hasText("撤销申请") and isEnabled())
                tap("撤销申请")
                tap("确认")
                waitFor(hasText("邀请已失效或群聊不存在"))
                check(runBlocking { manager.requests(room).requests.isEmpty() })
                rule.onNodeWithText("撤销申请").assertDoesNotExist()
                tap("关闭")
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            automation.serviceInfo = automation.serviceInfo.apply { this.flags = flags }
            runBlocking { account.signOut() }
        }
    }

    @Test fun manageQrAcrossRotationAndBack() = fixture { context, name, account, _ ->
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        try {
            val room = runBlocking { account.groups(owner).create(GroupCreation(owner.user, "旋转邀请管理", emptyList())) }
            val manager = account.invitations(owner)
            val link = runBlocking {
                check(manager.apply(InviteCommand(room, InviteAction.Create(manager.revision(room)))) is InviteResult.Saved)
                manager.links(room).single()
            }
            val model = NativeModel(context, account)
            withMainActivity(context, model) { scenario ->
                fun openPanel() {
                    waitFor(hasContentDescription("群成员"))
                    rule.onNodeWithContentDescription("群成员").performClick()
                    waitFor(hasTestTag("group-members"))
                    rule.onNodeWithTag("group-members").performScrollToNode(hasText("群邀请与审批"))
                    tap("群邀请与审批")
                    waitFor(hasText("二维码"))
                }
                fun scan() {
                    waitFor(hasContentDescription("群邀请二维码"))
                    val image = rule.onNodeWithContentDescription("群邀请二维码").performScrollTo()
                        .assertIsDisplayed().captureToImage().asAndroidBitmap()
                    check(readQr(image.copy(Bitmap.Config.ARGB_8888, false)) == link.secret.shareUrl())
                }
                rule.waitUntil(25000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
                rule.runOnUiThread { model.open(room) }
                openPanel()
                tap("二维码")
                scan()
                rotateBothWays(scenario, automation, ::scan)
                rule.onNodeWithText("撤销").performScrollTo().performClick()
                waitFor(hasText("撤销邀请"))
                check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                rule.waitUntil(10000) { rule.onAllNodesWithText("撤销邀请").fetchSemanticsNodes().isEmpty() }
                scan()
                check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                rule.waitUntil(10000) { model.ui.value.invitations.screen == null }
                openPanel()
                rule.onNodeWithContentDescription("群邀请二维码").assertDoesNotExist()
                check(runBlocking { manager.links(room).single().id == link.id && manager.pending().isEmpty() })
                tap("关闭")
            }
        } finally {
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            runBlocking { account.signOut() }
        }
    }

    private fun rotateBothWays(scenario: ActivityScenario<MainActivity>, automation: UiAutomation, verify: () -> Unit) {
        for ((rotation, direction) in listOf(
            UiAutomation.ROTATION_FREEZE_90 to Configuration.ORIENTATION_LANDSCAPE,
            UiAutomation.ROTATION_FREEZE_0 to Configuration.ORIENTATION_PORTRAIT
        )) {
            lateinit var before: MainActivity
            scenario.onActivity { before = it }
            val resources = before.application.resources
            check(automation.setRotation(rotation))
            rule.waitUntil(15000) {
                before.isDestroyed && resources.configuration.orientation == direction
            }
            verify()
        }
    }
}
