package com.composeim.network

import com.composeim.protocol.*
import com.composeim.protocol.generated.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.net.InetAddress
import java.security.KeyStore
import java.util.UUID
import javax.net.ssl.*

class RealtimeConnectionTest {
    private val user = UUID.randomUUID()
    private val device = UUID.randomUUID()
    private val codec = FrameCodec()
    private val tls = SSLContext.getInstance("TLSv1.3").apply {
        val password = "test-only".toCharArray()
        val store = KeyStore.getInstance("PKCS12")
        File("build/tls/loopback.p12").inputStream().use { store.load(it, password) }
        val keys = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm()).apply { init(store, password) }
        val trust = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).apply { init(store) }
        init(keys.keyManagers, trust.trustManagers, null)
    }

    private fun exchange(
        server: (SSLSocket) -> Unit,
        client: suspend (RealtimeConnection) -> Unit,
    ) = runBlocking {
        withTimeout(10000) {
            tls.serverSocketFactory.createServerSocket(0, 1, InetAddress.getByName("localhost")).use { listener ->
                listener.soTimeout = 5000
                val peer = async(Dispatchers.IO) {
                    (listener.accept() as SSLSocket).use {
                        it.soTimeout = 5000
                        it.startHandshake()
                        assertEquals("TLSv1.3", it.session.protocol)
                        server(it)
                    }
                }
                client(RealtimeConnection("localhost", listener.localPort, tls.socketFactory, 2000))
                peer.await()
            }
        }
    }

    private fun response(id: Long) = Envelope.newBuilder().setRequestId(id).setProtocolVersion(WIRE_VERSION)
    private fun bootstrap(peer: SSLSocket, identity: UUID = user) {
        val hello = codec.read(peer.inputStream)!!
        assertEquals(1L, hello.requestId)
        assertEquals(listOf(WIRE_VERSION), hello.clientHello.supportedProtocolVersionsList)
        assertEquals(device, hello.clientHello.deviceId.wireUuid())
        val selected = ServerHello.newBuilder().setSelectedProtocolVersion(WIRE_VERSION)
            .setSelectedCapabilityProfile("base").setSelectedFrameCompressionValue(1)
            .setSupportsMessageSendOperations(true).setMaximumMessageSendPayloadBytes(MAX_SEND_PAYLOAD)
            .setServerTimeMs(System.currentTimeMillis())
        peer.outputStream.write(codec.encode(response(1).setServerHello(selected).build()))
        val auth = codec.read(peer.inputStream)!!
        assertTrue(auth.authenticate.presencePublicationSuppressed)
        assertEquals("fixture", auth.authenticate.accessToken)
        val accepted = Authenticated.newBuilder().setUserId(identity.wireBytes()).setDeviceId(device.wireBytes())
            .setSelectedCapabilityProfile("base").setSelectedFrameCompressionValue(1)
            .setSupportsMessageSendOperations(true).setMaximumMessageSendPayloadBytes(MAX_SEND_PAYLOAD)
        peer.outputStream.write(codec.encode(response(2).setAuthenticated(accepted).build()))
    }

    @Test fun concurrentRepliesAndPush() = exchange({ peer ->
        bootstrap(peer)
        val requests = List(2) { codec.read(peer.inputStream)!! }
        peer.outputStream.write(codec.encode(response(0).setSyncAvailable(SyncAvailable.newBuilder().setEventId(9)).build()))
        for (request in requests.reversed()) {
            val ack = HeartbeatAck.newBuilder().setServerTimeMs(request.heartbeat.clientTimeMs + 1)
            peer.outputStream.write(codec.encode(response(request.requestId).setHeartbeatAck(ack).build()))
        }
        assertEquals(-1, peer.inputStream.read())
    }) { connection ->
        connection.withSession(user, device, "fixture") { session ->
            assertTrue(session.info.zlib)
            assertEquals(MAX_SEND_PAYLOAD, session.info.maximumSendBytes)
            coroutineScope {
                val first = async { session.heartbeat(41) }
                val second = async { session.heartbeat(51) }
                assertEquals(9L, session.pushes.first().syncAvailable.eventId)
                assertEquals(42L, first.await().serverTimeMs)
                assertEquals(52L, second.await().serverTimeMs)
            }
        }
    }

    @Test fun rejectsAccountSwitch() = exchange({ peer -> bootstrap(peer, UUID.randomUUID()) }) { connection ->
        val error = runCatching { connection.withSession(user, device, "fixture") { fail() } }.exceptionOrNull()
        assertTrue(error.toString(), error is InvalidFrame)
    }

    @Test fun stalledHeartbeatEndsSession() = exchange({ peer ->
        bootstrap(peer)
        assertTrue(checkNotNull(codec.read(peer.inputStream)).hasHeartbeat())
        assertEquals(-1, peer.inputStream.read())
    }) { connection ->
        val result = runCatching { connection.withSession(user, device, "fixture") { it.heartbeat() } }
        assertTrue(result.exceptionOrNull() is java.io.IOException)
    }

    @Test fun cancellationClosesBlockedReader() = exchange({ peer ->
        bootstrap(peer)
        assertEquals(-1, peer.inputStream.read())
    }) { connection ->
        val ready = CompletableDeferred<Unit>()
        coroutineScope {
            val job = launch {
                connection.withSession(user, device, "fixture") { ready.complete(Unit); awaitCancellation() }
            }
            ready.await()
            job.cancelAndJoin()
        }
    }
}
