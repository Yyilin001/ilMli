package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import android.os.SystemClock
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))
private fun JSONObject.media() = if (isNull("mediaID")) null else id("mediaID")

class GroupAvatarView internal constructor(
    internal val owner: Identity, val room: UUID, val revision: Long, val media: UUID?,
    val canManage: Boolean, val membership: Long, val untilElapsed: Long, internal val access: String?,
) {
    fun valid() = SystemClock.elapsedRealtime() < untilElapsed
}

data class AvatarCommand(val room: UUID, val revision: Long, val media: UUID?, val operation: UUID = UUID.randomUUID()) {
    init { require(revision in 0 until Long.MAX_VALUE) }
    internal fun json(): JSONObject {
        val mutation = if (media == null) JSONObject().put("remove", JSONObject())
            else JSONObject().put("set", JSONObject().put("_0", media.json()))
        return JSONObject().put("operationID", operation.json()).put("roomID", room.json())
            .put("expectedRevision", revision).put("mutation", mutation)
    }

    internal fun verify(response: JSONObject) {
        val mutation = response.getJSONObject("mutation")
        valid(response.id("operationID") == operation && response.id("roomID") == room &&
            response.getLong("expectedRevision") == revision && mutation.length() == 1 &&
            if (media == null) mutation.has("remove") else mutation.getJSONObject("set").id("_0") == media)
    }
}

sealed interface AvatarResult {
    data object Pending : AvatarResult
    data class Saved(val revision: Long, val sequence: Long) : AvatarResult
    data class Rejected(val reason: String) : AvatarResult
}

class GroupAvatars internal constructor(private val owner: Identity, directory: File,
    private val request: suspend (String, JSONObject?) -> JSONObject) {
    private val file = File(directory, "group-avatars-${owner.user}-${owner.device}.sqlite")
    private fun path(room: UUID) = "/api/rooms/${room.key()}/avatar"
    private fun JSONObject.checkActor() = valid(id("actorUserID") == owner.user && id("deviceID") == owner.device)

    suspend fun view(room: UUID): GroupAvatarView {
        val started = SystemClock.elapsedRealtime()
        with(request(path(room), null)) {
            checkActor()
            val state = getJSONObject("state")
            val membership = getLong("membershipRevision")
            val revision = state.getLong("revision")
            val media = state.media()
            val observed = getLong("observedAtUnixMilliseconds")
            val now = getLong("serverNowUnixMilliseconds")
            val until = getLong("validUntilUnixMilliseconds")
            valid(state.id("roomID") == room && membership >= 0 && revision >= 0 && observed > 0 &&
                observed <= now && now < until && until - observed <= 300000)
            val access = optJSONObject("avatar")
            if (media != null) {
                valid(revision > 0 && getLong("resourceGeneration") > 0 && access?.id("mediaID") == media)
                access?.optJSONObject("plan")?.let {
                    val expires = it.getLong("expiresAtUnixMilliseconds")
                    valid(expires > now && expires <= until && expires - observed <= 120000)
                }
            } else valid(isNull("resourceGeneration") && isNull("avatar"))
            val end = started + (until - now)
            valid(end > SystemClock.elapsedRealtime())
            return GroupAvatarView(owner, room, revision, media, getBoolean("canManage"), membership, end, access?.toString())
        }
    }

    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.execSQL("CREATE TABLE IF NOT EXISTS changes(room TEXT PRIMARY KEY, op TEXT UNIQUE, revision INTEGER, media TEXT)")
            block(db)
        }
    }

    suspend fun pending(room: UUID): AvatarCommand? = store { db ->
        db.rawQuery("SELECT op,revision,media FROM changes WHERE room=?", arrayOf(room.key())).use {
            if (!it.moveToFirst()) null else AvatarCommand(room, it.getLong(1), it.getString(2)?.let(UUID::fromString),
                UUID.fromString(it.getString(0)))
        }
    }

    suspend fun apply(command: AvatarCommand): AvatarResult {
        store { db ->
            db.execSQL("INSERT OR IGNORE INTO changes VALUES(?,?,?,?)",
                arrayOf<Any?>(command.room.key(), command.operation.key(), command.revision, command.media?.key()))
        }
        check(pending(command.room) == command)
        val response = request(path(command.room), command.json())
        response.checkActor()
        command.verify(response.getJSONObject("command"))
        return finish(command, response.getJSONObject("outcome"), false)
    }

    suspend fun recover(command: AvatarCommand, closeIfAbsent: Boolean = false): AvatarResult {
        val action = if (closeIfAbsent) "closeIfAbsent" else "query"
        val query = JSONObject().put("action", action).put("command", command.json())
        val response = request(path(command.room) + "/recovery", query)
        response.checkActor()
        val echoed = response.getJSONObject("request")
        valid(echoed.getString("action") == action)
        command.verify(echoed.getJSONObject("command"))
        return finish(command, response.getJSONObject("result"), true, closeIfAbsent)
    }

    private suspend fun finish(command: AvatarCommand, outcome: JSONObject, recovery: Boolean,
                               close: Boolean = false): AvatarResult {
        valid(outcome.length() == 1)
        val result = when (val tag = outcome.keys().next()) {
            "committed" -> {
                val change = outcome.getJSONObject(tag).getJSONObject("_0")
                val state = change.getJSONObject("state")
                val seq = change.getLong("roomSequence")
                valid(state.id("roomID") == command.room && state.media() == command.media &&
                    state.getLong("revision") == command.revision + 1 && seq > 0)
                AvatarResult.Saved(command.revision + 1, seq)
            }
            "unresolved" -> { valid(recovery && !close); return AvatarResult.Pending }
            "closed" -> { valid(recovery); AvatarResult.Rejected(tag) }
            "revisionConflict", "forbidden", "resourceUnavailable" -> {
                valid(!recovery)
                AvatarResult.Rejected(tag)
            }
            else -> throw java.io.IOException("Unverified group avatar outcome")
        }
        store { it.delete("changes", "room=? AND op=?", arrayOf(command.room.key(), command.operation.key())) }
        return result
    }
}
