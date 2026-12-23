package com.composeim.media.range

import java.io.IOException

/** HTTP Range uses an inclusive end. Storage and loaders use half-open Span values. */
sealed interface ByteRange {
    data object None : ByteRange
    data class Bounded(val start: ULong, val end: ULong) : ByteRange
    data class OpenEnded(val start: ULong) : ByteRange
    data class Suffix(val length: ULong) : ByteRange
    data class Unsupported(val header: String) : ByteRange

    companion object {
        fun parse(header: String?): ByteRange {
            val text = header?.trim() ?: return None
            if (!text.startsWith("bytes=")) return None
            val value = text.substring(6)
            val dash = value.indexOf('-')
            if (dash < 0 || ',' in value) return Unsupported(text)
            val right = value.substring(dash + 1)
            if (dash == 0) return right.toULongOrNull()?.takeIf { it > 0uL }?.let(::Suffix) ?: Unsupported(text)
            val start = value.substring(0, dash).toULongOrNull() ?: return Unsupported(text)
            if (right.isEmpty()) return OpenEnded(start)
            val end = right.toULongOrNull() ?: return Unsupported(text)
            return if (end >= start) Bounded(start, end) else Unsupported(text)
        }
    }
}

data class Span(val start: Long, val end: Long) {
    init { require(start >= 0 && end >= start) }
    val size get() = end - start
}

class FragmentSet(initial: Iterable<Span> = emptyList()) {
    private val fragments = ArrayList<Span>()

    init { initial.sortedBy { it.start }.forEach(::insert) }

    fun insert(span: Span) {
        if (span.size == 0L) return
        val index = fragments.binarySearch { it.end.compareTo(span.start) }.let { if (it < 0) -it - 1 else it }
        var start = span.start
        var end = span.end
        var next = index
        while (next < fragments.size && fragments[next].start <= end) {
            val part = fragments[next++]
            start = minOf(start, part.start)
            end = maxOf(end, part.end)
        }
        fragments.subList(index, next).clear()
        fragments.add(index, Span(start, end))
    }

    operator fun contains(span: Span) = span.size == 0L ||
        fragments.any { it.start <= span.start && it.end >= span.end }

    fun missing(request: Span): List<Span> = buildList {
        var cursor = request.start
        for (part in fragments) {
            if (part.start >= request.end || cursor >= request.end) break
            if (part.end <= cursor) continue
            if (part.start > cursor) add(Span(cursor, part.start))
            cursor = part.end
        }
        if (cursor < request.end) add(Span(cursor, request.end))
    }
}

class InvalidPartialResponse : IOException("Invalid partial response")

fun validatePartialResponse(
    status: Int,
    contentRange: String?,
    encoding: String?,
    contentLength: Long?,
    requested: Span,
    total: Long,
) {
    if (status != 206 || requested.size == 0L || requested.end > total ||
        contentRange != "bytes ${requested.start}-${requested.end - 1}/$total" ||
        (encoding != null && !encoding.equals("identity", ignoreCase = true)) ||
        (contentLength != null && contentLength != requested.size)
    ) throw InvalidPartialResponse()
}
