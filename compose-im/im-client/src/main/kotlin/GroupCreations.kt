package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class PendingGroupCreation internal constructor(val command: GroupCreation, val cancelling: Boolean,
    internal val progress: CreationProgress?)

/** One pending creation per account installation. Keep the original audience even after contact changes. */
class GroupCreations internal constructor(private val id: Identity, directory: File, private val groups: Groups) {
    private val file = File(directory, "group-creation-${id.user}-${id.device}.sqlite")

    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.beginTransaction()
            try {
                db.execSQL("""CREATE TABLE IF NOT EXISTS creation(
                    slot INTEGER PRIMARY KEY CHECK(slot=1), op TEXT NOT NULL, title TEXT NOT NULL,
                    deadline INTEGER NOT NULL, cancelling INTEGER NOT NULL, count INTEGER NOT NULL, room TEXT,
                    accepted INTEGER NOT NULL, copied INTEGER NOT NULL, finalizing INTEGER NOT NULL)""")
                db.execSQL("CREATE TABLE IF NOT EXISTS audience(page INTEGER PRIMARY KEY, members TEXT NOT NULL)")
                block(db).also { db.setTransactionSuccessful() }
            } finally { db.endTransaction() }
        }
    }

    suspend fun enqueue(command: GroupCreation) {
        require(command.actor == id.user)
        store { db ->
            db.execSQL("INSERT INTO creation VALUES(1,?,?,?,0,?,NULL,0,0,0)",
                arrayOf<Any>(command.operation.toString(), command.title, command.deadline, command.members.size))
            // Each page fits in a CursorWindow even for the largest supported group.
            command.members.chunked(512).forEachIndexed { page, members ->
                db.execSQL("INSERT INTO audience VALUES(?,?)", arrayOf<Any>(page, members.joinToString(",")))
            }
        }
    }

    suspend fun pending(): PendingGroupCreation? = store { db ->
        db.rawQuery("SELECT op,title,deadline,cancelling,count,room,accepted,copied,finalizing FROM creation", null).use { row ->
            if (!row.moveToFirst()) return@store null
            val members = buildList {
                db.rawQuery("SELECT members FROM audience ORDER BY page", null).use { pages ->
                    while (pages.moveToNext()) pages.getString(0).split(',').forEach { add(UUID.fromString(it)) }
                }
            }
            valid(members.size == row.getInt(4))
            val command = GroupCreation(id.user, row.getString(1), members, UUID.fromString(row.getString(0)), row.getLong(2))
            val progress = if (row.isNull(5)) null else CreationProgress(UUID.fromString(row.getString(5)),
                row.getInt(6), row.getInt(7), row.getInt(8) != 0)
            PendingGroupCreation(command, row.getInt(3) != 0, progress)
        }
    }

    suspend fun cancel(operation: UUID) = store { db ->
        db.execSQL("UPDATE creation SET cancelling=1 WHERE op=?", arrayOf(operation.toString()))
    }

    suspend fun resume(operation: UUID): UUID {
        val work = checkNotNull(pending()?.takeIf { it.command.operation == operation })
        val room = try {
            groups.drive(work.command, recover = true, initial = work.progress, cancelled = {
                store { db ->
                    db.rawQuery("SELECT cancelling FROM creation WHERE op=?", arrayOf(operation.toString())).use {
                        check(it.moveToFirst())
                        it.getInt(0) != 0
                    }
                }
            }, checkpoint = { progress ->
                store { db ->
                    db.compileStatement("""UPDATE creation SET room=?,accepted=?,copied=?,finalizing=?
                        WHERE op=? AND (room IS NULL OR room=?) AND accepted<=? AND copied<=? AND finalizing<=?""").use {
                        val phase = if (progress.finalizing) 1L else 0L
                        it.bindString(5, operation.toString())
                        for (index in listOf(1, 6)) {
                            it.bindString(index, progress.room.toString())
                            it.bindLong(index + 1, progress.accepted.toLong())
                            it.bindLong(index + 2, progress.copied.toLong())
                            it.bindLong(index + 3, phase)
                        }
                        valid(it.executeUpdateDelete() == 1)
                    }
                }
            })
        } catch (failure: GroupCreationRejected) {
            if (failure.reason != "fingerprintConflict") finish(operation)
            throw failure
        }
        finish(operation)
        return room
    }

    private suspend fun finish(operation: UUID) = store { db ->
        if (db.delete("creation", "op=?", arrayOf(operation.toString())) == 1) db.delete("audience", null, null)
        Unit
    }
}
