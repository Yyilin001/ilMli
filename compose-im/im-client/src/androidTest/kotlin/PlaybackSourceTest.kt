package com.composeim.client

import java.io.IOException
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.*
import org.junit.Assert.*
import org.junit.Test

class PlaybackSourceTest {
    @Test fun randomAccessCacheAndRevocation() {
        val fetched = mutableListOf<Long>()
        var signedIn = true
        val length = BLOCK * 4L + 7
        val source = PlaybackSource(length, { signedIn }) { span ->
            fetched.add(span.start)
            ByteArray(span.size.toInt()) { (span.start / BLOCK).toByte() }
        }
        source.use {
            val buffer = ByteArray(16)
            assertEquals(9, it.readAt(length - 9, buffer, 3, 13))
            assertArrayEquals(byteArrayOf(3, 3, 4, 4, 4, 4, 4, 4, 4), buffer.copyOfRange(3, 12))
            assertEquals(0, it.readAt(0, buffer, 0, 0))
            assertEquals(-1, it.readAt(Long.MAX_VALUE, buffer, 0, 1))
            assertThrows(IOException::class.java) { it.readAt(0, buffer, 15, 2) }
            for (index in listOf(3, 0, 1, 4)) assertEquals(1, it.readAt(index * BLOCK.toLong(), buffer, 0, 1))
            assertEquals(listOf(3L, 4L, 0L, 1L, 4L), fetched.map { start -> start / BLOCK })
            signedIn = false
            assertThrows(IOException::class.java) { it.readAt(length - 1, buffer, 0, 1) }
        }
    }

    @Test fun concurrentReadersAndClose() = runBlocking {
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        val loading = CompletableDeferred<Unit>()
        val calls = AtomicInteger()
        val source = PlaybackSource(BLOCK * 2L, { true }) { span ->
            calls.incrementAndGet()
            if (span.start == 0L) {
                entered.complete(Unit)
                release.await()
                ByteArray(BLOCK) { 1 }
            } else {
                loading.complete(Unit)
                awaitCancellation()
            }
        }
        fun read(at: Long) = async(Dispatchers.IO) {
            runCatching { source.readAt(at, ByteArray(1), 0, 1) }
        }
        try {
            withTimeout(5000) {
                val readers = List(8) { read(it.toLong()) }
                entered.await()
                release.complete(Unit)
                readers.forEach { assertEquals(1, it.await().getOrThrow()) }
                assertEquals(1, calls.get())
                val reader = read(BLOCK.toLong())
                loading.await()
                source.close()
                assertTrue(reader.await().exceptionOrNull() is IOException)
            }
        } finally { source.close() }
    }
}
