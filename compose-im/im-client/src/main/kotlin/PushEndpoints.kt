package com.composeim.client

import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject

enum class PushEnvironment { DEVELOPMENT, PRODUCTION }

/** Provider values must be provisioned by the build and allowed by the server. */
class PushRegistration(val provider: String, val environment: PushEnvironment, internal val token: String) {
    init {
        require(provider.matches(Regex("[a-z][a-z0-9_]{0,63}")) && provider !in setOf("apns", "apns_voip"))
        require(token.isNotEmpty() && token.encodeToByteArray(throwOnInvalidSequence = true).size <= 4096)
        require(token.codePoints().noneMatch {
            Character.isWhitespace(it) || Character.isSpaceChar(it) || Character.isISOControl(it) ||
                Character.getType(it) == Character.FORMAT.toInt()
        })
    }

    override fun toString() = "PushRegistration(provider=$provider, environment=$environment)"
    override fun equals(other: Any?) = other is PushRegistration && provider == other.provider &&
        environment == other.environment && token == other.token
    override fun hashCode() = 31 * (31 * provider.hashCode() + environment.hashCode()) + token.hashCode()
}

/** Cold account-scoped flow. Emit the current token, then replacements. Null explicitly withdraws it.
 * A temporary provider outage must throw IOException, not withdraw the current registration. */
fun interface RemotePushChannel {
    fun registrations(owner: Identity): Flow<PushRegistration?>
}

enum class PushStatus { UNCONFIGURED, OFF, REGISTERING, REGISTERED, WAITING, UNAVAILABLE }

/** Single writer per authenticated installation. Never persists a provider token.
 * A lost claim response reuses both fields across process death. Once granted,
 * consume the claim on disk before publishing anything in its epoch. */
class PushEndpoints internal constructor(
    private val owner: Identity, directory: File,
    private val request: suspend (String, String, JSONObject?) -> JSONObject
) {
    private val claim = AtomicFile(File(directory, "push-session-${owner.user}-${owner.device}"))
    private val lock = Mutex()
    private var epoch = 0L
    private var revision = 0L
    private var previous: PushRegistration? = null
    private var superseded = false

    private fun JSONObject.epoch(): Long {
        val raw = get("epoch")
        if (raw !is Int && raw !is Long) throw IOException("Invalid push epoch")
        return (raw as Number).toLong().also { if (it < 0) throw IOException("Negative push epoch") }
    }

    private suspend fun acquire(): Long {
        val endpoint = "/api/push-endpoint/session"
        val pending = try {
            JSONObject(claim.readFully().decodeToString())
        } catch (_: FileNotFoundException) {
            val current = request("GET", endpoint, null).epoch()
            check(current < Long.MAX_VALUE)
            val body = JSONObject().put("requestID", UUID.randomUUID().toString()).put("expectedEpoch", current)
            val output = claim.startWrite()
            try {
                output.write(body.toString().encodeToByteArray())
                claim.finishWrite(output)
            } catch (failure: Throwable) {
                claim.failWrite(output)
                throw failure
            }
            body
        }
        val expected = pending.getLong("expectedEpoch")
        check(expected in 0 until Long.MAX_VALUE)
        val granted = request("POST", endpoint, pending).epoch()
        if (granted != expected + 1) throw IOException("Unexpected push epoch")
        claim.delete()
        check(!claim.baseFile.exists())
        return granted
    }

    suspend fun publish(registration: PushRegistration?) = withContext(Dispatchers.IO) {
        lock.withLock {
            check(!superseded)
            try {
                if (epoch == 0L || revision == Long.MAX_VALUE) {
                    epoch = acquire()
                    revision = 0
                }
                if (revision == 0L || previous != registration) {
                    revision++
                    previous = registration
                }
                val body = JSONObject().put("epoch", epoch).put("revision", revision)
                    .put("enabled", registration != null)
                if (registration != null) {
                    body.put("provider", registration.provider)
                        .put("environment", registration.environment.name.lowercase())
                        .put("token", registration.token)
                }
                currentCoroutineContext().ensureActive()
                request("PUT", "/api/push-endpoint/intent", body)
                Unit
            } catch (failure: AccountFailure) {
                if (failure.status == 409) {
                    superseded = true
                    claim.delete()
                }
                throw failure
            }
        }
    }

    /** The caller owns cancellation on account/device change. Only the newest desire retries. */
    fun reconcile(channel: RemotePushChannel, enabled: Flow<Boolean>): Flow<PushStatus> = channelFlow {
        enabled.distinctUntilChanged().collectLatest { allowed ->
            send(PushStatus.REGISTERING)
            val source = if (allowed) flow<PushRegistration?> { emitAll(channel.registrations(owner)) } else flowOf(null)
            try {
                source.distinctUntilChanged().retryWhen { failure, attempt ->
                    if (failure !is IOException) return@retryWhen false
                    send(PushStatus.WAITING)
                    delay(backoff(attempt))
                    true
                }.collectLatest { registration ->
                    var attempt = 0L
                    send(PushStatus.REGISTERING)
                    while (true) {
                        val wait = try {
                            publish(registration)
                            send(when {
                                !allowed -> PushStatus.OFF
                                registration == null -> PushStatus.UNAVAILABLE
                                else -> PushStatus.REGISTERED
                            })
                            break
                        } catch (failure: AccountFailure) {
                            if (failure.status !in 500..599 && failure.status !in setOf(408, 429)) {
                                send(PushStatus.UNAVAILABLE)
                                break
                            }
                            maxOf(backoff(attempt), (failure.retryAfterSeconds ?: 0L).coerceAtMost(Long.MAX_VALUE / 1000) * 1000)
                        } catch (_: IOException) { backoff(attempt) }
                        attempt++
                        send(PushStatus.WAITING)
                        delay(wait)
                    }
                }
            } catch (failure: CancellationException) {
                throw failure
            } catch (_: Exception) {
                send(PushStatus.UNAVAILABLE)
            }
        }
    }.distinctUntilChanged()

    private fun backoff(attempt: Long) = minOf(60_000L, 1_000L shl attempt.coerceAtMost(6).toInt())
}
