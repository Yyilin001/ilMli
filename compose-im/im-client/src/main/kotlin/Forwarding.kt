package com.composeim.client

import android.database.sqlite.SQLiteDatabase
import java.io.File
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(field: String) = UUID.fromString(getJSONObject(field).getString("rawValue"))
private fun ByteArray.base64() = Base64.getEncoder().encodeToString(this)

data class ForwardSource(val room: UUID, val message: UUID, val revision: Long) {
    init { require(revision > 0) }
}

/** Both lists are ordered and form part of the server's operation fingerprint. */
class ForwardPlan(sources: List<ForwardSource>, targets: List<UUID>,
    val operation: UUID = UUID.randomUUID(), val deadline: Long = System.currentTimeMillis() + 115_000) {
    val sources = java.util.Collections.unmodifiableList(sources.toList())
    val targets = java.util.Collections.unmodifiableList(targets.toList())
    init {
        require(deadline > 0 && sources.size in 1..100 && targets.size in 1..10)
        require(sources.distinctBy { it.message }.size == sources.size && targets.distinct().size == targets.size)
    }

    internal fun command(user: UUID): JSONObject {
        val refs = JSONArray()
        for (item in sources) refs.put(JSONObject().put("roomID", item.room.key())
            .put("messageID", item.message.key()).put("revision", item.revision))
        val payload = JSONObject().put("operationID", operation.json()).put("sources", refs)
            .put("targetRoomIDs", JSONArray(targets.map { it.json() }))
        return JSONObject().put("actorUserID", user.json()).put("command", payload)
            .put("firstSubmissionDeadlineMilliseconds", deadline)
    }

    internal fun overlaps(other: ForwardPlan) = targets.any { it in other.targets } &&
        sources.any { source -> other.sources.any { it.message == source.message } }
}

sealed interface ForwardOutcome {
    data class Sent(val message: UUID, val sequence: Long) : ForwardOutcome
    data class Rejected(val reason: String) : ForwardOutcome
    data object Cancelled : ForwardOutcome
}

data class ForwardItem(val source: UUID, val target: UUID, val outcome: ForwardOutcome)
data class ForwardProgress(val complete: Boolean, val items: List<ForwardItem>, val retryAfterMillis: Long? = null) {
    val sent get() = items.count { it.outcome is ForwardOutcome.Sent }
    val rejected get() = items.count { it.outcome is ForwardOutcome.Rejected }
    val cancelled get() = items.count { it.outcome == ForwardOutcome.Cancelled }
}

class OverlappingForward : IllegalStateException("An earlier forward is unresolved")

/** Reserve overlapping pairs atomically, including across separate client instances. */
class Forwarding internal constructor(private val owner: Identity, directory: File,
    private val request: suspend (String, JSONObject) -> JSONObject) {
    private val file = File(directory, "forward-${owner.user}-${owner.device}.sqlite")
    private val path = "/api/forward-plans"

    private suspend fun <T> store(block: (SQLiteDatabase) -> T) = withContext(Dispatchers.IO) {
        SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
            db.beginTransaction()
            try {
                if (db.version < 1) {
                    db.execSQL("""CREATE TABLE plans(operation TEXT PRIMARY KEY, body TEXT NOT NULL,
                        progress TEXT, cancelling INTEGER NOT NULL DEFAULT 0)""")
                    db.execSQL("""CREATE TABLE IF NOT EXISTS jobs(room TEXT,message TEXT,revision INTEGER,
                        target TEXT,operation TEXT UNIQUE,deadline INTEGER,PRIMARY KEY(message,target))""")
                    db.rawQuery("SELECT * FROM jobs ORDER BY rowid", null).use {
                        while (it.moveToNext()) {
                            val source = ForwardSource(UUID.fromString(it.getString(0)), UUID.fromString(it.getString(1)), it.getLong(2))
                            val plan = ForwardPlan(listOf(source), listOf(UUID.fromString(it.getString(3))),
                                UUID.fromString(it.getString(4)), it.getLong(5))
                            db.insertPlan(plan)
                        }
                    }
                    db.execSQL("DROP TABLE jobs")
                    db.version = 1
                }
                block(db).also { db.setTransactionSuccessful() }
            } finally { db.endTransaction() }
        }
    }

    private fun SQLiteDatabase.insertPlan(plan: ForwardPlan) {
        execSQL("INSERT INTO plans(operation,body) VALUES(?,?)",
            arrayOf(plan.operation.key(), plan.command(owner.user).toString()))
    }

    private fun SQLiteDatabase.plans() = rawQuery("SELECT operation,body FROM plans ORDER BY rowid", null).use {
        buildList {
            while (it.moveToNext()) {
                val body = JSONObject(it.getString(1))
                val payload = body.getJSONObject("command")
                val sources = payload.getJSONArray("sources")
                val targets = payload.getJSONArray("targetRoomIDs")
                val operation = payload.id("operationID")
                valid(body.id("actorUserID") == owner.user && operation.key() == it.getString(0))
                add(ForwardPlan(List(sources.length()) { i ->
                    val source = sources.getJSONObject(i)
                    ForwardSource(UUID.fromString(source.getString("roomID")), UUID.fromString(source.getString("messageID")),
                        source.getLong("revision"))
                }, List(targets.length()) { i -> UUID.fromString(targets.getJSONObject(i).getString("rawValue")) },
                    operation, body.getLong("firstSubmissionDeadlineMilliseconds")))
            }
        }
    }

    suspend fun pending(): List<ForwardPlan> = store { it.plans() }

    suspend fun enqueue(plan: ForwardPlan): ForwardPlan = store { db ->
        for (prior in db.plans()) {
            if (prior.sources == plan.sources && prior.targets == plan.targets) return@store prior
            if (prior.operation == plan.operation || prior.overlaps(plan)) throw OverlappingForward()
        }
        db.insertPlan(plan)
        plan
    }

    suspend fun requestCancellation(plan: ForwardPlan): Boolean = store { db ->
        val original = db.plans().find { it.operation == plan.operation } ?: return@store false
        require(original.sources == plan.sources && original.targets == plan.targets && original.deadline == plan.deadline)
        db.execSQL("UPDATE plans SET cancelling=1 WHERE operation=?", arrayOf(plan.operation.key()))
        true
    }

    /** A cancellation survives a lost HTTP response. Only a verified receipt removes the journal entry. */
    suspend fun advance(plan: ForwardPlan, cancel: Boolean = false, submit: Boolean = false): ForwardProgress {
        val key = arrayOf(plan.operation.key())
        val cancelling = store { db ->
            val prior = checkNotNull(db.plans().singleOrNull { it.operation == plan.operation })
            require(prior.sources == plan.sources && prior.targets == plan.targets && prior.deadline == plan.deadline)
            if (cancel) db.execSQL("UPDATE plans SET cancelling=1 WHERE operation=?", key)
            db.rawQuery("SELECT cancelling FROM plans WHERE operation=?", key).use { it.moveToFirst(); it.getInt(0) != 0 }
        }
        val command = plan.command(owner.user)
        val action = when {
            cancelling -> "cancelRemaining"
            System.currentTimeMillis() >= plan.deadline -> "closeIfUnstarted"
            submit -> null
            else -> "query"
        }
        suspend fun recover(value: String) = request("$path/operations/recover",
            JSONObject().put("command", command).put("action", value))
        var response = if (action == null) request("$path/submit", command) else recover(action)
        if (response.length() == 1 && response.has("unresolved") && action == "query" &&
            System.currentTimeMillis() < plan.deadline) response = request("$path/submit", command)
        valid(response.length() == 1)
        val proof = ForwardProof(owner.user, plan)
        val terminal = response.optJSONObject("receipt")?.getJSONObject("_0")
        val progress = terminal?.getJSONObject("progress") ?: response.optJSONObject("processing")?.getJSONObject("_0")
        if (progress == null) valid(response.has("deferred") || response.has("unresolved"))
        val delay = response.optJSONObject("deferred")?.let { proof.retryDelay(it.getJSONObject("_0")) }
        val verified = progress?.let { proof.verify(it, terminal?.getJSONObject("receipt")) }
        return store { db ->
            val old = db.rawQuery("SELECT progress FROM plans WHERE operation=?", key).use {
                check(it.moveToFirst())
                it.getString(0)?.let { saved -> proof.verify(JSONObject(saved), null) }
            }
            if (verified == null) return@store ForwardProgress(false, old?.result?.items.orEmpty(), delay)
            if (old != null) verified.checkAdvance(old)
            if (verified.result.complete) db.delete("plans", "operation=?", key)
            else db.execSQL("UPDATE plans SET progress=? WHERE operation=?", arrayOf(progress.toString(), key[0]))
            verified.result
        }
    }
}

private data class VerifiedProgress(val state: String, val children: List<List<String>>, val result: ForwardProgress) {
    fun checkAdvance(old: VerifiedProgress) {
        if (old.state == "completed") valid(state == "completed")
        if (old.state == "cancelling") valid(state in setOf("cancelling", "completed"))
        if (old.state == "processing") valid(state != "waitingToStart")
        old.children.forEachIndexed { index, previous ->
            val next = children[index]
            when (previous.first()) {
                "pending" -> Unit
                "processing" -> valid(next.first() == "processing" || next.first() == "completed")
                else -> valid(next == previous)
            }
        }
    }
}

private class ForwardProof(private val user: UUID, private val plan: ForwardPlan) {
    private val key = "${user.key()}/account/${user.key()}/forwardMessage/${plan.operation.key()}"
    private val digest = operationDigest("forwardMessage", mapOf("identity" to key, "sources" to
        plan.sources.flatMap { listOf(it.room.key(), it.message.key(), it.revision.toString()) },
        "targets" to plan.targets.map { it.key() }, "sourcesPerChild" to 20L, "firstSubmissionDeadline" to plan.deadline))

    private fun proof(identity: JSONObject, fingerprint: JSONObject) {
        valid(identity.id("accountID") == user && identity.getJSONObject("scope").getJSONObject("account").id("_0") == user &&
            identity.getJSONObject("operation").getJSONObject("forwardMessage").id("_0") == plan.operation &&
            fingerprint.getInt("version") == 1 && fingerprint.getString("digest") == digest.base64())
    }

    fun retryDelay(hint: JSONObject): Long? {
        proof(hint.getJSONObject("identity"), hint.getJSONObject("fingerprint"))
        valid(hint.getString("reason") in setOf("rateLimited", "admissionUnavailable"))
        if (hint.isNull("retryAfterMilliseconds")) return null
        return hint.getLong("retryAfterMilliseconds").also { valid(it in 1..86_400_000) }
    }

    fun verify(progress: JSONObject, receipt: JSONObject?): VerifiedProgress {
        proof(progress.getJSONObject("identity"), progress.getJSONObject("fingerprint"))
        val children = progress.getJSONArray("children")
        val state = progress.getString("executionState")
        val batches = plan.sources.chunked(20)
        valid(state in setOf("waitingToStart", "processing", "cancelling", "completed") &&
            children.length() == batches.size * plan.targets.size)
        val items = mutableListOf<ForwardItem>()
        val ordered = mutableListOf<String>()
        val states = mutableListOf<List<String>>()
        val ids = mutableSetOf<UUID>()
        val sequences = mutableSetOf<Pair<UUID, Long>>()
        for (index in 0 until children.length()) {
            val child = children.getJSONObject(index)
            val chunk = chunkId(index)
            val sources = batches[index / plan.targets.size]
            val target = plan.targets[index % plan.targets.size]
            valid(child.getLong("index") == index.toLong() && child.id("operationID") == chunk)
            val status = child.getJSONObject("state")
            valid(status.length() == 1 && (state != "waitingToStart" || status.has("pending")))
            if (!status.has("resolved")) {
                valid(state != "completed" && (status.has("pending") || status.has("processing")))
                states.add(listOf(status.keys().next()))
                continue
            }
            val resolved = status.getJSONObject("resolved").getJSONObject("_0")
            proof(resolved.getJSONObject("parentIdentity"), resolved.getJSONObject("parentFingerprint"))
            val time = resolved.getLong("resolvedAtMilliseconds")
            valid(resolved.getLong("index") == index.toLong() && resolved.id("operationID") == chunk && time > 0)
            val outcome = resolved.getJSONObject("outcome")
            valid(outcome.length() == 1)
            ordered.addAll(listOf(index.toString(), chunk.key()))
            val offset = ordered.size
            if (outcome.has("cancelledBeforeStart")) {
                ordered.add("cancelledBeforeStart")
                for (source in sources) items.add(ForwardItem(source.message, target, ForwardOutcome.Cancelled))
            } else {
                val rows = outcome.getJSONObject("completed").getJSONArray("_0")
                valid(rows.length() == sources.size)
                ordered.addAll(listOf("completed", sources.size.toString()))
                sources.forEachIndexed { i, source ->
                    val row = rows.getJSONObject(i)
                    valid(row.id("sourceMessageID") == source.message && row.id("targetRoomID") == target)
                    val value = row.getJSONObject("outcome")
                    valid(value.length() == 1)
                    ordered.addAll(listOf(source.message.key(), target.key()))
                    val result = if (value.has("accepted")) {
                        val accepted = value.getJSONObject("accepted").getJSONObject("_0")
                        val sequence = accepted.getLong("roomSequence")
                        val id = accepted.id("messageID")
                        valid(sequence > 0 && id != source.message && ids.add(id) && sequences.add(target to sequence))
                        ordered.addAll(listOf("accepted", id.key(), sequence.toString()))
                        ForwardOutcome.Sent(id, sequence)
                    } else {
                        val reason = value.getJSONObject("rejected").getString("_0")
                        valid(reason in setOf("sourceUnavailable", "sourceRevisionConflict", "permissionDenied", "targetUnavailable",
                            "resourceUnavailable", "contentRejected", "capacityExceeded", "closedBeforeExecution", "identityConflict"))
                        ordered.addAll(listOf("rejected", reason))
                        ForwardOutcome.Rejected(reason)
                    }
                    items.add(ForwardItem(source.message, target, result))
                }
            }
            states.add(ordered.drop(offset) + time.toString())
        }
        val result = ForwardProgress(receipt != null, java.util.Collections.unmodifiableList(items))
        if (receipt != null) {
            proof(receipt.getJSONObject("identity"), receipt.getJSONObject("fingerprint"))
            val outcome = receipt.getJSONObject("outcome")
            valid(state == "completed" && outcome.length() == 1 && receipt.getLong("resolvedAtMilliseconds") > 0)
            if (outcome.has("completed")) {
                val summary = outcome.getJSONObject("completed").getJSONObject("_0")
                val expected = operationDigest("forwardMessage", mapOf("identity" to key,
                    "manifestFingerprint" to digest, "orderedResults" to ordered))
                valid(summary.getInt("childCount") == children.length() && summary.getInt("succeededItemCount") == result.sent &&
                    summary.getInt("rejectedItemCount") == result.rejected && summary.getInt("cancelledItemCount") == result.cancelled &&
                    summary.getString("resultDigest") == expected.base64())
            } else valid((outcome.has("closedBeforeStart") ||
                outcome.getJSONObject("rejected").getString("_0") == "expiredUnsubmitted") && result.cancelled == items.size)
        }
        return VerifiedProgress(state, states, result)
    }

    private fun chunkId(index: Int): UUID {
        val input = ByteBuffer.allocate(24).putLong(plan.operation.mostSignificantBits)
            .putLong(plan.operation.leastSignificantBits).putLong(index.toLong())
        val bytes = MessageDigest.getInstance("SHA-256").digest("im-forward-chunk-uuid-v1".encodeToByteArray() + input.array())
        bytes[6] = (bytes[6].toInt() and 15 or 128).toByte()
        bytes[8] = (bytes[8].toInt() and 63 or 128).toByte()
        return ByteBuffer.wrap(bytes).run { UUID(long, long) }
    }
}
