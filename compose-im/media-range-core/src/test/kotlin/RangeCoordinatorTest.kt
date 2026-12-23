package com.composeim.media.range

import kotlinx.coroutines.*
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException

class RangeCoordinatorTest {
    private fun bytes(span: Span) = ByteArray(span.size.toInt()) { (span.start + it).toByte() }

    @Test fun parseAndMerge() {
        assertEquals(ByteRange.Bounded(1u, 3u), ByteRange.parse(" bytes=1-3 "))
        assertEquals(ByteRange.OpenEnded(8u), ByteRange.parse("bytes=8-"))
        assertEquals(ByteRange.Suffix(16u), ByteRange.parse("bytes=-16"))
        assertEquals(ByteRange.None, ByteRange.parse(null))
        for (value in listOf("-0", "3-1", "0-2,4-", "18446744073709551616-")) {
            assertTrue(ByteRange.parse("bytes=$value") is ByteRange.Unsupported)
        }
        val set = FragmentSet(listOf(Span(8, 9), Span(3, 6), Span(1, 4)))
        assertEquals(listOf(Span(0, 1), Span(6, 8), Span(9, 10)), set.missing(Span(0, 10)))
        assertTrue(set.missing(Span(7, 7)).isEmpty())
        set.insert(Span(6, 8))
        assertTrue(Span(1, 9) in set)
        assertFalse(Span(0, 9) in set)
    }

    @Test fun strictPartialResponse() {
        fun validate(status: Int = 206, range: String = "bytes 1-2/4", encoding: String? = null, n: Long? = 2) =
            validatePartialResponse(status, range, encoding, n, Span(1, 3), 4)
        validate()
        validate(encoding = "IDENTITY", n = null)
        assertThrows(InvalidPartialResponse::class.java) { validate(200) }
        assertThrows(InvalidPartialResponse::class.java) { validate(range = "bytes 1-2/3") }
        assertThrows(InvalidPartialResponse::class.java) { validate(encoding = "gzip") }
        assertThrows(InvalidPartialResponse::class.java) { validate(n = 1) }
    }

    @Test fun clippedTailAndShutdown() = runTest {
        val coordinator = RangeCoordinator<String>(this)
        val loads = mutableListOf<Span>()
        val output = mutableListOf<Byte>()
        coordinator.read("a", Span(2, 9), 9, 4, { loads.add(it); bytes(it) }) { output.addAll(it.toList()) }
        assertEquals(listOf(Span(0, 4), Span(4, 8), Span(8, 9)), loads)
        assertArrayEquals(bytes(Span(2, 9)), output.toByteArray())
        coordinator.shutdown()
        val error = runCatching { coordinator.prefetch("a", Span(0, 4), 4, 4, ::bytes) }.exceptionOrNull()
        assertTrue(error is IllegalStateException)
    }

    @Test fun overlappingPlaybackSurvivesPrefetchCancellation() = runTest {
        val coordinator = RangeCoordinator<String>(this)
        val loads = mutableListOf<Span>()
        val output = mutableListOf<Byte>()
        val gate = CompletableDeferred<Unit>()
        val started = CompletableDeferred<Unit>()
        suspend fun load(span: Span): ByteArray {
            loads.add(span)
            started.complete(Unit)
            gate.await()
            return bytes(span)
        }
        val preview = launch { coordinator.prefetch("a", Span(0, 4), 8, 4, ::load) }
        started.await()
        val playback = async(start = CoroutineStart.UNDISPATCHED) {
            coordinator.read("a", Span(2, 6), 8, 4, ::load) { output.addAll(it.toList()) }
        }
        preview.cancelAndJoin()
        gate.complete(Unit)
        playback.await()
        assertEquals(listOf(Span(0, 4), Span(4, 8)), loads)
        assertArrayEquals(bytes(Span(2, 6)), output.toByteArray())
    }

    @Test fun suspendedConsumerCannotScheduleAfterInvalidation() = runTest {
        val coordinator = RangeCoordinator<Int>(this)
        val gate = CompletableDeferred<Unit>()
        val consuming = CompletableDeferred<Unit>()
        var loads = 0
        val old = async {
            coordinator.read(1, Span(0, 8), 8, 4, { loads++; bytes(it) }) {
                consuming.complete(Unit)
                gate.await()
            }
        }
        consuming.await()
        coordinator.invalidate(1)
        coordinator.prefetch(1, Span(0, 2), 8, 4, ::bytes)
        gate.complete(Unit)
        old.join()
        assertTrue(old.isCancelled)
        assertEquals(1, loads)
    }

    @Test fun failedLoadsAreNotReused() = runTest {
        val coordinator = RangeCoordinator<Int>(this)
        suspend fun load(block: suspend (Span) -> ByteArray) =
            coordinator.prefetch(1, Span(0, 2), 8, 4, block)
        assertTrue(runCatching { load { ByteArray(3) } }.exceptionOrNull() is InvalidPartialResponse)
        val mismatch = IOException("checksum mismatch")
        assertSame(mismatch, runCatching { load { throw mismatch } }.exceptionOrNull())
        load(::bytes)
    }

    @Test fun lastCancellationDrainsWriterBeforeReuse() = runTest {
        val coordinator = RangeCoordinator<Int>(this)
        val started = CompletableDeferred<Unit>()
        var drained = false
        val old = launch {
            coordinator.prefetch(1, Span(0, 4), 4, 4) {
                started.complete(Unit)
                try { awaitCancellation() } finally {
                    withContext(NonCancellable) { delay(100); drained = true }
                }
            }
        }
        started.await()
        old.cancelAndJoin()
        coordinator.prefetch(1, Span(0, 4), 4, 4) {
            assertTrue(drained)
            bytes(it)
        }
    }
}
