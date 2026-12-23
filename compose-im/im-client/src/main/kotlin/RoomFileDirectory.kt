package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import com.google.protobuf.ByteString
import java.text.Normalizer
import java.util.UUID
import org.json.JSONObject

private const val MAX_TIME = 253_402_300_799_000L

data class RoomFileQuery(val room: UUID, val category: FileCategory = FileCategory.ALL,
    val before: Long? = null, val after: Long? = null, val limit: Int = 50) {
    init {
        require(limit in 1..100 && (before == null || before in 0..MAX_TIME) &&
            (after == null || after in 0..MAX_TIME) && (before == null || after == null || after < before))
    }

    internal val key get() = "${category.name}/${before ?: -1}/${after ?: -1}"
    internal fun body(cursor: String?) = JSONObject().put("category", category.name.lowercase())
        .put("limit", limit).put("cursor", cursor).put("before", before).put("after", after)
}

enum class RoomFileProgress { NEW, MORE, COMPLETE, DENIED }

internal data class FileScan(val token: String, val cursor: String?, val upper: Long?,
    val lastSeq: Long?, val lastOrdinal: Int?)
internal data class DirectoryFile(val message: UUID, val revision: Long, val sequence: Long, val ordinal: Int,
    val media: UUID, val created: Long, val version: Long, val checksum: String, val info: AttachmentInfo)
internal data class DirectoryResponse(val upper: Long, val files: List<DirectoryFile>, val cursor: String?)

private val mime = Regex("[a-z0-9!#$&.^_+-]+/[a-z0-9!#$&.^_+-]+")
private val sha256 = Regex("[0-9a-f]{64}")

private fun JSONObject.number(key: String): Long {
    val raw = get(key)
    valid(raw is Long || raw is Int)
    return (raw as Number).toLong()
}

private fun JSONObject.identifier(key: String): UUID {
    val value = getJSONObject(key).getString("rawValue")
    return UUID.fromString(value).also { valid(it.toString().equals(value, ignoreCase = true)) }
}

internal fun directoryResponse(query: RoomFileQuery, scan: FileScan, json: JSONObject): DirectoryResponse {
    val upper = json.number("snapshotUpperRoomSequence")
    val items = json.getJSONArray("items")
    val cursor = if (json.isNull("nextCursor")) null else json.get("nextCursor") as String
    valid(upper >= 0 && (scan.upper == null || scan.upper == upper) && items.length() <= query.limit)
    if (cursor != null) valid(items.length() > 0 && cursor != scan.cursor && cursor.encodeToByteArray().size in 1..4096)
    var prior = scan.lastSeq
    var previous = scan.lastOrdinal
    val files = List(items.length()) { index ->
        val item = items.getJSONObject(index)
        val position = item.getJSONObject("position")
        val seq = position.number("roomSequence")
        val ordinal = position.number("ordinal")
        val media = position.identifier("mediaID")
        val message = item.identifier("messageID")
        val revision = item.number("messageRevision")
        val created = item.number("createdAt")
        valid(seq in 1..upper && ordinal in 0..9 && revision > 0 && created in 0..MAX_TIME &&
            (query.before == null || created < query.before) && (query.after == null || created > query.after))
        prior?.let { valid(seq < it || (seq == it && ordinal < checkNotNull(previous))) }
        prior = seq
        previous = ordinal.toInt()
        val descriptor = item.getJSONObject("descriptor")
        val key = descriptor.getJSONObject("key")
        val home = key.getJSONObject("home")
        valid(home.length() == 1 && home.getJSONObject("room").identifier("_0") == query.room &&
            key.identifier("mediaID") == media && descriptor.getString("state") == "ready")
        val version = descriptor.number("revision")
        val type = descriptor.getString("contentType")
        val size = descriptor.number("byteCount")
        val checksum = descriptor.getJSONObject("checksum")
        val digest = checksum.getString("value")
        valid(checksum.getString("algorithm") == "sha256" && sha256.matches(digest) &&
            version > 0 && size > 0 && type.length <= 127 && mime.matches(type))
        val name = Normalizer.normalize((descriptor.get("displayName") as String).replace('\\', '/')
            .trimEnd('/').substringAfterLast('/'), Normalizer.Form.NFC)
            .filterNot { it.isISOControl() || Character.getType(it) == Character.FORMAT.toInt() }.trim()
        valid(name.encodeToByteArray().size in 1..255 && name != "." && name != "..")
        valid(descriptor.isNull("pixelWidth") == descriptor.isNull("pixelHeight"))
        if (!descriptor.isNull("pixelWidth")) valid(descriptor.number("pixelWidth") > 0 && descriptor.number("pixelHeight") > 0)
        val duration = if (descriptor.isNull("durationMilliseconds")) null else
            descriptor.number("durationMilliseconds").also { valid(it >= 0) }
        val thumb = if (descriptor.isNull("thumbHash")) null else ByteString.copyFrom(
            java.util.Base64.getDecoder().decode(descriptor.getString("thumbHash")).also { valid(it.size in 5..64) })
        val kind = when {
            type == "image/gif" -> AttachmentKind.ANIMATED_IMAGE
            type.startsWith("image/") -> AttachmentKind.IMAGE
            type.startsWith("video/") -> AttachmentKind.VIDEO
            type.startsWith("audio/") -> AttachmentKind.AUDIO
            else -> AttachmentKind.FILE
        }
        valid(query.category == FileCategory.ALL || query.category == kind.category)
        DirectoryFile(message, revision, seq, ordinal.toInt(), media, created, version, digest,
            AttachmentInfo(name, type, size, thumb, duration, kind))
    }
    return DirectoryResponse(upper, files, cursor)
}

internal fun SQLiteDatabase.installFileIndex() {
    execSQL("""CREATE TABLE IF NOT EXISTS remote_files(room TEXT,id TEXT,seq INTEGER,ordinal INTEGER,media TEXT,
        created INTEGER,revision INTEGER,version INTEGER,digest TEXT,name TEXT,type TEXT,size INTEGER,kind TEXT,
        duration INTEGER,thumb BLOB,membership INTEGER,PRIMARY KEY(room,id,media),UNIQUE(room,seq,ordinal))""")
    execSQL("CREATE INDEX IF NOT EXISTS remote_time ON remote_files(created DESC,room DESC,seq DESC,ordinal)")
    execSQL("""CREATE TABLE IF NOT EXISTS file_scans(room TEXT,filter TEXT,token TEXT,membership INTEGER,
        page_size INTEGER,cursor TEXT,upper_seq INTEGER,last_seq INTEGER,last_ordinal INTEGER,PRIMARY KEY(room,filter))""")
    execSQL("CREATE TABLE IF NOT EXISTS file_denials(room TEXT PRIMARY KEY)")
    execSQL("""CREATE VIEW IF NOT EXISTS file_sources AS
        SELECT room,id,seq,created,media,0 AS ordinal,NULL AS name,NULL AS type,NULL AS size,NULL AS kind,
            NULL AS duration,NULL AS thumb,NULL AS membership FROM messages WHERE withdrawn=0 AND media<>''
        UNION ALL
        SELECT r.room,r.id,r.seq,r.created,r.media,r.ordinal,r.name,r.type,r.size,r.kind,r.duration,r.thumb,r.membership
        FROM remote_files r WHERE NOT EXISTS(SELECT 1 FROM messages m WHERE m.room=r.room AND m.id=r.id)
        AND NOT EXISTS(SELECT 1 FROM pending_edits e WHERE e.room=r.room AND e.id=r.id AND e.removed=1)""")
    for ((name, event, condition) in listOf(
        Triple("withdraw", "UPDATE ON messages", "NEW.withdrawn=1"),
        Triple("hidden", "INSERT ON messages", "NEW.withdrawn=1"),
        Triple("early", "INSERT ON pending_edits", "NEW.removed=1")
    )) {
        execSQL("""CREATE TRIGGER IF NOT EXISTS files_$name AFTER $event WHEN $condition BEGIN
            DELETE FROM remote_files WHERE room=NEW.room AND id=NEW.id;
            UPDATE local_originals SET obsolete=1 WHERE room=NEW.room AND id=NEW.id;
            DELETE FROM automatic_files WHERE room=NEW.room AND id=NEW.id;
            DELETE FROM file_scans WHERE room=NEW.room;
        END""")
    }
}

internal fun SQLiteDatabase.reconcileFileIndex() {
    execSQL("""DELETE FROM file_scans WHERE NOT EXISTS
        (SELECT 1 FROM directory d WHERE d.room=file_scans.room AND d.membership=file_scans.membership)""")
    execSQL("""DELETE FROM remote_files WHERE EXISTS
        (SELECT 1 FROM directory d WHERE d.room=remote_files.room AND d.membership<>remote_files.membership)""")
}

private fun SQLiteDatabase.grant(query: RoomFileQuery): Long {
    val room = query.room.toString()
    val revision = historyGrant(room)
    return rawQuery("SELECT membership FROM directory WHERE room=?", arrayOf(room)).use {
        check(it.moveToFirst() && it.getLong(0) >= revision)
        it.getLong(0)
    }
}

private fun RoomFileQuery.args() = arrayOf(room.toString(), key)

private fun SQLiteDatabase.scan(query: RoomFileQuery): FileScan? =
    rawQuery("""SELECT token,cursor,upper_seq,last_seq,last_ordinal,page_size,membership
        FROM file_scans WHERE room=? AND filter=?""", query.args()).use {
        if (!it.moveToFirst() || it.getInt(5) != query.limit || it.getLong(6) != grant(query)) return@use null
        FileScan(it.getString(0), it.getString(1), it.getLong(2).takeUnless { _ -> it.isNull(2) },
            it.getLong(3).takeUnless { _ -> it.isNull(3) }, it.getInt(4).takeUnless { _ -> it.isNull(4) })
    }

internal fun SQLiteDatabase.progress(query: RoomFileQuery): RoomFileProgress {
    if (rawQuery("SELECT 1 FROM file_denials WHERE room=?", arrayOf(query.room.toString())).use { it.moveToFirst() })
        return RoomFileProgress.DENIED
    val scan = scan(query) ?: return RoomFileProgress.NEW
    return when {
        scan.cursor != null -> RoomFileProgress.MORE
        scan.upper != null -> RoomFileProgress.COMPLETE
        else -> RoomFileProgress.NEW
    }
}

internal fun SQLiteDatabase.startScan(query: RoomFileQuery, restart: Boolean): FileScan {
    val membership = grant(query)
    val resume = if (restart) null else scan(query)?.takeIf { it.cursor != null }
    val next = FileScan(UUID.randomUUID().toString(), resume?.cursor, resume?.upper, resume?.lastSeq, resume?.lastOrdinal)
    execSQL("INSERT OR REPLACE INTO file_scans VALUES(?,?,?,?,?,?,?,?,?)", arrayOf<Any?>(
        query.room.toString(), query.key, next.token, membership, query.limit, next.cursor, next.upper,
        next.lastSeq, next.lastOrdinal))
    return next
}

internal fun SQLiteDatabase.rejectScan(query: RoomFileQuery, expected: FileScan, denied: Boolean) {
    check(scan(query) == expected)
    if (!denied) {
        delete("file_scans", "room=? AND filter=?", query.args())
        return
    }
    val args = arrayOf(query.room.toString())
    execSQL("INSERT OR IGNORE INTO file_denials VALUES(?)", args)
    execSQL("UPDATE local_originals SET obsolete=1 WHERE room=?", args)
    for (table in listOf("file_scans", "remote_files", "automatic_files")) delete(table, "room=?", args)
}

internal fun SQLiteDatabase.applyScan(query: RoomFileQuery, expected: FileScan, page: DirectoryResponse) {
    check(scan(query) == expected)
    val room = query.room.toString()
    val membership = grant(query)
    delete("file_denials", "room=?", arrayOf(room))
    reconcileRemoteRange(query, expected, page)
    for (item in page.files) {
        val id = item.message.toString()
        val media = item.media.toString()
        val key = arrayOf(room, id)
        if (rawQuery("SELECT 1 FROM pending_edits WHERE room=? AND id=? AND removed=1", key).use { it.moveToFirst() })
            continue
        val hidden = rawQuery("SELECT seq,withdrawn,media FROM messages WHERE room=? AND id=?", key).use {
            if (!it.moveToFirst()) return@use false
            if (it.getInt(1) == 1) return@use true
            valid(it.getLong(0) == item.sequence && it.getString(2).mediaIds().getOrNull(item.ordinal) == item.media)
            false
        }
        if (hidden) continue
        val stale = rawQuery("SELECT version,digest,revision FROM remote_files WHERE room=? AND id=? AND media=?",
            key + media).use {
            if (!it.moveToFirst()) return@use false
            if (it.getLong(0) == item.version) valid(it.getString(1) == item.checksum)
            it.getLong(0) > item.version || it.getLong(2) > item.revision
        }
        if (stale) continue
        delete("remote_files", "room=? AND id=? AND media=?", key + media)
        val info = item.info
        execSQL("INSERT INTO remote_files VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", arrayOf<Any?>(room, id,
            item.sequence, item.ordinal, media, item.created, item.revision, item.version, item.checksum,
            info.name, info.type, info.size, info.kind.name, info.durationMillis, info.thumb?.toByteArray(), membership))
    }
    val last = page.files.lastOrNull()
    execSQL("UPDATE file_scans SET cursor=?,upper_seq=?,last_seq=?,last_ordinal=? WHERE token=?",
        arrayOf<Any?>(page.cursor, page.upper, last?.sequence, last?.ordinal, expected.token))
}

// A partial page only speaks for its scanned interval. Keep older pages, later messages,
// other categories and the independent message projection until their own sync arrives.
private fun SQLiteDatabase.reconcileRemoteRange(query: RoomFileQuery, expected: FileScan, page: DirectoryResponse) {
    val room = query.room.toString()
    val args = mutableListOf(room, page.upper.toString())
    val sql = buildString {
        append("""SELECT id,media FROM remote_files r WHERE room=? AND seq<=?
            AND NOT EXISTS(SELECT 1 FROM messages m WHERE m.room=r.room AND m.id=r.id)""")
        if (query.category != FileCategory.ALL) {
            val kinds = AttachmentKind.entries.filter { it.category == query.category }
            append(" AND kind IN (${kinds.joinToString { "?" }})")
            args.addAll(kinds.map { it.name })
        }
        query.before?.let { append(" AND created<?"); args.add(it.toString()) }
        query.after?.let { append(" AND created>?"); args.add(it.toString()) }
        expected.lastSeq?.let {
            append(" AND (seq,ordinal)<(?,?)")
            args.add(it.toString())
            args.add(checkNotNull(expected.lastOrdinal).toString())
        }
        if (page.cursor != null) {
            val floor = page.files.last()
            append(" AND (seq,ordinal)>=(?,?)")
            args.add(floor.sequence.toString())
            args.add(floor.ordinal.toString())
        }
    }
    val seen = page.files.mapTo(mutableSetOf()) { it.message.toString() to it.media.toString() }
    val missing = rawQuery(sql, args.toTypedArray()).use { rows ->
        buildList {
            while (rows.moveToNext()) {
                val key = rows.getString(0) to rows.getString(1)
                if (key !in seen) add(key)
            }
        }
    }
    if (missing.isEmpty()) return
    delete("file_scans", "room=? AND token<>?", arrayOf(room, expected.token))
    for ((id, media) in missing) {
        val key = arrayOf(room, id, media)
        execSQL("UPDATE local_originals SET obsolete=1 WHERE room=? AND id=? AND media=?", key)
        delete("automatic_files", "room=? AND id=? AND media=?", key)
        delete("remote_files", "room=? AND id=? AND media=?", key)
    }
}
