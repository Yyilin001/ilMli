package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.util.UUID
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject

data class AttachmentCopy(val id: UUID, val sourceRoom: UUID?, val message: UUID?, val target: UUID,
    val count: Int, val cancelling: Boolean, val sticker: UUID? = null, val paused: Boolean = false, val retryAtMillis: Long = 0) {
    init {
        if (sticker == null) require(sourceRoom != null && message != null)
        else require(sourceRoom == null && message == null && count == 1)
    }
}

enum class CopyResult { PAUSED, WAITING, QUEUED, CANCELLED, FAILED }

class OverlappingCopy : IllegalStateException("An earlier attachment copy is unresolved")

private data class Part(val batch: AttachmentCopy, val source: UUID, val operation: UUID, val media: UUID, val state: String) {
    val job get() = ResourceImport(
        batch.sticker?.let { ImportSource.Sticker(it, source) }
            ?: ImportSource.Message(checkNotNull(batch.sourceRoom), checkNotNull(batch.message), source),
        batch.target, operation, media)
}

private fun ImportStatus.copyState() =
    if (state == ImportState.READY && !bindable) "failed" else state.name.lowercase()

/** One message or account sticker becomes one attachment-only send. No download URL or bearer token is saved.
 * Call advance again after WAITING or an interrupted request, using pending() after process restart. */
class AttachmentCopies internal constructor(
    private val outbox: MessageOutbox,
    private val checkActive: () -> Unit,
    private val checkTarget: (UUID) -> Unit,
    request: suspend (String, JSONObject) -> JSONObject,
    private val onQueued: () -> Unit,
) {
    private val imports = ResourceImports(request)
    private companion object { val gates = Array(64) { Mutex() } }

    suspend fun enqueue(sourceRoom: UUID, message: RoomMessage, target: UUID): AttachmentCopy {
        checkActive()
        checkTarget(target)
        val sources = message.media.toList()
        require(!message.withdrawn && sources.size in 1..10 && sources.distinct().size == sources.size)
        val job = AttachmentCopy(UUID.randomUUID(), sourceRoom, message.id, target, sources.size, false)
        outbox.copyTransaction { db ->
            checkActive()
            db.rawQuery("SELECT 1 FROM attachment_imports WHERE source_room=? AND message=? AND target=? LIMIT 1",
                arrayOf(sourceRoom.toString(), message.id.toString(), target.toString())).use {
                if (it.moveToFirst()) throw OverlappingCopy()
            }
            sources.forEachIndexed { ordinal, source ->
                db.execSQL("""INSERT INTO attachment_imports(batch,ordinal,source_room,message,source,target,operation,media)
                    VALUES(?,?,?,?,?,?,?,?)""", arrayOf<Any>(job.id.toString(), ordinal, sourceRoom.toString(),
                    message.id.toString(), source.toString(), target.toString(), UUID.randomUUID().toString(), UUID.randomUUID().toString()))
            }
        }
        return job
    }

    /** Each explicit tap creates a distinct send, even for the same sticker and destination. */
    suspend fun enqueue(source: ImportSource.Sticker, target: UUID): AttachmentCopy {
        checkActive()
        checkTarget(target)
        val job = AttachmentCopy(UUID.randomUUID(), null, null, target, 1, false, source.sticker)
        outbox.copyTransaction { db ->
            checkActive()
            db.execSQL("""INSERT INTO attachment_imports(batch,ordinal,sticker,source,target,operation,media)
                VALUES(?,0,?,?,?,?,?)""", arrayOf(job.id.toString(), source.sticker.toString(), source.media.toString(),
                target.toString(), UUID.randomUUID().toString(), UUID.randomUUID().toString()))
        }
        return job
    }

    private fun SQLiteDatabase.jobs(id: UUID? = null): List<AttachmentCopy> {
        val filter = if (id == null) "" else " WHERE batch=?"
        return rawQuery("""SELECT batch,source_room,message,target,count(*),cancelling,sticker,
            coalesce(paused,0),coalesce(retry_at,0) FROM attachment_imports LEFT JOIN import_controls USING(batch)
            $filter GROUP BY batch ORDER BY min(attachment_imports.rowid)""", id?.let { arrayOf(it.toString()) }).use { rows ->
            buildList {
                fun optional(index: Int) = if (rows.isNull(index)) null else UUID.fromString(rows.getString(index))
                while (rows.moveToNext()) add(AttachmentCopy(UUID.fromString(rows.getString(0)), optional(1),
                    optional(2), UUID.fromString(rows.getString(3)), rows.getInt(4), rows.getInt(5) != 0, optional(6),
                    rows.getInt(7) != 0, rows.getLong(8)))
            }
        }
    }

    suspend fun pending(): List<AttachmentCopy> = outbox.copyTransaction { checkActive(); it.jobs() }

    /** Pause local follow-up. Already submitted server work can still reach a terminal state. */
    suspend fun pause(id: UUID): AttachmentCopy? {
        currentCoroutineContext().ensureActive()
        outbox.copyTransaction { db ->
            checkActive()
            if (!db.controllable(id)) return@copyTransaction
            db.execSQL("INSERT OR IGNORE INTO import_controls(batch) VALUES(?)", arrayOf(id.toString()))
            db.execSQL("UPDATE import_controls SET paused=1 WHERE batch=?", arrayOf(id.toString()))
        }
        // Keep the active request's ownership until it returns. Never replace its receipt.
        return gates[id.hashCode() and 63].withLock {
            outbox.copyTransaction { db -> checkActive(); db.jobs(id).singleOrNull()?.takeIf { it.paused } }
        }
    }

    suspend fun resume(id: UUID): AttachmentCopy? = gates[id.hashCode() and 63].withLock {
        outbox.copyTransaction { db ->
            checkActive()
            if (!db.controllable(id)) return@copyTransaction null
            val job = db.jobs(id).singleOrNull()?.takeIf { it.paused } ?: return@copyTransaction null
            db.execSQL("UPDATE import_controls SET paused=0 WHERE batch=?", arrayOf(id.toString()))
            job.copy(paused = false)
        }
    }

    private fun SQLiteDatabase.controllable(id: UUID) =
        rawQuery("""SELECT count(*),max(cancelling),max(state IN ('cancelled','failed'))
            FROM attachment_imports WHERE batch=?""", arrayOf(id.toString())).use {
            it.moveToFirst() && it.getInt(0) > 0 && it.getInt(1) == 0 && it.getInt(2) == 0
        }

    /** Persist cancellation before waiting for an in-flight HTTP request. A committed send cannot be cancelled here. */
    suspend fun cancel(id: UUID): CopyResult {
        outbox.copyTransaction { db ->
            checkActive()
            db.execSQL("UPDATE import_controls SET paused=0 WHERE batch=?", arrayOf(id.toString()))
            db.execSQL("UPDATE attachment_imports SET cancelling=1 WHERE batch=?", arrayOf(id.toString()))
        }
        return advance(id)
    }

    private suspend fun update(part: Part, state: String) = outbox.copyTransaction { db ->
        checkActive()
        db.execSQL("UPDATE attachment_imports SET state=? WHERE operation=?", arrayOf(state, part.operation.toString()))
    }

    private suspend fun step(part: Part): String? {
        if (part.batch.cancelling) {
            if (part.state in setOf("new", "cancelled", "failed")) return "cancelled"
            return try {
                imports.cancel(part.job).copyState()
            } catch (e: AccountFailure) {
                // A completed upload cannot be deleted. Confirm its identity and terminal
                // state, then discard the unsent local batch without binding the media.
                when (e.status) {
                    404 -> if (part.state != "unknown") throw e
                    409 -> {
                        val current = imports.status(part.job).copyState()
                        if (current !in setOf("ready", "failed", "cancelled")) throw e
                    }
                    else -> throw e
                }
                "cancelled"
            }
        }
        if (part.state in setOf("failed", "cancelled")) return part.state
        if (part.state != "new") {
            try { return imports.status(part.job).copyState() }
            catch (e: AccountFailure) {
                if (e.status != 404 || part.state != "unknown") throw e
            }
        }
        val started = outbox.copyTransaction { db ->
            checkActive()
            if (db.jobs(part.batch.id).singleOrNull()?.let { !it.cancelling && !it.paused } != true) return@copyTransaction false
            db.execSQL("UPDATE attachment_imports SET state='unknown' WHERE operation=?", arrayOf(part.operation.toString()))
            true
        }
        // Cancellation won the race during reconciliation. Keep unknown until the cancel request resolves.
        if (!started) return null
        return imports.create(part.job).copyState()
    }

    suspend fun advance(id: UUID): CopyResult = gates[id.hashCode() and 63].withLock {
        val key = arrayOf(id.toString())
        val parts = outbox.copyTransaction { db ->
            checkActive()
            val job = db.jobs(id).singleOrNull() ?: return@copyTransaction emptyList<Part>()
            db.rawQuery("SELECT source,operation,media,state FROM attachment_imports WHERE batch=? ORDER BY ordinal", key).use { rows ->
                buildList {
                    while (rows.moveToNext()) add(Part(job, UUID.fromString(rows.getString(0)), UUID.fromString(rows.getString(1)),
                        UUID.fromString(rows.getString(2)), rows.getString(3)))
                }
            }
        }
        if (parts.isEmpty()) return@withLock outbox.copyTransaction { db ->
            db.rawQuery("SELECT 1 FROM outgoing WHERE id=?", key).use {
                if (it.moveToFirst()) CopyResult.QUEUED else CopyResult.CANCELLED
            }
        }
        val job = parts.first().batch
        if (job.paused) return@withLock CopyResult.PAUSED
        if (job.retryAtMillis > System.currentTimeMillis()) return@withLock CopyResult.WAITING
        if (!job.cancelling) checkTarget(job.target)
        for (part in parts) {
            currentCoroutineContext().ensureActive()
            checkActive()
            if (!job.cancelling) {
                val current = outbox.copyTransaction { it.jobs(id).singleOrNull() }
                if (current?.cancelling != false) return@withLock CopyResult.WAITING
                if (current.paused) return@withLock CopyResult.PAUSED
            }
            val state = try { step(part) } catch (failure: AccountFailure) {
                val wait = failure.retryAfterSeconds
                if (failure.status in setOf(429, 503) && wait != null && wait > 0) {
                    val now = System.currentTimeMillis()
                    val deadline = now + wait.coerceAtMost((Long.MAX_VALUE - now) / 1000) * 1000
                    outbox.copyTransaction { db ->
                        checkActive()
                        db.execSQL("INSERT OR IGNORE INTO import_controls(batch) VALUES(?)", key)
                        db.execSQL("UPDATE import_controls SET retry_at=max(retry_at,?) WHERE batch=?",
                            arrayOf<Any>(deadline, id.toString()))
                    }
                }
                throw failure
            } ?: return@withLock CopyResult.WAITING
            update(part, state)
            if (!job.cancelling) when (state) {
                "ready" -> Unit
                "failed", "cancelled" -> {
                    outbox.copyTransaction { it.execSQL("DELETE FROM import_controls WHERE batch=?", key) }
                    return@withLock CopyResult.FAILED
                }
                else -> return@withLock CopyResult.WAITING
            }
        }
        currentCoroutineContext().ensureActive()
        val result = outbox.copyTransaction { db ->
            checkActive()
            if (db.jobs(id).singleOrNull()?.cancelling != job.cancelling) return@copyTransaction CopyResult.WAITING
            if (!job.cancelling) {
                checkTarget(job.target)
                db.execSQL("INSERT INTO outgoing(id,room,body,deadline,media) VALUES(?,?,'',?,?)",
                    arrayOf<Any>(id.toString(), job.target.toString(), System.currentTimeMillis() + 300_000,
                        parts.joinToString(",") { it.media.toString() }))
            }
            db.delete("import_controls", "batch=?", key)
            check(db.delete("attachment_imports", "batch=?", key) == parts.size)
            if (job.cancelling) CopyResult.CANCELLED else CopyResult.QUEUED
        }
        if (result == CopyResult.QUEUED) onQueued()
        result
    }
}
