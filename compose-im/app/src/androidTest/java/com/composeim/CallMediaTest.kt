package com.composeim

import android.Manifest
import android.app.UiAutomation
import android.hardware.camera2.CameraManager
import android.os.Handler
import android.os.Looper
import java.util.concurrent.ConcurrentHashMap
import android.content.res.Configuration
import androidx.activity.compose.setContent
import android.accessibilityservice.AccessibilityServiceInfo
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo
import androidx.lifecycle.Lifecycle
import androidx.compose.ui.test.*
import androidx.lifecycle.viewModelScope
import androidx.test.platform.app.InstrumentationRegistry
import com.composeim.client.*
import io.livekit.android.LiveKit
import io.livekit.android.LiveKitOverrides
import io.livekit.android.events.RoomEvent
import io.livekit.android.util.LoggingLevel
import io.livekit.android.util.LKLog
import io.livekit.android.room.Room
import io.livekit.android.room.track.Track
import java.util.UUID
import java.util.concurrent.atomic.AtomicReference
import javax.net.ssl.SSLContext
import kotlinx.coroutines.*
import okhttp3.OkHttpClient
import org.junit.Assume.assumeTrue
import org.junit.Test

class CallMediaTest : GatewayUiFixture() {
    @Test fun exchange() = fixture { context, _, account, _ ->
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("mediaPort"))
        val roomId = UUID.fromString(args.getString("swiftRoom"))
        val caller = args.getString("role") == "caller"
        val nonce = checkNotNull(args.getString("fixture"))
        val handle = (if (caller || args.containsKey("appleMedia")) "android" else "swift") + nonce
        val interruptScan = !caller && !args.containsKey("appleMedia")
        val cameras = context.getSystemService(CameraManager::class.java)
        val available = ConcurrentHashMap<String, Boolean>()
        val monitor = object : CameraManager.AvailabilityCallback() {
            override fun onCameraAvailable(cameraId: String) { available[cameraId] = true }
            override fun onCameraUnavailable(cameraId: String) { available[cameraId] = false }
        }
        fun awaitCamera(busy: Boolean) {
            val ids = cameras.cameraIdList
            check(ids.isNotEmpty())
            rule.waitUntil(15000) {
                if (busy) ids.any { available[it] == false } else ids.all { available[it] == true }
            }
        }
        val draft = "unfinished-$nonce"
        val media = AtomicReference<Room>()
        val trust = trustManager()
        val socketFactory = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trust), null) }.socketFactory
        val http = OkHttpClient.Builder().sslSocketFactory(socketFactory, trust).build()
        val trace = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
        fun timeline(event: String) = Log.i("IMMedia", "$nonce rtc " + System.currentTimeMillis() + " " + event)
        val previousLogger = LiveKit.logger
        val previousLevel = LiveKit.loggingLevel
        LiveKit.logger = object : LKLog.Logger {
            override fun log(priority: LoggingLevel, t: Throwable?, message: String) {
                // Never forward signaling payloads, SDP, credentials or exception text to logcat.
                val kind = when {
                    message.contains("error setting remote description") -> "remote-description"
                    message.contains("offer", ignoreCase = true) -> "offer"
                    message.contains("answer", ignoreCase = true) -> "answer"
                    message.contains("signal", ignoreCase = true) -> "signal"
                    message.contains("subscribe", ignoreCase = true) -> "subscribe"
                    message.contains("publish", ignoreCase = true) -> "publish"
                    else -> return
                }
                timeline("$priority $kind")
            }
        }
        LiveKit.loggingLevel = LoggingLevel.WARN
        val model = NativeModel(context, account) { app, ticket ->
            check(ticket.endpoint == "wss://localhost:" + args.getString("mediaPort"))
            LiveKit.create(app, overrides = LiveKitOverrides(okHttpClient = http)).also { room ->
                media.set(room)
                trace.launch(start = CoroutineStart.UNDISPATCHED) {
                    room.events.events.collect { event ->
                        when (event) {
                            is RoomEvent.TrackPublished -> timeline("published ${event.publication.kind} local=${event.participant === room.localParticipant}")
                            is RoomEvent.TrackSubscribed -> timeline("subscribed ${event.track.kind}")
                            is RoomEvent.TrackSubscriptionFailed -> timeline("subscription-failed")
                            is RoomEvent.Connected -> timeline("joined")
                            is RoomEvent.Reconnecting -> timeline("reconnecting")
                            is RoomEvent.Disconnected -> timeline("disconnected")
                            else -> Unit
                        }
                    }
                }
            }
        }
        fun report(stage: String) { Log.i("IMMedia", "$nonce $stage") }
        fun awaitHangup() {
            val room = checkNotNull(media.get())
            rule.waitUntil(30000) {
                val state = model.ui.value
                state.call == null && state.ticket == null && model.callMedia.media.value.room == null &&
                    room.state == Room.State.DISCONNECTED
            }
            rule.waitForIdle()
            rule.onAllNodesWithContentDescription("挂断").assertCountEquals(0)
        }
        fun barrier(phase: String) {
            report(phase)
            rule.waitUntil(40000) { java.io.File(context.filesDir, phase).exists() }
        }
        fun click(label: String) {
            waitFor(hasContentDescription(label))
            val node = rule.onNodeWithContentDescription(label)
            node.assertIsDisplayed().performClick()
        }
        suspend fun Track.counter(key: String): Double = getRTCStats()?.statsMap?.values.orEmpty()
            .filter { it.type == "inbound-rtp" }.sumOf { (it.members[key] as? Number)?.toDouble() ?: 0.0 }
        fun checkMedia() = runBlocking {
            withTimeout(35000) {
                var previousAudio: Track? = null
                var previousVideo: Track? = null
                var startPackets = 0L
                var startFrames = 0L
                var startEnergy = 0.0
                val syntheticPeer = args.containsKey("appleMedia")
                var tries = 0
                while (true) {
                    delay(250)
                    if (++tries % 32 == 0) {
                        val local = media.get()?.localParticipant
                        val peer = media.get()?.remoteParticipants?.values?.singleOrNull()
                        report("local mic=${local?.isMicrophoneEnabled} camera=${local?.isCameraEnabled} " +
                            "remote mic=${peer?.isMicrophoneEnabled} camera=${peer?.isCameraEnabled}")
                    }
                    val remote = media.get()?.remoteParticipants?.values?.singleOrNull() ?: continue
                    if (!remote.isCameraEnabled || !remote.isMicrophoneEnabled) continue
                    val audio = remote.audioTrackPublications.firstNotNullOfOrNull { it.second } ?: continue
                    val video = remote.videoTrackPublications.firstNotNullOfOrNull { it.second } ?: continue
                    val packets = audio.counter("packetsReceived").toLong()
                    val frames = video.counter("framesDecoded").toLong()
                    val energy = if (syntheticPeer) audio.counter("totalAudioEnergy") else 0.0
                    if (tries % 32 == 0) report("received packets=$packets frames=$frames energy=$energy")
                    if (audio !== previousAudio || video !== previousVideo || packets < startPackets || frames < startFrames || energy < startEnergy) {
                        previousAudio = audio
                        previousVideo = video
                        startPackets = packets
                        startFrames = frames
                        startEnergy = energy
                    } else if (packets - startPackets >= 5 && frames - startFrames >= 3 &&
                        (!syntheticPeer || energy > startEnergy)) {
                        if (syntheticPeer) report("audioEnergy=+${energy - startEnergy}")
                        report("audioPackets=+${packets - startPackets} videoFrames=+${frames - startFrames}")
                        break
                    }
                }
            }
        }
        try {
            fun showApp() {
                rule.activityRule.scenario.onActivity { activity ->
                    activity.setContent { NativeApp(model) }
                }
            }
            showApp()
            enter("account", handle)
            enter("password", "isolated-e2e-password")
            rule.onNodeWithTag("submit").performScrollTo().performClick()
            rule.waitUntil(30000) { model.ui.value.online && model.ui.value.rooms.any { it.entry.room == roomId } }
            tap(model.ui.value.rooms.single { it.entry.room == roomId }.title())
            waitFor(hasTestTag("message"))
            // On clean test devices deny one real runtime prompt before permitting the retry.
            val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
            val flags = automation.serviceInfo.flags
            try {
                automation.serviceInfo = automation.serviceInfo.apply {
                    this.flags = flags or AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS or
                        AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS or
                        AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS
                }
                click(if (caller) "视频通话" else "语音通话")
                val controllers = setOf("com.android.permissioncontroller", "com.google.android.permissioncontroller")
                fun denyButton(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
                    if (node.viewIdResourceName?.endsWith(":id/permission_deny_button") == true &&
                        node.isVisibleToUser && node.isEnabled) return node
                    return (0 until node.childCount).firstNotNullOfOrNull { node.getChild(it)?.let(::denyButton) }
                }
                var nextTap = android.os.SystemClock.uptimeMillis() + 650
                rule.waitUntil(15000) {
                    if (model.ui.value.notice != null && rule.activityRule.scenario.state == Lifecycle.State.RESUMED)
                        return@waitUntil true
                    if (android.os.SystemClock.uptimeMillis() < nextTap) return@waitUntil false
                    val root = automation.windows.mapNotNull { it.root }
                        .firstOrNull { it.packageName?.toString() in controllers } ?: return@waitUntil false
                    val button = denyButton(root) ?: return@waitUntil false
                    val box = android.graphics.Rect()
                    button.getBoundsInScreen(box)
                    if (box.isEmpty) return@waitUntil false
                    android.os.ParcelFileDescriptor.AutoCloseInputStream(
                        automation.executeShellCommand("input tap ${box.centerX()} ${box.centerY()}")
                    ).use { it.readBytes() }
                    nextTap = android.os.SystemClock.uptimeMillis() + 1000
                    false
                }
                waitFor(hasText(if (caller) "请在系统设置中允许相机访问" else "请在系统设置中允许麦克风访问"))
                check(model.ui.value.call == null && model.ui.value.ticket == null && media.get() == null)
                report(if (caller) "camera-denied" else "mic-denied")
                if (!caller) automation.grantRuntimePermission(context.packageName, Manifest.permission.RECORD_AUDIO)
                automation.grantRuntimePermission(context.packageName, Manifest.permission.CAMERA)
            } finally {
                automation.serviceInfo = automation.serviceInfo.apply { this.flags = flags }
            }
            rule.waitUntil(15000) { model.ui.value.notice == null && model.ui.value.online }
            if (interruptScan) {
                cameras.registerAvailabilityCallback(monitor, Handler(Looper.getMainLooper()))
                awaitCamera(false)
                click("返回")
                tap("联系人")
                tap("通过邀请加入群聊")
                waitFor(hasTestTag("invite-input"))
                rule.onNodeWithTag("invite-input").performTextReplacement(draft)
                tap("扫描二维码")
                waitFor(hasText("取消扫描"))
                awaitCamera(true)
                rule.activityRule.scenario.moveToState(Lifecycle.State.STARTED)
                awaitCamera(false)
                rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
                awaitCamera(true)
                report("scanner-active")
            }
            report("ready")
            if (caller) {
                click("视频通话")
                report("dialed")
            } else {
                rule.waitUntil(60000) { model.ui.value.call?.phase == CallPhase.INCOMING }
                rule.waitUntil(15000) { model.ui.value.notice == null }
                if (interruptScan) {
                    waitFor(hasText("通话期间请粘贴邀请链接"))
                    rule.onAllNodesWithText("取消扫描").assertCountEquals(0)
                    awaitCamera(false)
                    report("scanner-released")
                }
                click("接听")
                report("answered")
            }
            try {
                waitFor(hasText("通话中"))
            } catch (failure: Throwable) {
                val state = model.ui.value
                report("timeout online=${state.online} phase=${state.call?.phase} grant=${state.ticket != null} room=${media.get()?.state}")
                throw failure
            }
            val call = checkNotNull(model.ui.value.call)
            check(call.room == roomId && call.video && call.phase == CallPhase.CONNECTED)
            report("connected ${call.id}")
            checkMedia()
            val originalRoom = checkNotNull(media.get())
            barrier("initial")
            if (caller) {
                click("关闭摄像头")
                rule.waitUntil(20000) { !originalRoom.localParticipant.isCameraEnabled }
                check(originalRoom.localParticipant.isMicrophoneEnabled)
            } else {
                waitFor(hasText("对方已关闭摄像头"))
            }
            check(model.ui.value.call?.video == true)
            if (caller || args.containsKey("appleMedia")) {
                val oldGrant = checkNotNull(model.ui.value.ticket)
                val oldSocket = checkNotNull(gateway.get())
                oldSocket.close()
                rule.waitUntil(15000) {
                    val state = model.ui.value
                    check(state.call?.id == call.id && media.get() === originalRoom)
                    state.online && gateway.get() !== oldSocket && state.ticket != null && state.ticket !== oldGrant
                }
                if (caller) check(!originalRoom.localParticipant.isCameraEnabled)
                report("signaling-recovered")
            }
            barrier("camera-off")
            if (caller) {
                click("静音")
                rule.waitUntil(15000) { !originalRoom.localParticipant.isMicrophoneEnabled }
                fun rotate(rotation: Int, orientation: Int) {
                    val previous = rule.activity
                    check(automation.setRotation(rotation))
                    rule.waitUntil(15000) {
                        context.resources.configuration.orientation == orientation &&
                            rule.activityRule.scenario.state == Lifecycle.State.RESUMED &&
                            rule.activity !== previous
                    }
                    showApp()
                    waitFor(hasContentDescription("打开摄像头"))
                    waitFor(hasContentDescription("取消静音"))
                    rule.onNodeWithContentDescription("挂断").assertIsDisplayed()
                    check(media.get() === originalRoom && model.ui.value.call?.id == call.id)
                    check(!originalRoom.localParticipant.isMicrophoneEnabled && !originalRoom.localParticipant.isCameraEnabled)
                }
                try {
                    rotate(UiAutomation.ROTATION_FREEZE_90, Configuration.ORIENTATION_LANDSCAPE)
                    rotate(UiAutomation.ROTATION_FREEZE_0, Configuration.ORIENTATION_PORTRAIT)
                } finally {
                    automation.setRotation(UiAutomation.ROTATION_UNFREEZE)
                }
                report("rotated-muted")
                click("取消静音")
                click("打开摄像头")
            }
            checkMedia()
            barrier("camera-on")
            if (caller) {
                click("静音")
                waitFor(hasContentDescription("取消静音"))
                rule.waitUntil(15000) { !originalRoom.remoteParticipants.values.single().isMicrophoneEnabled }
                waitFor(hasText("对方已静音"))
                click("取消静音")
                rule.waitUntil(20000) { media.get().remoteParticipants.values.singleOrNull()?.isMicrophoneEnabled == true }
                report("mute-verified")
                click("转语音")
                waitFor(hasContentDescription("转视频"))
                rule.waitUntil(20000) { !media.get().localParticipant.isCameraEnabled }
                click("转视频")
            } else {
                waitFor(hasText("对方已静音"))
                click("静音")
                waitFor(hasContentDescription("取消静音"))
                rule.waitUntil(20000) { media.get().remoteParticipants.values.singleOrNull()?.isMicrophoneEnabled == true }
                click("取消静音")
                report("mute-verified")
                rule.waitUntil(20000) { model.ui.value.call?.video == false }
                rule.waitUntil(20000) { !media.get().localParticipant.isCameraEnabled }
                waitFor(hasText("切换视频"))
                tap("切换视频")
            }
            rule.waitUntil(20000) { model.ui.value.call?.video == true && media.get().localParticipant.isCameraEnabled }
            checkMedia()
            barrier("upgraded")
            if (caller) {
                val scenario = rule.activityRule.scenario
                scenario.moveToState(Lifecycle.State.STARTED)
                rule.waitUntil(20000) {
                    !originalRoom.localParticipant.isMicrophoneEnabled && !originalRoom.localParticipant.isCameraEnabled
                }
                barrier("paused")
                scenario.moveToState(Lifecycle.State.RESUMED)
                rule.waitUntil(20000) {
                    originalRoom.localParticipant.isMicrophoneEnabled && originalRoom.localParticipant.isCameraEnabled
                }
            } else {
                waitFor(hasText("对方已静音"))
                waitFor(hasText("对方已关闭摄像头"))
                barrier("paused")
            }
            checkMedia()
            barrier("resumed")
            if (args.getString("longCall") == "true") {
                val originalExpiry = checkNotNull(model.ui.value.ticket).expires
                rule.waitUntil(210000) {
                    check(model.ui.value.call?.id == call.id) { "Call ended before grant renewal" }
                    model.ui.value.ticket?.let { it.call == call.id && it.expires > originalExpiry } == true
                }
                rule.waitUntil(50000) { System.currentTimeMillis() > originalExpiry }
                checkMedia()
                check(media.get() === originalRoom)
                barrier("renewed")
            }
            if (!caller) click("挂断")
            awaitHangup()
            if (interruptScan) {
                awaitCamera(false)
                waitFor(hasText("扫描二维码"))
                rule.onAllNodesWithText("取消扫描").assertCountEquals(0)
                val input = model.ui.value.invitations.screen as InviteScreen.Input
                check(input.text == draft)
                tap("扫描二维码")
                waitFor(hasText("取消扫描"))
                awaitCamera(true)
                tap("取消扫描")
                awaitCamera(false)
                check(input.text == draft)
                tap("关闭")
                report("scanner-restored")
            }
            report("ended")
            val ids = mutableSetOf(call.id)
            repeat(args.getString("redials")?.toInt() ?: 0) { index ->
                val phase = "redial-${index + 1}"
                val before = media.get()
                barrier("$phase-ready")
                if (caller) click("视频通话") else {
                    rule.waitUntil(30000) { model.ui.value.call?.phase == CallPhase.INCOMING }
                    click("接听")
                }
                waitFor(hasText("通话中"))
                val next = checkNotNull(model.ui.value.call)
                check(next.room == roomId && next.phase == CallPhase.CONNECTED && next.video && ids.add(next.id))
                rule.waitUntil(15000) { media.get() !== before && model.ui.value.ticket?.call == next.id }
                report("$phase connected ${next.id}")
                checkMedia()
                barrier("$phase-received")
                if (!caller) click("挂断")
                awaitHangup()
                if (interruptScan) awaitCamera(false)
            }
        } finally {
            trace.cancel()
            LiveKit.loggingLevel = previousLevel
            LiveKit.logger = previousLogger
            if (interruptScan) cameras.unregisterAvailabilityCallback(monitor)
            model.viewModelScope.cancel()
            runBlocking { account.signOut() }
        }
    }
}
