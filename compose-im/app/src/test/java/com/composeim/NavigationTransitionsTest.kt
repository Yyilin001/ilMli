package com.composeim

import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.navigation3.ui.NavDisplay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NavigationTransitionsTest {

    @Test
    fun iosSlideInheritsGlobalDefaultsWhileSpecialStylesOverrideAllThreeSpecs() {
        assertTrue(ImNavTransitions.metadataFor(ImNavTransitionStyle.IOS_SLIDE).isEmpty())

        val expectedKeys = buildSet {
            addAll(NavDisplay.transitionSpec { fadeIn() togetherWith fadeOut() }.keys)
            addAll(NavDisplay.popTransitionSpec { fadeIn() togetherWith fadeOut() }.keys)
            addAll(NavDisplay.predictivePopTransitionSpec { _ -> fadeIn() togetherWith fadeOut() }.keys)
        }
        assertEquals(3, expectedKeys.size)

        for (special in listOf(
            ImNavTransitionStyle.SEARCH_FADE,
            ImNavTransitionStyle.MODAL_VERTICAL,
            ImNavTransitionStyle.NONE,
        )) {
            val metadata = ImNavTransitions.metadataFor(special)
            assertEquals("$special must override all 3 NavDisplay transition keys", expectedKeys, metadata.keys)
        }
    }
}
