package com.composeim

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.*
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class OfferQueueTest {
    @Test fun laterRequestsCannotCancelAnOfferAfterSettingTheLocalDescription() = runTest {
        val send = CompletableDeferred<Unit>()
        val events = mutableListOf<String>()
        val request = queueOffers<Int?>(20, backgroundScope) { id ->
            events.add("set $id")
            if (id == 2) send.await()
            events.add("send $id")
        }
        request(1)
        advanceTimeBy(10)
        request(2)
        advanceTimeBy(19)
        assertTrue(events.isEmpty())
        advanceTimeBy(2)
        assertEquals(listOf("set 2"), events)
        request(3)
        request(null)
        advanceTimeBy(100)
        assertEquals(listOf("set 2"), events)
        send.complete(Unit)
        advanceTimeBy(25)
        assertEquals(listOf("set 2", "send 2", "set null", "send null"), events)
    }

    @Test fun closingTransportCancelsActiveAndPendingWork() = runTest {
        val events = mutableListOf<Int>()
        val request = queueOffers<Int>(20, backgroundScope) {
            events.add(it)
            try { awaitCancellation() } finally { events.add(-it) }
        }
        request(1)
        advanceTimeBy(25)
        request(2)
        backgroundScope.cancel()
        runCurrent()
        request(3)
        advanceTimeBy(50)
        assertEquals(listOf(1, -1), events)
    }
}
