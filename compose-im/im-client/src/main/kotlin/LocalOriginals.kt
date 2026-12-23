package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.io.OutputStream
import java.security.MessageDigest
import java.util.UUID
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.json.JSONObject

internal fun transferDirectory(root: File, id: Identity) = File(root, "transfers-${id.user}-${id.device}")

data class OriginalUsage(val retained: Long, val cached: Long, val removed: Long)

internal class LocalOriginals(directory: File) {
    private val root = File(directory, "originals")
    fun file(room: UUID, message: UUID, media: UUID) = File(root, "$room.$message.$media")
    private companion object {
        val readers = mutableMapOf<File, Int>()
    }

    fun usage(db: SQLiteDatabase, clearBefore: Long?, external: List<CacheCharge>,
        update: CacheQuota?): CacheReview {
        var retained = 0L
        var cached = 0L
        var removed = 0L
        val quota: CacheQuota
        val externalKeys = external.mapTo(mutableSetOf()) { it.key }
        require(externalKeys.size == external.size)
        db.execSQL("CREATE TABLE IF NOT EXISTS cache_policy(id INTEGER PRIMARY KEY, bytes INTEGER NOT NULL)")
        db.beginTransaction()
        try {
            if (update != null) db.execSQL("INSERT OR REPLACE INTO cache_policy VALUES(1,?)", arrayOf(update.bytes))
            quota = update ?: db.rawQuery("SELECT bytes FROM cache_policy WHERE id=1", null).use {
                if (it.moveToFirst()) CacheQuota(it.getLong(0)) else CacheQuota()
            }
            val charges = external.toMutableList()
            val files = mutableMapOf<String, Array<String>>()
            db.rawQuery("""SELECT l.room,l.id,l.media,f.cached FROM local_originals l
                LEFT JOIN automatic_files f USING(room,id,media) WHERE l.obsolete=0""", null).use { rows ->
                while (rows.moveToNext()) {
                    val key = Array(3) { rows.getString(it) }
                    val target = file(UUID.fromString(key[0]), UUID.fromString(key[1]), UUID.fromString(key[2]))
                    val size = target.length()
                    if (rows.getInt(3) != 1) retained += size
                    else {
                        val name = "chat/${target.name}"
                        require(name !in externalKeys)
                        files[name] = key
                        cached += size
                        charges.add(CacheCharge(name, size, target.lastModified(), synchronized(readers) { target in readers }))
                    }
                }
            }
            val evict = quota.evictions(charges, clearBefore)
            externalKeys.retainAll(evict)
            for (entry in charges) {
                if (entry.key !in evict) continue
                val key = files[entry.key] ?: continue
                db.execSQL("UPDATE local_originals SET obsolete=1 WHERE room=? AND id=? AND media=?", key)
                removed += entry.size
            }
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
        purge(db)
        return CacheReview(quota, OriginalUsage(retained, cached - removed, removed), externalKeys)
    }

    // A local copy never grants access. Obtain a fresh plan and verify all bytes before opening the destination.
    suspend fun copyIfValid(source: File, plan: JSONObject, authorized: () -> Boolean,
        progress: (Long, Long) -> Unit, destination: () -> OutputStream): Boolean {
        synchronized(readers) { readers[source] = (readers[source] ?: 0) + 1 }
        try {
            return verifiedCopy(source, plan, authorized, progress, destination)
        } finally {
            synchronized(readers) {
                val count = readers.getValue(source)
                if (count == 1) readers.remove(source) else readers[source] = count - 1
            }
        }
    }

    private suspend fun verifiedCopy(source: File, plan: JSONObject, authorized: () -> Boolean,
        progress: (Long, Long) -> Unit, destination: () -> OutputStream): Boolean {
        val expected = plan.getLong("expectedByteCount")
        if (!source.isFile || expected <= 0 || source.length() != expected) return false
        val checksum = plan.getJSONObject("checksum")
        valid(checksum.getString("algorithm") == "sha256")
        val digest = MessageDigest.getInstance("SHA-256")
        val bytes = ByteArray(64 * 1024)
        val stream = try { source.inputStream() } catch (_: java.io.FileNotFoundException) { return false }
        stream.use { input ->
            while (true) {
                currentCoroutineContext().ensureActive()
                val n = input.read(bytes)
                if (n < 0) break
                digest.update(bytes, 0, n)
            }
            if (digest.digest().joinToString("") { "%02x".format(it) } != checksum.getString("value")) return false
            valid(authorized() && plan.getLong("expiresAtUnixMilliseconds") > System.currentTimeMillis())
            source.setLastModified(System.currentTimeMillis())
            input.channel.position(0)
            destination().use { output ->
                var done = 0L
                while (done < expected) {
                    currentCoroutineContext().ensureActive()
                    valid(authorized())
                    val n = input.read(bytes)
                    valid(n > 0)
                    output.write(bytes, 0, n)
                    done += n
                    progress(done, expected)
                }
            }
        }
        return true
    }

    fun temporary(): File {
        root.mkdirs()
        return File.createTempFile("original-", ".tmp", root)
    }

    // The caller holds the SQLite write transaction before acquiring the reader lock.
    fun removeIfIdle(db: SQLiteDatabase, entry: ChatFile, key: Array<String>): Boolean = synchronized(readers) {
        val target = file(entry.room, entry.message, entry.media)
        if (target in readers || !target.isFile || !target.delete()) return@synchronized false
        db.execSQL("UPDATE automatic_files SET cached=0 WHERE room=? AND id=? AND media=?", key)
        db.delete("local_originals", "room=? AND id=? AND media=?", key)
        true
    }

    fun purge(db: SQLiteDatabase) {
        if (!db.rawQuery("SELECT 1 FROM local_originals WHERE obsolete=1 LIMIT 1", null).use { it.moveToFirst() }) return
        db.beginTransaction()
        try {
            db.rawQuery("SELECT room,id,media FROM local_originals WHERE obsolete=1", null).use { rows ->
                while (rows.moveToNext()) {
                    val target = file(UUID.fromString(rows.getString(0)), UUID.fromString(rows.getString(1)),
                        UUID.fromString(rows.getString(2)))
                    check(target.delete() || !target.exists())
                }
            }
            db.execSQL("""UPDATE automatic_files SET cached=0 WHERE EXISTS(SELECT 1 FROM local_originals l
                WHERE l.room=automatic_files.room AND l.id=automatic_files.id AND l.media=automatic_files.media AND l.obsolete=1)""")
            db.delete("local_originals", "obsolete=1", null)
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }
}
