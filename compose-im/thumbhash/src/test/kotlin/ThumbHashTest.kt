package com.composeim.thumbhash

import java.util.Base64
import org.junit.Assert.*
import org.junit.Test

class ThumbHashTest {
    private val vectors = checkNotNull(javaClass.getResource("/vectors.txt")).readText().lines()
        .filter { it.isNotBlank() }.map { it.split(' ') }
    private fun String.bytes() = Base64.getDecoder().decode(this)

    @Test fun encodeSwiftFixtures() {
        assertEquals(5, vectors.size)
        for (v in vectors) {
            val hash = ThumbHash.encode(v[0].toInt(), v[1].toInt(), v[2].bytes())
            assertEquals(v[3], Base64.getEncoder().encodeToString(hash.toByteArray()))
        }
    }

    @Test fun decodeSwiftFixtures() {
        for (v in vectors) {
            val bytes = v[3].bytes()
            val hash = ThumbHash.parse(bytes)
            bytes.fill(0)
            hash.toByteArray().fill(0)
            val image = hash.decode()
            image.rgba().fill(0)
            assertEquals(v[4].toInt(), image.width)
            assertEquals(v[5].toInt(), image.height)
            assertArrayEquals(v[3], v[6].bytes(), image.rgba())
        }
    }

    @Test fun malformed() {
        for (v in vectors) {
            val bytes = v[3].bytes()
            for (size in bytes.indices) {
                assertThrows(IllegalArgumentException::class.java) { ThumbHash.parse(bytes.copyOf(size)) }
            }
        }
        for (size in listOf(-1, 0, 101, Int.MAX_VALUE)) {
            assertThrows(IllegalArgumentException::class.java) { ThumbHash.encode(size, 1, ByteArray(4)) }
        }
        assertThrows(IllegalArgumentException::class.java) { ThumbHash.encode(1, 1, ByteArray(3)) }
        assertThrows(IllegalArgumentException::class.java) { ThumbHash.parse(ByteArray(32)) }
        assertThrows(IllegalArgumentException::class.java) { ThumbHash.parse(ByteArray(32) { -1 }) }
    }
}
