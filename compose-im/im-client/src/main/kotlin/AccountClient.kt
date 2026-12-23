package com.composeim.client

import android.content.Context
import android.os.Build
import com.composeim.network.ConnectionPrerequisiteUnavailable
import com.composeim.network.RealtimeConnection
import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.network.ReconnectLoop
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.conscrypt.Conscrypt
import org.json.JSONObject
import java.io.IOException
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.Normalizer
import java.util.Base64
import java.util.UUID
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory

data class Identity(val user: UUID, val device: UUID)
data class Registration(val handle: String, val displayName: String) {
    internal val publicHandle get() = handle.removePrefix("@").lowercase()
    internal val normalizedName get() = Normalizer.normalize(displayName, Normalizer.Form.NFC).trim()
}

enum class SignInIssue { ACCOUNT, PASSWORD, PUBLIC_HANDLE, DISPLAY_NAME }

private val accountFormat = Regex("[A-Za-z0-9_-]{3,64}")
private val publicIdFormat = Regex("[a-z0-9_]{3,32}")

/** Check the same constraints as the request builder without persisting credentials or opening a session. */
fun signInIssue(handle: String, password: String, register: Registration? = null): SignInIssue? {
    if (!accountFormat.matches(handle)) return SignInIssue.ACCOUNT
    if (password.encodeToByteArray().size !in 12..1024 || '\u0000' in password) return SignInIssue.PASSWORD
    if (register != null) {
        if (!publicIdFormat.matches(register.publicHandle)) return SignInIssue.PUBLIC_HANDLE
        val display = register.normalizedName
        if (display.encodeToByteArray().size !in 1..80 || display.any {
                it.isISOControl() || it.category == CharCategory.FORMAT || (it.isWhitespace() && it != ' ')
            }) return SignInIssue.DISPLAY_NAME
    }
    return null
}

private const val DEVICE = "/api/device-credentials"
private fun UUID.wire() = toString().uppercase()
private fun JSONObject.uuid(key: String) = UUID.fromString(getString(key)).also {
    require(it.toString().equals(getString(key), true))
}

private fun JSONObject.validateCredentials(device: UUID): Identity {
    val id = Identity(uuid("userID"), uuid("deviceID"))
    require(id.device == device && getString("accessToken").isNotBlank() && getString("refreshCredential").isNotBlank())
    require(getLong("accessTokenExpiresAtMilliseconds") > 0 && getLong("revocationCredentialExpiresAtMilliseconds") > 0)
    val credential = getString("revocationCredential")
    val suffix = credential.removePrefix("im-revoke-v1.")
    require(suffix != credential && suffix.length == 43 &&
        Base64.getUrlEncoder().withoutPadding().encodeToString(Base64.getUrlDecoder().decode(suffix)) == suffix)
    return id
}

/** Serializes durable transitions. No access or refresh tokens are exposed to Compose. */
class AccountClient internal constructor(
    private val vault: CredentialVault,
    private val http: AccountTransport,
    private val realtime: RealtimeConnection,
    private val now: () -> Long = System::currentTimeMillis,
) {
    companion object {
        fun recoveryCode(): String {
            val bytes = ByteArray(32)
            java.security.SecureRandom().nextBytes(bytes)
            return bytes.joinToString("") { "%02x".format(it) }
        }

        /** Custom trust roots must use the same TLS 1.3 provider as the production gateway. */
        fun realtimeSocketFactory(managers: Array<javax.net.ssl.TrustManager>? = null): SSLSocketFactory {
            if (Build.VERSION.SDK_INT >= 29 && managers == null)
                return SSLSocketFactory.getDefault() as SSLSocketFactory
            val context = if (Build.VERSION.SDK_INT >= 29) SSLContext.getInstance("TLS")
                else SSLContext.getInstance("TLS", Conscrypt.newProvider())
            context.init(null, managers, null)
            return context.socketFactory
        }

        fun create(context: Context, accountBase: URL, realtimeHost: String, realtimePort: Int,
            trust: SSLSocketFactory? = null): AccountClient {
            val name = MessageDigest.getInstance("SHA-256").digest(accountBase.toExternalForm().encodeToByteArray())
                .joinToString("") { "%02x".format(it) }
            @Suppress("DEPRECATION")
            val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName
            return AccountClient(CredentialVault(context, name), AccountHttp(accountBase, trust, version),
                RealtimeConnection(realtimeHost, realtimePort, trust ?: realtimeSocketFactory()))
        }
    }

    fun resources(id: Identity) = Resources(
        owner = id,
        authorized = { signedIn.value == id },
        directory = transferDirectory(vault.directory, id),
        request = { path, body -> resourceRequest { authorized(id, path, body) } },
        transfer = { plan, payload ->
            val token = token(id)
            val result = http.transfer(plan, payload, token, id.device.wire())
            if (signedIn.value != id) throw CancellationException("Account changed")
            result
        },
    )
    fun pushEndpoints(id: Identity) = PushEndpoints(id, vault.directory) { method, path, body ->
        authorized(id, path, body, method)
    }
    fun devices(id: Identity) = Devices(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun nameEdits(id: Identity) = NameEdits(id, vault.directory, aliases(id), nicknames(id))
    fun aliases(id: Identity) = ContactAliases(id) { method, path, body -> authorized(id, path, body, method) }
    fun nicknames(id: Identity) = GroupNicknames(id) { method, path, body -> authorized(id, path, body, method) }
    fun contacts(id: Identity) = Contacts(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun profiles(id: Identity) = Profiles(id) { path, body ->
        if (path == "/api/profile/me" && body != null) authorized(id, path, body, "PUT")
        else authorized(id, path, body)
    }
    fun stickers(id: Identity) = Stickers(
        request = { method, path, body -> authorized(id, path, body, method) },
        download = { sticker -> authenticated(id) { token ->
            http.sticker(sticker.id, token, id.device.wire(), sticker.size)
        } },
    )
    fun favorites(id: Identity) = Favorites(id) { method, path, body -> authorized(id, path, body, method) }
    fun conversationEdits(id: Identity) = ConversationEdits(id, PersonalSync(vault.directory, id)) { path, body ->
        authorized(id, path, body)
    }
    fun preferences(id: Identity) = Preferences(id, PersonalSync(vault.directory, id)) { path, body -> authorized(id, path, body) }
    fun resourceImports(id: Identity) = ResourceImports { path, body -> resourceRequest { importResource(id, path, body) } }

    // Durable jobs persist Retry-After themselves so a pause can stop the next request.
    internal suspend fun importResource(id: Identity, path: String, body: JSONObject) =
        authorized(id, path, body)

    fun forwarding(id: Identity) = Forwarding(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun mutations(id: Identity) = MessageMutations(id) { path, body -> authorized(id, path, body) }
    fun groupAvatars(id: Identity) = GroupAvatars(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun invitations(id: Identity) = Invitations(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun groupAdmin(id: Identity) = GroupAdmin(id, vault.directory) { path, body -> authorized(id, path, body) }
    fun groupCreations(id: Identity) = GroupCreations(id, vault.directory, groups(id))
    fun groups(id: Identity) = Groups(id) { path, body -> authorized(id, path, body) }

    private suspend fun authorized(id: Identity, path: String, body: JSONObject?, method: String = if (body == null) "GET" else "POST"): JSONObject =
        authenticated(id) { http.authorized(path, body, it, id.device.wire(), method) }

    private suspend fun <T> authenticated(id: Identity, request: suspend (String) -> T): T {
        val current = token(id)
        val response = try {
            request(current)
        } catch (failure: AccountFailure) {
            if (failure.status != 401) throw failure
            request(token(id, current))
        }
        if (signedIn.value != id) throw CancellationException("Account changed")
        return response
    }

    private val lock = Mutex()
    private val signedIn = MutableStateFlow<Identity?>(null)
    val identity = signedIn.asStateFlow()
    @Volatile var sessionRejected: Boolean = false
        private set
    private var active: Job? = null
    private var epoch = Any()

    private fun state(): JSONObject = vault.load() ?: JSONObject().put("device", UUID.randomUUID().wire())

    suspend fun restore(): Identity? = withContext(Dispatchers.IO) {
        lock.withLock {
            val record = state()
            val id = record.optJSONObject("credentials")?.validateCredentials(record.uuid("device"))
            sessionRejected = id == null && record.optBoolean("sessionRejected")
            signedIn.value = id
            id
        }
    }

    private suspend fun recover(record: JSONObject) {
        for ((key, path) in listOf("cancel" to "cancel-registration", "revoke" to "revoke")) {
            val body = record.optJSONObject(key) ?: continue
            try {
                http.post("$DEVICE/$path", body)
            } catch (e: AccountFailure) {
                if (e.status != 410 && !(key == "revoke" && e.status == 401)) throw e
            }
            record.remove(key)
            if (key == "cancel") record.put("device", UUID.randomUUID().wire())
            vault.save(record)
        }
    }

    suspend fun retryCleanup() = withContext(Dispatchers.IO) { lock.withLock { recover(state()) } }

    suspend fun changePassword(id: Identity, handle: String, current: String, next: String) =
        passwordOperation(id, "change", handle, current, next, null)

    suspend fun enableRecoveryCode(id: Identity, handle: String, current: String, code: String) =
        passwordOperation(id, "recovery-code", handle, current, null, code)

    suspend fun recoverPassword(handle: String, code: String, next: String) =
        passwordOperation(null, "recover", handle, null, next, code)

    // Never replay a password mutation. A lost response may already have invalidated all devices.
    private suspend fun passwordOperation(id: Identity?, action: String, handle: String, current: String?,
                                          next: String?, code: String?) = withContext(Dispatchers.IO) {
        require(accountFormat.matches(handle))
        for (password in listOfNotNull(current, next)) {
            require(password.encodeToByteArray(throwOnInvalidSequence = true).size in 12..1024 && '\u0000' !in password)
        }
        require(current != next)
        if (code != null) require(code.matches(Regex("[0-9a-f]{64}")))
        lock.withLock {
            check(signedIn.value == id)
            val request = JSONObject().put("accountHandle", handle).put("deviceID", UUID.randomUUID().wire())
                .put("currentPassword", current).put("newPassword", next).put("recoveryCode", code)
            http.post("/api/account-auth/password/$action", request)
            if (id != null && next != null) retire(state())
        }
    }

    suspend fun signIn(handle: String, password: String, register: Registration? = null): Identity =
        withContext(Dispatchers.IO) {
            require(signInIssue(handle, password, register) == null)
            lock.withLock {
                val record = state()
                check(!record.has("credentials")) { "Sign out before switching accounts" }
                recover(record)
                val device = record.uuid("device")
                val request = JSONObject().put("accountHandle", handle).put("password", password).put("deviceID", device.wire())
                val endpoint = if (register == null) "assertion" else {
                    request.put("publicHandle", register.publicHandle).put("displayName", register.normalizedName)
                    "register"
                }
                vault.save(record)
                val assertion = http.post("/api/account-auth/password/$endpoint", request).getString("accountAssertion")
                require(assertion.isNotBlank() && assertion.none { it.code < 32 || it.code == 127 })
                val proof = ByteArray(32).also { SecureRandom().nextBytes(it) }
                val cancellation = JSONObject().put("deviceID", JSONObject().put("rawValue", device.wire()))
                    .put("operationID", UUID.randomUUID().wire())
                    .put("proof", "im-cancel-registration-v1." + Base64.getUrlEncoder().withoutPadding().encodeToString(proof))
                    .put("issueBeforeMilliseconds", now() + 600000)
                vault.save(record.put("cancel", cancellation))
                val issued = http.post(DEVICE, JSONObject().put("accountAssertion", assertion)
                    .put("deviceID", device.wire()).put("operationID", cancellation.getString("operationID"))
                    .put("cancellation", cancellation).put("deviceName", Build.MODEL).put("platform", "Android"))
                val id = issued.validateCredentials(device)
                val echo = issued.optJSONObject("registrationCancellation")
                if (echo == null || echo.uuid("operationID") != cancellation.uuid("operationID") ||
                    echo.getJSONObject("deviceID").uuid("rawValue") != device ||
                    echo.getString("proof") != cancellation.getString("proof") ||
                    echo.getLong("issueBeforeMilliseconds") != cancellation.getLong("issueBeforeMilliseconds")) {
                    vault.save(record.put("revoke", revocation(issued)))
                    throw IOException("Invalid registration confirmation")
                }
                issued.remove("registrationCancellation")
                record.remove("cancel")
                record.remove("sessionRejected")
                vault.save(record.put("credentials", issued))
                sessionRejected = false
                epoch = Any()
                signedIn.value = id
                id
            }
        }

    private fun revocation(credentials: JSONObject) = JSONObject()
        .put("credential", credentials.getString("revocationCredential"))
        .put("operationID", UUID.randomUUID().wire())

    private fun retire(record: JSONObject, rejected: Boolean = false) {
        val previous = signedIn.value ?: record.optJSONObject("credentials")?.let {
            Identity(it.uuid("userID"), record.uuid("device"))
        }
        record.optJSONObject("credentials")?.let {
            record.put("revoke", revocation(it))
            // A revoked device ID cannot be reissued, even for the same user.
            record.put("device", UUID.randomUUID().wire())
        }
        record.remove("credentials")
        record.remove("rotation")
        if (rejected) record.put("sessionRejected", true) else record.remove("sessionRejected")
        vault.save(record)
        sessionRejected = rejected
        epoch = Any()
        signedIn.value = null
        active?.cancel()
        active = null
        previous?.let { clearSessionMutations(vault.directory, it) }
    }

    suspend fun signOut() = withContext(Dispatchers.IO) {
        lock.withLock {
            val record = state()
            retire(record)
            recover(record)
        }
    }

    internal suspend fun token(identity: Identity, rejected: String? = null): String = withContext(Dispatchers.IO) {
        lock.withLock {
            currentCoroutineContext().ensureActive()
            check(identity == signedIn.value)
            val record = state()
            val old = record.getJSONObject("credentials")
            check(old.validateCredentials(identity.device) == identity)
            val token = old.getString("accessToken")
            if (!record.has("rotation") && rejected != token && old.getLong("accessTokenExpiresAtMilliseconds") > now())
                return@withLock token
            if (!record.has("rotation")) vault.save(record.put("rotation", UUID.randomUUID().wire()))
            val body = JSONObject().put("userID", identity.user.wire()).put("deviceID", identity.device.wire())
                .put("refreshCredential", old.getString("refreshCredential"))
                .put("revocationCredential", old.getString("revocationCredential"))
                .put("operationID", record.getString("rotation"))
            val next = try {
                http.post("$DEVICE/refresh", body)
            } catch (e: AccountFailure) {
                if (e.status == 401 || e.status == 403) retire(record, rejected = true)
                throw e
            }
            require(next.validateCredentials(identity.device) == identity &&
                next.getString("revocationCredential") == old.getString("revocationCredential") &&
                next.getLong("revocationCredentialExpiresAtMilliseconds") >= old.getLong("revocationCredentialExpiresAtMilliseconds"))
            record.remove("rotation")
            vault.save(record.put("credentials", next))
            next.getString("accessToken")
        }
    }

    /** Each invocation of onConnected must reinstall subscriptions and resume durable sync. */
    suspend fun maintainRealtime(onConnected: suspend (RealtimeSession) -> Unit) {
        val generation = lock.withLock { checkNotNull(signedIn.value); epoch }
        ReconnectLoop().run {
            connect(generation) { session ->
                coroutineScope {
                    launch {
                        while (isActive) {
                            delay(30000)
                            session.heartbeat()
                        }
                    }
                    onConnected(session)
                    awaitCancellation()
                }
            }
        }
    }

    suspend fun <T> withRealtime(block: suspend (RealtimeSession) -> T): T = connect(null, block)

    private suspend fun <T> connect(expectedEpoch: Any?, block: suspend (RealtimeSession) -> T): T = coroutineScope {
        val job = currentCoroutineContext().job
        val (id, generation) = lock.withLock {
            if (expectedEpoch != null && epoch !== expectedEpoch) throw CancellationException("Account changed")
            val current = checkNotNull(signedIn.value)
            check(active == null)
            active = job
            current to epoch
        }
        try {
            // Only a maintained connection owns automatic refresh retries. Do not retry
            // arbitrary account requests made by the caller inside an established session.
            suspend fun sessionToken(rejected: String? = null): String = try {
                token(id, rejected)
            } catch (failure: AccountFailure) {
                if (expectedEpoch == null || failure.status !in setOf(408, 429, 500, 502, 503, 504)) throw failure
                throw ConnectionPrerequisiteUnavailable(failure.retryAfterSeconds, failure)
            }
            val first = sessionToken()
            var authenticated = false
            try {
                realtime.withSession(id.user, id.device, first, authorDeltas = expectedEpoch != null) {
                    authenticated = true
                    block(it)
                }
            } catch (error: ServerFailure) {
                if (authenticated || error.code != "UNAUTHENTICATED" || error.retryable) throw error
                realtime.withSession(id.user, id.device, sessionToken(first), authorDeltas = expectedEpoch != null, block = block)
            }
        } finally {
            withContext(NonCancellable) { lock.withLock { if (epoch === generation && active === job) active = null } }
        }
    }
}
