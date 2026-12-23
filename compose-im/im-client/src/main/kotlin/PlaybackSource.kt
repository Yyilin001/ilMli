package com.composeim.client

import android.media.MediaDataSource
import android.util.LruCache
import com.composeim.media.range.RangeCoordinator
import com.composeim.media.range.Span
import java.io.IOException
import kotlinx.coroutines.*

/** Private to one open message. The codec invokes readAt on its own worker threads. */
internal class PlaybackSource(
    private val length: Long,
    private val authorized: () -> Boolean,
    private val fetch: suspend (Span) -> ByteArray,
) : MediaDataSource() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val ranges = RangeCoordinator<Unit>(scope)
    private val blocks = LruCache<Long, ByteArray>(3)

    override fun getSize() = length

    private fun checkAccess() {
        if (!scope.isActive || !authorized()) throw IOException("Playback access ended")
    }

    override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
        checkAccess()
        if (position < 0 || offset !in 0..buffer.size || size !in 0..(buffer.size - offset)) {
            throw IOException("Invalid playback range")
        }
        if (size == 0) return 0
        if (position >= length) return -1
        val end = position + minOf(size.toLong(), length - position)
        var cursor = position
        var output = offset
        while (cursor < end) {
            val start = cursor - cursor % BLOCK
            val next = minOf(end, start + BLOCK)
            val cached = blocks.get(start)
            if (cached != null) {
                cached.copyInto(buffer, output, (cursor - start).toInt(), (next - start).toInt())
            } else {
                try {
                    // Never give the decoder a signed URL. Misses share one verified load per block.
                    runBlocking {
                        scope.async {
                            ranges.read(Unit, Span(cursor, next), length, BLOCK, { span ->
                                blocks.get(span.start) ?: fetch(span).also { data ->
                                    ensureActive()
                                    synchronized(blocks) {
                                        checkAccess()
                                        blocks.put(span.start, data)
                                    }
                                }
                            }) { it.copyInto(buffer, output) }
                        }.await()
                    }
                } catch (error: Exception) {
                    throw IOException("Could not read video block", error)
                }
            }
            checkAccess()
            output += (next - cursor).toInt()
            cursor = next
        }
        return output - offset
    }

    override fun close() {
        scope.cancel()
        blocks.evictAll()
    }
}
