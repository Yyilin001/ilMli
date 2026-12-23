package com.composeim

import androidx.compose.ui.text.input.TextFieldValue
import com.composeim.client.TextSpan
import com.composeim.client.TextStyleKind
import kotlinx.collections.immutable.ImmutableList
import kotlinx.collections.immutable.persistentListOf
import kotlinx.collections.immutable.toPersistentList

/** Ranges use UTF-16 offsets, just like Compose selections and the wire protocol. */
internal data class MessageDraft(
    val field: TextFieldValue = TextFieldValue(),
    val spans: ImmutableList<TextSpan> = persistentListOf(),
    val whole: TextStyleKind? = null,
    val url: String? = null,
    val handles: String = "",
    val reply: java.util.UUID? = null,
) {
    val text get() = field.text

    fun format(kind: TextStyleKind?, link: String? = null): MessageDraft {
        if (kind != null) TextSpan(0, 1, kind, link)
        val range = field.selection
        if (range.collapsed) return copy(whole = kind, url = link, spans = persistentListOf())
        val start = range.min
        val end = range.max
        val updated = buildList {
            for (span in outgoing()) {
                val stop = span.start + span.length
                if (stop <= start || span.start >= end || (kind != null && span.kind != kind)) {
                    add(span)
                } else {
                    if (span.start < start) add(span.copy(length = start - span.start))
                    if (stop > end) add(span.copy(start = end, length = stop - end))
                }
            }
            if (kind != null) add(TextSpan(start, end - start, kind, link))
        }.distinct()
        require(updated.size <= 100)
        return copy(whole = null, url = null, spans = updated.toPersistentList())
    }

    fun outgoing(): List<TextSpan> = if (whole == null || text.isEmpty()) spans
        else listOf(TextSpan(0, text.length, whole, url))

    fun update(next: TextFieldValue): MessageDraft {
        if (text == next.text || spans.isEmpty()) return copy(field = next)
        val after = next.text
        // Bound the common prefix by the caret to disambiguate edits inside repeated text.
        val prefix = minOf(field.selection.min, next.selection.min, text.commonPrefixWith(after).length)
        val suffix = minOf(text.length - prefix, after.length - prefix, text.commonSuffixWith(after).length)
        val oldEnd = text.length - suffix
        val delta = after.length - text.length
        val updated = spans.mapNotNull { span ->
            val stop = span.start + span.length
            when {
                stop <= prefix -> span
                span.start >= oldEnd -> span.copy(start = span.start + delta)
                else -> {
                    val start = minOf(span.start, prefix)
                    val end = maxOf(oldEnd, stop) + delta
                    if (start < end) span.copy(start = start, length = end - start) else null
                }
            }
        }.distinct()
        return copy(field = next, spans = updated.toPersistentList())
    }
}
