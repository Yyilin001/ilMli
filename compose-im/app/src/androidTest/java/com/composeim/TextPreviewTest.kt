package com.composeim

import androidx.compose.ui.test.*
import androidx.lifecycle.Lifecycle
import com.composeim.client.*
import kotlinx.coroutines.runBlocking
import org.junit.Test

class TextPreviewTest : DocumentPreviewFixture() {
    @Test fun readingPositionSurvivesRotationAndBackground() = activityChat { scenario, rotate ->
        val text = (1..150).joinToString("\r\n") { "第 $it 行 🌱" }
        runBlocking {
            val file = peer.resources(sender).upload(AttachmentUpload(room, "阅读.txt", "text/plain"),
                ("\uFEFF" + text).encodeToByteArray())
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "阅读进度", listOf(file))
            peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
        }
        tap("查看文本")
        waitFor(hasText("第 1 行 🌱"))
        rule.onNode(hasScrollToIndexAction() and hasAnyAncestor(isDialog())).performScrollToIndex(72)
        waitFor(hasText("第 73 行 🌱"))
        rotate()
        waitFor(hasText("第 73 行 🌱"))
        rule.onNodeWithText("第 73 行 🌱").assertIsDisplayed()
        scenario.moveToState(Lifecycle.State.CREATED)
        scenario.moveToState(Lifecycle.State.RESUMED)
        waitFor(hasText("第 73 行 🌱"))
        rule.onNodeWithText("第 73 行 🌱").assertIsDisplayed()
        tap("关闭预览")
        waitFor(hasText("查看文本"))
        tap("查看文本")
        waitFor(hasText("第 1 行 🌱"))
        tap("关闭预览")
    }

    @Test fun savedTextRetainsIndependentAccess() =
        savedCopy("收藏.txt", "text/plain", "独立正文\r\n第二行".encodeToByteArray(), "查看文本") {
            waitFor(hasText("独立正文"))
            rule.onNodeWithText("第二行").assertIsDisplayed()
        }

    @Test fun invalidEncodingAndOversizedTextStillAllowSaving() = directChat {
        runBlocking {
            val files = peer.resources(sender)
            val invalid = files.upload(AttachmentUpload(room, "乱码.txt", "text/plain"), byteArrayOf(-1, -2, 65))
            val large = files.upload(AttachmentUpload(room, "大文件.txt", "text/plain"), ByteArray(262145) { 65 })
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "异常文本", listOf(invalid, large))
            peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
        }
        waitFor(hasText("异常文本"))
        rule.onAllNodesWithText("查看文本").assertCountEquals(1)
        tap("查看文本")
        waitFor(hasText("无法读取 UTF-8 文本，请重试或保存到设备后打开。"))
        tap("重试")
        waitFor(hasText("无法读取 UTF-8 文本，请重试或保存到设备后打开。"))
        tap("关闭预览")
        waitFor(hasText("保存附件 1"))
        rule.onNodeWithText("保存附件 2").assertIsEnabled()
    }
}
