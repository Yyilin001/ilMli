package com.composeim

import android.content.Context
import android.media.MediaDataSource
import android.media.MediaMetadataRetriever
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import kotlinx.coroutines.*
import java.io.File
import java.io.RandomAccessFile

internal class VoiceClip(val bytes: ByteArray, val duration: Long) {
    init { require(bytes.size in 1..524288 && duration in 1000L..60000L) }

    fun source() = audioBytesSource(bytes)
}

internal fun audioBytesSource(bytes: ByteArray) = object : MediaDataSource() {
    override fun getSize() = bytes.size.toLong()
    override fun close() = Unit
    override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
        if (size == 0) return 0
        if (position !in bytes.indices) return -1
        val index = position.toInt()
        val count = minOf(size, bytes.size - index)
        bytes.copyInto(buffer, offset, index, index + count)
        return count
    }
}

internal enum class VoiceAction { DISCARD, REVIEW, SEND }

internal class VoiceRecorder {
    private val finish = CompletableDeferred<VoiceAction>()
    suspend fun releasedDuringTap() = withTimeoutOrNull(140) { finish.await() } != null
    fun end(action: VoiceAction) { finish.complete(action) }

    @Suppress("DEPRECATION")
    suspend fun capture(context: Context, meter: (Long, Float) -> Unit): Pair<VoiceAction, VoiceClip?> =
        withContext(Dispatchers.IO) {
            // Unlink immediately. Only the open descriptor owns the recording until the user sends it.
            val path = File.createTempFile("voice-", ".m4a", context.cacheDir)
            RandomAccessFile(path, "rw").use { output ->
                check(path.delete())
                val recorder = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
                val action: VoiceAction
                try {
                    recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
                    recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                    recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                    recorder.setAudioSamplingRate(24000)
                    recorder.setAudioChannels(1)
                    recorder.setAudioEncodingBitRate(32000)
                    recorder.setOutputFile(output.fd)
                    recorder.setMaxDuration(61000)
                    recorder.setOnErrorListener { _, _, _ -> finish.completeExceptionally(java.io.IOException("Recorder failed")) }
                    recorder.prepare()
                    ensureActive()
                    if (finish.isCompleted) return@withContext finish.await() to null
                    recorder.start()
                    val start = SystemClock.elapsedRealtime()
                    while (!finish.isCompleted) {
                        val elapsed = SystemClock.elapsedRealtime() - start
                        val peak = recorder.maxAmplitude / 32768f
                        withContext(Dispatchers.Main.immediate) {
                            meter(elapsed, peak)
                            if (elapsed >= 60000L) end(VoiceAction.SEND)
                        }
                        withTimeoutOrNull(50) { finish.await() }
                    }
                    action = finish.await()
                    if (action == VoiceAction.DISCARD || SystemClock.elapsedRealtime() - start < 1000L)
                        return@withContext action to null
                    recorder.stop()
                } finally { recorder.release() }

                ensureActive()
                val reader = MediaMetadataRetriever()
                val duration = try {
                    reader.setDataSource(output.fd)
                    reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                } finally { reader.release() }
                if (duration == null || duration < 1000L) return@withContext action to null
                check(output.length() in 1..524288)
                output.seek(0)
                action to VoiceClip(ByteArray(output.length().toInt()).also(output::readFully), duration.coerceAtMost(60000L))
            }
        }
}
