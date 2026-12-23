package com.composeim.network

import com.composeim.protocol.*
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.EOFException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory

data class SessionInfo(
    val user: UUID,
    val device: UUID,
    val serverTimeMillis: Long,
    val zlib: Boolean,
    val maximumSendBytes: Int,
    val authorStream: UUID?,
)

class ServerFailure(
    val code: String,
    val retryable: Boolean,
    val retryAfterSeconds: Long,
    val currentRevision: ULong,
) : IOException("Realtime request rejected")

private fun Envelope.checked(id: Long, expected: Set<BodyCase>): Envelope {
    if (requestId != id || protocolVersion != WIRE_VERSION) throw InvalidFrame("Unexpected response identity")
    if (hasError()) throw ServerFailure(
        error.code, error.retryable, error.retryAfterSeconds.toUInt().toLong(), error.currentRevision.toULong()
    )
    if (bodyCase !in expected) throw InvalidFrame("Unexpected response type")
    return this
}

private val pushTypes = setOf(
    BodyCase.REALTIME_COVERAGE, BodyCase.AUTHOR_PRESENTATION_DELTA, BodyCase.SYNC_AVAILABLE,
    BodyCase.GROUP_EVENT_AVAILABLE, BodyCase.ACCOUNT_ROOM_RESYNC_REQUIRED, BodyCase.PRESENCE_CHANGED,
    BodyCase.TYPING_STATE_CHANGED, BodyCase.CALL_INCOMING, BodyCase.CALL_ACCEPTED, BodyCase.CALL_ENDED,
    BodyCase.CALL_DISMISSED, BodyCase.CALL_MEDIA_UPGRADE_REQUESTED, BodyCase.CALL_MEDIA_UPGRADE_RESPONDED,
    BodyCase.CALL_MEDIA_DOWNGRADED,
)

/** One authenticated socket generation. The account owner consumes pushes and owns the session lifetime. */
class RealtimeSession internal constructor(
    val info: SessionInfo,
    private val input: InputStream,
    private val output: OutputStream,
    private val timeoutMillis: Long,
    private val disconnect: () -> Unit,
) {
    private val codec = FrameCodec(info.zlib, info.maximumSendBytes)
    private val ids = AtomicLong(2)
    private val writes = Mutex()
    private val pending = ConcurrentHashMap<Long, CompletableDeferred<Envelope>>()
    private val events = Channel<Envelope>(64)
    val pushes = events.receiveAsFlow()

    internal fun readLoop() {
        try {
            while (true) {
                val frame = codec.read(input) ?: throw EOFException("Realtime connection closed")
                if (frame.requestId == 0L) {
                    if (frame.bodyCase !in pushTypes || (frame.hasAuthorPresentationDelta() && info.authorStream == null))
                        throw InvalidFrame("Unexpected server notification")
                    if (events.trySend(frame).isFailure) throw IOException("Push consumer fell behind")
                } else {
                    val waiter = pending.remove(frame.requestId) ?: throw InvalidFrame("Unknown request ID")
                    waiter.complete(frame)
                }
            }
        } finally {
            events.cancel()
            pending.values.forEach { it.completeExceptionally(EOFException("Session ended")) }
            pending.clear()
        }
    }

    suspend fun request(body: Envelope, expected: BodyCase, vararg alternatives: BodyCase): Envelope {
        val accepted = setOf(expected, *alternatives)
        require(body.requestId == 0L && !body.hasClientHello() && !body.hasAuthenticate())
        if (body.bodyCase.number in 127..129 && info.maximumSendBytes == 0)
            throw InvalidFrame("Send operations not negotiated")
        val id = ids.incrementAndGet()
        val wire = codec.encode(body.toBuilder().setRequestId(id).setProtocolVersion(WIRE_VERSION).build())
        val result = CompletableDeferred<Envelope>()
        try {
            return withTimeoutOrNull(timeoutMillis) {
                writes.withLock {
                    currentCoroutineContext().ensureActive()
                    if (pending.size >= 256) throw IOException("Too many in-flight requests")
                    pending[id] = result
                    // A coroutine timeout alone cannot interrupt an in-progress socket write.
                    val watchdog = launch(Dispatchers.IO, start = CoroutineStart.UNDISPATCHED) {
                        try { awaitCancellation() } finally {
                            if (!this@withTimeoutOrNull.isActive) disconnect()
                        }
                    }
                    try {
                        withContext(Dispatchers.IO) {
                            output.write(wire)
                            output.flush()
                        }
                    } finally {
                        watchdog.cancel()
                    }
                }
                result.await().checked(id, accepted)
            } ?: throw SocketTimeoutException("Request timed out")
        } catch (e: ServerFailure) {
            throw e
        } catch (e: Exception) {
            // End the generation on an ambiguous write. A late response cannot enter a new session.
            if (pending.containsKey(id) || e is InvalidFrame) disconnect()
            throw e
        } finally {
            pending.remove(id)
        }
    }

    suspend fun heartbeat(now: Long = System.currentTimeMillis()): HeartbeatAck {
        val body = Envelope.newBuilder().setHeartbeat(Heartbeat.newBuilder().setClientTimeMs(now)).build()
        return request(body, BodyCase.HEARTBEAT_ACK).heartbeatAck
    }
}

class RealtimeConnection(
    private val host: String,
    private val port: Int,
    private val factory: SSLSocketFactory = SSLSocketFactory.getDefault() as SSLSocketFactory,
    private val timeoutMillis: Int = 20000,
) {
    init { require(host.isNotBlank() && port in 1..65535 && timeoutMillis > 0) }

    suspend fun <T> withSession(
        user: UUID,
        device: UUID,
        accessToken: String,
        authorDeltas: Boolean = false,
        block: suspend (RealtimeSession) -> T,
    ): T = coroutineScope {
        require(accessToken.isNotBlank())
        val socket = Socket()
        // Closing the underlying socket interrupts blocking TLS reads on parent cancellation.
        val closer = launch(Dispatchers.IO, start = CoroutineStart.UNDISPATCHED) {
            try { awaitCancellation() } finally { socket.close() }
        }
        try {
            val (tls, info) = withContext(Dispatchers.IO) {
                val deadline = launch { delay(timeoutMillis.toLong()); socket.close() }
                try {
                    socket.connect(InetSocketAddress(host, port), timeoutMillis)
                    val tls = factory.createSocket(socket, host, port, true) as SSLSocket
                    tls.soTimeout = timeoutMillis
                    tls.enabledProtocols = arrayOf("TLSv1.3")
                    tls.sslParameters = tls.sslParameters.apply { endpointIdentificationAlgorithm = "HTTPS" }
                    tls.startHandshake()
                    val info = authenticate(tls.inputStream, tls.outputStream, user, device, accessToken, authorDeltas)
                    tls.soTimeout = 0
                    tls to info
                } finally {
                    deadline.cancel()
                }
            }
            val session = RealtimeSession(info, tls.inputStream.buffered(), tls.outputStream, timeoutMillis.toLong()) {
                socket.close()
            }
            val reader = launch(Dispatchers.IO) {
                try { session.readLoop() } catch (e: IOException) { if (isActive) throw e }
            }
            try {
                block(session)
            } finally {
                reader.cancel()
            }
        } finally {
            closer.cancel()
        }
    }

    private fun authenticate(
        input: InputStream, output: OutputStream, user: UUID, device: UUID, token: String, authorDeltas: Boolean,
    ): SessionInfo {
        val codec = FrameCodec()
        fun exchange(request: Envelope, expected: BodyCase): Envelope {
            output.write(codec.encode(request))
            output.flush()
            return (codec.read(input) ?: throw EOFException()).checked(request.requestId, setOf(expected))
        }
        val id = device.wireBytes()
        val hello = ClientHello.newBuilder().addSupportedProtocolVersions(WIRE_VERSION)
            .addSupportedCapabilityProfiles("base").setDeviceId(id)
            .addSupportedFrameCompressions(FrameCompression.FRAME_COMPRESSION_ZLIB)
            .setSupportsMessageSendOperations(true).setSupportsAuthorPresentationDelta(authorDeltas)
        val selected = exchange(Envelope.newBuilder().setRequestId(1).setClientHello(hello).build(),
            BodyCase.SERVER_HELLO).serverHello
        if (selected.selectedProtocolVersion != WIRE_VERSION || selected.selectedCapabilityProfile != "base" ||
            selected.selectedFrameCompressionValue !in 0..1 || selected.serverTimeMs <= 0)
            throw InvalidFrame("Invalid server negotiation")
        val stream = if (selected.authorPresentationStreamId.isEmpty) null else {
            if (!authorDeltas) throw InvalidFrame("Unexpected author stream")
            selected.authorPresentationStreamId.wireUuid()
        }
        val auth = Authenticate.newBuilder().setDeviceId(id).setAccessToken(token).setPresencePublicationSuppressed(true)
        val result = exchange(Envelope.newBuilder().setProtocolVersion(WIRE_VERSION).setRequestId(2)
            .setAuthenticate(auth).build(), BodyCase.AUTHENTICATED).authenticated
        if (result.userId.wireUuid() != user || result.deviceId != id ||
            result.selectedCapabilityProfile != selected.selectedCapabilityProfile ||
            result.selectedFrameCompressionValue != selected.selectedFrameCompressionValue ||
            result.authorPresentationStreamId != selected.authorPresentationStreamId)
            throw InvalidFrame("Invalid authentication echo")
        val limit = if (selected.supportsMessageSendOperations && result.supportsMessageSendOperations &&
            result.maximumMessageSendPayloadBytes == selected.maximumMessageSendPayloadBytes)
            minOf(result.maximumMessageSendPayloadBytes.toUInt(), MAX_SEND_PAYLOAD.toUInt()).toInt() else 0
        return SessionInfo(user, device, selected.serverTimeMs, selected.selectedFrameCompressionValue == 1, limit, stream)
    }
}
