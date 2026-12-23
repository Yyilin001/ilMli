package com.composeim

import android.app.Service
import android.content.Intent
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.os.RemoteException
import androidx.core.graphics.createBitmap
import kotlin.math.roundToInt

private const val MAX_EDGE = 2048

/** Only a read-only, anonymous document descriptor crosses into this isolated process. */
class PdfPageService : Service() {
    private val endpoint = object : IPdfPage.Stub() {
        override fun render(document: ParcelFileDescriptor, pageIndex: Int, result: IPdfResult) {
            try {
                document.use {
                    PdfRenderer(it).use { pdf ->
                        require(pageIndex in 0 until pdf.pageCount)
                        pdf.openPage(pageIndex).use { page ->
                            require(page.width > 0 && page.height > 0)
                            val scale = MAX_EDGE.toDouble() / maxOf(page.width, page.height)
                            val width = (page.width * scale).roundToInt().coerceIn(1, MAX_EDGE)
                            val height = (page.height * scale).roundToInt().coerceIn(1, MAX_EDGE)
                            val image = createBitmap(width, height)
                            try {
                                image.eraseColor(Color.WHITE)
                                page.render(image, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                result.ready(pdf.pageCount, image)
                            } finally { image.recycle() }
                        }
                    }
                }
            } catch (_: Exception) {
                try { result.failed() } catch (_: RemoteException) { /* Viewer already closed. */ }
            }
        }
    }

    override fun onBind(intent: Intent): IBinder = endpoint
}
