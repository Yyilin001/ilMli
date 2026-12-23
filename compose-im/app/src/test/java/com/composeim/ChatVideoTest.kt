package com.composeim

import org.junit.Assert.*
import org.junit.Test

class ChatVideoTest {
    @Test fun originalAndCompressedInputHaveSeparateLimits() {
        for ((original, limit) in listOf(true to 50L, false to 500L)) {
            val bytes = limit * 1024 * 1024
            ChatVideo.checkInput(bytes, original)
            val failure = runCatching { ChatVideo.checkInput(bytes + 1, original) }.exceptionOrNull()
            assertTrue(failure is VideoTooLarge && failure.raw == !original)
        }
    }

    @Test fun ladderFollowsDisplayOrientationAndDecreasesBitrate() {
        val hd = ChatVideo.presets(3840, 2160)
        assertEquals(listOf(1280, 960, 640, 480), hd.map { it.width })
        assertTrue(hd.zipWithNext().all { (a, b) -> a.bitrate > b.bitrate })
        assertEquals(hd, ChatVideo.presets(960, 540))
        assertEquals(hd.drop(1), ChatVideo.presets(720, 400))
        assertEquals(hd.drop(2), ChatVideo.presets(480, 360))
        assertEquals(hd.map { it.copy(width = it.height, height = it.width) }, ChatVideo.presets(1080, 1920))
    }
}
