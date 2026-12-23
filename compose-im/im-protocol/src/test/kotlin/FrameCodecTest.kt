package com.composeim.protocol

import com.google.protobuf.ByteString
import com.google.protobuf.CodedOutputStream
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.MessageSendOperation
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.Base64
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class FrameCodecTest {
    private val codec = FrameCodec(zlib = true, sendLimit = MAX_SEND_PAYLOAD)
    private val vectors = checkNotNull(javaClass.getResource("/swift-frames.txt")).readText().trim().lines().map {
        val (frame, plain) = it.split(" ").map(Base64.getDecoder()::decode)
        frame to Envelope.parseFrom(plain)
    }

    @Test fun swiftFixturesAndEveryCommand() {
        val output = File("build/kotlin-frames.txt")
        val encoder = Base64.getEncoder()
        output.bufferedWriter().use { writer ->
            fun emit(value: Envelope, bound: Boolean = false) {
                val bytes = codec.encode(value, bound)
                assertEquals(value, codec.decode(bytes))
                writer.appendLine(encoder.encodeToString(bytes) + " " + encoder.encodeToString(value.toByteArray()))
            }
            assertEquals(4, vectors.size)
            for ((wire, value) in vectors) {
                assertEquals(value, codec.decode(wire))
                emit(value, value.hasGroupEventPage())
            }
            for (body in Envelope.BodyCase.values()) {
                if (body == Envelope.BodyCase.BODY_NOT_SET) continue
                val bytes = ByteArrayOutputStream()
                val coded = CodedOutputStream.newInstance(bytes)
                coded.writeUInt64(1, 71L)
                if (body != Envelope.BodyCase.CLIENT_HELLO) coded.writeUInt32(2, WIRE_VERSION)
                coded.writeBytes(body.number, ByteString.EMPTY)
                coded.flush()
                emit(Envelope.parseFrom(bytes.toByteArray()))
            }
        }
    }

    @Test fun splitReadsAndCoalescedFrames() {
        val stream = object : ByteArrayInputStream(vectors.fold(byteArrayOf()) { all, item -> all + item.first }) {
            override fun read(b: ByteArray, off: Int, len: Int) = super.read(b, off, minOf(len, 2))
        }
        for ((_, expected) in vectors) assertEquals(expected, codec.read(stream))
        assertNull(codec.read(stream))
        val bytes = vectors[1].first
        for (end in bytes.indices) assertThrows(IOException::class.java) { codec.decode(bytes.copyOf(end)) }
        assertThrows(IOException::class.java) { codec.decode(bytes + bytes) }
    }

    @Test fun headerAndBodyMustAgree() {
        val bytes = vectors[1].first
        for (offset in listOf(0, 2, 3, 5, 6, 14, 17)) {
            val bad = bytes.copyOf()
            bad[offset] = (bad[offset].toInt() xor 128).toByte()
            assertThrows(IOException::class.java) { codec.decode(bad) }
        }
        assertThrows(IOException::class.java) { codec.encode(vectors[1].second, true) }
        assertThrows(IOException::class.java) { codec.encode(Envelope.getDefaultInstance()) }
        assertThrows(IOException::class.java) { FrameCodec().decode(vectors.last().first) }
        assertThrows(IOException::class.java) {
            codec.decode(codec.encode(vectors[2].second).apply { this[3] = 2 })
        }
    }

    @Test fun largePayloadAndExpansionPolicy() {
        val envelope = Envelope.newBuilder().setProtocolVersion(WIRE_VERSION)
            .setMessageSendOperation(MessageSendOperation.newBuilder().setText("a".repeat(90000))).build()
        val encoded = codec.encode(envelope)
        assertEquals(0, encoded[3].toInt())
        assertEquals(envelope, codec.decode(encoded))
        assertThrows(IOException::class.java) { FrameCodec().decode(encoded) }
        assertThrows(IOException::class.java) { FrameCodec().encode(envelope) }
    }

    @Test fun uuidNetworkOrder() {
        val uuid = UUID.fromString("00010203-0405-0607-0809-0a0b0c0d0e0f")
        assertArrayEquals(ByteArray(16) { it.toByte() }, uuid.wireBytes().toByteArray())
        assertEquals(uuid, uuid.wireBytes().wireUuid())
        assertThrows(IOException::class.java) { ByteString.EMPTY.wireUuid() }
    }
}
