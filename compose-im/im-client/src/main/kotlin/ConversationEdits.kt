package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.Base64
import java.util.UUID
import kotlin.math.roundToLong
import org.json.JSONObject

class ConversationInProgress : Exception("This room already has an unconfirmed change")
class ConversationIdentityConflict : Exception("Conversation operation fingerprint conflict")

/** A room has one frozen command per installation. Reconciliation never changes its revision or dates. */
class ConversationEdits internal constructor(
    private val owner: Identity, private val local: PersonalSync,
    private val post: suspend (String, JSONObject) -> JSONObject,
) {
    suspend fun pending(room: UUID? = null) = local.pendingConversations(room)
    suspend fun enqueue(change: ConversationChange) = local.queueConversation(change)

    suspend fun execute(change: ConversationChange, session: RealtimeSession?, retry: Boolean): Boolean {
        if (session != null) require(owner == Identity(session.info.user, session.info.device))
        return execute(change, retry) {
            change.submit(session ?: throw IOException("Gateway disconnected"))
        }
    }

    internal suspend fun execute(change: ConversationChange, retry: Boolean, submit: suspend () -> Boolean): Boolean {
        check(pending(change.room).singleOrNull() == change)
        val expired = System.currentTimeMillis() >= change.deadline
        val result = if (retry || expired) recover(change, expired) else null
        val applied = when {
            result != null -> result
            System.currentTimeMillis() >= change.deadline -> checkNotNull(recover(change, true))
            else -> submit()
        }
        local.finishConversation(change, applied)
        return applied
    }

    private suspend fun recover(change: ConversationChange, close: Boolean): Boolean? {
        fun UUID.reference() = JSONObject().put("rawValue", toString().uppercase())
        fun variant(key: String, value: UUID) = JSONObject().put(key, JSONObject().put("_0", value.reference()))
        val identity = JSONObject().put("accountID", owner.user.reference())
            .put("scope", variant("room", change.room))
            .put("operation", variant("conversationPreference", change.operation))
        val digest = Base64.getEncoder().encodeToString(change.fingerprint(owner.user))
        val request = JSONObject().put("identity", identity).put("action", if (close) "closeIfAbsent" else "query")
            .put("fingerprint", JSONObject().put("version", 1).put("digest", digest))
        val response = post("/api/rooms/${change.room.toString().uppercase()}/personal-preferences/operations/recover", request)
        valid(response.length() == 1)
        if (response.has("fingerprintConflict")) throw ConversationIdentityConflict()
        if (response.has("unresolved")) {
            valid(!close && response.getJSONObject("unresolved").length() == 0)
            return null
        }
        return change.checkRecovery(response.getJSONObject("receipt").getJSONObject("_0"), owner.user, digest)
    }
}

private fun JSONObject.integerValue(name: String): Long {
    val value = get(name)
    valid(value is Int || value is Long)
    return (value as Number).toLong()
}

// ServerJSON encodes Foundation dates in seconds since 2001, including fractional seconds.
private fun JSONObject.timestamp(name: String): Long {
    val seconds = (get(name) as? Number)?.toDouble() ?: throw InvalidFrame("Invalid conversation date")
    val millis = (seconds + 978307200.0) * 1000
    valid(millis.isFinite() && millis > 0 && millis < Long.MAX_VALUE.toDouble())
    return millis.roundToLong()
}

private fun ConversationChange.checkRecovery(receipt: JSONObject, user: UUID, digest: String): Boolean {
    val identity = receipt.getJSONObject("identity")
    val fingerprint = receipt.getJSONObject("fingerprint")
    fun JSONObject.id(key: String) = getJSONObject(key).getString("rawValue")
    fun JSONObject.variant(key: String): String {
        valid(length() == 1)
        return getJSONObject(key).id("_0")
    }
    valid(identity.id("accountID") == user.toString().uppercase() &&
        identity.getJSONObject("scope").variant("room") == room.toString().uppercase() &&
        identity.getJSONObject("operation").variant("conversationPreference") == operation.toString().uppercase() &&
        fingerprint.integerValue("version") == 1L && fingerprint.getString("digest") == digest &&
        receipt.integerValue("resolvedAtMilliseconds") > 0)
    val outcome = receipt.getJSONObject("outcome")
    valid(outcome.length() == 1)
    if (outcome.has("closed")) {
        valid(outcome.getJSONObject("closed").length() == 0)
        return false
    }
    if (outcome.has("rejected")) {
        val reason = outcome.getJSONObject("rejected").getJSONObject("_0")
        valid(reason.length() == 1)
        val name = reason.keys().next()
        val detail = reason.getJSONObject(name)
        if (name == "revisionConflict") valid(detail.integerValue("current") >= 0)
        else valid(name in setOf("permissionDenied", "notFound", "expiredUnsubmitted") && detail.length() == 0)
        return false
    }
    val value = outcome.getJSONObject("committed").getJSONObject("_0")
    valid(value.length() == 1)
    val state = value.getJSONObject("conversationState").getJSONObject("_0")
    val until = if (state.isNull("muteUntil")) 0L else state.timestamp("muteUntil")
    valid(state.id("roomID") == room.toString().uppercase() && state.integerValue("revision") == revision + 1 &&
        state.get("isPinned") == pinned && state.get("isArchived") == archived &&
        state.timestamp("updatedAt") > 0 && until == muteUntilMillis)
    return true
}
