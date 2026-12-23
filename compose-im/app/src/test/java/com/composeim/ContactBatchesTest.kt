package com.composeim

import com.composeim.client.AccountFailure
import com.composeim.client.ProfileResult
import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.take
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test

class ContactBatchesTest {
    private val ids = (0L..250L).map { UUID(0, it) }

    @Test fun failedMiddleBatchDoesNotBlockTailAndOnlyTransientKeysRepeat() = runTest {
        val requested = mutableListOf<List<UUID>>()
        val pages = contactBatches(ids + ids.first()) { batch ->
            requested.add(batch.toList())
            if (requested.size == 2) throw IOException()
            batch.associateWith { if (it == ids.first() && requested.size == 1) ProfileResult.Retry
                else ProfileResult.Unavailable }
        }.toList()
        assertEquals(listOf(100, 100, 51, 100, 1), pages.map { it.size })
        assertEquals(ids, requested.take(3).flatten())
        assertEquals(listOf(ids.first()) + ids.subList(100, 200), requested.drop(3).flatten())
        assertTrue(pages[1].values.all { it == ProfileResult.Retry })
        assertTrue(pages.drop(2).flatMap { it.values }.all { it == ProfileResult.Unavailable })
    }

    @Test fun persistentOutageStopsAfterSecondAttempt() = runTest {
        val pages = contactBatches(ids.take(1)) { throw AccountFailure(503, null, null) }.toList()
        assertEquals(List(2) { mapOf(ids.first() to ProfileResult.Retry) }, pages)
    }

    @Test fun hardFailuresAndCancellationPropagateWithoutRetry() = runTest {
        for (failure in listOf(InvalidFrame("bad key"), AccountFailure(403, null, null),
            AccountFailure(429, 10, null), AccountFailure(503, 5, null), CancellationException())) {
            var calls = 0
            val error = runCatching { contactBatches(ids) { calls++; throw failure }.collect() }.exceptionOrNull()
            assertSame(failure, error)
            assertEquals(1, calls)
        }
    }

    @Test fun collectorCanStopBeforeNextRequest() = runTest {
        var calls = 0
        contactBatches(ids) { batch ->
            calls++
            batch.associateWith { ProfileResult.Unavailable }
        }.take(1).collect()
        assertEquals(1, calls)
    }
}
