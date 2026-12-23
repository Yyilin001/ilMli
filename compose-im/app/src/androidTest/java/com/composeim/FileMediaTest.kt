package com.composeim

import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import kotlinx.coroutines.runBlocking
import org.junit.Test

class FileMediaTest : NativeUiFixture() {
    @Test fun textPreviewDisappearsOnWithdrawal() = directChat {
        val text = "这是一份聊天文件。\r\n第二行 🌱"
        val id = runBlocking {
            val file = peer.resources(sender).upload(AttachmentUpload(room, "说明.txt", "text/plain"),
                text.encodeToByteArray())
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "文本附件", listOf(file))
            peer.withRealtime { (outbox.deliver(it, item) as Delivery.Sent).message }
        }
        waitFor(hasText("文本附件"))
        val row = model.ui.value.messages.single { it.id == id }
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        tap("说明.txt")
        tap("预览文本")
        waitFor(hasText("这是一份聊天文件。"))
        rule.onNodeWithText("第二行 🌱").assertIsDisplayed()
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        waitFor(hasText("没有匹配的文件"))
        rule.onNodeWithText("第二行 🌱").assertDoesNotExist()
    }

    @Test fun directoryMediaRespectsRetentionAndWithdrawal() = directChat {
        val assets = InstrumentationRegistry.getInstrumentation().context.assets
        val id = runBlocking {
            val resources = peer.resources(sender)
            val audio = resources.upload(AttachmentUpload(room, "tone.m4a", "audio/x-m4a", durationMillis = 2000),
                assets.open("tone.m4a").use { it.readBytes() })
            val video = resources.upload(AttachmentUpload(room, "seek.mp4", "video/mp4", durationMillis = 12000),
                assets.open("seek.mp4").use { it.readBytes() })
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "两份附件", listOf(audio, video))
            peer.withRealtime { (outbox.deliver(it, item) as Delivery.Sent).message }
        }
        waitFor(hasText("两份附件"))
        val row = model.ui.value.messages.single { it.id == id }
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        tap("同步本会话文件")
        waitFor(hasText("刷新聊天文件"))
        tap("tone.m4a")
        tap("下载到本机")
        waitFor(hasText(" · 已缓存", substring = true))
        tap("tone.m4a")
        tap("播放")
        waitFor(hasTestTag("voice-waveform"))
        rule.waitUntil(10000) { id in model.ui.value.heard }
        tap("关闭音频")
        tap("查看原消息")
        waitFor(hasTestTag("message"))
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        tap("seek.mp4")
        tap("播放")
        waitFor(hasTestTag("video-rendered"))
        tap("关闭视频")
        tap("保留在本机")
        waitFor(hasText(" · 已保留", substring = true))
        tap("seek.mp4")
        tap("播放")
        waitFor(hasTestTag("video-rendered"))
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        waitFor(hasText("没有匹配的文件"))
        rule.onNodeWithText("关闭视频").assertDoesNotExist()
        rule.waitUntil(10000) {
            runBlocking { model.storage().originals }.let { it.retained == 0L && it.cached == 0L }
        }
    }
}
