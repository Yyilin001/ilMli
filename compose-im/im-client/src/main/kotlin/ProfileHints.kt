package com.composeim.client

import android.os.SystemClock
import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

/** Only the scoped HTTPS lookup grants display access. Delta versions only trigger refreshes. */
class ProfileHints internal constructor(private val viewer: Identity) {
    private sealed interface Key {
        val user: UUID
        data class Direct(override val user: UUID) : Key
        data class Contact(override val user: UUID) : Key
        data class Member(override val user: UUID, val room: UUID) : Key

        fun wire(): ProfilePresentationKey {
            val builder = ProfilePresentationKey.newBuilder().setUserId(user.wireBytes())
            when (this) {
                is Direct -> builder.directConversation = true
                is Contact -> builder.relationship = true
                is Member -> builder.roomId = room.wireBytes()
            }
            return builder.build()
        }
    }

    private val observers = MutableStateFlow<Map<Key, Int>>(emptyMap())
    private val interested = observers.map { it.keys.take(128).toSet() }.distinctUntilChanged()
    private data class Hint(val key: Key, val revision: Long, val visibility: Long, val alias: Long, val member: Long) {
        fun matches(result: ProfileResult?): Boolean {
            if (revision == 0L) return result == ProfileResult.Unavailable
            if (result !is ProfileResult.Visible) return false
            val profile = result.profile ?: return false
            return profile.revision == revision && profile.visibilityRevision == visibility &&
                result.aliasRevision == alias && result.memberRevision == member
        }
    }
    private val signals = MutableSharedFlow<List<Hint>>(extraBufferCapacity = 256)
    private class View(val stream: UUID, val started: Long = SystemClock.elapsedRealtime()) {
        val id = UUID.randomUUID()
        var lastSequence = 0L
    }
    @Volatile private var active: View? = null

    fun changes(user: UUID, current: () -> ProfileResult?): Flow<Unit> =
        watch(setOf(Key.Direct(user))) { current() }.map { Unit }.onStart { emit(Unit) }

    fun contacts(users: Collection<UUID>, current: (UUID) -> ProfileResult?): Flow<Set<UUID>> =
        watch(users.mapTo(linkedSetOf()) { Key.Contact(it) }, current)

    fun members(room: UUID, users: Collection<UUID>, current: (UUID) -> ProfileResult?): Flow<Set<UUID>> =
        watch(users.mapTo(linkedSetOf()) { Key.Member(it, room) }, current)

    private fun watch(keys: Set<Key>, current: (UUID) -> ProfileResult?): Flow<Set<UUID>> = flow {
        if (keys.isEmpty()) return@flow
        observers.update { counts ->
            counts.toMutableMap().apply { for (key in keys) this[key] = getOrDefault(key, 0) + 1 }
        }
        try {
            signals.collect { batch ->
                val changed = linkedSetOf<UUID>()
                for (hint in batch) {
                    if (hint.key in keys && !hint.matches(current(hint.key.user))) changed.add(hint.key.user)
                }
                if (changed.isNotEmpty()) emit(changed)
            }
        } finally {
            observers.update { counts ->
                counts.toMutableMap().apply {
                    for (key in keys) {
                        val count = getValue(key)
                        if (count == 1) remove(key) else this[key] = count - 1
                    }
                }
            }
        }
    }

    internal suspend fun run(session: RealtimeSession) {
        val stream = session.info.authorStream ?: return
        run(stream) { request, expected -> session.request(request, expected) }
    }

    internal suspend fun run(stream: UUID, exchange: suspend (Envelope, BodyCase) -> Envelope) {
        while (currentCoroutineContext().isActive) {
            interested.first { it.isNotEmpty() }
            delay(150)
            if (observers.value.isEmpty()) continue
            val view = View(stream)
            try {
                val start = AuthorPresentationStart.newBuilder().setStreamId(stream.wireBytes()).setViewId(view.id.wireBytes()).build()
                val started = exchange(Envelope.newBuilder().setAuthorPresentationStart(start).build(), BodyCase.AUTHOR_PRESENTATION_STARTED)
                valid(started.authorPresentationStarted == start)
                active = view
                var sequence = 0L
                while (true) {
                    val visible = observers.value.keys.take(128).toSet()
                    val remaining = 27000 - (SystemClock.elapsedRealtime() - view.started)
                    if (visible.isEmpty() || remaining <= 0) break
                    val keys = visible.map { it.wire() }
                    val interests = AuthorPresentationInterests.newBuilder().setStreamId(start.streamId).setViewId(start.viewId)
                        .setSequence(++sequence).addAllKeys(keys).build()
                    val accepted = exchange(Envelope.newBuilder().setAuthorPresentationInterests(interests).build(),
                        BodyCase.AUTHOR_PRESENTATION_INTERESTS_RECEIVED)
                    valid(accepted.authorPresentationInterestsReceived == interests)
                    val wait = 27000 - (SystemClock.elapsedRealtime() - view.started)
                    if (withTimeoutOrNull(wait) { interested.first { it != visible } } == null) break
                    delay(150)
                }
            } catch (failure: ServerFailure) {
                if (!failure.retryable) return
                delay(failure.retryAfterSeconds.coerceIn(1, 30) * 1000)
            } finally {
                val started = active === view
                active = null
                if (started && currentCoroutineContext().isActive) {
                    val end = AuthorPresentationEnd.newBuilder().setStreamId(stream.wireBytes()).setViewId(view.id.wireBytes())
                    val result = exchange(Envelope.newBuilder().setAuthorPresentationEnd(end).build(), BodyCase.AUTHOR_PRESENTATION_ENDED)
                    valid(result.authorPresentationEnded.streamId == end.streamId && result.authorPresentationEnded.viewId == end.viewId)
                }
            }
        }
    }

    internal fun receive(delta: AuthorPresentationDelta) {
        val view = active ?: return
        if (delta.streamId != view.stream.wireBytes() || delta.viewId != view.id.wireBytes() ||
            delta.actorUserId != viewer.user.wireBytes() || delta.deviceId != viewer.device.wireBytes() ||
            delta.sequence <= view.lastSequence || delta.serverViewAgeMs !in 0L..<30000L ||
            SystemClock.elapsedRealtime() - view.started >= 30000 || delta.resultsCount !in 1..16 ||
            delta.serializedSize > 32768) return
        view.lastSequence = delta.sequence
        val hints = mutableListOf<Hint>()
        for (result in delta.resultsList) {
            val key = when {
                result.hasPresentation() -> result.presentation.lease.key
                result.hasUnavailable() -> result.unavailable.key
                else -> continue
            }
            if (key.userId.size() != 16) continue
            val user = key.userId.wireUuid()
            val scoped = when {
                key.directConversation -> Key.Direct(user)
                key.relationship -> Key.Contact(user)
                key.roomId.size() == 16 -> Key.Member(user, key.roomId.wireUuid())
                else -> continue
            }
            if (scoped !in observers.value) continue
            val entry = result.presentation
            hints.add(Hint(scoped, entry.view.revision, entry.view.visibilityRevision,
                entry.contactAlias.revision, entry.groupMember.revision))
        }
        if (hints.isNotEmpty()) signals.tryEmit(hints)
    }
}
