package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class InvitationTest {
    private val directory = InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir
    private val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val room = UUID.randomUUID()

    @Test fun onlyAcceptExactInviteLinksAndBoundedCommands() {
        val token = "b".repeat(43)
        val url = "iim://group-invite?token=$token"
        assertEquals(url, InviteSecret.parse(token).shareUrl())
        assertEquals(url, InviteSecret.parse(" $url\n").shareUrl())
        assertFalse(InviteSecret.parse(url).toString().contains(token))
        for (bad in listOf(token.drop(1), "$url&token=$token", "$url#x", "https://group-invite?token=$token",
            "iim://evil@group-invite?token=$token")) {
            assertThrows(IllegalArgumentException::class.java) { InviteSecret.parse(bad) }
        }
        assertThrows(IllegalArgumentException::class.java) { InviteAction.Create(1, 299) }
        assertThrows(IllegalArgumentException::class.java) { InviteAction.Create(1, uses = 1001) }
        assertThrows(IllegalArgumentException::class.java) { InviteAction.Submit(room, InviteSecret.parse(url), "好".repeat(167)) }
    }

    @Test fun malformedPagesCannotCrossRoomsOrLoop() = runBlocking {
        val row = JSONObject().put("request_id", UUID.randomUUID()).put("invite_id", UUID.randomUUID())
            .put("room_id", room).put("applicant_user_id", owner.user).put("created_at_ms", 20).put("state", "pending")
        val page = JSONObject().put("items", JSONArray().put(row))
        val api = Invitations(owner, directory) { _, _ -> page }
        assertEquals(owner.user, api.requests(room).requests.single().applicant)
        assertTrue(runCatching { api.requests(UUID.randomUUID()) }.isFailure)
        page.put("next_cursor", "page")
        assertTrue(runCatching { api.requests(room, "page") }.isFailure)
        page.getJSONArray("items").put(row)
        assertTrue(runCatching { api.requests(room) }.isFailure)
    }

    @Test fun recoveryNeverSubmitsOrLeaksTheBearer() = runBlocking {
        val secret = InviteSecret.parse("x".repeat(43))
        val command = InviteCommand(room, InviteAction.Submit(UUID.randomUUID(), secret, "hello"))
        val broken = Invitations(owner, directory) { path, _ ->
            check(path.endsWith("/admissions"))
            throw IOException()
        }
        assertTrue(runCatching { broken.apply(command, secret) }.exceptionOrNull() is IOException)
        val after = Invitations(owner, directory) { path, body ->
            check(path.endsWith("/operations/recover"))
            check(body != null && !body.toString().contains(secret.raw) && !body.has("secretAuthorization"))
            JSONObject().put("fingerprintConflict", JSONObject())
        }
        val pending = after.pending().single()
        assertTrue(runCatching { after.reconcile(pending) }.exceptionOrNull() is IOException)
        assertEquals(command.operation, after.pending().single().operation)
        assertTrue(Invitations(owner.copy(device = UUID.randomUUID()), directory) { _, _ -> error("network") }.pending().isEmpty())
    }
}
