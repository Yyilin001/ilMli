package com.composeim.media

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaDataSource
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.SystemClock
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.sqrt

/** Only inspect short clips. A long or remote recording must remain seekable without a full scan. */
internal suspend fun audioWaveform(source: MediaDataSource, duration: Int): FloatArray? = withContext(Dispatchers.IO) {
    if (duration !in 1..61000 || source.size !in 1..1048576L) return@withContext null
    val extractor = MediaExtractor()
    try {
        // The player owns the underlying data source. Releasing the extractor must not close it.
        extractor.setDataSource(object : MediaDataSource() {
            override fun getSize() = source.size
            override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int) =
                source.readAt(position, buffer, offset, size)
            override fun close() = Unit
        })
        if (extractor.trackCount != 1) return@withContext null
        val format = extractor.getTrackFormat(0)
        if (format.getString(MediaFormat.KEY_MIME) != MediaFormat.MIMETYPE_AUDIO_AAC) return@withContext null
        extractor.selectTrack(0)
        val decoder = MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        try {
            decoder.configure(format, null, null, 0)
            decoder.start()
            val levels = FloatArray(32)
            val info = MediaCodec.BufferInfo()
            val deadline = SystemClock.elapsedRealtime() + 5000
            var inputEnded = false
            var frames = 0
            while (SystemClock.elapsedRealtime() < deadline) {
                ensureActive()
                val input = if (inputEnded) -1 else decoder.dequeueInputBuffer(5000)
                if (input >= 0) {
                    val buffer = checkNotNull(decoder.getInputBuffer(input))
                    val n = extractor.readSampleData(buffer, 0)
                    if (n < 0) {
                        decoder.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputEnded = true
                    } else {
                        decoder.queueInputBuffer(input, 0, n, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
                val index = decoder.dequeueOutputBuffer(info, 5000)
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val pcm = decoder.outputFormat
                    if (pcm.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                        pcm.getInteger(MediaFormat.KEY_PCM_ENCODING) != AudioFormat.ENCODING_PCM_16BIT) return@withContext null
                }
                if (index < 0) continue
                try {
                    if (info.size > 0) {
                        val samples = checkNotNull(decoder.getOutputBuffer(index)).order(ByteOrder.nativeOrder()).asShortBuffer()
                        val bucket = ((info.presentationTimeUs * levels.size) / (duration * 1000L)).coerceIn(0, 31).toInt()
                        while (samples.hasRemaining()) {
                            levels[bucket] = maxOf(levels[bucket], abs(samples.get().toInt()) / 32768f)
                        }
                        frames++
                    }
                } finally { decoder.releaseOutputBuffer(index, false) }
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                    if (frames == 0) return@withContext null
                    val peak = levels.max().coerceAtLeast(.05f)
                    return@withContext FloatArray(levels.size) { sqrt(levels[it] / peak).coerceAtLeast(.1f) }
                }
            }
            null
        } finally { decoder.release() }
    } catch (cancel: CancellationException) {
        throw cancel
    } catch (_: Exception) {
        null // A missing codec does not prevent the normal player from handling the file.
    } finally { extractor.release() }
}
