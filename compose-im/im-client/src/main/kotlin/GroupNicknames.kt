package com.composeim.client

import org.json.JSONObject
import java.text.Normalizer
import java.util.Base64
import java.util.UUID

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))

data class NicknameSnapshot(val user: UUID, val room: UUID, val revision: Long?, val name: String?)

/** Empty input clears a contact alias or group nickname. */
fun isValidProfileNameEdit(text: String): Boolean = try {
    normalizedNickname(text)
    true
} catch (_: IllegalArgumentException) {
    false
} catch (_: java.nio.charset.CharacterCodingException) {
    false
}

internal fun normalizedNickname(text: String): String? {
    val name = Normalizer.normalize(text.trim(), Normalizer.Form.NFC)
    require(name.encodeToByteArray(throwOnInvalidSequence = true).size <= 80 && name.codePoints().noneMatch {
        Character.isISOControl(it) || Character.getType(it) == Character.FORMAT.toInt()
    })
    return name.ifEmpty { null }
}

class NicknameChange(val previous: NicknameSnapshot, text: String, val operation: UUID = UUID.randomUUID(),
    val deadline: Long = System.currentTimeMillis() + 300000) {
    val name = normalizedNickname(text)
    init { require(deadline > 0 && (previous.revision == null || previous.revision > 0)) }
    internal fun digest() = Base64.getEncoder().encodeToString(operationDigest("groupNickname", mapOf(
        "actor" to previous.user.key(), "target" to previous.room.key(), "operation" to operation.key(),
        "expectedRevision" to previous.revision, "name" to name, "firstSubmissionDeadline" to deadline)))
}

class GroupNicknames internal constructor(private val id: Identity,
    private val request: suspend (String, String, JSONObject?) -> JSONObject) {
    private fun path(room: UUID) = "/api/profile-presentations/groups/${room.key()}/nickname"

    private fun decode(room: UUID, value: JSONObject): NicknameSnapshot {
        valid(value.id("userID") == id.user && value.id("roomID") == room && value.getLong("revision") > 0)
        val name = if (value.isNull("groupNickname")) null else value.getString("groupNickname")
        valid(name == null || normalizedNickname(name) == name)
        return NicknameSnapshot(id.user, room, value.getLong("revision"), name)
    }

    suspend fun read(room: UUID): NicknameSnapshot {
        val response = request("GET", path(room), null)
        valid(response.id("actorUserID") == id.user && response.id("roomID") == room)
        if (response.isNull("value")) return NicknameSnapshot(id.user, room, null, null)
        return decode(room, response.getJSONObject("value"))
    }

    suspend fun update(change: NicknameChange, recover: Boolean = false, closeIfAbsent: Boolean = false): NicknameSnapshot {
        val prior = change.previous
        require(prior.user == id.user)
        val room = prior.room
        val receipt = if (recover || closeIfAbsent) {
            val scope = JSONObject().put("room", JSONObject().put("_0", room.json()))
            val operation = JSONObject().put("groupNickname", JSONObject().put("_0", change.operation.json()))
            val identity = JSONObject().put("accountID", id.user.json()).put("scope", scope).put("operation", operation)
            val body = JSONObject().put("identity", identity).put("action", if (closeIfAbsent) "closeIfAbsent" else "query")
                .put("fingerprint", JSONObject().put("version", 1).put("digest", change.digest()))
            val result = request("POST", path(room) + "/operations/recover", body)
            valid(result.length() == 1)
            if (result.has("unresolved")) throw NameUnresolved()
            if (result.has("fingerprintConflict")) throw ContactRejected(change.operation)
            result.getJSONObject("receipt").getJSONObject("_0")
        } else {
            val body = JSONObject().put("actorUserID", id.user.json()).put("roomID", room.json())
                .put("operationID", change.operation.json()).put("expectedRevision", prior.revision)
                .put("nickname", change.name).put("firstSubmissionDeadlineMilliseconds", change.deadline)
            request("PUT", path(room), body)
        }
        val identity = receipt.getJSONObject("identity")
        val scope = identity.getJSONObject("scope")
        val operation = identity.getJSONObject("operation")
        val proof = receipt.getJSONObject("fingerprint")
        valid(identity.id("accountID") == id.user && scope.length() == 1 && scope.getJSONObject("room").id("_0") == room &&
            operation.length() == 1 && operation.getJSONObject("groupNickname").id("_0") == change.operation &&
            proof.getInt("version") == 1 && proof.getString("digest") == change.digest() && receipt.getLong("resolvedAtMilliseconds") > 0)
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1)
        checkNameOutcome(outcome, change.operation)
        val saved = decode(room, outcome.getJSONObject("committed").getJSONObject("_0"))
        valid(saved.name == change.name && checkNotNull(saved.revision) - 1 == (prior.revision ?: 0L))
        return saved
    }
}
