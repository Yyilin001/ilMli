package com.composeim

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.util.AtomicFile
import com.composeim.client.*
import kotlinx.coroutines.*
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID

internal data class DocumentSave(val room: UUID, val message: UUID, val media: UUID, val uri: Uri)

/** Only documents explicitly selected through ACTION_CREATE_DOCUMENT may outlive the Activity. */
internal class DownloadQueue(context: Context, private val id: Identity) {
    private val network = DownloadNetwork(context, id)
    private val resolver = context.contentResolver
    private val directory = File(context.noBackupFilesDir, "documents-${id.user}-${id.device}")
    private val permission = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private fun record(room: UUID) = AtomicFile(File(directory, "$room.json"))

    private fun empty(uri: Uri): Boolean = resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
        val column = it.getColumnIndex(OpenableColumns.SIZE)
        column >= 0 && it.moveToFirst() && !it.isNull(column) && it.getLong(column) == 0L
    } == true

    private fun release(uri: Uri) {
        try { resolver.releasePersistableUriPermission(uri, permission) } catch (_: SecurityException) { }
    }

    suspend fun retain(save: DocumentSave): Boolean = withContext(Dispatchers.IO) {
        require(save.uri.scheme == "content")
        val file = record(save.room)
        check(!file.baseFile.exists())
        if (resolver.persistedUriPermissions.any { it.uri == save.uri }) return@withContext false
        try {
            if (!empty(save.uri)) return@withContext false
            resolver.takePersistableUriPermission(save.uri, permission)
        } catch (_: SecurityException) {
            return@withContext false
        } catch (_: UnsupportedOperationException) {
            return@withContext false
        }
        try {
            val bytes = JSONObject().put("message", save.message.toString()).put("media", save.media.toString())
                .put("uri", save.uri.toString()).toString().encodeToByteArray()
            val stream = file.startWrite()
            try {
                stream.write(bytes)
                file.finishWrite(stream)
            } catch (error: Exception) {
                file.failWrite(stream)
                throw error
            }
        } catch (error: IOException) {
            release(save.uri)
            return@withContext false
        }
        true
    }

    suspend fun pending(): List<DocumentSave> = withContext(Dispatchers.IO) {
        directory.listFiles().orEmpty().filter { it.extension == "json" }.mapNotNull { entry ->
            val room = UUID.fromString(entry.nameWithoutExtension)
            val data = try { JSONObject(record(room).readFully().decodeToString()) }
                catch (_: FileNotFoundException) { return@mapNotNull null }
            DocumentSave(room, UUID.fromString(data.getString("message")), UUID.fromString(data.getString("media")),
                Uri.parse(data.getString("uri")))
        }
    }

    suspend fun remove(save: DocumentSave) = withContext(NonCancellable + Dispatchers.IO) {
        if (save in pending()) {
            record(save.room).delete()
            release(save.uri)
        }
    }

    suspend fun copy(client: AccountClient, save: DocumentSave, persisted: Boolean, progress: (Long, Long) -> Unit) {
        try {
            network.checkRequest()
            client.resources(id).downloadTo(save.room, save.message, save.media, progress) {
                if (client.identity.value != id) throw CancellationException("Account changed")
                if (persisted && (!resolver.persistedUriPermissions.any { it.uri == save.uri && it.isWritePermission } ||
                        !empty(save.uri))) throw SecurityException("Destination changed")
                resolver.openOutputStream(save.uri, "wt") ?: throw FileNotFoundException()
            }
        } catch (failure: Exception) {
            if (persisted && failure.isFinalSaveFailure()) remove(save)
            throw failure
        }
        if (persisted) remove(save)
    }
}

internal fun Exception.isFinalSaveFailure() = this is FileNotFoundException || this is SecurityException ||
    this is IllegalArgumentException || (this is AccountFailure && status in setOf(400, 403, 404, 409, 410, 422))
