package com.composeim.media.range

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.joinAll

/** The key identifies an immutable authenticated resource within one account.
 * Loaders must validate block integrity before publishing bytes. No persistent cache is owned here.
 */
class RangeCoordinator<K : Any>(private val scope: CoroutineScope) {
    private data class Block<K>(val key: K, val span: Span)
    private class Flight(val task: Deferred<Result<ByteArray>>) {
        var readers = 0
        var draining = false
    }

    private val lock = Any()
    private val flights = mutableMapOf<Block<K>, Flight>()
    private val readers = mutableMapOf<K, MutableSet<Any>>()
    private var closed = false

    suspend fun read(
        key: K,
        range: Span,
        length: Long,
        blockSize: Int,
        load: suspend (Span) -> ByteArray,
        consume: suspend (ByteArray) -> Unit,
    ) {
        require(range.end <= length && blockSize > 0)
        currentCoroutineContext().ensureActive()
        val token = Any()
        synchronized(lock) {
            check(!closed) { "Coordinator closed" }
            readers.getOrPut(key) { mutableSetOf() }.add(token)
        }
        try {
            var offset = range.start
            while (offset < range.end) {
                val start = offset - offset % blockSize
                val end = start + minOf(length - start, blockSize.toLong())
                val block = Block(key, Span(start, end))
                val bytes = awaitBlock(block, token, load)
                val next = minOf(end, range.end)
                currentCoroutineContext().ensureActive()
                synchronized(lock) { validate(key, token) }
                consume(bytes.copyOfRange((offset - start).toInt(), (next - start).toInt()))
                currentCoroutineContext().ensureActive()
                synchronized(lock) { validate(key, token) }
                offset = next
            }
        } finally {
            synchronized(lock) {
                val set = readers[key]
                if (set != null && set.remove(token) && set.isEmpty()) readers.remove(key)
            }
        }
    }

    suspend fun prefetch(key: K, range: Span, length: Long, blockSize: Int, load: suspend (Span) -> ByteArray) =
        read(key, range, length, blockSize, load) {}

    private fun validate(key: K, token: Any) {
        if (readers[key]?.contains(token) != true) throw CancellationException("Reader invalidated")
    }

    private suspend fun awaitBlock(block: Block<K>, token: Any, load: suspend (Span) -> ByteArray): ByteArray {
        while (true) {
            currentCoroutineContext().ensureActive()
            val flight: Flight
            val waitForDrain: Boolean
            synchronized(lock) {
                validate(block.key, token)
                flight = flights.getOrPut(block) {
                    Flight(scope.async(start = CoroutineStart.LAZY) {
                        // Return loader failures to readers without cancelling unrelated account work.
                        try {
                            val bytes = load(block.span)
                            if (bytes.size.toLong() != block.span.size) throw InvalidPartialResponse()
                            Result.success(bytes)
                        } catch (cancel: CancellationException) {
                            throw cancel
                        } catch (failure: Exception) {
                            Result.failure(failure)
                        }
                    })
                }
                waitForDrain = flight.draining
                if (!waitForDrain) flight.readers++
            }
            if (waitForDrain) {
                flight.task.join()
                synchronized(lock) { flights.remove(block, flight) }
                continue
            }
            try {
                return flight.task.await().getOrThrow()
            } finally {
                val cancel = synchronized(lock) {
                    flight.readers--
                    if (flight.task.isCompleted) {
                        flights.remove(block, flight)
                        false
                    } else if (flight.readers == 0) {
                        flight.draining = true
                        true
                    } else false
                }
                if (cancel) {
                    flight.task.invokeOnCompletion { synchronized(lock) { flights.remove(block, flight) } }
                    flight.task.cancel()
                }
            }
        }
    }

    suspend fun invalidate(key: K) = drain(key)
    suspend fun shutdown() = drain(null)

    private suspend fun drain(key: K?) {
        val stale = synchronized(lock) {
            if (key == null) {
                closed = true
                readers.clear()
            } else readers.remove(key)
            flights.filterKeys { key == null || it.key == key }.also { selected ->
                selected.values.forEach { it.draining = true }
            }
        }
        stale.values.forEach { it.task.cancel() }
        stale.values.map { it.task }.joinAll()
        synchronized(lock) { stale.forEach { (block, flight) -> flights.remove(block, flight) } }
    }
}
