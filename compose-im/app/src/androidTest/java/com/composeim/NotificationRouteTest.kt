package com.composeim

import android.accessibilityservice.AccessibilityService
import android.app.NotificationManager
import android.os.Build
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.cancel
import androidx.compose.ui.test.*
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Test

class NotificationRouteTest : NativeUiFixture() {
    @Test fun remoteConsentIsSeparate() = fixture { context, name, account, _ ->
        if (Build.VERSION.SDK_INT >= 33) {
            InstrumentationRegistry.getInstrumentation().uiAutomation.grantRuntimePermission(
                context.packageName, android.Manifest.permission.POST_NOTIFICATIONS)
        }
        val id = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "推送设置")) }
        val calls = java.util.concurrent.atomic.AtomicInteger()
        val channel = RemotePushChannel { owner ->
            check(id == owner)
            calls.incrementAndGet()
            kotlinx.coroutines.flow.flowOf(PushRegistration("fixture", PushEnvironment.DEVELOPMENT, UUID.randomUUID().toString()))
        }
        val model = NativeModel(context, account, remotePush = channel)
        try {
            rule.setContent { NativeApp(model) }
            tap("我的")
            rule.waitUntil(15000) { model.ui.value.pushStatus == PushStatus.OFF }
            check(calls.get() == 0)
            val toggle = rule.onNodeWithTag("remote-push")
            toggle.performScrollTo().assertIsOff().performClick()
            waitFor(hasText("未能确认推送状态"))
            check(calls.get() == 1 && !model.ui.value.alertsEnabled)
            toggle.assertIsOn().performClick()
            waitFor(hasText("已关闭"))
            toggle.assertIsOff()
            check(model.ui.value.pushStatus == PushStatus.OFF)
        } finally {
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }

    @Test fun systemNotificationOpensRoom() = fixture { context, name, account, peer ->
        check(Build.VERSION.SDK_INT >= 29)
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val args = InstrumentationRegistry.getArguments()
        check(BuildConfig.ACCOUNT_BASE == "https://localhost:" + args.getString("accountPort"))
        check(BuildConfig.GATEWAY_HOST == "localhost" && BuildConfig.GATEWAY_PORT.toString() == args.getString("gatewayPort"))
        val automation = instrumentation.uiAutomation
        val initialFlags = automation.serviceInfo.flags
        if (Build.VERSION.SDK_INT >= 33) {
            automation.grantRuntimePermission(context.packageName, android.Manifest.permission.POST_NOTIFICATIONS)
        }
        val owner = runBlocking { account.signIn("user_$name", UUID.randomUUID().toString(), Registration("id$name", "通知接收")) }
        val other = runBlocking { peer.signIn("peer_$name", UUID.randomUUID().toString(), Registration("to$name", "通知发送")) }
        val room = runBlocking {
            val first = account.contacts(owner)
            val second = peer.contacts(other)
            first.change(first.prepare(first.state(other.user), ContactAction.REQUEST))
            second.change(second.prepare(second.state(owner.user), ContactAction.ACCEPT))
            first.openDirectRoom(ContactCommand(owner.user, other.user, null, 0))
        }
        val model = NativeModel(context, account)
        val manager = context.getSystemService(NotificationManager::class.java)
        try {
            withMainActivity(context, model) { scenario ->
                runBlocking {
                    withTimeout(30000) {
                        while (!model.ui.value.online || model.ui.value.rooms.none { it.entry.room == room }) delay(100)
                        check(model.ui.value.pushStatus == PushStatus.UNCONFIGURED)
                    }
                    scenario.onActivity { model.notifications(true) }
                    check(model.ui.value.alertsEnabled)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME))
                    withTimeout(15000) {
                        while (scenario.state.isAtLeast(androidx.lifecycle.Lifecycle.State.RESUMED)) delay(100)
                    }
                    val outbox = MessageOutbox(context, other)
                    val sent = peer.withRealtime { outbox.deliver(it, outbox.enqueue(room, "notification-$name")) as Delivery.Sent }
                    withTimeout(25000) {
                        while (manager.activeNotifications.none { it.id == 1 }) delay(100)
                    }
                    check(model.ui.value.selected == null)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_NOTIFICATIONS))
                    automation.serviceInfo = automation.serviceInfo.apply {
                        flags = flags or android.accessibilityservice.AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS or
                            android.accessibilityservice.AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS or
                            android.accessibilityservice.AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
                    }
                    withTimeout(12000) {
                        while (true) {
                            delay(200)
                            val roots = automation.windows.mapNotNull { it.root } + listOfNotNull(automation.rootInActiveWindow)
                            val bounds = mutableSetOf<android.graphics.Rect>()
                            fun visit(node: android.view.accessibility.AccessibilityNodeInfo) {
                                if (node.text?.toString() == "收到新消息" ||
                                    node.contentDescription?.contains("点按查看会话") == true) {
                                    val box = android.graphics.Rect()
                                    node.getBoundsInScreen(box)
                                    if (!box.isEmpty) bounds.add(box)
                                }
                                for (i in 0 until node.childCount) node.getChild(i)?.let(::visit)
                            }
                            roots.filter { it.packageName == "com.android.systemui" }.forEach(::visit)
                            val area = bounds.singleOrNull() ?: continue
                            android.os.ParcelFileDescriptor.AutoCloseInputStream(
                                automation.executeShellCommand("input tap ${area.centerX()} ${area.centerY()}")
                            ).use { it.readBytes() }
                            break
                        }
                    }
                    withTimeout(25000) {
                        while (model.ui.value.selected != room || model.ui.value.messages.none { it.id == sent.message }) delay(100)
                    }
                    check(model.ui.value.messages.single { it.id == sent.message }.sender == other.user)
                    waitFor(hasText("notification-$name"))
                    val draft = "未发送草稿-$name"
                    rule.onNodeWithTag("message").performClick().performTextInput(draft)
                    suspend fun keyboard(visible: Boolean) = withTimeout(10000) {
                        var matches = false
                        while (!matches) {
                            delay(100)
                            scenario.onActivity { activity ->
                                val view = activity.window.decorView
                                val insets = androidx.core.view.ViewCompat.getRootWindowInsets(view)
                                matches = insets?.isVisible(androidx.core.view.WindowInsetsCompat.Type.ime()) == visible
                            }
                        }
                    }
                    keyboard(true)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                    keyboard(false)
                    check(model.ui.value.selected == room)
                    suspend fun rotate(rotation: Int, orientation: Int) {
                        check(automation.setRotation(rotation))
                        withTimeout(15000) {
                            while (context.resources.configuration.orientation != orientation) delay(100)
                        }
                        waitFor(hasTestTag("message") and hasText(draft))
                        check(model.ui.value.selected == room)
                        check(model.ui.value.messages.single().id == sent.message)
                    }
                    try {
                        rotate(android.app.UiAutomation.ROTATION_FREEZE_90, android.content.res.Configuration.ORIENTATION_LANDSCAPE)
                        rotate(android.app.UiAutomation.ROTATION_FREEZE_0, android.content.res.Configuration.ORIENTATION_PORTRAIT)
                    } finally {
                        automation.setRotation(android.app.UiAutomation.ROTATION_UNFREEZE)
                    }
                    keyboard(false)
                    check(automation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK))
                    waitFor(hasContentDescription("搜索"))
                    check(model.ui.value.selected == null)
                    tap(model.ui.value.rooms.single { it.entry.room == room }.title())
                    waitFor(hasTestTag("message") and hasText(draft))
                    check(model.ui.value.selected == room)
                }
            }
        } finally {
            automation.serviceInfo = automation.serviceInfo.apply { flags = initialFlags }
            manager.cancelAll()
            runBlocking { account.signOut() }
        }
    }
}
