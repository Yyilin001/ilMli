package com.composeim

import androidx.compose.ui.test.*
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Test

class ChatMemoryTest : NativeUiFixture() {
    @Test fun sendCommitAndNewTyping() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
        val room = UUID.randomUUID()
        val outbox = MessageOutbox(context, owner)
        val other = MessageOutbox(context, owner.copy(device = UUID.randomUUID()))
        val memory = ChatMemory(outbox)
        val draft = MessageDraft(TextFieldValue("🙂链接", TextRange(4, 2)), handles = "@all", reply = UUID.randomUUID())
            .format(TextStyleKind.LINK, "https://example.org")
        fun edit(value: MessageDraft) = memory.edit(room, value) { job -> launch { job() } }
        edit(draft)
        memory.flush(room)
        val version = checkNotNull(memory.version(room, draft))
        check(other.drafts().isEmpty() && other.readingPositions().isEmpty())
        memory.rememberPosition(room, ReadingPosition(UUID.randomUUID(), 27))
        val restored = ChatMemory(outbox)
        restored.restore()
        check(restored.draft(room) == draft && restored.position(room) == memory.position(room))
        val typed = MessageDraft(TextFieldValue("下一条", TextRange(2)))
        memory.enqueue(room, version) {
            edit(typed)
            outbox.enqueue(room, draft.text, reply = draft.reply, spans = draft.outgoing(),
                mentions = listOf(MentionTarget.Everyone), draftVersion = version)
        }
        memory.flush(room)
        val reopened = ChatMemory(outbox)
        reopened.restore()
        check(reopened.draft(room) == typed && memory.draft(room) == typed)
        val current = checkNotNull(memory.version(room, typed))
        check(current != version)
        outbox.enqueue(room, "旧操作", draftVersion = version)
        check(outbox.drafts().getValue(room).version == current)
        val failure = runCatching { memory.enqueue(room, current) { outbox.enqueue(room, "", draftVersion = current) } }
        check(failure.isFailure && outbox.drafts().getValue(room).version == current)
        memory.enqueue(room, current) { outbox.enqueue(room, typed.text, draftVersion = current) }
        check(outbox.drafts().isEmpty() && !memory.hasDraft(room))
        edit(draft)
        memory.flush(room)
        memory.clear()
        check(outbox.drafts().isEmpty() && outbox.readingPositions().isEmpty())
        check(outbox.pending().size == 3)
    }

    @Test fun visibleBeforeCatchUp() = fixture { context, name, account, peer ->
        runBlocking {
            val user = account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "接收方"))
            try {
                val other = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "发送方"))
                val local = account.contacts(user)
                val remote = peer.contacts(other)
                local.change(local.prepare(local.state(other.user), ContactAction.REQUEST))
                remote.change(remote.prepare(remote.state(user.user), ContactAction.ACCEPT))
                val room = local.openDirectRoom(ContactCommand(user.user, other.user, null, 0))
                val queue = MessageOutbox(context, other)
                peer.withRealtime { session ->
                    repeat(2) { check(queue.deliver(session, queue.enqueue(room, "未读-$it")) is Delivery.Sent) }
                }
                val feed = MessagingClient(context, account, user)
                account.withRealtime {
                    val page = feed.history.loadTail(it, room, size = 1)
                    check(page.through == 0L && page.gaps == listOf(1L..1L))
                }
                val visible = feed.history.messages(room).single()
                check(visible.sequence == 2L)
                feed.open(room)
                feed.markVisible(room, visible.sequence)
                // No second visibility callback, even if the same message remains on screen.
                val job = launch { feed.run() }
                try {
                    withTimeout(20000) {
                        feed.state.first { inbox ->
                            val ready = inbox.rooms.singleOrNull { it.entry.room == room }?.status as? ConversationStatus.Ready
                            inbox.coverage?.through == 2L && ready?.readThrough == 2L && ready.unreadCount == 0
                        }
                    }
                } finally { job.cancelAndJoin() }
            } finally { account.signOut() }
        }
    }

    @Test fun scrollReplyAndReturn() = directChat {
        val peerQueue = MessageOutbox(context, sender)
        val storage = MessageOutbox(context, owner)
        fun send(range: IntRange) = runBlocking {
            peer.withRealtime { session ->
                for (n in range) {
                    val message = peerQueue.enqueue(room, "阅读位置-$n")
                    withTimeout(60000) {
                        while (true) when (val result = peerQueue.deliver(session, message)) {
                            is Delivery.Sent -> break
                            is Delivery.Rejected -> error(result.reason)
                            is Delivery.Deferred -> delay(result.retryAfterMillis ?: 500L)
                        }
                    }
                }
            }
        }
        send(1..55)
        rule.waitUntil(30000) { model.ui.value.messages.firstOrNull()?.text == "阅读位置-55" }
        rule.onNodeWithTag("chat-history").performScrollToIndex(0)
        fun status() = model.ui.value.rooms.single { it.entry.room == room }.status as? ConversationStatus.Ready
        rule.waitUntil(15000) { status()?.unreadCount == 0 && status()?.preview?.text == "阅读位置-55" }
        tap("阅读位置-55")
        tap("回复")
        rule.onNodeWithTag("message").performTextInput("保留草稿")
        rule.onNodeWithTag("message").performTextInputSelection(TextRange(1, 3))
        tap("Aa")
        tap("斜体")
        val draft = rule.runOnIdle { model.draft(room) }
        check(draft.reply == model.ui.value.messages.first().id && draft.outgoing().single() == TextSpan(1, 2, TextStyleKind.ITALIC))
        val history = rule.onNodeWithTag("chat-history")
        history.performScrollToIndex(35)
        val anchor = model.ui.value.messages[35]
        rule.waitUntil(10000) { runBlocking { storage.readingPositions()[room]?.message == anchor.id } }
        send(56..57)
        rule.waitUntil(20000) { model.ui.value.messages.firstOrNull()?.text == "阅读位置-57" }
        rule.waitUntil(5000) { rule.onNodeWithText(anchor.text).isDisplayed() }
        waitFor(hasTestTag("jump-latest") and hasText("2 条未读"))
        val action = rule.onNodeWithTag("jump-latest").fetchSemanticsNode().config[SemanticsActions.OnClick]
        check(action.label == "返回最新消息" && action.action != null)
        check(status()?.unreadCount == 2)
        send(58..75)
        waitFor(hasText("20 条未读"))
        try {
            rule.waitUntil(10000) {
                model.ui.value.messages.firstOrNull()?.text == "阅读位置-75" && rule.onNodeWithText(anchor.text).isDisplayed()
            }
        } catch (timeout: ComposeTimeoutException) {
            val snapshot = model.ui.value
            val saved = runBlocking { storage.readingPositions()[room] }
            val visible = rule.onAllNodes(hasText("阅读位置-", substring = true)).fetchSemanticsNodes()
                .flatMap { it.config.getOrNull(androidx.compose.ui.semantics.SemanticsProperties.Text).orEmpty() }
                .mapNotNull { it.text.removePrefix("阅读位置-").toIntOrNull() }
            throw AssertionError("Burst tail=${snapshot.messages.firstOrNull()?.sequence}, rows=${snapshot.messages.size}, " +
                "anchor=${snapshot.messages.indexOf(anchor)}, saved=${saved?.message == anchor.id}, " +
                "restoring=${snapshot.anchor != null}, visible=$visible", timeout)
        }
        check(model.ui.value.messages.indexOfFirst { it.id == anchor.id } == 55)
        rule.waitUntil(5000) { runBlocking { storage.readingPositions()[room]?.message == anchor.id } }
        rule.onNodeWithContentDescription("返回").performClick()
        tap("消息")
        waitFor(hasText("[草稿]"))
        send(76..91)
        rule.waitUntil(20000) {
            (model.ui.value.rooms.single { it.entry.room == room }.status as? ConversationStatus.Ready)
                ?.preview?.text == "阅读位置-91"
        }
        rule.onNodeWithText("[草稿]").performClick()
        rule.waitUntil(5000) { model.ui.value.selected == room }
        rule.waitUntil(10000) {
            val rows = model.ui.value.messages
            rows.firstOrNull()?.text == "阅读位置-91" && rows.any { it.id == anchor.id }
        }
        rule.waitUntil(5000) { model.ui.value.anchor == null }
        waitFor(hasText(anchor.text))
        rule.waitUntil(5000) { rule.onNodeWithText(anchor.text).isDisplayed() }
        waitFor(hasContentDescription("取消回复"))
        val restored = rule.runOnIdle { model.draft(room) }
        check(restored == draft.copy(field = draft.field.copy(composition = null))) { "selection ${draft.field.selection} -> ${restored.field.selection}, spans ${restored.spans.size}, reply ${restored.reply == draft.reply}" }
        waitFor(hasText("36 条未读"))
        rule.onNodeWithTag("jump-latest").assertIsDisplayed().performClick()
        rule.waitUntil(10000) { rule.onNodeWithText("阅读位置-91").isDisplayed() && status()?.unreadCount == 0 }
        rule.onNodeWithTag("jump-latest").assertDoesNotExist()
        history.performScrollToIndex(25)
        waitFor(hasText("返回最新消息"))
        rule.onNodeWithTag("jump-latest").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil(5000) { rule.onNodeWithText("阅读位置-91").isDisplayed() }
        check(rule.runOnIdle { model.draft(room) } == restored)
        rule.onNodeWithContentDescription("发送").performClick()
        rule.waitUntil(30000) { model.ui.value.messages.firstOrNull()?.text == draft.text }
        val sent = model.ui.value.messages.first()
        check(sent.spans == draft.outgoing() && sent.reply == draft.reply)
        rule.waitUntil(10000) { runBlocking { storage.drafts().isEmpty() && storage.readingPositions().isEmpty() } }
    }
}
