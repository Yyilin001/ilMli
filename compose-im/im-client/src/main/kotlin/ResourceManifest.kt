package com.composeim.client

import com.composeim.media.range.Span
import java.io.*
import java.security.MessageDigest
import java.util.Base64
import java.util.UUID
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject

internal const val BLOCK = 1_048_576
private fun ByteArray.hash() = MessageDigest.getInstance("SHA-256").digest(this)
private fun ByteArray.hexString() = joinToString("") { "%02x".format(it) }
private fun JSONObject.checksum(key: String): String {
    val value = getJSONObject(key)
    valid(value.getString("algorithm") == "sha256")
    return value.getString("value").also { valid(it.matches(Regex("[0-9a-f]{64}"))) }
}

internal class ResourceManifest(plan: JSONObject) {
    private val source = plan.getJSONObject("blockManifest")
    val length = source.getLong("byteCount")
    val checksum = source.checksum("checksum")
    val digest = source.checksum("digest")
    private val hashes = Base64.getDecoder().decode(source.getString("hashes"))

    init {
        valid(source.getInt("version") == 1 && length in 1..512L * BLOCK &&
            hashes.size.toLong() == 32 * ((length + BLOCK - 1) / BLOCK) && plan.checksum("checksum") == checksum)
        val bytes = ByteArrayOutputStream()
        DataOutputStream(bytes).use { builder ->
            builder.write("im-resource-blocks-v1\u0000".encodeToByteArray())
            builder.writeLong(length)
            builder.writeLong(BLOCK.toLong())
            builder.write(checksum.chunked(2).map { it.toInt(16).toByte() }.toByteArray())
            builder.write(hashes)
        }
        valid(bytes.toByteArray().hash().hexString() == digest)
    }

    fun verify(span: Span, bytes: ByteArray): Boolean {
        val index = (span.start / BLOCK).toInt() * 32
        return span.start % BLOCK == 0L && span.end == minOf(length, span.start + BLOCK) &&
            bytes.size.toLong() == span.size && bytes.hash().contentEquals(hashes.copyOfRange(index, index + 32))
    }

    fun checkPlan(plan: JSONObject, span: Span, generation: UUID) {
        val grant = plan.getJSONObject("backgroundDownloadAuthorization")
        fun matches(range: JSONObject) = range.getLong("lowerBound") == span.start && range.getLong("upperBound") == span.end - 1
        valid(plan.getString("mode") == "http_range_get" && ResourceManifest(plan).digest == digest &&
            matches(plan.getJSONObject("byteRange")) && matches(grant.getJSONObject("byteRange")) &&
            plan.getLong("expectedByteCount") == span.size && grant.getLong("expectedByteCount") == length &&
            grant.checksum("checksum") == checksum && grant.checksum("manifestDigest") == digest &&
            UUID.fromString(grant.getString("requestGeneration")) == generation &&
            grant.getLong("expiresAtMilliseconds") > System.currentTimeMillis())
    }

    private companion object { val locks = Array(32) { Mutex() } }

    /** The staging directory is per account. Only verified blocks survive an interruption. */
    suspend fun copyTo(directory: File, media: UUID, fetch: suspend (Span) -> ByteArray,
        progress: (Long, Long) -> Unit, destination: () -> OutputStream) {
        locks[media.hashCode() and 31].withLock {
            directory.mkdirs()
            val partial = File(directory, "$media-$digest.part")
            val context = currentCoroutineContext()
            RandomAccessFile(partial, "rw").use { file ->
                val whole = MessageDigest.getInstance("SHA-256")
                var offset = 0L
                while (offset < length) {
                    context.ensureActive()
                    val span = Span(offset, minOf(length, offset + BLOCK))
                    val cached = if (file.length() >= span.end) {
                        file.seek(offset)
                        ByteArray(span.size.toInt()).also { file.readFully(it) }.takeIf { verify(span, it) }
                    } else null
                    val block = cached ?: fetch(span).also {
                        valid(verify(span, it))
                        file.seek(offset)
                        file.write(it)
                    }
                    whole.update(block)
                    offset = span.end
                    progress(offset, length)
                }
                file.setLength(length)
                valid(whole.digest().hexString() == checksum)
            }
            context.ensureActive()
            destination().use { output ->
                partial.inputStream().use { input ->
                    val buf = ByteArray(65536)
                    while (true) {
                        context.ensureActive()
                        val count = input.read(buf)
                        if (count < 0) break
                        output.write(buf, 0, count)
                    }
                }
            }
            partial.delete()
        }
    }
}
