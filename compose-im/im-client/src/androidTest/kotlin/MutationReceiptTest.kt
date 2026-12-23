package com.composeim.client

import com.composeim.protocol.InvalidFrame
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MutationReceiptTest {
    private val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val room = UUID.randomUUID()
    private val message = UUID.randomUUID()
    private val event = UUID.randomUUID()

    private suspend fun recover(change: MessageChange, outcome: JSONObject): MutationResult {
        val api = MessageMutations(owner) { _, request ->
            val receipt = JSONObject().put("identity", request.getJSONObject("identity"))
                .put("fingerprint", request.getJSONObject("fingerprint"))
                .put("resolvedAtMilliseconds", 1L).put("outcome", outcome)
            JSONObject().put("receipt", JSONObject().put("_0", receipt))
        }
        return api.recover(Mutation(owner.user, room, message, 2, change))
    }

    private fun committed(revision: Any) = JSONObject().put("committed", JSONObject().put("_0",
        JSONObject().put("messageID", JSONObject().put("rawValue", message.toString()))
            .put("messageRevision", revision).put("roomSequence", 7L)
            .put("eventID", JSONObject().put("rawValue", event.toString()))))

    @Test fun onlyAnExactSuccessorCanCompleteAnEditOrWithdrawal() = runBlocking<Unit> {
        for (change in listOf(MessageChange.Edit("正文"), MessageChange.Withdraw)) {
            assertEquals(MutationResult.Committed(3, 7, event), recover(change, committed(3L)))
            for (revision in listOf(2L, 4L, "3", 3.5)) {
                assertTrue(runCatching { recover(change, committed(revision)) }.exceptionOrNull() is InvalidFrame)
            }
        }
    }

    @Test fun malformedRejectionsCannotUnlockPendingWork() = runBlocking<Unit> {
        fun rejected(data: JSONObject) = JSONObject().put("rejected", JSONObject().put("_0", data))
        fun conflict(revision: Long) = JSONObject().put("revisionConflict", JSONObject().put("current", revision))
        assertEquals(MutationResult.Rejected("revisionConflict"), recover(MessageChange.Withdraw, rejected(conflict(3))))
        for (bad in listOf(rejected(conflict(0)), rejected(conflict(3).put("permissionDenied", JSONObject())),
            rejected(JSONObject().put("unknown", JSONObject())), JSONObject().put("closed", false))) {
            assertTrue(runCatching { recover(MessageChange.Withdraw, bad) }.exceptionOrNull() is InvalidFrame)
        }
    }
}
