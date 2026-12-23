package com.composeim.client

import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.PersonalFavoriteSnapshotChangePayload
import java.util.UUID
import org.json.JSONObject

data class FavoriteSource(val room: UUID, val message: UUID, val revision: Long) {
    init { require(revision > 0) }
}

data class SavedAttachment(val media: UUID, val name: String, val contentType: String, val byteCount: Long)
data class Favorite(
    val id: UUID, val source: FavoriteSource, val sender: String, val sourceName: String,
    val text: String, val attachments: List<SavedAttachment>, val replyPreview: String?,
    val messageTimeMillis: Long, val savedAtMillis: Long, val spans: List<TextSpan> = emptyList(),
    val mentions: List<MentionTarget> = emptyList(),
)
data class FavoriteCursor(val savedAtMillis: Long, val id: UUID)
data class FavoritePage(val items: List<Favorite>, val next: FavoriteCursor?, val watermark: Long)

private fun JSONObject.favorite(): Favorite {
    fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))
    val source = with(getJSONObject("source")) { FavoriteSource(id("roomID"), id("messageID"), getLong("revision")) }
    val attachments = getJSONArray("attachments")
    val media = List(attachments.length()) { i ->
        with(attachments.getJSONObject(i)) {
            valid(getLong("byteCount") >= 0)
            SavedAttachment(id("mediaID"), getString("name"), getString("contentType"), getLong("byteCount"))
        }
    }
    val entities = getJSONArray("entities")
    val spans = List(entities.length()) { index ->
        with(entities.getJSONObject(index)) {
            TextSpan(getInt("offsetUTF16"), getInt("lengthUTF16"), TextStyleKind.valueOf(getString("kind").uppercase()),
                if (isNull("linkURL")) null else getString("linkURL"))
        }
    }.checked(getString("text"))
    val targets = getJSONArray("mentions")
    val mentions = List(targets.length()) { index ->
        with(targets.getJSONObject(index)) {
            valid(length() == 1)
            if (has("user")) MentionTarget.User(getJSONObject("user").id("_0"))
            else {
                valid(getJSONObject("everyone").length() == 0)
                MentionTarget.Everyone
            }
        }
    }.checkedTargets()
    return Favorite(UUID.fromString(getString("id")), source, getString("senderName"), getString("sourceName"),
        getString("text"), media, if (isNull("replyPreview")) null else getString("replyPreview"),
        getLong("messageTimeMS"), getLong("savedAtMS"), spans, mentions)
}

internal fun PersonalFavoriteSnapshotChangePayload.favorite(): Favorite {
    valid(hasSnapshot() && id == snapshot.id)
    return with(snapshot) {
        Favorite(id.wireUuid(), FavoriteSource(sourceRoomId.wireUuid(), sourceMessageId.wireUuid(), sourceRevision),
            senderName, sourceName, text, attachmentsList.map {
                valid(it.byteCount >= 0)
                SavedAttachment(it.mediaId.wireUuid(), it.name, it.contentType, it.byteCount)
            }, if (hasReplyPreview()) replyPreview else null, messageTimeMs, savedAtMs, entitiesList.spans().checked(text),
            mentionsList.map { it.target() }.checkedTargets())
    }
}

class Favorites internal constructor(internal val owner: Identity, private val request: suspend (String, String, JSONObject?) -> JSONObject) {
    private val base = "/api/me/favorites"
    private fun path(id: UUID) = "$base/${id.toString().uppercase()}"

    suspend fun save(id: UUID, source: FavoriteSource): Favorite {
        fun ref(value: UUID) = JSONObject().put("rawValue", value.toString().uppercase())
        val body = JSONObject().put("roomID", ref(source.room)).put("messageID", ref(source.message))
            .put("revision", source.revision)
        return request("PUT", path(id), body).favorite().also { valid(it.id == id && it.source == source) }
    }

    suspend fun detail(id: UUID) = request("GET", path(id), null).favorite().also { valid(it.id == id) }

    suspend fun delete(id: UUID) {
        request("DELETE", path(id), null)
    }

    suspend fun list(before: FavoriteCursor? = null, limit: Int = 50): FavoritePage {
        require(limit in 1..100)
        val query = "?limit=$limit" + before?.let { "&beforeMS=${it.savedAtMillis}&beforeID=${it.id.toString().uppercase()}" }.orEmpty()
        val response = request("GET", base + query, null)
        val rows = response.getJSONArray("items")
        val items = List(rows.length()) { rows.getJSONObject(it).favorite() }
        val next = response.optJSONObject("next")?.let {
            FavoriteCursor(it.getLong("savedAtMS"), UUID.fromString(it.getString("id")))
        }
        valid((next == null || next != before) && items.distinctBy { it.id }.size == items.size)
        return FavoritePage(items, next, response.getLong("watermark"))
    }
}
