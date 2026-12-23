package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import android.os.Bundle
import android.os.CancellationSignal
import com.composeim.protocol.wireUuid
import com.composeim.search.SubstringSearchText
import com.composeim.protocol.generated.MediaKind
import com.composeim.protocol.generated.RoomMessageAcceptedPayload
import java.util.UUID

enum class FileCategory { ALL, IMAGE, VIDEO, AUDIO, FILE }
data class FileQuery(val category: FileCategory = FileCategory.ALL, val name: String = "", val room: UUID? = null, val retainedOnly: Boolean = false)
data class ChatFile(val room: UUID, val message: UUID, val media: UUID, val createdAtMillis: Long, val info: AttachmentInfo, val retained: Boolean = false, val cached: Boolean = false, val automaticAttempted: Boolean = false, val sequence: Long = 0)
class FileCursor internal constructor(internal val owner: Identity, internal val query: FileQuery,
    internal val created: Long, internal val room: UUID, internal val sequence: Long, internal val ordinal: Int) {

    companion object {
        // Store the scope once. A restored cursor is only a seek position, never an access grant.
        fun savePath(path: List<FileCursor>): Bundle {
            val first = path.first()
            val values = LongArray(path.size * 5)
            path.forEachIndexed { index, cursor ->
                require(cursor.owner == first.owner && cursor.query == first.query)
                val start = index * 5
                values[start] = cursor.created
                values[start + 1] = cursor.room.mostSignificantBits
                values[start + 2] = cursor.room.leastSignificantBits
                values[start + 3] = cursor.sequence
                values[start + 4] = cursor.ordinal.toLong()
            }
            return Bundle().apply {
                putString("user", first.owner.user.toString())
                putString("device", first.owner.device.toString())
                putString("category", first.query.category.name)
                putString("name", first.query.name)
                putString("room", first.query.room?.toString())
                putBoolean("retained", first.query.retainedOnly)
                putLongArray("positions", values)
            }
        }

        fun restorePath(state: Bundle, owner: Identity, query: FileQuery): List<FileCursor>? {
            if (state.getString("user") != owner.user.toString() || state.getString("device") != owner.device.toString() ||
                state.getString("category") != query.category.name || state.getString("name") != query.name ||
                state.getString("room") != query.room?.toString() || state.getBoolean("retained") != query.retainedOnly) return null
            val values = state.getLongArray("positions") ?: return null
            if (values.isEmpty() || values.size % 5 != 0) return null
            return List(values.size / 5) { index ->
                val start = index * 5
                val room = UUID(values[start + 1], values[start + 2])
                val ordinal = values[start + 4]
                if (query.room != null && query.room != room || ordinal !in 0L..Int.MAX_VALUE.toLong()) return null
                FileCursor(owner, query, values[start], room, values[start + 3], ordinal.toInt())
            }
        }
    }
}
data class ChatFilePage(val entries: List<ChatFile>, val next: FileCursor?)

internal fun RoomMessageAcceptedPayload.attachmentMap() = mediaPresentationsList.associate { item ->
    val descriptor = item.resourceDescriptor
    item.mediaId.wireUuid() to AttachmentInfo(descriptor.displayName, item.contentType,
        item.byteCount, descriptor.thumbHash.takeIf { hash -> !hash.isEmpty },
        descriptor.durationMs.takeIf { duration -> duration in 1..2_678_400_000L },
        when (item.kind) {
            MediaKind.MEDIA_KIND_IMAGE -> AttachmentKind.IMAGE
            MediaKind.MEDIA_KIND_ANIMATED_IMAGE -> AttachmentKind.ANIMATED_IMAGE
            MediaKind.MEDIA_KIND_VIDEO -> AttachmentKind.VIDEO
            MediaKind.MEDIA_KIND_AUDIO -> AttachmentKind.AUDIO
            MediaKind.MEDIA_KIND_FILE -> AttachmentKind.FILE
            else -> AttachmentKind.UNKNOWN
        })
}

val AttachmentKind.category get() = when (this) {
    AttachmentKind.IMAGE, AttachmentKind.ANIMATED_IMAGE -> FileCategory.IMAGE
    AttachmentKind.VIDEO -> FileCategory.VIDEO
    AttachmentKind.AUDIO -> FileCategory.AUDIO
    AttachmentKind.FILE, AttachmentKind.UNKNOWN -> FileCategory.FILE
}

// A local message from an older server may carry media IDs without presentation hints.
private fun SQLiteDatabase.directoryHint(room: UUID, message: UUID, media: UUID, signal: CancellationSignal) =
    rawQuery("""SELECT r.name,r.type,r.size,r.thumb,r.duration,r.kind FROM remote_files r
        JOIN directory d ON r.room=d.room AND r.membership=d.membership
        WHERE r.room=? AND r.id=? AND r.media=?""",
        arrayOf(room.toString(), message.toString(), media.toString()), signal).use {
        if (!it.moveToFirst()) null else AttachmentInfo(it.getString(0), it.getString(1), it.getLong(2),
            if (it.isNull(3)) null else com.google.protobuf.ByteString.copyFrom(it.getBlob(3)),
            if (it.isNull(4)) null else it.getLong(4), AttachmentKind.valueOf(it.getString(5)))
    }

// The cursor points at the first unconsumed attachment. A page can split a message.
// Join the current directory on every read, including after an old cursor is restored.
internal fun SQLiteDatabase.filePage(owner: Identity, query: FileQuery, after: FileCursor?,
    limit: Int, signal: CancellationSignal, originals: LocalOriginals): ChatFilePage {
    require(limit in 1..200 && (after == null || (after.owner == owner && after.query == query)))
    val pattern = query.name.trim().takeIf { it.isNotEmpty() }?.let { SubstringSearchText(it) }
    execSQL("""CREATE INDEX IF NOT EXISTS message_files ON messages(created DESC, room DESC, seq DESC)
        WHERE withdrawn=0 AND media<>''""")
    val args = mutableListOf<String>()
    val sql = buildString {
        append("""SELECT m.created,m.room,m.seq,m.id,m.media,p.value,
            (SELECT group_concat(l.media) FROM local_originals l WHERE l.room=m.room AND l.id=m.id AND l.obsolete=0
                AND NOT EXISTS(SELECT 1 FROM automatic_files f WHERE f.room=l.room AND f.id=l.id AND f.media=l.media AND f.cached=1)),
            (SELECT group_concat(f.media) FROM automatic_files f WHERE f.room=m.room AND f.id=m.id AND f.cached=1),
            (SELECT group_concat(f.media) FROM automatic_files f WHERE f.room=m.room AND f.id=m.id)
            ,m.ordinal,m.name,m.type,m.size,m.kind,m.duration,m.thumb
            FROM file_sources m
            JOIN directory d ON d.room=m.room
            LEFT JOIN room_access a ON a.room=m.room
            LEFT JOIN presentation p ON p.room=m.room AND p.id=m.id
            WHERE NOT EXISTS(SELECT 1 FROM file_denials x WHERE x.room=m.room)
            AND (m.membership IS NULL OR m.membership=d.membership) AND (a.room IS NULL OR (a.member=1 AND a.revision<=d.membership))""")
        if (query.retainedOnly) append(" AND EXISTS(SELECT 1 FROM local_originals l WHERE l.room=m.room AND l.id=m.id AND l.obsolete=0)")
        query.room?.let { append(" AND m.room=?"); args.add(it.toString()) }
        after?.let {
            append(" AND (m.created,m.room,m.seq)<=(?,?,?)")
            args.addAll(listOf(it.created.toString(), it.room.toString(), it.sequence.toString()))
        }
        append(" ORDER BY m.created DESC,m.room DESC,m.seq DESC,m.ordinal ASC")
    }
    val results = ArrayList<ChatFile>(limit)
    var next: FileCursor? = null
    rawQuery(sql, args.toTypedArray(), signal).use { rows ->
        scan@ while (rows.moveToNext()) {
            signal.throwIfCanceled()
            val created = rows.getLong(0)
            val room = UUID.fromString(rows.getString(1))
            val sequence = rows.getLong(2)
            val message = UUID.fromString(rows.getString(3))
            val retained = rows.getString(6)?.split(',').orEmpty()
            val automatic = rows.getString(7)?.split(',').orEmpty()
            val attempted = rows.getString(8)?.split(',').orEmpty()
            val details = if (rows.isNull(5)) emptyMap() else RoomMessageAcceptedPayload.parseFrom(rows.getBlob(5)).attachmentMap()
            val start = if (after != null && room == after.room && sequence == after.sequence) after.ordinal else 0
            for ((index, media) in rows.getString(4).mediaIds().withIndex()) {
                val ordinal = rows.getInt(9) + index
                if (ordinal < start) continue
                val info = if (rows.isNull(10)) {
                    val local = details[media]
                    local?.takeIf { it.name.isNotBlank() && it.size > 0 && it.kind != AttachmentKind.UNKNOWN }
                        ?: directoryHint(room, message, media, signal) ?: local
                        ?: AttachmentInfo("", "application/octet-stream", 0, null)
                } else AttachmentInfo(rows.getString(10), rows.getString(11), rows.getLong(12),
                        if (rows.isNull(15)) null else com.google.protobuf.ByteString.copyFrom(rows.getBlob(15)),
                        if (rows.isNull(14)) null else rows.getLong(14), AttachmentKind.valueOf(rows.getString(13)))
                if (query.category != FileCategory.ALL && query.category != info.kind.category) continue
                if (pattern != null && pattern.matchingRanges(info.name, signal::throwIfCanceled).isEmpty()) continue
                val kept = media.toString() in retained && originals.file(room, message, media).isFile
                if (query.retainedOnly && !kept) continue
                if (results.size == limit) {
                    next = FileCursor(owner, query, created, room, sequence, ordinal)
                    break@scan
                }
                val cached = media.toString() in automatic && originals.file(room, message, media).isFile
                results.add(ChatFile(room, message, media, created, info, kept, cached, media.toString() in attempted, sequence))
            }
        }
    }
    return ChatFilePage(java.util.Collections.unmodifiableList(results), next)
}

/**
 * Visit newest eligible files first. Count already cached files against the window, so
 * an older page cannot displace the newer files we just fetched. Never re-admit a
 * cleared item solely because the next pass encounters it again.
 */
fun RoomHistory.automaticCandidates(budget: Long, pageSize: Int = 100,
    admits: (AttachmentInfo) -> Boolean) = kotlinx.coroutines.flow.flow {
    require(budget >= 0 && pageSize in 1..200)
    var remaining = budget
    var after: FileCursor? = null
    do {
        if (remaining <= 0) break
        val page = files(after = after, limit = pageSize)
        for (entry in page.entries) {
            if (entry.retained || entry.info.size <= 0 || !admits(entry.info)) continue
            if (entry.automaticAttempted && !entry.cached) continue
            if (entry.info.size > remaining) continue
            remaining -= entry.info.size
            if (!entry.cached) emit(entry)
        }
        after = page.next
    } while (after != null)
}
