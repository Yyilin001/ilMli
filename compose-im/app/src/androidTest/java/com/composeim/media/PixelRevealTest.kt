package com.composeim.media

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import com.composeim.reveal.PixelRenderer
import com.composeim.reveal.ProgressivePixelReveal
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import kotlin.math.abs

class PixelRevealTest {
    @get:Rule val compose = createComposeRule()

    @Test fun fixedFramesAndImageReplacement() {
        val source = Bitmap.createBitmap(IntArray(256 * 256) {
            Color.rgb(it % 256, it / 256, 255 - it % 256)
        }, 256, 256, Bitmap.Config.ARGB_8888)
        val bitmap = mutableStateOf(source.toThumbHash().toPlaceholderBitmap())
        val progress = mutableFloatStateOf(.08f)
        compose.setContent {
            ProgressivePixelReveal(bitmap.value, { progress.floatValue }, Modifier.requiredSize(128.dp).testTag("image"))
        }
        fun frame(p: Float): Bitmap {
            compose.runOnIdle { progress.floatValue = p }
            return compose.onNodeWithTag("image").captureToImage().asAndroidBitmap()
        }
        val placeholder = frame(.25f)
        assertNotEquals(placeholder.getPixel(4, 4), placeholder.getPixel(placeholder.width - 5, 4))
        compose.runOnIdle { bitmap.value = source }
        val software = PixelRenderer(source, Color.WHITE)
        for (p in listOf(.25f, .5f, .75f, .875f, 1f)) {
            val actual = frame(p)
            val expected = Bitmap.createBitmap(actual.width, actual.height, Bitmap.Config.ARGB_8888)
            software.draw(Canvas(expected), actual.width.toFloat(), actual.height.toFloat(), p)
            var error = 0L
            for (x in 0 until actual.width step 3) for (y in 0 until actual.height step 3) {
                val gpu = actual.getPixel(x, y)
                val cpu = expected.getPixel(x, y)
                error += abs(Color.red(gpu) - Color.red(cpu)) + abs(Color.green(gpu) - Color.green(cpu)) +
                    abs(Color.blue(gpu) - Color.blue(cpu))
            }
            val mean = error * 3.0 / (actual.width * actual.height)
            assertTrue("progress=$p mean channel deviation=$mean", mean < 5.0)
        }
        val next = Bitmap.createBitmap(32, 32, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.RED) }
        compose.runOnIdle { bitmap.value = next }
        assertEquals(Color.RED, frame(1f).getPixel(8, 8))
    }
}
