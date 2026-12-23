package com.composeim.protocol

import com.composeim.compression.FrameCompressionException
import com.composeim.compression.ZlibFrameCompression
import com.google.protobuf.ByteString
import com.google.protobuf.CodedInputStream
import com.composeim.protocol.generated.Envelope
import java.io.ByteArrayInputStream
import java.io.DataInputStream
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.util.UUID

const val MAX_SEND_PAYLOAD = 1_052_672
private const val HEADER = 18
private const val MAGIC = 0x494d
private const val COMPRESSED = 1
private const val BOUND_ID = 2
private const val GROUP_PAGE = Envelope.GROUP_EVENT_PAGE_FIELD_NUMBER

class InvalidFrame(reason: String, cause: Throwable? = null) : IOException(reason, cause)

private fun verify(valid: Boolean, reason: String) {
    if (!valid) throw InvalidFrame(reason)
}

fun UUID.wireBytes(): ByteString = ByteString.copyFrom(
    ByteBuffer.allocate(16).putLong(mostSignificantBits).putLong(leastSignificantBits).array()
)

fun ByteString.wireUuid(): UUID {
    verify(size() == 16, "Invalid UUID length")
    val input = asReadOnlyByteBuffer()
    return UUID(input.long, input.long)
}

internal val Envelope.command: Int
    get() = when (bodyCase) {
        Envelope.BodyCase.CLIENT_HELLO -> 1
        Envelope.BodyCase.SERVER_HELLO -> 2
        Envelope.BodyCase.AUTHENTICATE -> 3
        Envelope.BodyCase.AUTHENTICATED -> 4
        Envelope.BodyCase.HEARTBEAT -> 5
        Envelope.BodyCase.HEARTBEAT_ACK -> 6
        Envelope.BodyCase.BODY_NOT_SET -> throw InvalidFrame("Missing envelope body")
        else -> bodyCase.number
    }

/** Immutable per-connection limits. Enable zlib and extended frames only after negotiation. */
class FrameCodec(
    private val zlib: Boolean = false,
    private val sendLimit: Int = 0,
    private val payloadLimit: Int = 65536,
    private val threshold: Int = 1024,
    private val depth: Int = 32,
) {
    init {
        require(payloadLimit in 1..(Int.MAX_VALUE - HEADER) && sendLimit in 0..MAX_SEND_PAYLOAD)
        require(threshold >= 0 && depth > 0)
    }

    private fun limit(command: Int): Int =
        if (command in 127..129 && sendLimit > 0) sendLimit else payloadLimit

    fun encode(envelope: Envelope, bindRequestId: Boolean = false): ByteArray {
        val command = envelope.command
        val version = if (envelope.hasClientHello()) 0 else WIRE_VERSION
        verify(envelope.protocolVersion == version, "Protocol version mismatch")
        verify(!bindRequestId || command == GROUP_PAGE, "Unsupported request binding")
        val body = if (bindRequestId) envelope.toBuilder().clearRequestId().build() else envelope
        val budget = limit(command)
        verify(body.serializedSize <= budget, "Payload exceeds budget")
        var flags = if (bindRequestId) BOUND_ID else 0
        var bytes = body.toByteArray()
        if (zlib && bytes.size >= threshold) {
            val compressed = ZlibFrameCompression.compress(bytes, budget)
            if (compressed.size < bytes.size && bytes.size <= compressed.size * 64L) {
                flags = flags or COMPRESSED
                bytes = compressed
            }
        }
        return ByteBuffer.allocate(HEADER + bytes.size)
            .putShort(MAGIC.toShort()).put(version.toByte()).put(flags.toByte())
            .putShort(command.toShort()).putLong(envelope.requestId).putInt(bytes.size)
            .put(bytes).array()
    }

    /** Reads exactly one frame. A clean EOF before the header returns null, any partial EOF throws. */
    fun read(input: InputStream): Envelope? {
        val first = input.read()
        if (first == -1) return null
        val stream = DataInputStream(input)
        verify((first shl 8 or stream.readUnsignedByte()) == MAGIC, "Invalid magic")
        val version = stream.readUnsignedByte()
        val flags = stream.readUnsignedByte()
        val command = stream.readUnsignedShort()
        val id = stream.readLong()
        val length = stream.readInt()
        verify(version == if (command == 1) 0 else WIRE_VERSION, "Unsupported frame version")
        verify(flags and (COMPRESSED or BOUND_ID).inv() == 0, "Unknown flags")
        val bound = flags and BOUND_ID != 0
        verify(!bound || command == GROUP_PAGE, "Unsupported request binding")
        val compressed = flags and COMPRESSED != 0
        verify(!compressed || zlib, "Compression not negotiated")
        val budget = limit(command)
        verify(length in 1..budget, "Invalid payload length")
        val payload = ByteArray(length)
        stream.readFully(payload)
        val plain = if (!compressed) payload else try {
            ZlibFrameCompression.decompress(payload, budget)
        } catch (failure: FrameCompressionException) {
            throw InvalidFrame("Invalid compressed payload", failure)
        }
        val coded = CodedInputStream.newInstance(plain)
        coded.setRecursionLimit(depth)
        val envelope = Envelope.parseFrom(coded)
        coded.checkLastTagWas(0)
        verify(coded.isAtEnd && envelope.command == command, "Command mismatch")
        verify(envelope.protocolVersion == version, "Protocol version mismatch")
        verify(envelope.requestId == if (bound) 0L else id, "Request ID mismatch")
        return if (bound) envelope.toBuilder().setRequestId(id).build() else envelope
    }

    fun decode(bytes: ByteArray): Envelope {
        val input = ByteArrayInputStream(bytes)
        val envelope = read(input) ?: throw InvalidFrame("Empty frame")
        verify(input.available() == 0, "Trailing data")
        return envelope
    }
}
