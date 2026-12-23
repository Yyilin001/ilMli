package com.composeim

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import java.nio.ByteBuffer
import org.junit.Assert.*
import org.junit.Test

class InviteDecoderTest {
    @Test fun readsRotatedPaddedFramesWithoutChangingBufferPosition() {
        val decoder = InviteDecoder()
        val value = "iim://group-invite?token=" + "x".repeat(43)
        val size = 384
        val stride = size + 19
        val matrix = QRCodeWriter().encode(value, BarcodeFormat.QR_CODE, size, size)
        val y = ByteBuffer.allocateDirect(7 + stride * (size - 1) + size)
        y.position(7)
        assertNull(decoder.read(size, size, stride, y))
        for (row in 0 until size) for (col in 0 until size) {
            y.put(7 + row * stride + col, if (matrix[row, size - col - 1]) 0 else -1)
        }
        assertEquals(value, decoder.read(size, size, stride, y))
        assertEquals(7, y.position())
    }
}
