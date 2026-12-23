package com.composeim

import android.graphics.Bitmap
import androidx.compose.runtime.*
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.composeim.client.*
import com.composeim.media.ImImageRequest
import com.composeim.media.rememberImBitmap
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit

/** One queue per signed-in device. Combine visible rows and duplicate search hits from the same frame. */
internal class DirectProfiles(private val scope: CoroutineScope, private val profiles: Profiles, val hints: ProfileHints) {
    private data class Request(val user: UUID, val room: UUID, val reply: CompletableDeferred<ProfileResult>)
    private val requests = Channel<Request>(Profiles.BATCH_SIZE)
    // Keep only room IDs, never names or leases. Search renews access in the direct scope.
    private val recent = linkedSetOf<UUID>()
    fun recentRooms(): Set<UUID> = recent.toSet()

    val downloads = Semaphore(4)

    init {
        scope.launch {
            for (first in requests) {
                delay(24)
                val batch = mutableListOf(first)
                while (batch.size < Profiles.DIRECT_BATCH_SIZE) batch.add(requests.tryReceive().getOrNull() ?: break)
                val active = batch.filter { it.reply.isActive }
                if (active.isEmpty()) continue
                val rooms = active.associate { it.user to it.room }
                val results = try {
                    profiles.directConversations(rooms)
                } catch (error: Exception) {
                    currentCoroutineContext().ensureActive()
                    emptyMap()
                }
                for (request in active) {
                    val result = results[request.user]?.takeIf { rooms[request.user] == request.room }
                    request.reply.complete(result ?: ProfileResult.Retry)
                }
            }
        }.invokeOnCompletion { requests.cancel() }
    }

    suspend fun lookup(user: UUID, room: UUID): ProfileResult {
        recent.remove(room)
        recent.add(room)
        if (recent.size > 128) recent.remove(recent.first())
        val response = CompletableDeferred<ProfileResult>(scope.coroutineContext.job)
        try {
            requests.send(Request(user, room, response))
            return response.await()
        } finally { response.cancel() }
    }
}

@Composable
internal fun Conversation.directProfile(state: ClientState, model: NativeModel): ProfileResult? {
    val target = details.target ?: return null
    if (entry.kind != ConversationKind.DIRECT || !state.online || status !is ConversationStatus.Ready) return null
    val directory = model.directProfiles ?: return null
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    return key(directory, target, entry, details.profileRevision, details.aliasRevision, details.invalidatedThrough) {
        produceState<ProfileResult?>(null, lifecycle) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                directory.hints.changes(target) { value }.collectLatest {
                    try {
                        while (isActive) {
                            val result = directory.lookup(target, entry.room)
                            val revision = (result as? ProfileResult.Visible)?.profile?.revision ?: 0
                            if (result is ProfileResult.Visible && revision >= details.profileRevision && revision > details.invalidatedThrough) {
                                value = result
                                delay(result.remainingMillis)
                                value = null
                                delay(250)
                            } else if (result == ProfileResult.Retry) {
                                delay(2000)
                            } else {
                                if (result == ProfileResult.Unavailable) value = result
                                delay(10000)
                            }
                        }
                    } finally { value = null }
                }
            }
        }.value
    }
}

@Composable
internal fun Conversation.displayTitle(state: ClientState, model: NativeModel): String =
    title(directProfile(state, model))

@Composable
internal fun profileAvatar(display: ProfileResult?, model: NativeModel): Bitmap? {
    if (model.directProfiles == null) return null
    val visible = display as? ProfileResult.Visible ?: return null
    val profile = visible.profile ?: return null
    val mediaId = profile.avatar ?: return null
    val accountId = model.ui.value.id?.user ?: return null
    val request = remember(accountId, profile.user, mediaId, profile.revision, visible) {
        ImImageRequest.UserAvatar(
            accountId = accountId,
            userId = profile.user,
            mediaId = mediaId,
            revision = profile.revision,
            display = visible,
        )
    }
    return rememberImBitmap(model, request, retryKey = visible)
}
