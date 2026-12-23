package com.composeim

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.composeim.client.*
import com.twilio.audioswitch.AudioDevice
import io.livekit.android.audio.AudioSwitchHandler
import io.livekit.android.renderer.TextureViewRenderer
import io.livekit.android.room.Room
import io.livekit.android.room.track.LocalVideoTrack
import io.livekit.android.room.track.VideoTrack
import java.util.Locale
import java.util.UUID
import kotlinx.coroutines.delay

private val CallStageTop = Color(0xFF212328)
private val CallStageMid = Color(0xFF14161A)
private val CallStageBottom = Color(0xFF0A0B0D)
private val CallAcceptGreen = Color(0xFF34C759)
private val CallHangupRed = Color(0xFFFF3B30)
private val CallGlassSurface = Color(0x26FFFFFF)
private val CallGlassBorder = Color(0x24FFFFFF)
private val CallDockSurface = Color(0x1EFFFFFF)

internal fun formatCallDuration(totalSeconds: Long): String {
    val clamped = totalSeconds.coerceAtLeast(0L)
    val hours = clamped / 3600L
    val minutes = (clamped % 3600L) / 60L
    val seconds = clamped % 60L
    return if (hours > 0L) {
        String.format(Locale.US, "%02d:%02d:%02d", hours, minutes, seconds)
    } else {
        String.format(Locale.US, "%02d:%02d", minutes, seconds)
    }
}

/** Matches iOS `CallSessionCoordinator.bannerText(for:isOutgoing:)` and `AppCallManager`. */
internal fun formatCallEndedNotice(event: CallEndedEvent, nowMillis: Long = System.currentTimeMillis()): String {
    val connectedAt = event.connectedAtMillis
    if (event.reason == CallEndReason.COMPLETED && connectedAt != null) {
        val elapsedSeconds = ((nowMillis - connectedAt) / 1000L).coerceIn(0L, 86400L * 7L)
        return "通话时长 ${formatCallDuration(elapsedSeconds)}"
    }
    return when (event.reason) {
        CallEndReason.COMPLETED -> "通话已结束"
        CallEndReason.CANCELLED -> if (event.outgoing) "已取消" else "对方已取消"
        CallEndReason.REJECTED -> if (event.outgoing) "对方已拒绝" else "已拒绝"
        CallEndReason.MISSED -> if (event.outgoing) "对方无应答" else "未接来电"
        CallEndReason.BUSY -> "对方正在通话中"
        CallEndReason.FAILED -> "通话连接失败，请稍后重试"
        CallEndReason.ANSWERED_ELSEWHERE -> "已在其他设备接听"
    }
}

@Composable
private fun mediaPermission(model: NativeModel, permitted: (Boolean) -> Unit): (Boolean) -> Unit {
    val context = LocalContext.current
    val current by rememberUpdatedState(permitted)
    var video by rememberSaveable { mutableStateOf(false) }
    fun granted(permission: String) = context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        when {
            !granted(Manifest.permission.RECORD_AUDIO) -> model.notice("请在系统设置中允许麦克风访问")
            video && !granted(Manifest.permission.CAMERA) -> model.notice("请在系统设置中允许相机访问")
            else -> current(video)
        }
    }
    return { camera ->
        video = camera
        val needed = if (camera) arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.CAMERA)
            else arrayOf(Manifest.permission.RECORD_AUDIO)
        if (needed.all(::granted)) current(camera) else launcher.launch(needed)
    }
}

@Composable
internal fun rememberDialAction(room: UUID, model: NativeModel): (Boolean) -> Unit =
    mediaPermission(model) { model.dial(room, it) }

@Composable
internal fun DialButtons(room: UUID, model: NativeModel) {
    val dial = rememberDialAction(room, model)
    IconButton({ dial(false) }) { Icon(Icons.Default.Call, "语音通话") }
    IconButton({ dial(true) }) { Icon(Icons.Default.Videocam, "视频通话") }
}

@Composable
private fun CameraFeed(room: Room, track: VideoTrack, modifier: Modifier) {
    key(track) {
        AndroidView(factory = { context ->
            TextureViewRenderer(context).also {
                room.initVideoRenderer(it)
                track.addRenderer(it)
            }
        }, modifier = modifier, onRelease = {
            track.removeRenderer(it)
            it.release()
        })
    }
}

@Composable
private fun AudioOutput(handler: AudioSwitchHandler) {
    var devices by remember(handler) { mutableStateOf(handler.availableAudioDevices.toList()) }
    var selected by remember(handler) { mutableStateOf(handler.selectedAudioDevice) }
    var expanded by remember { mutableStateOf(false) }
    DisposableEffect(handler) {
        val listener: (List<AudioDevice>, AudioDevice?) -> Unit = { available, current ->
            devices = available.toList()
            selected = current
        }
        handler.registerAudioDeviceChangeListener(listener)
        onDispose { handler.unregisterAudioDeviceChangeListener(listener) }
    }
    fun label(device: AudioDevice?) = when (device) {
        is AudioDevice.Speakerphone -> "扬声器"
        is AudioDevice.Earpiece -> "听筒"
        is AudioDevice.WiredHeadset -> "有线耳机"
        is AudioDevice.BluetoothHeadset -> device.name
        else -> "音频输出"
    }
    Box {
        Surface(
            onClick = { if (devices.size > 1) expanded = true },
            enabled = devices.size > 1,
            shape = CircleShape,
            color = CallGlassSurface,
            border = BorderStroke(1.dp, CallGlassBorder),
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(
                    imageVector = if (selected is AudioDevice.Speakerphone) Icons.AutoMirrored.Filled.VolumeUp else Icons.Default.Hearing,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(16.dp),
                )
                Text(
                    text = label(selected),
                    color = Color.White,
                    style = MaterialTheme.typography.labelLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        DropdownMenu(expanded, onDismissRequest = { expanded = false }) {
            devices.forEach { device ->
                DropdownMenuItem(text = { Text(label(device)) }, onClick = {
                    expanded = false
                    if (device in handler.availableAudioDevices) handler.selectDevice(device)
                })
            }
        }
    }
}

@Composable
internal fun CallOverlay(call: DirectCall, state: ClientState, model: NativeModel) {
    val conversation = state.rooms.firstOrNull { it.entry.room == call.room }
    val peerDisplay = conversation?.directProfile(state, model)
    val title = conversation?.title(peerDisplay) ?: call.peer.toString().take(8)
    val peerBitmap = profileAvatar(peerDisplay, model)
    val session = model.callMedia
    val media by session.media.collectAsStateWithLifecycle()
    val controls by session.controls.collectAsStateWithLifecycle()
    val active = media.takeIf { it.id == call.id }
    val room = active?.room
    val camera = active?.local as? LocalVideoTrack
    var minimized by remember(call.id) { mutableStateOf(false) }
    val permission = mediaPermission(model) {
        if (call.phase == CallPhase.INCOMING) model.answer(call) else model.video(call, true)
    }
    if (minimized && call.phase == CallPhase.CONNECTED) {
        MinimizedCallPill(
            call = call,
            title = title,
            connected = room != null,
            avatar = peerBitmap,
            onExpand = { minimized = false },
            onEnd = { model.end(call) },
        )
        return
    }
    Dialog(
        onDismissRequest = {},
        properties = DialogProperties(
            dismissOnBackPress = false,
            dismissOnClickOutside = false,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        CallPanel(
            call = call,
            title = title,
            connected = room != null,
            controls = controls,
            reconnecting = active?.reconnecting == true,
            peerMuted = active?.peerMuted == true,
            peerCameraOff = active?.peerCameraOff == true,
            cameraReady = camera != null,
            onMute = session::toggleMute,
            onCamera = session::toggleCamera,
            onSwitch = { camera?.switchCamera() },
            onAccept = { permission(call.video) },
            onVideo = { enable -> if (enable) permission(true) else model.video(call, false) },
            onEnd = { model.end(call) },
            avatar = peerBitmap,
            onMinimize = if (call.phase == CallPhase.CONNECTED) ({ minimized = true }) else null,
        ) {
            if (room != null) {
                (room.audioHandler as? AudioSwitchHandler)?.let { AudioOutput(it) }
                if (call.video) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 340.dp)
                            .clip(RoundedCornerShape(22.dp))
                            .background(Color(0xFF121418))
                            .border(1.dp, CallGlassBorder, RoundedCornerShape(22.dp)),
                    ) {
                        if (!active.peerCameraOff) {
                            active.remote?.let {
                                CameraFeed(room, it, Modifier.fillMaxWidth().aspectRatio(1f))
                            }
                        }
                        active.videoQuality?.let { quality ->
                            Surface(
                                shape = CircleShape,
                                color = Color.Black.copy(alpha = 0.46f),
                                border = BorderStroke(1.dp, Color.White.copy(alpha = 0.18f)),
                                modifier = Modifier.align(Alignment.TopStart).padding(10.dp),
                            ) {
                                Text(
                                    text = quality,
                                    color = Color.White.copy(alpha = 0.92f),
                                    style = MaterialTheme.typography.labelSmall,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                                )
                            }
                        }
                        active.local?.let {
                            CameraFeed(
                                room,
                                it,
                                Modifier
                                    .padding(10.dp)
                                    .size(width = 88.dp, height = 120.dp)
                                    .align(Alignment.TopEnd)
                                    .clip(RoundedCornerShape(16.dp))
                                    .border(1.dp, Color.White.copy(alpha = 0.28f), RoundedCornerShape(16.dp)),
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun Modifier.callAction(label: String) = semantics { contentDescription = label }

@Composable
private fun CallSquircleAvatar(
    title: String,
    bitmap: Bitmap?,
    size: Dp,
    pulsing: Boolean,
) {
    val corner = (size * 0.28f).coerceIn(14.dp, 30.dp)
    Box(contentAlignment = Alignment.Center) {
        if (pulsing) {
            val transition = rememberInfiniteTransition(label = "call-pulse")
            val pulseScale by transition.animateFloat(
                initialValue = 1.0f,
                targetValue = 1.32f,
                animationSpec = infiniteRepeatable(
                    animation = tween(durationMillis = 1650, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Restart,
                ),
                label = "call-pulse-scale",
            )
            val pulseAlpha by transition.animateFloat(
                initialValue = 0.28f,
                targetValue = 0.0f,
                animationSpec = infiniteRepeatable(
                    animation = tween(durationMillis = 1650, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Restart,
                ),
                label = "call-pulse-alpha",
            )
            Box(
                modifier = Modifier
                    .size(size)
                    .scale(pulseScale)
                    .alpha(pulseAlpha)
                    .clip(RoundedCornerShape(corner))
                    .border(2.dp, Color.White, RoundedCornerShape(corner)),
            )
        }
        val image = remember(bitmap) { bitmap?.asImageBitmap() }
        Surface(
            modifier = Modifier.size(size),
            shape = RoundedCornerShape(corner),
            color = Color(0xFF2B2F36),
            border = BorderStroke(1.dp, Color.White.copy(alpha = 0.16f)),
        ) {
            if (image != null) {
                Image(
                    bitmap = image,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                Box(contentAlignment = Alignment.Center, modifier = Modifier.fillMaxSize()) {
                    Text(
                        text = title.trim().firstOrNull()?.uppercase() ?: "?",
                        color = Color.White,
                        style = if (size >= 80.dp) MaterialTheme.typography.headlineLarge
                        else MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
            }
        }
    }
}

@Composable
private fun CallStatusPill(text: String, tint: Color = Color.White) {
    Surface(
        shape = CircleShape,
        color = Color.White.copy(alpha = 0.12f),
        border = BorderStroke(1.dp, Color.White.copy(alpha = 0.14f)),
    ) {
        Text(
            text = text,
            color = tint,
            style = MaterialTheme.typography.labelMedium,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
        )
    }
}

@Composable
private fun MinimizedCallPill(
    call: DirectCall,
    title: String,
    connected: Boolean,
    avatar: Bitmap?,
    onExpand: () -> Unit,
    onEnd: () -> Unit,
) {
    var elapsedSeconds by remember(call.id, connected, call.connectedAtMillis) {
        val origin = call.connectedAtMillis
        mutableLongStateOf(
            if (connected && origin != null) ((System.currentTimeMillis() - origin) / 1000L).coerceAtLeast(0L) else 0L
        )
    }
    LaunchedEffect(call.id, connected, call.connectedAtMillis) {
        if (!connected) return@LaunchedEffect
        val origin = call.connectedAtMillis ?: System.currentTimeMillis()
        while (true) {
            elapsedSeconds = ((System.currentTimeMillis() - origin) / 1000L).coerceAtLeast(0L)
            delay(1000L)
        }
    }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .safeDrawingPadding()
            .padding(top = 64.dp, end = 14.dp),
        contentAlignment = Alignment.TopEnd,
    ) {
        Surface(
            onClick = onExpand,
            shape = RoundedCornerShape(18.dp),
            color = Color(0xEB18191D),
            contentColor = Color.White,
            shadowElevation = 8.dp,
            border = BorderStroke(1.dp, Color.White.copy(alpha = 0.16f)),
            modifier = Modifier.semantics { contentDescription = "展开通话窗口，$title" },
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                CallSquircleAvatar(title = title, bitmap = avatar, size = 32.dp, pulsing = false)
                Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text(
                        text = title,
                        color = Color.White,
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = 112.dp),
                    )
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(CallAcceptGreen))
                        Text(
                            text = if (connected) formatCallDuration(elapsedSeconds) else "连接中…",
                            color = Color.White.copy(alpha = 0.82f),
                            style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
                        )
                    }
                }
                Surface(
                    onClick = onEnd,
                    shape = CircleShape,
                    color = CallHangupRed,
                    modifier = Modifier.size(32.dp).callAction("挂断"),
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(Icons.Default.CallEnd, contentDescription = null, tint = Color.White, modifier = Modifier.size(16.dp))
                    }
                }
            }
        }
    }
}

@Composable
internal fun CallPanel(
    call: DirectCall,
    title: String,
    connected: Boolean,
    controls: CallControls,
    reconnecting: Boolean,
    peerMuted: Boolean,
    peerCameraOff: Boolean,
    cameraReady: Boolean,
    onMute: () -> Unit,
    onCamera: () -> Unit,
    onSwitch: () -> Unit,
    onAccept: () -> Unit,
    onVideo: (Boolean) -> Unit,
    onEnd: () -> Unit,
    avatar: Bitmap? = null,
    onMinimize: (() -> Unit)? = null,
    media: @Composable () -> Unit,
) {
    var elapsedSeconds by remember(call.id, connected, call.connectedAtMillis) {
        val origin = call.connectedAtMillis
        mutableLongStateOf(
            if (connected && origin != null) ((System.currentTimeMillis() - origin) / 1000L).coerceAtLeast(0L) else 0L
        )
    }
    LaunchedEffect(call.id, connected, call.connectedAtMillis) {
        if (!connected) {
            elapsedSeconds = 0L
            return@LaunchedEffect
        }
        val origin = call.connectedAtMillis ?: System.currentTimeMillis()
        while (true) {
            elapsedSeconds = ((System.currentTimeMillis() - origin) / 1000L).coerceAtLeast(0L)
            delay(1000L)
        }
    }

    val backdropImage = remember(avatar) { avatar?.asImageBitmap() }
    val pulsing = call.phase != CallPhase.CONNECTED || !connected

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(Brush.verticalGradient(listOf(CallStageTop, CallStageMid, CallStageBottom))),
    ) {
        val compact = maxHeight < 480.dp
        val avatarSize = if (compact) 46.dp else 104.dp

        if (backdropImage != null) {
            Image(
                bitmap = backdropImage,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .then(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Modifier.blur(48.dp) else Modifier)
                    .alpha(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 0.42f else 0.16f),
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                Color(0x9E000000),
                                Color(0xB80F1013),
                                Color(0xDE000000),
                            ),
                        ),
                    ),
            )
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .safeDrawingPadding()
                .padding(horizontal = if (compact) 8.dp else 20.dp, vertical = if (compact) 4.dp else 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            if (onMinimize != null && !compact) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Start) {
                    Surface(
                        onClick = onMinimize,
                        shape = CircleShape,
                        color = CallGlassSurface,
                        border = BorderStroke(1.dp, CallGlassBorder),
                        modifier = Modifier.size(40.dp).callAction("缩小通话窗口"),
                    ) {
                        Box(contentAlignment = Alignment.Center) {
                            Icon(Icons.Default.KeyboardArrowDown, contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
                        }
                    }
                }
            }
            Column(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = if (compact) 6.dp else 12.dp, vertical = if (compact) 4.dp else 20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 14.dp),
            ) {
                if (!compact && !call.video) {
                    Spacer(Modifier.height(28.dp))
                }
                CallSquircleAvatar(
                    title = title,
                    bitmap = avatar,
                    size = avatarSize,
                    pulsing = pulsing && !compact,
                )
                Text(
                    text = title,
                    color = Color.White,
                    style = if (compact) MaterialTheme.typography.titleMedium else MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.SemiBold,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                Column(
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        if (call.phase == CallPhase.CONNECTED && connected && !reconnecting) {
                            Box(
                                modifier = Modifier
                                    .size(7.dp)
                                    .clip(CircleShape)
                                    .background(CallAcceptGreen),
                            )
                        }
                        Text(
                            text = when (call.phase) {
                                CallPhase.INCOMING -> if (call.video) "邀请你进行视频通话" else "邀请你进行语音通话"
                                CallPhase.RINGING -> if (call.video) "等待对方接受视频邀请…" else "正在等待对方接听…"
                                CallPhase.CONNECTED -> when {
                                    reconnecting -> "网络波动，正在重连…"
                                    !connected -> "正在连接…"
                                    else -> "通话中"
                                }
                            },
                            color = Color.White.copy(alpha = 0.78f),
                            style = MaterialTheme.typography.bodyMedium,
                        )
                        if (call.phase == CallPhase.CONNECTED && connected && !reconnecting) {
                            Text(
                                text = formatCallDuration(elapsedSeconds),
                                color = Color.White.copy(alpha = 0.90f),
                                style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
                            )
                        }
                    }
                    if (peerMuted) CallStatusPill("对方已静音")
                    if (call.video && peerCameraOff) CallStatusPill("对方已关闭摄像头")
                }
                if (call.upgradeRequested) {
                    Surface(
                        shape = RoundedCornerShape(20.dp),
                        color = CallGlassSurface,
                        border = BorderStroke(1.dp, CallGlassBorder),
                        modifier = Modifier.fillMaxWidth().widthIn(max = 380.dp),
                    ) {
                        Column(
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(
                                text = if (controls.cameraOff) "接受后你的摄像头仍将保持关闭" else "接受后将同时打开你的摄像头",
                                color = Color.White,
                                style = MaterialTheme.typography.bodySmall,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                            )
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                                TextButton(
                                    onClick = { onVideo(false) },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White.copy(alpha = 0.85f)),
                                ) { Text("保持语音") }
                                FilledTonalButton(
                                    onClick = { onVideo(true) },
                                    colors = ButtonDefaults.filledTonalButtonColors(
                                        containerColor = CallAcceptGreen,
                                        contentColor = Color.White,
                                    ),
                                ) { Text("切换视频") }
                            }
                        }
                    }
                }
                media()
            }

            Surface(
                shape = RoundedCornerShape(32.dp),
                color = CallDockSurface,
                border = BorderStroke(1.dp, CallGlassBorder),
                modifier = Modifier.padding(top = if (compact) 4.dp else 10.dp),
            ) {
                FlowRow(
                    modifier = Modifier.padding(horizontal = if (compact) 6.dp else 14.dp, vertical = if (compact) 4.dp else 10.dp),
                    horizontalArrangement = Arrangement.spacedBy(if (compact) 4.dp else 12.dp, Alignment.CenterHorizontally),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    if (call.phase == CallPhase.INCOMING) {
                        FilledIconButton(
                            onClick = onAccept,
                            modifier = Modifier.callAction("接听"),
                            shape = CircleShape,
                            colors = IconButtonDefaults.filledIconButtonColors(
                                containerColor = CallAcceptGreen,
                                contentColor = Color.White,
                            ),
                        ) {
                            Icon(Icons.Default.Call, null)
                        }
                    }
                    if (connected) {
                        FilledIconButton(
                            onClick = onMute,
                            modifier = Modifier.callAction(if (controls.muted) "取消静音" else "静音"),
                            shape = CircleShape,
                            colors = IconButtonDefaults.filledIconButtonColors(
                                containerColor = if (controls.muted) Color.White else CallGlassSurface,
                                contentColor = if (controls.muted) Color(0xFF14161A) else Color.White,
                            ),
                        ) {
                            Icon(if (controls.muted) Icons.Default.MicOff else Icons.Default.Mic, null)
                        }
                        if (call.video) {
                            FilledIconButton(
                                onClick = onCamera,
                                modifier = Modifier.callAction(if (controls.cameraOff) "打开摄像头" else "关闭摄像头"),
                                shape = CircleShape,
                                colors = IconButtonDefaults.filledIconButtonColors(
                                    containerColor = if (controls.cameraOff) Color.White else CallGlassSurface,
                                    contentColor = if (controls.cameraOff) Color(0xFF14161A) else Color.White,
                                ),
                            ) {
                                Icon(if (controls.cameraOff) Icons.Default.VideocamOff else Icons.Default.Videocam, null)
                            }
                            FilledIconButton(
                                onClick = onSwitch,
                                modifier = Modifier.callAction("切换前后摄像头"),
                                enabled = cameraReady && !controls.cameraOff,
                                shape = CircleShape,
                                colors = IconButtonDefaults.filledIconButtonColors(
                                    containerColor = CallGlassSurface,
                                    contentColor = Color.White,
                                    disabledContainerColor = Color.White.copy(alpha = 0.08f),
                                    disabledContentColor = Color.White.copy(alpha = 0.35f),
                                ),
                            ) {
                                Icon(Icons.Default.Cameraswitch, null)
                            }
                        }
                        if (!call.upgradeRequested) {
                            FilledIconButton(
                                onClick = { onVideo(!call.video) },
                                modifier = Modifier.callAction(if (call.video) "转语音" else "转视频"),
                                shape = CircleShape,
                                colors = IconButtonDefaults.filledIconButtonColors(
                                    containerColor = CallGlassSurface,
                                    contentColor = Color.White,
                                ),
                            ) {
                                Icon(if (call.video) Icons.Default.Call else Icons.Default.Videocam, null)
                            }
                        }
                    }
                    FilledIconButton(
                        onClick = onEnd,
                        modifier = Modifier.callAction(if (call.phase == CallPhase.INCOMING) "拒接" else "挂断"),
                        shape = CircleShape,
                        colors = IconButtonDefaults.filledIconButtonColors(
                            containerColor = CallHangupRed,
                            contentColor = Color.White,
                        ),
                    ) {
                        Icon(Icons.Default.CallEnd, null)
                    }
                }
            }
        }
    }
}
