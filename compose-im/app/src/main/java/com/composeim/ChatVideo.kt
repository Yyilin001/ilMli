package com.composeim

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.*
import java.io.File
import java.io.IOException
import kotlinx.coroutines.*

internal class VideoTooLarge(val raw: Boolean = false) : IOException()

internal object ChatVideo {
    const val MAX_BYTES = 50L * 1024 * 1024
    const val RAW_BYTES = 10 * MAX_BYTES

    fun checkInput(bytes: Long, original: Boolean) {
        if (bytes > (if (original) MAX_BYTES else RAW_BYTES)) throw VideoTooLarge(raw = !original)
    }

    data class Preset(val width: Int, val height: Int, val bitrate: Int)

    fun presets(width: Int, height: Int): List<Preset> {
        val longest = maxOf(width, height)
        val start = when {
            longest >= 960 -> 0
            longest >= 640 -> 1
            else -> 2
        }
        return listOf(Preset(1280, 720, 2_600_000), Preset(960, 540, 1_500_000),
            Preset(640, 480, 850_000), Preset(480, 360, 420_000)).drop(start).map {
            if (height > width) Preset(it.height, it.width, it.bitrate) else it
        }
    }

    /** Replace the private staging file only after the muxer closes an acceptable MP4. */
    suspend fun prepare(context: Context, input: File, output: File): Boolean = withContext(Dispatchers.IO) {
        val dimensions = try {
            val reader = MediaMetadataRetriever()
            try {
                reader.setDataSource(input.path)
                val w = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
                val h = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
                val rotation = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull()
                if (rotation == 90 || rotation == 270) h to w else w to h
            } finally { reader.release() }
        } catch (_: RuntimeException) { 0 to 0 }
        val (width, height) = dimensions
        var oversized = false
        if (width > 0 && height > 0) for (preset in presets(width, height)) {
            ensureActive()
            try {
                if (!export(context, input, output, preset, width, height)) continue
                ensureActive()
                val size = output.length()
                if (size > MAX_BYTES) oversized = true
                if (size in 1..MAX_BYTES) {
                    check(output.renameTo(input))
                    return@withContext true
                }
            } finally { output.delete() }
        }
        if (oversized || input.length() > MAX_BYTES) throw VideoTooLarge()
        false
    }

    @androidx.annotation.OptIn(UnstableApi::class)
    private suspend fun export(context: Context, input: File, output: File, preset: Preset,
        width: Int, height: Int): Boolean = withContext(Dispatchers.Main.immediate) {
        val done = CompletableDeferred<Boolean>()
        val encoder = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(VideoEncoderSettings.Builder().setBitrate(preset.bitrate).build())
            .build()
        val transformer = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(encoder)
            .setMuxerFactory(InAppMp4Muxer.Factory { it.clear() })
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    done.complete(true)
                }
                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    done.complete(false)
                }
            }).build()
        val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(input)))
        if (width > preset.width || height > preset.height) {
            val fit = Presentation.createForWidthAndHeight(preset.width, preset.height, Presentation.LAYOUT_SCALE_TO_FIT)
            item.setEffects(Effects(emptyList(), listOf(fit)))
        }
        try {
            transformer.start(item.build(), output.path)
            done.await()
        } finally {
            // cancel() must run on the application looper before deleting the staging file.
            if (!done.isCompleted) transformer.cancel()
        }
    }
}
