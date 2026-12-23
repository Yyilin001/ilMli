package com.composeim

import android.content.Context
import android.net.Uri
import android.media.MediaMetadataRetriever
import android.provider.OpenableColumns
import com.composeim.client.AttachmentUpload
import com.composeim.client.MentionTarget
import com.composeim.client.AttachmentPreviews
import com.composeim.media.imagePreviews
import com.composeim.media.videoPreviews
import com.composeim.media.toJson
import com.composeim.media.previews
import kotlinx.coroutines.CancellationException
import com.composeim.client.Identity
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** Publish metadata last so a cancelled content-provider read is never resumable as a complete file. */
internal class AttachmentDraft(private val context: Context, id: Identity, private val room: UUID) {
    private val directory = File(context.noBackupFilesDir, "uploads-${id.user}-${id.device}")
    private val marker = File(directory, "$room.resume")

    companion object {
        // Only run under the delivery lease, before exposing the account to new imports.
        suspend fun cleanInterruptedImports(context: Context, id: Identity) = withContext(Dispatchers.IO) {
            val root = File(context.noBackupFilesDir, "uploads-${id.user}-${id.device}")
            for (file in root.listFiles().orEmpty()) {
                val room = file.name.substringBefore('.')
                if (runCatching { UUID.fromString(room).toString() }.getOrNull() != room) continue
                when (file.name.substringAfter('.')) {
                    "tmp", "resume.tmp", "export.mp4" -> file.delete()
                    "data", "resume" -> if (!File(root, "$room.json").exists()) file.delete()
                }
            }
        }

        suspend fun transfers(context: Context, id: Identity): List<AttachmentUpload> = withContext(Dispatchers.IO) {
            val root = File(context.noBackupFilesDir, "uploads-${id.user}-${id.device}")
            root.listFiles().orEmpty().filter { it.extension == "json" }.mapNotNull { file ->
                val room = runCatching { UUID.fromString(file.nameWithoutExtension) }.getOrNull() ?: return@mapNotNull null
                try { AttachmentDraft(context, id, room).pending() }
                catch (_: java.io.FileNotFoundException) { null }
            }
        }

        suspend fun resumable(context: Context, id: Identity): List<UUID> = withContext(Dispatchers.IO) {
            val root = File(context.noBackupFilesDir, "uploads-${id.user}-${id.device}")
            root.listFiles().orEmpty().mapNotNull { file ->
                if (file.extension != "resume") return@mapNotNull null
                val room = runCatching { UUID.fromString(file.nameWithoutExtension) }.getOrNull() ?: return@mapNotNull null
                val draft = AttachmentDraft(context, id, room)
                try {
                    room.takeIf { draft.scheduled() != null }
                } catch (_: java.io.FileNotFoundException) {
                    null // A concurrent foreground completion removed the marker.
                }
            }
        }
    }

    suspend fun scheduled(): AttachmentUpload? = withContext(Dispatchers.IO) {
        if (!marker.isFile) return@withContext null
        pending()?.takeIf { it.operation.toString() == marker.readText() }
    }

    suspend fun resume(command: AttachmentUpload) = withContext(Dispatchers.IO) {
        check(command == pending())
        val temporary = File(directory, "$room.resume.tmp")
        temporary.writeText(command.operation.toString())
        check(temporary.renameTo(marker))
    }

    suspend fun pause() = withContext(Dispatchers.IO) {
        check(!marker.exists() || marker.delete())
    }

    val input = File(directory, "$room.data")
    private val manifest = File(directory, "$room.json")

    suspend fun pending(): AttachmentUpload? = withContext(Dispatchers.IO) {
        if (!manifest.isFile || !input.isFile) return@withContext null
        val data = JSONObject(manifest.readText())
        AttachmentUpload(room, data.getString("name"), data.getString("type"),
            UUID.fromString(data.getString("operation")), UUID.fromString(data.getString("media")),
            data.optLong("durationMillis").takeIf { it > 0 }, data.optJSONObject("previews")?.previews())
    }

    suspend fun mentions(): List<MentionTarget> = withContext(Dispatchers.IO) {
        val targets = JSONObject(manifest.readText()).optJSONArray("mentions") ?: return@withContext emptyList()
        List(targets.length()) { index ->
            when (val value = targets.getString(index)) {
                "@all" -> MentionTarget.Everyone
                else -> MentionTarget.User(UUID.fromString(value))
            }
        }
    }

    suspend fun import(uri: Uri, targets: List<MentionTarget> = emptyList(), originalVideo: Boolean = false) = withContext(Dispatchers.IO) {
        require(uri.scheme == "content")
        check(!manifest.exists())
        val resolver = context.contentResolver
        var name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "attachment"
        var type = resolver.getType(uri) ?: "application/octet-stream"
        directory.mkdirs()
        val temp = File(directory, "$room.tmp")
        try {
            checkNotNull(resolver.openInputStream(uri)).use { source ->
                input.outputStream().use { output ->
                    val buffer = ByteArray(65536)
                    var total = 0L
                    while (true) {
                        ensureActive()
                        val count = source.read(buffer)
                        if (count < 0) break
                        total += count
                        if (type.startsWith("video/")) ChatVideo.checkInput(total, originalVideo)
                        else require(total <= 256L * 1024 * 1024)
                        output.write(buffer, 0, count)
                    }
                    require(total > 0)
                    output.fd.sync()
                }
            }
            if (type.startsWith("video/") && !originalVideo &&
                ChatVideo.prepare(context, input, File(directory, "$room.export.mp4"))) {
                type = "video/mp4"
                name = name.substringBeforeLast('.').ifBlank { "video" } + ".mp4"
            }
            var duration: Long? = null
            var previews: AttachmentPreviews? = null
            try {
                if (type.startsWith("image/")) previews = input.imagePreviews()
                if (type.startsWith("video/") || type.startsWith("audio/")) {
                    val reader = MediaMetadataRetriever()
                    try {
                        reader.setDataSource(input.path)
                        duration = reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull()?.takeIf { it in 1..2_678_400_000L }
                        if (duration != null && type.startsWith("video/")) previews = reader.videoPreviews()
                    } finally { reader.release() }
                }
            } catch (cancel: CancellationException) {
                throw cancel
            } catch (_: RuntimeException) {
                // Unsupported codecs may still be sent as files.
            } catch (_: java.io.IOException) {
                // Preview metadata is optional for the original attachment.
            }
            ensureActive()
            val unrecognized = duration == null && (type.startsWith("video/") || type.startsWith("audio/"))
            val mime = if (unrecognized) "application/octet-stream" else type
            val command = AttachmentUpload(room, name, mime, durationMillis = duration, previews = previews)
            publish(command, temp, targets)
        } finally {
            temp.delete()
            if (!manifest.exists()) input.delete()
        }
    }

    suspend fun recording(clip: VoiceClip) = withContext(Dispatchers.IO) {
        check(!manifest.exists())
        directory.mkdirs()
        val temp = File(directory, "$room.tmp")
        try {
            input.outputStream().use { it.write(clip.bytes); it.fd.sync() }
            ensureActive()
            publish(AttachmentUpload(room, "im-voice-${UUID.randomUUID()}.m4a", "audio/mp4",
                durationMillis = clip.duration), temp)
        } finally {
            temp.delete()
            if (!manifest.exists()) input.delete()
        }
    }

    private fun publish(command: AttachmentUpload, temp: File, targets: List<MentionTarget> = emptyList()): AttachmentUpload {
        val metadata = JSONObject().put("name", command.name).put("type", command.contentType).put("operation", command.operation.toString())
            .put("media", command.media.toString())
        metadata.put("mentions", org.json.JSONArray(targets.map {
            when (it) {
                MentionTarget.Everyone -> "@all"
                is MentionTarget.User -> it.id.toString()
            }
        }))
        command.durationMillis?.let { metadata.put("durationMillis", it) }
        command.previews?.let { metadata.put("previews", it.toJson()) }
        temp.writeText(metadata.toString())
        check(temp.renameTo(manifest))
        return command
    }

    suspend fun clear() = withContext(Dispatchers.IO) {
        pause()
        check(!manifest.exists() || manifest.delete())
        input.delete()
    }
}


internal fun Exception.stopsUpload() = this is com.composeim.client.UploadRejected ||
    this is IllegalArgumentException ||
    (this is com.composeim.client.AccountFailure && status in setOf(400, 403, 404, 409, 410, 413, 422))
