package com.composeim.client

import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.network.RealtimeConnection
import java.io.IOException
import java.net.URL
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeTrue
import org.junit.Test

class PushEndpointsTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val owner = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val directory = context.cacheDir.resolve("push-${owner.device}")
    private fun registration() = PushRegistration("fixture", PushEnvironment.DEVELOPMENT, UUID.randomUUID().toString())

    @Test fun responseLossRotationAndWithdrawal() = runBlocking {
        val claims = mutableListOf<String>()
        val writes = mutableListOf<JSONObject>()
        val token = registration()
        assertFalse(token.toString().contains(token.token))
        fun writer() = PushEndpoints(owner, directory) { method, _, body ->
            when (method) {
                "GET" -> JSONObject().put("epoch", 8)
                "POST" -> {
                    claims.add(body!!.getString("requestID"))
                    assertEquals(8, body.getInt("expectedEpoch"))
                    if (claims.size == 1) throw IOException()
                    JSONObject().put("epoch", 9)
                }
                else -> {
                    writes.add(body!!)
                    if (writes.size == 1) throw IOException()
                    JSONObject()
                }
            }
        }
        try {
            assertTrue(runCatching { writer().publish(token) }.exceptionOrNull() is IOException)
            assertFalse(directory.listFiles()!!.single().readText().contains(token.token))
            val current = writer()
            assertTrue(runCatching { current.publish(token) }.exceptionOrNull() is IOException)
            current.publish(token)
            current.publish(registration())
            current.publish(null)
            assertEquals(2, claims.size)
            assertEquals(claims.first(), claims.last())
            assertTrue(directory.listFiles()!!.isEmpty())
            assertEquals(listOf(1, 1, 2, 3), writes.map { it.getInt("revision") })
            assertEquals(writes.first().toString(), writes[1].toString())
            assertTrue(writes.all { it.getInt("epoch") == 9 })
            assertFalse(writes.last().getBoolean("enabled"))
            assertEquals(3, writes.last().length())
        } finally { directory.deleteRecursively() }
    }

    @Test fun disableCancelsBackoff() = runBlocking {
        val enabled = MutableStateFlow(true)
        val writes = mutableListOf<Boolean>()
        val channel = RemotePushChannel { id -> assertEquals(owner, id); flowOf(registration()) }
        val endpoint = PushEndpoints(owner, directory) { method, _, body ->
            when (method) {
                "GET" -> JSONObject().put("epoch", 0)
                "POST" -> JSONObject().put("epoch", 1)
                else -> {
                    writes.add(body!!.getBoolean("enabled"))
                    if (writes.last()) throw AccountFailure(429, 60, null)
                    JSONObject()
                }
            }
        }
        try {
            withTimeout(5000) {
                endpoint.reconcile(channel, enabled).onEach {
                    if (it == PushStatus.WAITING) enabled.value = false
                }.first { it == PushStatus.OFF }
            }
            assertEquals(listOf(true, false), writes)
        } finally { directory.deleteRecursively() }
    }

    @Test fun reconnectReplaysSameRevisionAndStopsOnWithdrawal() = runBlocking {
        val token = registration()
        val writes = mutableListOf<Long>()
        var subscriptions = 0
        val channel = RemotePushChannel {
            flow {
                emit(token)
                if (++subscriptions == 1) throw IOException()
            }
        }
        val endpoint = PushEndpoints(owner, directory) { method, _, body ->
            when (method) {
                "GET" -> JSONObject().put("epoch", 0)
                "POST" -> JSONObject().put("epoch", 1)
                else -> {
                    writes.add(body!!.getLong("revision"))
                    JSONObject()
                }
            }
        }
        try {
            val enabled = MutableStateFlow(true)
            withTimeout(6000) {
                endpoint.reconcile(channel, enabled).onEach {
                    if (it == PushStatus.REGISTERED && subscriptions == 2) enabled.value = false
                }.first { it == PushStatus.OFF }
            }
            assertEquals(listOf(1L, 1L, 2L), writes)
        } finally { directory.deleteRecursively() }
    }

    @Test fun isolatedIntent() = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("loopbackCA"))
        val name = UUID.randomUUID().toString().replace("-", "").take(18)
        val account = AccountClient(CredentialVault(context, name),
            AccountHttp(URL("https://localhost:" + args.getString("accountPort")), fixtureHttpTrust(args)),
            RealtimeConnection("localhost", args.getString("gatewayPort")!!.toInt(), fixtureTrust(args)))
        val id = account.signIn("user_$name", UUID.randomUUID().toString(), Registration("im$name", "推送测试"))
        try {
            val old = account.pushEndpoints(id)
            old.publish(null)
            old.publish(null)
            val current = account.pushEndpoints(id)
            current.publish(null)
            val conflict = runCatching { old.publish(null) }.exceptionOrNull() as AccountFailure
            assertEquals(409, conflict.status)
            assertEquals("stale_intent", conflict.code)
            assertTrue(runCatching { old.publish(null) }.exceptionOrNull() is IllegalStateException)
            val unsupported = runCatching { current.publish(registration()) }.exceptionOrNull() as AccountFailure
            assertEquals(400, unsupported.status)
            current.publish(null)
        } finally { account.signOut() }
    }
}
