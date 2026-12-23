package com.composeim

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.AtomicFile
import com.composeim.client.*
import kotlinx.collections.immutable.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID

/** Account-local images stay private until a confirmed send provides a valid message source. */
private data class Record(val item: Sticker, val local: Boolean = false, val room: UUID? = null,
    val media: UUID? = null, val edit: Boolean = false, val front: Boolean = false, val deleted: Boolean = false) {
    fun encode() = JSONObject().put("id", item.id).put("type", item.type).put("size", item.size)
        .put("accountMedia", item.accountMedia).put("digest", item.digest).put("words", JSONArray(item.words)).put("order", item.order)
        .put("local", local).put("room", room).put("media", media).put("edit", edit).put("front", front).put("deleted", deleted)
}

private fun JSONObject.record(): Record {
    val words = getJSONArray("words")
    fun uuid(key: String) = if (has(key)) UUID.fromString(getString(key)) else null
    return Record(Sticker(checkNotNull(uuid("id")), getString("type"), getInt("size"), getString("digest"),
        List(words.length()) { words.getString(it) }, getLong("order"), uuid("accountMedia")), getBoolean("local"), uuid("room"),
        uuid("media"), getBoolean("edit"), getBoolean("front"), getBoolean("deleted"))
}

internal class StickerShelf(private val context: Context, id: Identity, private val remote: Stickers) {
    private val root = File(context.noBackupFilesDir, "stickers-${id.user}-${id.device}")
    private val index = AtomicFile(File(root, "index"))
    private val outbox = MessageOutbox(context, id)
    private val lock = Mutex()
    private val readers = mutableMapOf<String, Int>()
    private val trimRequests = kotlinx.coroutines.channels.Channel<Unit>(kotlinx.coroutines.channels.Channel.CONFLATED)

    suspend fun maintainQuota(history: RoomHistory) {
        trimRequests.trySend(Unit)
        for (request in trimRequests) {
            delay(200)
            trimRequests.tryReceive()
            try {
                val usage = storage(history)
                if (usage.used > usage.quota.bytes) delay(30_000)
            }
            catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) {
                delay(30_000)
                trimRequests.trySend(Unit)
            }
        }
    }
    private var rows = emptyList<Record>()
    private var loaded = false
    private val current = MutableStateFlow(persistentListOf<Sticker>())
    val items = current.asStateFlow()
    @Volatile var pending = false
        private set

    private suspend fun <T> transaction(action: suspend () -> T): T = withContext(Dispatchers.IO) {
        lock.withLock {
            if (!loaded) {
                root.mkdirs()
                val array = try { JSONArray(index.readFully().decodeToString()) }
                    catch (_: java.io.FileNotFoundException) { JSONArray() }
                publish(List(array.length()) { array.getJSONObject(it).record() })
                loaded = true
            }
            action()
        }
    }

    private fun publish(next: List<Record>) {
        rows = next
        current.value = rows.filterNot { it.deleted }.map { it.item }.sortedByDescending { it.order }.toPersistentList()
        pending = rows.any { it.edit || it.front || it.deleted || it.media != null }
    }

    private fun commit(next: List<Record>) {
        if (rows == next) return
        val bytes = JSONArray(next.map { it.encode() }).toString().encodeToByteArray()
        val stream = index.startWrite()
        try { stream.write(bytes); index.finishWrite(stream) }
        catch (error: Throwable) { index.failWrite(stream); throw error }
        val removed = rows.map { it.item.digest }.toSet() - next.map { it.item.digest }.toSet()
        publish(next)
        trimRequests.trySend(Unit)
        removed.forEach { File(root, it).delete() }
    }

    private fun replace(row: Record, replacement: Record?) {
        commit(rows.filterNot { it == row || it.item.id == replacement?.item?.id } + listOfNotNull(replacement))
    }

    suspend fun refresh() = transaction {
        for (row in rows) {
            if (row !in rows) continue
            val item = row.item
            try {
                when {
                    row.deleted -> {
                        remote.delete(item.id)
                        replace(row, null)
                    }
                    row.local -> {
                        val room = row.room ?: continue
                        val media = row.media ?: continue
                        val message = outbox.acceptedAttachment(room, media) ?: continue
                        val saved = remote.save(room, message, media, item.id, item.words)
                        require(saved.digest == item.digest)
                        replace(row, Record(saved))
                    }
                    row.edit || row.front -> replace(row, Record(remote.update(item.id,
                        item.words.takeIf { row.edit }, item.order.takeIf { row.front })))
                }
            } catch (failure: AccountFailure) {
                if (failure.status != 404) throw failure
                // A withdrawn source must not prevent unrelated edits from syncing.
                replace(row, if (row.local) row.copy(room = null, media = null) else null)
            }
        }
        val remoteRows = remote.list().map { Record(it) }
        val hashes = remoteRows.map { it.item.digest }.toSet()
        commit(remoteRows + rows.filter { it.local && it.item.digest !in hashes })
    }

    suspend fun save(room: UUID, message: UUID, media: UUID) = transaction {
        val item = remote.save(room, message, media)
        val existing = rows.find { it.item.digest == item.digest }
        if (existing == null) commit(rows + Record(item))
        else if (existing.local || existing.deleted) replace(existing, Record(item))
    }

    private fun nextOrder() = maxOf(System.currentTimeMillis(), Math.addExact(current.value.firstOrNull()?.order ?: 0L, 1L))

    suspend fun add(uri: Uri) = transaction {
        require(uri.scheme == "content")
        val data = ByteArrayOutputStream()
        checkNotNull(context.contentResolver.openInputStream(uri)).use { source ->
            val buffer = ByteArray(16384)
            while (true) {
                currentCoroutineContext().ensureActive()
                val n = source.read(buffer)
                if (n < 0) break
                require(data.size() + n <= MAX_STICKER_BYTES)
                data.write(buffer, 0, n)
            }
        }
        val bytes = data.toByteArray()
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        require(bounds.outWidth in 1..16384 && bounds.outHeight in 1..16384 && bounds.outWidth <= 40000000 / bounds.outHeight)
        val digest = stickerDigest(bytes)
        if (current.value.any { it.digest == digest }) return@transaction
        require(current.value.size < 500)
        val item = Sticker(UUID.randomUUID(), bounds.outMimeType, bytes.size, digest, emptyList(), nextOrder())
        cache(item, bytes)
        commit(rows + Record(item, local = true))
    }

    private fun cache(item: Sticker, bytes: ByteArray): File {
        val target = File(root, item.digest)
        val temp = File(root, "image.tmp")
        try {
            temp.outputStream().use { it.write(bytes); it.fd.sync() }
            check(temp.renameTo(target))
        } finally { temp.delete() }
        return target
    }

    private fun active(item: Sticker) = rows.first { !it.deleted && it.item.id == item.id && it.item.digest == item.digest }

    // Avoid blocking local edits on a grid of uncached images. Check membership again after the network hop.
    private val downloads = kotlinx.coroutines.sync.Semaphore(3)

    // Only remote, confirmed shelf entries are replaceable. A local image may be the user's only copy.
    suspend fun storage(history: RoomHistory, clearBefore: Long? = null, update: CacheQuota? = null) = transaction {
        val charges = mutableListOf<CacheCharge>()
        var originals = 0L
        var removed = 0L
        for ((digest, entries) in rows.groupBy { it.item.digest }) {
            val file = File(root, digest)
            if (!file.isFile) continue
            val size = file.length()
            if (entries.any { it.local || it.deleted || it.item.accountMedia == null }) originals += size
            else charges.add(CacheCharge(digest, size, file.lastModified(), digest in readers))
        }
        val review = history.reviewCache(charges, clearBefore, update)
        for (entry in charges) {
            if (entry.key in review.removeExternal && File(root, entry.key).delete()) removed += entry.size
        }
        val usage = CacheUsage(review.quota, review.originals,
            ShelfStorage(charges.sumOf { it.size } - removed, originals, removed))
        if (usage.used > usage.quota.bytes) trimRequests.trySend(Unit)
        usage
    }

    suspend fun <T> withFile(item: Sticker, consume: suspend (File) -> T): T {
        val digest = item.digest
        transaction { readers[digest] = (readers[digest] ?: 0) + 1 }
        try { return consume(file(item)) }
        finally {
            withContext(NonCancellable) {
                transaction {
                    val count = readers.getValue(digest)
                    if (count == 1) readers.remove(digest) else readers[digest] = count - 1
                }
                trimRequests.trySend(Unit)
            }
        }
    }

    suspend fun importSource(item: Sticker) = transaction {
        val row = active(item)
        if (row.local) null else checkNotNull(row.item.importSource ?: remote.list()
            .singleOrNull { it.id == item.id && it.digest == item.digest }?.importSource)
    }

    suspend fun file(item: Sticker): File = downloads.withPermit {
        val cached = transaction {
            val row = active(item)
            val target = File(root, item.digest)
            if (target.length() == item.size.toLong() && stickerDigest(target.readBytes()) == item.digest) target.also { it.setLastModified(System.currentTimeMillis()) }
            else { check(!row.local); null }
        }
        cached ?: run {
            val bytes = remote.content(item)
            transaction {
                active(item)
                cache(item, bytes)
            }
        }
    }

    suspend fun track(item: Sticker, upload: AttachmentUpload) = transaction {
        val row = rows.find { it.local && it.item.id == item.id } ?: return@transaction
        replace(row, row.copy(room = upload.room, media = upload.media))
    }

    suspend fun change(id: UUID, words: List<String>? = null, delete: Boolean = false) = transaction {
        val row = rows.first { it.item.id == id && !it.deleted }
        replace(row, when {
            delete && row.local -> null
            delete -> row.copy(deleted = true)
            words != null -> row.copy(item = row.item.copy(words = stickerWords(words)), edit = !row.local)
            else -> row.copy(item = row.item.copy(order = nextOrder()), front = !row.local)
        })
    }
}
