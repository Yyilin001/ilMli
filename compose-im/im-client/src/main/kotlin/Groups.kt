package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.ListRoomMembers
import java.io.IOException
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.delay
import org.json.JSONArray
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun ByteArray.proof() = JSONObject().put("version", 1).put("digest", Base64.getEncoder().encodeToString(this))
private fun JSONObject.id(key: String): UUID {
    val value = getJSONObject(key).getString("rawValue")
    val uuid = UUID.fromString(value)
    valid(uuid.toString().equals(value, ignoreCase = true))
    return uuid
}
private fun JSONObject.integer(key: String): Long {
    val value = get(key)
    valid(value is Int || value is Long)
    return (value as Number).toLong()
}
private fun JSONObject.count(key: String): Int {
    val value = integer(key)
    valid(value in 0..Int.MAX_VALUE.toLong())
    return value.toInt()
}
private fun JSONObject.matches(bytes: ByteArray) =
    integer("version") == 1L && getString("digest") == Base64.getEncoder().encodeToString(bytes)

class GroupCreation(
    val actor: UUID, title: String, members: Collection<UUID>,
    val operation: UUID = UUID.randomUUID(), val deadline: Long = System.currentTimeMillis() + 115_000,
) {
    val title = title.trim()
    val members: List<UUID> = java.util.Collections.unmodifiableList(members.sortedBy { it.toString() })
    val capacity = if (members.size < 500) "standard" else "large"

    init {
        require(deadline > 0 && this.title.encodeToByteArray(throwOnInvalidSequence = true).size in 1..120)
        require(this.title.none { it.isISOControl() } && members.size < 100_000)
        require(members.toSet().size == members.size && actor !in members)
    }

    private val audience = this.members.map(UUID::toString)
    private fun prefix(count: Int) = operationDigest("groupRoom",
        mapOf("schema" to "audience-prefix-v1", "members" to audience.take(count)))
    private val digest = prefix(audience.size)
    private val fingerprint = operationDigest("groupRoom", mapOf(
        "identity" to "${actor.key()}/account/${actor.key()}/groupRoom/${operation.key()}",
        "title" to this.title, "capacity" to capacity, "memberCount" to members.size.toLong(),
        "audience" to digest, "deadline" to deadline))

    internal fun intent(): JSONObject {
        val scope = JSONObject().put("account", JSONObject().put("_0", actor.json()))
        val op = JSONObject().put("groupRoom", JSONObject().put("_0", operation.json()))
        val id = JSONObject().put("accountID", actor.json()).put("scope", scope).put("operation", op)
        return JSONObject().put("identity", id).put("title", title).put("capacityClass", capacity)
            .put("initialMemberCount", members.size).put("audienceDigest", digest.proof())
            .put("firstSubmissionDeadlineMilliseconds", deadline)
    }

    internal fun append(offset: Int): JSONObject {
        require(offset in members.indices && offset % 512 == 0)
        val end = minOf(offset + 512, members.size)
        val page = operationDigest("groupRoom", mapOf("intent" to fingerprint, "offset" to offset.toLong(),
            "members" to audience.subList(offset, end)))
        return JSONObject().put("intent", intent()).put("offset", offset)
            .put("memberUserIDs", JSONArray(members.subList(offset, end).map { it.json() }))
            .put("pageFingerprint", page.proof())
    }

    internal fun validate(proof: JSONObject) {
        val identity = proof.getJSONObject("identity")
        valid(identity.getJSONObject("scope").length() == 1 && identity.getJSONObject("operation").length() == 1 &&
            identity.id("accountID") == actor && identity.getJSONObject("scope").getJSONObject("account").id("_0") == actor &&
            identity.getJSONObject("operation").getJSONObject("groupRoom").id("_0") == operation &&
            proof.getJSONObject("fingerprint").matches(fingerprint))
    }

    internal fun accepted(progress: JSONObject): Int {
        validate(progress)
        val count = progress.count("acceptedMemberCount")
        val copied = progress.count("copiedMemberCount")
        valid(count in 0..members.size && (count == members.size || count % 512 == 0) &&
            copied in 0..members.size + 1 && (copied == members.size + 1 || copied % 512 == 0) &&
            progress.getJSONObject("acceptedPrefixDigest").matches(prefix(count)))
        when (progress.getString("phase")) {
            "staging" -> valid(copied == 0)
            "finalizing" -> valid(count == members.size)
            else -> throw InvalidFrame("Invalid group creation phase")
        }
        return count
    }
}

enum class MemberRole { OWNER, ADMIN, MEMBER }
data class GroupRoster(val room: UUID, val revision: Long, val actorRole: MemberRole, val roles: Map<UUID, MemberRole>)
class GroupCreationRejected(val reason: String) : Exception("Group creation rejected ($reason)")

internal data class CreationProgress(val room: UUID, val accepted: Int, val copied: Int, val finalizing: Boolean)

class Groups internal constructor(
    private val id: Identity, private val request: suspend (String, JSONObject) -> JSONObject,
) {
    suspend fun create(group: GroupCreation, recover: Boolean = false): UUID =
        drive(group, recover, cancelled = { false })

    internal suspend fun drive(group: GroupCreation, recover: Boolean, cancelled: suspend () -> Boolean,
        initial: CreationProgress? = null, checkpoint: suspend (CreationProgress) -> Unit = {}): UUID {
        require(group.actor == id.user)
        var action = if (recover) "operations/recover" else "begin"
        var previous = initial
        var offset = previous?.accepted ?: 0
        var stalls = 0
        while (stalls < 12) {
            val closing = cancelled() || System.currentTimeMillis() >= group.deadline
            if (closing) action = "operations/recover"
            val body = when (action) {
                "append" -> group.append(offset)
                "operations/recover" -> JSONObject().put("intent", group.intent()).put("action", if (closing) "closeIfAbsent" else "query")
                else -> group.intent()
            }
            val result = request("/api/group-creation-operations/$action", body)
            valid(result.length() == 1)
            when {
                result.has("progress") -> {
                    val progress = result.getJSONObject("progress").getJSONObject("_0")
                    val next = group.accepted(progress)
                    val proposed = progress.id("roomID")
                    val current = CreationProgress(proposed, next, progress.count("copiedMemberCount"),
                        progress.getString("phase") == "finalizing")
                    previous?.let { prior ->
                        valid(current.room == prior.room && next >= prior.accepted && current.copied >= prior.copied &&
                            (!prior.finalizing || current.finalizing))
                    }
                    if (previous == current) {
                        stalls++
                        delay(1000)
                    } else {
                        checkpoint(current)
                        previous = current
                        stalls = 0
                    }
                    offset = next
                    action = when {
                        current.finalizing -> "operations/recover"
                        offset == group.members.size -> "finalize"
                        else -> "append"
                    }
                }
                result.has("receipt") -> {
                    val receipt = result.getJSONObject("receipt").getJSONObject("_0")
                    group.validate(receipt)
                    valid(receipt.integer("resolvedAtMilliseconds") > 0)
                    val outcome = receipt.getJSONObject("outcome")
                    valid(outcome.length() == 1)
                    if (outcome.has("rejected")) {
                        val reason = outcome.getJSONObject("rejected").getString("_0")
                        valid(reason in setOf("submissionExpired", "invalidAudience", "creationDenied"))
                        throw GroupCreationRejected(reason)
                    }
                    if (outcome.has("closed")) {
                        valid(outcome.getJSONObject("closed").length() == 0)
                        throw GroupCreationRejected("closed")
                    }
                    val created = outcome.getJSONObject("created")
                    val confirmed = created.id("roomID")
                    valid((previous == null || confirmed == previous.room) && created.getString("title") == group.title &&
                        created.getString("capacityClass") == group.capacity &&
                        created.count("memberCount") == group.members.size + 1)
                    return confirmed
                }
                result.has("fingerprintConflict") -> throw GroupCreationRejected("fingerprintConflict")
                result.has("unresolved") && action == "operations/recover" && !closing -> {
                    valid(previous == null && result.getJSONObject("unresolved").length() == 0)
                    action = "begin"
                }
                else -> throw IOException("Group creation pending")
            }
        }
        throw IOException("Group creation did not progress")
    }

    suspend fun members(session: RealtimeSession, room: UUID, pageSize: Int = 100): GroupRoster {
        require(pageSize in 1..100 && id == Identity(session.info.user, session.info.device))
        val roles = linkedMapOf<UUID, MemberRole>()
        val seen = hashSetOf<String>()
        var cursor = ""
        var revision: Long? = null
        var actor: MemberRole? = null
        fun role(value: Int) = MemberRole.entries.getOrNull(value - 1) ?: throw InvalidFrame("Invalid room role")
        do {
            valid(seen.add(cursor))
            val list = ListRoomMembers.newBuilder().setRoomId(room.wireBytes()).setPageSize(pageSize).setCursor(cursor)
            val page = session.request(Envelope.newBuilder().setListRoomMembers(list).build(),
                Envelope.BodyCase.ROOM_MEMBERS_PAGE).roomMembersPage
            valid(page.roomId.wireUuid() == room && page.membersCount <= pageSize && page.membershipRevision >= 0 &&
                page.nextCursor.encodeToByteArray().size <= 512)
            if (revision != null && (revision != page.membershipRevision || actor != role(page.actorRoleValue)))
                throw IOException("Membership changed during pagination")
            revision = page.membershipRevision
            actor = role(page.actorRoleValue)
            for (record in page.membersList) valid(roles.put(record.userId.wireUuid(), role(record.roleValue)) == null)
            cursor = page.nextCursor
        } while (cursor.isNotEmpty())
        return GroupRoster(room, checkNotNull(revision), checkNotNull(actor), roles.toMap())
    }
}
