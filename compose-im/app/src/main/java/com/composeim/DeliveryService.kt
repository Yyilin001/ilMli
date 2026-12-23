package com.composeim

import android.app.Application
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.os.PersistableBundle
import com.composeim.client.*
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import java.security.MessageDigest

/** The Activity and a cold job must never rotate the same credentials or open competing sessions. */
internal object DeliveryJobs {
    const val ID = 7031
    const val CACHE_ID = 7032
    private val lease = Mutex()
    private var worker: Job? = null
    private var foreground: (suspend (String) -> Boolean)? = null

    fun scope(id: Identity): String {
        val input = listOf(BuildConfig.ACCOUNT_BASE, BuildConfig.GATEWAY_HOST, BuildConfig.GATEWAY_PORT,
            id.user, id.device).joinToString("|")
        return android.util.Base64.encodeToString(MessageDigest.getInstance("SHA-256").digest(input.toByteArray()),
            android.util.Base64.NO_WRAP)
    }

    suspend fun attach(lifetime: Job, refresh: suspend (String) -> Boolean) {
        worker?.cancel()
        lease.lock()
        foreground = refresh
        lifetime.invokeOnCompletion {
            foreground = null
            lease.unlock()
        }
    }

    fun schedule(app: Application, id: Identity, cache: Boolean = false): Boolean {
        val scheduler = app.getSystemService(JobScheduler::class.java)
        val key = scope(id)
        val jobId = if (cache) CACHE_ID else ID
        val service = if (cache) CacheDownloadService::class.java else DeliveryService::class.java
        return try {
            if (scheduler.getPendingJob(jobId)?.extras?.getString("scope") == key && worker == null) return true
            val request = JobInfo.Builder(jobId, ComponentName(app, service))
                .setPersisted(true)
                .setRequiredNetworkType(if (cache) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY)
                .setMinimumLatency(15000)
                .setBackoffCriteria(30000, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .setExtras(PersistableBundle().apply { putString("scope", key) })
                .build()
            scheduler.schedule(request) == JobScheduler.RESULT_SUCCESS
        } catch (_: IllegalStateException) {
            false
        }
    }

    fun clearCache(app: Application) = app.getSystemService(JobScheduler::class.java).cancel(CACHE_ID)

    fun clear(app: Application) {
        clearCache(app)
        app.getSystemService(JobScheduler::class.java).cancel(ID)
    }

    // A cold cache job shares the credential lease with delivery but has a stricter network
    // constraint. Never make a pending user send wait for an unmetered connection.
    suspend fun fillCache(app: Application, key: String): Boolean {
        if (!lease.tryLock()) return true
        worker = currentCoroutineContext().job
        try {
            val account = configuredClient(app) ?: return false
            val id = account.restore() ?: return false
            if (scope(id) != key) return false
            val network = DownloadNetwork(app, id)
            val policy = network.read()
            if (policy.automatic.isEmpty()) return false
            val library = StickerShelf(app, id, account.stickers(id))
            return network.batch(RoomHistory(app, id), account.resources(id), library, policy)
        } finally {
            worker = null
            lease.unlock()
        }
    }

    suspend fun deliver(app: Application, key: String): Boolean {
        if (!lease.tryLock()) {
            return foreground?.invoke(key) ?: true
        }
        worker = currentCoroutineContext().job
        try {
            val account = configuredClient(app) ?: return false
            val id = account.restore() ?: return false
            if (scope(id) != key) return false
            AttachmentDraft.cleanInterruptedImports(app, id)
            val outbox = MessageOutbox(app, id)
            suspend fun flush(): Boolean {
                val pending = outbox.pending()
                if (pending.isEmpty()) return false
                return account.withRealtime { session ->
                    for (item in pending) {
                        val result = outbox.deliver(session, item)
                        if (result is Delivery.Deferred) {
                            delay(result.retryAfterMillis ?: 0L)
                            return@withRealtime true
                        }
                    }
                    false
                }
            }
            if (flush()) return true
            val forwards = account.forwarding(id)
            val plans = forwards.pending().toMutableList()
            suspend fun advanceForwards(): Long {
                var wait = 500L
                val iterator = plans.iterator()
                while (iterator.hasNext()) {
                    val progress = forwards.advance(iterator.next())
                    if (progress.complete) iterator.remove()
                    else wait = maxOf(wait, progress.retryAfterMillis ?: 0L)
                }
                return wait
            }
            var wait = advanceForwards()
            val feed = MessagingClient(app, account, id)
            var copyPending = false
            for (job in feed.attachmentCopies.pending()) {
                try {
                    when (feed.attachmentCopies.advance(job.id)) {
                        CopyResult.QUEUED -> if (flush()) return true
                        CopyResult.WAITING -> copyPending = true
                        CopyResult.PAUSED, CopyResult.CANCELLED, CopyResult.FAILED -> Unit
                    }
                } catch (error: AccountFailure) {
                    if (error.status !in setOf(400, 403, 404, 409)) throw error
                }
            }
            for (room in AttachmentDraft.resumable(app, id)) {
                val draft = AttachmentDraft(app, id, room)
                val upload = draft.scheduled() ?: continue
                try {
                    feed.sendAttachment(upload, draft.input, draft.mentions()) { _, _ -> }
                    draft.clear()
                } catch (error: Exception) {
                    if (!error.stopsUpload()) throw error
                    draft.pause()
                    continue
                }
                if (flush()) return true
            }
            val downloads = DownloadQueue(app, id)
            for (save in downloads.pending()) {
                try {
                    downloads.copy(account, save, true) { _, _ -> }
                } catch (failure: Exception) {
                    if (!failure.isFinalSaveFailure()) throw failure
                }
            }
            while (plans.isNotEmpty()) {
                delay(wait)
                wait = maxOf((wait * 2).coerceAtMost(10000L), advanceForwards())
            }
            return copyPending
        } finally {
            worker = null
            lease.unlock()
        }
    }
}

class CacheDownloadService : DeliveryService()

open class DeliveryService : JobService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var active: JobParameters? = null
    private var running: Job? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val key = params.extras.getString("scope") ?: return false
        active = params
        running = scope.launch {
            var retry = true
            try {
                retry = withTimeout(120000) {
                    if (params.jobId == DeliveryJobs.CACHE_ID) DeliveryJobs.fillCache(application, key)
                    else DeliveryJobs.deliver(application, key)
                }
            } catch (_: CancellationException) {
                // A foreground takeover or system stop leaves the original operation intact.
            } catch (_: Exception) {
                // Retain the durable records and use JobScheduler's exponential backoff.
            } finally {
                if (active === params) {
                    active = null
                    jobFinished(params, retry)
                }
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (active?.jobId == params.jobId) {
            active = null
            running?.cancel()
        }
        return true
    }

    override fun onDestroy() {
        active = null
        scope.cancel()
        super.onDestroy()
    }
}
