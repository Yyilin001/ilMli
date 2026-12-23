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

class FriendRequestsTest : GatewayUiFixture() {
    @Test fun bothDirectionsSurviveRotationAndReconnect() = fixture { context, name, account, peer ->
        val me = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "联调用户")) }
        val local = account.contacts(me)
        val outgoing = runBlocking {
            val user = peer.signIn("out_$name", UUID.randomUUID().toString(), Registration("out$name", "待验证联系人"))
            local.change(local.prepare(local.state(user.user), ContactAction.REQUEST))
            peer.signOut()
            user.user
        }
        val incoming = runBlocking {
            val user = peer.signIn("in_$name", UUID.randomUUID().toString(), Registration("in$name", "申请人"))
            val remote = peer.contacts(user)
            remote.change(remote.prepare(remote.state(me.user), ContactAction.REQUEST))
            user.user
        }
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.uiAutomation
        val model = NativeModel(context, account)
        try {
            withMainActivity(context, model) { scenario ->
                fun back() = instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
                fun show(text: String) {
                    val list = rule.onNodeWithTag("requests-list")
                    list.performScrollToNode(hasText(text))
                    rule.onNodeWithText(text).assertIsDisplayed()
                }
                fun rotate(rotation: Int, orientation: Int) {
                    var old: MainActivity? = null
                    scenario.onActivity { old = it }
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) { old?.isDestroyed == true && context.resources.configuration.orientation == orientation }
                    waitFor(hasTestTag("requests-list"))
                }
                tap("联系人")
                requestCounts(1, 1)
                rule.onNodeWithText("接受").assertDoesNotExist()
                rule.onNodeWithText("撤销申请").assertDoesNotExist()
                capture("contact-shortcuts")
                tap("添加好友")
                waitFor(hasText("有 1 条待处理的好友申请"))
                tap("有 1 条待处理的好友申请")
                waitFor(hasText("收到的申请 · 1"))
                show("接受")
                capture("friend-requests")
                rule.onNodeWithTag("request-$incoming").assertIsDisplayed()
                rule.onNode(hasAnyAncestor(hasTestTag("request-$incoming")) and hasClickAction() and
                    !hasText("接受") and !hasText("拒绝")).performClick()
                waitFor(hasText("好友资料"))
                tap("关闭")
                show("已发出的申请 · 1")
                show("撤销申请")
                rule.onNodeWithTag("request-$outgoing").assertIsDisplayed()
                tap("撤销申请")
                waitFor(hasText("撤销好友申请"))
                rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                waitFor(hasText("撤销好友申请"))
                back()
                rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                check(runBlocking { local.state(outgoing).requestedBy == me.user })
                rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                blockGateway = true
                gateway.get().close()
                rule.waitUntil(15000) { !model.ui.value.online }
                show("接受")
                rule.onNodeWithText("接受").assertIsNotEnabled()
                rule.onNodeWithText("拒绝").assertIsNotEnabled()
                show("撤销申请")
                rule.onNodeWithText("撤销申请").assertIsNotEnabled()
                blockGateway = false
                rule.waitUntil(30000) { model.ui.value.online }
                show("接受")
                tap("接受")
                rule.waitUntil(20000) { model.ui.value.people.any { it.id == incoming && it.status == RelationshipStatus.ACCEPTED } }
                rule.onNodeWithText("收到的申请 · 1").assertDoesNotExist()
                show("撤销申请")
                tap("撤销申请")
                tap("确认")
                waitFor(hasText("暂无好友申请"))
                capture("empty-requests")
                tap("添加好友")
                waitFor(hasTestTag("friend-id"))
                tap("取消")
                rule.waitUntil(10000) {
                    var active = false
                    scenario.onActivity { active = it.hasWindowFocus() }
                    active && rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty()
                }
                back()
                waitFor(hasTestTag("contacts-list"))
                requestCounts(0, 0)
                waitFor(hasContentDescription("发消息"))
                runBlocking {
                    check(local.state(outgoing).relationship == "none")
                    check(peer.contacts(checkNotNull(peer.identity.value)).state(me.user).relationship == "accepted")
                }
            }
        } finally {
            blockGateway = false
            automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
            runBlocking { account.signOut() }
        }
    }
}

