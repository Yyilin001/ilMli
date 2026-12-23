package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireBytes
import com.composeim.protocol.generated.*
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ConversationRecoveryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val id = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val command = ConversationChange(UUID.randomUUID(), true, false, 1_899_999_999_123, 3)
    private fun local() = PersonalSync(context, id)
    private fun edits(response: (JSONObject) -> JSONObject = { error("Unexpected query") }) =
        ConversationEdits(id, local()) { path, body ->
            check(path.contains(command.room.toString().uppercase()))
            response(body)
        }

    @Test fun uncertainWriteLocksOnlyItsRoom() = runBlocking {
        val api = edits()
        assertTrue(api.enqueue(command))
        assertFalse(api.enqueue(command))
        val failure = runCatching { api.execute(command, retry = false) { throw IOException() } }
        assertTrue(failure.exceptionOrNull() is IOException)
        assertTrue(runCatching { edits().enqueue(command.copy(pinned = false)) }.exceptionOrNull() is ConversationInProgress)
        val other = command.copy(room = UUID.randomUUID(), operation = UUID.randomUUID())
        assertTrue(edits().enqueue(other))
        assertEquals(listOf(command, other), edits().pending())
        assertTrue(PersonalSync(context, id.copy(device = UUID.randomUUID())).pendingConversations().isEmpty())
        assertTrue(PersonalSync(context, id.copy(user = UUID.randomUUID())).pendingConversations().isEmpty())
        val conflict = edits { JSONObject().put("fingerprintConflict", JSONObject()) }
        assertTrue(runCatching { conflict.execute(command, true) { error("Resubmission") } }
            .exceptionOrNull() is ConversationIdentityConflict)
        assertEquals(command, edits().pending(command.room).single())
    }

    private fun receipt(request: JSONObject, mutate: (JSONObject) -> Unit): JSONObject {
        val fields = JSONObject().put("roomID", JSONObject().put("rawValue", command.room.toString().uppercase()))
            .put("revision", command.revision + 1).put("isPinned", true).put("isArchived", false)
            .put("muteUntil", command.muteUntilMillis / 1000.0 - 978307200).put("updatedAt", 800000000)
        mutate(fields)
        fun variant(key: String, value: JSONObject) = JSONObject().put(key, JSONObject().put("_0", value))
        val outcome = variant("committed", variant("conversationState", fields))
        return variant("receipt", request.put("resolvedAtMilliseconds", 1).put("outcome", outcome))
    }

    @Test fun malformedReceiptsCannotRemoveCommand() = runBlocking {
        edits().enqueue(command)
        val mutations = listOf<(JSONObject) -> Unit>(
            { it.put("revision", 4.5) }, { it.put("revision", 3) }, { it.put("isPinned", false) },
            { it.put("isArchived", "false") }, { it.remove("muteUntil") }, { it.put("muteUntil", 100) },
            { it.put("roomID", JSONObject().put("rawValue", UUID.randomUUID().toString())) })
        for (mutate in mutations) {
            val api = edits { receipt(it, mutate) }
            assertTrue(runCatching { api.execute(command, true) { error("Resubmission") } }.exceptionOrNull() is InvalidFrame)
            assertEquals(command, api.pending().single())
            assertNull(local().conversationDetails()[command.room])
        }
        val ok = edits { receipt(it) {} }
        assertTrue(ok.execute(command, true) { error("Repeated committed command") })
        assertTrue(ok.pending().isEmpty())
        assertEquals(command.muteUntilMillis, local().conversationDetails().getValue(command.room).muteUntilMillis)
    }

    @Test fun failedConfirmationRollsBackBothWrites() = runBlocking {
        edits().enqueue(command)
        val file = context.noBackupFilesDir.resolve("personal-${id.user}-${id.device}.sqlite")
        fun sql(text: String) = android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use { it.execSQL(text) }
        sql("""CREATE TRIGGER stop_settlement BEFORE DELETE ON conversation_work
            BEGIN SELECT RAISE(ABORT,'interrupt confirmation'); END""")
        val failure = runCatching { edits().execute(command, false) { true } }.exceptionOrNull()
        assertTrue(failure is android.database.sqlite.SQLiteException && failure.message.orEmpty().contains("interrupt confirmation"))
        sql("DROP TRIGGER stop_settlement")
        assertNull(local().conversationDetails()[command.room])
        assertEquals(command, edits().pending().single())
        val api = edits { receipt(it) {} }
        assertTrue(api.execute(command, true) { error("Already accepted") })
        assertEquals(4L, local().conversationDetails().getValue(command.room).revision)
    }

    @Test fun lateReceiptsAndProjectionsCannotRegressSettings() = runBlocking {
        suspend fun apply(seq: Long, revision: Long, pinned: Boolean, time: Long = 120) {
            val value = PersonalConversationStatePayload.newBuilder().setRoomId(command.room.wireBytes())
                .setRevision(revision).setIsPinned(pinned).setUpdatedAtMs(time)
            val row = SyncRecord.newBuilder().setUserSyncSequence(seq).setSourceEventId(UUID.randomUUID().wireBytes())
                .setPayload(PersonalSyncPayload.newBuilder().setConversationState(value))
            val batch = SyncBatch.newBuilder().setGeneration(1).setNextSyncToken("next")
                .setSyncReceipt("receipt").setCapabilityProfile("base").addRecords(row)
            local().synchronize(Exchange { body, _, _ ->
                if (body.hasSyncPull()) Envelope.newBuilder().setSyncBatch(batch).build()
                else Envelope.newBuilder().setAcknowledged(Acknowledged.getDefaultInstance()).build()
            })
        }
        edits().enqueue(command)
        apply(1, 5, false)
        assertTrue(edits { receipt(it) {} }.execute(command, true) { error("Resubmission") })
        apply(2, 4, true)
        assertTrue(runCatching { apply(3, 5, true) }.exceptionOrNull() is InvalidFrame)
        assertTrue(runCatching { apply(3, 5, false, 121) }.exceptionOrNull() is InvalidFrame)
        assertTrue(runCatching { apply(3, 0, false) }.exceptionOrNull() is InvalidFrame)
        assertEquals(SyncPosition(1, 2, 2), local().position())
        val current = local().conversationDetails().getValue(command.room)
        assertEquals(5L, current.revision)
        assertFalse(current.pinned)
    }
}
