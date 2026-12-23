package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import com.composeim.network.RealtimeSession
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.GetGroupRolePolicyBaseline
import java.io.File
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(field: String) = UUID.fromString(getJSONObject(field).getString("rawValue"))
private fun ByteArray.proof() = JSONObject().put("version", 1).put("digest", Base64.getEncoder().encodeToString(this))
private fun JSONObject.matches(hash: ByteArray) = getInt("version") == 1 &&
    getString("digest") == Base64.getEncoder().encodeToString(hash)

enum class GroupPermission {
    SEND_MESSAGES, INVITE_MEMBERS, REMOVE_MEMBERS, CHANGE_MEMBER_ROLES, PIN_MESSAGES, MANAGE_ANNOUNCEMENTS,
    MODERATE_MESSAGES, MUTE_MEMBERS
}

data class GroupPolicy(val revision: Long, val membership: Long, val permissions: Map<MemberRole, Set<GroupPermission>>)

suspend fun RealtimeSession.groupPolicy(room: UUID): GroupPolicy {
    val request = GetGroupRolePolicyBaseline.newBuilder().setRoomId(room.wireBytes())
    val reply = request(Envelope.newBuilder().setGetGroupRolePolicyBaseline(request).build(),
        Envelope.BodyCase.GROUP_ROLE_POLICY_BASELINE).groupRolePolicyBaseline
    valid(reply.roomId.wireUuid() == room && reply.permissionRevision > 0 && reply.membershipRevision > 0 &&
        reply.policiesCount == 2 && reply.policiesList.map { it.roleValue }.toSet() == setOf(2, 3))
    val policies = reply.policiesList.associate { row ->
        val values = row.permissionsValueList
        valid(values.distinct().size == values.size && values.all { it in 1..8 })
        MemberRole.entries[row.roleValue - 1] to java.util.Collections.unmodifiableSet(values.map { GroupPermission.entries[it - 1] }.toSet())
    }
    return GroupPolicy(reply.permissionRevision, reply.membershipRevision, java.util.Collections.unmodifiableMap(policies))
}

sealed class GroupEdit(val kind: String, val tag: String, val expected: Long) {
    init { require(expected in 0 until Long.MAX_VALUE) }
    class Redact(val message: UUID, val messageRevision: Long, membership: Long) :
        GroupEdit("moderation", "redactMessage", membership) {
        init { require(messageRevision in 1 until Long.MAX_VALUE) }
        val reason = "ADMIN_ACTION"
    }
    class Pin(val message: UUID, val pinned: Boolean, head: Long) : GroupEdit("pinnedMessage", "pin", head)
    class Announcement(val body: String, revision: Long) : GroupEdit("groupAnnouncement", "announcement", revision) {
        companion object { const val MAX_UTF8_BYTES = 4096 }
        init { require((body.isEmpty() || body.isNotBlank()) && body.encodeToByteArray(throwOnInvalidSequence = true).size <= MAX_UTF8_BYTES) }
    }
    class Policy(val role: MemberRole, permissions: Set<GroupPermission>, revision: Long) :
        GroupEdit("groupPermission", "rolePermissions", revision) {
        init { require(role != MemberRole.OWNER && revision > 0) }
        val values = java.util.Collections.unmodifiableList(permissions.map { it.name.lowercase() }.sorted())
    }
    class Role(val target: UUID, val role: MemberRole, revision: Long) : GroupEdit("groupRole", "memberRole", revision) {
        init { require(role != MemberRole.OWNER) }
    }
    class Membership(val target: UUID, revision: Long, val add: Boolean) :
        GroupEdit("membership", "membership", revision) {
        val action = if (add) "add" else "remove"
    }
    class Moderate(val target: UUID, revision: Long, val until: Long? = null) :
        GroupEdit(if (until == null) "moderatedMemberRemoval" else "memberMute",
            if (until == null) "remove" else "mute", revision) {
        init { require(until == null || until > 0) }
        val reason = "ADMIN_ACTION"
    }
    class Transfer(val target: UUID, revision: Long) : GroupEdit("groupOwnership", "transferOwnership", revision) {
        init { require(revision > 0) }
    }
    class Dissolve(revision: Long) : GroupEdit("groupDissolution", "dissolve", revision) {
        init { require(revision > 0) }
    }
}

class GroupCommand(val room: UUID, val edit: GroupEdit, val operation: UUID = UUID.randomUUID(),
                   val deadline: Long = System.currentTimeMillis() + 115_000) {
    init { require(deadline > 0) }
    internal fun payload(): JSONObject = with(edit) {
        val body = JSONObject()
        when (this) {
            is GroupEdit.Redact -> body.put("messageID", message.json()).put("expectedMessageRevision", messageRevision)
                .put("expectedMembershipRevision", expected)
            is GroupEdit.Pin -> body.put("messageID", message.json()).put("isPinned", pinned).put("expectedRoomSequence", expected)
            is GroupEdit.Announcement -> body.put("body", this.body).put("expectedRevision", expected)
            is GroupEdit.Policy -> body.put("role", role.name.lowercase()).put("permissions", JSONArray(values)).put("expectedRevision", expected)
            is GroupEdit.Role -> body.put("targetUserID", target.json()).put("role", role.name.lowercase()).put("expectedMembershipRevision", expected)
            is GroupEdit.Membership -> body.put("targetUserID", target.json()).put("expectedMembershipRevision", expected)
                .put("add", add)
            is GroupEdit.Moderate -> body.put("targetUserID", target.json()).put("expectedMembershipRevision", expected)
                .put("untilMilliseconds", until)
            is GroupEdit.Transfer -> body.put("targetUserID", target.json()).put("expectedMembershipRevision", expected)
            is GroupEdit.Dissolve -> body.put("expectedMembershipRevision", expected)
        }
        JSONObject().put(tag, body)
    }

    internal fun identity(actor: UUID): JSONObject {
        val scope = JSONObject().put("_0", room.json())
        val name = if (edit is GroupEdit.Pin) {
            scope.put("_1", edit.message.json())
            "message"
        } else "room"
        return JSONObject().put("accountID", actor.json()).put("scope", JSONObject().put(name, scope))
            .put("operation", JSONObject().put(edit.kind, JSONObject().put("_0", operation.json())))
    }

    internal fun digest(actor: UUID): ByteArray {
        val scope = if (edit is GroupEdit.Pin) "message/${room.key()}/${edit.message.key()}" else "room/${room.key()}"
        val fields = mutableMapOf<String, Any>("identity" to "${actor.key()}/$scope/${edit.kind}/${operation.key()}",
            "confirmedUntil" to deadline, "observedRevision" to edit.expected)
        when (edit) {
            is GroupEdit.Redact -> {
                fields.remove("observedRevision")
                fields["message"] = edit.message.key()
                fields["action"] = edit.tag
                fields["reason"] = edit.reason
                fields["messageRevision"] = edit.messageRevision
                fields["membershipRevision"] = edit.expected
            }
            is GroupEdit.Pin -> { fields["message"] = edit.message.key(); fields["isPinned"] = edit.pinned }
            is GroupEdit.Announcement -> fields["body"] = edit.body
            is GroupEdit.Policy -> { fields["role"] = edit.role.name.lowercase(); fields["permissions"] = edit.values }
            is GroupEdit.Role -> { fields["target"] = edit.target.key(); fields["role"] = edit.role.name.lowercase() }
            is GroupEdit.Membership -> {
                fields.remove("observedRevision")
                fields["expectedMembershipRevision"] = edit.expected
                fields["target"] = edit.target.key()
                fields["action"] = edit.action
            }
            is GroupEdit.Moderate -> {
                fields.remove("observedRevision")
                fields["expectedMembershipRevision"] = edit.expected
                fields["target"] = edit.target.key()
                fields["action"] = edit.tag
                fields["muteUntil"] = edit.until ?: 0L
                fields["reason"] = edit.reason
            }
            is GroupEdit.Transfer -> fields["target"] = edit.target.key()
            is GroupEdit.Dissolve -> Unit
        }
        return operationDigest(edit.kind, fields)
    }

    internal fun verifyIdentity(actor: UUID, identity: JSONObject) {
        val scope = identity.getJSONObject("scope")
        val value = scope.getJSONObject(if (edit is GroupEdit.Pin) "message" else "room")
        val op = identity.getJSONObject("operation")
        valid(identity.id("accountID") == actor && scope.length() == 1 && value.id("_0") == room &&
            (edit !is GroupEdit.Pin || value.id("_1") == edit.message) && op.length() == 1 && op.getJSONObject(edit.kind).id("_0") == operation)
    }

    internal fun commandDigest(actor: UUID, grant: JSONObject): ByteArray {
        verifyIdentity(actor, grant.getJSONObject("identity"))
        val proof = digest(actor)
        val issued = grant.getLong("issuedAtMilliseconds")
        val expires = grant.getLong("expiresAtMilliseconds")
        val joined = if (grant.isNull("targetJoinedRevision")) null else grant.getLong("targetJoinedRevision")
        val requiresJoined = edit is GroupEdit.Role || edit is GroupEdit.Transfer || edit is GroupEdit.Moderate ||
            (edit is GroupEdit.Membership && !edit.add)
        valid(grant.getJSONObject("intentFingerprint").matches(proof) && issued > 0 && expires <= deadline &&
            expires - issued in 1..120000L && if (requiresJoined)
                joined != null && joined in 0..edit.expected else joined == null)
        if (edit is GroupEdit.Redact) {
            grant.id("id")
            valid(grant.getLong("actorJoinedRevision") in 0..edit.expected)
            return proof
        }
        if (edit is GroupEdit.Membership) {
            valid(grant.getLong("membershipRevision") == edit.expected && grant.getString("action") == edit.action)
            return operationDigest(edit.kind, mapOf("intent" to proof, "admissionID" to grant.id("id").key(),
                "issuedAt" to issued, "expiresAt" to expires, "joined" to joined, "membershipRevision" to edit.expected,
                "action" to edit.action))
        }
        if (edit is GroupEdit.Moderate) {
            valid(grant.getLong("membershipRevision") == edit.expected)
            return operationDigest(edit.kind, mapOf("intent" to proof, "admissionID" to grant.id("id").key(),
                "issuedAt" to issued, "expiresAt" to expires, "targetJoinedRevision" to joined, "membershipRevision" to edit.expected))
        }
        return operationDigest(edit.kind, mapOf("intent" to proof, "admission" to grant.id("id").key(),
            "issued" to issued, "expires" to expires, "targetJoinedRevision" to joined))
    }
}

sealed interface GroupResult {
    data object Pending : GroupResult
    data class Rejected(val reason: String) : GroupResult
    data class Saved(val changed: Boolean, val sequence: Long, val revision: Long) : GroupResult
}

private fun JSONObject.strings(field: String): List<String> = getJSONArray(field).let { values ->
    List(values.length()) { values.getString(it) }
}

private fun JSONObject.edit(): GroupEdit {
    valid(length() == 1)
    val name = keys().next()
    val body = getJSONObject(name)
    fun role() = MemberRole.valueOf(body.getString("role").uppercase())
    fun revision() = body.getLong("expectedMembershipRevision")
    return when (name) {
        "redactMessage" -> GroupEdit.Redact(body.id("messageID"), body.getLong("expectedMessageRevision"), revision())
        "pin" -> GroupEdit.Pin(body.id("messageID"), body.getBoolean("isPinned"), body.getLong("expectedRoomSequence"))
        "announcement" -> GroupEdit.Announcement(body.getString("body"), body.getLong("expectedRevision"))
        "memberRole" -> GroupEdit.Role(body.id("targetUserID"), role(), revision())
        "rolePermissions" -> GroupEdit.Policy(role(), body.strings("permissions").map { GroupPermission.valueOf(it.uppercase()) }.toSet(),
            body.getLong("expectedRevision"))
        "membership" -> GroupEdit.Membership(body.id("targetUserID"), revision(), body.getBoolean("add"))
        "mute" -> GroupEdit.Moderate(body.id("targetUserID"), revision(), body.getLong("untilMilliseconds"))
        "remove" -> GroupEdit.Moderate(body.id("targetUserID"), revision())
        "transferOwnership" -> GroupEdit.Transfer(body.id("targetUserID"), revision())
        "dissolve" -> GroupEdit.Dissolve(revision())
        else -> error("Unknown group intent")
    }
}

class GroupAdmin internal constructor(private val owner: Identity, directory: File,
    private val request: suspend (String, JSONObject?) -> JSONObject) {
    private val file = File(directory, "group-admin-${owner.user}-${owner.device}.sqlite")
    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("CREATE TABLE IF NOT EXISTS edits(room TEXT PRIMARY KEY,op TEXT UNIQUE,deadline INTEGER,action TEXT,grantBody TEXT)")
            block(db)
        }
    }

    suspend fun pending() = store { db ->
        db.rawQuery("SELECT room,op,deadline,action FROM edits", null).use {
            buildList {
                while (it.moveToNext()) add(GroupCommand(UUID.fromString(it.getString(0)), JSONObject(it.getString(3)).edit(),
                    UUID.fromString(it.getString(1)), it.getLong(2)))
            }
        }
    }

    suspend fun redaction(room: UUID, message: UUID, revision: Long): GroupCommand {
        val baseline = request("/api/rooms/${room.key()}/messages/${message.key()}/moderation-baseline", null)
        valid(baseline.id("roomID") == room && baseline.id("messageID") == message)
        check(baseline.getLong("messageRevision") == revision && !baseline.getBoolean("isRedacted"))
        return GroupCommand(room, GroupEdit.Redact(message, revision, baseline.getLong("membershipRevision")))
    }

    suspend fun pinChange(room: UUID, message: UUID): GroupCommand {
        val baseline = request("/api/rooms/${room.key()}/messages/${message.key()}/pin-baseline", null)
        valid(baseline.id("roomID") == room && baseline.id("messageID") == message)
        return GroupCommand(room, GroupEdit.Pin(message, !baseline.getBoolean("isPinned"), baseline.getLong("roomSequence")))
    }

    suspend fun apply(command: GroupCommand) = perform(command, queryOnly = false)

    /** Resolve a previous receipt even when a successful leave or dissolution hid the room.
     * This path never acquires a grant or submits an edit. */
    suspend fun reconcile(command: GroupCommand) = perform(command, queryOnly = true)

    private suspend fun perform(command: GroupCommand, queryOnly: Boolean): GroupResult = with(command) {
        val actor = owner.user
        require((edit !is GroupEdit.Transfer || edit.target != actor) && (edit !is GroupEdit.Role || edit.target != actor))
        val base = "/api/rooms/${room.key()}"
        val path = when (edit) {
            is GroupEdit.Redact -> "$base/message-moderation-operations"
            is GroupEdit.Membership -> "$base/membership"
            is GroupEdit.Moderate -> "$base/member-administration"
            else -> "$base/group-capability-operations"
        }
        val intent = if (edit is GroupEdit.Redact) {
            JSONObject().put("roomID", room.json()).put("actorUserID", actor.json()).put("operationID", operation.json())
                .put("messageID", edit.message.json()).put("reasonCode", JSONObject().put("rawValue", edit.reason))
                .put("expectedMessageRevision", edit.messageRevision).put("expectedMembershipRevision", edit.expected)
                .put("confirmedUntilMilliseconds", deadline)
        } else if (edit is GroupEdit.Membership) {
            require(edit.add == (edit.target != actor))
            JSONObject().put("roomID", room.json()).put("actorUserID", actor.json()).put("operationID", operation.json())
                .put("targetUserID", edit.target.json()).put("action", edit.action)
                .put("expectedMembershipRevision", edit.expected).put("confirmedUntilMilliseconds", deadline)
        } else if (edit is GroupEdit.Moderate) {
            require(edit.target != actor)
            val action = JSONObject().put(edit.tag, JSONObject().put("untilMilliseconds", edit.until))
            JSONObject().put("roomID", room.json()).put("actorUserID", actor.json()).put("operationID", operation.json())
                .put("targetUserID", edit.target.json()).put("action", action)
                .put("reasonCode", JSONObject().put("rawValue", edit.reason))
                .put("expectedMembershipRevision", edit.expected).put("confirmedUntilMilliseconds", deadline)
        } else JSONObject().put("identity", identity(actor)).put("action", payload()).put("confirmedUntilMilliseconds", deadline)
        val args = arrayOf(room.key(), operation.key())
        val existing = store { db ->
            if (!queryOnly) db.execSQL("INSERT OR IGNORE INTO edits(room,op,deadline,action) VALUES(?,?,?,?)",
                arrayOf<Any>(args[0], args[1], deadline, payload().toString()))
            db.rawQuery("SELECT action,deadline,grantBody FROM edits WHERE room=? AND op=?", args).use {
                check(it.moveToFirst() && it.getString(0) == payload().toString() && it.getLong(1) == deadline)
                it.getString(2)?.let(::JSONObject)
            }
        }
        suspend fun finish(result: GroupResult): GroupResult {
            if (result != GroupResult.Pending) store { it.delete("edits", "room=? AND op=?", args) }
            return result
        }
        val admission = existing ?: run {
            if (System.currentTimeMillis() >= deadline) return finish(GroupResult.Rejected("confirmationExpired"))
            if (queryOnly) return GroupResult.Pending
            val response = request("$path/admissions", intent)
            valid(response.length() == 1)
            if (response.has("currentUnavailable")) {
                val reason = response.getJSONObject("currentUnavailable").getJSONObject("_0")
                val current = reason.optJSONObject("current")?.getJSONObject("_0") ?: reason
                return finish(GroupResult.Rejected(current.keys().next()))
            }
            if (response.has("fingerprintConflict")) throw java.io.IOException("Group operation conflict")
            if (edit is GroupEdit.Redact && response.has("terminal")) return finish(result(command, digest(actor), response))
            val granted = response.getJSONObject("admitted").getJSONObject("_0")
            commandDigest(actor, granted)
            store { db -> db.execSQL("UPDATE edits SET grantBody=? WHERE room=? AND op=?", arrayOf(granted.toString(), args[0], args[1])) }
            granted
        }
        val hash = commandDigest(actor, admission)
        val expired = System.currentTimeMillis() >= admission.getLong("expiresAtMilliseconds")
        if (existing != null || expired) {
            val query = if (edit is GroupEdit.Redact) JSONObject().put("intent", intent)
                else JSONObject().put("identity", identity(actor)).put("fingerprint", hash.proof())
            query.put("action", if (expired) "closeIfAbsent" else "query")
            val recovered = request("$path/operations/recover", query)
            if (queryOnly || !recovered.has("unresolved") || expired) return finish(result(command, hash, recovered))
        }
        val data = JSONObject().put("intent", intent).put("admission", admission)
        finish(result(command, hash, request("$path/submit", data)))
    }

    private fun result(command: GroupCommand, hash: ByteArray, response: JSONObject): GroupResult {
        valid(response.length() == 1)
        if (response.has("deferred") || response.has("unresolved")) return GroupResult.Pending
        if (response.has("fingerprintConflict")) throw java.io.IOException("Group operation conflict")
        val receipt = response.getJSONObject(if (response.has("terminal")) "terminal" else "receipt").getJSONObject("_0")
        command.verifyIdentity(owner.user, receipt.getJSONObject("identity"))
        valid(receipt.getJSONObject("fingerprint").matches(hash) && receipt.getLong("resolvedAtMilliseconds") > 0)
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1)
        if (outcome.has("closed")) return GroupResult.Rejected("closed")
        if (outcome.has("rejected")) return GroupResult.Rejected(outcome.getJSONObject("rejected").getJSONObject("_0").keys().next())
        val changed = outcome.has("applied")
        val edit = command.edit
        if (edit is GroupEdit.Redact) {
            val applied = outcome.has("redacted")
            val value = outcome.getJSONObject(if (applied) "redacted" else "alreadySatisfied")
            val revision = value.getLong("messageRevision")
            valid(value.id("messageID") == edit.message && revision == edit.messageRevision + if (applied) 1 else 0)
            val sequence = if (applied) {
                value.id("eventID")
                value.getLong("roomSequence").also { valid(it > 0) }
            } else 0L
            return GroupResult.Saved(applied, sequence, revision)
        }
        if (edit is GroupEdit.Membership) {
            val applied = outcome.getJSONObject("changed").getJSONObject("_0")
            val sequence = applied.getLong("roomSequence")
            valid(sequence > 0 && applied.getLong("membershipRevision") == edit.expected + 1)
            applied.id("eventID")
            return GroupResult.Saved(true, sequence, edit.expected + 1)
        }
        if (edit is GroupEdit.Moderate && !changed) {
            val prior = outcome.getJSONObject("alreadySatisfied")
            valid(edit.until != null && prior.getLong("muteUntilMilliseconds") >= edit.until &&
                prior.getLong("membershipRevision") == edit.expected)
            return GroupResult.Saved(false, 0, edit.expected)
        }
        val value = outcome.getJSONObject(if (changed) "applied" else "alreadySatisfied").getJSONObject("_0")
        valid(value.length() == 1)
        val tag = when (edit) {
            is GroupEdit.Moderate -> if (edit.until == null) "removed" else "muted"
            is GroupEdit.Pin -> "pinned"
            is GroupEdit.Transfer -> "ownershipTransferred"
            is GroupEdit.Dissolve -> "dissolved"
            else -> edit.tag
        }
        val body = value.getJSONObject(tag)
        val sequence = body.getLong("roomSequence")
        val revision = edit.expected + if (changed && !(edit is GroupEdit.Moderate && edit.until != null)) 1 else 0
        valid(sequence >= 0 && (!changed || sequence > 0))
        when (edit) {
            is GroupEdit.Redact, is GroupEdit.Membership -> error("Unexpected group operation outcome")
            is GroupEdit.Pin -> valid(body.id("messageID") == edit.message && body.getBoolean("isPinned") == edit.pinned && sequence == revision)
            is GroupEdit.Announcement -> valid(body.getString("body") == edit.body && body.getLong("revision") == revision && sequence > 0)
            is GroupEdit.Policy -> valid(body.getString("role") == edit.role.name.lowercase() && body.strings("permissions").sorted() == edit.values &&
                body.getLong("revision") == revision && sequence > 0)
            is GroupEdit.Role -> valid(body.id("targetUserID") == edit.target && body.getString("role") == edit.role.name.lowercase() &&
                body.getLong("membershipRevision") == revision)
            is GroupEdit.Moderate -> {
                valid(body.getLong("membershipRevision") == revision &&
                    (edit.until == null || body.getLong("untilMilliseconds") == edit.until))
                body.id("eventID")
            }
            is GroupEdit.Transfer -> valid(changed && body.id("previousOwnerUserID") == owner.user &&
                body.id("ownerUserID") == edit.target && body.getLong("membershipRevision") == revision)
            is GroupEdit.Dissolve -> valid(changed && body.getLong("membershipRevision") == revision)
        }
        return GroupResult.Saved(changed, sequence, revision)
    }
}
