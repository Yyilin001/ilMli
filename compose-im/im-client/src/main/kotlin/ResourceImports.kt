package com.composeim.client

import com.composeim.protocol.InvalidFrame
import java.util.UUID
import org.json.JSONException
import org.json.JSONObject

/** Source IDs describe where the server must recheck access. No download plan is reusable here. */
sealed interface ImportSource {
    val media: UUID
    data class Message(val room: UUID, val message: UUID, override val media: UUID, val variant: UUID? = null) : ImportSource
    data class Sticker(val sticker: UUID, override val media: UUID) : ImportSource
    data class Avatar(val user: UUID, val context: AvatarContext, override val media: UUID, val variant: UUID) : ImportSource
}

sealed interface AvatarContext {
    data object Relationship : AvatarContext
    data object Direct : AvatarContext
    data class Room(val room: UUID) : AvatarContext
    data class JoinReview(val room: UUID) : AvatarContext
}

/** Keep the same operation and target media IDs when recovering a lost response. */
data class ResourceImport(val source: ImportSource, val targetRoom: UUID,
    val operation: UUID = UUID.randomUUID(), val media: UUID = UUID.randomUUID()) {
    init { require(media != source.media) }
}

enum class ImportState { PENDING, COPYING, PROCESSING, READY, CANCELLED, FAILED }

@ConsistentCopyVisibility
data class ImportStatus internal constructor(val state: ImportState, val bindableUntilMillis: Long?) {
    val bindable get() = state == ImportState.READY && (bindableUntilMillis ?: 0L) > System.currentTimeMillis()
}

private fun UUID.id() = JSONObject().put("rawValue", toString().uppercase())
private fun UUID.argument() = JSONObject().put("_0", id())
private fun AvatarContext.json() = when (this) {
    AvatarContext.Direct -> JSONObject().put("directConversation", JSONObject())
    AvatarContext.Relationship -> JSONObject().put("relationship", JSONObject())
    is AvatarContext.Room -> JSONObject().put("room", room.argument())
    is AvatarContext.JoinReview -> JSONObject().put("groupJoinReview", room.argument())
}

private fun ImportSource.json(): JSONObject {
    val data = JSONObject().put("mediaID", media.id())
    return when (this) {
        is ImportSource.Message -> {
            data.put("location", JSONObject().put("roomID", room.id()).put("messageID", message.id()))
            variant?.let { data.put("variantID", it.id()) }
            JSONObject().put("message", data)
        }
        is ImportSource.Avatar -> JSONObject().put("avatar", data.put("variantID", variant.id())
            .put("key", JSONObject().put("userID", user.id()).put("context", context.json())))
        is ImportSource.Sticker -> JSONObject().put("sticker", data.put("stickerID", sticker.toString().uppercase()))
    }
}

class ResourceImports internal constructor(
    private val request: suspend (String, JSONObject) -> JSONObject,
) {
    suspend fun create(job: ResourceImport) = submit(job, "")
    suspend fun status(job: ResourceImport) = submit(job, "/status")
    suspend fun cancel(job: ResourceImport) = submit(job, "/cancel").also { valid(it.state == ImportState.CANCELLED) }

    private suspend fun submit(job: ResourceImport, action: String): ImportStatus {
        val body = JSONObject().put("operationID", job.operation.id())
        if (action.isEmpty()) {
            body.put("source", job.source.json()).put("targetMediaID", job.media.id())
                .put("targetUsage", JSONObject().put("messageAttachment", job.targetRoom.argument()))
        } else body.put("home", JSONObject().put("room", job.targetRoom.argument()))
        val response = request("/api/resource-imports$action", body)
        try {
            fun JSONObject.matches(key: String, expected: UUID) =
                getJSONObject(key).getString("rawValue").equals(expected.toString(), ignoreCase = true)
            val locator = response.getJSONObject("locator")
            val route = locator.getJSONObject("home")
            valid(route.length() == 1 && route.getJSONObject("room").matches("_0", job.targetRoom) &&
                locator.matches("operationID", job.operation) && response.matches("mediaID", job.media))
            val state = ImportState.entries.firstOrNull { it.name.lowercase() == response.getString("state") }
                ?: throw InvalidFrame("Invalid import state")
            val expiry = response.opt("bindableUntilUnixMilliseconds")
            if (state == ImportState.READY) {
                valid(expiry is Long || expiry is Int)
                return ImportStatus(state, (expiry as Number).toLong())
            }
            valid(response.isNull("bindableUntilUnixMilliseconds"))
            return ImportStatus(state, null)
        } catch (_: JSONException) {
            throw InvalidFrame("Malformed import receipt")
        }
    }
}
