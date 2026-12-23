package com.composeim

import android.view.View
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeNotNull
import org.junit.Test

class TalkBackContactsTest : NativeUiFixture() {
    @Test fun findCancelThenRequest() = fixture { context, name, account, peer ->
        val nonce = InstrumentationRegistry.getArguments().getString("gestureNonce")
        assumeNotNull(nonce)
        val me = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "本机用户")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "查找对象")) }
        fun relationship() = runBlocking { peer.contacts(other).state(me.user) }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            tap("联系人")
            waitFor(hasText("添加好友"))
            with(TalkBackSession(this, checkNotNull(nonce))) {
                fun lookup(input: String, expected: String) {
                    waitFor(hasTestTag("friend-id"))
                    val field = rule.onNodeWithTag("friend-id")
                    field.performTextReplacement(input)
                    field.performImeAction()
                    waitFor(hasText(expected))
                    automation.waitForIdle(700, 6000)
                }
                fun result(destination: String) {
                    lookup("@TO$name", "发送好友申请")
                    val identity = hasText("查找对象") and hasText("@to$name")
                    rule.onNode(identity).assertIsDisplayed()
                    focusButton("清除输入")
                    gesture("清除输入", "right")
                    await("identity live region") { focused()?.liveRegion == View.ACCESSIBILITY_LIVE_REGION_POLITE }
                    gesture("查找对象", "right")
                    // Material places the primary action above Cancel when the row wraps.
                    val primary = rule.onNodeWithText("发送好友申请").fetchSemanticsNode().boundsInRoot
                    val cancel = rule.onNodeWithText("取消").fetchSemanticsNode().boundsInRoot
                    val first = if (primary.bottom <= cancel.top) "发送好友申请" else "取消"
                    if (destination != first) gesture(first, "right")
                    gesture(destination, "tap")
                }
                focusButton("添加好友")
                gesture("添加好友", "tap")
                lookup("id$name", "不能添加自己为好友")
                focus("不能添加自己为好友")
                check(focused()?.liveRegion == View.ACCESSIBILITY_LIVE_REGION_POLITE)
                focusButton("清除输入")
                gesture("清除输入", "tap")
                rule.waitUntil(10000) { rule.onAllNodesWithContentDescription("清除输入").fetchSemanticsNodes().isEmpty() }
                rule.onNodeWithText("不能添加自己为好友").assertDoesNotExist()
                rule.onNodeWithText("查找").assertIsNotEnabled()
                result("取消")
                rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                check(relationship().relationship == "none")
                // Let TalkBack choose its return focus when the dialog closes.
                gesture("联系人", "right")
                gesture("刷新", "right")
                gesture("搜索联系人", "right")
                gesture("添加好友", "tap")
                result("发送好友申请")
                requestCounts(0, 1)
                check(relationship().let { it.relationship == "pending" && it.requestedBy == me.user })
                automation.waitForIdle(700, 6000)
                focusButton("新的朋友")
                check(focused()?.stateDescription == "收到 0 条申请，已发出 1 条申请")
                gesture("新的朋友", "tap")
                waitFor(hasText("已发出的申请 · 1"))
                automation.waitForIdle(700, 6000)
                focus("等待对方验证")
                gesture("等待对方验证", "right")
                gesture("撤销申请", "tap")
                waitFor(hasText("撤销好友申请"))
                automation.waitForIdle(700, 6000)
                focusButton("取消")
                gesture("取消", "tap")
                rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                rule.onNodeWithText("撤销申请").assertIsDisplayed()
                check(relationship().requestedBy == me.user)
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
