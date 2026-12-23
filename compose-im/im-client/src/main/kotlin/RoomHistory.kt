package com.composeim.client

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.os.CancellationSignal
import android.os.OperationCanceledException
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine
import com.composeim.search.TextMode
import com.composeim.search.Change
import com.composeim.search.Document
import com.composeim.search.Page
import com.composeim.search.SearchCursor
import com.composeim.search.SearchIndex
import com.composeim.search.SearchRequest
import com.composeim.network.RealtimeSession
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

enum class AttachmentKind { IMAGE, ANIMATED_IMAGE, VIDEO, AUDIO, FILE, UNKNOWN }

data class AttachmentInfo(val name: String, val type: String, val size: Long, val thumb: com.google.protobuf.ByteString?,
                          val durationMillis: Long? = null, val kind: AttachmentKind = AttachmentKind.UNKNOWN)
data class CallSummary(val video: Boolean, val durationMillis: Long, val reason: Int)

data class ForwardedFrom(val message: UUID, val sender: UUID)

data class RoomMessage(
    val id: UUID, val sender: UUID, val sequence: Long, val revision: Long,
    val createdAtMillis: Long, val text: String, val withdrawn: Boolean, val media: List<UUID>, val reply: UUID? = null,
    val attachments: Map<UUID, AttachmentInfo> = emptyMap(), val call: CallSummary? = null, val spans: List<TextSpan> = emptyList(),
    val mentions: List<MentionTarget> = emptyList(), val forwardedFrom: ForwardedFrom? = null,
    val timelineSequence: Long = sequence,
)

data class GroupBoard(val body: String = "", val revision: Long = 0, val pinned: Set<UUID> = emptySet(),
                      val policyRevision: Long = 0, val membershipRevision: Long = 0,
    val memberMuteUntilMillis: Long = 0)

data class RoomCoverage(val through: Long, val head: Long, val trimmed: Long, val gaps: List<LongRange>,
    val historyIncomplete: Boolean = false)

class RoomHistory(context: Context, private val account: Identity) {
    private val app = context.applicationContext
    private val originals = LocalOriginals(transferDirectory(context.noBackupFilesDir, account))
    private val namespace = "rooms-${account.user}-${account.device}"
    private val file = historyFile(context.noBackupFilesDir, account)
    private companion object {
        val gates = Array(64) { Mutex() }
        val imports = Array(32) { Mutex() }
    }

    // SQLite changes schema_version on DDL. Keep the observation local to this account
    // instance and leave user_version to the media column migrations.
    @Volatile private var installedSchema: Long? = null

    private fun SQLiteDatabase.schemaVersion() =
        compileStatement("PRAGMA schema_version").use { it.simpleQueryForLong() }

    private fun <T> database(block: (SQLiteDatabase) -> T) = SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
        if (installedSchema != db.schemaVersion()) {
            db.beginTransaction()
            val version = try {
                installHistory(db)
                db.schemaVersion().also { db.setTransactionSuccessful() }
            } finally { db.endTransaction() }
            installedSchema = version
        }
        block(db)
    }

    private fun installHistory(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE IF NOT EXISTS rooms(id TEXT PRIMARY KEY, cursor INTEGER, trimmed INTEGER)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS messages(room TEXT,id TEXT,seq INTEGER,revision INTEGER,
            sender TEXT,created INTEGER,body TEXT,withdrawn INTEGER,PRIMARY KEY(room,id),UNIQUE(room,seq))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS presentation(room TEXT,id TEXT,value BLOB,PRIMARY KEY(room,id))""")
        db.execSQL("CREATE TABLE IF NOT EXISTS events(room TEXT,seq INTEGER,event TEXT,PRIMARY KEY(room,seq),UNIQUE(room,event))")
        db.execSQL("""CREATE TABLE IF NOT EXISTS coverage(room TEXT,lo INTEGER,hi INTEGER,PRIMARY KEY(room,lo))""")
        db.execSQL("CREATE TABLE IF NOT EXISTS membership_heads(room TEXT PRIMARY KEY,revision INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS room_controls(room TEXT PRIMARY KEY,seq INTEGER NOT NULL,frozen INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS own_group_mutes(room TEXT PRIMARY KEY, until_ms INTEGER NOT NULL)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS group_sending(room TEXT PRIMARY KEY,
            membership INTEGER NOT NULL, policy INTEGER NOT NULL, restricted INTEGER NOT NULL)""")
        db.execSQL("CREATE TABLE IF NOT EXISTS policy_heads(room TEXT PRIMARY KEY,revision INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE IF NOT EXISTS announcements(room TEXT PRIMARY KEY,revision INTEGER,body TEXT)")
        db.execSQL("CREATE TABLE IF NOT EXISTS pins(room TEXT,id TEXT,seq INTEGER,active INTEGER,PRIMARY KEY(room,id))")
        db.execSQL("CREATE TABLE IF NOT EXISTS incomplete_history(room TEXT PRIMARY KEY)")
        db.execSQL("CREATE TABLE IF NOT EXISTS heads(room TEXT PRIMARY KEY,seq INTEGER)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS pending_edits(
            room TEXT,id TEXT,revision INTEGER,removed INTEGER,body TEXT,PRIMARY KEY(room,id))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS local_originals(room TEXT,id TEXT,media TEXT,
            obsolete INTEGER NOT NULL, PRIMARY KEY(room,id,media))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS automatic_files(room TEXT,id TEXT,media TEXT,
            cached INTEGER NOT NULL, PRIMARY KEY(room,id,media))""")
        for (event in listOf("DELETE", "UPDATE")) {
            val condition = if (event == "UPDATE") "WHEN NEW.withdrawn=1" else ""
            db.execSQL("""CREATE TRIGGER IF NOT EXISTS original_$event AFTER $event ON messages $condition BEGIN
                UPDATE local_originals SET obsolete=1 WHERE room=OLD.room AND id=OLD.id;
                DELETE FROM automatic_files WHERE room=OLD.room AND id=OLD.id;
            END""")
        }
        db.installMessageEdits()
        db.installRoomAccess()
        db.installMediaColumn("messages")
        db.installFileIndex()
        db.execSQL("""CREATE TABLE IF NOT EXISTS search_pending(
            room TEXT,id TEXT,revision INTEGER,PRIMARY KEY(room,id))""")
        for (event in listOf("INSERT", "UPDATE")) {
            db.execSQL("""CREATE TRIGGER IF NOT EXISTS search_$event AFTER $event ON messages BEGIN
                INSERT OR REPLACE INTO search_pending VALUES(NEW.room, NEW.id, NEW.revision);
            END""")
        }
    }

    private fun SQLiteDatabase.installDirectory() {
        execSQL("""CREATE TABLE IF NOT EXISTS directory(room TEXT PRIMARY KEY, kind TEXT, membership INTEGER,
            epoch INTEGER, head INTEGER, trimmed INTEGER, read_mark INTEGER, latest_own INTEGER, unread INTEGER,
            message TEXT, sender TEXT, seq INTEGER, revision INTEGER, body TEXT, media_count INTEGER, created INTEGER)""")
    }

    internal suspend fun saveDirectory(rows: List<Conversation>) = withContext(Dispatchers.IO) {
        database { db ->
            db.installDirectory()
            db.beginTransaction()
            try {
                db.delete("directory", null, null)
                for (row in rows) {
                    ensureActive()
                    val status = row.status as? ConversationStatus.Ready ?: continue
                    val entry = row.entry
                    if (entry.kind == ConversationKind.GROUP && db.rawQuery(
                            "SELECT 1 FROM room_access WHERE room=? AND (member=0 OR revision>?)",
                            arrayOf(entry.room.toString(), entry.membership.toString())
                        ).use { it.moveToFirst() }) continue
                    val preview = status.preview
                    db.execSQL("INSERT INTO directory VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", arrayOf<Any?>(
                        entry.room.toString(), entry.kind.name, entry.membership, entry.ownerEpoch, status.head,
                        status.trimmed, status.readThrough, status.latestOwn, status.unreadCount,
                        preview?.message?.toString(), preview?.sender?.toString(), preview?.sequence, preview?.revision,
                        preview?.text, preview?.mediaCount, preview?.createdAtMillis))
                }
                db.reconcileFileIndex()
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        requestIndexUpdate()
    }

    private fun <T> fileTransaction(block: SQLiteDatabase.() -> T): T = database { db ->
        db.installDirectory()
        db.beginTransaction()
        try { db.block().also { db.setTransactionSuccessful() } }
        finally { db.endTransaction() }
    }

    suspend fun pendingWithdrawals(room: UUID) = withContext(Dispatchers.IO) {
        database { it.readWithdrawals(account, room) }
    }

    internal suspend fun stageWithdrawal(command: Mutation, active: () -> Boolean) = withContext(Dispatchers.IO) {
        fileTransaction { active() && stageWithdrawal(account, command) }
    }

    internal suspend fun resolveWithdrawal(command: Mutation, result: MutationResult) = withContext(Dispatchers.IO) {
        require(command.actor == account.user && command.change == MessageChange.Withdraw)
        if (result !is MutationResult.Pending) database { db ->
            db.delete("message_withdrawals", "room=? AND id=? AND operation=?",
                arrayOf(command.room.toString(), command.message.toString(), command.operation.toString()))
        }
    }

    suspend fun savedEdits(room: UUID) = withContext(Dispatchers.IO) {
        database { it.readMessageEdits(account, room) }
    }

    internal suspend fun saveEdit(room: UUID, edit: SavedMessageEdit, active: () -> Boolean) = withContext(Dispatchers.IO) {
        fileTransaction { active() && storeMessageEdit(account, room, edit) }
    }

    suspend fun discardEdit(room: UUID, message: UUID) = withContext(Dispatchers.IO) {
        database { it.delete("message_edits", "room=? AND id=? AND operation IS NULL",
            arrayOf(room.toString(), message.toString())) }
    }

    suspend fun resolveEdit(command: Mutation, result: MutationResult) = withContext(Dispatchers.IO) {
        require(command.actor == account.user && command.change is MessageChange.Edit)
        val key = arrayOf(command.room.toString(), command.message.toString(), command.operation.toString())
        database { db ->
            when (result) {
                is MutationResult.Committed -> db.execSQL(
                    "DELETE FROM message_edits WHERE room=? AND id=? AND operation=?", key)
                is MutationResult.Rejected -> db.execSQL(
                    "UPDATE message_edits SET operation=NULL, deadline=NULL WHERE room=? AND id=? AND operation=?", key)
                MutationResult.Pending -> Unit
            }
        }
    }

    suspend fun fileProgress(query: RoomFileQuery) = withContext(Dispatchers.IO) {
        database { it.installDirectory(); it.progress(query) }
    }

    suspend fun syncFiles(resources: Resources, query: RoomFileQuery, restart: Boolean = false) =
        withContext(Dispatchers.IO) {
            val scan = fileTransaction { startScan(query, restart) }
            val page = try { resources.queryDirectory(account, query, scan) }
            catch (error: AccountFailure) {
                if (error.status !in setOf(400, 403, 404)) throw error
                ensureActive()
                fileTransaction { rejectScan(query, scan, error.status != 400) }
                requestIndexUpdate()
                if (error.status == 400) throw error
                return@withContext RoomFileProgress.DENIED
            }
            ensureActive()
            fileTransaction {
                applyScan(query, scan, page)
                ensureActive()
            }
            requestIndexUpdate()
            if (page.cursor == null) RoomFileProgress.COMPLETE else RoomFileProgress.MORE
        }

    suspend fun files(query: FileQuery = FileQuery(), after: FileCursor? = null, limit: Int = 40): ChatFilePage =
        readHistory { db, signal ->
            db.installDirectory()
            db.filePage(account, query, after, limit, signal, originals)
        }

    suspend fun originalUsage(clearBefore: Long? = null) = reviewCache(clearBefore = clearBefore).originals

    suspend fun reviewCache(external: List<CacheCharge> = emptyList(), clearBefore: Long? = null,
        update: CacheQuota? = null) = withContext(Dispatchers.IO) {
        val result = database { originals.usage(it, clearBefore, external, update) }
        if (update != null) candidateRevision.update { it + 1 }
        if (result.originals.removed > 0) fileRevision.update { it + 1 }
        result
    }

    suspend fun retainedBytes() = originalUsage().retained

    private enum class OriginalMode { RETAIN, DOWNLOAD, AUTOMATIC }

    suspend fun retain(entry: ChatFile, resources: Resources) = storeOriginal(entry, resources, OriginalMode.RETAIN)

    suspend fun downloadOriginal(entry: ChatFile, resources: Resources) =
        storeOriginal(entry, resources, OriginalMode.DOWNLOAD)

    suspend fun cacheOriginal(entry: ChatFile, resources: Resources) = storeOriginal(entry, resources, OriginalMode.AUTOMATIC)

    private fun SQLiteDatabase.originalKey(room: UUID, message: UUID, media: UUID): Array<String> {
        val args = arrayOf(room.toString(), message.toString())
        val accessible = rawQuery("""SELECT m.media FROM file_sources m JOIN directory d ON d.room=m.room
            LEFT JOIN room_access a ON a.room=m.room WHERE m.room=? AND m.id=?
            AND (m.membership IS NULL OR m.membership=d.membership)
            AND NOT EXISTS(SELECT 1 FROM file_denials x WHERE x.room=m.room)
            AND (a.room IS NULL OR (a.member=1 AND a.revision<=d.membership))""", args).use {
            while (it.moveToNext()) if (media in it.getString(0).mediaIds()) return@use true
            false
        }
        check(accessible)
        return args + media.toString()
    }

    suspend fun checkFileAccess(entry: ChatFile) = checkFileAccess(entry.room, entry.message, entry.media)

    suspend fun checkFileAccess(room: UUID, message: UUID, media: UUID) {
        withContext(Dispatchers.IO) { database { it.installDirectory(); it.originalKey(room, message, media) } }
    }

    private fun SQLiteDatabase.recordEvictionPolicy(key: Array<String>, retained: Boolean) {
        execSQL("INSERT OR REPLACE INTO automatic_files VALUES(?,?,?,?)",
            arrayOf<Any>(key[0], key[1], key[2], if (retained) 0 else 1))
    }

    private suspend fun storeOriginal(entry: ChatFile, resources: Resources, mode: OriginalMode) = withContext(Dispatchers.IO) {
        val automatic = mode == OriginalMode.AUTOMATIC
        if (automatic) require(entry.info.size > 0 && !entry.retained && !entry.automaticAttempted)
        if (entry.info.size > 0) check(entry.info.size < (app.noBackupFilesDir.usableSpace - 128L * 1024 * 1024) / 2)
        val temp = originals.temporary()
        try {
            resources.fetchOriginal(account, entry, temp, automatic)
            ensureActive()
            fileTransaction {
                val key = originalKey(entry.room, entry.message, entry.media)
                val target = originals.file(entry.room, entry.message, entry.media)
                if (mode != OriginalMode.RETAIN && target.isFile &&
                    rawQuery("SELECT 1 FROM local_originals WHERE room=? AND id=? AND media=? AND obsolete=0", key)
                        .use { it.moveToFirst() }) return@fileTransaction
                if (automatic && rawQuery("SELECT 1 FROM automatic_files WHERE room=? AND id=? AND media=?", key)
                        .use { it.moveToFirst() }) return@fileTransaction
                recordEvictionPolicy(key, retained = mode == OriginalMode.RETAIN)
                execSQL("INSERT OR REPLACE INTO local_originals VALUES(?,?,?,0)", key)
                check(temp.renameTo(target))
            }
            fileRevision.update { it + 1 }
        } finally { temp.delete() }
    }

    /** Change only the local eviction policy. Opening bytes still requires a fresh plan. */
    suspend fun setOriginalRetained(entry: ChatFile, retained: Boolean) = withContext(Dispatchers.IO) {
        fileTransaction {
            val key = originalKey(entry.room, entry.message, entry.media)
            val target = originals.file(entry.room, entry.message, entry.media)
            check(target.isFile && target.length() > 0)
            check(rawQuery("SELECT 1 FROM local_originals WHERE room=? AND id=? AND media=? AND obsolete=0", key)
                .use { it.moveToFirst() })
            recordEvictionPolicy(key, retained)
        }
        fileRevision.update { it + 1 }
    }

    /** Recheck the persisted flag at confirmation time, including changes by another screen. */
    suspend fun removeCachedOriginal(entry: ChatFile): Boolean = withContext(Dispatchers.IO) {
        val removed = fileTransaction {
            val key = arrayOf(entry.room.toString(), entry.message.toString(), entry.media.toString())
            val cached = rawQuery("""SELECT 1 FROM local_originals l JOIN automatic_files f USING(room,id,media)
                WHERE room=? AND id=? AND media=? AND obsolete=0 AND cached=1""", key).use { it.moveToFirst() }
            if (!cached) return@fileTransaction false
            originals.removeIfIdle(this, entry, key)
        }
        if (removed) fileRevision.update { it + 1 }
        removed
    }

    internal suspend fun directory(details: Map<UUID, ConversationDetails>) = withContext(Dispatchers.IO) {
        database { db ->
            db.installDirectory()
            db.rawQuery("SELECT * FROM directory ORDER BY rowid", null).use { cursor ->
                buildList {
                    with(cursor) {
                        while (moveToNext()) {
                            val room = UUID.fromString(getString(0))
                            val entry = DirectoryEntry(room, ConversationKind.valueOf(getString(1)), getLong(2), getLong(3))
                            // A cached preview from before the viewer rejoined cannot authorize the new membership.
                            val detail = details[room] ?: ConversationDetails()
                            if (entry.kind == ConversationKind.GROUP && (detail.groupRevoked ||
                                detail.name.isNullOrBlank() || entry.membership < detail.viewerMembershipRevision)) continue
                            val preview = if (isNull(9)) null else ConversationPreview(UUID.fromString(getString(9)),
                                UUID.fromString(getString(10)), getLong(11), getLong(12), getString(13), getInt(14), getLong(15))
                            val ready = ConversationStatus.Ready(getLong(4), getLong(5), getLong(6), getLong(7), getInt(8), preview)
                            add(Conversation(entry, ready, detail))
                        }
                    }
                }
            }
        }
    }

    // Durable work lives in search_pending and search_evictions. This channel is only a wakeup.
    // A cache publication updates the browser without restarting its own history scan.
    private val candidateRevision = MutableStateFlow(0L)
    val downloadChanges = candidateRevision.asStateFlow()
    private val fileRevision = MutableStateFlow(0L)
    val fileChanges = fileRevision.asStateFlow()

    private val indexChanges = Channel<Unit>(Channel.CONFLATED)

    internal fun requestIndexUpdate() {
        candidateRevision.update { it + 1 }
        fileRevision.update { it + 1 }
        indexChanges.trySend(Unit)
    }

    internal suspend fun maintainSearchIndex() = withContext(Dispatchers.IO) {
        requestIndexUpdate()
        var backoff = 1_000L
        for (change in indexChanges) {
            delay(100)
            indexChanges.tryReceive()
            try {
                database { originals.purge(it) }
                withSearch { prepare() }
                backoff = 1_000L
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                currentCoroutineContext().ensureActive()
                // A derived index failure must not disconnect the account or log message content.
                android.util.Log.w("HistoryIndex", "Index update deferred (${failure.javaClass.simpleName})")
                delay(backoff)
                backoff = minOf(backoff * 2, 60_000L)
                requestIndexUpdate()
            }
        }
    }

    /** One cursor lifetime per search session. A cancelled import leaves pending rows for the next session. */
    suspend fun <T> withSearch(block: suspend MessageSearch.() -> T): T =
        SearchIndex.open(app, namespace, TextMode.COMPATIBILITY_CASE_INSENSITIVE,
            reimportFrom = TextMode.ASCII_CASE_INSENSITIVE).use { MessageSearch(it).block() }

    inner class MessageSearch internal constructor(private val index: SearchIndex) {
        suspend fun search(request: SearchRequest, after: SearchCursor? = null, maskSpoilers: Boolean = false): Page =
            validatedPage(request, after, maskSpoilers) { _, _ -> }

        internal suspend fun validatedPage(request: SearchRequest, after: SearchCursor?, maskSpoilers: Boolean,
            onSender: (String, UUID) -> Unit): Page = withContext(Dispatchers.IO) {
            flush()
            val page = index.search(request, after)
            // A concurrent edit or removal may already be committed in the room database.
            val matches = database { db ->
                page.hits.mapNotNull { hit ->
                    val doc = hit.document
                    db.rawQuery("SELECT spans,sender FROM messages WHERE room=? AND id=? AND revision=? AND withdrawn=0",
                        arrayOf(doc.group, doc.id, doc.version.toString())).use {
                        if (!it.moveToFirst()) return@use null
                        onSender(doc.id, UUID.fromString(it.getString(1)))
                        if (maskSpoilers && it.spans(0).any { span -> span.kind == TextStyleKind.SPOILER })
                            hit.copy(document = doc.copy(fields = mapOf("text" to "[隐藏内容]")), matches = emptyMap())
                        else hit
                    }
                }
            }
            page.copy(hits = matches)
        }

        internal suspend fun prepare() = flush()

        suspend fun rebuild() = withContext(Dispatchers.IO) {
            flush(force = true)
            index.rebuild()
        }

        private suspend fun flush(force: Boolean = false) = imports[account.hashCode() and 31].withLock {
            // Checkpoint and queue the same snapshot atomically. Import can then resume
            // after cancellation even if the process dies before the first index write.
            val watermark = database { db ->
                db.beginTransaction()
                try {
                    db.execSQL("CREATE TABLE IF NOT EXISTS search_target(slot INTEGER PRIMARY KEY, token TEXT NOT NULL)")
                    val current = db.rawQuery("SELECT token FROM search_target WHERE slot=1", null)
                        .use { it.moveToFirst() && it.getString(0) == index.generation }
                    if (!current || force) {
                        db.execSQL("INSERT OR REPLACE INTO search_pending SELECT room,id,revision FROM messages")
                        db.execSQL("INSERT OR REPLACE INTO search_target VALUES(1,?)", arrayOf(index.generation))
                    }
                    // Bound this pass even when new messages keep arriving.
                    val last = db.rawQuery("SELECT COALESCE(MAX(rowid),0) FROM search_pending", null).use {
                        check(it.moveToFirst())
                        it.getLong(0)
                    }
                    db.setTransactionSuccessful()
                    last
                } finally { db.endTransaction() }
            }
            while (true) {
                currentCoroutineContext().ensureActive()
                // Another membership may have committed while the prior index batch was in flight.
                val evictions = database { db ->
                    db.rawQuery("SELECT room,token FROM search_evictions", null).use {
                        buildList { while (it.moveToNext()) add(it.getString(0) to it.getString(1)) }
                    }
                }
                for ((room, token) in evictions) {
                    index.evictGroup(room)
                    database { it.delete("search_evictions", "room=? AND token=?", arrayOf(room, token)) }
                }
                val batch = database { db ->
                    db.rawQuery("""SELECT m.room,m.id,m.revision,m.created,m.body,m.withdrawn,a.value
                        FROM search_pending p JOIN messages m ON p.room=m.room AND p.id=m.id
                        LEFT JOIN presentation a ON a.room=m.room AND a.id=m.id
                        WHERE p.revision=m.revision AND p.rowid<=? ORDER BY p.rowid LIMIT 100""", arrayOf(watermark.toString())).use {
                        buildList {
                            while (it.moveToNext()) {
                                val removed = it.getInt(5) != 0
                                val fields = mutableMapOf("text" to it.getString(4))
                                if (!removed && !it.isNull(6)) {
                                    val payload = RoomMessageAcceptedPayload.parseFrom(it.getBlob(6))
                                    for ((position, item) in payload.mediaPresentationsList.withIndex()) {
                                        val name = item.resourceDescriptor.displayName
                                        if (name.isNotBlank()) fields["attachment-$position"] = name
                                    }
                                }
                                add(Document(it.getString(1), it.getString(0), it.getLong(2), it.getLong(3), fields) to removed)
                            }
                        }
                    }
                }
                if (batch.isEmpty()) return@withLock
                index.apply(batch.map { (doc, removed) ->
                    if (removed) Change.Delete(doc.id, doc.version) else Change.Upsert(doc)
                })
                val drained = database { db ->
                    db.beginTransaction()
                    try {
                        for ((doc, _) in batch) {
                            db.delete("search_pending", """room=? AND id=? AND revision=? AND NOT EXISTS
                                (SELECT 1 FROM search_evictions WHERE room=search_pending.room)""",
                                arrayOf(doc.group, doc.id, doc.version.toString()))
                        }
                        // Check before releasing the writer. An empty table can reuse rowids on the next insert.
                        val done = db.rawQuery("""SELECT NOT EXISTS(SELECT 1 FROM search_pending WHERE rowid<=?)
                            AND NOT EXISTS(SELECT 1 FROM search_evictions)""", arrayOf(watermark.toString())).use {
                            check(it.moveToFirst())
                            it.getInt(0) != 0
                        }
                        db.setTransactionSuccessful()
                        done
                    } finally { db.endTransaction() }
                }
                if (drained) return@withLock
            }
        }
    }

    private data class ReadOperation(val through: Long, val id: UUID, val confirmed: Boolean)

    suspend fun markRead(session: RealtimeSession, room: UUID, through: Long): Long = withContext(Dispatchers.IO) {
        require(account == Identity(session.info.user, session.info.device) && through > 0)
        val key = room.toString()
        gates[room.hashCode() and 63].withLock {
            val operation = database { db ->
                db.execSQL("""CREATE TABLE IF NOT EXISTS reads(
                    room TEXT PRIMARY KEY,through INTEGER,operation TEXT,confirmed INTEGER)""")
                val cursor = db.rawQuery("SELECT cursor FROM rooms WHERE id=?", arrayOf(key)).use {
                    require(it.moveToFirst())
                    it.getLong(0)
                }
                require(through <= cursor)
                db.rawQuery("SELECT through,operation,confirmed FROM reads WHERE room=?", arrayOf(key)).use {
                    if (it.moveToFirst() && it.getLong(0) >= through) {
                        ReadOperation(it.getLong(0), UUID.fromString(it.getString(1)), it.getInt(2) == 1)
                    } else {
                        val id = UUID.randomUUID()
                        db.execSQL("INSERT OR REPLACE INTO reads VALUES(?,?,?,0)", arrayOf<Any>(key, through, id.toString()))
                        ReadOperation(through, id, false)
                    }
                }
            }
            if (operation.confirmed) return@withLock operation.through
            val request = RecordReadReceipt.newBuilder().setRoomId(room.wireBytes())
                .setReadThroughRoomSequence(operation.through).setOperationId(operation.id.wireBytes())
            val receipt = session.request(Envelope.newBuilder().setRecordReadReceipt(request).build(),
                Envelope.BodyCase.READ_RECEIPT_RECORDED).readReceiptRecorded
            valid(receipt.roomId.wireUuid() == room && receipt.userId.wireUuid() == account.user &&
                receipt.readThroughRoomSequence >= operation.through)
            database { db ->
                db.execSQL("UPDATE reads SET through=?,confirmed=1 WHERE room=? AND operation=?",
                    arrayOf<Any>(receipt.readThroughRoomSequence, key, operation.id.toString()))
            }
            receipt.readThroughRoomSequence
        }
    }

    internal suspend fun currentMembership(room: UUID) = withContext(Dispatchers.IO) {
        database { it.currentMembership(room.toString()) }
    }

    suspend fun messages(room: UUID, before: Long? = null, limit: Int = 50): List<RoomMessage> =
        readHistory { db, signal -> db.readMessages(room, before, limit, null, signal) }

    /** The database and SQLite cancellation signal belong to a single page, never to a suspended collector. */
    private suspend fun <T> readHistory(block: (SQLiteDatabase, CancellationSignal) -> T): T = withContext(Dispatchers.IO) {
        suspendCancellableCoroutine { continuation ->
            val signal = CancellationSignal()
            continuation.invokeOnCancellation { signal.cancel() }
            try {
                continuation.resume(database { block(it, signal) })
            } catch (cancelled: OperationCanceledException) {
                ensureActive()
                throw cancelled
            }
        }
    }

    internal suspend fun filteredPage(room: UUID, selection: HistorySelection, cursor: HistoryContinuation?,
        size: Int, match: (RoomMessage) -> HistoryHit?): FilteredPage = readHistory { db, signal ->
        val membership = db.currentMembership(room.toString())
        if (membership == null || (cursor != null && membership != cursor.membership))
            return@readHistory FilteredPage(emptyList())
        val hits = mutableListOf<HistoryHit>()
        var before = cursor?.before
        var last = 0L
        var next: HistoryContinuation? = null
        // One extra match establishes continuation. Grow the scan when a batch has false positives.
        var limit = minOf(size + 1, 100)
        scan@ while (true) {
            val rows = db.readMessages(room, before, limit, selection, signal)
            val initialSize = hits.size
            for (row in rows) {
                signal.throwIfCanceled()
                val hit = match(row) ?: continue
                if (hits.size == size) {
                    next = HistoryContinuation(last, membership)
                    break@scan
                }
                hits.add(hit)
                last = row.sequence
            }
            if (rows.size < limit) break
            before = rows.last().sequence
            limit = if (hits.size - initialSize == rows.size) minOf(size - hits.size + 1, 100) else 100
        }
        if (db.currentMembership(room.toString()) != membership) FilteredPage(emptyList())
        else FilteredPage(hits.toList(), next)
    }

    private fun SQLiteDatabase.readMessages(room: UUID, before: Long?, limit: Int,
        selection: HistorySelection?, signal: CancellationSignal): List<RoomMessage> {
        require(limit in 1..500 && (before == null || before > 0))
        val args = mutableListOf(room.toString(), (before?.minus(1) ?: Long.MAX_VALUE).toString())
        val sql = buildString {
            append("""SELECT id,sender,seq,revision,created,body,withdrawn,media,reply,
                (SELECT value FROM presentation p WHERE p.room=messages.room AND p.id=messages.id),spans,COALESCE(timeline,seq) FROM messages
                WHERE room=? AND seq<=?""")
            if (selection != null) {
                append(" AND withdrawn=0 AND created BETWEEN ? AND ?")
                args.add(selection.from.toString())
                args.add(selection.through.toString())
                selection.sender?.let {
                    append(" AND sender=?")
                    args.add(it.toString())
                }
                // Only reject impossible candidates here. Check rich links and server media kinds after decoding.
                when (selection.filter) {
                    HistoryFilter.TEXT -> Unit
                    HistoryFilter.LINK -> append(" AND (spans IS NOT NULL OR instr(lower(body),'http')>0)")
                    else -> append(" AND media<>''")
                }
            }
            append(" ORDER BY seq DESC LIMIT ?")
            args.add(limit.toString())
        }
        return rawQuery(sql, args.toTypedArray(), signal).use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    signal.throwIfCanceled()
                    add(decodeMessage(cursor))
                }
            }
        }
    }

    private fun decodeMessage(cursor: Cursor): RoomMessage {
        val metadata = if (cursor.isNull(9)) null else RoomMessageAcceptedPayload.parseFrom(cursor.getBlob(9))
        val attachments = metadata?.attachmentMap().orEmpty()
        val call = metadata?.takeIf { payload -> payload.hasCallRecord() }?.callRecord?.let { record ->
            CallSummary(record.finalKindValue == 2, record.durationMs, record.endReasonValue)
        }
        return RoomMessage(UUID.fromString(cursor.getString(0)), UUID.fromString(cursor.getString(1)),
            cursor.getLong(2), cursor.getLong(3), cursor.getLong(4), cursor.getString(5), cursor.getInt(6) != 0, cursor.getString(7).mediaIds(),
            cursor.getString(8)?.let(UUID::fromString), java.util.Collections.unmodifiableMap(attachments), call, cursor.spans(10),
            metadata?.targets().orEmpty(), metadata?.forwardedSource(), cursor.getLong(11))
    }

    suspend fun coverage(room: UUID) = withContext(Dispatchers.IO) {
        gates[room.hashCode() and 63].withLock { database { it.coverage(room.toString()) } }
    }

    private fun SQLiteDatabase.coverage(key: String): RoomCoverage {
        val (cursor, trimmed) = rawQuery("SELECT cursor,trimmed FROM rooms WHERE id=?", arrayOf(key)).use {
            if (it.moveToFirst()) it.getLong(0) to it.getLong(1) else 0L to 0L
        }
        val head = rawQuery("SELECT seq FROM heads WHERE room=?", arrayOf(key)).use {
            if (it.moveToFirst()) it.getLong(0) else cursor
        }
        var covered = cursor
        val gaps = mutableListOf<LongRange>()
        rawQuery("SELECT lo,hi FROM coverage WHERE room=? ORDER BY lo", arrayOf(key)).use {
            while (it.moveToNext()) {
                val start = it.getLong(0)
                if (start - 1 > covered) gaps.add(covered + 1 until start)
                covered = maxOf(covered, it.getLong(1))
            }
        }
        if (covered < head) gaps.add(covered + 1..head)
        val incomplete = rawQuery("SELECT 1 FROM incomplete_history WHERE room=?", arrayOf(key)).use { it.moveToFirst() }
        return RoomCoverage(cursor, head, trimmed, gaps, incomplete)
    }

    /** Scanned bounds can include events invisible to the viewer. Never infer coverage from message IDs. */
    suspend fun loadTail(session: RealtimeSession, room: UUID, before: Long = 0, size: Int = 50): RoomCoverage {
        require(account == Identity(session.info.user, session.info.device))
        require(before >= 0 && size in 1..500)
        val grant = withContext(Dispatchers.IO) { database { it.historyGrant(room.toString()) } }
        val request = GroupEventTailPull.newBuilder().setRoomId(room.wireBytes()).setBeforeRoomSequence(before).setPageSize(size)
        val page = session.request(Envelope.newBuilder().setGroupEventTailPull(request).build(),
            Envelope.BodyCase.GROUP_EVENT_TAIL_PAGE).groupEventTailPage
        return applyTail(room, page, before, size, grant)
    }

    internal suspend fun applyTail(room: UUID, page: GroupEventTailPage, before: Long, size: Int, grant: Long? = null) = withContext(Dispatchers.IO) {
        val oldest = page.oldestReturnedSequence
        val newest = page.newestReturnedSequence
        valid(page.roomId.wireUuid() == room && page.eventsCount <= size && oldest in 0..newest &&
            newest <= page.headRoomSequence && page.logTrimmedThroughRoomSequence in 0..page.headRoomSequence &&
            (before == 0L || newest < before) && ((oldest == 0L) == (newest == 0L)) &&
            (oldest > 0 || (page.eventsCount == 0 && !page.hasOlder)))
        val key = room.toString()
        gates[room.hashCode() and 63].withLock {
            database { db ->
                db.commitPage(key, grant, oldest, newest, page.headRoomSequence, page.logTrimmedThroughRoomSequence,
                    page.eventsList) { ensureActive() }
                if (page.eventsCount > 0) requestIndexUpdate()
                db.coverage(key)
            }
        }
    }

    private fun SQLiteDatabase.commitPage(
        key: String, grant: Long?, lo: Long, hi: Long, head: Long, trimmed: Long, events: List<GroupEvent>, check: () -> Unit,
    ): Long {
        beginTransaction()
        try {
            val active = historyGrant(key)
            valid(grant == null || grant == active)
            val prior = coverage(key)
            var previous = 0L
            for (event in events) {
                check()
                val seq = event.roomSequence
                valid(seq > previous && seq in lo..hi && event.hasPayload() && event.payload.kindCase.number > 0)
                previous = seq
                val source = event.sourceEventId.wireUuid().toString()
                val replay = rawQuery("SELECT event FROM events WHERE room=? AND seq=?", arrayOf(key, seq.toString())).use {
                    if (it.moveToFirst()) {
                        valid(it.getString(0) == source)
                        true
                    } else false
                }
                if (!replay) {
                    execSQL("INSERT INTO events VALUES(?,?,?)", arrayOf<Any>(key, seq, source))
                    projectMessage(key, event)
                } else if (event.payload.hasRoomFreezeChanged() || event.payload.hasMemberMuted() || event.payload.hasRolePermissionsChanged() || event.payload.hasMemberRoleChanged() ||
                    event.payload.hasMembershipChanged() || event.payload.hasOwnershipTransferred()) {
                    // Upgrade an older projection that stored the event but no management revisions.
                    projectMessage(key, event)
                } else if (event.payload.hasMessageAccepted()) {
                    restoreAttribution(key, event)
                }
            }
            // A trim that overtakes our previously applied cursor permanently removes a range.
            // A later page with a lower watermark must not erase that fact.
            if (trimmed > prior.through) {
                execSQL("INSERT OR IGNORE INTO incomplete_history(room) VALUES(?)", arrayOf(key))
            }
            val floor = maxOf(trimmed, prior.trimmed)
            var cursor = maxOf(prior.through, floor)
            val ranges = mutableListOf<LongRange>()
            rawQuery("SELECT lo,hi FROM coverage WHERE room=?", arrayOf(key)).use {
                while (it.moveToNext()) ranges.add(it.getLong(0)..it.getLong(1))
            }
            if (hi >= lo && lo > 0) ranges.add(lo..hi)
            val merged = mutableListOf<LongRange>()
            for (range in ranges.sortedBy { it.first }) {
                val last = merged.lastOrNull()
                if (range.first - 1 <= cursor) cursor = maxOf(cursor, range.last)
                else if (last != null && range.first - 1 <= last.last)
                    merged[merged.lastIndex] = last.first..maxOf(last.last, range.last)
                else merged.add(range)
            }
            delete("coverage", "room=?", arrayOf(key))
            merged.forEach { execSQL("INSERT INTO coverage VALUES(?,?,?)", arrayOf<Any>(key, it.first, it.last)) }
            execSQL("INSERT OR REPLACE INTO heads VALUES(?,?)", arrayOf<Any>(key, maxOf(head, cursor, prior.head)))
            execSQL("INSERT OR REPLACE INTO rooms VALUES(?,?,?)", arrayOf<Any>(key, cursor, floor))
            check()
            setTransactionSuccessful()
            return cursor
        } finally { endTransaction() }
    }

    internal suspend fun roomCursors(): Map<UUID, Long> = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("SELECT id,cursor FROM rooms", null).use { rows ->
                buildMap { while (rows.moveToNext()) put(UUID.fromString(rows.getString(0)), rows.getLong(1)) }
            }
        }
    }

    suspend fun synchronize(session: RealtimeSession, room: UUID, pageSize: Int = 100): Long =
        synchronizeRemote(session, room, pageSize, singlePage = false)

    internal suspend fun recoverPage(session: RealtimeSession, room: UUID): Long =
        synchronizeRemote(session, room, 100, singlePage = true)

    private suspend fun synchronizeRemote(session: RealtimeSession, room: UUID, pageSize: Int, singlePage: Boolean): Long {
        require(account == Identity(session.info.user, session.info.device))
        return synchronize(room, pageSize, singlePage) { request ->
            session.request(Envelope.newBuilder().setGroupEventPull(request).build(),
                Envelope.BodyCase.GROUP_EVENT_PAGE).groupEventPage
        }
    }

    internal suspend fun synchronize(room: UUID, pageSize: Int, singlePage: Boolean = false, pull: suspend (GroupEventPull) -> GroupEventPage) =
        withContext(Dispatchers.IO) {
            require(pageSize in 1..500)
            val key = room.toString()
            gates[room.hashCode() and 63].withLock {
                val (grant, cursor) = database { db ->
                    db.historyGrant(key) to db.rawQuery("SELECT cursor FROM rooms WHERE id=?", arrayOf(key)).use {
                        if (it.moveToFirst()) it.getLong(0) else 0L
                    }
                }
                var after = cursor
                do {
                    val page = pull(GroupEventPull.newBuilder().setRoomId(room.wireBytes())
                        .setAfterRoomSequence(after).setPageSize(pageSize).build())
                    ensureActive()
                    valid(page.roomId.wireUuid() == room && page.eventsCount <= pageSize &&
                        page.nextRoomSequence >= after && page.logTrimmedThroughRoomSequence >= 0 &&
                        (!page.hasMore || page.nextRoomSequence > after))
                    after = database { db ->
                        db.commitPage(key, grant, if (after == Long.MAX_VALUE) 0 else after + 1,
                            page.nextRoomSequence, page.nextRoomSequence, page.logTrimmedThroughRoomSequence,
                            page.eventsList) { ensureActive() }
                    }
                    if (page.eventsCount > 0) requestIndexUpdate()
                } while (!singlePage && page.hasMore)
                after
            }
        }

    // A decision is scoped to the authenticated viewer, not the whole role. Retain the
    // version even after lifting a restriction so a delayed denial cannot overwrite it.
    internal suspend fun recordGroupSending(room: UUID, membership: Long, policy: Long, restricted: Boolean) =
        withContext(Dispatchers.IO) {
            require(membership > 0 && policy > 0)
            database { db ->
                db.compileStatement("""INSERT OR REPLACE INTO group_sending
                    SELECT ?1,?2,?3,?4
                    WHERE NOT EXISTS(SELECT 1 FROM room_access WHERE room=?1 AND (member=0 OR revision>?2))
                      AND NOT EXISTS(SELECT 1 FROM membership_heads WHERE room=?1 AND revision>?2)
                      AND NOT EXISTS(SELECT 1 FROM policy_heads WHERE room=?1 AND revision>?3)
                      AND NOT EXISTS(SELECT 1 FROM group_sending WHERE room=?1 AND
                        (membership>?2 OR policy>?3 OR (membership=?2 AND policy=?3 AND restricted<>?4)))""").use {
                    it.bindString(1, room.toString())
                    it.bindLong(2, membership)
                    it.bindLong(3, policy)
                    it.bindLong(4, if (restricted) 1 else 0)
                    it.executeInsert() != -1L
                }
            }
        }

    internal suspend fun withRoomControls(rooms: List<Conversation>): List<Conversation> {
        if (rooms.isEmpty()) return rooms
        val frozen = mutableSetOf<UUID>()
        val restricted = mutableSetOf<UUID>()
        readHistory { db, signal ->
            db.rawQuery("""SELECT room,0 FROM room_controls WHERE frozen=1
                UNION ALL SELECT room,1 FROM group_sending WHERE restricted=1""", null, signal).use { rows ->
                while (rows.moveToNext()) {
                    val target = if (rows.getInt(1) == 0) frozen else restricted
                    target.add(UUID.fromString(rows.getString(0)))
                }
            }
        }
        return rooms.map { row ->
            val blocked = row.entry.room in frozen
            val denied = row.entry.kind == ConversationKind.GROUP && row.entry.room in restricted
            if (row.details.roomFrozen == blocked && row.details.groupRoleRestricted == denied) row
            else row.copy(details = row.details.copy(roomFrozen = blocked, groupRoleRestricted = denied))
        }
    }

    suspend fun board(room: UUID) = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("""SELECT a.body,a.revision,p.id,h.revision,g.revision,mute.until_ms FROM (SELECT ? AS room) r
                LEFT JOIN own_group_mutes mute ON mute.room=r.room
                LEFT JOIN membership_heads g ON g.room=r.room
                LEFT JOIN policy_heads h ON h.room=r.room
                LEFT JOIN announcements a ON a.room=r.room
                LEFT JOIN pins p ON p.room=r.room AND p.active=1 AND EXISTS
                (SELECT 1 FROM messages m WHERE m.room=p.room AND m.id=p.id AND m.withdrawn=0)
                ORDER BY p.seq DESC""", arrayOf(room.toString())).use { rows ->
                check(rows.moveToFirst())
                val body = rows.getString(0).orEmpty()
                val revision = rows.getLong(1)
                val policyRevision = rows.getLong(3)
                val membershipRevision = rows.getLong(4)
                val muteUntil = rows.getLong(5).takeIf { it > System.currentTimeMillis() } ?: 0L
                val pins = buildSet {
                    do { if (!rows.isNull(2)) add(UUID.fromString(rows.getString(2))) } while (rows.moveToNext())
                }
                GroupBoard(body, revision, pins, policyRevision, membershipRevision, muteUntil)
            }
        }
    }

    // Older clients retained media hints but dropped mention and forwarding fields.
    // A tail replay can supply them without replacing a newer edit or undoing a withdrawal.
    private fun SQLiteDatabase.restoreAttribution(room: String, event: GroupEvent) {
        val payload = event.payload.messageAccepted
        if (payload.timelineSequence != 0L) {
            valid(payload.timelineSequence > 0 && payload.roomId.wireUuid().toString() == room &&
                payload.roomSequence == event.roomSequence)
            execSQL("UPDATE messages SET timeline=? WHERE room=? AND id=? AND seq=? AND timeline IS NULL",
                arrayOf<Any>(payload.timelineSequence, room, payload.messageId.wireUuid().toString(), event.roomSequence))
        }
        if (payload.isWithdrawn || (payload.mentionUserIdsCount == 0 && !payload.mentionsEveryone &&
                !payload.hasForwardedFromMessageId() && !payload.hasForwardedFromUserId())) return
        valid(payload.roomId.wireUuid().toString() == room && payload.roomSequence == event.roomSequence)
        val id = payload.messageId.wireUuid().toString()
        val existing = rawQuery("""SELECT p.value FROM messages m LEFT JOIN presentation p ON m.room=p.room AND m.id=p.id
            WHERE m.room=? AND m.id=? AND m.seq=? AND m.sender=? AND m.withdrawn=0""",
            arrayOf(room, id, event.roomSequence.toString(), payload.senderUserId.wireUuid().toString())).use {
            if (!it.moveToFirst()) return
            if (it.isNull(0)) RoomMessageAcceptedPayload.getDefaultInstance()
            else RoomMessageAcceptedPayload.parseFrom(it.getBlob(0))
        }
        val targets = payload.targets()
        val forward = payload.forwardedSource()
        if (existing.targets() == targets && existing.forwardedSource() == forward) return
        valid(existing.targets().isEmpty() && existing.forwardedSource() == null)
        val restored = existing.toBuilder().addAllMentionUserIds(payload.mentionUserIdsList)
            .setMentionsEveryone(payload.mentionsEveryone)
        if (forward != null) restored.setForwardedFromMessageId(payload.forwardedFromMessageId)
            .setForwardedFromUserId(payload.forwardedFromUserId)
        execSQL("INSERT OR REPLACE INTO presentation VALUES(?,?,?)", arrayOf<Any>(room, id, restored.build().toByteArray()))
    }

    private fun RoomMessageAcceptedPayload.forwardedSource(): ForwardedFrom? {
        valid(hasForwardedFromMessageId() == hasForwardedFromUserId())
        if (!hasForwardedFromMessageId()) return null
        return ForwardedFrom(forwardedFromMessageId.wireUuid(), forwardedFromUserId.wireUuid())
    }

    private fun RoomMessageAcceptedPayload.targets(): List<MentionTarget> = buildList {
        mentionUserIdsList.forEach { add(MentionTarget.User(it.wireUuid())) }
        if (mentionsEveryone) add(MentionTarget.Everyone)
    }.checkedTargets()

    private fun SQLiteDatabase.projectMessage(room: String, event: GroupEvent) {
        val payload = event.payload
        val seq = event.roomSequence
        // The directory tracks the viewer only. Another member leaving also invalidates the roster.
        fun membership(revision: Long) {
            valid(revision > 0)
            execSQL("""INSERT OR REPLACE INTO membership_heads SELECT ?,?
                WHERE NOT EXISTS(SELECT 1 FROM membership_heads WHERE room=? AND revision>=?)""",
                arrayOf<Any>(room, revision, room, revision))
        }
        when {
            payload.hasMembershipChanged() -> with(payload.membershipChanged) {
                valid(roomId.wireUuid().toString() == room && actionValue in 1..2 &&
                    (!hasRoomSequence() || roomSequence == seq))
                targetUserId.wireUuid()
                membership(membershipRevision)
            }
            payload.hasMemberRoleChanged() -> with(payload.memberRoleChanged) {
                valid(roomId.wireUuid().toString() == room && roleValue in 2..3 &&
                    (!hasRoomSequence() || roomSequence == seq))
                targetUserId.wireUuid()
                membership(membershipRevision)
            }
            payload.hasOwnershipTransferred() -> with(payload.ownershipTransferred) {
                valid(roomId.wireUuid().toString() == room && ownerUserId.wireUuid() != previousOwnerUserId.wireUuid() &&
                    (!hasRoomSequence() || roomSequence == seq))
                membership(membershipRevision)
            }
            // Tail events may arrive before earlier pages. Keep unpin and clear markers.
            payload.hasPinnedMessageChanged() -> with(payload.pinnedMessageChanged) {
                valid(roomId.wireUuid().toString() == room && (!hasRoomSequence() || roomSequence == seq))
                val id = messageId.wireUuid().toString()
                execSQL("""INSERT OR REPLACE INTO pins SELECT ?,?,?,?
                    WHERE NOT EXISTS(SELECT 1 FROM pins WHERE room=? AND id=? AND seq>=?)""",
                    arrayOf<Any>(room, id, seq, if (isPinned) 1 else 0, room, id, seq))
            }
            payload.hasRoomFreezeChanged() -> with(payload.roomFreezeChanged) {
                valid(roomId.wireUuid().toString() == room && roomSequence == seq && serverCreatedAtMs >= 0)
                actorUserId.wireUuid()
                // Keep the unfreeze watermark too. Historical pages can arrive after the latest tail.
                execSQL("""INSERT OR REPLACE INTO room_controls SELECT ?,?,?
                    WHERE NOT EXISTS(SELECT 1 FROM room_controls WHERE room=? AND seq>=?)""",
                    arrayOf<Any>(room, seq, if (isFrozen) 1 else 0, room, seq))
            }
            payload.hasMemberMuted() -> with(payload.memberMuted) {
                val target = targetUserId.wireUuid()
                valid(roomId.wireUuid().toString() == room && roomSequence == seq && actorUserId.wireUuid() != target &&
                    serverCreatedAtMs >= 0 && muteUntilMs > serverCreatedAtMs)
                // Moderation only extends a deadline. Older pages must never shorten it.
                if (target == account.user) execSQL("""INSERT OR REPLACE INTO own_group_mutes SELECT ?,?
                    WHERE NOT EXISTS(SELECT 1 FROM own_group_mutes WHERE room=? AND until_ms>=?)""",
                    arrayOf<Any>(room, muteUntilMs, room, muteUntilMs))
            }
            payload.hasRolePermissionsChanged() -> with(payload.rolePermissionsChanged) {
                val values = permissionsValueList
                valid(roomId.wireUuid().toString() == room && revision > 0 && roleValue in 2..3 &&
                    (!hasRoomSequence() || roomSequence == seq) && values.all { it in 1..8 } &&
                    values.distinct().size == values.size)
                // This is an invalidation signal. Only the current gateway baseline grants access.
                execSQL("""INSERT OR REPLACE INTO policy_heads SELECT ?,?
                    WHERE NOT EXISTS(SELECT 1 FROM policy_heads WHERE room=? AND revision>=?)""",
                    arrayOf<Any>(room, revision, room, revision))
            }
            payload.hasAnnouncementChanged() -> with(payload.announcementChanged) {
                valid(roomId.wireUuid().toString() == room && revision > 0 && (!hasRoomSequence() || roomSequence == seq))
                execSQL("""INSERT OR REPLACE INTO announcements SELECT ?,?,?
                    WHERE NOT EXISTS(SELECT 1 FROM announcements WHERE room=? AND revision>=?)""",
                    arrayOf<Any>(room, revision, body, room, revision))
            }
            payload.hasMessageAccepted() -> with(payload.messageAccepted) {
                valid(roomId.wireUuid().toString() == room && roomSequence == seq && messageRevision > 0 &&
                    serverCreatedAtMs > 0 && timelineSequence >= 0)
                val media = mediaIdsList.map { it.wireUuid() }
                valid(media.size <= 10 && media.distinct().size == media.size)
                execSQL("INSERT INTO messages VALUES(?,?,?,?,?,?,?,?,?,?,?,?)", arrayOf<Any?>(room,
                    messageId.wireUuid().toString(), seq, messageRevision, senderUserId.wireUuid().toString(),
                    serverCreatedAtMs, if (isWithdrawn) "" else text, if (isWithdrawn) 1 else 0,
                    if (isWithdrawn) "" else media.joinToString(","),
                    if (isWithdrawn || !hasReplyToMessageId()) null else replyToMessageId.wireUuid().toString(),
                    if (isWithdrawn || entitiesCount == 0) null else entitiesList.spans().checked(text).encoded(),
                    timelineSequence.takeIf { it > 0 }))
                val key = messageId.wireUuid().toString()
                val forward = if (isWithdrawn) null else forwardedSource()
                val targets = if (isWithdrawn) emptyList() else targets()
                if (!isWithdrawn && (mediaPresentationsCount > 0 || hasCallRecord() || targets.isNotEmpty() || forward != null)) {
                    val hints = RoomMessageAcceptedPayload.newBuilder()
                        .addAllMentionUserIds(mentionUserIdsList).setMentionsEveryone(mentionsEveryone)
                    if (forward != null) {
                        hints.setForwardedFromMessageId(forwardedFromMessageId)
                            .setForwardedFromUserId(forwardedFromUserId)
                    }
                    val seen = mutableSetOf<UUID>()
                    for (item in mediaPresentationsList) {
                        val id = item.mediaId.wireUuid()
                        valid(id in media && seen.add(id) && item.byteCount >= 0)
                        if (item.hasResourceDescriptor()) {
                            val descriptor = item.resourceDescriptor
                            valid(descriptor.mediaId == item.mediaId && descriptor.byteCount == item.byteCount &&
                                descriptor.contentType == item.contentType && descriptor.thumbHash.size() <= 128)
                        }
                        hints.addMediaPresentations(item)
                    }
                    if (hasCallRecord()) {
                        valid(callRecord.finalKindValue in 1..2 && callRecord.durationMs >= 0 && callRecord.endReasonValue in 1..7)
                        hints.setCallRecord(callRecord)
                    }
                    execSQL("INSERT INTO presentation VALUES(?,?,?)", arrayOf<Any>(room, key, hints.build().toByteArray()))
                }
                rawQuery("SELECT revision,removed,body,spans FROM pending_edits WHERE room=? AND id=?", arrayOf(room, key)).use {
                    if (it.moveToFirst()) mutate(room, key, it.getLong(0), it.getInt(1) == 1, it.getString(2), it.spans(3))
                }
                delete("pending_edits", "room=? AND id=?", arrayOf(room, key))
            }
            payload.hasMessageEdited() -> with(payload.messageEdited) {
                valid(roomId.wireUuid().toString() == room && roomSequence == seq && messageRevision > 0)
                mutate(room, messageId.wireUuid().toString(), messageRevision, false, text, entitiesList.spans().checked(text))
            }
            payload.hasMessageTombstone() -> with(payload.messageTombstone) {
                valid(roomId.wireUuid().toString() == room && roomSequence == seq && messageRevision > 0 && kindValue in 1..2)
                mutate(room, messageId.wireUuid().toString(), messageRevision, true, "")
            }
        }
    }

    private fun SQLiteDatabase.mutate(room: String, id: String, revision: Long, removed: Boolean, body: String, spans: List<TextSpan> = emptyList()) {
        val encoded = spans.takeIf { it.isNotEmpty() }?.encoded()
        val args = arrayOf(room, id)
        val exists = rawQuery("SELECT 1 FROM messages WHERE room=? AND id=?", args).use { it.moveToFirst() }
        if (!exists) {
            rawQuery("SELECT revision,removed FROM pending_edits WHERE room=? AND id=?", args).use {
                if (it.moveToFirst() && (it.getInt(1) == 1 || it.getLong(0) >= revision)) return
            }
            execSQL("INSERT OR REPLACE INTO pending_edits VALUES(?,?,?,?,?,?)",
                arrayOf<Any?>(room, id, revision, if (removed) 1 else 0, body, encoded))
        } else if (removed) {
            delete("presentation", "room=? AND id=? AND EXISTS (SELECT 1 FROM messages WHERE room=? AND id=? AND revision<=?)",
                arrayOf(room, id, room, id, revision.toString()))
            execSQL("UPDATE messages SET body='',media='',reply=NULL,spans=NULL,withdrawn=1,revision=? WHERE room=? AND id=? AND revision<=?",
                arrayOf<Any>(revision, room, id, revision))
        } else {
            execSQL("UPDATE messages SET body=?,spans=?,revision=? WHERE room=? AND id=? AND revision<? AND withdrawn=0",
                arrayOf<Any?>(body, encoded, revision, room, id, revision))
        }
    }
}
