package com.composeim.reveal

import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.RectF
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.foundation.Canvas as ComposeCanvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.roundToInt
import kotlin.math.sin

/** Color-only dissolve used by chat images. Supply a stable bitmap and an aspect-sized modifier. */
@Composable
fun ProgressivePixelReveal(
    image: Bitmap,
    progress: () -> Float,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
    backdrop: Int = 0xfff5f5f5.toInt(),
) {
    val renderer = remember(image, backdrop) { PixelRenderer(image, backdrop) }
    val semantics = if (contentDescription == null) Modifier else Modifier.semantics {
        this.contentDescription = contentDescription
    }
    ComposeCanvas(modifier.then(semantics)) {
        drawIntoCanvas { renderer.draw(it.nativeCanvas, size.width, size.height, progress()) }
    }
}

// Adapted from ProgressivePixelReveal 1.0.0, ProgressiveDither.metal (see module LICENSE).
private fun bayer(x: Int, y: Int): Float {
    var value = 0
    for (bit in 0..2) {
        val bx = (x shr bit) and 1
        val by = (y shr bit) and 1
        value = (value shl 2) or ((bx xor by) shl 1) or by
    }
    return (value + .5f) / 64f
}

private fun order(x: Int, y: Int, seed: Int): Float {
    val angle = (x / 8 + seed * 17) * 127.1f + (y / 8 + seed * 31) * 311.7f
    val jitter = sin(angle) * 43758.5453123f
    return (bayer(x, y) + (jitter - floor(jitter))) % 1f
}

private fun grid(width: Float, stage: Int) = maxOf(1f, width / (32 shl stage.coerceIn(0, 2)))

class PixelRenderer(private val source: Bitmap, backdrop: Int) {
    private val bounds = RectF()
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val background = Paint(Paint.FILTER_BITMAP_FLAG).apply {
        colorFilter = PorterDuffColorFilter(backdrop, PorterDuff.Mode.SRC_IN)
    }
    private val mask = Path()
    private val stages = arrayOfNulls<Bitmap>(3)
    private val gpu by lazy { if (Build.VERSION.SDK_INT >= 33) GpuDissolve(source, backdrop) else null }

    fun draw(canvas: Canvas, width: Float, height: Float, progress: Float) {
        if (width <= 0 || height <= 0) return
        if (width != bounds.width() || height != bounds.height()) {
            stages.fill(null)
            bounds.set(0f, 0f, width, height)
        }
        val p = if (progress.isFinite()) progress.coerceIn(0f, 1f) else 0f
        when {
            p >= .9999f -> canvas.drawBitmap(source, null, bounds, paint)
            p == 0f -> canvas.drawBitmap(source, null, bounds, background)
            Build.VERSION.SDK_INT >= 33 && canvas.isHardwareAccelerated -> gpu!!.draw(canvas, bounds, p)
            else -> dissolve(canvas, p)
        }
    }

    private fun dissolve(canvas: Canvas, p: Float) {
        val phase = (4 * p).toInt()
        val fraction = 4 * p - phase
        val block = grid(bounds.width(), phase)
        mask.rewind()
        for (y in 0 until ceil(bounds.height() / block).toInt()) {
            for (x in 0 until ceil(bounds.width() / block).toInt()) {
                if (order(x, y, phase + 1) < fraction) {
                    // Integer clip edges avoid translucent seams between complementary GPU clips.
                    mask.addRect(
                        floor(x * block + .5f), floor(y * block + .5f),
                        floor((x + 1) * block + .5f), floor((y + 1) * block + .5f),
                        Path.Direction.CW,
                    )
                }
            }
        }
        canvas.save()
        canvas.clipOutPath(mask)
        drawStage(canvas, phase - 1)
        canvas.restore()
        if (!mask.isEmpty) {
            canvas.save()
            canvas.clipPath(mask)
            drawStage(canvas, phase)
            canvas.restore()
        }
    }

    private fun drawStage(canvas: Canvas, stage: Int) {
        when (stage) {
            -1 -> canvas.drawBitmap(source, null, bounds, background)
            3 -> canvas.drawBitmap(source, null, bounds, paint)
            else -> {
                val block = grid(bounds.width(), stage)
                val bitmap = stages[stage] ?: mosaic(block, stage).also { stages[stage] = it }
                canvas.save()
                canvas.clipRect(bounds)
                canvas.scale(block, block)
                canvas.drawBitmap(bitmap, null, RectF(0f, 0f, bitmap.width.toFloat(), bitmap.height.toFloat()), null)
                canvas.restore()
            }
        }
    }

    // Cache only the small cell textures, never a full-resolution bitmap per progress update.
    private fun mosaic(block: Float, stage: Int): Bitmap {
        val w = ceil(bounds.width() / block).toInt()
        val h = ceil(bounds.height() / block).toInt()
        val sampled = Bitmap.createBitmap(w * 2, h * 2, Bitmap.Config.ARGB_8888)
        val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        shader.setLocalMatrix(Matrix().apply {
            setScale(2 * bounds.width() / (block * source.width), 2 * bounds.height() / (block * source.height))
        })
        Canvas(sampled).drawPaint(Paint(Paint.FILTER_BITMAP_FLAG).apply { this.shader = shader })
        val data = IntArray(4 * w * h)
        sampled.getPixels(data, 0, w * 2, 0, 0, w * 2, h * 2)
        val levels = floatArrayOf(5f, 7f, 10f)[stage]
        val blend = floatArrayOf(.45f, .65f, .8f)[stage]
        val pixels = IntArray(w * h) { index ->
            val x = index % w
            val y = index / w
            val base = 4 * y * w + 2 * x
            var a = 0
            var r = 0
            var g = 0
            var b = 0
            for (i in 0..3) {
                val c = data[base + (i / 2) * 2 * w + i % 2]
                val alpha = Color.alpha(c)
                a += alpha
                r += Color.red(c) * alpha
                g += Color.green(c) * alpha
                b += Color.blue(c) * alpha
            }
            val t = bayer(x, y)
            fun channel(sum: Int): Int {
                val v = sum / (255f * a)
                val q = floor(v * levels + t) / levels
                return (255 * (q + (v - q) * blend)).roundToInt()
            }
            if (a == 0) 0 else Color.argb((a + 2) / 4, channel(r), channel(g), channel(b))
        }
        return Bitmap.createBitmap(pixels, w, h, Bitmap.Config.ARGB_8888)
    }
}

@RequiresApi(33)
private class GpuDissolve(source: Bitmap, backdrop: Int) {
    private val effect = RuntimeShader(DISSOLVE).apply {
        val input = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        input.setFilterMode(BitmapShader.FILTER_MODE_LINEAR)
        setInputShader("image", input)
        setFloatUniform("sourceSize", source.width.toFloat(), source.height.toFloat())
        setColorUniform("background", backdrop)
    }
    private val paint = Paint().apply { shader = effect }

    fun draw(canvas: Canvas, bounds: RectF, progress: Float) {
        effect.setFloatUniform("size", bounds.width(), bounds.height())
        effect.setFloatUniform("progress", progress)
        canvas.drawRect(bounds, paint)
    }
}

private const val DISSOLVE = """
uniform shader image;
uniform float2 size;
uniform float2 sourceSize;
uniform float progress;
layout(color) uniform half4 background;

float bayer(float2 cell) {
    float v = 0.0;
    for (int i = 0; i < 3; i++) {
        float2 bits = fract(cell * 0.5) * 2.0;
        v = v * 4.0 + abs(bits.x - bits.y) * 2.0 + bits.y;
        cell = floor(cell * 0.5);
    }
    return (v + 0.5) / 64.0;
}
float blockSize(int stage) {
    return max(1.0, size.x / (stage == 0 ? 32.0 : stage == 1 ? 64.0 : 128.0));
}
half4 sampleAt(float2 point) {
    return image.eval(point * sourceSize / size);
}
half4 main(float2 point) {
    float scaled = 4.0 * progress;
    int phase = int(floor(scaled));
    float2 grid = floor(point / blockSize(phase));
    float2 tile = floor(grid / 8.0) + float(phase + 1) * float2(17.0, 31.0);
    float jitter = fract(sin(dot(tile, float2(127.1, 311.7))) * 43758.5453123);
    float threshold = fract(bayer(grid) + jitter);
    int stage = threshold < fract(scaled) ? phase : phase - 1;
    if (stage < 0) return half4(background.rgb * background.a, background.a) * sampleAt(point).a;
    if (stage >= 3) return sampleAt(point);
    float side = blockSize(stage);
    float2 cell = floor(point / side);
    float2 origin = cell * side;
    float4 avg = (sampleAt(origin + float2(0.25, 0.25) * side)
                + sampleAt(origin + float2(0.75, 0.25) * side)
                + sampleAt(origin + float2(0.25, 0.75) * side)
                + sampleAt(origin + float2(0.75, 0.75) * side)) * 0.25;
    if (avg.a <= 0.001) return half4(0.0);
    float3 rgb = clamp(avg.rgb / avg.a, 0.0, 1.0);
    float levels = stage == 0 ? 5.0 : stage == 1 ? 7.0 : 10.0;
    float blend = stage == 0 ? 0.45 : stage == 1 ? 0.65 : 0.8;
    float3 q = floor(rgb * levels + bayer(cell)) / levels;
    return half4(mix(q, rgb, blend) * avg.a, avg.a);
}
"""
