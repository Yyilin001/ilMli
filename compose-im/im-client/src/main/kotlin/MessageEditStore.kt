package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.util.UUID

/** A draft keeps the original revision. A pending proof also freezes the exact wire payload. */
data class SavedMessageEdit(val message: UUID, val revision: Long, val text: String, val pending: Mutation? = null)

internal fun SQLiteDatabase.installMessageEdits() {
    execSQL("""CREATE TABLE IF NOT EXISTS message_edits(
        room TEXT NOT NULL,id TEXT NOT NULL,revision INTEGER NOT NULL,draft TEXT NOT NULL,
        operation TEXT UNIQUE, deadline INTEGER, PRIMARY KEY(room,id),
        CHECK ((operation IS NULL) = (deadline IS NULL)))""")
    execSQL("""CREATE TABLE IF NOT EXISTS message_withdrawals(
        room TEXT NOT NULL,id TEXT NOT NULL,revision INTEGER NOT NULL,
        operation TEXT NOT NULL UNIQUE,deadline INTEGER NOT NULL,PRIMARY KEY(room,id))""")
    for (event in listOf("DELETE", "UPDATE")) {
        val condition = if (event == "UPDATE") "WHEN NEW.withdrawn=1" else ""
        execSQL("""CREATE TRIGGER IF NOT EXISTS withdrawal_$event AFTER $event ON messages $condition BEGIN
            DELETE FROM message_withdrawals WHERE room=OLD.room AND id=OLD.id;
        END""")
        execSQL("""CREATE TRIGGER IF NOT EXISTS edit_$event AFTER $event ON messages $condition BEGIN
            DELETE FROM message_edits WHERE room=OLD.room AND id=OLD.id;
        END""")
    }
}

internal fun SQLiteDatabase.readMessageEdits(viewer: Identity, room: UUID): List<SavedMessageEdit> {
    if (currentMembership(room.toString()) == null) return emptyList()
    return rawQuery("""SELECT e.id,e.revision,e.draft,e.operation,e.deadline
        FROM message_edits e JOIN messages m ON e.room=m.room AND e.id=m.id
        WHERE e.room=? AND m.sender=? AND m.withdrawn=0 ORDER BY e.rowid DESC""",
        arrayOf(room.toString(), viewer.user.toString())).use { rows ->
        buildList {
            while (rows.moveToNext()) {
                val message = UUID.fromString(rows.getString(0))
                val revision = rows.getLong(1)
                val text = rows.getString(2)
                val pending = if (rows.isNull(3)) null else Mutation(viewer.user, room, message,
                    revision, MessageChange.Edit(text.trim()), UUID.fromString(rows.getString(3)), rows.getLong(4))
                add(SavedMessageEdit(message, revision, text, pending))
            }
        }
    }
}

internal fun SQLiteDatabase.storeMessageEdit(viewer: Identity, room: UUID, edit: SavedMessageEdit): Boolean {
    require(edit.revision > 0 && edit.text.encodeToByteArray(throwOnInvalidSequence = true).size <= 512 * 1024)
    val key = arrayOf(room.toString(), edit.message.toString())
    val command = edit.pending
    if (command != null) {
        require(command.actor == viewer.user && command.room == room && command.message == edit.message &&
            command.revision == edit.revision && command.change == MessageChange.Edit(edit.text.trim()))
    }
    if (currentMembership(key[0]) == null) return false
    if (command != null && rawQuery("SELECT 1 FROM message_withdrawals WHERE room=? AND id=?", key)
            .use { it.moveToFirst() }) return false
    val unchanged = rawQuery("SELECT revision,body FROM messages WHERE room=? AND id=? AND sender=? AND withdrawn=0",
        key + viewer.user.toString()).use {
        if (!it.moveToFirst()) return false
        val sameRevision = it.getLong(0) == edit.revision
        if (command != null && !sameRevision) return false
        sameRevision && it.getString(1) == edit.text
    }
    // A delayed autosave or second editor must never replace an unresolved operation.
    if (rawQuery("SELECT 1 FROM message_edits WHERE room=? AND id=? AND operation IS NOT NULL", key)
            .use { it.moveToFirst() }) return false
    delete("message_edits", "room=? AND id=?", key)
    if (unchanged && command == null) return true
    execSQL("INSERT INTO message_edits VALUES(?,?,?,?,?,?)",
        arrayOf<Any?>(key[0], key[1], edit.revision, edit.text, command?.operation?.toString(), command?.deadline))
    return true
}

internal fun SQLiteDatabase.stageWithdrawal(viewer: Identity, command: Mutation): Boolean {
    require(command.actor == viewer.user && command.change == MessageChange.Withdraw)
    val room = command.room.toString()
    if (currentMembership(room) == null) return false
    // Keep any unsubmitted draft intact until an actual withdrawal arrives.
    val key = arrayOf(room, command.message.toString(), viewer.user.toString(), command.revision.toString())
    val eligible = rawQuery("""SELECT 1 FROM messages m
        WHERE m.room=? AND m.id=? AND m.sender=? AND m.revision=? AND m.withdrawn=0
          AND NOT EXISTS(SELECT 1 FROM message_edits e WHERE e.room=m.room AND e.id=m.id AND e.operation IS NOT NULL)
          AND NOT EXISTS(SELECT 1 FROM message_withdrawals w WHERE w.room=m.room AND w.id=m.id)""", key)
        .use { it.moveToFirst() }
    if (!eligible) return false
    execSQL("INSERT INTO message_withdrawals VALUES(?,?,?,?,?)",
        arrayOf<Any>(room, key[1], command.revision, command.operation.toString(), command.deadline))
    return true
}

internal fun SQLiteDatabase.readWithdrawals(viewer: Identity, room: UUID): List<Mutation> {
    if (currentMembership(room.toString()) == null) return emptyList()
    return rawQuery("""SELECT w.id,w.revision,w.operation,w.deadline
        FROM message_withdrawals w JOIN messages m ON m.room=w.room AND m.id=w.id
        WHERE w.room=? AND m.sender=? AND m.withdrawn=0 ORDER BY w.rowid DESC""",
        arrayOf(room.toString(), viewer.user.toString())).use { cursor ->
        buildList {
            while (cursor.moveToNext()) {
                add(Mutation(viewer.user, room, UUID.fromString(cursor.getString(0)), cursor.getLong(1),
                    MessageChange.Withdraw, UUID.fromString(cursor.getString(2)), cursor.getLong(3)))
            }
        }
    }
}

internal fun clearSessionMutations(directory: File, viewer: Identity) {
    val file = historyFile(directory, viewer)
    if (!file.exists()) return
    SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
        db.beginTransaction()
        try {
            for (table in listOf("message_edits", "message_withdrawals")) {
                if (db.rawQuery("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", arrayOf(table))
                        .use { it.moveToFirst() }) db.delete(table, null, null)
            }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }
}
