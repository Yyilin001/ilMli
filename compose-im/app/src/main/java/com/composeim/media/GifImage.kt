package com.composeim.media

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.ImageView
import androidx.annotation.RequiresApi
import androidx.core.graphics.withTranslation
import androidx.compose.foundation.Image
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.compose.LifecycleResumeEffect
import java.io.File
import java.nio.channels.FileChannel

internal sealed interface DisplayImage {
    val width: Int
    val height: Int
    class Still(val image: Bitmap) : DisplayImage {
        override val width get() = image.width
        override val height get() = image.height
    }

    @RequiresApi(28)
    class Animated(val drawable: AnimatedImageDrawable) : DisplayImage {
        override val width get() = drawable.intrinsicWidth
        override val height get() = drawable.intrinsicHeight
    }

    @Suppress("DEPRECATION")
    class Legacy(val movie: android.graphics.Movie) : DisplayImage {
        override val width get() = movie.width()
        override val height get() = movie.height()
    }
}

@Suppress("DEPRECATION")
internal fun File.displayImage(edge: Int, gif: Boolean): DisplayImage? {
    if (gif && length() in 1..(16L * 1024 * 1024)) {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, options)
        val w = options.outWidth
        val h = options.outHeight
        if (options.outMimeType == "image/gif" && w in 1..8192 && h in 1..8192 && w <= 16_000_000 / h) {
            // The original preview file can be unlinked as soon as decoding returns.
            if (Build.VERSION.SDK_INT >= 28) {
                val buffer = inputStream().channel.use { it.map(FileChannel.MapMode.READ_ONLY, 0, it.size()) }
                val drawable = ImageDecoder.decodeDrawable(ImageDecoder.createSource(buffer)) { decoder, info, _ ->
                    val size = info.size
                    val ratio = maxOf(size.width, size.height).toDouble() / edge
                    if (ratio > 1) decoder.setTargetSize((size.width / ratio).toInt().coerceAtLeast(1),
                        (size.height / ratio).toInt().coerceAtLeast(1))
                }
                if (drawable is AnimatedImageDrawable) {
                    drawable.repeatCount = AnimatedImageDrawable.REPEAT_INFINITE
                    return DisplayImage.Animated(drawable)
                }
            } else if (w <= 1_000_000 / h && length() <= 4L * 1024 * 1024) {
                // API 26–27 cannot downsample an animated drawable. Limit the source canvas.
                val movie = inputStream().use { android.graphics.Movie.decodeStream(it) }
                if (movie != null && movie.duration() > 0) return DisplayImage.Legacy(movie)
            }
        }
    }
    return decodeDisplayImage(edge)?.let(DisplayImage::Still)
}

@Composable
internal fun DisplayImage.Render(description: String, modifier: Modifier, play: Boolean = true) {
    val image = this
    if (image is DisplayImage.Still) {
        Image(image.image.asImageBitmap(), description, modifier)
        return
    }
    var active by remember { mutableStateOf(false) }
    LifecycleResumeEffect(image) {
        active = true
        onPauseOrDispose { active = false }
    }
    val accessible = modifier.semantics { contentDescription = description }
    val playing = active && play
    key(image) {
        if (Build.VERSION.SDK_INT >= 28 && image is DisplayImage.Animated) {
            val drawable = image.drawable
            AndroidView(
                factory = { context -> ImageView(context).apply {
                    scaleType = ImageView.ScaleType.FIT_CENTER
                    setImageDrawable(drawable)
                } },
                modifier = accessible,
                update = { if (playing) drawable.start() else drawable.stop() },
                onRelease = {
                    if (drawable.callback === it) drawable.stop()
                    it.setImageDrawable(null)
                }
            )
        } else if (image is DisplayImage.Legacy) {
            AndroidView(factory = { LegacyGifView(it).apply { this.image = image } }, modifier = accessible,
                update = { it.playing = playing }, onRelease = { it.playing = false })
        }
    }
}

@Suppress("DEPRECATION")
internal class LegacyGifView(context: android.content.Context) : View(context) {
    lateinit var image: DisplayImage.Legacy
    init { setLayerType(LAYER_TYPE_SOFTWARE, null) }
    private var start = 0L
    private var elapsed = 0
    var playing = false
        set(value) {
            if (field == value) return
            field = value
            if (value) start = SystemClock.uptimeMillis() - elapsed
            invalidate()
        }

    override fun onDraw(canvas: Canvas) {
        val movie = image.movie
        if (playing) elapsed = ((SystemClock.uptimeMillis() - start) % movie.duration()).toInt()
        movie.setTime(elapsed)
        val scale = minOf(width.toFloat() / image.width, height.toFloat() / image.height)
        canvas.withTranslation((width - image.width * scale) / 2, (height - image.height * scale) / 2) {
            scale(scale, scale)
            movie.draw(this, 0f, 0f)
        }
        if (playing) postInvalidateDelayed(20)
    }
}
