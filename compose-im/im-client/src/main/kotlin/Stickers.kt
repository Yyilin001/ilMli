package com.composeim.client

import android.icu.text.BreakIterator
import android.icu.lang.UCharacter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.text.Normalizer
import java.util.UUID

const val MAX_STICKER_BYTES = 10 * 1024 * 1024
private const val PATH = "/api/me/stickers"
private val marks = Regex("\\p{Mn}+")
private val newline = Regex("\\R")

private fun folded(word: String) =
    Normalizer.normalize(UCharacter.foldCase(word, true), Normalizer.Form.NFD).replace(marks, "")

fun stickerWords(words: List<String>): List<String> = words.asSequence().map { it.trim() }.filter { word ->
    word.isNotEmpty() && word.length <= 4096 && !word.contains(newline) && BreakIterator.getCharacterInstance().run {
        setText(word)
        next(16) == BreakIterator.DONE || current() == word.length
    }
}.distinctBy(::folded).take(5).toList()

data class Sticker(val id: UUID, val type: String, val size: Int, val digest: String, val words: List<String>, val order: Long,
    val accountMedia: UUID? = null) {
    val importSource get() = accountMedia?.let { ImportSource.Sticker(id, it) }

    init {
        require(type.startsWith("image/") && size in 1..MAX_STICKER_BYTES && digest.matches(Regex("[a-f0-9]{64}")))
    }
    fun verify(bytes: ByteArray) {
        require(bytes.size == size && stickerDigest(bytes) == digest)
    }
}

fun stickerDigest(bytes: ByteArray): String =
    MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

fun List<Sticker>.matchingStickers(draft: String, limit: Int = 8): List<Sticker> {
    if (limit <= 0) return emptyList()
    val query = stickerWords(listOf(draft)).firstOrNull()?.let(::folded)?.ifEmpty { null } ?: return emptyList()
    val exact = mutableListOf<Sticker>()
    val prefix = mutableListOf<Sticker>()
    for (item in this) {
        val keys = item.words.map(::folded)
        if (query in keys) exact.add(item)
        else if (prefix.size < limit && keys.any { it.startsWith(query) }) prefix.add(item)
        if (exact.size == limit) break
    }
    return (exact + prefix).take(limit)
}

private fun JSONObject.sticker(): Sticker {
    val hash = getJSONObject("checksum")
    require(hash.getString("algorithm") == "sha256")
    val words = getJSONArray("shortcuts")
    return Sticker(UUID.fromString(getString("id")), getString("contentType"),
        getLong("byteCount").also { require(it in 1..MAX_STICKER_BYTES.toLong()) }.toInt(),
        hash.getString("value"), stickerWords(List(words.length()) { words.getString(it) }), getLong("sortOrder"),
        UUID.fromString(getJSONObject("mediaID").getString("rawValue")))
}

class Stickers internal constructor(
    private val request: suspend (String, String, JSONObject?) -> JSONObject,
    private val download: suspend (Sticker) -> ByteArray,
) {
    suspend fun list(): List<Sticker> = withContext(Dispatchers.Default) {
        val array = request("GET", PATH, null).getJSONArray("items")
        require(array.length() <= 500)
        List(array.length()) { array.getJSONObject(it).sticker() }.also { require(it.distinctBy(Sticker::id).size == it.size) }
    }

    suspend fun save(room: UUID, message: UUID, media: UUID, id: UUID = UUID.randomUUID(), words: List<String> = emptyList()): Sticker {
        fun UUID.wireId() = JSONObject().put("rawValue", toString().uppercase())
        val source = JSONObject().put("roomID", room.wireId()).put("messageID", message.wireId()).put("mediaID", media.wireId())
        val body = JSONObject().put("source", JSONObject().put("message", source)).put("shortcuts", JSONArray(stickerWords(words)))
        // A duplicate returns the original account sticker's ID.
        return request("PUT", "$PATH/$id", body).sticker()
    }

    suspend fun update(id: UUID, words: List<String>? = null, order: Long? = null): Sticker {
        require(words != null || order != null)
        val body = JSONObject()
        words?.let { body.put("shortcuts", JSONArray(stickerWords(it))) }
        order?.let { body.put("sortOrder", it) }
        return request("PATCH", "$PATH/$id", body).sticker().also { require(it.id == id) }
    }

    suspend fun delete(id: UUID) { request("DELETE", "$PATH/$id", null) }

    suspend fun content(item: Sticker): ByteArray = withContext(Dispatchers.IO) {
        download(item).also(item::verify)
    }
}
