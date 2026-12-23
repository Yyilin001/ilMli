package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.generated.*
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class OutboxRecoveryTest {
    @Test fun rejectsSplitUnicodeAndUnsafeLinks() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val queue = MessageOutbox(context, Identity(UUID.randomUUID(), UUID.randomUUID()))
        val room = UUID.randomUUID()
        for (invalid in listOf(TextSpan(0, 1, TextStyleKind.BOLD), TextSpan(2, 1, TextStyleKind.ITALIC),
            TextSpan(3, 100, TextStyleKind.CODE))) {
            assertTrue(runCatching { queue.enqueue(room, "🙂e\u0301", spans = listOf(invalid)) }.isFailure)
        }
        assertTrue(runCatching { TextSpan(0, 1, TextStyleKind.LINK, "file:///tmp/test") }.isFailure)
        assertTrue(queue.pending().isEmpty())
    }

    @Test fun upgradePreservesExistingProofAndMentionOrder() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val file = java.io.File(context.noBackupFilesDir, "text-${id.user}-${id.device}.sqlite")
        val old = QueuedMessage(UUID.randomUUID(), UUID.randomUUID(), "旧消息", System.currentTimeMillis() + 300_000)
        android.database.sqlite.SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("""CREATE TABLE outgoing(id TEXT PRIMARY KEY,room TEXT NOT NULL,body TEXT NOT NULL,deadline INTEGER NOT NULL,
                attempted INTEGER NOT NULL DEFAULT 0,receipt BLOB,media TEXT NOT NULL DEFAULT '',reply TEXT,spans BLOB)""")
            db.execSQL("INSERT INTO outgoing(id,room,body,deadline,attempted) VALUES(?,?,?,?,1)",
                arrayOf<Any>(old.clientId.toString(), old.room.toString(), old.text, old.deadline))
            db.version = 3
        }
        val queue = MessageOutbox(context, id)
        assertEquals(listOf(old), queue.pending())
        var recovery = false
        runCatching { queue.deliver(old) {
            recovery = it.hasMessageSendOperationRecover()
            throw IOException()
        } }
        assertTrue(recovery)
        val targets = mutableListOf<MentionTarget>(MentionTarget.User(UUID.randomUUID()), MentionTarget.Everyone,
            MentionTarget.User(UUID.randomUUID()))
        val sent = queue.enqueue(old.room, "新消息", mentions = targets)
        targets.clear()
        assertEquals(3, sent.mentions.size)
        val restored = MessageOutbox(context, id)
        assertEquals(listOf(old, sent), restored.pending())
        val failure = runCatching {
            restored.deliver(sent.copy(mentions = sent.mentions.reversed())) { error("Changed targets reached transport") }
        }.exceptionOrNull()
        assertTrue(failure is IllegalArgumentException)
    }

    @Test fun stagedUploadCannotCreateDuplicateAfterRestart() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val command = AttachmentUpload(UUID.randomUUID(), "hello.txt", "text/plain")
        val targets = listOf(MentionTarget.Everyone, MentionTarget.User(UUID.randomUUID()))
        repeat(2) { MessageOutbox(context, id).stageAttachment(command, targets) }
        assertTrue(runCatching { MessageOutbox(context, id).stageAttachment(command, targets.reversed()) }.isFailure)
        val item = MessageOutbox(context, id).pending().single()
        assertEquals(targets, item.mentions)
        assertEquals(command.operation, item.clientId)
        assertEquals(listOf(command.media), item.media)
        assertTrue(runCatching {
            MessageOutbox(context, id).stageAttachment(command.copy(media = UUID.randomUUID()), targets)
        }.isFailure)
        assertEquals(listOf(item), MessageOutbox(context, id).pending())
    }

    @Test fun failuresRetainTheirDistinctReasonsAfterRestart() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val queue = MessageOutbox(context, id)
        val room = UUID.randomUUID()
        val reasons = listOf(SendRejection.EXPIRED, SendRejection.PERMISSION_DENIED, SendRejection.ROOM_NOT_FOUND,
            SendRejection.INVALID_CONTENT, SendRejection.DIRECT_POLICY_DENIED, SendRejection.CLOSED)
        val failures = reasons.mapIndexed { index, reason ->
            val row = queue.enqueue(room, "消息 $index")
            runCatching { queue.deliver(row) { throw IOException("lost reply") } }
            val result = queue.deliver(row) {
                val query = it.messageSendOperationRecover
                val receipt = MessageSendOperationReceipt.newBuilder().setIdentity(query.identity)
                    .setFingerprint(query.fingerprint).setResolvedAtMs(System.currentTimeMillis())
                    .setRejected(MessageSendOperationRejection.newBuilder().setReasonValue(index + 1))
                MessageSendOperationResult.newBuilder().setReceipt(receipt).build()
            }
            assertEquals(Delivery.Rejected(reason), result)
            FailedMessage(row, reason)
        }
        val restored = MessageOutbox(context, id)
        assertEquals(failures, restored.failed())
        assertTrue(restored.pending().isEmpty())
        assertTrue(restored.resolveFailed(failures[1].message.clientId, retry = false))
        assertEquals(failures - failures[1], queue.failed())
    }

    @Test fun retryOnlyAfterConfirmedRejection() = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val queue = MessageOutbox(context, id)
        val row = queue.enqueue(UUID.randomUUID(), "不能重复发送", listOf(UUID.randomUUID()), spans = listOf(TextSpan(0, 2, TextStyleKind.BOLD)))
        var request: MessageSendOperation? = null
        assertTrue(runCatching { queue.deliver(row) {
            request = it.messageSendOperation
            throw IOException("lost reply")
        } }.exceptionOrNull() is IOException)
        assertFalse(queue.resolveFailed(row.clientId, retry = true))
        assertEquals(listOf(row), queue.pending())
        val rejected = queue.deliver(row) {
            val recover = it.messageSendOperationRecover
            assertEquals(checkNotNull(request).clientMessageId, recover.identity.operationId)
            val failure = MessageSendOperationRejection.newBuilder().setReasonValue(2)
            val receipt = MessageSendOperationReceipt.newBuilder().setIdentity(recover.identity)
                .setFingerprint(recover.fingerprint).setResolvedAtMs(System.currentTimeMillis()).setRejected(failure)
            MessageSendOperationResult.newBuilder().setReceipt(receipt).build()
        }
        assertEquals(Delivery.Rejected(SendRejection.PERMISSION_DENIED), rejected)
        val reopened = MessageOutbox(context, id)
        assertEquals(listOf(FailedMessage(row, SendRejection.PERMISSION_DENIED)), reopened.failed())
        assertTrue(reopened.resolveFailed(row.clientId, retry = true))
        assertFalse(reopened.resolveFailed(row.clientId, retry = true))
        assertTrue(queue.failed().isEmpty())
        val next = queue.pending().single()
        assertNotEquals(row.clientId, next.clientId)
        assertEquals(row.media, next.media)
        assertEquals(row.spans, next.spans)
        assertEquals(row.text, next.text)
        assertEquals(rejected, queue.deliver(row) { error("Original proof must survive explicit retry") })
    }
}
