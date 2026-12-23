package com.composeim

import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import com.composeim.client.*
import java.util.UUID
import kotlinx.collections.immutable.toPersistentList
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

private fun MessageDraft.encode(): String = JSONObject().apply {
    put("text", text)
    put("start", field.selection.start)
    put("end", field.selection.end)
    put("handles", handles)
    put("reply", reply?.toString())
    put("whole", whole?.name)
    put("url", url)
    put("spans", JSONArray().apply {
        for (span in spans) put(JSONObject().put("start", span.start).put("length", span.length)
            .put("kind", span.kind.name).put("url", span.url))
    })
}.toString()

private fun decodeDraft(encoded: String): MessageDraft = with(JSONObject(encoded)) {
    fun JSONObject.optional(key: String) = if (isNull(key)) null else getString(key)
    val text = getString("text")
    val range = TextRange(getInt("start"), getInt("end"))
    require(range.max <= text.length)
    val items = getJSONArray("spans")
    require(items.length() <= 100)
    val spans = List(items.length()) { index ->
        with(items.getJSONObject(index)) {
            TextSpan(getInt("start"), getInt("length"), TextStyleKind.valueOf(getString("kind")), optional("url"))
                .also { require(it.start + it.length <= text.length) }
        }
    }
    val whole = optional("whole")?.let(TextStyleKind::valueOf)
    val url = optional("url")
    if (whole != null) TextSpan(0, 1, whole, url)
    MessageDraft(TextFieldValue(text, range), spans.toPersistentList(), whole, url, getString("handles"),
        optional("reply")?.let(UUID::fromString))
}

private val MessageDraft.empty get() = text.isEmpty() && handles.isEmpty() && reply == null && whole == null

/** Main-thread state for a single authenticated installation. Only settled editor state goes to disk. */
internal class ChatMemory(private val outbox: MessageOutbox) {
    private data class Entry(val version: UUID, val draft: MessageDraft)
    private val drafts = mutableStateMapOf<UUID, Entry>()
    private val positions = mutableMapOf<UUID, ReadingPosition>()
    private val pending = mutableMapOf<UUID, Job>()
    private val writes = Mutex()

    suspend fun restore() {
        val entries = withContext(Dispatchers.IO) {
            outbox.drafts().mapNotNull { (room, record) ->
                val value = try { decodeDraft(record.content) } catch (_: Exception) {
                    outbox.saveDraft(room, null)
                    return@mapNotNull null
                }
                room to Entry(record.version, value)
            }
        }
        drafts.putAll(entries)
        positions.putAll(outbox.readingPositions())
    }

    fun draft(room: UUID) = drafts[room]?.draft ?: MessageDraft()
    fun version(room: UUID, value: MessageDraft) = drafts[room]?.takeIf { it.draft == value }?.version
    fun position(room: UUID) = positions[room]
    fun hasDraft(room: UUID) = drafts[room]?.draft?.empty == false

    fun edit(room: UUID, next: MessageDraft, launch: (suspend () -> Unit) -> Job?) {
        val previous = drafts[room]
        if (previous?.draft == next) return
        // A cursor move or an IME composition change is not a new message.
        val version = previous?.takeIf { it.draft.text == next.text && it.draft.copy(field = next.field) == next }
            ?.version ?: UUID.randomUUID()
        val entry = Entry(version, next)
        drafts[room] = entry
        pending.remove(room)?.cancel()
        launch {
            delay(180)
            writes.withLock { if (drafts[room] === entry) persist(room, entry) }
            if (drafts[room] === entry) pending.remove(room)
        }?.let { pending[room] = it }
    }

    private suspend fun persist(room: UUID, entry: Entry) {
        val record = if (entry.draft.empty) null else withContext(Dispatchers.Default) {
            DraftRecord(entry.version, entry.draft.encode())
        }
        outbox.saveDraft(room, record)
    }

    suspend fun flush(room: UUID) {
        val entry = drafts[room] ?: return
        pending.remove(room)?.cancel()
        writes.withLock {
            if (drafts[room] === entry) {
                persist(room, entry)
                if (drafts[room] === entry && entry.draft.empty) drafts.remove(room)
            }
        }
    }

    suspend fun enqueue(room: UUID, version: UUID?, send: suspend () -> Unit) {
        if (version == null) return send()
        writes.withLock {
            val entry = drafts[room]
            if (entry?.version == version) {
                pending.remove(room)?.cancel()
                persist(room, entry)
            }
            send()
            if (drafts[room]?.version == version) {
                pending.remove(room)?.cancel()
                drafts.remove(room)
            }
        }
    }

    suspend fun rememberPosition(room: UUID, value: ReadingPosition?) {
        if (positions[room] == value) return
        if (value == null) positions.remove(room) else positions[room] = value
        writes.withLock { if (positions[room] == value) outbox.savePosition(room, value) }
    }

    suspend fun clear() {
        drafts.clear()
        positions.clear()
        outbox.clearEditorState()
    }
}
