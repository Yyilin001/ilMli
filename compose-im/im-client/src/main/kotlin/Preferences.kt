package com.composeim.client

import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.Base64
import java.util.UUID
import org.json.JSONObject

enum class PreferenceKind(internal val key: String) {
    STRANGER_MESSAGES("strangerMessage"), FRIEND_REQUESTS("userAdd"),
    READ_RECEIPTS("readReceipt"), LIVE_ACTIVITY("liveActivity");
    internal val operation get() = key + "Preference"
}

sealed class PrivacySetting(val kind: PreferenceKind) {
    data class StrangerMessages(val allow: Boolean) : PrivacySetting(PreferenceKind.STRANGER_MESSAGES)
    data class FriendRequests(val allow: Boolean) : PrivacySetting(PreferenceKind.FRIEND_REQUESTS)
    data class ReadReceipts(val direct: Boolean, val group: Boolean) : PrivacySetting(PreferenceKind.READ_RECEIPTS)
    data class LiveActivity(val online: Boolean, val typing: Boolean) : PrivacySetting(PreferenceKind.LIVE_ACTIVITY)

    internal fun fields(): Map<String, Any> = when (this) {
        is StrangerMessages -> mapOf("permission" to if (allow) "allow" else "deny")
        is FriendRequests -> mapOf("permission" to if (allow) "allow" else "deny")
        is ReadReceipts -> mapOf("allowsDirectReadReceipts" to direct, "allowsGroupReadReceipts" to group)
        is LiveActivity -> mapOf("allowsOnlinePresence" to online, "allowsTypingIndicators" to typing)
    }

    internal fun json(): JSONObject {
        val values = JSONObject()
        for ((field, value) in fields()) values.put(if (field == "permission") "_0" else field, value)
        return JSONObject().put(kind.key, values)
    }
}

data class PreferenceSnapshot(val user: UUID, val revision: Long, val setting: PrivacySetting)
data class PreferenceChange(
    val previous: PreferenceSnapshot, val setting: PrivacySetting, val operation: UUID = UUID.randomUUID(),
    val deadline: Long = System.currentTimeMillis() + 115_000,
) {
    init {
        require(previous.setting.kind == setting.kind && previous.revision in 0 until Long.MAX_VALUE && deadline > 0)
    }
}

// JSONObject getters otherwise coerce strings, booleans and fractional revisions.
private fun JSONObject.integer(key: String): Long {
    val raw = get(key)
    valid(raw is Int || raw is Long)
    return (raw as Number).toLong()
}

private fun JSONObject.flag(key: String) = get(key) as? Boolean ?: throw InvalidFrame("Invalid preference flag")

internal fun JSONObject.setting(kind: PreferenceKind): PrivacySetting {
    valid(length() == 1 && has(kind.key))
    val value = getJSONObject(kind.key)
    fun allow() = when (value.getString("_0")) {
        "allow" -> true
        "deny" -> false
        else -> throw InvalidFrame("Unknown privacy setting")
    }
    return when (kind) {
        PreferenceKind.STRANGER_MESSAGES -> PrivacySetting.StrangerMessages(allow())
        PreferenceKind.FRIEND_REQUESTS -> PrivacySetting.FriendRequests(allow())
        PreferenceKind.READ_RECEIPTS -> PrivacySetting.ReadReceipts(value.flag("allowsDirectReadReceipts"),
            value.flag("allowsGroupReadReceipts"))
        PreferenceKind.LIVE_ACTIVITY -> PrivacySetting.LiveActivity(value.flag("allowsOnlinePresence"),
            value.flag("allowsTypingIndicators"))
    }
}

data class PendingPreference(val change: PreferenceChange, val retryAtMillis: Long)
class PreferenceInProgress : Exception("An earlier preference is awaiting confirmation")
class PreferenceDeferred(val retryAtMillis: Long) : IOException("Preference retry deferred")
private class PreferenceAbsent : IOException("Preference not recorded")

class PreferenceRejected(val reason: String) : Exception("Privacy change rejected ($reason)")

class Preferences internal constructor(
    private val identity: Identity, private val local: PersonalSync, private val request: suspend (String, JSONObject?) -> JSONObject,
) {
    private val actor = identity.user.toString().uppercase()

    suspend fun read(kind: PreferenceKind): PreferenceSnapshot {
        val json = request("/api/account-preferences/${kind.operation}/baseline", null)
        valid(json.getJSONObject("ownerUserID").getString("rawValue") == actor && json.integer("revision") >= 0)
        return local.rememberPreference(PreferenceSnapshot(identity.user, json.integer("revision"), json.getJSONObject("value").setting(kind)))
    }

    suspend fun pending(): List<PendingPreference> = local.pendingPreferences()

    /** Persist before network I/O. At most one outstanding change per setting and device. */
    suspend fun enqueue(change: PreferenceChange): PendingPreference = local.queuePreference(change)

    suspend fun update(change: PreferenceChange): PreferenceSnapshot {
        val pending = enqueue(change)
        checkCooldown(pending)
        return execute(change, if (expired(change)) "closeIfAbsent" else null)
    }

    suspend fun recover(change: PreferenceChange): PreferenceSnapshot {
        pending().firstOrNull { it.change == change }?.let(::checkCooldown)
        return execute(change, "query")
    }

    /** Query first after an interruption. Only an explicit absence permits resubmission. */
    suspend fun resume(change: PreferenceChange): PreferenceSnapshot {
        val work = pending().singleOrNull { it.change == change } ?: return recover(change)
        checkCooldown(work)
        if (expired(change)) return execute(change, "closeIfAbsent")
        return try {
            execute(change, "query")
        } catch (_: PreferenceAbsent) {
            if (pending().none { it.change == change }) return recover(change)
            execute(change, if (expired(change)) "closeIfAbsent" else null)
        }
    }

    private fun expired(change: PreferenceChange) = System.currentTimeMillis() >= change.deadline

    private fun checkCooldown(work: PendingPreference) {
        if (work.retryAtMillis > System.currentTimeMillis()) throw PreferenceDeferred(work.retryAtMillis)
    }

    private suspend fun execute(change: PreferenceChange, action: String?): PreferenceSnapshot {
        try {
            return perform(change, action)
        } catch (failure: AccountFailure) {
            val seconds = failure.retryAfterSeconds ?: throw failure
            defer(change, seconds.coerceIn(1, 86400) * 1000)
        }
    }

    private suspend fun defer(change: PreferenceChange, millis: Long): Nothing {
        val until = System.currentTimeMillis() + millis
        local.deferPreference(change, until)
        throw PreferenceDeferred(until)
    }

    private suspend fun perform(change: PreferenceChange, action: String?): PreferenceSnapshot {
        require(change.previous.user == identity.user)
        val kind = change.setting.kind
        val key = kind.operation
        val operation = change.operation.toString().uppercase()
        fun reference(id: String) = JSONObject().put("rawValue", id)
        fun variant(key: String, id: String) = JSONObject().put(key, JSONObject().put("_0", reference(id)))
        val proof = JSONObject().put("accountID", reference(actor)).put("scope", variant("account", actor))
            .put("operation", variant(key, operation))
        val digest = operationDigest(key, change.setting.fields() + mapOf(
            "identity" to "$actor/account/$actor/$key/$operation", "expectedRevision" to change.previous.revision,
            "firstSubmissionDeadline" to change.deadline))
        val encoded = Base64.getEncoder().encodeToString(digest)
        val body = JSONObject().put("identity", proof)
        if (action != null) body.put("action", action).put("fingerprint", JSONObject().put("version", 1).put("digest", encoded))
        else body.put("value", change.setting.json()).put("firstSubmissionDeadlineMilliseconds", change.deadline)
            .put("expectedRevision", change.previous.revision)
        val path = if (action != null) "recover" else "submit"
        val response = request("/api/account-preferences/operations/$path", body)
        valid(response.length() == 1)
        if (response.has("fingerprintConflict")) throw PreferenceRejected("fingerprintConflict")
        if (response.has("unresolved")) {
            valid(action == "query" && response.getJSONObject("unresolved").length() == 0)
            throw PreferenceAbsent()
        }
        val deferred = response.has("deferred")
        val receipt = response.getJSONObject(if (deferred) "deferred" else "receipt").getJSONObject("_0")
        val owner = receipt.getJSONObject("identity")
        valid(owner.getJSONObject("scope").length() == 1 && owner.getJSONObject("operation").length() == 1)
        val fingerprint = receipt.getJSONObject("fingerprint")
        fun JSONObject.reference(key: String) = getJSONObject(key).getJSONObject("_0").getString("rawValue")
        valid(owner.getJSONObject("accountID").getString("rawValue") == actor &&
            owner.getJSONObject("scope").reference("account") == actor &&
            owner.getJSONObject("operation").reference(key) == operation &&
            fingerprint.integer("version") == 1L && fingerprint.getString("digest") == encoded)
        if (deferred) {
            valid(receipt.getString("reason") in setOf("rateLimited", "admissionUnavailable"))
            val millis = if (receipt.has("retryAfterMilliseconds")) receipt.integer("retryAfterMilliseconds") else 1000
            valid(millis in 1..86_400_000)
            defer(change, millis)
        }
        valid(receipt.integer("resolvedAtMilliseconds") > 0)
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1)
        if (outcome.has("closed") || outcome.has("rejected")) {
            val reason = if (outcome.has("closed")) {
                valid(outcome.getJSONObject("closed").length() == 0)
                "closed"
            } else {
                val rejection = outcome.getJSONObject("rejected").getJSONObject("_0")
                valid(rejection.length() == 1)
                val code = rejection.keys().next()
                val details = rejection.getJSONObject(code)
                if (code == "revisionConflict") valid(details.integer("currentRevision") >= 0)
                else valid(code in setOf("firstSubmissionExpired", "invalidDeadline", "permissionDenied") && details.length() == 0)
                code
            }
            local.finishPreference(change, null)
            throw PreferenceRejected(reason)
        }
        val applied = outcome.getJSONObject("applied")
        valid(applied.getJSONObject("value").setting(kind) == change.setting &&
            applied.integer("revision") == change.previous.revision + 1)
        val result = PreferenceSnapshot(identity.user, applied.integer("revision"), change.setting)
        // Recovery returns this operation's receipt even when a newer change is already visible.
        local.finishPreference(change, result)
        return result
    }
}
