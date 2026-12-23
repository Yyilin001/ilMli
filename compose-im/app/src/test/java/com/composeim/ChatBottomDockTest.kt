package com.composeim

import androidx.compose.runtime.MonotonicFrameClock
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ChatBottomDockTest {

    private fun TestScope.dockScope(): CoroutineScope {
        val clock = object : MonotonicFrameClock {
            override suspend fun <R> withFrameNanos(onFrame: (Long) -> R): R {
                delay(16L)
                return onFrame(testScheduler.currentTime * 1_000_000L)
            }
        }
        return CoroutineScope(coroutineContext + clock)
    }

    @Test
    fun computeDockHeightPxUsesMaxOfImeAndTrayPlusNav() {
        val nav = 72 // 24dp @ 3x

        // 1. All closed: reserves exact navigation bar safe area
        assertEquals(nav, ChatBottomDockMath.computeDockHeightPx(0, nav, 0f))

        // 2. IME open (960px > nav 72px)
        assertEquals(960, ChatBottomDockMath.computeDockHeightPx(960, nav, 0f))

        // 3. Options tray open (636px + 72px = 708px) while IME closed
        assertEquals(708, ChatBottomDockMath.computeDockHeightPx(0, nav, 636f))

        // 4. Transition overlap: IME rising through tray (500px < 708px) -> holds tray height without dip
        assertEquals(708, ChatBottomDockMath.computeDockHeightPx(500, nav, 636f))

        // 5. Transition overlap: IME rises above tray (960px > 708px) -> follows IME seamlessly
        assertEquals(960, ChatBottomDockMath.computeDockHeightPx(960, nav, 636f))
    }

    @Test
    fun sampleKeyboardHeightIgnoresUnfocusedAndMidDismissFrames() {
        val density = 3f
        val nav = 72 // 24dp
        val initial = 290f

        // Valid focused keyboard peak: 1032px -> (1032 - 72) / 3 = 320dp
        val sampled = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = true,
            currentImeBottomPx = 1032,
            previousImeBottomPx = 900,
            navBottomPx = nav,
            density = density,
            currentRememberedDp = initial,
        )
        assertEquals(320f, sampled, 0.01f)

        // Mid-dismiss shrinking frame (720px < 1032px) MUST NOT pollute remembered height
        val duringDismiss = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = true,
            currentImeBottomPx = 720,
            previousImeBottomPx = 1032,
            navBottomPx = nav,
            density = density,
            currentRememberedDp = sampled,
        )
        assertEquals(320f, duringDismiss, 0.01f)

        // Unfocused frame MUST NOT pollute remembered height
        val unfocused = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = false,
            currentImeBottomPx = 822,
            previousImeBottomPx = 700,
            navBottomPx = nav,
            density = density,
            currentRememberedDp = sampled,
        )
        assertEquals(320f, unfocused, 0.01f)

        // Too-short bar (< 200dp, e.g. hardware keyboard suggestion bar) MUST NOT overwrite
        val shortBar = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = true,
            currentImeBottomPx = 240,
            previousImeBottomPx = 0,
            navBottomPx = nav,
            density = density,
            currentRememberedDp = sampled,
        )
        assertEquals(320f, shortBar, 0.01f)

        // Huge keyboard clamped to MAX_STICKER_TRAY_HEIGHT_DP (380dp)
        val clampedHigh = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = true,
            currentImeBottomPx = 1500,
            previousImeBottomPx = 1200,
            navBottomPx = nav,
            density = density,
            currentRememberedDp = sampled,
        )
        assertEquals(ChatBottomDockDefaults.MAX_STICKER_TRAY_HEIGHT_DP, clampedHigh, 0.01f)
    }

    @Test
    fun optionsTrayHeightIsFixedCompactByRowCount() {
        assertEquals(112.dp, ChatBottomDockMath.optionsTrayHeightDp(2))
        assertEquals(112.dp, ChatBottomDockMath.optionsTrayHeightDp(4))
        assertEquals(212.dp, ChatBottomDockMath.optionsTrayHeightDp(5))
        assertEquals(212.dp, ChatBottomDockMath.optionsTrayHeightDp(6))
    }

    @Test
    fun trayToKeyboardHoldsKeptTrayUntilImeCoversAndClearsAfterGraceWithoutIme() = runTest {
        val density = 3f
        val nav = 72
        val state = ChatBottomDockState(scope = dockScope(), initialKeyboardHeightDp = 300f)

        // Open options tray directly (no keyboard)
        state.onInsetsObserved(imeBottomPx = 0, navBottomPx = nav, density = density)
        state.toggleTray(
            tray = ComposerBottomTray.OPTIONS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = {},
            onRequestKeyboard = {},
        )
        advanceUntilIdle()
        assertEquals(ComposerBottomTray.OPTIONS, state.activeTray)
        assertEquals(212f, state.trayHeightAnim.value, 0.5f)
        assertNull(state.keptTray)

        // Focus input while options tray is open -> keeps tray behind rising IME (zero dip)
        state.onInputFocusChanged(true)
        assertNull(state.activeTray)
        assertEquals(ComposerBottomTray.OPTIONS, state.keptTray)
        assertEquals(ComposerBottomTray.OPTIONS, state.displayedTray)

        // IME rises above options tray (212dp * 3 + 72 = 708px; IME = 972px) -> clears keptTray
        state.onInsetsObserved(imeBottomPx = 972, navBottomPx = nav, density = density)
        advanceUntilIdle()
        assertNull(state.keptTray)
        assertNull(state.displayedTray)
        assertTrue(state.isKeyboardVisible)
        assertEquals(300f, state.lastKeyboardHeightDp, 0.5f)

        // Switch back to options when IME is closed, then focus with hardware keyboard (IME stays 0)
        state.onInputFocusChanged(false)
        state.onInsetsObserved(imeBottomPx = 0, navBottomPx = nav, density = density)
        state.toggleTray(
            tray = ComposerBottomTray.OPTIONS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = {},
            onRequestKeyboard = {},
        )
        advanceUntilIdle()
        state.onInputFocusChanged(true)
        assertEquals(ComposerBottomTray.OPTIONS, state.keptTray)

        // After 320ms grace timer with no IME, keptTray clears and dock returns to closed
        advanceTimeBy(ChatBottomDockDefaults.FOCUS_GRACE_MILLIS + 400L)
        advanceUntilIdle()
        assertNull(state.activeTray)
        assertNull(state.keptTray)
        assertEquals(0f, state.trayHeightAnim.value, 0.5f)
        assertFalse(state.isKeyboardVisible)
    }

    @Test
    fun stickersButtonInActiveStateSwitchesDirectlyBackToKeyboard() = runTest {
        val density = 3f
        val nav = 72
        val state = ChatBottomDockState(scope = dockScope(), initialKeyboardHeightDp = 295f)
        state.onInsetsObserved(imeBottomPx = 0, navBottomPx = nav, density = density)

        var requestedKeyboard = 0
        state.toggleTray(
            tray = ComposerBottomTray.STICKERS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = {},
            onRequestKeyboard = { requestedKeyboard++ },
        )
        advanceUntilIdle()
        assertEquals(ComposerBottomTray.STICKERS, state.activeTray)
        assertEquals(295f, state.trayHeightAnim.value, 0.5f)
        assertEquals(0, requestedKeyboard)

        // Clicking emoji/keyboard button while stickers active requests keyboard & holds keptTray
        state.toggleTray(
            tray = ComposerBottomTray.STICKERS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = {},
            onRequestKeyboard = { requestedKeyboard++ },
        )
        assertEquals(1, requestedKeyboard)
        assertNull(state.activeTray)
        assertEquals(ComposerBottomTray.STICKERS, state.keptTray)

        // Once IME rises to 295dp + nav (957px), keptTray is released cleanly
        state.onInputFocusChanged(true)
        state.onInsetsObserved(imeBottomPx = 957, navBottomPx = nav, density = density)
        advanceUntilIdle()
        assertNull(state.keptTray)
        assertTrue(state.isKeyboardVisible)
    }

    @Test
    fun keyboardToOptionsAndStickersWaitOneFrameBeforeHidingAndConvergeCleanly() = runTest {
        val density = 3f
        val nav = 72
        val state = ChatBottomDockState(scope = dockScope(), initialKeyboardHeightDp = 290f)

        // Keyboard opens to 310dp above nav (310 * 3 + 72 = 1002px)
        state.onInputFocusChanged(true)
        state.onInsetsObserved(imeBottomPx = 1002, navBottomPx = nav, density = density)
        assertEquals(310f, state.lastKeyboardHeightDp, 0.5f)

        // Switch keyboard -> stickers: holds 310dp rock-solid & calls hideKeyboard after one frame
        var hideCalls = 0
        state.toggleTray(
            tray = ComposerBottomTray.STICKERS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = { hideCalls++ },
            onRequestKeyboard = {},
        )
        assertEquals(ComposerBottomTray.STICKERS, state.activeTray)
        assertEquals(0, hideCalls) // Not called synchronously before frame render
        advanceUntilIdle()
        assertEquals(1, hideCalls)
        assertEquals(310f, state.trayHeightAnim.value, 0.5f)

        // Re-focus keyboard (310dp), then switch keyboard -> options (212dp): smoothly animates to 212dp
        state.onInputFocusChanged(false)
        state.onInputFocusChanged(true)
        state.onInsetsObserved(imeBottomPx = 1002, navBottomPx = nav, density = density)
        advanceUntilIdle()
        state.toggleTray(
            tray = ComposerBottomTray.OPTIONS,
            optionsHeightDp = 212.dp,
            density = density,
            onHideKeyboard = { hideCalls++ },
            onRequestKeyboard = {},
        )
        assertEquals(ComposerBottomTray.OPTIONS, state.activeTray)
        advanceTimeBy(120L)
        // Mid-animation: smoothly between 310dp and 212dp (not instant snap!)
        assertTrue(
            "Expected intermediate options height, got ${state.trayHeightAnim.value}",
            state.trayHeightAnim.value in 213f..309f,
        )
        advanceUntilIdle()
        assertEquals(2, hideCalls)
        assertEquals(212f, state.trayHeightAnim.value, 0.5f)
    }
}
