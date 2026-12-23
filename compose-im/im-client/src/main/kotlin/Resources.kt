package com.composeim.client

import java.io.IOException
import java.io.File
import java.io.RandomAccessFile
import java.io.OutputStream
import com.composeim.media.range.Span
import com.google.protobuf.ByteString
import com.composeim.media.range.validatePartialResponse
import java.net.URL
import java.net.URLDecoder
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.atomic.AtomicLong
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLSocketFactory
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

private fun UUID.key() = toString().uppercase()
private fun UUID.json() = JSONObject().put("rawValue", key())
private fun JSONObject.id(key: String) = UUID.fromString(getJSONObject(key).getString("rawValue"))
private fun ByteArray.sha256() = MessageDigest.getInstance("SHA-256").digest(this).joinToString("") { "%02x".format(it) }
private const val MAX_SINGLE_BYTES = 8 * 1024 * 1024

/** Foreground transfers for same-origin or signed HTTPS object-storage providers (e.g. OSS). Never forward control-plane credentials. */
internal suspend fun transferResource(
    base: URL, tls: SSLSocketFactory?, plan: JSONObject, payload: ByteArray?, token: String, device: String,
): ByteArray = withContext(Dispatchers.IO) {
    val upload = payload != null
    val interval = plan.optJSONObject("byteRange")?.let { Span(it.getLong("lowerBound"), it.getLong("upperBound") + 1) }
    val mode = if (upload) (if (interval == null) "http_put" else "http_part_put") else if (interval == null) "http_get" else "http_range_get"
    val expected = plan.getLong("expectedByteCount")
    val maxBytes = if (upload) MAX_SINGLE_BYTES.toLong() else 64L * 1024 * 1024
    val rawUrl = plan.getString("url")
    val url = if (rawUrl.startsWith("/")) URL(base, rawUrl) else URL(rawUrl)
    val basePort = if (base.port != -1) base.port else base.defaultPort
    val urlPort = if (url.port != -1) url.port else url.defaultPort
    val sameOrigin = url.host.equals(base.host, true) && urlPort == basePort
    val path = if (upload) "/api/resource-bytes/upload/" else "/api/resource-bytes/(?:download/)?"
    val signedObject = Regex(path + "[a-fA-F0-9]{8}-(?:[a-fA-F0-9]{4}-){3}[a-fA-F0-9]{12}")
    fun isolated(value: String): Boolean {
        val decoded = runCatching { URLDecoder.decode(value, "UTF-8") }.getOrDefault(value)
        return token !in value && token !in decoded && !decoded.contains(device, true)
    }
    valid(plan.getInt("version") == 2 && plan.getString("mode") == mode && expected in 1..maxBytes &&
        plan.getLong("expiresAtUnixMilliseconds") > System.currentTimeMillis() && (interval == null || interval.size == expected) &&
        url.protocol.equals("https", true) && url.host.isNotBlank() &&
        url.userInfo == null && url.ref == null && url.toString().toByteArray().size <= 8192 &&
        (!sameOrigin || url.path.matches(signedObject)) && isolated(url.toString()))
    val hash = plan.optJSONObject("checksum")
    if (hash != null) valid(hash.getString("algorithm") == "sha256")
    if (payload != null) valid(expected == payload.size.toLong() && (hash == null || payload.sha256() == hash.getString("value")))
    else valid(hash != null)
    val connection = url.openConnection() as HttpsURLConnection
    try {
        // 仅同源服务挂载自定义 CA；外部对象存储（如 Aliyun OSS）使用系统默认根证书信任链。
        if (sameOrigin) {
            tls?.let { connection.sslSocketFactory = it }
        }
        connection.connectTimeout = 15000
        connection.readTimeout = 30000
        connection.instanceFollowRedirects = false
        connection.useCaches = false
        connection.requestMethod = if (upload) "PUT" else "GET"
        val forbiddenHeaders = setOf(
            "host", "cookie", "set-cookie", "connection", "proxy-connection",
            "proxy-authorization", "proxy-authenticate", "transfer-encoding", "content-length", "range",
            "te", "trailer", "upgrade", "keep-alive", "expect", "referer", "origin", "x-im-device-id",
        )
        val headers = plan.optJSONArray("headers") ?: JSONArray()
        for (index in 0 until headers.length()) {
            val entry = headers.getJSONObject(index)
            val header = entry.getString("name")
            val lower = header.lowercase()
            val value = entry.getString("value")
            val kind = entry.optString("kind", "content")
            val allowedHeader = lower !in forbiddenHeaders &&
                !lower.startsWith("sec-") &&
                !lower.startsWith("proxy-") &&
                !lower.startsWith("x-forwarded-") &&
                !lower.startsWith("x-im-") &&
                (lower != "authorization" || kind == "object_capability")
            valid(allowedHeader && isolated(value) && value.none { it.isISOControl() })
            connection.setRequestProperty(header, value)
        }
        if (payload != null) {
            connection.doOutput = true
            connection.setFixedLengthStreamingMode(payload.size)
            connection.outputStream.use { it.write(payload) }
            if (connection.responseCode !in 200..299) throw IOException("Upload failed (${connection.responseCode})")
            ByteArray(0)
        } else {
            connection.setRequestProperty("Accept-Encoding", "identity")
            if (interval != null) {
                valid(interval.size == expected)
                connection.setRequestProperty("Range", "bytes=${interval.start}-${interval.end - 1}")
                validatePartialResponse(connection.responseCode, connection.getHeaderField("Content-Range"),
                    connection.contentEncoding, connection.contentLengthLong.takeIf { it >= 0 }, interval, ResourceManifest(plan).length)
            } else if (connection.responseCode != 200) throw IOException("Download failed (${connection.responseCode})")
            val bytes = ByteArray(expected.toInt())
            connection.inputStream.use { stream ->
                var offset = 0
                while (offset < bytes.size) {
                    ensureActive()
                    val n = stream.read(bytes, offset, minOf(16384, bytes.size - offset))
                    if (n <= 0) throw IOException("Truncated attachment")
                    offset += n
                }
                valid(stream.read() == -1)
            }
            if (interval != null) valid(ResourceManifest(plan).verify(interval, bytes))
            else valid(bytes.sha256() == checkNotNull(hash).getString("value"))
            bytes
        }
    } finally { connection.disconnect() }
}

class UploadRejected : IOException("Upload rejected")

data class AttachmentPreviews(
    val width: Int, val height: Int, val thumbnail: ByteString, val poster: ByteString, val thumbHash: ByteString,
) {
    init {
        require(width in 1..16384 && height in 1..16384 && width <= 40_000_000 / height)
        require(thumbnail.size() in 1..65536 && poster.size() in 1..262144 && thumbHash.size() in 5..64)
    }
}

data class AttachmentUpload(
    val room: UUID, val name: String, val contentType: String,
    val operation: UUID = UUID.randomUUID(), val media: UUID = UUID.randomUUID(),
    val durationMillis: Long? = null, val previews: AttachmentPreviews? = null,
) {
    init {
        require(previews == null || contentType.startsWith("image/") || contentType.startsWith("video/"))
        require(durationMillis == null || (durationMillis in 1..2_678_400_000L &&
            (contentType.startsWith("video/") || contentType.startsWith("audio/"))))
    }
}

private val resourceRateLimitUntilMs = AtomicLong(0L)

internal fun resourceCooldownRemainingMs(): Long =
    (resourceRateLimitUntilMs.get() - android.os.SystemClock.elapsedRealtime()).coerceAtLeast(0L)

internal fun recordResourceRateLimit(retryAfterSeconds: Long) {
    val waitMs = retryAfterSeconds.coerceIn(1L, 65L) * 1000L + 250L
    val target = android.os.SystemClock.elapsedRealtime() + waitMs
    while (true) {
        val current = resourceRateLimitUntilMs.get()
        if (target <= current || resourceRateLimitUntilMs.compareAndSet(current, target)) break
    }
}

/** Only a definite refusal from the authenticated rate limiter permits this retry.
 * Keep the same locator, operation ID and payload. Never replay signed byte transfers here. */
internal suspend fun <T> resourceRequest(send: suspend () -> T): T {
    var remaining = 65L
    var retries = 0
    while (true) {
        val cooldown = resourceCooldownRemainingMs()
        if (cooldown > 0L) delay(cooldown.coerceAtMost(65_000L))
        try { return send() }
        catch (failure: AccountFailure) {
            val seconds = failure.retryAfterSeconds
            if (failure.status != 429 || seconds == null || seconds !in 1..remaining || retries >= 2) {
                if (failure.status == 429 && seconds != null && seconds > 0) recordResourceRateLimit(seconds)
                throw failure
            }
            recordResourceRateLimit(seconds)
            remaining -= seconds
            retries++
            delay(seconds * 1000L + 250L)
        }
    }
}

class Resources internal constructor(
    private val owner: Identity,
    private val directory: File,
    private val authorized: () -> Boolean,
    private val request: suspend (String, JSONObject?) -> JSONObject,
    private val transfer: suspend (JSONObject, ByteArray?) -> ByteArray,
) {
    companion object {
        suspend fun awaitCooldown() {
            val remaining = resourceCooldownRemainingMs()
            if (remaining > 0L) delay(remaining.coerceAtMost(65_000L))
        }
    }
    internal suspend fun queryDirectory(account: Identity, query: RoomFileQuery, scan: FileScan): DirectoryResponse {
        require(owner == account)
        check(authorized())
        val response = request("/api/rooms/${query.room.key()}/resources/query", query.body(scan.cursor))
        check(authorized())
        return directoryResponse(query, scan, response)
    }

    suspend fun upload(command: AttachmentUpload, input: ByteArray): UUID = withContext(Dispatchers.IO) {
        require(input.size in 1..MAX_SINGLE_BYTES)
        val bytes = input.copyOf()
        uploadParts(command, bytes.size.toLong(), bytes.sha256(), { _, _ -> }) { _, _ -> bytes }
    }

    /** Keep command and file together until the server confirms completion. */
    suspend fun uploadFile(command: AttachmentUpload, input: File, progress: (Long, Long) -> Unit = { _, _ -> }): UUID =
        withContext(Dispatchers.IO) {
            RandomAccessFile(input, "r").use { file ->
                val length = file.length()
                require(length in 1..256L * BLOCK)
                val hash = MessageDigest.getInstance("SHA-256")
                val buffer = ByteArray(65536)
                var remaining = length
                while (remaining > 0) {
                    ensureActive()
                    val count = minOf(buffer.size.toLong(), remaining).toInt()
                    file.readFully(buffer, 0, count)
                    hash.update(buffer, 0, count)
                    remaining -= count
                }
                val digest = hash.digest().joinToString("") { "%02x".format(it) }
                uploadParts(command, length, digest, progress) { start, size ->
                    file.seek(start)
                    ByteArray(size).also { file.readFully(it) }
                }
            }
        }

    suspend fun uploadAvatar(jpeg: ByteArray, operation: UUID = UUID.randomUUID(),
                             media: UUID = UUID.randomUUID(), room: UUID? = null): UUID = withContext(Dispatchers.IO) {
        require(jpeg.size in 1..2 * 1024 * 1024)
        val bytes = jpeg.copyOf()
        val options = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        require(options.outMimeType == "image/jpeg" && options.outWidth == 256 && options.outHeight == 256 && bytes.size <= 262144)
        val bitmap = requireNotNull(android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size))
        val thumb = android.graphics.Bitmap.createScaledBitmap(bitmap, 128, 128, true)
        val thumbnail = java.io.ByteArrayOutputStream().use {
            check(thumb.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, it))
            it.toByteArray()
        }
        require(thumbnail.size <= 65536)
        val usage = if (room == null) JSONObject().put("userAvatar", JSONObject())
            else JSONObject().put("groupAvatar", JSONObject().put("_0", room.json()))
        uploadPlan(media, operation, "avatar.jpg", "image/jpeg", usage, if (room == null) "account" else "room", room ?: owner.user,
            bytes.size.toLong(), bytes.sha256(), { _, _ -> }, mapOf("thumbnail" to thumbnail, "poster" to bytes)) { _, _ -> bytes }
    }

    suspend fun avatar(visible: ProfileResult.Visible): ByteArray? {
        require(visible.viewer == owner)
        val media = visible.profile?.avatar ?: return null
        val descriptor = visible.access?.let { JSONObject(it) } ?: return null
        return avatarBytes(media, descriptor)?.takeIf { visible.profile?.avatar == media }
    }

    suspend fun groupAvatar(view: GroupAvatarView): ByteArray? {
        require(view.owner == owner)
        val media = view.media ?: return null
        if (!view.valid()) return null
        val descriptor = JSONObject(checkNotNull(view.access))
        return avatarBytes(media, descriptor)?.takeIf { view.valid() }
    }

    private suspend fun avatarBytes(media: UUID, descriptor: JSONObject): ByteArray? {
        val plan = descriptor.optJSONObject("plan") ?: return null
        val count = descriptor.getLong("byteCount")
        valid(descriptor.id("mediaID") == media && descriptor.getLong("version") > 0 &&
            count in 1..2097152L && plan.getLong("expectedByteCount") == count && plan.isNull("byteRange") &&
            descriptor.getJSONObject("checksum").getString("value") == plan.getJSONObject("checksum").getString("value"))
        return transfer(plan, null)
    }

    private suspend fun uploadParts(command: AttachmentUpload, length: Long, digest: String,
        progress: (Long, Long) -> Unit, read: (Long, Int) -> ByteArray): UUID =
        uploadPlan(command.media, command.operation, command.name, command.contentType,
            JSONObject().put("messageAttachment", JSONObject().put("_0", command.room.json())), "room", command.room,
            length, digest, progress, durationMillis = command.durationMillis, attachment = command.previews, read = read)

    private suspend fun uploadPlan(media: UUID, operation: UUID, name: String, contentType: String,
        usage: JSONObject, home: String, scope: UUID, length: Long, digest: String,
        progress: (Long, Long) -> Unit, avatar: Map<String, ByteArray> = emptyMap(),
        durationMillis: Long? = null, attachment: AttachmentPreviews? = null, read: (Long, Int) -> ByteArray): UUID {
        require(name.isNotBlank() && name.none { it == '/' || it.code == 92 || it.isISOControl() })
        val caps = request("/api/resource-capabilities", null)
        val modes = caps.getJSONArray("uploadModes")
        val multipart = length > MAX_SINGLE_BYTES
        val mode = if (multipart) "http_part_put" else "http_put"
        valid(caps.getInt("version") == 3 && length <= caps.getLong("maximumBytes") &&
            (0 until modes.length()).any { modes.getString(it) == mode })
        val base = "/api/resource-uploads"
        val declaration = JSONObject().put("mediaID", media.json()).put("operationID", operation.json())
            .put("usage", usage)
            .put("contentType", contentType).put("byteCount", length)
            .put("checksum", JSONObject().put("algorithm", "sha256").put("value", digest))
            .put("clientModes", JSONArray().put(mode)).put("displayName", name)
        durationMillis?.let { declaration.put("clientDurationMilliseconds", it) }
        val previews = if (attachment == null) avatar else {
            declaration.put("clientThumbHash", java.util.Base64.getEncoder().encodeToString(attachment.thumbHash.toByteArray()))
            mapOf("thumbnail" to attachment.thumbnail.toByteArray(), "poster" to attachment.poster.toByteArray())
        }
        if (previews.isNotEmpty()) {
            val manifest = JSONObject()
            for ((slot, data) in previews) manifest.put(slot, JSONObject().put("byteCount", data.size)
                .put("checksum", JSONObject().put("algorithm", "sha256").put("value", data.sha256())))
            declaration.put("previewManifest", manifest)
                .put("clientImageDimensions", JSONObject().put("width", attachment?.width ?: 256).put("height", attachment?.height ?: 256))
        }
        var session = request(base, declaration)
        val locator = session.getJSONObject("locator")
        val sessionId = locator.id("sessionID")
        fun validateSession() {
            val location = session.getJSONObject("locator")
            valid(location.id("sessionID") == sessionId &&
                location.getJSONObject("home").getJSONObject(home).id("_0") == scope &&
                session.id("mediaID") == media && session.getLong("generation") > 0)
        }
        validateSession()
        if (session.getString("state") in listOf("created", "uploading")) {
            val generation = session.getLong("generation")
            for ((slot, data) in previews) {
                val input = JSONObject().put("locator", locator).put("generation", generation)
                    .put("slot", slot).put("confirm", false)
                val target = request("$base/previews", input)
                when {
                    target.has("stored") -> continue
                    target.has("supply") -> input.put("bytes", java.util.Base64.getEncoder().encodeToString(data))
                    else -> {
                        val plan = target.getJSONObject("direct").getJSONObject("_0")
                        val planHash = plan.optJSONObject("checksum")
                        valid(plan.getString("mode") == "http_put" && (planHash == null || planHash.getString("value") == data.sha256()))
                        transfer(plan, data)
                        input.put("confirm", true)
                    }
                }
                valid(request("$base/previews", input).has("stored"))
            }
            val body = JSONObject().put("locator", locator).put("generation", generation)
                .put("partNumbers", JSONArray()).put("background", false)
            val sent = mutableSetOf<Int>()
            while (true) {
                val plans = request("$base/targets", body).getJSONArray("plans")
                valid(plans.length() <= 1)
                if (plans.length() == 0) break
                val plan = plans.getJSONObject(0)
                valid(plan.getString("mode") == mode)
                if (!multipart) {
                    transfer(plan, read(0, length.toInt()))
                    progress(length, length)
                    break
                }
                val number = plan.getInt("partNumber")
                val interval = plan.getJSONObject("byteRange")
                val start = interval.getLong("lowerBound")
                val end = interval.getLong("upperBound")
                valid(number in 1..minOf(caps.getInt("maximumParts"), 10000) && sent.add(number) &&
                    start in 0 until length && end in start until length && end - start < MAX_SINGLE_BYTES &&
                    end - start + 1 == plan.getLong("expectedByteCount"))
                transfer(plan, read(start, (end - start + 1).toInt()))
                progress(end + 1, length)
            }
            session = request("$base/status", locator)
            validateSession()
            if (session.getString("state") in listOf("created", "uploading")) {
                valid(session.getLong("generation") == generation)
                if (multipart) {
                    val parts = session.getJSONArray("confirmedParts")
                    var total = 0L
                    for (i in 0 until parts.length()) {
                        val part = parts.getJSONObject(i)
                        valid(part.getInt("number") == i + 1 && part.getLong("byteCount") in 1..MAX_SINGLE_BYTES.toLong())
                        total += part.getLong("byteCount")
                    }
                    valid(total == length)
                }
                session = request("$base/finalize", JSONObject().put("locator", locator).put("generation", generation)
                    .put("parts", session.getJSONArray("confirmedParts")))
            }
        }
        repeat(20) {
            validateSession()
            if (session.getString("state") == "completed" && session.getString("resourceState") == "ready")
                return media
            if (session.getString("state") in setOf("failed", "cancelled", "expired") ||
                session.getString("resourceState") in setOf("deleted", "rejected")) throw UploadRejected()
            delay(500)
            session = request("$base/status", locator)
        }
        throw IOException("Resource not ready")
    }

    /** Request only the derived JPEG. Never substitute the original on preview failure. */
    suspend fun preview(room: UUID, message: UUID, media: UUID, large: Boolean = false): ByteArray =
        transfer(previewDescriptor(room, message, media, large).first, null)

    /** Resolve the exact variant without downloading its bytes or exposing the transfer plan. */
    suspend fun previewImportSource(room: UUID, message: UUID, media: UUID, large: Boolean = false) =
        ImportSource.Message(room, message, media, previewDescriptor(room, message, media, large).second)

    private suspend fun previewDescriptor(room: UUID, message: UUID, media: UUID, large: Boolean): Pair<JSONObject, UUID> {
        val size = if (large) 1280 else 320
        val path = "/api/resource-downloads/${media.key()}?room_id=${room.key()}&message_id=${message.key()}&image_size=$size"
        val envelope = request(path, null)
        val plan = envelope.getJSONObject("plan")
        val preview = envelope.getJSONObject("preview")
        val key = preview.getJSONObject("key")
        val resource = key.getJSONObject("resource")
        val bytes = preview.getLong("byteCount")
        valid(resource.id("mediaID") == media && resource.getJSONObject("home").getJSONObject("room").id("_0") == room &&
            key.getJSONObject("rendition").getJSONObject("derived").getLong("version") > 0 &&
            bytes in 1..(if (large) 262144L else 65536L) && bytes == plan.getLong("expectedByteCount") &&
            preview.getJSONObject("checksum").getString("algorithm") == "sha256" &&
            preview.getJSONObject("checksum").getString("value") == plan.getJSONObject("checksum").getString("value") &&
            plan.getString("mode") == "http_get" && plan.isNull("byteRange"))
        return plan to key.getJSONObject("rendition").getJSONObject("derived").id("id")
    }

    suspend fun download(room: UUID, message: UUID, media: UUID): ByteArray {
        val path = "/api/resource-downloads/${media.key()}?room_id=${room.key()}&message_id=${message.key()}"
        val envelope = request(path, null)
        valid(envelope.isNull("preview"))
        val plan = envelope.getJSONObject("plan")
        valid(plan.isNull("byteRange"))
        return transfer(plan, null)
    }

    private suspend fun block(path: String, manifest: ResourceManifest, span: Span): ByteArray {
        val generation = UUID.randomUUID()
        val rangePath = "$path&range_start=${span.start}&range_end=${span.end - 1}" +
            "&range_generation=${generation.key()}&manifest_digest=${manifest.digest}"
        val target = request(rangePath, null)
        valid(target.isNull("preview"))
        val range = target.getJSONObject("plan")
        manifest.checkPlan(range, span, generation)
        return transfer(range, null)
    }

    private fun messagePath(room: UUID, message: UUID, media: UUID) =
        "/api/resource-downloads/${media.key()}?room_id=${room.key()}&message_id=${message.key()}"

    private fun favoritePath(favorite: UUID, media: UUID) =
        "/api/resource-downloads/${media.key()}?favorite_id=${favorite.key()}"

    private suspend fun downloadPlan(path: String): JSONObject {
        val envelope = request(path, null)
        val plan = envelope.getJSONObject("plan")
        valid(envelope.isNull("preview") && plan.getString("mode") == "http_get" && plan.isNull("byteRange"))
        return plan
    }

    /** Callers own the source until the player closes or the message is invalidated. */
    suspend fun playback(room: UUID, message: UUID, media: UUID) = playback(messagePath(room, message, media))

    suspend fun playbackFavorite(favorite: UUID, media: UUID) = playback(favoritePath(favorite, media))

    private suspend fun playback(path: String): android.media.MediaDataSource {
        val plan = downloadPlan(path)
        if (plan.isNull("blockManifest")) {
            // Legacy objects only have a whole-file digest and are subject to the single GET limit.
            val bytes = transfer(plan, null)
            return PlaybackSource(bytes.size.toLong(), authorized) {
                bytes.copyOfRange(it.start.toInt(), it.end.toInt())
            }
        }
        val manifest = ResourceManifest(plan)
        valid(plan.getLong("expectedByteCount") == manifest.length)
        return PlaybackSource(manifest.length, authorized) { block(path, manifest, it) }
    }

    suspend fun downloadTo(room: UUID, message: UUID, media: UUID, progress: (Long, Long) -> Unit = { _, _ -> },
        destination: () -> OutputStream) = copy(messagePath(room, message, media), media, progress, destination,
            LocalOriginals(directory).file(room, message, media))

    internal suspend fun fetchOriginal(account: Identity, entry: ChatFile, output: File, automatic: Boolean) {
        require(account == owner)
        copy(messagePath(entry.room, entry.message, entry.media), entry.media, { _, _ -> }, { output.outputStream() },
            expectedSize = if (automatic) entry.info.size else null)
    }

    suspend fun downloadFavoriteTo(favorite: UUID, media: UUID, progress: (Long, Long) -> Unit = { _, _ -> },
        destination: () -> OutputStream) = copy(favoritePath(favorite, media), media, progress, destination)

    private suspend fun copy(path: String, media: UUID, progress: (Long, Long) -> Unit,
        destination: () -> OutputStream, local: File? = null, expectedSize: Long? = null) = withContext(Dispatchers.IO) {
        val plan = downloadPlan(path)
        if (expectedSize != null) valid(plan.getLong("expectedByteCount") == expectedSize)
        if (local != null && local.isFile &&
            LocalOriginals(directory).copyIfValid(local, plan, authorized, progress, destination)) return@withContext
        if (plan.isNull("blockManifest")) {
            val bytes = transfer(plan, null)
            ensureActive()
            destination().use { it.write(bytes) }
            progress(bytes.size.toLong(), bytes.size.toLong())
        } else {
            val manifest = ResourceManifest(plan)
            valid(plan.getLong("expectedByteCount") == manifest.length)
            manifest.copyTo(directory, media, { block(path, manifest, it) }, progress, destination)
        }
    }
}
