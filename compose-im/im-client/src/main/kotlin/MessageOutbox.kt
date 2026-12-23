package com.composeim.client

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import com.composeim.network.RealtimeSession
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.google.protobuf.ByteString
import com.composeim.protocol.generated.*
import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

data class QueuedMessage(val room: UUID, val clientId: UUID, val text: String, val deadline: Long, val media: List<UUID> = emptyList(), val reply: UUID? = null, val spans: List<TextSpan> = emptyList(), val mentions: List<MentionTarget> = emptyList())

/** Local editor data is opaque to the transport and is never included in a send operation. */
data class DraftRecord(val version: UUID, val content: String)
data class ReadingPosition(val message: UUID, val offset: Int)

enum class SendRejection { EXPIRED, PERMISSION_DENIED, ROOM_NOT_FOUND, INVALID_CONTENT, DIRECT_POLICY_DENIED, CLOSED }
data class FailedMessage(val message: QueuedMessage, val reason: SendRejection)

private fun MessageSendOperationRejection.reasonForDisplay(): SendRejection = when (reason) {
    MessageSendOperationRejection.Reason.EXPIRED_UNSUBMITTED -> SendRejection.EXPIRED
    MessageSendOperationRejection.Reason.PERMISSION_DENIED -> SendRejection.PERMISSION_DENIED
    MessageSendOperationRejection.Reason.ROOM_NOT_FOUND -> SendRejection.ROOM_NOT_FOUND
    MessageSendOperationRejection.Reason.INVALID_CONTENT -> SendRejection.INVALID_CONTENT
    MessageSendOperationRejection.Reason.DIRECT_POLICY_DENIED -> SendRejection.DIRECT_POLICY_DENIED
    MessageSendOperationRejection.Reason.CLOSED_UNSUBMITTED -> SendRejection.CLOSED
    else -> throw IOException("Invalid rejection reason")
}

sealed interface Delivery {
    data class Sent(val message: UUID, val sequence: Long) : Delivery
    data class Rejected(val reason: SendRejection) : Delivery
    data class Deferred(val retryAfterMillis: Long?) : Delivery
}

private fun QueuedMessage.operation(actor: UUID): MessageSendOperation {
    fun UUID.key() = toString().uppercase()
    val bytes = ByteArrayOutputStream()
    DataOutputStream(bytes).use { data ->
        fun string(value: String) {
            val raw = value.encodeToByteArray(throwOnInvalidSequence = true)
            data.writeLong(raw.size.toLong())
            data.write(raw)
        }
        string("im.send-message")
        data.writeLong(3)
        string(room.key())
        string(actor.key())
        string(clientId.key())
        string(text)
        data.writeLong(media.size.toLong())
        media.forEach { string(it.key()) }
        data.writeLong(mentions.size.toLong())
        for (target in mentions) when (target) {
            is MentionTarget.User -> {
                data.writeByte(1)
                string(target.id.key())
            }
            MentionTarget.Everyone -> data.writeByte(2)
        }
        data.writeLong(spans.size.toLong())
        for (span in spans) {
            data.writeLong(span.start.toLong())
            data.writeLong(span.length.toLong())
            string(span.kind.name.lowercase())
            data.writeByte(if (span.url == null) 0 else 1)
            span.url?.let { string(it) }
        }
        if (reply == null) data.writeByte(0) else {
            data.writeByte(1)
            string(reply.key())
        }
        data.writeByte(0) // no forwarding source
    }
    val domain = MessageDigest.getInstance("SHA-256").digest(bytes.toByteArray())
    val identity = "${actor.key()}/room/${room.key()}/sendMessage/${clientId.key()}"
    val fingerprint = operationDigest("sendMessage", mapOf("domainFingerprint" to domain,
        "domainFingerprintVersion" to 3L, "identity" to identity, "firstSubmissionDeadline" to deadline))
    return MessageSendOperation.newBuilder().setRoomId(room.wireBytes()).setSenderUserId(actor.wireBytes())
        .apply { reply?.let { setReplyToMessageId(it.wireBytes()) } }
        .addAllMentions(mentions.map { it.wire() })
        .addAllEntities(spans.map { it.outgoing() })
        .addAllMediaIds(media.map { it.wireBytes() })
        .setClientMessageId(clientId.wireBytes()).setText(text).setFirstSubmissionDeadlineMs(deadline)
        .setDomainFingerprintVersion(3).setDomainFingerprint(ByteString.copyFrom(domain))
        .setFingerprintVersion(1).setFingerprint(ByteString.copyFrom(fingerprint)).build()
}

private fun fingerprint(version: Int, bytes: ByteString) =
    MessageSendOperationFingerprint.newBuilder().setVersion(version).setDigest(bytes).build()

/** A submitted row survives cancellation. Always query the original proof before resubmitting. */
class MessageOutbox(context: Context, private val account: Identity) {
    private val file = File(context.noBackupFilesDir, "text-${account.user}-${account.device}.sqlite")
    private companion object { val gates = Array(64) { Mutex() } }

    private fun <T> database(block: (SQLiteDatabase) -> T) = SQLiteDatabase.openOrCreateDatabase(file, null).use {
        it.execSQL("""CREATE TABLE IF NOT EXISTS outgoing(
            id TEXT PRIMARY KEY,room TEXT NOT NULL,body TEXT NOT NULL,deadline INTEGER NOT NULL,
            attempted INTEGER NOT NULL DEFAULT 0,receipt BLOB)""")
        it.installMediaColumn("outgoing")
        it.execSQL("CREATE TABLE IF NOT EXISTS failed(id TEXT PRIMARY KEY)")
        it.execSQL("CREATE TABLE IF NOT EXISTS drafts(room TEXT PRIMARY KEY, version TEXT NOT NULL, content TEXT NOT NULL)")
        it.execSQL("CREATE TABLE IF NOT EXISTS reading(room TEXT PRIMARY KEY, message TEXT NOT NULL, offset_px INTEGER NOT NULL)")
        block(it)
    }

    // Imports and outgoing rows share one account/device database so handoff is atomic.
    internal suspend fun <T> copyTransaction(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        database { db ->
            db.beginTransaction()
            try {
                db.execSQL("""CREATE TABLE IF NOT EXISTS attachment_imports(
                    batch TEXT NOT NULL, ordinal INTEGER NOT NULL, source_room TEXT, message TEXT, sticker TEXT,
                    source TEXT NOT NULL, target TEXT NOT NULL, operation TEXT UNIQUE NOT NULL, media TEXT UNIQUE NOT NULL,
                    state TEXT NOT NULL DEFAULT 'new', cancelling INTEGER NOT NULL DEFAULT 0,
                    CHECK ((source_room IS NOT NULL AND message IS NOT NULL AND sticker IS NULL) OR
                        (source_room IS NULL AND message IS NULL AND sticker IS NOT NULL AND ordinal=0)),
                    PRIMARY KEY(batch,ordinal))""")
                db.execSQL("""CREATE TABLE IF NOT EXISTS import_controls(
                    batch TEXT PRIMARY KEY, paused INTEGER NOT NULL DEFAULT 0, retry_at INTEGER NOT NULL DEFAULT 0)""")
                // Preserve attempted operations and cancellations across the message-only schema upgrade.
                if (db.rawQuery("SELECT 1 FROM sqlite_master WHERE type='table' AND name='attachment_copies'",
                        null).use { it.moveToFirst() }) {
                    db.execSQL("""INSERT INTO attachment_imports(batch,ordinal,source_room,message,source,target,operation,media,state,cancelling)
                        SELECT batch,ordinal,source_room,message,source,target,operation,media,state,cancelling
                        FROM attachment_copies ORDER BY rowid""")
                    db.execSQL("DROP TABLE attachment_copies")
                }
                block(db).also { db.setTransactionSuccessful() }
            } finally { db.endTransaction() }
        }
    }

    suspend fun drafts(): Map<UUID, DraftRecord> = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("SELECT room,version,content FROM drafts", null).use {
                buildMap { while (it.moveToNext()) put(UUID.fromString(it.getString(0)),
                    DraftRecord(UUID.fromString(it.getString(1)), it.getString(2))) }
            }
        }
    }

    suspend fun saveDraft(room: UUID, draft: DraftRecord?) = withContext(Dispatchers.IO) {
        database { db ->
            if (draft == null) {
                db.delete("drafts", "room=?", arrayOf(room.toString()))
            } else {
                require(draft.content.encodeToByteArray(throwOnInvalidSequence = true).size <= 512 * 1024)
                db.execSQL("INSERT OR REPLACE INTO drafts VALUES(?,?,?)",
                    arrayOf(room.toString(), draft.version.toString(), draft.content))
            }
            Unit
        }
    }

    suspend fun readingPositions(): Map<UUID, ReadingPosition> = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("SELECT room,message,offset_px FROM reading", null).use {
                buildMap { while (it.moveToNext()) put(UUID.fromString(it.getString(0)),
                    ReadingPosition(UUID.fromString(it.getString(1)), it.getInt(2).coerceAtLeast(0))) }
            }
        }
    }

    suspend fun savePosition(room: UUID, position: ReadingPosition?) = withContext(Dispatchers.IO) {
        database { db ->
            if (position == null) db.delete("reading", "room=?", arrayOf(room.toString()))
            else db.execSQL("INSERT OR REPLACE INTO reading VALUES(?,?,?)",
                arrayOf<Any>(room.toString(), position.message.toString(), position.offset))
            Unit
        }
    }

    suspend fun clearEditorState() = withContext(Dispatchers.IO) {
        database { db ->
            db.execSQL("DELETE FROM drafts")
            db.execSQL("DELETE FROM reading")
        }
    }

    suspend fun enqueue(room: UUID, text: String, media: List<UUID> = emptyList(), reply: UUID? = null, spans: List<TextSpan> = emptyList(),
        mentions: List<MentionTarget> = emptyList(), draftVersion: UUID? = null): QueuedMessage = withContext(Dispatchers.IO) {
        val frozen = java.util.Collections.unmodifiableList(media.toList())
        require(frozen.size <= 10 && frozen.distinct().size == frozen.size)
        require((text.isNotEmpty() || frozen.isNotEmpty()) && text.encodeToByteArray(throwOnInvalidSequence = true).size <= 4096)
        val item = QueuedMessage(room, UUID.randomUUID(), text, System.currentTimeMillis() + 300_000, frozen, reply, spans.checked(text), mentions.checkedTargets())
        database { db ->
            db.beginTransaction()
            try {
                db.execSQL("INSERT INTO outgoing(id,room,body,deadline,media,reply,spans,mentions) VALUES(?,?,?,?,?,?,?,?)",
                    arrayOf<Any?>(item.clientId.toString(), room.toString(), text, item.deadline, frozen.joinToString(","),
                        reply?.toString(), item.spans.encoded(), item.mentions.mentionBytes()))
                if (draftVersion != null) db.delete("drafts", "room=? AND version=?",
                    arrayOf(room.toString(), draftVersion.toString()))
                db.setTransactionSuccessful()
            } finally { db.endTransaction() }
        }
        item
    }

    /** One staged attachment maps to one local operation even if the process dies before draft cleanup. */
    internal suspend fun stageAttachment(command: AttachmentUpload, mentions: List<MentionTarget> = emptyList()) = withContext(Dispatchers.IO) {
        database { db ->
            val key = command.operation.toString()
            val media = command.media.toString()
            db.execSQL("INSERT OR IGNORE INTO outgoing(id,room,body,deadline,media,mentions) VALUES(?,?,?,?,?,?)",
                arrayOf<Any>(key, command.room.toString(), "", System.currentTimeMillis() + 300_000, media, mentions.checkedTargets().mentionBytes()))
            db.rawQuery("SELECT room,body,media,reply,mentions FROM outgoing WHERE id=?", arrayOf(key)).use {
                valid(it.moveToFirst() && it.getString(0) == command.room.toString() && it.getString(1).isEmpty() &&
                    it.getString(2) == media && it.isNull(3) && it.mentions(4) == mentions)
            }
        }
    }

    /** Look up the acknowledged message even after an attachment retry or a process restart. */
    fun acceptedAttachment(room: UUID, media: UUID): UUID? = database { db ->
        db.rawQuery("SELECT receipt FROM outgoing WHERE room=? AND media=? AND receipt IS NOT NULL ORDER BY rowid DESC",
            arrayOf(room.toString(), media.toString())).use { rows ->
            while (rows.moveToNext()) {
                val receipt = MessageSendOperationReceipt.parseFrom(rows.getBlob(0))
                if (receipt.hasAccepted()) return@database receipt.accepted.messageId.wireUuid()
            }
            null
        }
    }

    private fun android.database.Cursor.message() = QueuedMessage(UUID.fromString(getString(0)),
        UUID.fromString(getString(1)), getString(2), getLong(3), getString(4).mediaIds(),
        getString(5)?.let(UUID::fromString), spans(6), mentions(7))

    suspend fun pending(): List<QueuedMessage> = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("SELECT room,id,body,deadline,media,reply,spans,mentions FROM outgoing WHERE receipt IS NULL ORDER BY rowid", null).use {
                buildList { while (it.moveToNext()) add(it.message()) }
            }
        }
    }

    suspend fun failed(): List<FailedMessage> = withContext(Dispatchers.IO) {
        database { db ->
            db.rawQuery("""SELECT room,id,body,deadline,media,reply,spans,mentions,receipt FROM outgoing
                WHERE id IN (SELECT id FROM failed) ORDER BY rowid""", null).use {
                buildList {
                    while (it.moveToNext()) {
                        val receipt = MessageSendOperationReceipt.parseFrom(it.getBlob(8))
                        add(FailedMessage(it.message(), receipt.rejected.reasonForDisplay()))
                    }
                }
            }
        }
    }

    /** Only an authoritative rejection permits a new operation. Keep the old receipt for replay. */
    suspend fun resolveFailed(id: UUID, retry: Boolean): Boolean = withContext(Dispatchers.IO) {
        database { db ->
            db.beginTransaction()
            try {
                if (db.delete("failed", "id=?", arrayOf(id.toString())) != 1) return@database false
                if (retry) {
                    db.execSQL("""INSERT INTO outgoing(id,room,body,deadline,media,reply,spans,mentions)
                        SELECT ?,room,body,?,media,reply,spans,mentions FROM outgoing WHERE id=? AND receipt IS NOT NULL""",
                        arrayOf<Any>(UUID.randomUUID().toString(), System.currentTimeMillis() + 300_000, id.toString()))
                }
                db.setTransactionSuccessful()
                true
            } finally { db.endTransaction() }
        }
    }

    suspend fun deliver(session: RealtimeSession, item: QueuedMessage): Delivery {
        require(account == Identity(session.info.user, session.info.device))
        return deliver(item) { session.request(it, Envelope.BodyCase.MESSAGE_SEND_OPERATION_RESULT).messageSendOperationResult }
    }

    internal suspend fun deliver(item: QueuedMessage, exchange: suspend (Envelope) -> MessageSendOperationResult): Delivery =
        withContext(Dispatchers.IO) {
            gates[item.clientId.hashCode() and 63].withLock {
                val id = item.clientId.toString()
                val op = item.operation(account.user)
                val identity = MessageSendOperationIdentity.newBuilder().setAccountId(op.senderUserId)
                    .setRoomId(op.roomId).setOperationId(op.clientMessageId).build()
                val proof = fingerprint(1, op.fingerprint)
                fun verify(receipt: MessageSendOperationReceipt): Delivery {
                    valid(receipt.identity == identity && receipt.fingerprint == proof && receipt.resolvedAtMs > 0)
                    return when {
                        receipt.hasAccepted() -> {
                            valid(receipt.accepted.roomSequence > 0)
                            Delivery.Sent(receipt.accepted.messageId.wireUuid(), receipt.accepted.roomSequence)
                        }
                        receipt.hasRejected() -> Delivery.Rejected(receipt.rejected.reasonForDisplay())
                        else -> throw IOException("Invalid send receipt")
                    }
                }
                val (attempted, receipt) = database { db ->
                    db.rawQuery("SELECT room,body,deadline,attempted,receipt,media,reply,spans,mentions FROM outgoing WHERE id=?", arrayOf(id)).use {
                        require(it.moveToFirst() && it.getString(0) == item.room.toString() &&
                            it.getString(1) == item.text && it.getLong(2) == item.deadline && it.getString(5).mediaIds() == item.media &&
                            it.getString(6) == item.reply?.toString() && it.spans(7) == item.spans && it.mentions(8) == item.mentions)
                        (it.getInt(3) != 0) to if (it.isNull(4)) null else MessageSendOperationReceipt.parseFrom(it.getBlob(4))
                    }
                }
                if (receipt != null) return@withLock verify(receipt)
                val submit = Envelope.newBuilder().setMessageSendOperation(op).build()
                val result = if (attempted) {
                    val query = MessageSendOperationRecover.newBuilder().setIdentity(identity).setFingerprint(proof)
                        .setDomainFingerprint(fingerprint(3, op.domainFingerprint))
                        .setAction(MessageSendOperationRecover.Action.QUERY).setFirstSubmissionDeadlineMs(item.deadline)
                    val recovered = exchange(Envelope.newBuilder().setMessageSendOperationRecover(query).build())
                    if (recovered.unresolved) exchange(submit) else recovered
                } else {
                    database { it.execSQL("UPDATE outgoing SET attempted=1 WHERE id=?", arrayOf(id)) }
                    exchange(submit)
                }
                when {
                    result.hasReceipt() -> {
                        val delivery = verify(result.receipt)
                        database { db ->
                            db.beginTransaction()
                            try {
                                db.execSQL("UPDATE outgoing SET receipt=? WHERE id=?", arrayOf(result.receipt.toByteArray(), id))
                                if (delivery is Delivery.Rejected) db.execSQL("INSERT OR IGNORE INTO failed VALUES(?)", arrayOf(id))
                                db.setTransactionSuccessful()
                            } finally { db.endTransaction() }
                        }
                        delivery
                    }
                    result.hasDeferred() -> with(result.deferred) {
                        valid(this.identity == identity && this.fingerprint == proof && reasonValue in 1..2 && retryAfterMs >= 0)
                        Delivery.Deferred(if (hasRetryAfterMs()) retryAfterMs else null)
                    }
                    result.fingerprintConflict -> throw IOException("Conflicting send operation")
                    else -> throw IOException("Send operation unresolved")
                }
            }
        }
}
