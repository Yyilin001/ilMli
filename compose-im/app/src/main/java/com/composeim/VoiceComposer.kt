package com.composeim

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

@Composable
internal fun VoiceComposer(dismiss: () -> Unit, send: (VoiceClip) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var session by remember { mutableStateOf<VoiceRecorder?>(null) }
    var job by remember { mutableStateOf<Job?>(null) }
    var locked by remember { mutableStateOf(false) }
    var cancel by remember { mutableStateOf(false) }
    var elapsed by remember { mutableLongStateOf(0) }
    var error by remember { mutableStateOf<String?>(null) }
    var clip by remember { mutableStateOf<VoiceClip?>(null) }
    var preview by remember { mutableStateOf(false) }
    val peaks = remember { mutableStateListOf<Float>() }
    fun allowed() = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
    var granted by remember { mutableStateOf(allowed()) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { result ->
        granted = result
        error = if (result) null else "请在系统设置中允许访问麦克风"
    }
    LifecycleResumeEffect(Unit) {
        granted = allowed()
        onPauseOrDispose {
            session?.end(VoiceAction.DISCARD)
            job?.cancel()
            session = null
            preview = false
        }
    }
    fun begin(handsFree: Boolean) {
        if (session != null || clip != null) return
        if (!allowed()) {
            permission.launch(Manifest.permission.RECORD_AUDIO)
            return
        }
        locked = handsFree
        cancel = false
        elapsed = 0
        peaks.clear()
        error = null
        val recording = VoiceRecorder()
        session = recording
        job = scope.launch {
            try {
                if (!handsFree && recording.releasedDuringTap()) {
                    error = "录音不足 1 秒，请重试"
                    return@launch
                }
                val (action, result) = recording.capture(context) { time, level ->
                    elapsed = time
                    if (peaks.size >= 32) peaks.removeAt(0)
                    peaks.add(level)
                    if (time >= 60000L && cancel) recording.end(VoiceAction.DISCARD)
                }
                when {
                    action == VoiceAction.DISCARD -> Unit
                    result == null -> error = "录音不足 1 秒，请重试"
                    action == VoiceAction.SEND -> send(result)
                    else -> clip = result
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                error = "录音失败，请检查麦克风或稍后重试"
            } finally {
                if (session === recording) session = null
            }
        }
    }
    val current = clip
    if (preview && current != null) {
        MediaPreview({ current.source() }, { preview = false }, audioOnly = true, title = "试听语音")
    }
    Dialog(dismiss) {
        val palette = currentImPalette()
        Surface(
            shape = androidx.compose.foundation.shape.RoundedCornerShape(24.dp),
            color = palette.elevatedSurface,
            border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
        ) {
            Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("语音消息", style = MaterialTheme.typography.titleLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                error?.let { Text(it, color = palette.dangerTint, style = MaterialTheme.typography.bodySmall) }
                val color = if (cancel && session != null) palette.hangupRed else palette.primaryButtonBg
                val waveFg = if (cancel && session != null) androidx.compose.ui.graphics.Color.White else palette.primaryButtonFg
                Surface(
                    shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                    color = palette.fieldSurface,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Canvas(Modifier.fillMaxWidth().height(52.dp).padding(horizontal = 10.dp)) {
                        val step = size.width / 32
                        for (i in 0..31) {
                            val peak = peaks.getOrNull(i - 32 + peaks.size) ?: 0f
                            val dy = (.06f + .42f * kotlin.math.sqrt(peak.coerceIn(0f, 1f))) * size.height
                            val x = (i + .5f) * step
                            drawLine(color, Offset(x, center.y - dy), Offset(x, center.y + dy), step * .55f)
                        }
                    }
                }
                Text(
                    playbackTime(current?.duration ?: if (session == null) 0 else elapsed) + " / 1:00",
                    style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum"),
                    color = palette.ink,
                )
                if (current == null && granted) Text("录满 60 秒自动发送", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                when {
                    current != null -> {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TextButton({ preview = true }) { Text("试听") }
                            TextButton({ clip = null; peaks.clear() }) { Text("重录") }
                            Button(
                                { send(current) },
                                shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                            ) { Text("发送语音") }
                        }
                    }
                    !granted -> Button(
                        { permission.launch(Manifest.permission.RECORD_AUDIO) },
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                    ) { Text("允许麦克风访问") }
                    locked && session != null -> {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TextButton({ session?.end(VoiceAction.REVIEW) }) { Text("结束并试听") }
                            Button(
                                { session?.end(VoiceAction.SEND) },
                                shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                                colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                            ) { Text("发送语音") }
                        }
                    }
                    else -> {
                        Text(
                            if (cancel && session != null) "松开取消" else "左滑取消 · 上滑锁定",
                            style = MaterialTheme.typography.bodySmall,
                            color = if (cancel && session != null) palette.dangerTint else palette.muted,
                        )
                        Surface(Modifier.fillMaxWidth().height(58.dp).testTag("voice-hold").pointerInput(Unit) {
                            val threshold = 56.dp.toPx()
                            awaitEachGesture {
                                val down = awaitFirstDown()
                                down.consume()
                                begin(false)
                                val recording = session ?: return@awaitEachGesture
                                try {
                                    while (true) {
                                        val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                                        if (change.isConsumed) break
                                        val delta = change.position - down.position
                                        cancel = delta.x <= -threshold
                                        change.consume()
                                        if (!cancel && delta.y <= -threshold) { locked = true; break }
                                        if (!change.pressed) {
                                            recording.end(if (cancel) VoiceAction.DISCARD else VoiceAction.SEND)
                                            break
                                        }
                                    }
                                } finally { if (!locked) recording.end(VoiceAction.DISCARD) }
                            }
                        }, shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), color = color, contentColor = waveFg) {
                            Box(contentAlignment = Alignment.Center) {
                                Text(if (session == null) "按住录音" else "松开发送", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
                            }
                        }
                        TextButton({ begin(true) }, enabled = session == null) { Text("免提录音") }
                    }
                }
                TextButton(dismiss) { Text("取消录音", color = palette.muted) }
            }
        }
    }
}
