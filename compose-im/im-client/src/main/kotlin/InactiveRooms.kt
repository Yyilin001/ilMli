package com.composeim.client

import android.os.SystemClock
import com.composeim.network.ServerFailure
import com.composeim.protocol.InvalidFrame
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.channels.ReceiveChannel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.withTimeoutOrNull

// A personal head prioritizes recovery but grants no access. Only the current connection's
// directory and Ready state permit pulls. Never subscribe or mark a background room read.
internal suspend fun recoverInactiveRooms(
    updates: ReceiveChannel<List<Conversation>>,
    selected: StateFlow<UUID?>,
    cursors: suspend () -> Map<UUID, Long>,
    heads: suspend () -> Map<UUID, Long>,
    pullPage: suspend (UUID) -> Long,
) {
    val pending = linkedMapOf<UUID, Long>()
    val progress = mutableMapOf<UUID, Long>()
    var snapshot = updates.receiveCatching().getOrNull() ?: return
    val retryAt = mutableMapOf<UUID, Long>()
    var backoff = 1_000L
    reconcile@ while (true) {
        val ready = snapshot.mapNotNull { row ->
            val state = row.status as? ConversationStatus.Ready ?: return@mapNotNull null
            if (row.entry.room == selected.value || row.details.groupRevoked || state.head == 0L) null
            else row.entry.room to state.head
        }.toMap()
        var retry = 0L
        try {
            pending.keys.retainAll(ready.keys)
            // A transient directory Retry must not erase the server's per-room delay.
            val now = SystemClock.elapsedRealtime()
            retryAt.entries.removeAll { it.value <= now }
            if (ready.isNotEmpty()) {
                progress.clear()
                progress.putAll(cursors())
                val priority = heads()
                for ((room, target) in ready.entries.sortedByDescending { (room, _) ->
                    (priority[room] ?: 0L) > (progress[room] ?: 0L)
                }) {
                    if ((progress[room] ?: 0L) < target) pending[room] = target else pending.remove(room)
                }
            }
            while (pending.isNotEmpty()) {
                val room = pending.keys.first()
                val target = pending.remove(room) ?: continue
                if (room == selected.value) continue
                val remaining = (retryAt[room] ?: 0L) - SystemClock.elapsedRealtime()
                if (remaining > 0) {
                    retry = if (retry == 0L) remaining else minOf(retry, remaining)
                    continue
                }
                retryAt.remove(room)
                var wait = 0L
                try {
                    val through = pullPage(room)
                    val prior = progress.put(room, through) ?: 0L
                    // Release the room gate between pages and rotate large rooms to the back.
                    if (through < target) {
                        if (through > prior) pending[room] = target else wait = backoff
                    }
                } catch (failure: ServerFailure) {
                    if (failure.retryable) wait = maxOf(backoff, failure.retryAfterSeconds * 1_000L)
                } catch (_: InvalidFrame) {
                    // Revoked or invalid pages cannot advance history. Wait for a fresh directory.
                } catch (_: java.io.IOException) {
                    wait = backoff
                }
                if (wait > 0L) {
                    retryAt[room] = SystemClock.elapsedRealtime() + wait
                    retry = if (retry == 0L) wait else minOf(retry, wait)
                }
                delay(50)
                val newer = updates.tryReceive()
                if (newer.isClosed) return
                if (newer.isSuccess) {
                    snapshot = newer.getOrThrow()
                    continue@reconcile
                }
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            currentCoroutineContext().ensureActive()
            pending.clear()
            retry = backoff
            android.util.Log.w("RoomRecovery", "History recovery deferred (${failure.javaClass.simpleName})")
        }
        if (retry == 0L) {
            backoff = 1_000L
            snapshot = updates.receiveCatching().getOrNull() ?: return
        } else {
            backoff = minOf(60_000L, backoff * 2)
            val newer = withTimeoutOrNull(retry) { updates.receiveCatching() }
            if (newer != null) snapshot = newer.getOrNull() ?: return
        }
    }
}
