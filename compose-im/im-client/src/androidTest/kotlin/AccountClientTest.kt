package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.io.IOException
import java.net.URL
import java.util.UUID
import javax.net.ssl.HttpsURLConnection

class AccountClientTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = UUID.randomUUID().toString()
    private val user = UUID.randomUUID()
    private val secret = "im-revoke-v1." + "A".repeat(43)
    private var now = 1000L
    private val operations = java.util.concurrent.CopyOnWriteArrayList<String>()
    private val cleanups = mutableListOf<String>()
    private val refreshFailures = ArrayDeque<AccountFailure>()
    private var lost = false
    private var reject = false
    private var wrongEcho = false
    private var wrongUser = false
    private var offline = false

    private fun client(): AccountClient {
        val transport = AccountTransport { path, body ->
            when (path) {
                "/api/account-auth/password/assertion", "/api/account-auth/password/register" ->
                    JSONObject().put("accountAssertion", "test-assertion")
                "/api/device-credentials" -> {
                    val cancellation = JSONObject(body.getJSONObject("cancellation").toString())
                    assertEquals(body.getString("deviceID"), cancellation.getJSONObject("deviceID").getString("rawValue"))
                    if (wrongEcho) cancellation.put("operationID", UUID.randomUUID().toString())
                    credentials(body, "initial").put("registrationCancellation", cancellation)
                }
                "/api/device-credentials/refresh" -> {
                    operations.add(body.getString("operationID"))
                    refreshFailures.removeFirstOrNull()?.let { throw it }
                    if (lost) throw IOException("Simulated response loss")
                    if (reject) throw AccountFailure(401, null, null)
                    credentials(body, "rotated")
                }
                "/api/device-credentials/cancel-registration", "/api/device-credentials/revoke" -> {
                    cleanups.add(path + body.getString("operationID"))
                    if (offline) throw IOException("Offline")
                    JSONObject()
                }
                else -> error("Unknown route")
            }
        }
        return AccountClient(CredentialVault(context, name), transport, RealtimeConnection("localhost", 443)) { now }
    }

    private fun credentials(body: JSONObject, token: String) = JSONObject()
        .put("userID", (if (wrongUser) UUID.randomUUID() else user).toString())
        .put("deviceID", body.getString("deviceID"))
        .put("accessToken", token).put("accessTokenExpiresAtMilliseconds", now + 10000)
        .put("refreshCredential", "private-refresh-material")
        .put("revocationCredential", secret).put("revocationCredentialExpiresAtMilliseconds", 900000)

    @Test fun clientVersionOnlyOnRegistration() {
        fun header(version: String?, path: String = "/api/device-credentials", method: String = "POST"): String? {
            val connection = URL("https://example.invalid$path").openConnection() as HttpsURLConnection
            try {
                connection.requestMethod = method
                connection.setRegistrationVersion(version)
                return connection.getRequestProperty("X-IM-Client-Version")
            } finally {
                connection.disconnect()
            }
        }
        assertEquals("2.0-beta+3", header("2.0-beta+3"))
        assertNull(header(null))
        assertNull(header("2.0\ninvalid"))
        assertNull(header("1".repeat(65)))
        assertNull(header("2.0", "/api/device-credentials/refresh"))
        assertNull(header("2.0", method = "GET"))
    }

    @Test fun restartAndCoalescedRefresh() = runBlocking {
        val first = client()
        assertNull(first.restore())
        val id = first.signIn("reader", "fixture-password", Registration("@Test", "测试"))
        assertEquals(user, id.user)
        val bytes = File(context.noBackupFilesDir, "im.account.v1.$name").readBytes().decodeToString()
        assertFalse(bytes.contains("private-refresh-material"))
        assertFalse(bytes.contains("fixture-password"))
        now += 20000
        lost = true
        assertTrue(runCatching { first.token(id) }.exceptionOrNull() is IOException)
        lost = false
        val second = client()
        assertEquals(id, second.restore())
        val results = List(8) { async { second.token(id) } }.awaitAll()
        assertEquals(List(8) { "rotated" }, results)
        assertEquals(2, operations.size)
        assertEquals(1, operations.distinct().size)
        assertEquals("rotated", second.token(id, "initial"))
        assertEquals(2, operations.size)
    }

    @Test fun realtimeRetriesTransientRefreshWithoutReplacingPendingMessage() = runBlocking {
        val account = client()
        val id = account.signIn("reader", "fixture-password")
        val queue = MessageOutbox(context, id)
        val pending = queue.enqueue(UUID.randomUUID(), "断网期间的消息")
        now += 20000
        refreshFailures.add(AccountFailure(503, 2, null))
        refreshFailures.add(AccountFailure(429, null, null))
        // A permanent rejection must terminate the loop without attempting a gateway connection.
        refreshFailures.add(AccountFailure(409, null, null))
        val started = android.os.SystemClock.elapsedRealtime()
        val failure = runCatching {
            withTimeout(10000) { account.maintainRealtime { error("Unexpected authentication") } }
        }.exceptionOrNull()
        assertEquals(409, (failure as? AccountFailure)?.status)
        assertTrue(android.os.SystemClock.elapsedRealtime() - started >= 2000)
        assertEquals(3, operations.size)
        assertEquals(1, operations.distinct().size)
        val reopened = client()
        assertEquals(id, reopened.restore())
        assertEquals("rotated", reopened.token(id))
        assertEquals(1, operations.distinct().size)
        assertEquals(listOf(pending), MessageOutbox(context, id).pending())
    }

    @Test fun oneShotConnectionReturnsRateLimitToCaller() = runBlocking {
        val account = client()
        val id = account.signIn("reader", "fixture-password")
        now += 20000
        val limit = AccountFailure(429, 60, null)
        refreshFailures.add(limit)
        val failure = runCatching {
            withTimeout(3000) { account.withRealtime { error("Unexpected connection") } }
        }.exceptionOrNull()
        assertSame(limit, failure)
        assertEquals(1, operations.size)
        assertEquals(id, account.identity.value)
    }

    @Test fun logoutDuringRefreshDelayStopsOldSession() = runBlocking {
        val account = client()
        account.signIn("reader", "fixture-password")
        now += 20000
        refreshFailures.add(AccountFailure(503, 1, null))
        val session = async {
            runCatching { account.maintainRealtime { error("Unexpected connection") } }.exceptionOrNull()
        }
        withTimeout(3000) {
            while (operations.isEmpty()) delay(10)
            account.signOut()
            assertTrue(session.await() is CancellationException)
        }
        assertEquals(1, operations.size)
        assertNull(account.identity.value)
    }

    @Test fun terminalRejectionAndCleanup() = runBlocking {
        val client = client()
        val id = client.signIn("reader", "fixture-password")
        reject = true
        assertTrue(runCatching { client.token(id, "initial") }.exceptionOrNull() is AccountFailure)
        assertNull(client.identity.value)
        assertTrue(client.sessionRejected)
        val restored = client()
        assertNull(restored.restore())
        assertTrue(restored.sessionRejected)
        restored.retryCleanup()
        assertTrue(restored.sessionRejected)
        restored.signIn("reader", "fixture-password")
        assertFalse(restored.sessionRejected)
        assertEquals(1, cleanups.size)
    }

    @Test fun forbiddenRefreshEndsSessionButUnavailableServiceDoesNot() = runBlocking {
        val client = client()
        val id = client.signIn("reader", "fixture-password")
        refreshFailures.add(AccountFailure(503, null, null))
        refreshFailures.add(AccountFailure(403, null, null))
        assertEquals(503, (runCatching { client.token(id, "initial") }.exceptionOrNull() as AccountFailure).status)
        assertEquals(id, client.identity.value)
        assertFalse(client.sessionRejected)
        assertEquals(403, (runCatching { client.token(id, "initial") }.exceptionOrNull() as AccountFailure).status)
        assertNull(client.identity.value)
        assertTrue(client.sessionRejected)
        assertEquals(1, operations.distinct().size)
    }

    @Test fun offlineLogoutAndAccountSwitch() = runBlocking {
        val first = client()
        val id = first.signIn("reader", "fixture-password")
        offline = true
        assertTrue(runCatching { first.signOut() }.exceptionOrNull() is IOException)
        assertNull(first.identity.value)
        assertFalse(first.sessionRejected)
        offline = false
        val second = client()
        assertNull(second.restore())
        wrongUser = true
        val next = second.signIn("other", "fixture-password")
        assertNotEquals(id.user, next.user)
        assertNotEquals(id.device, next.device)
        assertEquals(2, cleanups.size)
        assertEquals(cleanups.first(), cleanups.last())
        assertTrue(runCatching { second.token(id) }.isFailure)
    }

    @Test fun mismatchedRegistrationNeverActivates() = runBlocking {
        wrongEcho = true
        assertTrue(runCatching { client().signIn("reader", "fixture-password") }.isFailure)
        val restored = client()
        assertNull(restored.restore())
        restored.retryCleanup()
        assertEquals(2, cleanups.size)
    }

    @Test fun refreshCannotSwitchIdentity() = runBlocking {
        val client = client()
        val id = client.signIn("reader", "fixture-password")
        wrongUser = true
        assertTrue(runCatching { client.token(id, "initial") }.isFailure)
        assertEquals(id, client().restore())
    }
}
