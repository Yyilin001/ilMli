package com.composeim

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.composeim.client.AccountFailure
import com.composeim.client.ProfileResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.flow.produceIn
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import java.util.UUID

/** Room presentations stay on the current screen and expire against elapsed realtime. */
@Composable
internal fun memberNames(
    room: UUID, model: NativeModel, state: ClientState, scroll: LazyListState, targets: Map<String, UUID>, membership: Long
): Map<UUID, ProfileResult.Visible> {
    return observedMemberNames(room, model, state, membership) {
        scroll.layoutInfo.visibleItemsInfo.mapNotNull { targets[it.key as? String] }.distinct().take(100)
    }
}

@Composable
internal fun observedMemberNames(
    room: UUID, model: NativeModel, state: ClientState, membership: Long, users: () -> List<UUID>
): Map<UUID, ProfileResult.Visible> {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val current by rememberUpdatedState(users)
    val access = state.groupAccess(room) ?: return emptyMap()
    if (state.id == null) return emptyMap()
    val hints = model.profileHints ?: return emptyMap()
    return key(room, maxOf(membership, access.membership), access.policyRevision, model, state.id, hints) {
        produceState<Map<UUID, ProfileResult.Visible>>(emptyMap(), lifecycle) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                // A pending HTTPS lookup for another member must not extend a displayed lease.
                launch {
                    snapshotFlow { value }.collectLatest { displayed ->
                        val remaining = displayed.values.minOfOrNull { it.remainingMillis } ?: return@collectLatest
                        delay(remaining)
                        value = value.filterValues { it.profile != null }
                    }
                }
                try {
                    snapshotFlow { current() }.distinctUntilChanged().collectLatest { users ->
                        // Keep still-visible leases when one message enters or leaves the viewport.
                        val retained = value.filter { (user, display) -> user in users && display.profile != null }
                        value = retained
                        if (users.isEmpty()) return@collectLatest
                        delay(180)
                        coroutineScope {
                            val results = mutableMapOf<UUID, ProfileResult>().apply { putAll(retained) }
                            val updates = hints.members(room, users) { results[it] }.produceIn(this)
                            var pending = users.filter { retained[it]?.profile == null }
                            var failCount = 0
                            while (true) {
                                var retryAfterMs: Long? = null
                                if (pending.isNotEmpty()) {
                                    for (user in pending) results.remove(user)
                                    value = results.visibleNames()
                                    try {
                                        val fetched = model.memberNames(room, pending)
                                        results.putAll(fetched)
                                        val unresolved = pending.any { results[it] == null || results[it] == ProfileResult.Retry }
                                        if (unresolved) {
                                            failCount++
                                            retryAfterMs = (1500L * (1 shl minOf(failCount - 1, 3))).coerceAtMost(10000L)
                                        } else {
                                            failCount = 0
                                        }
                                    } catch (cancelled: CancellationException) {
                                        throw cancelled
                                    } catch (failure: AccountFailure) {
                                        failCount++
                                        retryAfterMs = if (failure.status == 429) {
                                            ((failure.retryAfterSeconds ?: 2).coerceIn(1, 30) * 1000L) + 200L
                                        } else {
                                            (1500L * (1 shl minOf(failCount - 1, 3))).coerceAtMost(15000L)
                                        }
                                    } catch (_: Exception) {
                                        // Failed lookups cannot extend a previous authorization.
                                        failCount++
                                        retryAfterMs = (1500L * (1 shl minOf(failCount - 1, 3))).coerceAtMost(15000L)
                                    }
                                }
                                value = results.visibleNames()
                                val lifetime = retryAfterMs ?: users.minOf { user ->
                                    (results[user] as? ProfileResult.Visible)?.remainingMillis ?: 15000L
                                }
                                val changed = withTimeoutOrNull(lifetime) { updates.receive() }
                                pending = if (changed == null) users.filter {
                                    (results[it] as? ProfileResult.Visible)?.profile == null
                                } else buildSet {
                                    addAll(changed)
                                    while (true) addAll(updates.tryReceive().getOrNull() ?: break)
                                }.toList()
                                if (changed == null && lifetime < 500) delay(500)
                            }
                        }
                    }
                } finally {
                    value = emptyMap()
                }
            }
        }.value
    }
}

private fun Map<UUID, ProfileResult>.visibleNames() = mapNotNull { (user, result) ->
    (result as? ProfileResult.Visible)?.takeIf { it.profile != null }?.let { user to it }
}.toMap()
