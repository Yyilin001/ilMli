package com.composeim.client

import com.composeim.search.SearchCursor
import com.composeim.search.SearchRequest
import com.composeim.search.SubstringSearchText
import com.composeim.search.TextRange
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.withContext

enum class HistoryFilter { TEXT, VISUAL, IMAGE, VIDEO, MEDIA, FILE, LINK, AUDIO }
data class HistoryHit(val room: UUID, val message: UUID, val text: String, val time: Long,
    val sender: UUID, val matches: List<TextRange> = emptyList())
data class HistoryPage(val hits: List<HistoryHit>, val more: Boolean, val truncated: Boolean = false)

internal data class HistoryContinuation(val before: Long, val membership: Long)
internal data class FilteredPage(val hits: List<HistoryHit>, val next: HistoryContinuation? = null)
internal data class HistorySelection(val filter: HistoryFilter, val from: Long, val through: Long, val sender: UUID?)

private val webLink = Regex("""https?://[^\s<>]+""", RegexOption.IGNORE_CASE)

private fun HistoryFilter.includes(kind: AttachmentKind): Boolean = when (this) {
    HistoryFilter.MEDIA -> true
    HistoryFilter.IMAGE -> kind == AttachmentKind.IMAGE || kind == AttachmentKind.ANIMATED_IMAGE
    HistoryFilter.VISUAL -> HistoryFilter.IMAGE.includes(kind) || kind == AttachmentKind.VIDEO
    HistoryFilter.VIDEO -> kind == AttachmentKind.VIDEO
    HistoryFilter.FILE -> kind == AttachmentKind.FILE
    HistoryFilter.AUDIO -> kind == AttachmentKind.AUDIO
    else -> false
}

internal fun RoomMessage.searchHit(room: UUID, filter: HistoryFilter, pattern: SubstringSearchText?): HistoryHit? {
    if (withdrawn) return null
    fun hit(body: String, ranges: List<TextRange>) =
        if (spans.any { it.kind == TextStyleKind.SPOILER }) HistoryHit(room, id, "[隐藏内容]", createdAtMillis, sender)
        else HistoryHit(room, id, body.ifBlank { if (call != null) "[通话]" else "[附件]" }, createdAtMillis, sender, ranges)
    if (filter == HistoryFilter.TEXT) {
        if (pattern == null) return hit(text, emptyList())
        for (field in sequenceOf(text) + attachments.values.asSequence().map { it.name }) {
            val ranges = pattern.matchingRanges(field)
            if (ranges.isNotEmpty()) return hit(field, ranges)
        }
        return null
    }
    val labels = when (filter) {
        HistoryFilter.LINK -> spans.mapNotNull { it.url } + webLink.findAll(text).map { it.value }
        else -> attachments.values.filter { filter.includes(it.kind) }.map { it.name }
    }
    if (labels.isEmpty()) return null
    // Keep each field independent. A match must never span the display separator.
    val parts = (listOf(text) + labels.filterNot { text.contains(it) }).filter { it.isNotBlank() }.distinct()
    val ranges = mutableListOf<TextRange>()
    val body = buildString {
        for (part in parts) {
            if (isNotEmpty()) append(" · ")
            val offset = length
            pattern?.matchingRanges(part)?.forEach { ranges.add(TextRange(offset + it.location, it.length)) }
            append(part)
        }
    }
    if (pattern != null && ranges.isEmpty()) return null
    return hit(body, ranges)
}

/** Collect one page at a time. Suspending the collector keeps the cursor on its owning index. */
fun RoomHistory.searchPages(query: String, room: UUID?, filter: HistoryFilter,
    from: Long = Long.MIN_VALUE, through: Long = Long.MAX_VALUE, size: Int = 50,
    sender: UUID? = null): Flow<HistoryPage> = flow {
    require(size in 1..500 && from <= through)
    val phrase = query.trim()
    if (filter == HistoryFilter.TEXT && sender == null && phrase.isNotEmpty()) {
        val request = SearchRequest(phrase, room?.toString(), from, through, size)
        withSearch {
            var cursor: SearchCursor? = null
            do {
                val authors = mutableMapOf<String, UUID>()
                val page = validatedPage(request, cursor, maskSpoilers = true) { message, user -> authors[message] = user }
                cursor = page.next
                emit(HistoryPage(page.hits.map {
                    val doc = it.document
                    val field = if ("text" in it.matches) "text" else it.matches.keys.minOrNull() ?: "text"
                    HistoryHit(UUID.fromString(doc.group), UUID.fromString(doc.id), doc.fields.getValue(field), doc.timestamp,
                        authors.getValue(doc.id), it.matches[field].orEmpty())
                }, cursor != null, page.truncated))
            } while (cursor != null)
        }
        return@flow
    }
    if (filter == HistoryFilter.TEXT && sender == null && from == Long.MIN_VALUE && through == Long.MAX_VALUE) return@flow
    requireNotNull(room)
    val selection = HistorySelection(filter, from, through, sender)
    val pattern = withContext(Dispatchers.Default) {
        phrase.takeIf { it.isNotEmpty() }?.let { SubstringSearchText(it) }
    }
    var cursor: HistoryContinuation? = null
    do {
        val page = filteredPage(room, selection, cursor, size) { it.searchHit(room, filter, pattern) }
        cursor = page.next
        emit(HistoryPage(page.hits, cursor != null))
    } while (cursor != null)
}
