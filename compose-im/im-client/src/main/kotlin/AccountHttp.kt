package com.composeim.client

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.URL
import javax.net.ssl.HttpsURLConnection

class AccountFailure(val status: Int, val retryAfterSeconds: Long?, val code: String?) :
    Exception("Account service returned HTTP $status")

internal fun interface AccountTransport {
    suspend fun post(path: String, body: JSONObject): JSONObject
    suspend fun sticker(id: java.util.UUID, token: String, device: String, size: Int): ByteArray =
        throw UnsupportedOperationException("Sticker content unavailable")
    suspend fun transfer(plan: JSONObject, payload: ByteArray?, token: String, device: String): ByteArray =
        throw UnsupportedOperationException("Resource transfer unavailable")
    suspend fun authorized(path: String, body: JSONObject?, token: String, device: String, method: String): JSONObject =
        throw UnsupportedOperationException("Authenticated API unavailable")
}

private val clientVersionPattern = Regex("[a-zA-Z0-9][a-zA-Z0-9._+-]{0,63}")

internal fun HttpsURLConnection.setRegistrationVersion(version: String?) {
    if (requestMethod == "POST" && url.path == "/api/device-credentials" &&
        version != null && clientVersionPattern.matches(version)) {
        setRequestProperty("X-IM-Client-Version", version)
    }
}

internal class AccountHttp(
    private val base: URL,
    private val tls: javax.net.ssl.SSLSocketFactory? = null,
    private val clientVersion: String? = null,
) : AccountTransport {
    init {
        require(base.protocol == "https" && base.host.isNotBlank() && base.userInfo == null &&
            base.query == null && base.ref == null && base.path in listOf("", "/"))
    }

    override suspend fun sticker(id: java.util.UUID, token: String, device: String, size: Int) = withContext(Dispatchers.IO) {
        require(size in 1..MAX_STICKER_BYTES)
        val connection = URL(base, "/api/me/stickers/$id/content").openConnection() as HttpsURLConnection
        try {
            connection.apply {
                tls?.let { sslSocketFactory = it }
                connectTimeout = 15000
                readTimeout = 30000
                instanceFollowRedirects = false
                useCaches = false
                setRequestProperty("Authorization", "Bearer $token")
                setRequestProperty("X-IM-Device-ID", device)
            }
            val status = connection.responseCode
            if (status != 200) throw AccountFailure(status, null, null)
            val bytes = ByteArray(size)
            connection.inputStream.use { input ->
                var offset = 0
                while (offset < size) {
                    ensureActive()
                    val n = input.read(bytes, offset, size - offset)
                    if (n < 0) throw IOException("Incomplete sticker")
                    offset += n
                }
                if (input.read() != -1) throw IOException("Oversized sticker")
            }
            bytes
        } finally { connection.disconnect() }
    }

    override suspend fun transfer(plan: JSONObject, payload: ByteArray?, token: String, device: String) =
        transferResource(base, tls, plan, payload, token, device)

    override suspend fun post(path: String, body: JSONObject): JSONObject = request(path, body, null, null, "POST")

    override suspend fun authorized(path: String, body: JSONObject?, token: String, device: String, method: String) =
        request(path, body, token, device, method)

    private suspend fun request(path: String, body: JSONObject?, token: String?, device: String?, method: String): JSONObject = withContext(Dispatchers.IO) {
        require(path.startsWith("/api/"))
        val connection = URL(base, path).openConnection() as HttpsURLConnection
        try {
            connection.apply {
                tls?.let { sslSocketFactory = it }
                connectTimeout = 15000
                readTimeout = 15000
                instanceFollowRedirects = false
                useCaches = false
                requestMethod = method
                setRegistrationVersion(clientVersion)
                if (token != null) {
                    setRequestProperty("Authorization", "Bearer $token")
                    setRequestProperty("X-IM-Device-ID", checkNotNull(device))
                }
                setRequestProperty("Content-Type", "application/json")
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Cache-Control", "no-store")
                doOutput = body != null
            }
            if (body != null) {
                val payload = body.toString().encodeToByteArray()
                connection.setFixedLengthStreamingMode(payload.size)
                connection.outputStream.use { it.write(payload) }
            }
            val status = connection.responseCode
            val passwordMutation = path in setOf("/api/account-auth/password/change",
                "/api/account-auth/password/recovery-code", "/api/account-auth/password/recover")
            if (passwordMutation && status == 200) throw IOException("Unconfirmed password operation")
            if (path == "/api/push-endpoint/intent" && status in 200..299 &&
                (status != 204 || connection.contentLengthLong > 0)) throw IOException("Unconfirmed push intent")
            if (status == 204) {
                if (passwordMutation && connection.contentLengthLong > 0) throw IOException("Unexpected response body")
                if (path.startsWith("/api/me/favorites/") && method != "DELETE") throw IOException("Missing snapshot")
                return@withContext JSONObject()
            }
            if (method == "DELETE" && status == 200) throw IOException("Unexpected delete response")
            val json = connection.contentType?.substringBefore(';')?.trim().equals("application/json", true)
            val maxBytes = when {
                path.endsWith("/resources/query") -> 512 * 1024
                path.startsWith("/api/me/favorites/") -> 262144
                path.startsWith("/api/me/favorites") -> 16 * 1024 * 1024
                path == "/api/profile-presentations/batch" -> 2 * 1024 * 1024
                path.startsWith("/api/public-identities/") -> 8192
                else -> 1024 * 1024
            }
            fun readJson(): JSONObject {
                val bytes = ByteArrayOutputStream()
                val stream = if (status == 200) connection.inputStream else connection.errorStream
                stream?.use {
                    val buffer = ByteArray(8192)
                    while (true) {
                        ensureActive()
                        val n = it.read(buffer)
                        if (n < 0) break
                        if (bytes.size() + n > maxBytes) throw IOException("Account response too large")
                        bytes.write(buffer, 0, n)
                    }
                }
                return try {
                    val text = bytes.toString("UTF-8")
                    if (status == 200 && path == "/api/resource-uploads/targets")
                        JSONObject().put("plans", org.json.JSONArray(text))
                    else JSONObject(text)
                }
                catch (_: org.json.JSONException) { throw IOException("Invalid account response") }
            }
            if (status != 200) {
                if (json && method == "POST" && path.startsWith("/api/rooms/") && path.endsWith("/avatar") &&
                    status in setOf(403, 409, 422)) {
                    val response = readJson()
                    val outcome = response.optJSONObject("outcome")
                    val expected = when (status) {
                        403 -> outcome?.has("forbidden") == true
                        409 -> outcome?.has("revisionConflict") == true || outcome?.has("idempotencyConflict") == true
                        else -> outcome?.has("resourceUnavailable") == true
                    }
                    if (!expected) throw AccountFailure(status, null, null)
                    return@withContext response
                }
                val retry = connection.getHeaderField("Retry-After")?.toLongOrNull()?.takeIf { it > 0 }
                val code = if (status == 409 && json) readJson().optString("code") else null
                throw AccountFailure(status, retry, code)
            }
            if (!json) throw IOException("Unexpected account response type")
            readJson().also { response ->
                if (method == "POST" && path.startsWith("/api/rooms/") && path.endsWith("/avatar")) {
                    valid(response.getJSONObject("outcome").has("committed"))
                }
            }
        } finally {
            connection.disconnect()
        }
    }
}
