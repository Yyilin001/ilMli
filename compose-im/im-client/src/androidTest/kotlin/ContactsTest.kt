package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ContactsTest {
    @Test fun expiredNameIsClosedWithoutSubmittingAndNeedsExplicitReplacement() = runBlocking {
        val root = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        var clock = System.currentTimeMillis()
        var fail = true
        val aliases = ContactAliases(id) { method, _, body ->
            assertEquals("POST", method)
            val query = checkNotNull(body)
            assertEquals("closeIfAbsent", query.getString("action"))
            if (fail) throw java.io.IOException("Interrupted closure")
            val receipt = query.put("outcome", JSONObject().put("closed", JSONObject())).put("resolvedAtMilliseconds", clock)
            JSONObject().put("receipt", JSONObject().put("_0", receipt))
        }
        val names = GroupNicknames(id) { _, _, _ -> error("unexpected group write") }
        fun queue() = NameEdits(id, root, aliases, names) { clock }
        val target = NameTarget(NameKind.ALIAS, UUID.randomUUID())
        val base = NameBaseline(target, id.user, 7L, "old")
        val original = queue().enqueue(base, "draft")
        assertTrue(runCatching { queue().enqueue(base, "other") }.isFailure)
        assertFalse(queue().discard(original))
        clock = original.deadline
        assertTrue(runCatching { queue().execute(original, retry = true) }.exceptionOrNull() is java.io.IOException)
        assertEquals(original, queue().pending().single())
        fail = false
        assertNull(queue().execute(original, retry = true))
        val expired = queue().pending().single()
        assertEquals(original.copy(phase = NamePhase.EXPIRED), expired)
        val replacement = queue().enqueue(base.copy(revision = 8), expired.draft, expired.operation)
        assertNotEquals(original.operation, replacement.operation)
        assertFalse(queue().discard(expired))
        assertEquals(replacement, queue().pending().single())
        fail = true
        assertTrue(runCatching { queue().execute(replacement, close = true) }.exceptionOrNull() is java.io.IOException)
        val closing = queue().pending().single()
        assertEquals(NamePhase.CLOSING, closing.phase)
        fail = false
        assertNull(queue().execute(closing, retry = true))
        assertTrue(queue().pending().isEmpty())
    }

    @Test fun aliasAndNicknameUseSameNormalizedByteLimit() {
        val owner = UUID.randomUUID()
        val alias = AliasSnapshot(owner, UUID.randomUUID(), 1, "old")
        val nickname = NicknameSnapshot(owner, UUID.randomUUID(), 1, "old")
        val boundary = "群".repeat(26) + "é"
        val input = " " + "群".repeat(26) + "e\u0301 "
        assertTrue(isValidProfileNameEdit(input))
        assertEquals(boundary, AliasChange(alias, input).name)
        assertEquals(boundary, NicknameChange(nickname, input).name)
        for (value in listOf("", "  ")) {
            assertTrue(isValidProfileNameEdit(value))
            assertNull(AliasChange(alias, value).name)
            assertNull(NicknameChange(nickname, value).name)
        }
        for (value in listOf(boundary + "a", "a\nb", "a\u200bb", "\ud800")) {
            assertFalse(isValidProfileNameEdit(value))
            assertTrue(runCatching { AliasChange(alias, value) }.isFailure)
            assertTrue(runCatching { NicknameChange(nickname, value) }.isFailure)
        }
    }

    @Test fun directProfilesRespectRoomAuthorityBudgetAndContext() = runBlocking {
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val rooms = List(17) { UUID.randomUUID() to UUID.randomUUID() }.toMap()
        val batches = mutableListOf<Int>()
        var wrongScope = false
        val profiles = Profiles(id) { _, body ->
            val keys = checkNotNull(body).getJSONArray("keys")
            batches.add(keys.length())
            val results = org.json.JSONArray()
            for (index in 0 until keys.length()) {
                val key = keys.getJSONObject(index)
                assertTrue(key.getJSONObject("context").has("directConversation"))
                if (wrongScope) key.put("context", JSONObject().put("relationship", JSONObject()))
                results.put(JSONObject().put("retryable", JSONObject().put("_0", key)))
            }
            JSONObject().put("results", results).put("serverNowUnixMilliseconds", System.currentTimeMillis())
        }
        assertEquals(rooms.keys, profiles.directConversations(rooms).keys)
        assertEquals(listOf(8, 8, 1), batches)
        wrongScope = true
        val error = runCatching { profiles.directConversations(rooms) }.exceptionOrNull()
        assertTrue(error is com.composeim.protocol.InvalidFrame)
    }

    @Test fun invalidAppliedReceiptRetainsOriginalCommand() = runBlocking {
        val root = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        for (action in listOf(ContactAction.BLOCK, ContactAction.UNBLOCK, ContactAction.REMOVE)) {
            val before = System.currentTimeMillis()
            val command = ContactCommand(id.user, UUID.randomUUID(), action, 7)
            val now = System.currentTimeMillis()
            val limit = if (action == ContactAction.REMOVE) 600_000L else 120_000L
            assertTrue(command.deadline in (before + 1)..(now + limit))
            val correct = if (action == ContactAction.REMOVE) "none" else action == ContactAction.BLOCK
            val key = if (action == ContactAction.REMOVE) "state" else "isBlocked"
            val applied = JSONObject().put("revision", 8)
                .put(key, if (action == ContactAction.REMOVE) "accepted" else action != ContactAction.BLOCK)
            val contacts = Contacts(id, root) { _, _ ->
                val result = JSONObject().put(command.kind, applied)
                val outcome = JSONObject().put("applied", JSONObject().put("_0", result))
                val receipt = command.proof().put("resolvedAtMilliseconds", now).put("outcome", outcome)
                JSONObject().put("receipt", JSONObject().put("_0", receipt))
            }
            suspend fun expectMismatch() {
                val error = runCatching { contacts.change(command) }.exceptionOrNull()
                assertTrue(error is com.composeim.protocol.InvalidFrame)
                assertEquals(command, contacts.pending().single())
            }
            expectMismatch()
            applied.put(key, correct).put("revision", 9)
            expectMismatch()
            applied.put("revision", 8)
            contacts.change(command)
            assertTrue(contacts.pending().isEmpty())
        }
    }

    @Test fun cancelledOpenResumesByProofWithoutResubmitting() = runBlocking {
        val root = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val room = UUID.randomUUID()
        val command = ContactCommand(id.user, UUID.randomUUID(), null, 0)
        val sender = Contacts(id, root) { path, _ ->
            assertTrue(path.endsWith("/submit"))
            throw CancellationException("response lost")
        }
        val lost = runCatching { sender.openDirectRoom(command) }
        assertTrue(lost.exceptionOrNull() is CancellationException)
        val receiver = Contacts(id, root) { path, body ->
            assertTrue(path.endsWith("/recover"))
            assertEquals("query", body!!.getString("action"))
            val opened = JSONObject().put("roomID", JSONObject().put("rawValue", room.toString()))
                .put("createdAtMilliseconds", 10)
            val proof = command.proof().put("resolvedAtMilliseconds", 20)
                .put("outcome", JSONObject().put("opened", opened))
            JSONObject().put("receipt", JSONObject().put("_0", proof))
        }
        assertEquals(command, receiver.pending().single())
        assertEquals(room, receiver.openDirectRoom(command))
        assertTrue(sender.pending().isEmpty())
    }
}
