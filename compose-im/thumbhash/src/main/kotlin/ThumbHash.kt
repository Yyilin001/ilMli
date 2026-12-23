// Kotlin implementation of SwiftThumbHash 1.0.0. See module LICENSE.
package com.composeim.thumbhash

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt

class RgbaImage internal constructor(val width: Int, val height: Int, private val pixels: ByteArray) {
    fun rgba(): ByteArray = pixels.copyOf()
}

private fun ByteArray.u(i: Int) = this[i].toInt() and 255

// Swift Float.pi is the representable value immediately below mathematical pi.
private const val PI_F = 3.1415925f

private inline fun frequencies(nx: Int, ny: Int, visit: (Int, Int) -> Unit) {
    for (y in 0 until ny) {
        var x = if (y == 0) 1 else 0
        while (x * ny < nx * (ny - y)) visit(x++, y)
    }
}

private fun count(nx: Int, ny: Int): Int {
    var n = 0
    frequencies(nx, ny) { _, _ -> n++ }
    return n
}

class ThumbHash private constructor(private val bytes: ByteArray) {
    val hasAlpha = bytes.u(2) >= 128
    private val landscape = bytes.u(4) >= 128
    private val limit = if (hasAlpha) 5 else 7
    private val short = bytes.u(3) and 7
    private val lx = if (landscape) limit else short
    private val ly = if (landscape) short else limit
    private val nx = maxOf(3, lx)
    private val ny = maxOf(3, ly)
    private val start = if (hasAlpha) 6 else 5

    init {
        require(short in 1..limit) { "Invalid aspect ratio" }
        val ac = count(nx, ny) + 10 + if (hasAlpha) 14 else 0
        require(bytes.size >= start + (ac + 1) / 2) { "Truncated coefficients" }
    }

    val aspectRatio: Float get() = lx.toFloat() / ly
    fun toByteArray(): ByteArray = bytes.copyOf()

    fun decode(): RgbaImage {
        val w = (32f * aspectRatio).roundToInt().coerceAtMost(32)
        val h = (32f / aspectRatio).roundToInt().coerceAtMost(32)
        val header = bytes.u(0) or (bytes.u(1) shl 8) or (bytes.u(2) shl 16)
        val scales = bytes.u(3) or (bytes.u(4) shl 8)
        val l = (header and 63) / 63f
        val p = (header shr 6 and 63) / 31.5f - 1f
        val q = (header shr 12 and 63) / 31.5f - 1f
        val alpha = if (hasAlpha) (bytes.u(5) and 15) / 15f else 1f
        var pos = 0
        fun read(n: Int, scale: Float) = FloatArray(n) {
            val i = pos++
            val nibble = bytes.u(start + i / 2) shr (4 * (i % 2)) and 15
            (nibble / 7.5f - 1f) * scale
        }
        val luminance = read(count(nx, ny), (header shr 18 and 31) / 31f)
        val blueYellow = read(5, (scales shr 3 and 63) / 63f * 1.25f)
        val redGreen = read(5, (scales shr 9 and 63) / 63f * 1.25f)
        val opacity = if (hasAlpha) read(14, (bytes.u(5) shr 4) / 15f) else null
        fun basis(size: Int, factor: Float) = Array(size) { i ->
            FloatArray(7) { cos(PI_F / size * (i + .5f) * it) * factor }
        }
        val xs = basis(w, 1f)
        val ys = basis(h, 2f)
        val out = ByteArray(w * h * 4)
        var offset = 0
        fun put(v: Float) { out[offset++] = (255f * v.coerceIn(0f, 1f)).toInt().toByte() }
        for (fy in ys) for (fx in xs) {
            var light = l
            var a = alpha
            var i = 0
            frequencies(nx, ny) { x, y -> light += luminance[i++] * fx[x] * fy[y] }
            if (opacity != null) {
                i = 0
                frequencies(5, 5) { x, y -> a += opacity[i++] * fx[x] * fy[y] }
            }
            fun chroma(ac: FloatArray): Float {
                var sum = 0f
                var j = 0
                frequencies(3, 3) { x, y -> sum += ac[j++] * (fx[x] * fy[y]) }
                return sum
            }
            val b = light - (2f / 3f) * (p + chroma(blueYellow))
            val difference = q + chroma(redGreen)
            val r = (3f * light - b + difference) * .5f
            put(r)
            put(r - difference)
            put(b)
            put(a)
        }
        return RgbaImage(w, h, out)
    }

    companion object {
        fun parse(bytes: ByteArray): ThumbHash {
            require(bytes.size >= 5) { "Truncated header" }
            return ThumbHash(bytes.copyOf())
        }

        /** Row-major, straight alpha RGBA. Scale the long edge to at most 100 pixels first. */
        fun encode(width: Int, height: Int, rgba: ByteArray): ThumbHash {
            require(width in 1..100 && height in 1..100)
            require(rgba.size == width * height * 4)
            return ThumbHash(Encoder(width, height).encode(rgba))
        }
    }
}

private class Encoder(val w: Int, val h: Int) {
    private fun basis(size: Int) = Array(7) { k ->
        FloatArray(size) { cos(PI_F / size * k * (it + .5f)) }
    }
    private val xs = basis(w)
    private val ys = basis(h)
    private val invSize = 1f / (w * h)
    private class Channel(val dc: Float, val scale: Float, val ac: FloatArray)

    private fun transform(plane: FloatArray, nx: Int, ny: Int): Channel {
        fun coefficient(cx: Int, cy: Int): Float {
            var sum = 0f
            val fx = xs[cx]
            for (y in 0 until h) {
                // Match the four-lane accumulation of the Swift encoder.
                var a = 0f
                var b = 0f
                var c = 0f
                var d = 0f
                var x = 0
                val row = y * w
                while (x + 3 < w) {
                    a += plane[row + x] * fx[x]
                    b += plane[row + x + 1] * fx[x + 1]
                    c += plane[row + x + 2] * fx[x + 2]
                    d += plane[row + x + 3] * fx[x + 3]
                    x += 4
                }
                var line = (a + c) + (b + d)
                while (x < w) {
                    line += plane[row + x] * fx[x]
                    x++
                }
                sum += line * ys[cy][y]
            }
            return sum * invSize
        }
        val ac = FloatArray(count(nx, ny))
        var scale = 0f
        var i = 0
        frequencies(nx, ny) { x, y ->
            val value = coefficient(x, y)
            ac[i++] = value
            scale = maxOf(scale, abs(value))
        }
        if (scale > 0f) for (j in ac.indices) ac[j] = .5f + (.5f / scale) * ac[j]
        return Channel(coefficient(0, 0), scale, ac)
    }

    fun encode(input: ByteArray): ByteArray {
        val n = w * h
        val inv = 1f / 255f
        val alpha = FloatArray(n) { input.u(4 * it + 3) * inv }
        val total = alpha.sum()
        val transparent = total < n
        val limit = if (transparent) 5 else 7
        fun dim(size: Int) = maxOf(1, (limit * size.toFloat() / maxOf(w, h)).roundToInt())
        val lx = dim(w)
        val ly = dim(h)
        val mean = FloatArray(3)
        if (total > 0f) {
            for (i in alpha.indices) for (j in mean.indices) mean[j] += alpha[i] * inv * input.u(4 * i + j)
            for (j in mean.indices) mean[j] /= total
        }
        val light = FloatArray(n)
        val yellow = FloatArray(n)
        val difference = FloatArray(n)
        for (i in alpha.indices) {
            fun blend(j: Int) = mean[j] * (1 - alpha[i]) + alpha[i] * inv * input.u(4 * i + j)
            val r = blend(0)
            val g = blend(1)
            val b = blend(2)
            light[i] = (r + g + b) / 3f
            yellow[i] = (r + g) * .5f - b
            difference[i] = r - g
        }
        val l = transform(light, maxOf(lx, 3), maxOf(ly, 3))
        val p = transform(yellow, 3, 3)
        val q = transform(difference, 3, 3)
        val a = if (transparent) transform(alpha, 5, 5) else null
        fun quant(v: Float, max: Int) = v.roundToInt().coerceIn(0, max)
        val header = quant(63 * l.dc, 63) or (quant(31.5f + 31.5f * p.dc, 63) shl 6) or
            (quant(31.5f + 31.5f * q.dc, 63) shl 12) or (quant(31 * l.scale, 31) shl 18) or
            (if (transparent) 0x800000 else 0)
        val scales = minOf(lx, ly) or (quant(63 * p.scale, 63) shl 3) or
            (quant(63 * q.scale, 63) shl 9) or (if (w > h) 0x8000 else 0)
        val channels = listOfNotNull(l, p, q, a)
        val start = if (transparent) 6 else 5
        val out = ByteArray(start + (channels.sumOf { it.ac.size } + 1) / 2)
        repeat(3) { out[it] = (header shr (8 * it)).toByte() }
        repeat(2) { out[3 + it] = (scales shr (8 * it)).toByte() }
        if (a != null) out[5] = (quant(15 * a.dc, 15) or (quant(15 * a.scale, 15) shl 4)).toByte()
        var i = 0
        for (channel in channels) for (v in channel.ac) {
            val index = start + i / 2
            out[index] = (out.u(index) or (quant(15 * v, 15) shl (4 * (i % 2)))).toByte()
            i++
        }
        return out
    }
}
