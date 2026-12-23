package com.composeim.client

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

data class PendingFavorite(val id: UUID, val source: FavoriteSource, val failed: Boolean)

/** Persist only a versioned reference. Snapshot content always comes from the server. */
class FavoriteOutbox(context: Context, private val identity: Identity) {
    private val file = File(context.noBackupFilesDir, "favorites-${identity.user}-${identity.device}.sqlite")

    private suspend fun <T> transaction(block: SQLiteDatabase.() -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.beginTransaction()
            try {
                db.execSQL("""CREATE TABLE IF NOT EXISTS pending(id TEXT PRIMARY KEY, room TEXT NOT NULL,
                    message TEXT NOT NULL, revision INTEGER NOT NULL, failed INTEGER NOT NULL DEFAULT 0,
                    UNIQUE(room,message,revision))""")
                db.execSQL("CREATE TABLE IF NOT EXISTS removals(id TEXT PRIMARY KEY)")
                db.block().also { db.setTransactionSuccessful() }
            } finally { db.endTransaction() }
        }
    }

    private fun SQLiteDatabase.rows() = rawQuery(
        "SELECT id,room,message,revision,failed FROM pending ORDER BY rowid", null).use {
        buildList {
            while (it.moveToNext()) add(PendingFavorite(UUID.fromString(it.getString(0)),
                FavoriteSource(UUID.fromString(it.getString(1)), UUID.fromString(it.getString(2)), it.getLong(3)),
                it.getInt(4) != 0))
        }
    }

    suspend fun pending() = transaction { rows() }

    suspend fun enqueue(source: FavoriteSource) = transaction {
        execSQL("INSERT OR IGNORE INTO pending(id,room,message,revision) VALUES(?,?,?,?)",
            arrayOf<Any>(UUID.randomUUID().toString(), source.room.toString(), source.message.toString(), source.revision))
        rows().single { it.source == source }
    }

    suspend fun enqueueRemoval(id: UUID) = transaction {
        delete("pending", "id=?", arrayOf(id.toString()))
        execSQL("INSERT OR IGNORE INTO removals(id) VALUES(?)", arrayOf(id.toString()))
    }

    suspend fun removals(): List<UUID> = transaction {
        rawQuery("SELECT id FROM removals ORDER BY rowid", null).use {
            buildList { while (it.moveToNext()) add(UUID.fromString(it.getString(0))) }
        }
    }

    suspend fun remove(api: Favorites, id: UUID) {
        require(api.owner == identity && id in removals())
        try {
            api.delete(id)
        } catch (error: AccountFailure) {
            if (error.status !in setOf(404, 410)) throw error
        }
        transaction { delete("removals", "id=?", arrayOf(id.toString())) }
    }

    suspend fun discardRejected(id: UUID) = transaction {
        delete("pending", "id=? AND failed=1", arrayOf(id.toString()))
    }

    suspend fun deliver(api: Favorites, item: PendingFavorite): Favorite? {
        require(api.owner == identity && !item.failed && item in pending())
        val result = try {
            api.save(item.id, item.source)
        } catch (error: AccountFailure) {
            if (error.status !in setOf(400, 403, 404, 409, 410, 413, 422)) throw error
            transaction { execSQL("UPDATE pending SET failed=1 WHERE id=?", arrayOf(item.id.toString())) }
            return null
        }
        transaction { delete("pending", "id=?", arrayOf(item.id.toString())) }
        return result
    }
}
