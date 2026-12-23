package com.composeim

import androidx.compose.ui.test.*
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.lifecycle.viewModelScope
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Test

class MentionTest : GatewayUiFixture() {
    @Test fun rejectedMessagesWithoutTimeline() = fixture { context, name, account, peer ->
        val gestureNonce = androidx.test.platform.app.InstrumentationRegistry.getArguments().getString("gestureNonce")
        val member = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "普通成员")) }
        val queue = MessageOutbox(context, member)
        val room = runBlocking {
            val owner = peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "群主"))
            val first = account.contacts(member)
            val second = peer.contacts(owner)
            first.change(first.prepare(first.state(owner.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(member.user), ContactAction.ACCEPT))
            val group = peer.groups(owner).create(GroupCreation(owner.user, "未送达测试", listOf(member.user)))
            account.withRealtime { session ->
                val body = if (gestureNonce == null) "内容".repeat(75) else ""
                repeat(if (gestureNonce == null) 5 else 2) { index ->
                    val row = queue.enqueue(group, "群广播-$index" + body, mentions = listOf(MentionTarget.Everyone))
                    check(queue.deliver(session, row) is Delivery.Rejected)
                }
            }
            group
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            if (gestureNonce != null) {
                checkOutboxWithTalkBack(gestureNonce, model, room, queue)
                return@fixture
            }
            tap("未送达测试")
            rule.waitUntil(10000) { model.ui.value.failed.size == 5 }
            check(model.ui.value.messages.isEmpty())
            rule.onNodeWithTag("chat-history").performScrollToIndex(4)
            rule.onNodeWithTag("jump-latest").assertIsDisplayed().performClick()
            rule.waitUntil(5000) { rule.onNodeWithText("群广播-0", substring = true).isDisplayed() }
            rule.onNodeWithTag("jump-latest").assertDoesNotExist()
            rule.onNodeWithTag("message").performTextInput("保留下一条")
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("[草稿]"))
            rule.onNodeWithText("未送达测试").assertIsDisplayed().assert(hasText("[草稿]"))
                .assert(SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, "5 条消息未送达"))
            tap("[草稿]")
            rule.waitUntil(10000) { model.ui.value.failed.size == 5 }
            val before = model.ui.value.failed
            val first = before.first().message
            val row = hasAnySibling(hasText("群广播-0", substring = true))
            rule.onNode(hasText("重试") and row).performClick()
            rule.waitUntil(20000) {
                val failed = model.ui.value.failed
                failed.size == 5 && failed.none { it.message.clientId == first.clientId }
            }
            check(model.ui.value.failed.dropLast(1) == before.drop(1))
            check(model.ui.value.failed.last().message.text == first.text)
            repeat(5) { index ->
                rule.onNodeWithTag("chat-history").performScrollToIndex(0)
                val target = model.ui.value.failed.first().message
                rule.onNode(hasText("移除") and hasAnySibling(hasText(target.text, substring = true))).performClick()
                rule.waitUntil(10000) { model.ui.value.failed.size == 4 - index }
            }
            check(runBlocking { queue.failed().isEmpty() && queue.pending().isEmpty() })
            rule.onNodeWithTag("message").assertTextContains("保留下一条")
            rule.onNodeWithContentDescription("返回").performClick()
            waitFor(hasText("[草稿]"))
            rule.onNodeWithText("未送达测试").assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.StateDescription))
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun groupMentions() = fixture { context, name, account, peer ->
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "测试群主")) }
        val member = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "测试成员")) }
        val room = runBlocking {
            val first = account.contacts(owner)
            val second = peer.contacts(member)
            first.change(first.prepare(first.state(member.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(owner.user), ContactAction.ACCEPT))
            account.groups(owner).create(GroupCreation(owner.user, "群提及", listOf(member.user)))
        }
        val model = NativeModel(context, account)
        try {
            rule.setContent { NativeApp(model) }
            rule.waitUntil(20000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == room } }
            rule.runOnUiThread { model.open(room) }
            waitFor(hasTestTag("toggle-mentions"))
            rule.onNodeWithTag("toggle-mentions").performClick()
            rule.onNodeWithTag("mentions").performTextInput("@all，@ALL")
            rule.onNodeWithTag("message").performTextInput("提及测试")
            fun send() = rule.onNodeWithContentDescription("发送").performClick()
            send()
            waitFor(hasText("提及对象不能重复"))
            rule.onNodeWithTag("mentions").performTextReplacement("bad#")
            send()
            waitFor(hasText("无法解析提及对象，请检查公开 ID 后重试"))
            rule.onNodeWithTag("message").assertTextContains("提及测试")
            check(model.ui.value.messages.isEmpty() && model.ui.value.queued.isEmpty())
            rule.onNodeWithTag("mentions").performTextReplacement("@ALL, @to$name")
            blockGateway = true
            checkNotNull(gateway.get()).close()
            rule.waitUntil(10000) { !model.ui.value.online }
            send()
            val targets = listOf(MentionTarget.Everyone, MentionTarget.User(member.user))
            rule.waitUntil(15000) { runBlocking { MessageOutbox(context, owner).pending().singleOrNull()?.mentions == targets } }
            blockGateway = false
            rule.waitUntil(30000) { model.ui.value.messages.size == 1 && model.ui.value.queued.isEmpty() }
            waitFor(hasText("提及所有人及 1 位成员"))
            rule.onNodeWithTag("mentions").assertDoesNotExist()
            val first = model.ui.value.messages.single()
            check(first.mentions == targets.reversed())
            runBlocking {
                val history = RoomHistory(context, member)
                peer.withRealtime { history.synchronize(it, room) }
                check(history.messages(room).single() == first)
                val api = peer.favorites(member)
                val saved = api.save(UUID.randomUUID(), FavoriteSource(room, first.id, first.revision))
                check(saved.mentions.toSet() == targets.toSet())
                val queue = MessageOutbox(context, member)
                val bad = queue.enqueue(room, "越权广播", mentions = listOf(MentionTarget.Everyone))
                peer.withRealtime { check(queue.deliver(it, bad) is Delivery.Rejected) }
                check(queue.failed().single().message == bad)
                check(queue.resolveFailed(bad.clientId, true))
                val repeated = queue.pending().single()
                check(repeated.mentions == bad.mentions && repeated.clientId != bad.clientId)
                peer.withRealtime { check(queue.deliver(it, repeated) is Delivery.Rejected) }
                check(queue.resolveFailed(repeated.clientId, false))
                val reply = queue.enqueue(room, "群主你好", reply = first.id, spans = listOf(TextSpan(0, 2, TextStyleKind.BOLD)),
                    mentions = listOf(MentionTarget.User(owner.user)))
                peer.withRealtime { check(queue.deliver(it, reply) is Delivery.Sent) }
                val invalid = List(21) { MentionTarget.User(UUID.randomUUID()) }
                check(runCatching { queue.enqueue(room, "超限", mentions = invalid) }.exceptionOrNull() is IllegalArgumentException)
                check(queue.pending().isEmpty())
            }
            waitFor(hasText("提及 1 位成员"))
            val reply = model.ui.value.messages.first()
            check(reply.reply == first.id && reply.mentions == listOf(MentionTarget.User(owner.user)) &&
                reply.spans.single().kind == TextStyleKind.BOLD && model.ui.value.messages.size == 2)
            runBlocking {
                check(peer.mutations(member).submit(Mutation(member.user, room, reply.id, reply.revision,
                    MessageChange.Withdraw)) is MutationResult.Committed)
            }
            waitFor(hasText("消息已撤回"))
            check(model.ui.value.messages.first().mentions.isEmpty())

            val bytes = "附件提及".encodeToByteArray()
            val resolver = context.contentResolver
            val uri = checkNotNull(resolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                android.content.ContentValues().apply {
                    put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, "mentions-$name.txt")
                    put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    put(android.provider.MediaStore.MediaColumns.IS_PENDING, 1)
                }))
            try {
                checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
                runBlocking {
                    val draft = AttachmentDraft(context, owner, room)
                    draft.resume(draft.import(uri, targets))
                    val restored = AttachmentDraft(context, owner, room)
                    check(restored.scheduled() != null && restored.mentions() == targets)
                }
            } finally { resolver.delete(uri, null, null) }
            rule.runOnUiThread { model.upload(room, null, automatic = true) { _, _ -> } }
            rule.waitUntil(30000) { model.ui.value.messages.any { it.media.isNotEmpty() } }
            val attachment = model.ui.value.messages.single { it.media.isNotEmpty() }
            check(attachment.mentions == targets.reversed() && attachment.text.isEmpty())
            runBlocking {
                check(peer.resources(member).download(room, attachment.id, attachment.media.single()).contentEquals(bytes))
                check(AttachmentDraft(context, owner, room).pending() == null)
            }
        } finally {
            blockGateway = false
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
