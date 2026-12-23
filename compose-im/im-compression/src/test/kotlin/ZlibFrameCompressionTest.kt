package com.composeim.compression

import com.composeim.compression.ZlibFrameCompression.compress
import com.composeim.compression.ZlibFrameCompression.decompress
import org.junit.Assert.*
import org.junit.Test
import kotlin.random.Random

class ZlibFrameCompressionTest {
    @Test fun swiftGoldenFrame() {
        val plain = "IM frame compression golden vector v20".encodeToByteArray()
        val hex = "7801f3f455482b4acc4d5548cecf2d284a2d2ececccf5348cfcf4949cd53284b4d2ec92f5228333200000f8f0dd8"
        val frame = hex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        assertArrayEquals(plain, decompress(frame, plain.size))
    }

    @Test fun multiBufferAndEmpty() {
        for (level in listOf(0, 1, 9)) for (size in listOf(0, 1, 8192, 32768)) {
            val bytes = Random(5).nextBytes(size)
            val budget = maxOf(1, size)
            assertArrayEquals(bytes, decompress(compress(bytes, budget, level), budget))
        }
    }

    private fun expect(reason: FrameError, operation: () -> Unit) {
        val failure = assertThrows(FrameCompressionException::class.java) { operation() }
        assertEquals(reason, failure.reason)
    }

    @Test fun boundsAndCorruption() {
        val bytes = ByteArray(4096)
        val frame = compress(bytes, bytes.size)
        expect(FrameError.INPUT_LIMIT) { compress(bytes, bytes.size - 1) }
        expect(FrameError.EXPANSION_LIMIT) { decompress(frame, bytes.size) }
        expect(FrameError.OUTPUT_LIMIT) { decompress(frame, bytes.size - 1, Int.MAX_VALUE) }
        assertArrayEquals(bytes, decompress(frame, bytes.size, Int.MAX_VALUE))
        for (n in frame.indices) {
            expect(FrameError.INVALID_PAYLOAD) { decompress(frame.copyOf(n), bytes.size, Int.MAX_VALUE) }
        }
        frame[0] = 0
        expect(FrameError.INVALID_PAYLOAD) { decompress(frame, bytes.size) }
        assertThrows(IllegalArgumentException::class.java) { compress(bytes, 0) }
        assertThrows(IllegalArgumentException::class.java) { compress(bytes, bytes.size, 10) }
        assertThrows(IllegalArgumentException::class.java) { decompress(frame, 1, 0) }
        assertThrows(IllegalArgumentException::class.java) { decompress(frame, 0) }
    }
}
