package com.composeim

import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.flow.toList
import org.junit.Test

class FavoriteTest : NativeUiFixture() {
    @Test fun searchAndPaging() = directChat {
        val labels = listOf("搜索示例 https://example.org", "搜索示例二")
        runBlocking {
            val outbox = MessageOutbox(context, sender)
            peer.withRealtime { session ->
                labels.forEach { text ->
                    val spans = if (text == labels.last()) listOf(TextSpan(0, 2, TextStyleKind.LINK, "https://example.net")) else emptyList()
                    check(outbox.deliver(session, outbox.enqueue(room, text, spans = spans)) is Delivery.Sent)
                }
            }
        }
        rule.waitUntil(20000) { model.ui.value.messages.size == 2 }
        val rows = model.ui.value.messages
        runBlocking {
            val history = RoomHistory(context, owner)
            for (filter in listOf(HistoryFilter.TEXT, HistoryFilter.LINK)) {
                val pages = history.searchPages("搜索", room, filter, size = 1).toList()
                check(pages.map { it.more } == listOf(true, false))
                check(pages.map { it.hits.single().message }.toSet() == rows.map { it.id }.toSet())
                check(history.searchPages("搜索", room, filter, through = 1).toList().single().hits.isEmpty())
            }
            val api = account.favorites(owner)
            val queue = FavoriteOutbox(context, owner)
            val ids = rows.map {
                val source = FavoriteSource(room, it.id, it.revision)
                val pending = queue.enqueue(source)
                val restarted = FavoriteOutbox(context, owner)
                check(restarted.enqueue(source) == pending)
                check(FavoriteOutbox(context, sender).pending().isEmpty())
                // A response lost after commit must not create a second snapshot.
                val committed = api.save(pending.id, source)
                check(restarted.deliver(api, pending) == committed)
                check(queue.pending().isEmpty())
                pending.id
            }
            val first = api.list(limit = 1)
            val second = api.list(checkNotNull(first.next), 1)
            check(second.next == null && setOf(first.items.single().id, second.items.single().id) == ids.toSet())
            queue.enqueueRemoval(ids.first())
            api.delete(ids.first())
            val restored = FavoriteOutbox(context, owner)
            check(restored.removals() == listOf(ids.first()))
            restored.remove(api, ids.first())
            check(queue.removals().isEmpty() && api.list().items.single().id == ids.last())
        }
        // Remove only this test account's derived index after paging has drained the import queue.
        val namespace = "rooms-${owner.user}-${owner.device}"
        val digest = java.security.MessageDigest.getInstance("SHA-256").digest(namespace.encodeToByteArray())
            .joinToString("") { "%02x".format(it) }
        val index = context.noBackupFilesDir.resolve("search-$digest.db")
        check(index.exists() && android.database.sqlite.SQLiteDatabase.deleteDatabase(index))
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        rule.onNodeWithTag("query").performTextInput("示例")
        for (label in labels) waitFor(hasText(label) and hasAnyAncestor(isDialog()))
        rule.onNode(hasText(labels.last()) and hasAnyAncestor(isDialog())).performClick()
        waitFor(hasTestTag("message"))
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("链接")
        tap("按月份筛选")
        waitFor(hasText(labels.first()))
        tap("上个月")
        waitFor(hasText("未找到本地消息"))
        tap("清除月份")
        rule.onNodeWithTag("query").performTextInput("example.net")
        val target = hasText("https://example.net", substring = true) and hasAnyAncestor(isDialog())
        waitFor(target)
        rule.onNode(target).performClick()
        waitFor(hasTestTag("message"))
    }

    @Test fun filterBySenderWithoutKeepingKeyword() = directChat {
        val otherText = "对方消息 ＡＢＣ"
        val mine = "本人消息 abc"
        runBlocking {
            val outbox = MessageOutbox(context, sender)
            peer.withRealtime { session ->
                for (text in listOf(otherText, "其他内容")) {
                    check(outbox.deliver(session, outbox.enqueue(room, text)) is Delivery.Sent)
                }
            }
        }
        waitFor(hasText(otherText))
        rule.onNodeWithTag("message").performTextInput(mine)
        rule.onNodeWithContentDescription("发送").performClick()
        rule.waitUntil(20000) { model.ui.value.messages.size == 3 }
        val mineID = model.ui.value.messages.single { it.text == mine }.id
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        val dialog = hasAnyAncestor(isDialog())
        val field = rule.onNodeWithTag("query")
        field.performTextInput("abc")
        waitFor(hasText(mine) and dialog)
        waitFor(hasText(otherText) and dialog)
        rule.onNode(hasText(otherText) and dialog).performTouchInput { longClick() }
        tap("只看此成员的消息")
        waitFor(hasText(otherText) and dialog)
        rule.onNode(hasText(mine) and dialog).assertDoesNotExist()
        rule.onNodeWithContentDescription("清除搜索").performClick()
        waitFor(hasText("其他内容") and dialog)
        rule.onNode(hasText(mine) and dialog).assertDoesNotExist()
        rule.onNodeWithTag("clear-history-sender").performClick()
        rule.onNode(hasText("其他内容") and dialog).assertDoesNotExist()
        tap("按月份筛选")
        waitFor(hasText(mine) and dialog)
        rule.onNodeWithTag("sender-menu-$mineID").performClick()
        tap("只看此成员的消息")
        waitFor(hasText("已按成员筛选 · 我"))
        waitFor(hasText(mine) and dialog)
        rule.onNode(hasText(otherText) and dialog).assertDoesNotExist()
        rule.onNodeWithTag("clear-history-sender").performClick()
        waitFor(hasText(otherText) and dialog)
    }

    @Test fun withdrawnSource() = directChat {
        val bytes = InstrumentationRegistry.getInstrumentation().context.assets.open("blink.gif").use { it.readBytes() }
        val text = "保存动图"
        val spans = listOf(TextSpan(0, 2, TextStyleKind.BOLD))
        runBlocking {
            val media = peer.resources(sender).upload(AttachmentUpload(room, "blink.gif", "image/gif"), bytes)
            val outbox = MessageOutbox(context, sender)
            val queued = outbox.enqueue(room, text, listOf(media), spans = spans)
            peer.withRealtime { check(outbox.deliver(it, queued) is Delivery.Sent) }
        }
        val bubble = hasText(text) and hasClickAction()
        waitFor(bubble)
        val row = model.ui.value.messages.single { it.text == text }
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        fun category(label: String) = rule.onNode(hasText(label) and hasAnyAncestor(hasTestTag("history-categories")))
            .performScrollTo().performClick()
        rule.onNodeWithTag("query").performTextInput("ＢＬＩＮＫ")
        waitFor(hasText("blink.gif") and hasAnyAncestor(isDialog()))
        rule.onNodeWithContentDescription("清除搜索").performClick()
        category("视频")
        waitFor(hasText("未找到本地消息"))
        category("图片")
        waitFor(hasText("保存动图 · blink.gif"))
        category("所有媒体")
        waitFor(hasText("保存动图 · blink.gif"))
        category("图片与视频")
        rule.onNodeWithTag("query").performTextInput("BLINK")
        tap("保存动图 · blink.gif")
        waitFor(bubble)
        rule.onNode(bubble).performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.OnLongClick)
        tap("收藏")
        waitFor(hasText("已收藏"))
        val saved = runBlocking { account.favorites(owner).list().items.single() }
        check(saved.spans == spans)
        val local = PersonalSync(context, owner)
        rule.waitUntil(15000) { runBlocking { local.savedMessages() } == listOf(saved) }
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, row.id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        rule.waitUntil(20000) { model.ui.value.messages.any { it.id == row.id && it.withdrawn } }
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        rule.onNodeWithTag("query").performTextInput("blink.gif")
        waitFor(hasText("未找到本地消息"))
        rule.onNodeWithContentDescription("清除搜索").performClick()
        tap("图片与视频")
        waitFor(hasText("未找到本地消息"))
        fun back() = rule.onNodeWithContentDescription("返回").performClick()
        rule.onNode(hasContentDescription("返回") and hasAnyAncestor(isDialog())).performClick()
        waitFor(hasTestTag("message"))
        back()
        tap("我的")
        tap("收藏")
        tap(text)
        waitFor(hasText("收藏详情"))
        tap("查看图片")
        waitFor(hasContentDescription("附件动图"))
        rule.onNodeWithContentDescription("关闭预览").performClick()
        val attachment = saved.attachments.single()
        val output = ByteArrayOutputStream()
        runBlocking { account.resources(owner).downloadFavoriteTo(saved.id, attachment.media) { output } }
        check(output.toByteArray().contentEquals(bytes))
        tap("定位原消息")
        waitFor(hasText("原消息已撤回"))
        back()
        waitFor(hasText("收藏详情"))
        back()
        waitFor(hasContentDescription("取消收藏"))
        rule.onNodeWithContentDescription("取消收藏").performClick()
        tap("确认")
        waitFor(hasText("暂无收藏"))
        rule.waitUntil(15000) { runBlocking { local.savedMessages() }.isEmpty() }
        val rejected = runBlocking { FavoriteOutbox(context, owner).enqueue(saved.source) }
        rule.runOnIdle { model.retryFavorites() }
        waitFor(hasText("未能收藏，原消息已变化、不可用或过大"))
        check(runBlocking { FavoriteOutbox(context, owner).pending().single() } == rejected.copy(failed = true))
        tap("移除")
        waitFor(hasText("暂无收藏"))
        runBlocking {
            val denied = runCatching {
                account.resources(owner).downloadFavoriteTo(saved.id, attachment.media) { error("Unauthorized output") }
            }.exceptionOrNull()
            check(denied is AccountFailure && denied.status in listOf(403, 404)) { "Expected denial, got $denied" }
        }
    }
}
