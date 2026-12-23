package com.composeim

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.composeim.client.CallPhase
import com.composeim.client.DirectCall
import java.util.UUID
import org.junit.Rule
import org.junit.Test

class CallPanelTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private val video = DirectCall(UUID.randomUUID(), UUID.randomUUID(), UUID.randomUUID(), true, CallPhase.CONNECTED, 0)
    private val call = mutableStateOf(video)
    private val actions = mutableListOf<String>()

    private fun present(width: Int, height: Int) {
        rule.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale = 2f)) {
                MaterialTheme {
                    Box(Modifier.size(width.dp, height.dp).testTag("viewport")) {
                        CallPanel(
                            call = call.value, title = "很长的联系人名字".repeat(8),
                            connected = call.value.phase == CallPhase.CONNECTED, controls = CallControls(),
                            reconnecting = false, peerMuted = true, peerCameraOff = false, cameraReady = true,
                            onMute = { actions.add("mute") }, onCamera = { actions.add("camera") },
                            onSwitch = { actions.add("switch") }, onAccept = { actions.add("accept") },
                            onVideo = { actions.add("video=$it") }, onEnd = { actions.add("end") },
                        ) { Box(Modifier.fillMaxWidth().height(310.dp).testTag("preview")) }
                    }
                }
            }
        }
    }

    private fun control(label: String): SemanticsNodeInteraction {
        val view = rule.onNodeWithTag("viewport").fetchSemanticsNode().boundsInRoot
        val node = rule.onNodeWithContentDescription(label).assertIsDisplayed().assertHasClickAction()
        val bounds = node.fetchSemanticsNode().boundsInRoot
        check(view.contains(bounds.topLeft) && bounds.bottom <= view.bottom && bounds.right <= view.right)
        return node.assertTouchWidthIsEqualTo(48.dp).assertTouchHeightIsEqualTo(48.dp)
    }

    @Test fun narrowVideoControlsStayReachableWhileScrolling() {
        present(280, 380)
        val initial = control("挂断").fetchSemanticsNode().boundsInRoot
        rule.onNodeWithTag("preview").performScrollTo()
        check(initial == control("挂断").fetchSemanticsNode().boundsInRoot)
        listOf("静音", "关闭摄像头", "切换前后摄像头", "转语音", "挂断").forEach { control(it).performClick() }
        rule.runOnIdle { check(actions == listOf("mute", "camera", "switch", "video=false", "end")) }
    }

    @Test fun shortWindowIncomingAndUpgradeHaveUnambiguousActions() {
        call.value = video.copy(phase = CallPhase.INCOMING)
        present(360, 220)
        control("接听").performClick()
        control("拒接").performClick()
        rule.runOnIdle { call.value = video.copy(video = false, upgradeRequested = true) }
        rule.onNodeWithContentDescription("转视频").assertDoesNotExist()
        for (label in listOf("保持语音", "切换视频")) {
            rule.onNodeWithText(label).performScrollTo().assertIsDisplayed().performClick()
            control("挂断")
        }
        rule.runOnIdle { check(actions == listOf("accept", "end", "video=false", "video=true")) }
    }
}
