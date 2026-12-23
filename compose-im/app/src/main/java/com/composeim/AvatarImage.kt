package com.composeim

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import com.composeim.media.oriented
import java.io.ByteArrayOutputStream
import java.io.InputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

private fun decodedImage(maxEdge: Int, stream: () -> InputStream): Bitmap {
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    stream().use { BitmapFactory.decodeStream(it, null, options) }
    require(options.outWidth in 1..32768 && options.outHeight in 1..32768)
    options.inJustDecodeBounds = false
    options.inSampleSize = 1
    while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > maxEdge) options.inSampleSize *= 2
    return requireNotNull(stream().use { BitmapFactory.decodeStream(it, null, options) })
}

internal suspend fun selectedAvatar(context: Context, uri: Uri) = withContext(Dispatchers.IO) {
    require(uri.scheme == "content")
    fun open() = requireNotNull(context.contentResolver.openInputStream(uri))
    val orientation = open().use { ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }
    decodedImage(2048, ::open).oriented(orientation)
}

internal data class AvatarCrop(val zoom: Float = 1f, val x: Float = .5f, val y: Float = .5f) {
    fun rect(image: Bitmap): Rect {
        val size = (minOf(image.width, image.height) / zoom).roundToInt().coerceAtLeast(1)
        val left = ((image.width - size) * x).roundToInt()
        val top = ((image.height - size) * y).roundToInt()
        return Rect(left, top, left + size, top + size)
    }

    fun render(image: Bitmap, edge: Int): Bitmap {
        val output = Bitmap.createBitmap(edge, edge, Bitmap.Config.ARGB_8888)
        Canvas(output).apply {
            drawColor(android.graphics.Color.WHITE)
            drawBitmap(image, rect(image), Rect(0, 0, edge, edge), Paint(Paint.FILTER_BITMAP_FLAG))
        }
        return output
    }
}

internal suspend fun avatarBitmap(edge: Int, stream: () -> InputStream) = withContext(Dispatchers.IO) {
    AvatarCrop().render(decodedImage(edge * 2, stream), edge)
}

internal suspend fun AvatarCrop.jpeg(source: Bitmap) = withContext(Dispatchers.Default) {
    ByteArrayOutputStream().use {
        check(render(source, 256).compress(Bitmap.CompressFormat.JPEG, 88, it))
        it.toByteArray()
    }
}
