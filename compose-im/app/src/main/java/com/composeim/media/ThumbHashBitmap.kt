package com.composeim.media

import android.graphics.Bitmap
import com.composeim.thumbhash.ThumbHash
import kotlin.math.roundToInt

/** Bitmap.getPixels returns straight ARGB, even for premultiplied software storage. */
fun Bitmap.toThumbHash(): ThumbHash {
    val scale = minOf(1f, 100f / maxOf(width, height))
    val w = (width * scale).roundToInt().coerceAtLeast(1)
    val h = (height * scale).roundToInt().coerceAtLeast(1)
    val scaled = Bitmap.createScaledBitmap(this, w, h, true)
    val readable = if (scaled.config == Bitmap.Config.HARDWARE) {
        checkNotNull(scaled.copy(Bitmap.Config.ARGB_8888, false))
    } else scaled
    val pixels = IntArray(w * h)
    readable.getPixels(pixels, 0, w, 0, 0, w, h)
    val rgba = ByteArray(4 * pixels.size)
    pixels.forEachIndexed { i, argb ->
        rgba[i * 4] = (argb ushr 16).toByte()
        rgba[i * 4 + 1] = (argb ushr 8).toByte()
        rgba[i * 4 + 2] = argb.toByte()
        rgba[i * 4 + 3] = (argb ushr 24).toByte()
    }
    return ThumbHash.encode(w, h, rgba)
}

fun ThumbHash.toPlaceholderBitmap(): Bitmap {
    val image = decode()
    val rgba = image.rgba()
    val pixels = IntArray(image.width * image.height) { i ->
        val offset = 4 * i
        (rgba[offset + 3].toInt() shl 24) or
            ((rgba[offset].toInt() and 255) shl 16) or
            ((rgba[offset + 1].toInt() and 255) shl 8) or
            (rgba[offset + 2].toInt() and 255)
    }
    return Bitmap.createBitmap(pixels, image.width, image.height, Bitmap.Config.ARGB_8888)
}
