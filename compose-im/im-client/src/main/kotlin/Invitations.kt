package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.net.URLEncoder
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))
private fun JSONObject.uuid(key: String) = UUID.fromString(getString(key))
private fun JSONObject.optional(key: String) = if (isNull(key)) null else getString(key)
private fun JSONObject.title() = getString("room_title").trim().also { valid(it.toByteArray().size in 1..120) }

class InviteSecret private constructor(internal val raw: String) {
    override fun toString() = "<redacted-invitation>"
    fun shareUrl() = "iim://group-invite?token=$raw"
    internal fun digest() = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray())
    companion object {
        private val token = Regex("[a-zA-Z0-9_-]{43}")
        fun parse(value: String): InviteSecret {
            val text = value.trim()
            val raw = if (text.startsWith("iim://group-invite?token=", ignoreCase = true)) text.substringAfter('=') else text
            require(token.matches(raw))
            return InviteSecret(raw)
        }
    }
}

data class InviteLink(val id: UUID, val title: String, val expires: Long, val remaining: Int, val secret: InviteSecret)
enum class JoinStatus { PENDING, APPROVING, APPROVED, REJECTED, CANCELLED }
data class InvitePreview(val room: UUID, val invite: UUID, val title: String, val expires: Long,
    val member: Boolean, val status: JoinStatus?, val request: UUID?)
data class JoinRequest(val id: UUID, val applicant: UUID, val invite: UUID, val note: String?, val created: Long)
data class JoinPage(val requests: List<JoinRequest>, val next: String?)

sealed class InviteAction(val kind: String, val tag: String, val revision: Long? = null) {
    init { require(revision == null || revision in 0 until Long.MAX_VALUE) }
    class Create(revision: Long, val lifetime: Long = 604800, val uses: Int = 100) :
        InviteAction("groupInvite", "create", revision) {
        init { require(lifetime in 300..2592000 && uses in 1..1000) }
    }
    class Revoke(val invite: UUID, revision: Long) : InviteAction("groupInvite", "revoke", revision)
    class Submit internal constructor(val invite: UUID, internal val hash: String, note: String?) :
        InviteAction("groupJoinRequest", "submit") {
        constructor(invite: UUID, secret: InviteSecret, note: String?) :
            this(invite, Base64.getEncoder().encodeToString(secret.digest()), note)
        val note = note?.trim()?.takeIf(String::isNotEmpty)
        init { require(Base64.getDecoder().decode(hash).size == 32 && (this.note?.encodeToByteArray(throwOnInvalidSequence = true)?.size ?: 0) <= 500) }
    }
    class Cancel(val request: UUID) : InviteAction("groupJoinRequest", "cancel")
    class Decide(val request: UUID, val approve: Boolean, revision: Long) :
        InviteAction("groupJoinDecision", "decide", revision) {
        val decision = if (approve) "approve" else "reject"
    }

    internal fun json(): JSONObject {
        val body = JSONObject().put("expectedMembershipRevision", revision)
        when (this) {
            is Create -> body.put("lifetimeSeconds", lifetime).put("maximumApprovedUses", uses)
            is Revoke -> body.put("inviteID", invite.json())
            is Submit -> body.put("inviteID", invite.json()).put("tokenDigest", hash).put("note", note)
            is Cancel -> body.put("requestID", request.json())
            is Decide -> body.put("requestID", request.json()).put("decision", decision)
        }
        return JSONObject().put(tag, body)
    }

    internal fun fields(): Map<String, Any?> = when (this) {
        is Create -> mapOf("lifetime" to lifetime, "uses" to uses.toLong(), "membership" to revision)
        is Revoke -> mapOf("invite" to invite.key(), "membership" to revision)
        is Submit -> mapOf("invite" to invite.key(), "tokenDigest" to Base64.getDecoder().decode(hash), "note" to note)
        is Cancel -> mapOf("request" to request.key())
        is Decide -> mapOf("request" to request.key(), "decision" to decision, "membership" to revision)
    }
}

private fun JSONObject.action(): InviteAction {
    valid(length() == 1)
    val tag = keys().next()
    val body = getJSONObject(tag)
    fun rev() = body.getLong("expectedMembershipRevision")
    return when (tag) {
        "create" -> InviteAction.Create(rev(), body.getLong("lifetimeSeconds"), body.getInt("maximumApprovedUses"))
        "revoke" -> InviteAction.Revoke(body.id("inviteID"), rev())
        "submit" -> InviteAction.Submit(body.id("inviteID"), body.getString("tokenDigest"), body.optional("note"))
        "cancel" -> InviteAction.Cancel(body.id("requestID"))
        "decide" -> {
            val decision = body.getString("decision")
            valid(decision == "approve" || decision == "reject")
            InviteAction.Decide(body.id("requestID"), decision == "approve", rev())
        }
        else -> error("Unknown invitation action")
    }
}

class InviteCommand(val room: UUID, val action: InviteAction, val operation: UUID = UUID.randomUUID(),
    val deadline: Long = System.currentTimeMillis() + 115_000) {
    init { require(deadline > 0) }
    internal fun intent(actor: UUID): JSONObject {
        val scope = JSONObject().put("room", JSONObject().put("_0", room.json()))
        val key = JSONObject().put(action.kind, JSONObject().put("_0", operation.json()))
        val identity = JSONObject().put("accountID", actor.json()).put("scope", scope).put("operation", key)
        return JSONObject().put("identity", identity).put("confirmedUntilMilliseconds", deadline).put("action", action.json())
    }

    internal fun verify(actor: UUID, response: JSONObject, proofKey: String) {
        val identity = response.getJSONObject("identity")
        val scope = identity.getJSONObject("scope")
        val key = identity.getJSONObject("operation")
        valid(identity.id("accountID") == actor && scope.length() == 1 && scope.getJSONObject("room").id("_0") == room &&
            key.length() == 1 && key.getJSONObject(action.kind).id("_0") == operation)
        val digest = operationDigest(action.kind, action.fields() + mapOf("deadline" to deadline, "action" to action.tag,
            "identity" to "${actor.key()}/room/${room.key()}/${action.kind}/${operation.key()}"))
        val proof = response.getJSONObject(proofKey)
        valid(proof.getInt("version") == 1 && proof.getString("digest") == Base64.getEncoder().encodeToString(digest))
    }
}

sealed interface InviteResult {
    data object Pending : InviteResult
    data class Rejected(val reason: String) : InviteResult
    data class Saved(val id: UUID) : InviteResult
}

class Invitations internal constructor(private val owner: Identity, directory: File,
    private val request: suspend (String, JSONObject?) -> JSONObject) {
    private val file = File(directory, "invites-${owner.user}-${owner.device}.sqlite")
    private fun path(room: UUID) = "/api/rooms/${room.key()}/invitation-operations"

    suspend fun revision(room: UUID): Long {
        val baseline = request("${path(room)}/baseline", null)
        valid(baseline.id("roomID") == room)
        return baseline.getLong("membershipRevision").also { valid(it in 0 until Long.MAX_VALUE) }
    }

    suspend fun links(room: UUID): List<InviteLink> {
        val items = request("/api/group-invites?room_id=${room.key()}", null).getJSONArray("items")
        val ids = mutableSetOf<UUID>()
        return List(items.length()) { index ->
            with(items.getJSONObject(index)) {
                val max = getInt("maximum_approved_uses")
                val count = getInt("approved_use_count")
                val end = getLong("expires_at_ms")
                val id = uuid("invite_id")
                valid(ids.add(id) && uuid("room_id") == room && max in 1..1000 && count in 0..max &&
                    getLong("created_at_ms") in 1 until end && getString("state") == "active")
                InviteLink(id, title(), end, max - count, InviteSecret.parse(getString("token")))
            }
        }
    }

    suspend fun preview(secret: InviteSecret): InvitePreview {
        val body = request("/api/group-invites/preview", JSONObject().put("token", secret.raw))
        with(body) {
            val status = optional("request_state")?.let { JoinStatus.valueOf(it.uppercase()) }
            val id = optional("request_id")?.let(UUID::fromString)
            valid((status == null) == (id == null) && getLong("expires_at_ms") > 0)
            return InvitePreview(uuid("room_id"), uuid("invite_id"), title(), getLong("expires_at_ms"),
                getBoolean("is_already_member"), status, id)
        }
    }

    suspend fun requests(room: UUID, cursor: String? = null, size: Int = 100): JoinPage {
        require(size in 1..100 && (cursor == null || cursor.toByteArray().size in 1..1024))
        val suffix = cursor?.let { "&cursor=" + URLEncoder.encode(it, "UTF-8") }.orEmpty()
        val page = request("/api/group-join-requests?room_id=${room.key()}&page_size=$size$suffix", null)
        val next = page.optional("next_cursor")
        val items = page.getJSONArray("items")
        valid(items.length() <= size && (next == null || (next != cursor && next.toByteArray().size in 1..1024)))
        val ids = mutableSetOf<UUID>()
        return JoinPage(List(items.length()) { index ->
            with(items.getJSONObject(index)) {
                val id = uuid("request_id")
                val note = optional("note")
                val created = getLong("created_at_ms")
                valid(ids.add(id) && uuid("room_id") == room && getString("state") == "pending" &&
                    isNull("resumable_decision_operation_id") && isNull("decided_at_ms") &&
                    (note?.toByteArray()?.size ?: 0) <= 500 && created > 0)
                JoinRequest(id, uuid("applicant_user_id"), uuid("invite_id"), note, created)
            }
        }, next)
    }

    // Persist the semantic intent, never the bearer, URL or short-lived admission.
    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("CREATE TABLE IF NOT EXISTS intents(room TEXT PRIMARY KEY, op TEXT UNIQUE, deadline INTEGER, action TEXT)")
            block(db)
        }
    }

    suspend fun pending(): List<InviteCommand> = store { db ->
        db.rawQuery("SELECT room,op,deadline,action FROM intents ORDER BY rowid", null).use {
            buildList {
                while (it.moveToNext()) add(InviteCommand(UUID.fromString(it.getString(0)), JSONObject(it.getString(3)).action(),
                    UUID.fromString(it.getString(1)), it.getLong(2)))
            }
        }
    }

    suspend fun reconcile(command: InviteCommand, closeIfAbsent: Boolean = false) =
        execute(command, null, true, closeIfAbsent)
    suspend fun apply(command: InviteCommand, secret: InviteSecret? = null) = execute(command, secret, false)

    private suspend fun execute(command: InviteCommand, secret: InviteSecret?, queryOnly: Boolean, close: Boolean = false): InviteResult = with(command) {
        val actor = owner.user
        val intent = intent(actor)
        if (!queryOnly && action is InviteAction.Submit) {
            require(secret != null && MessageDigest.isEqual(secret.digest(), Base64.getDecoder().decode(action.hash)))
        } else require(secret == null)
        val args = arrayOf(room.key(), operation.key())
        val existing = store { db ->
            val encoded = action.json().toString()
            db.beginTransaction()
            try {
                val found = db.rawQuery("SELECT op,deadline,action FROM intents WHERE room=?", arrayOf(args[0])).use {
                    if (it.moveToFirst()) {
                        check(it.getString(0) == args[1] && it.getLong(1) == deadline && it.getString(2) == encoded)
                        true
                    } else false
                }
                if (!found && !queryOnly) db.execSQL("INSERT INTO intents VALUES(?,?,?,?)",
                    arrayOf<Any>(args[0], args[1], deadline, encoded))
                db.setTransactionSuccessful()
                found
            } finally { db.endTransaction() }
        }
        suspend fun finish(result: InviteResult): InviteResult {
            if (result != InviteResult.Pending) store { it.delete("intents", "room=? AND op=?", args) }
            return result
        }
        val path = path(room)
        if (queryOnly || existing || deadline <= System.currentTimeMillis()) {
            val expired = deadline <= System.currentTimeMillis()
            val query = JSONObject().put("intent", intent).put("action", if (expired || close) "closeIfAbsent" else "query")
            val response = request("$path/operations/recover", query)
            valid(response.length() == 1)
            if (queryOnly || expired || !response.has("unresolved")) return finish(result(command, response))
        }
        val auth = secret?.let { JSONObject().put("rawValue", it.raw) }
        val admission = request("$path/admissions", JSONObject().put("intent", intent).put("secretAuthorization", auth))
        valid(admission.length() == 1)
        if (!admission.has("admitted")) return finish(result(command, admission))
        val grant = admission.getJSONObject("admitted").getJSONObject("_0")
        grant.id("id")
        verify(actor, grant, "intentFingerprint")
        val issued = grant.getLong("issuedAtMilliseconds")
        val expires = grant.getLong("expiresAtMilliseconds")
        val revision = grant.getLong("membershipRevision")
        valid(issued > 0 && expires > issued && expires - issued <= 120000 && expires <= deadline &&
            revision in 0 until Long.MAX_VALUE && (action.revision == null || revision == action.revision))
        if (expires <= System.currentTimeMillis()) return InviteResult.Pending
        val data = JSONObject().put("intent", intent).put("admission", grant)
        val submission = JSONObject().put("command", data).put("secretAuthorization", auth)
        finish(result(command, request("$path/submit", submission)))
    }

    private fun result(command: InviteCommand, response: JSONObject): InviteResult {
        valid(response.length() == 1)
        if (response.has("deferred") || response.has("unresolved")) return InviteResult.Pending
        if (response.has("currentUnavailable")) return InviteResult.Rejected(
            response.getJSONObject("currentUnavailable").getJSONObject("_0").keys().next())
        if (response.has("fingerprintConflict")) throw java.io.IOException("Invitation identity conflict")
        val receipt = response.getJSONObject(if (response.has("terminal")) "terminal" else "receipt").getJSONObject("_0")
        command.verify(owner.user, receipt, "fingerprint")
        val outcome = receipt.getJSONObject("outcome")
        valid(receipt.getLong("resolvedAtMilliseconds") > 0 && outcome.length() == 1)
        if (outcome.has("closed")) return InviteResult.Rejected("closed")
        if (outcome.has("rejected")) return InviteResult.Rejected(outcome.getJSONObject("rejected").getJSONObject("_0").keys().next())
        val value = outcome.getJSONObject(if (outcome.has("applied")) "applied" else "alreadySatisfied").getJSONObject("_0")
        valid(value.length() == 1)
        val id = when (val action = command.action) {
            is InviteAction.Create -> with(value.getJSONObject("inviteCreated")) {
                val created = getLong("createdAtMilliseconds")
                val expires = getLong("expiresAtMilliseconds")
                valid(created > 0 && expires > created && expires - created == action.lifetime * 1000 &&
                    getInt("maximumApprovedUses") == action.uses)
                id("inviteID")
            }
            is InviteAction.Revoke -> value.getJSONObject("inviteRevoked").id("inviteID").also { valid(it == action.invite) }
            is InviteAction.Submit -> with(value.getJSONObject("requestSubmitted")) {
                valid(id("inviteID") == action.invite)
                id("requestID")
            }
            is InviteAction.Cancel -> value.getJSONObject("requestCancelled").id("requestID").also { valid(it == action.request) }
            is InviteAction.Decide -> with(value.getJSONObject("requestDecided")) {
                valid(id("requestID") == action.request && getString("decision") == action.decision &&
                    if (action.approve) getLong("membershipRevision") == checkNotNull(action.revision) + 1 else isNull("membershipRevision"))
                action.request
            }
        }
        return InviteResult.Saved(id)
    }
}
