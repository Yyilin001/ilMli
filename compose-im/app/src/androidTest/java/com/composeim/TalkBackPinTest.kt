package com.composeim

import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assume.assumeNotNull
import org.junit.Test

class TalkBackPinTest : NativeUiFixture() {
    @Test fun pinCancelThenUnpin() = fixture { context, name, account, _ ->
        val nonce = InstrumentationRegistry.getArguments().getString("gestureNonce")
        assumeNotNull(nonce)
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "群主")) }
        val text = "周五开会"
        val room = runBlocking {
            val group = account.groups(owner).create(GroupCreation(owner.user, "群消息测试", emptyList()))
            val outbox = MessageOutbox(context, owner)
            account.withRealtime { check(outbox.deliver(it, outbox.enqueue(group, text)) is Delivery.Sent) }
            group
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            waitFor(hasText("群消息测试"))
            tap("群消息测试")
            waitFor(hasText(text))
            val message = model.ui.value.messages.single { it.text == text }
            val admin = account.groupAdmin(owner)
            fun verify(pinned: Boolean) {
                rule.waitUntil(20000) {
                    val ui = model.ui.value
                    ui.groupConfirmation == null && ui.pendingGroup == null &&
                        (message.id in ui.board.pinned) == pinned &&
                        rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty()
                }
                runBlocking {
                    check((message.id in RoomHistory(context, owner).board(room).pinned) == pinned)
                    val change = admin.pinChange(room, message.id).edit as GroupEdit.Pin
                    check(change.pinned != pinned && admin.pending().isEmpty())
                }
            }
            with(TalkBackSession(this, checkNotNull(nonce))) {
                fun checkBubble(pinned: Boolean) {
                    val prefix = (if (pinned) "已置顶 · " else "") + clockTime(message.createdAtMillis)
                    await("消息状态 $prefix") { focused()?.stateDescription?.startsWith(prefix) == true }
                    check(checkNotNull(focused()).actionList.single { it.id == AccessibilityNodeInfo.ACTION_CLICK }.label == "打开消息菜单")
                }
                fun prepare(pinned: Boolean) {
                    automation.waitForIdle(700, 6000)
                    focusButton(text)
                    checkBubble(pinned)
                    gesture(text, "tap")
                    val action = if (pinned) "取消置顶消息" else "置顶消息"
                    waitFor(hasText(action))
                    automation.waitForIdle(700, 6000)
                    focusButton(action)
                    gesture(action, "tap")
                    val title = if (pinned) "取消置顶" else "置顶消息"
                    waitFor(hasText(title) and hasAnyAncestor(isDialog()))
                    rule.onNodeWithText("群消息测试\n$text").assertIsDisplayed()
                    automation.waitForIdle(700, 6000)
                    focusButton("确认")
                }
                prepare(false)
                gesture("确认", "tap")
                verify(true)
                automation.waitForIdle(700, 6000)
                focusButton(text)
                checkBubble(true)
                gesture(text, "right")
                gesture("查看我的资料", "left")
                checkBubble(true)
                prepare(true)
                gesture("确认", "left")
                gesture("取消", "tap")
                verify(true)
                prepare(true)
                gesture("确认", "tap")
                verify(false)
                automation.waitForIdle(700, 6000)
                focusButton(text)
                checkBubble(false)
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
