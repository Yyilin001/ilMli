package com.composeim.search

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.Closeable
import java.io.File
import java.security.MessageDigest

data class Document(
    val id: String,
    val group: String,
    val version: Long,
    val timestamp: Long,
    val fields: Map<String, String>,
    val previewOnly: Boolean = false,
)

sealed interface Change {
    data class Upsert(val document: Document) : Change
    data class Delete(val id: String, val version: Long) : Change
    data class ClearGroup(val group: String, val version: Long) : Change
}

data class SearchRequest(
    val query: String,
    val group: String? = null,
    val from: Long = Long.MIN_VALUE,
    val through: Long = Long.MAX_VALUE,
    val pageSize: Int = 50,
)

data class Hit(val document: Document, val matches: Map<String, List<TextRange>>)
data class Page(val hits: List<Hit>, val next: SearchCursor?, val truncated: Boolean)
internal data class Candidate(val id: String, val version: Long)
class SearchCursor internal constructor(
    internal val owner: Any,
    internal val request: SearchRequest,
    internal val candidates: List<Candidate>,
    internal val position: Int,
    internal val truncated: Boolean,
)

/** One database per account. Source fields, version barriers and FTS changes commit atomically. */
class SearchIndex private constructor(
    private val db: SQLiteDatabase,
    private val mode: TextMode,
    private val maximumResults: Int,
) : Closeable {
    private val lock = Mutex()
    private val owner = Any()

    /** Stable across opens, different after the derived database is recreated. */
    lateinit var generation: String
        private set

    companion object {
        /** Set reimportFrom only for a derived index whose owner replays all documents on generation change. */
        suspend fun open(
            context: Context,
            account: String,
            mode: TextMode = TextMode.ASCII_CASE_INSENSITIVE,
            maximumResults: Int = 5000,
            reimportFrom: TextMode? = null,
        ): SearchIndex = withContext(Dispatchers.IO) {
            require(account.isNotBlank() && maximumResults in 1..100000)
            val digest = MessageDigest.getInstance("SHA-256").digest(account.encodeToByteArray())
                .joinToString("") { "%02x".format(it) }
            val file = File(context.noBackupFilesDir, "search-$digest.db")
            val db = SQLiteDatabase.openOrCreateDatabase(file, null)
            try {
                val index = SearchIndex(db, mode, maximumResults)
                index.transaction {
                    val tables = db.rawQuery("""SELECT name FROM sqlite_master WHERE type='table'
                        AND name IN ('documents','fields','terms','index_identity','metadata')""", null).use {
                        buildSet { while (it.moveToNext()) add(it.getString(0)) }
                    }
                    val missingSource = ("index_identity" in tables || "metadata" in tables) &&
                        ("documents" !in tables || "fields" !in tables)
                    db.execSQL("CREATE TABLE IF NOT EXISTS documents(id TEXT PRIMARY KEY, grp TEXT, version INTEGER NOT NULL, ts INTEGER, preview INTEGER)")
                    db.execSQL("CREATE TABLE IF NOT EXISTS barriers(grp TEXT PRIMARY KEY, version INTEGER NOT NULL)")
                    db.execSQL("CREATE TABLE IF NOT EXISTS fields(doc TEXT, name TEXT, body BLOB, PRIMARY KEY(doc,name))")
                    db.execSQL("CREATE VIRTUAL TABLE IF NOT EXISTS terms USING fts4(tokens, tokenize=simple)")
                    db.execSQL("CREATE TABLE IF NOT EXISTS metadata(mode TEXT NOT NULL)")
                    val stored = db.rawQuery("SELECT mode FROM metadata", null).use {
                        if (it.moveToFirst()) it.getString(0) else null
                    }
                    val upgrading = stored != null && stored != mode.name
                    if (stored == null) db.execSQL("INSERT INTO metadata VALUES(?)", arrayOf(mode.name))
                    if (upgrading) {
                        require(stored == reimportFrom?.name) { "Index mode mismatch" }
                        db.execSQL("UPDATE metadata SET mode=?", arrayOf(mode.name))
                    }
                    db.execSQL("CREATE TABLE IF NOT EXISTS index_identity(slot INTEGER PRIMARY KEY, token TEXT NOT NULL)")
                    if (missingSource || upgrading) {
                        // A surviving version must not suppress replay of its missing fields.
                        // Preserve tombstones and group barriers while dropping orphaned rows.
                        db.execSQL("DELETE FROM terms")
                        db.execSQL("DELETE FROM fields")
                        db.execSQL("DELETE FROM documents WHERE grp IS NOT NULL")
                        db.execSQL("DELETE FROM index_identity")
                    }
                    db.execSQL("INSERT OR IGNORE INTO index_identity VALUES(1,hex(randomblob(16)))")
                    index.generation = db.rawQuery("SELECT token FROM index_identity WHERE slot=1", null).use {
                        check(it.moveToFirst())
                        it.getString(0)
                    }
                    if ("terms" !in tables && !missingSource && !upgrading) index.populateTerms { ensureActive() }
                }
                index
            } catch (failure: Throwable) {
                db.close()
                throw failure
            }
        }
    }

    private inline fun <T> transaction(block: () -> T): T {
        db.beginTransaction()
        try {
            val result = block()
            db.setTransactionSuccessful()
            return result
        } finally {
            db.endTransaction()
        }
    }

    private fun version(sql: String, key: String): Long? =
        db.rawQuery(sql, arrayOf(key)).use { if (it.moveToFirst()) it.getLong(0) else null }

    private fun erase(id: String, version: Long) {
        db.execSQL("DELETE FROM terms WHERE docid IN (SELECT rowid FROM fields WHERE doc=?)", arrayOf(id))
        db.delete("fields", "doc=?", arrayOf(id))
        db.execSQL("INSERT OR REPLACE INTO documents(id,version) VALUES(?,?)", arrayOf<Any>(id, version))
    }

    private fun write(id: String, version: Long, doc: Document?, check: () -> Unit) {
        require(id.isNotEmpty() && '\u0000' !in id)
        val old = version("SELECT version FROM documents WHERE id=?", id)
        if (old != null && old >= version) return
        if (doc != null) {
            val barrier = version("SELECT version FROM barriers WHERE grp=?", doc.group)
            if (barrier != null && barrier >= version) return
            require(doc.fields.values.sumOf { it.encodeToByteArray().size.toLong() } <= 1_048_576)
        }
        erase(id, version)
        if (doc == null) return
        db.execSQL("UPDATE documents SET grp=?, ts=?, preview=? WHERE id=?",
            arrayOf<Any>(doc.group, doc.timestamp, if (doc.previewOnly) 1 else 0, id))
        for ((name, text) in doc.fields) {
            val encoded = SubstringSearchText.encodeForIndex(text, mode, check)
            db.execSQL("INSERT INTO fields VALUES(?,?,?)", arrayOf(id, name, text.encodeToByteArray()))
            db.execSQL("INSERT INTO terms(docid,tokens) VALUES(last_insert_rowid(),?)", arrayOf(encoded))
        }
    }

    private fun clear(group: String, version: Long, check: () -> Unit) {
        val current = version("SELECT version FROM barriers WHERE grp=?", group)
        if (current != null && current >= version) return
        db.execSQL("INSERT OR REPLACE INTO barriers VALUES(?,?)", arrayOf<Any>(group, version))
        val ids = db.rawQuery("SELECT id FROM documents WHERE grp=? AND version<=?", arrayOf(group, version.toString())).use {
            buildList { while (it.moveToNext()) add(it.getString(0)) }
        }
        for (id in ids) {
            check()
            erase(id, version)
        }
    }

    /** Forget a derived cache without creating tombstones for a future authorized reimport. */
    suspend fun evictGroup(group: String) = withContext(Dispatchers.IO) {
        lock.withLock {
            transaction {
                db.execSQL("""DELETE FROM terms WHERE docid IN
                    (SELECT f.rowid FROM fields f JOIN documents d ON d.id=f.doc WHERE d.grp=?)""", arrayOf(group))
                db.execSQL("DELETE FROM fields WHERE doc IN (SELECT id FROM documents WHERE grp=?)", arrayOf(group))
                db.delete("documents", "grp=?", arrayOf(group))
                ensureActive()
            }
        }
    }

    suspend fun apply(changes: List<Change>) = withContext(Dispatchers.IO) {
        lock.withLock {
            transaction {
                for (change in changes) {
                    ensureActive()
                    when (change) {
                        is Change.Upsert -> with(change.document) { write(id, version, this) { ensureActive() } }
                        is Change.Delete -> write(change.id, change.version, null) { ensureActive() }
                        is Change.ClearGroup -> clear(change.group, change.version) { ensureActive() }
                    }
                }
                ensureActive()
            }
        }
    }

    private fun candidates(request: SearchRequest, phrase: String, check: () -> Unit): List<Candidate> {
        val args = mutableListOf("\"$phrase\"", request.from.toString(), request.through.toString())
        val filter = if (request.group == null) "" else {
            args.add(request.group)
            "AND d.grp=?"
        }
        val sql = """
            SELECT DISTINCT d.id,d.version,d.ts FROM terms
            JOIN fields f ON f.rowid=terms.docid JOIN documents d ON d.id=f.doc
            WHERE terms MATCH ? AND d.ts BETWEEN ? AND ? $filter
            ORDER BY d.ts DESC,d.id DESC LIMIT ${maximumResults + 1}
        """.trimIndent()
        return db.rawQuery(sql, args.toTypedArray()).use {
            buildList {
                while (it.moveToNext()) {
                    check()
                    add(Candidate(it.getString(0), it.getLong(1)))
                }
            }
        }
    }

    private fun hit(item: Candidate, pattern: SubstringSearchText, check: () -> Unit): Hit? {
        val doc = db.rawQuery("SELECT grp,ts,preview FROM documents WHERE id=? AND version=? AND grp IS NOT NULL",
            arrayOf(item.id, item.version.toString())).use {
            if (!it.moveToFirst()) return null
            Document(item.id, it.getString(0), item.version, it.getLong(1), emptyMap(), it.getInt(2) != 0)
        }
        val fields = mutableMapOf<String, String>()
        val matches = mutableMapOf<String, List<TextRange>>()
        db.rawQuery("SELECT name,body FROM fields WHERE doc=?", arrayOf(item.id)).use {
            while (it.moveToNext()) {
                val name = it.getString(0)
                val text = it.getBlob(1).decodeToString()
                fields[name] = text
                val ranges = pattern.matchingRanges(text, check)
                if (ranges.isNotEmpty()) matches[name] = ranges
            }
        }
        return if (matches.isEmpty()) null else Hit(doc.copy(fields = fields), matches)
    }

    suspend fun search(request: SearchRequest, after: SearchCursor? = null): Page = withContext(Dispatchers.IO) {
        lock.withLock {
            require(after == null || (after.owner === owner && after.request == request)) { "Stale cursor" }
            require(request.pageSize > 0 && request.from <= request.through)
            val pattern = SubstringSearchText(request.query, mode)
            require(pattern.encodedPhrase.isNotEmpty() && pattern.encodedPhrase.count { it == ' ' } < 128)
            val items = after?.candidates ?: candidates(request, pattern.encodedPhrase) { ensureActive() }
            val truncated = items.size > maximumResults
            val limit = minOf(items.size, maximumResults)
            var i = after?.position ?: 0
            val hits = mutableListOf<Hit>()
            while (i < limit && hits.size < request.pageSize) {
                ensureActive()
                hit(items[i++], pattern) { ensureActive() }?.let(hits::add)
            }
            val next = if (i < limit) SearchCursor(owner, request, items, i, truncated) else null
            Page(hits, next, truncated)
        }
    }

    suspend fun rebuild() = withContext(Dispatchers.IO) {
        lock.withLock {
            transaction {
                db.execSQL("DELETE FROM terms")
                populateTerms { ensureActive() }
                ensureActive()
            }
        }
    }

    private fun populateTerms(check: () -> Unit) {
        db.rawQuery("SELECT rowid,body FROM fields", null).use {
            while (it.moveToNext()) {
                check()
                val encoded = SubstringSearchText.encodeForIndex(it.getBlob(1).decodeToString(), mode, check)
                db.execSQL("INSERT INTO terms(docid,tokens) VALUES(?,?)", arrayOf<Any>(it.getLong(0), encoded))
            }
        }
    }

    override fun close() = db.close()
}
