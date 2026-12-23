package com.composeim

import androidx.compose.runtime.saveable.SaverScope
import androidx.compose.ui.test.*
import com.composeim.client.*
import kotlinx.coroutines.runBlocking
import org.junit.Test

class FilePagingTest : DocumentPreviewFixture() {
    private fun checkSavedLimit(owner: Identity, query: FileQuery, cursor: FileCursor) {
        val pager = FilePager()
        repeat(515) { pager.next(cursor) }
        val saver = FilePager.saver(owner, query)
        val saved = with(saver) { checkNotNull(SaverScope { true }.save(pager)) }
        val restored = checkNotNull(saver.restore(saved))
        repeat(511) {
            check(restored.after != null && !restored.jumpToStart)
            restored.back()
        }
        check(restored.jumpToStart)
        restored.back()
        check(restored.after == null && !restored.jumpToStart)
        check(FilePager.saver(owner.copy(device = java.util.UUID.randomUUID()), query).restore(saved) == null)
        check(FilePager.saver(owner, query.copy(name = "other")).restore(saved) == null)
    }

    @Test fun secondPageAndDocumentSurviveRecreation() = activityChat { scenario, rotate ->
        val history = RoomHistory(context, owner)
        val query = FileQuery(room = room)
        runBlocking {
            val resources = peer.resources(sender)
            val outbox = MessageOutbox(context, sender)
            // The second page starts inside the first message, not on a message boundary.
            for (batch in (1..42).chunked(7)) {
                val files = batch.map { n ->
                    resources.upload(AttachmentUpload(room, "资料-$n.txt", "text/plain"),
                        "附件内容 $n".encodeToByteArray())
                }
                val item = outbox.enqueue(room, "一批资料 ${batch.first()}", files)
                peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
            }
        }
        rule.waitUntil(45000) { model.ui.value.messages.count { it.media.size == 7 } == 6 }
        val first = runBlocking { history.files(query) }
        checkSavedLimit(owner, query, checkNotNull(first.next))
        val next = runBlocking { history.files(query, checkNotNull(first.next)) }
        check(first.entries.size == 40 && next.entries.map { it.info.name } == listOf("资料-6.txt", "资料-7.txt"))
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        val anchor = first.entries[25].info.name
        waitFor(hasText(first.entries.first().info.name))
        rule.onNodeWithTag("file-list").performScrollToIndex(25)
        rule.onNodeWithText(anchor).assertIsDisplayed()
        tap("下一页")
        tap("资料-6.txt")
        tap("预览文本")
        waitFor(hasText("附件内容 6"))
        rotate()
        waitFor(hasText("附件内容 6"))
        tap("关闭预览")
        waitFor(hasText("预览文本"))
        scenario.recreate()
        waitFor(hasText("预览文本"))
        rule.onNodeWithText("预览文本").performClick()
        waitFor(hasText("附件内容 6"))
        val id = next.entries.first().message
        val row = model.ui.value.messages.single { it.id == id }
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        waitFor(hasText("没有匹配的文件"))
        rule.onNodeWithText("关闭预览").assertDoesNotExist()
        tap("上一页")
        waitFor(hasText(anchor))
        rule.onNodeWithText(anchor).assertIsDisplayed()
        rule.onNodeWithText("资料-6.txt").assertDoesNotExist()
    }
}
