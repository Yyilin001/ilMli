package com.composeim.network

import com.composeim.protocol.InvalidFrame
import java.io.EOFException
import kotlinx.coroutines.*
import kotlinx.coroutines.test.*
import org.junit.Assert.*
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ReconnectLoopTest {
    @Test fun honorsServerDelayAndStopsAtProtocolError() = runTest {
        val times = mutableListOf<Long>()
        val error = runCatching {
            ReconnectLoop({ currentTime * 1000000 }).run {
                times.add(currentTime)
                when (times.size) {
                    1 -> throw EOFException()
                    2 -> throw ServerFailure("BUSY", true, 5, 0u)
                    else -> throw InvalidFrame("mismatch")
                }
            }
        }.exceptionOrNull()
        assertTrue(error is InvalidFrame)
        assertEquals(3, times.size)
        assertTrue(times[1] in 500..1000)
        assertEquals(5000L, times[2] - times[1])
    }

    @Test fun cancellationDuringBackoffStopsReconnect() = runTest {
        var attempts = 0
        val owner = launch { ReconnectLoop().run { attempts++; throw EOFException() } }
        runCurrent()
        owner.cancelAndJoin()
        advanceUntilIdle()
        assertEquals(1, attempts)
    }
}
