package com.composeim.client

import android.util.AtomicFile
import java.io.File
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.net.URLEncoder
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

data class DeviceSession(val device: UUID, val name: String, val platform: String, val current: Boolean,
    val created: Long, val lastActive: Long)

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))
private fun JSONObject.targets(): List<UUID> {
    val list = getJSONArray("targetDeviceIDs")
    valid(list.length() <= 256)
    return List(list.length()) { UUID.fromString(list.getJSONObject(it).getString("rawValue")) }
}

class DeviceRevocation internal constructor(internal val account: Identity, val device: UUID?, baseline: JSONObject,
    val operation: UUID = UUID.randomUUID()) {
    val targets: List<UUID>
    val expiresAt: Long
    internal val command: String
    internal val proof: String

    init {
        require(device != account.device)
        val targets = baseline.targets()
        val issued = baseline.getLong("issuedAtMilliseconds")
        val deadline = baseline.getLong("expiresAtMilliseconds")
        expiresAt = deadline
        valid(baseline.id("actorUserID") == account.user && baseline.id("currentDeviceID") == account.device &&
            account.device !in targets && targets == targets.distinct().sortedBy { it.key() } &&
            issued > 0 && deadline > issued && deadline - issued <= 120000 && targets.isNotEmpty() &&
            (device == null || device in targets))
        this.targets = java.util.Collections.unmodifiableList(if (device == null) targets else listOf(device))
        val selection = if (device == null) JSONObject().put("allObservedOthers", JSONObject())
            else JSONObject().put("device", JSONObject().put("_0", device.json()))
        val json = JSONObject().put("actorUserID", account.user.json()).put("currentDeviceID", account.device.json())
            .put("expiresAtMilliseconds", deadline).put("id", UUID.fromString(baseline.getString("id")).key())
            .put("issuedAtMilliseconds", issued).put("targetDeviceIDs", JSONArray(targets.map { it.json() }))
        // Keys follow the sorted Swift encoder. Only validated UUIDs and integer timestamps enter the proof.
        command = JSONObject().put("baseline", json).put("firstSubmissionDeadlineMilliseconds", deadline)
            .put("operationID", operation.key()).put("selection", selection)
            .toString()
        proof = Base64.getEncoder().encodeToString(MessageDigest.getInstance("SHA-256")
            .digest(("IM.remote-device-revocation.command.v1\u0000" + command).encodeToByteArray()))
    }
}

class Devices internal constructor(private val id: Identity, directory: File, private val request: suspend (String, JSONObject?) -> JSONObject) {
    private val journal = AtomicFile(File(directory, "revocation-${id.user}-${id.device}.json"))
    private companion object { val gates = Array(32) { Mutex() } }
    private val gate = gates[id.hashCode().and(31)]

    private fun readPending(): DeviceRevocation? {
        val raw = try { journal.readFully().decodeToString() } catch (_: java.io.FileNotFoundException) {
            if (journal.baseFile.exists()) throw IOException("Cannot read revocation")
            return null
        }
        val obj = JSONObject(raw)
        val device = obj.getJSONObject("selection").optJSONObject("device")?.id("_0")
        val change = DeviceRevocation(id, device, obj.getJSONObject("baseline"), UUID.fromString(obj.getString("operationID")))
        valid(change.command == raw)
        return change
    }

    suspend fun pending(): DeviceRevocation? = withContext(Dispatchers.IO) { gate.withLock { readPending() } }

    /** Persist the confirmed scope before the first network write. Only the same operation may be retried. */
    suspend fun enqueue(change: DeviceRevocation) = withContext(Dispatchers.IO) {
        require(change.account == id)
        gate.withLock {
            val prior = readPending()
            if (prior != null) {
                check(prior.command == change.command)
                return@withLock
            }
            val output = journal.startWrite()
            try {
                output.write(change.command.encodeToByteArray())
                journal.finishWrite(output)
            } catch (failure: Throwable) {
                journal.failWrite(output)
                throw failure
            }
            check(readPending()?.command == change.command)
        }
    }

    suspend fun list(pageSize: Int = 50): List<DeviceSession> {
        require(pageSize in 1..100)
        val result = linkedMapOf<UUID, DeviceSession>()
        val seen = hashSetOf<String>()
        var cursor = ""
        do {
            valid(seen.add(cursor))
            val suffix = if (cursor.isEmpty()) "" else "&cursor=" + URLEncoder.encode(cursor, "UTF-8")
            val page = request("/api/devices?page_size=$pageSize$suffix", null)
            val items = page.getJSONArray("sessions")
            valid(items.length() <= pageSize)
            for (i in 0 until items.length()) {
                val row = items.getJSONObject(i)
                val device = UUID.fromString(row.getString("deviceID"))
                val current = row.getBoolean("isCurrentDevice")
                valid(current == (device == id.device) && device !in result)
                result[device] = DeviceSession(device, row.getString("deviceName"), row.getString("platform"),
                    current, row.getLong("createdAtMilliseconds"), row.getLong("lastActiveAtMilliseconds"))
            }
            cursor = if (page.isNull("nextCursor")) "" else page.getString("nextCursor")
            valid(cursor.length <= 4096 && (cursor.isEmpty() || items.length() > 0))
        } while (cursor.isNotEmpty())
        return result.values.toList()
    }

    suspend fun prepare(device: UUID): DeviceRevocation {
        require(device != id.device)
        return DeviceRevocation(id, device, request("/api/devices/revocation-baseline", null))
    }

    suspend fun prepareAll(observed: Set<UUID>): DeviceRevocation? {
        require(observed.isNotEmpty() && id.device !in observed)
        val baseline = request("/api/devices/revocation-baseline", null)
        if (baseline.targets().toSet() != observed) return null
        return DeviceRevocation(id, null, baseline)
    }

    suspend fun revoke(change: DeviceRevocation, recover: Boolean = false): Boolean {
        if (!recover) enqueue(change)
        val result = resolve(change, recover)
        withContext(Dispatchers.IO) {
            gate.withLock {
                if (readPending()?.command == change.command) journal.delete()
            }
        }
        return result
    }

    private suspend fun resolve(change: DeviceRevocation, recover: Boolean): Boolean {
        require(change.account == id)
        val path = "/api/devices/remote-revocations/"
        val command = JSONObject(change.command)
        val expired = System.currentTimeMillis() >= change.expiresAt
        val result = if (recover || expired) request(path + "operations/recover",
            JSONObject().put("command", command).put("action", if (expired) "closeIfAbsent" else "query"))
            else request(path + "submit", command)
        valid(result.length() == 1)
        if (result.has("unresolved")) throw java.io.IOException("Revocation pending")
        if (result.has("fingerprintConflict")) return false
        val receipt = result.getJSONObject("receipt").getJSONObject("_0")
        valid(receipt.id("actorUserID") == id.user && receipt.id("currentDeviceID") == id.device &&
            receipt.targets() == change.targets && UUID.fromString(receipt.getString("operationID")) == change.operation &&
            receipt.getString("fingerprint") == change.proof && receipt.getLong("resolvedAtMilliseconds") > 0)
        val outcome = receipt.getJSONObject("outcome")
        valid(outcome.length() == 1 && (outcome.has("revoked") || outcome.has("closed") || outcome.has("rejected")))
        return outcome.has("revoked")
    }
}
