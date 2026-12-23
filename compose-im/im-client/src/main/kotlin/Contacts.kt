package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.IOException
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.delay
import org.json.JSONObject

enum class ContactAction {
    REQUEST, ACCEPT, REJECT, REMOVE, BLOCK, UNBLOCK;
    internal val kind get() = if (this == BLOCK || this == UNBLOCK) "userBlock" else "relationship"
}

data class ContactState(
    val target: UUID, val relationship: String, val requestedBy: UUID?, val blocked: Boolean,
    val relationshipRevision: Long, val blockRevision: Long,
)

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))

/** Retain this command across retries, including its original baseline and deadline. */
data class ContactCommand(
    val actor: UUID, val target: UUID, val action: ContactAction?, val revision: Long,
    val operation: UUID = UUID.randomUUID(),
    // IMCore limits block mutations to 120 seconds. Leave room for clock skew.
    val deadline: Long = System.currentTimeMillis() + if (action?.kind == "userBlock") 115_000 else 300_000,
) {
    init {
        require(actor != target && revision in 0 until Long.MAX_VALUE && deadline > 0)
        require(action != null || revision == 0L)
    }
    internal val kind get() = action?.kind ?: "directRoom"

    internal fun proof(): JSONObject {
        val scope = JSONObject().put("_0", actor.json()).put("_1", target.json())
        val identity = JSONObject().put("accountID", actor.json()).put("scope", JSONObject().put("userPair", scope))
            .put("operation", JSONObject().put(kind, JSONObject().put("_0", operation.json())))
        val key = "${actor.key()}/pair/${actor.key()}/${target.key()}/$kind/${operation.key()}"
        val fields = mutableMapOf<String, Any>("identity" to key, "firstSubmissionDeadline" to deadline)
        action?.let {
            fields["action"] = it.name.lowercase()
            fields["expectedRevision"] = revision
        }
        val digest = Base64.getEncoder().encodeToString(operationDigest(kind, fields))
        return JSONObject().put("identity", identity)
            .put("fingerprint", JSONObject().put("version", 1).put("digest", digest))
    }

    internal fun submission(): JSONObject {
        val body = JSONObject().put("firstSubmissionDeadlineMilliseconds", deadline)
        return if (action == null) body.put("actorUserID", actor.json()).put("targetUserID", target.json())
            .put("operationID", operation.json())
        else body.put("identity", proof().getJSONObject("identity")).put("expectedRevision", revision)
            .put("action", JSONObject().put(kind, JSONObject().put("_0", action.name.lowercase())))
    }

    internal fun verify(receipt: JSONObject) {
        val identity = receipt.getJSONObject("identity")
        val pair = identity.getJSONObject("scope").getJSONObject("userPair")
        val op = identity.getJSONObject("operation")
        val fingerprint = receipt.getJSONObject("fingerprint")
        valid(identity.id("accountID") == actor && pair.id("_0") == actor && pair.id("_1") == target &&
            op.length() == 1 && op.getJSONObject(kind).id("_0") == operation &&
            fingerprint.getInt("version") == 1 && fingerprint.getString("digest") ==
            proof().getJSONObject("fingerprint").getString("digest"))
    }
}

class Contacts internal constructor(
    private val account: Identity, directory: File, private val request: suspend (String, JSONObject?) -> JSONObject,
) {
    private val file = File(directory, "contacts-${account.user}-${account.device}.sqlite")
    private companion object { val gates = Array(32) { Mutex() } }

    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use {
            it.execSQL("""CREATE TABLE IF NOT EXISTS pending(
                op TEXT PRIMARY KEY,target TEXT,action TEXT,revision INTEGER,deadline INTEGER)""")
            block(it)
        }
    }

    private fun android.database.Cursor.command() = ContactCommand(account.user, UUID.fromString(getString(1)),
        getString(2).takeIf { it.isNotEmpty() }?.let(ContactAction::valueOf), getLong(3), UUID.fromString(getString(0)), getLong(4))

    suspend fun pending(): List<ContactCommand> = store { db ->
        db.rawQuery("SELECT op,target,action,revision,deadline FROM pending ORDER BY rowid", null).use {
            buildList { while (it.moveToNext()) add(it.command()) }
        }
    }

    private suspend fun <T> execute(command: ContactCommand, parse: (JSONObject) -> T): T {
        require(command.actor == account.user)
        val key = command.operation.toString()
        return gates[command.operation.hashCode() and 31].withLock {
            val resume = store { db ->
                db.rawQuery("SELECT op,target,action,revision,deadline FROM pending WHERE op=?", arrayOf(key)).use {
                    if (it.moveToFirst()) {
                        require(it.command() == command)
                        true
                    } else {
                        db.execSQL("INSERT INTO pending VALUES(?,?,?,?,?)", arrayOf<Any>(key, command.target.toString(),
                            command.action?.name.orEmpty(), command.revision, command.deadline))
                        false
                    }
                }
            }
            val result = try {
                parse(resolve(command, resume))
            } catch (rejection: ContactRejected) {
                store { it.delete("pending", "op=?", arrayOf(key)) }
                throw rejection
            }
            store { it.delete("pending", "op=?", arrayOf(key)) }
            result
        }
    }

    suspend fun state(target: UUID): ContactState {
        require(target != account.user)
        val json = request("/api/social/targets/${target.key()}/baseline", null)
        valid(json.id("actorUserID") == account.user && json.id("targetUserID") == target)
        return ContactState(target, json.getString("relationshipState"),
            if (json.isNull("requestedByUserID")) null else json.id("requestedByUserID"),
            json.getBoolean("isBlocked"), json.getLong("relationshipRevision"), json.getLong("blockRevision"))
    }

    fun prepare(state: ContactState, action: ContactAction) = ContactCommand(account.user, state.target, action,
        if (action.kind == "userBlock") state.blockRevision else state.relationshipRevision)

    suspend fun change(command: ContactCommand) {
        require(command.action != null)
        execute(command) {
            val result = it.getJSONObject("applied").getJSONObject("_0").getJSONObject(command.kind)
            valid(result.getLong("revision") == command.revision + 1)
            when (command.action) {
                ContactAction.BLOCK, ContactAction.UNBLOCK -> valid(result.getBoolean("isBlocked") == (command.action == ContactAction.BLOCK))
                ContactAction.REQUEST -> valid(result.getString("state") == "pending")
                ContactAction.ACCEPT -> valid(result.getString("state") == "accepted")
                ContactAction.REMOVE, ContactAction.REJECT -> valid(result.getString("state") == "none")
            }
        }
    }

    suspend fun openDirectRoom(command: ContactCommand): UUID {
        require(command.action == null)
        return execute(command) {
            val opened = it.getJSONObject("opened")
            valid(opened.getLong("createdAtMilliseconds") > 0)
            opened.id("roomID")
        }
    }

    private suspend fun resolve(command: ContactCommand, resume: Boolean): JSONObject {
        val direct = command.action == null
        val base = if (direct) "/api/direct-room-operations" else "/api/social/operations"
        var query = resume
        repeat(5) { index ->
            if (index > 0) delay(1000)
            val response = try {
                if (query) request(base + (if (direct) "/operations/recover" else "/recover"),
                    command.proof().put("action", "query"))
                else request("$base/submit", command.submission())
            } catch (e: IOException) {
                if (index == 4) throw e
                query = true
                return@repeat
            }
            valid(response.length() == 1)
            when {
                response.has("receipt") -> {
                    val receipt = response.getJSONObject("receipt").getJSONObject("_0")
                    command.verify(receipt)
                    valid(receipt.getLong("resolvedAtMilliseconds") > 0)
                    val outcome = receipt.getJSONObject("outcome")
                    valid(outcome.length() == 1)
                    if (outcome.has("rejected") || outcome.has("closed")) {
                        val reason = outcome.optJSONObject("rejected")?.optJSONObject("_0")?.keys()?.asSequence()?.firstOrNull()
                        throw ContactRejected(command.operation, reason ?: "closed")
                    }
                    return outcome
                }
                direct && response.has("processing") -> {
                    command.verify(response.getJSONObject("processing").getJSONObject("_0"))
                    query = true
                }
                response.has("unresolved") -> query = !query
                response.has("fingerprintConflict") -> throw ContactRejected(command.operation)
                else -> throw IOException("Contact operation unavailable")
            }
        }
        throw IOException("Contact operation unresolved")
    }
}

class ContactRejected(val operation: UUID, val reason: String = "fingerprintConflict") : Exception("Contact operation rejected ($reason)")
