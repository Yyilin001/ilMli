package com.composeim.media

import android.graphics.*
import androidx.core.graphics.createBitmap
import androidx.exifinterface.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.os.Build
import com.composeim.client.AttachmentPreviews
import com.google.protobuf.ByteString
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Base64
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.json.JSONObject

// Persist the exact bytes with the upload operation. Retries must not regenerate a different manifest.
internal fun AttachmentPreviews.toJson(): JSONObject {
    fun encode(bytes: ByteString) = Base64.getEncoder().encodeToString(bytes.toByteArray())
    return JSONObject().put("width", width).put("height", height).put("thumbnail", encode(thumbnail))
        .put("poster", encode(poster)).put("hash", encode(thumbHash))
}

internal fun JSONObject.previews(): AttachmentPreviews {
    fun bytes(key: String) = ByteString.copyFrom(Base64.getDecoder().decode(getString(key)))
    return AttachmentPreviews(getInt("width"), getInt("height"), bytes("thumbnail"), bytes("poster"), bytes("hash"))
}

private fun allowed(w: Int, h: Int) = w in 1..16384 && h in 1..16384 && w <= 40_000_000 / h

internal suspend fun File.imagePreviews(): AttachmentPreviews? {
    // Keep enough source pixels for the 1280px poster. The next power-of-two
    // sample would leave less than 1280px and force a second upscale.
    val (image, width, height) = orientedImage(2559, forUpload = true) ?: return null
    return image.variants(width, height)
}

internal fun File.decodeDisplayImage(edge: Int = 2048) = orientedImage(edge)?.first

private fun File.orientedImage(edge: Int, forUpload: Boolean = false): Triple<Bitmap, Int, Int>? {
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(path, options)
    val w = options.outWidth
    val h = options.outHeight
    if (w !in 1..32768 || h !in 1..32768) return null
    if (forUpload && !allowed(w, h)) return null
    options.inJustDecodeBounds = false
    options.inSampleSize = 1
    while (maxOf(w, h) / options.inSampleSize > edge) options.inSampleSize *= 2
    val decoded = BitmapFactory.decodeFile(path, options) ?: return null
    val orientation = try { ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
        catch (_: java.io.IOException) { 1 }
    val image = decoded.oriented(orientation)
    return if (orientation in 5..8) Triple(image, h, w) else Triple(image, w, h)
}

internal fun Bitmap.oriented(orientation: Int): Bitmap {
    val matrix = Matrix().apply {
        when (orientation) {
            2 -> setScale(-1f, 1f)
            3 -> setRotate(180f)
            4 -> setScale(1f, -1f)
            5 -> { setRotate(90f); postScale(-1f, 1f) }
            6 -> setRotate(90f)
            7 -> { setRotate(270f); postScale(-1f, 1f) }
            8 -> setRotate(270f)
        }
    }
    return Bitmap.createBitmap(this, 0, 0, width, height, matrix, true)
}

internal suspend fun MediaMetadataRetriever.videoPreviews(): AttachmentPreviews? {
    val w = extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: return null
    val h = extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: return null
    if (!allowed(w, h)) return null
    val rotation = extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull()
    val frame = if (Build.VERSION.SDK_INT >= 27) {
        val edge = minOf(1280, maxOf(w, h))
        getScaledFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, edge, edge)
    } else if (maxOf(w, h) <= 1280) getFrameAtTime(0) else null
    frame ?: return null
    return if (rotation == 90 || rotation == 270) frame.variants(h, w) else frame.variants(w, h)
}

private suspend fun Bitmap.variants(w: Int, h: Int): AttachmentPreviews? {
    val original = maxOf(w, h)
    val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    suspend fun encode(edges: List<Int>, qualities: List<Int>, limit: Int): Pair<Bitmap, ByteString>? {
        for (edge in edges.map { minOf(original, it) }.distinct()) {
            currentCoroutineContext().ensureActive()
            fun scale(value: Int) = ((value * edge + original / 2) / original).coerceAtLeast(1)
            val bitmap = createBitmap(scale(w), scale(h))
            val canvas = Canvas(bitmap)
            canvas.drawColor(Color.WHITE)
            canvas.drawBitmap(this@variants, null, Rect(0, 0, bitmap.width, bitmap.height), paint)
            for (quality in qualities) {
                currentCoroutineContext().ensureActive()
                val out = ByteArrayOutputStream()
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out) && out.size() in 1..limit)
                    return bitmap to ByteString.copyFrom(out.toByteArray())
            }
        }
        return null
    }
    val poster = encode(listOf(1280, 960, 640, 480), listOf(90, 85, 80, 75, 68, 58, 48, 38), 262144) ?: return null
    val small = encode(listOf(320, 240), listOf(86, 80, 72, 62, 50), 65536) ?: return null
    return AttachmentPreviews(w, h, small.second, poster.second, ByteString.copyFrom(small.first.toThumbHash().toByteArray()))
}
