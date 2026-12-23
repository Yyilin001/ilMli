package com.composeim.media

import android.graphics.Bitmap
import android.graphics.Color
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.thumbhash.ThumbHash
import org.junit.Assert.*
import org.junit.Test

class ThumbHashBitmapTest {
    @Test fun straightAlphaAndChannelOrder() {
        val source = Bitmap.createBitmap(intArrayOf(0x80ff0000.toInt(), Color.BLUE), 2, 1, Bitmap.Config.ARGB_8888)
        assertTrue(source.isPremultiplied)
        val expected = ThumbHash.encode(2, 1, byteArrayOf(-1, 0, 0, -128, 0, 0, -1, -1))
        val actual = source.toThumbHash()
        assertArrayEquals(expected.toByteArray(), actual.toByteArray())
        val output = actual.toPlaceholderBitmap()
        val decoded = expected.decode().rgba()
        for (y in 0 until output.height) for (x in 0 until output.width) {
            val index = 4 * (y * output.width + x)
            val pixel = output.getPixel(x, y)
            val alpha = decoded[index + 3].toInt() and 255
            assertEquals(alpha, Color.alpha(pixel))
            // Premultiplication can round each channel by one storage unit.
            val rgb = intArrayOf(Color.red(pixel), Color.green(pixel), Color.blue(pixel))
            for (i in rgb.indices) {
                val error = rgb[i] - (decoded[index + i].toInt() and 255)
                assertTrue(kotlin.math.abs(error * alpha) <= 255)
            }
        }
    }

    @Test fun localImagePlaceholder() {
        val source = Bitmap.createBitmap(240, 144, Bitmap.Config.ARGB_8888)
        for (y in 0 until source.height) for (x in 0 until source.width) {
            source.setPixel(x, y, Color.rgb(x, y, 255 - x))
        }
        val preview = source.toThumbHash().toPlaceholderBitmap()
        assertEquals(32, preview.width)
        assertEquals(18, preview.height)
        assertTrue(Color.blue(preview.getPixel(0, 0)) > Color.blue(preview.getPixel(31, 0)))
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.openFileOutput("placeholder.png", 0).use { assertTrue(preview.compress(Bitmap.CompressFormat.PNG, 100, it)) }
    }
}
