package com.composeim

import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import androidx.compose.ui.platform.LocalContext
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.view.SurfaceHolder
import android.view.SurfaceView
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FastForward
import androidx.compose.material.icons.filled.FastRewind
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.ui.geometry.Offset
import com.composeim.media.audioWaveform
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.lifecycle.compose.LifecycleResumeEffect
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.OutputStream
import java.io.RandomAccessFile
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.window.DialogProperties

internal fun playbackTime(ms: Long): String {
    val seconds = ms / 1000
    val minutes = seconds / 60
    val prefix = if (minutes < 60) minutes.toString()
        else "${minutes / 60}:${(minutes % 60).toString().padStart(2, '0')}"
    return "$prefix:${(seconds % 60).toString().padStart(2, '0')}"
}

@Composable
internal fun MediaPreview(open: suspend () -> MediaDataSource, dismiss: () -> Unit,
    audioOnly: Boolean = false, title: String = if (audioOnly) "音频" else "视频",
    download: (suspend (OutputStream) -> Unit)? = null,
    save: (() -> Unit)? = null,
    preferLocal: Boolean = false, onStarted: () -> Unit = {}) {
    val context = LocalContext.current
    var local by remember { mutableStateOf(preferLocal) }
    var muted by rememberSaveable { mutableStateOf(false) }
    var speed by rememberSaveable { mutableFloatStateOf(1f) }
    var controls by remember { mutableStateOf(true) }
    val started by rememberUpdatedState(onStarted)
    var attempt by remember { mutableIntStateOf(0) }
    var position by rememberSaveable { mutableIntStateOf(0) }
    var playing by rememberSaveable { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    val palette = currentImPalette()
    Dialog(dismiss, properties = DialogProperties(usePlatformDefaultWidth = audioOnly, decorFitsSystemWindows = audioOnly)) {
        Surface(
            modifier = if (audioOnly) Modifier else Modifier.fillMaxSize(),
            shape = if (audioOnly) androidx.compose.foundation.shape.RoundedCornerShape(24.dp) else androidx.compose.ui.graphics.RectangleShape,
            color = if (audioOnly) palette.elevatedSurface else Color.Black,
            contentColor = if (audioOnly) palette.ink else Color.White,
            border = if (audioOnly) androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline) else null,
        ) {
            val scroll = rememberScrollState()
            Column(Modifier.safeDrawingPadding().then(if (audioOnly) Modifier.verticalScroll(scroll) else Modifier)
                .padding(if (audioOnly) 20.dp else 12.dp),
                verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                if (failed) {
                    Text("${title}加载失败，请重试或保存后打开")
                    Button({ attempt++; local = preferLocal; failed = false; playing = true }) { Text("重试") }
                } else key(attempt, local) {
                    val fromFile = local
                    val player = remember { MediaPlayer() }
                    val audio = LocalContext.current.getSystemService(AudioManager::class.java)
                    val attributes = remember {
                        AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(if (audioOnly) AudioAttributes.CONTENT_TYPE_MUSIC else AudioAttributes.CONTENT_TYPE_MOVIE).build()
                    }
                    var focused by remember { mutableStateOf(false) }
                    var released by remember { mutableStateOf(false) }
                    var source by remember { mutableStateOf<MediaDataSource?>(null) }
                    var prepared by remember { mutableStateOf(false) }
                    var visible by remember { mutableStateOf(false) }
                    // A rapid pause/resume can finish in a single Compose frame.
                    var resumeGeneration by remember { mutableIntStateOf(0) }
                    var surface by remember { mutableStateOf(audioOnly) }
                    var rendered by remember { mutableStateOf(false) }
                    var buffering by remember { mutableStateOf(false) }
                    var ratio by remember { mutableFloatStateOf(16f / 9) }
                    var duration by remember { mutableIntStateOf(0) }
                    var waveform by remember { mutableStateOf<FloatArray?>(null) }
                    LaunchedEffect(source, duration) {
                        if (audioOnly && duration > 0) waveform = source?.let { audioWaveform(it, duration) }
                    }
                    var drag by remember { mutableStateOf<Float?>(null) }
                    DisposableEffect(player) {
                        onDispose {
                            released = true
                            source?.close()
                            player.release()
                        }
                    }
                    LifecycleResumeEffect(player) {
                        resumeGeneration++
                        visible = true
                        onPauseOrDispose {
                            visible = false
                            if (prepared && !failed && !released) {
                                position = player.currentPosition.coerceAtLeast(0)
                                if (player.isPlaying) player.pause()
                            }
                        }
                    }
                    fun failPlayback() {
                        if (released) return
                        if (!fromFile && !audioOnly && download != null) local = true else failed = true
                    }
                    LaunchedEffect(player) {
                        try {
                            player.setAudioAttributes(attributes)
                            player.setOnErrorListener { _, _, _ -> failPlayback(); true }
                            player.setOnInfoListener { _, info, _ ->
                                when (info) {
                                    MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START -> rendered = true
                                    MediaPlayer.MEDIA_INFO_BUFFERING_START -> buffering = true
                                    MediaPlayer.MEDIA_INFO_BUFFERING_END -> buffering = false
                                }
                                true
                            }
                            player.setOnVideoSizeChangedListener { _, w, h ->
                                if (w > 0 && h > 0) ratio = w.toFloat() / h
                            }
                            player.setOnPreparedListener {
                                duration = it.duration.coerceAtLeast(0)
                                if (position > 0) it.seekTo(position.toLong(), MediaPlayer.SEEK_CLOSEST)
                                prepared = true
                            }
                            player.setOnCompletionListener { position = duration; playing = false }
                            if (fromFile) {
                                source = player.openDownloaded(context.cacheDir, checkNotNull(download), audioOnly)
                            } else {
                                val data = open()
                                source = data
                                player.setDataSource(data)
                            }
                            player.prepareAsync()
                        } catch (cancel: CancellationException) {
                            throw cancel
                        } catch (_: Exception) {
                            failPlayback()
                        }
                    }
                    if (prepared && visible && playing && surface) {
                        DisposableEffect(audio, player) {
                            var listening = true
                            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                                .setAudioAttributes(attributes)
                                .setWillPauseWhenDucked(true)
                                .setOnAudioFocusChangeListener { change ->
                                    if (listening) {
                                        focused = change == AudioManager.AUDIOFOCUS_GAIN
                                        if (change == AudioManager.AUDIOFOCUS_LOSS) playing = false
                                    }
                                }.build()
                            focused = audio?.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
                            if (!focused) playing = false
                            onDispose {
                                listening = false
                                focused = false
                                audio?.abandonAudioFocusRequest(request)
                            }
                        }
                    }
                    LaunchedEffect(prepared, muted) {
                        if (prepared && !audioOnly && !failed) {
                            val volume = if (muted) 0f else 1f
                            player.setVolume(volume, volume)
                        }
                    }
                    LaunchedEffect(prepared, surface, visible, resumeGeneration, playing, focused, speed) {
                        if (!prepared || failed) return@LaunchedEffect
                        if (surface && visible && playing && focused) {
                            player.start()
                            // Assigning playbackParams to a paused player can start it on Android.
                            if (!audioOnly) {
                                try {
                                    player.playbackParams = player.playbackParams.setSpeed(speed)
                                } catch (_: IllegalArgumentException) { speed = 1f }
                            }
                            started()
                            while (playing && !failed) {
                                delay(250)
                                if (playing && !failed) position = player.currentPosition.coerceAtLeast(0)
                            }
                        } else if (player.isPlaying) player.pause()
                    }
                    val show = audioOnly || controls || !playing || !prepared
                    val viewport = if (audioOnly) Modifier.heightIn(max = 340.dp) else Modifier.weight(1f)
                        .clickable(onClickLabel = if (controls) "隐藏播放控件" else "显示播放控件") { controls = !controls }
                    Box(Modifier.fillMaxWidth().then(viewport), contentAlignment = Alignment.Center) {
                        if (audioOnly) {
                            Text(title, Modifier.padding(24.dp), style = MaterialTheme.typography.titleLarge, maxLines = 2)
                        } else AndroidView(
                            modifier = Modifier.aspectRatio(ratio).testTag(if (rendered) "video-rendered" else "video-surface"),
                            factory = { context ->
                                SurfaceView(context).apply {
                                    holder.addCallback(object : SurfaceHolder.Callback {
                                        override fun surfaceCreated(holder: SurfaceHolder) {
                                            if (released) return
                                            player.setDisplay(holder)
                                            surface = true
                                        }
                                        override fun surfaceDestroyed(holder: SurfaceHolder) {
                                            surface = false
                                            if (!released) player.setDisplay(null)
                                        }
                                        override fun surfaceChanged(holder: SurfaceHolder, format: Int, w: Int, h: Int) = Unit
                                    })
                                }
                            }
                        )
                        if (!prepared || buffering) CircularProgressIndicator(Modifier.semantics { contentDescription = "${title}加载中" })
                    }
                    if (fromFile && !prepared) Text(if (preferLocal) "正在打开原件…" else "在线播放失败，正在下载视频…")
                    if (show) {
                        Text(playbackTime(drag?.toLong() ?: position.toLong()) + " / " + playbackTime(duration.toLong()))
                        val bars = waveform
                        if (bars != null) {
                            val activeColor = MaterialTheme.colorScheme.primary
                            val inactive = MaterialTheme.colorScheme.outlineVariant
                            val fraction = (drag ?: position.toFloat()) / duration.coerceAtLeast(1)
                            Canvas(Modifier.fillMaxWidth().height(44.dp).testTag("voice-waveform")) {
                                val step = size.width / bars.size
                                bars.forEachIndexed { index, peak ->
                                    val x = (index + .5f) * step
                                    val half = center.y * peak
                                    drawLine(if (x <= size.width * fraction) activeColor else inactive,
                                        Offset(x, center.y - half), Offset(x, center.y + half), step * .58f)
                                }
                            }
                        }
                        Slider(value = drag ?: position.toFloat(), onValueChange = { drag = it },
                            modifier = Modifier.semantics { contentDescription = if (audioOnly) "音频进度" else "视频进度" },
                            enabled = prepared && duration > 0, valueRange = 0f..duration.coerceAtLeast(1).toFloat(),
                            onValueChangeFinished = {
                                drag?.let {
                                    position = it.toInt()
                                    player.seekTo(position.toLong(), MediaPlayer.SEEK_CLOSEST)
                                }
                                drag = null
                            })
                        fun skip(delta: Int) {
                            position = (position.toLong() + delta).coerceIn(0, duration.toLong()).toInt()
                            player.seekTo(position.toLong(), MediaPlayer.SEEK_CLOSEST)
                        }
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = if (audioOnly) Arrangement.Center else Arrangement.SpaceEvenly) {
                            if (!audioOnly) {
                                val label = speed.toString().removeSuffix(".0") + "×"
                                TextButton({
                                    speed = when (speed) { 1f -> 1.25f; 1.25f -> 1.5f; 1.5f -> 2f; else -> 1f }
                                }, Modifier.semantics { contentDescription = "切换倍速，当前$label" }, enabled = prepared) {
                                    Text(label, color = Color.White)
                                }
                                IconButton({ skip(-10000) }, enabled = prepared) { Icon(Icons.Default.FastRewind, "快退 10 秒") }
                            }
                            Button({
                                if (!playing && position >= duration) {
                                    player.seekTo(0)
                                    position = 0
                                }
                                playing = !playing
                            }, enabled = prepared) {
                                Text(if (playing) "暂停" else if (position >= duration) "重新播放" else "继续播放")
                            }
                            if (!audioOnly) {
                                IconButton({ skip(10000) }, enabled = prepared) { Icon(Icons.Default.FastForward, "快进 10 秒") }
                                IconButton({ muted = !muted }, enabled = prepared) {
                                    Icon(if (muted) Icons.AutoMirrored.Filled.VolumeOff else Icons.AutoMirrored.Filled.VolumeUp,
                                        if (muted) "取消静音" else "静音")
                                }
                            }
                        }
                    }
                }
                if (audioOnly || controls || !playing || failed) Row {
                    if (!audioOnly && save != null) {
                        TextButton(save) { Text("保存视频", color = Color.White) }
                    }
                    TextButton(dismiss) {
                        if (audioOnly) Text("关闭音频") else Text("关闭视频", color = Color.White)
                    }
                }
            }
        }
    }
}

// The player duplicates the descriptor. Unlink before writing so cancellation and process
// death cannot leave a playable copy in the cache, even if the transfer is interrupted.
private suspend fun MediaPlayer.openDownloaded(cache: File, download: suspend (OutputStream) -> Unit,
    audioOnly: Boolean): MediaDataSource? = withContext(Dispatchers.IO) {
        val file = File.createTempFile("playback-", ".mp4", cache)
        try {
            RandomAccessFile(file, "rw").use { data ->
                check(file.delete())
                download(object : OutputStream() {
                    override fun write(b: Int) = data.write(b)
                    override fun write(bytes: ByteArray, offset: Int, length: Int) = data.write(bytes, offset, length)
                })
                val length = data.length()
                check(length > 0)
                withContext(Dispatchers.Main.immediate) { setDataSource(data.fd, 0, length) }
                // Waveform extraction only accepts sources up to one MiB.
                if (audioOnly && length <= 1_048_576) {
                    data.seek(0)
                    audioBytesSource(ByteArray(length.toInt()).also { data.readFully(it) })
                } else null
            }
        } finally { file.delete() }
    }
