package com.composeim.network

import com.composeim.protocol.InvalidFrame
import java.io.IOException
import javax.net.ssl.SSLHandshakeException
import javax.net.ssl.SSLPeerUnverifiedException
import kotlin.random.Random
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive

/** Temporary failure in a prerequisite for opening a realtime connection. */
class ConnectionPrerequisiteUnavailable(val retryAfterSeconds: Long?, cause: Exception) :
    IOException("Connection prerequisite unavailable", cause)

/** Retry transport interruptions only. A successful minute resets the exponential backoff. */
class ReconnectLoop(
    private val nanoTime: () -> Long = System::nanoTime,
    private val random: Random = Random.Default,
) {
    suspend fun run(connect: suspend () -> Unit) {
        var window = 1000L
        while (true) {
            currentCoroutineContext().ensureActive()
            val started = nanoTime()
            val minimum = try {
                connect()
                return
            } catch (failure: IOException) {
                when (failure) {
                    is InvalidFrame, is SSLHandshakeException, is SSLPeerUnverifiedException -> throw failure
                    is ConnectionPrerequisiteUnavailable -> (failure.retryAfterSeconds ?: 0L).coerceIn(0L, 86400L) * 1000L
                    is ServerFailure -> if (failure.retryable) failure.retryAfterSeconds * 1000 else throw failure
                    else -> 0L
                }
            }
            if (nanoTime() - started >= 60_000_000_000L) window = 1000
            delay(maxOf(minimum, random.nextLong(window / 2, window + 1)))
            window = minOf(window * 2, 30000L)
        }
    }
}
