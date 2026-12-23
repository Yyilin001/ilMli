package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.job
import kotlinx.coroutines.runBlocking
import org.junit.Test

class SystemAccountTest : NativeUiFixture() {
    @Test fun readOnlyRecipientRejectsQueuedSend() = fixture { context, name, account, _ ->
        val system = UUID.fromString(InstrumentationRegistry.getArguments().getString("systemUser"))
        val fixture = InstrumentationRegistry.getArguments().getString("noticeFixture")
        val viewer = runBlocking {
            account.signIn("user_${fixture ?: name}", if (fixture == null) UUID.randomUUID().toString() else "localpassword", Registration("id$name", "通知接收人"))
        }
        val room = runBlocking {
            val room = account.contacts(viewer).openDirectRoom(ContactCommand(viewer.user, system, null, 0))
            // Simulate an item queued before the current capability arrived.
            val outbox = MessageOutbox(context, viewer)
            val item = outbox.enqueue(room, "未获授权的回复")
            account.withRealtime { session ->
                repeat(2) {
                    check(outbox.deliver(session, item) == Delivery.Rejected(SendRejection.DIRECT_POLICY_DENIED))
                }
            }
            room
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            waitFor(hasTestTag("conversation-$room"))
            rule.onNodeWithTag("conversation-$room").performClick()
            val notice = hasContentDescription("系统提示，此系统账号仅用于发送通知")
            waitFor(notice)
            rule.onNode(notice).assertHasNoClickAction()
            // A viewer-only timeline entry and a capability change are separate sync records.
            waitFor(hasTestTag("message") and isNotEnabled())
            rule.onNodeWithTag("message").assertIsNotEnabled()
            for (label in listOf("发送", "发送附件", "录制语音", "表情包")) {
                rule.onNodeWithContentDescription(label).assertIsNotEnabled()
            }
            val ui = model.ui.value
            check(ui.rooms.single { it.entry.room == room }.details.systemAccount)
            check(ui.notices.single().kind == TimelineNotice.Kind.SYSTEM_ACCOUNT_READ_ONLY)
            check(ui.messages.isEmpty())
            check(ui.failed.single().reason == SendRejection.DIRECT_POLICY_DENIED)
            rule.onNodeWithText("重试").assertDoesNotExist()
            tap("移除")
            rule.waitUntil(10000) { model.ui.value.failed.isEmpty() }
            rule.onNode(notice).assertIsDisplayed()
            runBlocking {
                model.viewModelScope.coroutineContext.job.cancelAndJoin()
                val store = PersonalSync(context, viewer)
                check(store.timelineNotices(room) == ui.notices)
                check(store.ownReadThrough(room) == 0L)
                val before = store.position()
                account.withRealtime { session ->
                    store.synchronize(session, requireSnapshot = true)
                }
                val reopened = PersonalSync(context, viewer)
                check(reopened.position().generation > before.generation)
                check(reopened.timelineNotices(room) == ui.notices)
                check(reopened.ownReadThrough(room) == 0L)
                check(!reopened.conversationDetails().getValue(room).allowsSending)
                if (fixture != null) {
                    val row = ui.notices.single()
                    android.util.Log.i("IMSystemFixture", "$fixture $room ${row.event} ${row.timelineSequence}")
                }
            }
        } finally {
            runBlocking {
                model.viewModelScope.coroutineContext.job.cancelAndJoin()
                account.signOut()
            }
        }
    }
}
