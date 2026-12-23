package com.composeim

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.UiAutomation
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.mutableStateOf
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.CallPhase
import com.composeim.client.DirectCall
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import org.junit.Assume.assumeTrue
import org.junit.Test

/** Run only on a dedicated emulator with TalkBack already enabled. Never changes device settings. */
class TalkBackCallTest {
    @Test fun focusAndActivateCallActions() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("talkBackCall") == "true")
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val automation = instrumentation.getUiAutomation(UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)
        val context = instrumentation.targetContext
        val manager = context.getSystemService(AccessibilityManager::class.java)
        val controls = mutableStateOf(CallControls())
        val ended = AtomicBoolean()
        val call = DirectCall(UUID.randomUUID(), UUID.randomUUID(), UUID.randomUUID(), true, CallPhase.CONNECTED, 0)

        fun await(label: String, condition: () -> Boolean) {
            val deadline = SystemClock.elapsedRealtime() + 12000
            while (!condition()) {
                check(SystemClock.elapsedRealtime() < deadline) { label }
                SystemClock.sleep(100)
            }
        }
        fun serviceActive() = manager.isTouchExplorationEnabled &&
            manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
                .any { it.resolveInfo.serviceInfo.packageName == "com.google.android.marvin.talkback" }
        fun find(node: AccessibilityNodeInfo, label: String): AccessibilityNodeInfo? {
            if (node.contentDescription?.toString() == label && node.isVisibleToUser && node.isClickable) return node
            return (0 until node.childCount).firstNotNullOfOrNull { node.getChild(it)?.let { child -> find(child, label) } }
        }
        fun focused(label: String) = automation.rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY)
            ?.contentDescription?.toString() == label
        fun focus(label: String) {
            await("No accessible button for $label") {
                val root = automation.rootInActiveWindow ?: return@await false
                if (root.packageName != context.packageName) return@await false
                val button = find(root, label) ?: return@await false
                if (!button.isAccessibilityFocused) button.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS)
                focused(label)
            }
        }
        val nonce = checkNotNull(InstrumentationRegistry.getArguments().getString("gestureNonce"))
        var step = 0
        fun gesture(label: String, action: String) {
            await("Expected accessibility focus on $label") { focused(label) }
            SystemClock.sleep(450)
            check(serviceActive() && focused(label)) { "Lost focus before activating $label" }
            // Emulator touchscreen events go through TalkBack's gesture recognizer.
            Log.i("IMCallFocus", "$nonce $action ${++step}")
        }
        await("TalkBack with touch exploration is required", ::serviceActive)
        ActivityScenario.launch(ComponentActivity::class.java).use { scenario ->
            scenario.onActivity { activity ->
                activity.setContent {
                    MaterialTheme {
                        CallPanel(call, "通话测试", true, controls.value, false, false, false, true,
                            onMute = { controls.value = controls.value.copy(muted = !controls.value.muted) },
                            onCamera = { controls.value = controls.value.copy(cameraOff = !controls.value.cameraOff) },
                            onSwitch = {}, onAccept = {}, onVideo = {}, onEnd = { ended.set(true) }, media = {})
                    }
                }
            }
            instrumentation.waitForIdleSync()
            automation.waitForIdle(700, 7000)
            focus("静音")
            gesture("静音", "tap")
            await("Mute activation") { controls.value.muted && focused("取消静音") }
            gesture("取消静音", "right")
            gesture("关闭摄像头", "left")
            gesture("取消静音", "right")
            gesture("关闭摄像头", "tap")
            await("Camera activation") { controls.value.cameraOff && focused("打开摄像头") }
            gesture("打开摄像头", "right")
            gesture("切换前后摄像头", "right")
            gesture("转语音", "right")
            gesture("挂断", "tap")
            await("End activation") { ended.get() }
        }
    }
}
