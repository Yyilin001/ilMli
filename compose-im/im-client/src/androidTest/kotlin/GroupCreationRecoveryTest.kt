package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.protocol.InvalidFrame
import java.io.IOException
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class GroupCreationRecoveryTest {
    private val directory = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
    private val id = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val group = GroupCreation(id.user, "分批创建", List(513) { UUID.randomUUID() })
    private val room = UUID.randomUUID()
    private fun api(request: (String, JSONObject) -> JSONObject) = GroupCreations(id, directory,
        Groups(id) { path, body -> request(path.substringAfterLast('/'), body) })
    private fun variant(key: String, value: JSONObject) = JSONObject().put(key, JSONObject().put("_0", value))
    private fun proof(bytes: ByteArray) = JSONObject().put("version", 1)
        .put("digest", Base64.getEncoder().encodeToString(bytes))
    private fun UUID.reference() = JSONObject().put("rawValue", toString().uppercase())
    private fun prefix(count: Int) = operationDigest("groupRoom", mapOf(
        "schema" to "audience-prefix-v1", "members" to group.members.take(count).map(UUID::toString)))
    private fun identity(): JSONObject {
        val digest = operationDigest("groupRoom", mapOf(
            "identity" to "${id.user.toString().uppercase()}/account/${id.user.toString().uppercase()}/groupRoom/${group.operation.toString().uppercase()}",
            "title" to group.title, "capacity" to group.capacity, "memberCount" to 513L,
            "audience" to prefix(513), "deadline" to group.deadline))
        return JSONObject().put("identity", group.intent().getJSONObject("identity")).put("fingerprint", proof(digest))
    }
    private fun progress(offset: Int, proposed: UUID = room, digest: ByteArray = prefix(offset)) =
        variant("progress", identity().put("roomID", proposed.reference()).put("phase", "staging")
            .put("acceptedMemberCount", offset).put("acceptedPrefixDigest", proof(digest)).put("copiedMemberCount", 0))
    private fun receipt(proposed: UUID = room, count: Number = 514): JSONObject {
        val created = JSONObject().put("title", group.title).put("memberCount", count)
            .put("capacityClass", group.capacity).put("roomID", proposed.reference())
        return variant("receipt", identity().put("resolvedAtMilliseconds", 11)
            .put("outcome", JSONObject().put("created", created)))
    }

    @Test fun resumeOnlyMissingPages() = runBlocking {
        val initial = api { action, body ->
            when (action) {
                "recover" -> JSONObject().put("unresolved", JSONObject())
                "begin" -> progress(0)
                "append" -> {
                    assertEquals(0, body.getInt("offset"))
                    assertEquals(512, body.getJSONArray("memberUserIDs").length())
                    throw IOException("lost response after 512 members")
                }
                else -> error(action)
            }
        }
        initial.enqueue(group)
        assertTrue(runCatching { initial.resume(group.operation) }.exceptionOrNull() is IOException)
        assertTrue(runCatching { initial.enqueue(GroupCreation(id.user, "另一个群", emptyList())) }.isFailure)
        assertEquals(group.members, initial.pending()?.command?.members)
        val calls = mutableListOf<String>()
        val restarted = api { action, body ->
            calls.add(action)
            when (action) {
                "recover" -> progress(512)
                "append" -> {
                    assertEquals(512, body.getInt("offset"))
                    assertEquals(1, body.getJSONArray("memberUserIDs").length())
                    progress(513)
                }
                "finalize" -> receipt()
                else -> error(action)
            }
        }
        assertEquals(room, restarted.resume(group.operation))
        assertEquals(listOf("recover", "append", "finalize"), calls)
        assertNull(initial.pending())
    }

    @Test fun mismatchedProofCannotSettleAndCancellationCanRaceCommit() = runBlocking {
        val first = api { action, _ -> if (action == "recover") progress(512) else throw IOException() }
        first.enqueue(group)
        assertTrue(runCatching { first.resume(group.operation) }.exceptionOrNull() is IOException)
        val other = UUID.randomUUID()
        for (bad in listOf(progress(0), JSONObject().put("unresolved", JSONObject()), progress(512, digest = prefix(0)), progress(512, other), receipt(other), receipt(count = 514.2))) {
            val restarted = api { action, _ -> check(action == "recover"); bad }
            assertTrue(runCatching { restarted.resume(group.operation) }.exceptionOrNull() is InvalidFrame)
            assertEquals(group.operation, restarted.pending()?.command?.operation)
        }
        first.cancel(group.operation)
        val closing = api { action, body ->
            assertEquals("recover", action)
            assertEquals("closeIfAbsent", body.getString("action"))
            receipt()
        }
        assertEquals(room, closing.resume(group.operation))
        assertNull(first.pending())
    }
}
