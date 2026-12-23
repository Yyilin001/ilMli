package com.composeim

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.UiAutomation
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityManager
import android.view.accessibility.AccessibilityNodeInfo
import androidx.test.platform.app.InstrumentationRegistry

internal class TalkBackSession(private val fixture: NativeUiFixture, private val nonce: String) {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    val automation = instrumentation.getUiAutomation(UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)
    private val app = instrumentation.targetContext
    private val manager = app.getSystemService(AccessibilityManager::class.java)
    private fun active() = manager.isTouchExplorationEnabled &&
        manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            .any { it.resolveInfo.serviceInfo.packageName == "com.google.android.marvin.talkback" }
    private fun root() = automation.rootInActiveWindow?.takeIf { it.packageName == app.packageName }
    fun focused() = root()?.findFocus(AccessibilityNodeInfo.FOCUS_ACCESSIBILITY)
    private fun AccessibilityNodeInfo.label() = listOfNotNull(text, contentDescription, stateDescription).joinToString(" ")
    private fun AccessibilityNodeInfo.describeFocus(): String {
        val children = (0 until childCount).mapNotNull { getChild(it)?.label() }
        return "$className ${label()} $children ${actionList.mapNotNull { it.label }}"
    }
    fun await(label: String, condition: () -> Boolean) {
        val deadline = SystemClock.elapsedRealtime() + 10000
        while (!condition()) {
            check(SystemClock.elapsedRealtime() < deadline) { "Expected $label, focused ${focused()?.describeFocus()}" }
            fixture.rule.waitForIdle()
            SystemClock.sleep(100)
        }
    }
    private fun find(node: AccessibilityNodeInfo, label: String): AccessibilityNodeInfo? {
        if (node.isVisibleToUser && label in node.label()) return node
        return (0 until node.childCount).firstNotNullOfOrNull { node.getChild(it)?.let { child -> find(child, label) } }
    }
    fun focus(label: String) {
        await(label) {
            val node = root()?.let { find(it, label) } ?: return@await false
            if (!node.isAccessibilityFocused) node.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS)
            focused()?.label()?.contains(label) == true
        }
    }
    // TalkBack navigates the merged clickable node. Compose can expose its text on a child.
    fun focusButton(label: String) {
        await(label) {
            val text = root()?.let { find(it, label) } ?: return@await false
            val node = generateSequence(text) { it.parent }.firstOrNull { it.isClickable } ?: return@await false
            if (!node.isAccessibilityFocused) node.performAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS)
            focused() == node
        }
    }
    private var step = 0
    fun gesture(label: String, action: String) {
        fun matches() = focused()?.let { node ->
            label in node.label() || ((node.isScreenReaderFocusable || node.isClickable) && find(node, label) != null)
        } == true
        await(label, ::matches)
        SystemClock.sleep(450)
        check(active() && matches()) { "Lost focus on $label" }
        if (action == "tap" || label.startsWith("重试")) check(focused()?.isClickable == true)
        Log.i("IMCallFocus", "$nonce $action ${++step}")
    }

    init {
        check(android.os.Build.VERSION.SDK_INT >= 30)
        await("TalkBack", ::active)
        fixture.rule.waitForIdle()
        automation.waitForIdle(700, 6000)
    }
}
