package com.composeim.client

import org.json.JSONObject
import java.util.Base64
import java.util.UUID

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))

data class AliasSnapshot(val owner: UUID, val target: UUID, val revision: Long?, val remark: String?)

class AliasChange(val previous: AliasSnapshot, text: String, val operation: UUID = UUID.randomUUID(),
    val deadline: Long = System.currentTimeMillis() + 300000) {
    val name = normalizedNickname(text)
    init {
        require(previous.owner != previous.target && deadline > 0 && (previous.revision == null || previous.revision > 0))
    }
    internal fun digest() = Base64.getEncoder().encodeToString(operationDigest("contactAlias", mapOf(
        "actor" to previous.owner.key(), "target" to previous.target.key(), "operation" to operation.key(),
        "expectedRevision" to previous.revision, "name" to name, "firstSubmissionDeadline" to deadline)))
}

class ContactAliases internal constructor(private val id: Identity,
    private val request: suspend (String, String, JSONObject?) -> JSONObject) {
    private fun path(target: UUID) = "/api/profile-presentations/contact-aliases/${target.key()}"

    private fun decode(target: UUID, value: JSONObject?): AliasSnapshot {
        if (value == null) return AliasSnapshot(id.user, target, null, null)
        valid(value.id("ownerUserID") == id.user && value.id("targetUserID") == target && value.getLong("revision") > 0)
        val name = if (value.isNull("remarkName")) null else value.getString("remarkName")
        valid(name == null || normalizedNickname(name) == name)
        return AliasSnapshot(id.user, target, value.getLong("revision"), name)
    }

    suspend fun read(target: UUID): AliasSnapshot {
        require(target != id.user)
        val response = request("GET", path(target), null)
        valid(response.id("ownerUserID") == id.user && response.id("targetUserID") == target)
        return decode(target, response.optJSONObject("value"))
    }

    suspend fun update(change: AliasChange, recover: Boolean = false, closeIfAbsent: Boolean = false): AliasSnapshot {
        val prior = change.previous
        require(prior.owner == id.user)
        val target = prior.target
        val receipt = if (recover || closeIfAbsent) {
            val pair = JSONObject().put("_0", id.user.json()).put("_1", target.json())
            val op = JSONObject().put("contactAlias", JSONObject().put("_0", change.operation.json()))
            val identity = JSONObject().put("accountID", id.user.json()).put("scope", JSONObject().put("userPair", pair)).put("operation", op)
            val body = JSONObject().put("identity", identity).put("action", if (closeIfAbsent) "closeIfAbsent" else "query")
                .put("fingerprint", JSONObject().put("version", 1).put("digest", change.digest()))
            val result = request("POST", path(target) + "/operations/recover", body)
            valid(result.length() == 1)
            if (result.has("unresolved")) throw NameUnresolved()
            if (result.has("fingerprintConflict")) throw ContactRejected(change.operation)
            result.getJSONObject("receipt").getJSONObject("_0")
        } else {
            val body = JSONObject().put("ownerUserID", id.user.json()).put("targetUserID", target.json())
                .put("operationID", change.operation.json()).put("expectedRevision", prior.revision)
                .put("remarkName", change.name).put("firstSubmissionDeadlineMilliseconds", change.deadline)
            request("PUT", path(target), body)
        }
        val identity = receipt.getJSONObject("identity")
        val pair = identity.getJSONObject("scope").getJSONObject("userPair")
        val proof = receipt.getJSONObject("fingerprint")
        valid(identity.id("accountID") == id.user && pair.id("_0") == id.user && pair.id("_1") == target &&
            identity.getJSONObject("operation").getJSONObject("contactAlias").id("_0") == change.operation &&
            proof.getInt("version") == 1 && proof.getString("digest") == change.digest() && receipt.getLong("resolvedAtMilliseconds") > 0)
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1)
        checkNameOutcome(outcome, change.operation)
        val saved = decode(target, outcome.getJSONObject("committed").getJSONObject("_0"))
        valid(saved.remark == change.name && checkNotNull(saved.revision) - 1 == (prior.revision ?: 0L))
        return saved
    }
}
