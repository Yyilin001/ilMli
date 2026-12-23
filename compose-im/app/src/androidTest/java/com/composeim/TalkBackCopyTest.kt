package com.composeim

import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.*
import org.junit.Assume.assumeNotNull
import org.junit.Test

class TalkBackCopyTest : NativeUiFixture() {
    @Test fun copyReceivedFile() = fixture { context, name, account, peer ->
        val nonce = InstrumentationRegistry.getArguments().getString("gestureNonce")
        assumeNotNull(nonce)
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "接收方")) }
        val sender = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "发送方")) }
        val bytes = "无障碍复制校验".repeat(80).encodeToByteArray()
        val (room, group, original) = runBlocking {
            val first = account.contacts(owner)
            val second = peer.contacts(sender)
            first.change(first.prepare(first.state(sender.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(owner.user), ContactAction.ACCEPT))
            val room = second.openDirectRoom(ContactCommand(sender.user, owner.user, null, 0))
            val target = account.groups(owner).create(GroupCreation(owner.user, "文件接收群", listOf(sender.user)))
            val file = peer.resources(sender).upload(AttachmentUpload(room, "资料.bin", "application/octet-stream"), bytes)
            val mine = MessageOutbox(context, owner)
            account.withRealtime { check(mine.deliver(it, mine.enqueue(room, "普通文本")) is Delivery.Sent) }
            val queue = MessageOutbox(context, sender)
            peer.withRealtime {
                check(queue.deliver(it, queue.enqueue(room, "", listOf(file))) is Delivery.Sent)
            }
            Triple(room, target, file)
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(30000) {
                val rooms = model.ui.value.rooms.filter { it.status is ConversationStatus.Ready }
                rooms.any { it.entry.room == room } && rooms.any { it.entry.room == group }
            }
            tap(model.ui.value.rooms.single { it.entry.room == room }.title())
            waitFor(hasText("普通文本"))
            rule.waitUntil(20000) { model.ui.value.messages.any { original in it.attachments } }
            with(TalkBackSession(this, checkNotNull(nonce))) {
                fun actions() = checkNotNull(focused()).actionList
                focusButton("普通文本")
                val ownText = model.ui.value.messages.single { it.sender == owner.user }
                check(focused()?.stateDescription?.startsWith(clockTime(ownText.createdAtMillis)) == true)
                check(actions().none { it.label == "复制附件" })
                for (action in listOf("编辑消息", "撤回消息")) {
                    val id = actions().single { it.label == action }.id
                    check(checkNotNull(focused()).performAction(id))
                    waitFor(hasText(action))
                    if (action == "编辑消息") rule.onNodeWithTag("edit-value").assertTextContains("普通文本")
                    else rule.onNodeWithText("确定撤回这条消息？").assertIsDisplayed()
                    automation.waitForIdle(700, 6000)
                    focusButton("取消")
                    gesture("取消", "tap")
                    rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
                    automation.waitForIdle(700, 6000)
                    focusButton("普通文本")
                }
                gesture("普通文本", "right")
                gesture("查看我的资料", "right")
                gesture("查看发送者资料", "right")
                await("received file") { focused()?.actionList?.any { it.label == "复制附件" } == true }
                val received = model.ui.value.messages.single { it.sender == sender.user }
                check(focused()?.stateDescription == clockTime(received.createdAtMillis))
                val fileActions = actions()
                check(fileActions.single { it.id == AccessibilityNodeInfo.ACTION_CLICK }.label == "打开消息菜单")
                check(fileActions.none { it.label == "编辑消息" || it.label == "撤回消息" })
                for (label in listOf("回复消息", "转发消息", "收藏")) check(fileActions.any { it.label == label })
                val copy = fileActions.single { it.label == "复制附件" }
                check(checkNotNull(focused()).performAction(copy.id))
                waitFor(hasText("复制附件到"))
                rule.onNodeWithTag("copy-target-$room").assertDoesNotExist()
                automation.waitForIdle(700, 6000)
                focus("仅发送 1 个附件")
                gesture("仅发送 1 个附件", "right")
                gesture("文件接收群", "tap")
            }
            rule.waitUntil(10000) { rule.onAllNodes(isDialog()).fetchSemanticsNodes().isEmpty() }
            runBlocking {
                val history = RoomHistory(context, sender)
                withTimeout(30000) {
                    peer.withRealtime { session ->
                        while (history.messages(group).none { it.media.isNotEmpty() }) {
                            delay(300)
                            history.synchronize(session, group)
                        }
                    }
                }
                peer.withRealtime { history.synchronize(it, room) }
                val text = history.messages(room).single { it.sender == owner.user }
                check(!text.withdrawn && text.text == "普通文本")
                val delivered = history.messages(group).single { it.media.isNotEmpty() }
                check(delivered.sender == owner.user && delivered.text.isEmpty() && delivered.forwardedFrom == null)
                val media = delivered.media.single()
                check(media != original && peer.resources(sender).download(group, delivered.id, media).contentEquals(bytes))
            }
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
