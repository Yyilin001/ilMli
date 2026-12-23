package com.composeim

import android.graphics.Color
import android.graphics.pdf.PdfDocument
import androidx.compose.ui.test.*
import com.composeim.client.*
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.runBlocking
import org.junit.Test

class PdfPreviewTest : DocumentPreviewFixture() {
    @Test fun pagesSurviveRotationAndCloseOnWithdrawal() = activityChat { _, rotate ->
        val id = runBlocking {
            val file = peer.resources(sender).upload(AttachmentUpload(room, "示例.pdf", "application/pdf"), twoPagePdf())
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "文档附件", listOf(file))
            peer.withRealtime { (outbox.deliver(it, item) as Delivery.Sent).message }
        }
        waitFor(hasText("文档附件"))
        val row = model.ui.value.messages.single { it.id == id }
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        tap("示例.pdf")
        tap("预览 PDF")
        verifyPdfPage(1)
        rule.onNodeWithText("上一页").assertIsNotEnabled()
        tap("放大")
        tap("还原")
        tap("下一页")
        verifyPdfPage(2)
        rule.onNodeWithText("下一页").assertIsNotEnabled()
        rotate()
        verifyPdfPage(2)
        tap("上一页")
        verifyPdfPage(1)
        check(context.cacheDir.listFiles().orEmpty().none { it.name.startsWith("pdf-preview-") })
        runBlocking {
            check(peer.mutations(sender).submit(Mutation(sender.user, room, id, row.revision,
                MessageChange.Withdraw)) is MutationResult.Committed)
        }
        waitFor(hasText("没有匹配的文件"))
        rule.onNodeWithText("关闭预览").assertDoesNotExist()
    }

    @Test fun savedDocumentRetainsIndependentAccess() =
        savedCopy("收藏.pdf", "application/pdf", twoPagePdf(), "查看 PDF") {
            verifyPdfPage(1)
            tap("下一页")
            verifyPdfPage(2)
        }

    @Test fun malformedDocumentCanBeRetriedAndClosed() = directChat {
        runBlocking {
            val file = peer.resources(sender).upload(AttachmentUpload(room, "损坏.pdf", "application/pdf"),
                "%PDF-1.4 invalid".encodeToByteArray())
            val outbox = MessageOutbox(context, sender)
            val item = outbox.enqueue(room, "异常附件", listOf(file))
            peer.withRealtime { check(outbox.deliver(it, item) is Delivery.Sent) }
        }
        waitFor(hasText("异常附件"))
        rule.onNodeWithContentDescription("查找聊天记录").performClick()
        tap("聊天文件")
        tap("损坏.pdf")
        tap("预览 PDF")
        waitFor(hasText("无法预览 PDF，请重试或保存到设备后打开。"))
        tap("重试")
        waitFor(hasText("无法预览 PDF，请重试或保存到设备后打开。"))
        tap("关闭预览")
        waitFor(hasText("预览 PDF"))
        check(context.cacheDir.listFiles().orEmpty().none { it.name.startsWith("pdf-preview-") })
    }
}

internal fun twoPagePdf(blueFirst: Boolean = false): ByteArray {
    val pdf = PdfDocument()
    return try {
        val colors = listOf(Color.RED, Color.BLUE)
        (if (blueFirst) colors.reversed() else colors).forEachIndexed { index, color ->
            val page = pdf.startPage(PdfDocument.PageInfo.Builder(300, 400, index + 1).create())
            page.canvas.drawColor(color)
            pdf.finishPage(page)
        }
        ByteArrayOutputStream().also { pdf.writeTo(it) }.toByteArray()
    } finally { pdf.close() }
}
