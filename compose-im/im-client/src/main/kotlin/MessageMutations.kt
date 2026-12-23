package com.composeim.client

import java.util.Base64
import java.util.UUID
import org.json.JSONObject

sealed interface MessageChange {
    data class Edit(val text: String) : MessageChange {
        companion object { const val MAX_UTF8_BYTES = 4096 }
        init { require(text.encodeToByteArray(throwOnInvalidSequence = true).size in 1..MAX_UTF8_BYTES) }
    }
    data object Withdraw : MessageChange
}

data class Mutation(
    val actor: UUID, val room: UUID, val message: UUID, val revision: Long, val change: MessageChange,
    val operation: UUID = UUID.randomUUID(), val deadline: Long = System.currentTimeMillis() + 115_000,
) {
    init { require(revision in 1 until Long.MAX_VALUE && deadline > 0) }
}

sealed interface MutationResult {
    data class Committed(val revision: Long, val sequence: Long, val event: UUID) : MutationResult
    data class Rejected(val reason: String) : MutationResult
    data object Pending : MutationResult
}

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))

private fun JSONObject.positive(name: String): Long {
    val value = get(name)
    valid(value is Int || value is Long)
    return (value as Number).toLong().also { valid(it > 0) }
}

class MessageMutations internal constructor(
    private val id: Identity, private val request: suspend (String, JSONObject) -> JSONObject,
) {
    suspend fun submit(command: Mutation) = perform(command, null)

    /** Closing a missing operation prevents a delayed submit from racing the next edit. */
    suspend fun recover(command: Mutation, closeIfAbsent: Boolean = false) =
        perform(command, if (closeIfAbsent) "closeIfAbsent" else "query")

    private suspend fun perform(command: Mutation, recovery: String?): MutationResult = with(command) {
        require(actor == id.user)
        val text = (change as? MessageChange.Edit)?.text
        val kind = if (text == null) "withdrawMessage" else "editMessage"
        val key = "${actor.key()}/message/${room.key()}/${message.key()}/$kind/${operation.key()}"
        val digest = operationDigest(kind, mapOf("identity" to key, "expectedRevision" to revision, "text" to text,
            "firstSubmissionDeadline" to deadline))
        val encoded = Base64.getEncoder().encodeToString(digest)
        val base = "/api/rooms/${room.key()}/message-mutations"
        val body = JSONObject().put("firstSubmissionDeadlineMilliseconds", deadline)
        val result = if (recovery != null) {
            val target = JSONObject().put("_0", room.json()).put("_1", message.json())
            val proof = JSONObject().put("accountID", actor.json()).put("scope", JSONObject().put("message", target))
                .put("operation", JSONObject().put(kind, JSONObject().put("_0", operation.json())))
            body.put("identity", proof).put("fingerprint", JSONObject().put("version", 1).put("digest", encoded))
                .put("action", recovery)
            request("$base/operations/recover", body)
        } else {
            body.put("roomID", room.json()).put("actorUserID", actor.json()).put("operationID", operation.json())
                .put("messageID", message.json()).put("expectedMessageRevision", revision)
            if (text != null) body.put("text", text)
            request(base + if (text == null) "/withdraw" else "/edit", body)
        }
        valid(result.length() == 1)
        if (result.has("unresolved") || result.has("deferred")) return MutationResult.Pending
        if (result.has("fingerprintConflict")) return MutationResult.Rejected("fingerprintConflict")
        val receipt = result.getJSONObject("receipt").getJSONObject("_0")
        val identity = receipt.getJSONObject("identity")
        val scope = identity.getJSONObject("scope")
        val operationKey = identity.getJSONObject("operation")
        valid(scope.length() == 1 && operationKey.length() == 1)
        val target = scope.getJSONObject("message")
        val fingerprint = receipt.getJSONObject("fingerprint")
        valid(identity.id("accountID") == actor && target.id("_0") == room && target.id("_1") == message &&
            operationKey.getJSONObject(kind).id("_0") == operation &&
            fingerprint.positive("version") == 1L && fingerprint.getString("digest") == encoded)
        receipt.positive("resolvedAtMilliseconds")
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1)
        if (outcome.has("closed")) {
            valid(outcome.optJSONObject("closed") != null)
            return MutationResult.Rejected("closed")
        }
        if (outcome.has("rejected")) {
            val rejected = outcome.getJSONObject("rejected").getJSONObject("_0")
            valid(rejected.length() == 1)
            val reason = rejected.keys().next()
            val details = rejected.getJSONObject(reason)
            when (reason) {
                "revisionConflict" -> details.positive("current")
                "expiredUnsubmitted", "permissionDenied", "roomNotFound", "messageNotFound", "alreadyWithdrawn" -> Unit
                else -> valid(false)
            }
            return MutationResult.Rejected(reason)
        }
        val applied = outcome.getJSONObject("committed").getJSONObject("_0")
        val next = applied.positive("messageRevision")
        valid(applied.id("messageID") == message && next == revision + 1)
        MutationResult.Committed(next, applied.positive("roomSequence"), applied.id("eventID"))
    }
}
