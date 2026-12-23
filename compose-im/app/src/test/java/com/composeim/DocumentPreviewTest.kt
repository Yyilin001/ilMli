package com.composeim

import java.nio.BufferOverflowException
import java.nio.charset.CharacterCodingException
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class DocumentPreviewTest {
    @Test fun onlySupportedDocumentsOfferReading() {
        assertEquals(DocumentKind.PDF, documentKind("application/pdf", 1_000_000))
        assertEquals(DocumentKind.TEXT, documentKind("text/plain", 262144))
        assertNull(documentKind("text/plain", 262145))
        assertNull(documentKind("text/plain", 0))
        assertNull(documentKind("application/octet-stream", 16))
    }

    @Test fun removesBomAndPreservesEmptyLinesAndSplitUtf8() = runBlocking {
        val bytes = "\uFEFF第一行\r\n\r🌱\n".encodeToByteArray()
        val lines = readPreviewText(bytes.size.toLong()) { output ->
            bytes.forEach { output.write(it.toInt()) }
        }
        assertEquals(listOf("第一行", "", "🌱", ""), lines)
    }

    @Test fun rejectsMalformedOrIncompletePayloads() {
        fun read(count: Long, vararg data: Int) = runBlocking {
            readPreviewText(count) { it.write(ByteArray(data.size) { index -> data[index].toByte() }) }
        }
        assertThrows(CharacterCodingException::class.java) { read(2, 0xf0, 0x9f) }
        assertThrows(IllegalArgumentException::class.java) { read(2, 65, 0) }
        assertThrows(IllegalStateException::class.java) { read(3, 65, 66) }
        assertThrows(BufferOverflowException::class.java) { read(1, 65, 66) }
        assertThrows(IllegalArgumentException::class.java) { read(Long.MAX_VALUE) }
    }
}
