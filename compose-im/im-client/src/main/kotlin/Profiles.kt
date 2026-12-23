package com.composeim.client

import android.os.SystemClock
import com.composeim.protocol.InvalidFrame
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.Base64
import java.text.Normalizer

enum class RelationshipStatus { INCOMING, OUTGOING, ACCEPTED }
data class Relationship(val target: UUID, val status: RelationshipStatus, val updatedAtMillis: Long)
data class Profile(
    val user: UUID, val revision: Long, val visibilityRevision: Long, val state: String,
    val handle: String?, val displayName: String?, val avatar: UUID?,
)
sealed interface ProfileResult {
    class Visible internal constructor(private val value: Profile, private val remark: String?,
        internal val deadline: Long, internal val viewer: Identity, internal val access: String? = null,
        internal val aliasRevision: Long = 0, internal val memberRevision: Long = 0,
        private val avatarSource: ImportSource.Avatar? = null) : ProfileResult {
        val avatarImportSource get() = avatarSource?.takeIf { profile?.avatar == it.media }
        val remainingMillis get() = (deadline - SystemClock.elapsedRealtime()).coerceAtLeast(0)
        val profile get() = value.takeIf { SystemClock.elapsedRealtime() < deadline }
        val name get() = profile?.let { remark ?: it.displayName }
    }
    data object Unavailable : ProfileResult
    data object Retry : ProfileResult
}

private fun JSONObject.identifier(name: String) = UUID.fromString(getJSONObject(name).getString("rawValue"))

private fun JSONObject.profile(expected: UUID): Profile {
    valid(identifier("userID") == expected)
    val revision = getLong("revision")
    val visibility = getLong("visibilityRevision")
    val state = getString("state")
    valid(revision > 0 && visibility > 0 && state in setOf("active", "hidden", "deleted", "suspended"))
    val identity = optJSONObject("publicIdentity")
    val avatar = optJSONObject("avatar")?.identifier("mediaID")
    if (state == "active") {
        valid(identity != null && identity.identifier("userID") == expected &&
            identity.getString("displayName").encodeToByteArray().size in 1..80)
    } else valid(identity == null && avatar == null)
    return Profile(expected, revision, visibility, state, identity?.getJSONObject("handle")?.getString("rawValue"),
        identity?.getString("displayName"), avatar)
}

sealed interface AvatarChange {
    data object Keep : AvatarChange
    data object Remove : AvatarChange
    data class Set(val media: UUID) : AvatarChange
}

class ProfileChange(
    val user: UUID, val revision: Long, displayName: String? = null, val avatar: AvatarChange = AvatarChange.Keep,
    val operation: UUID = UUID.randomUUID(), val deadline: Long = System.currentTimeMillis() + 300_000,
) {
    val name = displayName?.let { Normalizer.normalize(it.trim(), Normalizer.Form.NFC) }
    init {
        require(revision > 0 && deadline > 0 && (name != null || avatar != AvatarChange.Keep))
        require(name == null || name.encodeToByteArray(throwOnInvalidSequence = true).size in 1..80)
    }

    private val action = when (avatar) {
        AvatarChange.Keep -> "unchanged"
        AvatarChange.Remove -> "remove"
        is AvatarChange.Set -> "set"
    }

    internal fun digest(): String {
        val fields = mutableMapOf<String, Any?>("actor" to user.toString().uppercase(),
            "operation" to operation.toString().uppercase(), "expectedRevision" to revision,
            "firstSubmissionDeadline" to deadline, "displayName" to name, "avatarAction" to action)
        if (avatar is AvatarChange.Set) fields["avatar"] = avatar.media.toString().uppercase()
        return Base64.getEncoder().encodeToString(operationDigest("profileUpdate", fields))
    }

    internal fun body(): JSONObject {
        val value = JSONObject()
        if (avatar is AvatarChange.Set) value.put("_0", JSONObject().put("mediaID",
            JSONObject().put("rawValue", avatar.media.toString().uppercase())))
        val patch = JSONObject().put("avatar", JSONObject().put(action, value))
            .put("displayName", if (name == null) JSONObject().put("unchanged", JSONObject())
                else JSONObject().put("set", JSONObject().put("_0", name)))
        return JSONObject().put("operation_id", operation.toString().uppercase()).put("expected_revision", revision)
            .put("patch", patch).put("first_submission_deadline_ms", deadline)
    }
}

sealed interface ProfileOutcome {
    data class Updated(val revision: Long, val snapshot: Profile?) : ProfileOutcome
    data class Rejected(val reason: String) : ProfileOutcome
    data object Unresolved : ProfileOutcome
}

data class PublicUser(val id: UUID, val handle: String, val displayName: String)
class PublicLookup internal constructor(private val user: PublicUser, private val expires: Long) {
    val remainingMillis get() = (expires - SystemClock.elapsedRealtime()).coerceAtLeast(0)
    val current get() = user.takeIf { remainingMillis > 0 }
}

class Profiles internal constructor(
    private val account: Identity, private val request: suspend (String, JSONObject?) -> JSONObject,
) {
    companion object {
        const val BATCH_SIZE = 100
        // IMCore counts each direct target as a separate authority context.
        const val DIRECT_BATCH_SIZE = 8
    }

    suspend fun resolve(input: String): PublicLookup {
        val handle = input.removePrefix("@").lowercase()
        require(handle.matches(Regex("[a-z0-9_]{3,32}")))
        val started = SystemClock.elapsedRealtime()
        val result = request("/api/public-identities/resolve?handle=$handle", null)
        val observed = result.getLong("observedAtUnixMilliseconds")
        val now = result.getLong("serverNowUnixMilliseconds")
        val until = result.getLong("validUntilUnixMilliseconds")
        val identity = result.getJSONObject("identity")
        val name = identity.getString("displayName")
        valid(observed > 0 && now >= observed && until > now && until - observed <= 60_000 &&
            result.identifier("actorUserID") == account.user && result.identifier("deviceID") == account.device &&
            identity.getJSONObject("handle").getString("rawValue") == handle && name.encodeToByteArray().size in 1..80)
        return PublicLookup(PublicUser(identity.identifier("userID"), handle, name), started + (until - now))
    }

    suspend fun own() = request("/api/profile/me", null).profile(account.user)

    suspend fun update(change: ProfileChange): ProfileOutcome {
        require(change.user == account.user)
        val result = request("/api/profile/me", change.body())
        return outcome(change, result.getJSONObject("receipt"), result.optJSONObject("currentSnapshot"))
    }

    suspend fun recover(change: ProfileChange): ProfileOutcome {
        require(change.user == account.user)
        val query = JSONObject().put("operation_id", change.operation.toString().uppercase()).put("action", "query")
            .put("fingerprint", JSONObject().put("version", 1).put("digest", change.digest()))
        val result = request("/api/profile/me/operations/recover", query)
        valid(result.length() == 1)
        if (result.has("unresolved")) return ProfileOutcome.Unresolved
        if (result.has("fingerprintConflict")) return ProfileOutcome.Rejected("fingerprintConflict")
        val proof = result.getJSONObject("receipt")
        return outcome(change, proof.getJSONObject("_0"), proof.optJSONObject("currentSnapshot"))
    }

    private fun outcome(change: ProfileChange, receipt: JSONObject, snapshot: JSONObject?): ProfileOutcome {
        val fingerprint = receipt.getJSONObject("fingerprint")
        valid(receipt.identifier("actorUserID") == account.user && receipt.identifier("operationID") == change.operation &&
            fingerprint.getInt("version") == 1 && fingerprint.getString("digest") == change.digest() &&
            receipt.getLong("resolvedAtMilliseconds") > 0)
        val current = snapshot?.profile(account.user)
        val status = receipt.getJSONObject("outcome")
        valid(status.length() == 1)
        if (status.has("closed")) return ProfileOutcome.Rejected("closed")
        if (status.has("rejected")) {
            val reason = status.getJSONObject("rejected").getJSONObject("_0")
            valid(reason.length() == 1)
            return ProfileOutcome.Rejected(reason.keys().next())
        }
        val revision = status.getJSONObject("committed").getLong("revision")
        valid(revision > change.revision && (current == null || current.revision >= revision))
        return ProfileOutcome.Updated(revision, current)
    }

    suspend fun contacts(targets: Collection<UUID>) = lookup(targets, "relationship")

    suspend fun members(room: UUID, targets: Collection<UUID>) = lookup(targets, "room", room)

    /** A direct lookup is keyed by user, but the returned lease must authorize the expected room. */
    suspend fun directConversations(roomsByUser: Map<UUID, UUID>): Map<UUID, ProfileResult> {
        val rooms = roomsByUser.toMap()
        return lookup(rooms.keys, "directConversation", directRooms = rooms)
    }

    private suspend fun lookup(targets: Collection<UUID>, scope: String, room: UUID? = null,
                               directRooms: Map<UUID, UUID> = emptyMap()): Map<UUID, ProfileResult> {
        val results = mutableMapOf<UUID, ProfileResult>()
        for (batch in targets.distinct().chunked(if (directRooms.isEmpty()) BATCH_SIZE else DIRECT_BATCH_SIZE)) {
            val keys = JSONArray()
            val requestedContext = if (room == null) JSONObject().put(scope, JSONObject())
                else JSONObject().put("room", JSONObject().put("_0", JSONObject().put("rawValue", room.toString().uppercase())))
            for (user in batch) keys.put(JSONObject()
                .put("userID", JSONObject().put("rawValue", user.toString().uppercase()))
                .put("context", requestedContext))
            val started = SystemClock.elapsedRealtime()
            val response = request("/api/profile-presentations/batch", JSONObject().put("keys", keys))
            val now = response.getLong("serverNowUnixMilliseconds")
            val rows = response.getJSONArray("results")
            valid(rows.length() == batch.size && now > 0)
            for (i in 0 until rows.length()) {
                val item = rows.getJSONObject(i)
                valid(item.length() == 1)
                val kind = item.keys().next()
                val data = item.getJSONObject(kind).getJSONObject("_0")
                val key = when (kind) {
                    "presentation" -> data.getJSONObject("lease").getJSONObject("key")
                    "retryable" -> data
                    "unavailable" -> data.getJSONObject("key")
                    else -> throw InvalidFrame("Unexpected profile result")
                }
                val target = key.identifier("userID")
                val context = key.getJSONObject("context")
                valid(context.length() == 1 && target in batch && target !in results)
                valid(context.has(scope))
                val payload = context.getJSONObject(scope)
                valid(if (room == null) payload.length() == 0 else payload.identifier("_0") == room)
                val expectedRoom = directRooms[target] ?: room
                if (target in directRooms) valid(data.isNull("groupMember"))
                results[target] = when (kind) {
                    "presentation" -> presentation(data, target, expectedRoom, started, now, item.getJSONObject(kind).optJSONObject("avatar"))
                    "retryable" -> ProfileResult.Retry
                    else -> ProfileResult.Unavailable
                }
            }
        }
        return results.toMap()
    }

    private fun presentation(data: JSONObject, target: UUID, room: UUID?, started: Long, now: Long, access: JSONObject?): ProfileResult {
        val lease = data.getJSONObject("lease")
        val profile = data.getJSONObject("view").profile(target)
        val observed = lease.getLong("observedAtUnixMilliseconds")
        val until = lease.getLong("validUntilUnixMilliseconds")
        val authority = lease.getJSONObject("authorityVersion")
        valid(lease.identifier("actorUserID") == account.user && lease.identifier("deviceID") == account.device &&
            lease.getLong("profileRevision") == profile.revision &&
            lease.getLong("visibilityRevision") == profile.visibilityRevision &&
            lease.getLong("contextRevision") == authority.getLong("membershipRevision") &&
            authority.getLong("controlSequence") >= 0 && observed > 0 && until > observed && until - observed <= 300_000)
        if (room == null) {
            valid(authority.isNull("roomID") && authority.getLong("membershipRevision") == 0L &&
                authority.getLong("permissionRevision") == 0L && data.isNull("groupMember"))
        } else {
            valid(authority.identifier("roomID") == room && authority.getLong("membershipRevision") > 0 &&
                authority.getLong("permissionRevision") >= 0)
        }
        val nickname = data.optJSONObject("groupMember")?.let {
            valid(it.identifier("roomID") == room && it.identifier("userID") == target && it.getLong("revision") > 0)
            if (it.isNull("groupNickname")) null else it.getString("groupNickname").also { name ->
                valid(normalizedNickname(name) == name)
            }
        }
        if (until <= now || profile.state != "active") return ProfileResult.Unavailable
        val alias = data.optJSONObject("contactAlias")?.let {
            valid(it.identifier("ownerUserID") == account.user && it.identifier("targetUserID") == target &&
                it.getLong("revision") > 0)
            if (it.isNull("remarkName")) null else it.getString("remarkName")
        }
        val avatarSource = access?.let {
            val media = it.identifier("mediaID")
            valid(profile.avatar == media)
            val context = lease.getJSONObject("key").getJSONObject("context")
            val scope = when {
                context.has("directConversation") -> AvatarContext.Direct
                context.has("relationship") -> AvatarContext.Relationship
                context.has("room") -> AvatarContext.Room(context.getJSONObject("room").identifier("_0"))
                else -> throw InvalidFrame("Unknown avatar context")
            }
            ImportSource.Avatar(target, scope, media, it.identifier("variantID"))
        }
        return ProfileResult.Visible(profile, alias ?: nickname, started + minOf(until - now, until - observed), account, access?.toString(),
            data.optJSONObject("contactAlias")?.getLong("revision") ?: 0,
            data.optJSONObject("groupMember")?.getLong("revision") ?: 0, avatarSource)
    }
}
