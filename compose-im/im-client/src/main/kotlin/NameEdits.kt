package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

internal class NameUnresolved : IOException("Name operation pending")

internal fun checkNameOutcome(outcome: JSONObject, operation: UUID) {
    if (outcome.has("closed")) throw ContactRejected(operation, "closed")
    if (outcome.has("rejected")) {
        val reason = outcome.getJSONObject("rejected").getJSONObject("_0")
        valid(reason.length() == 1)
        throw ContactRejected(operation, reason.keys().next())
    }
}

enum class NameKind { ALIAS, NICKNAME }
data class NameTarget(val kind: NameKind, val id: UUID)
data class NameBaseline(val target: NameTarget, val owner: UUID, val revision: Long?, val name: String?)
enum class NamePhase { WAITING, CLOSING, CONFLICT, REJECTED, EXPIRED }
data class PendingName internal constructor(
    val baseline: NameBaseline, val draft: String, val operation: UUID,
    val deadline: Long, val phase: NamePhase
) {
    val active get() = phase == NamePhase.WAITING || phase == NamePhase.CLOSING
}

/** A single frozen operation per target. The primary key fences concurrent editors,
 * and completion always checks the operation ID before changing a row. */
class NameEdits internal constructor(
    private val id: Identity, directory: File, private val aliases: ContactAliases, private val nicknames: GroupNicknames,
    private val now: () -> Long = System::currentTimeMillis
) {
    private val file = File(directory, "name-edits-${id.user}-${id.device}.sqlite")

    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("""CREATE TABLE IF NOT EXISTS edits(
                kind TEXT NOT NULL, target TEXT NOT NULL, revision INTEGER, original TEXT, draft TEXT NOT NULL,
                op TEXT NOT NULL UNIQUE, deadline INTEGER NOT NULL, phase TEXT NOT NULL, PRIMARY KEY(kind,target))""")
            block(db)
        }
    }

    suspend fun read(target: NameTarget) = when (target.kind) {
        NameKind.ALIAS -> aliases.read(target.id).let { NameBaseline(target, id.user, it.revision, it.remark) }
        NameKind.NICKNAME -> nicknames.read(target.id).let { NameBaseline(target, id.user, it.revision, it.name) }
    }

    suspend fun pending(target: NameTarget? = null): List<PendingName> = store { db ->
        val filter = if (target == null) "" else " WHERE kind=? AND target=?"
        db.rawQuery("SELECT kind,target,revision,original,draft,op,deadline,phase FROM edits" + filter,
            target?.let { arrayOf(it.kind.name, it.id.toString()) }).use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val key = NameTarget(NameKind.valueOf(cursor.getString(0)), UUID.fromString(cursor.getString(1)))
                    val baseline = NameBaseline(key, id.user, if (cursor.isNull(2)) null else cursor.getLong(2), cursor.getString(3))
                    add(PendingName(baseline, cursor.getString(4), UUID.fromString(cursor.getString(5)),
                        cursor.getLong(6), NamePhase.valueOf(cursor.getString(7))))
                }
            }
        }
    }

    suspend fun enqueue(base: NameBaseline, text: String, replacing: UUID? = null): PendingName {
        require(base.owner == id.user && (base.revision == null || base.revision > 0))
        require(base.target.kind != NameKind.ALIAS || base.target.id != id.user)
        val command = PendingName(base, normalizedNickname(text).orEmpty(), UUID.randomUUID(),
            now() + 300_000, NamePhase.WAITING)
        store { db ->
            db.beginTransaction()
            try {
                if (replacing != null) check(removeTerminal(db, base.target, replacing))
                db.execSQL("INSERT INTO edits(kind,target,revision,original,draft,op,deadline,phase) VALUES(?,?,?,?,?,?,?,?)",
                    arrayOf(base.target.kind.name, base.target.id.toString(), base.revision, base.name, command.draft,
                        command.operation.toString(), command.deadline, command.phase.name))
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        return command
    }

    private fun removeTerminal(db: SQLiteDatabase, target: NameTarget, operation: UUID) =
        db.delete("edits", "kind=? AND target=? AND op=? AND phase IN ('CONFLICT','REJECTED','EXPIRED')",
            arrayOf(target.kind.name, target.id.toString(), operation.toString())) == 1

    suspend fun discard(edit: PendingName) = store { removeTerminal(it, edit.baseline.target, edit.operation) }

    /** Null means the attempt ended without a commit. Read pending() to distinguish conflict from closure. */
    suspend fun execute(edit: PendingName, retry: Boolean = false, close: Boolean = false): NameBaseline? {
        val target = edit.baseline.target
        val current = pending(target).singleOrNull() ?: return null
        check(current.operation == edit.operation && current.active)
        val requestedClose = close || current.phase == NamePhase.CLOSING
        val closing = requestedClose || current.deadline <= now()
        val args = arrayOf(current.operation.toString())
        if (requestedClose) store {
            it.execSQL("UPDATE edits SET phase='CLOSING' WHERE op=? AND phase='WAITING'", args)
        }
        val base = current.baseline
        suspend fun send(query: Boolean): NameBaseline = when (target.kind) {
            NameKind.ALIAS -> {
                val snapshot = AliasSnapshot(id.user, target.id, base.revision, base.name)
                val command = AliasChange(snapshot, current.draft, current.operation, current.deadline)
                val saved = aliases.update(command, query, closing)
                base.copy(name = saved.remark, revision = saved.revision)
            }
            NameKind.NICKNAME -> {
                val snapshot = NicknameSnapshot(id.user, target.id, base.revision, base.name)
                val command = NicknameChange(snapshot, current.draft, current.operation, current.deadline)
                val saved = nicknames.update(command, query, closing)
                base.copy(name = saved.name, revision = saved.revision)
            }
        }
        val result = try {
            try {
                send(retry || closing)
            } catch (unknown: NameUnresolved) {
                if (closing || current.deadline <= now()) throw unknown
                send(false)
            }
        } catch (failure: ContactRejected) {
            if (failure.reason == "fingerprintConflict") throw failure
            if (failure.reason != "closed" || !requestedClose) {
                val phase = when (failure.reason) {
                    "revisionConflict" -> NamePhase.CONFLICT
                    "closed", "expiredUnsubmitted" -> NamePhase.EXPIRED
                    else -> NamePhase.REJECTED
                }
                store { it.execSQL("UPDATE edits SET phase=? WHERE op=?", arrayOf(phase.name, args[0])) }
                return null
            }
            null
        }
        store { it.delete("edits", "op=?", args) }
        return result
    }
}
