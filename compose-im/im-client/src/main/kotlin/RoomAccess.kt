package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.util.UUID

internal fun historyFile(directory: File, id: Identity) = File(directory, "rooms-${id.user}-${id.device}.sqlite")

internal fun SQLiteDatabase.installRoomAccess(schema: String = "main") {
    execSQL("""CREATE TABLE IF NOT EXISTS $schema.room_access(
        room TEXT PRIMARY KEY, revision INTEGER NOT NULL, member INTEGER NOT NULL)""")
    execSQL("CREATE TABLE IF NOT EXISTS $schema.search_evictions(room TEXT PRIMARY KEY, token TEXT NOT NULL)")
}

/** The history request and its eventual write must refer to the same membership. */
internal fun SQLiteDatabase.historyGrant(room: String): Long =
    currentMembership(room) ?: throw com.composeim.protocol.InvalidFrame("Group membership revoked")

internal fun SQLiteDatabase.currentMembership(room: String): Long? =
    rawQuery("SELECT revision,member FROM room_access WHERE room=?", arrayOf(room)).use {
        if (!it.moveToFirst()) return@use 0L
        if (it.getInt(1) == 1) it.getLong(0) else null
    }

/** Attach before starting the personal transaction. A failed purge must also roll back the sync cursor. */
internal class RoomAccess(private val db: SQLiteDatabase, private val file: File) {
    private var attached = false
    private var tables = emptySet<String>()

    fun attach() {
        if (attached) return
        db.execSQL("ATTACH DATABASE ? AS history", arrayOf(file.absolutePath))
        db.installRoomAccess("history")
        attached = true
    }

    fun begin() {
        // The history database can be new, or from an installation predating some of these tables.
        tables = db.rawQuery("SELECT name FROM history.sqlite_master WHERE type='table'", null).use {
            buildSet { while (it.moveToNext()) add(it.getString(0)) }
        }
    }

    fun update(roomID: String, revision: Long, member: Boolean) {
        val room = roomID.lowercase()
        val previous = db.rawQuery("SELECT revision FROM history.room_access WHERE room=?", arrayOf(room)).use {
            if (it.moveToFirst()) it.getLong(0) else null
        }
        val olderPreview = previous == null && "directory" in tables &&
            db.rawQuery("SELECT 1 FROM history.directory WHERE room=? AND membership<?",
                arrayOf(room, revision.toString())).use { it.moveToFirst() }
        if (!member || olderPreview || (previous != null && previous != revision)) purge(room)
        db.execSQL("INSERT OR REPLACE INTO history.room_access VALUES(?,?,?)",
            arrayOf<Any>(room, revision, if (member) 1 else 0))
    }

    fun removeMissingFromSnapshot() {
        val missing = db.rawQuery("""SELECT room FROM history.room_access WHERE member=1 AND
            NOT EXISTS(SELECT 1 FROM main.group_access a WHERE a.room=upper(history.room_access.room))""", null).use {
            buildList { while (it.moveToNext()) add(it.getString(0)) }
        }
        for (room in missing) {
            purge(room)
            db.execSQL("UPDATE history.room_access SET member=0 WHERE room=?", arrayOf(room))
        }
    }

    private fun purge(room: String) {
        if ("local_originals" in tables)
            db.execSQL("UPDATE history.local_originals SET obsolete=1 WHERE room=?", arrayOf(room))
        for (table in listOf("remote_files", "file_scans", "file_denials", "automatic_files", "directory", "reads", "coverage", "heads", "incomplete_history", "membership_heads",
            "policy_heads", "group_sending", "room_controls", "own_group_mutes", "announcements", "pins", "message_edits", "message_withdrawals", "pending_edits", "events", "presentation", "messages", "search_pending")) {
            if (table in tables) db.execSQL("DELETE FROM history.$table WHERE room=?", arrayOf(room))
        }
        if ("rooms" in tables) db.execSQL("DELETE FROM history.rooms WHERE id=?", arrayOf(room))
        db.execSQL("INSERT OR REPLACE INTO history.search_evictions VALUES(?,?)", arrayOf(room, UUID.randomUUID().toString()))
    }
}
