package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

data class ActivityHint(val room: UUID? = null, val onlineUntil: Long = 0, val typingUntil: Long = 0, val typingSubscribed: Boolean = false)

/** Foreground ownership and privacy controls are independent of the persisted timeline. */
class RoomActivity internal constructor(private val id: Identity) {
    // Some deployments have no lease controller. Authentication already starts suppressed.
    @Volatile private var publicationRetryAt = 0L
    private val foreground = MutableStateFlow(false)
    private val policy = MutableStateFlow<PrivacySetting.LiveActivity?>(null)

    internal fun privacy(value: PrivacySetting.LiveActivity?) {
        policy.value = value
        if (value?.typing != true) typing.value = null
    }

    private val typing = MutableStateFlow<Pair<UUID, Long>?>(null)
    private val hint = MutableStateFlow(ActivityHint())
    val state = hint.asStateFlow()

    fun foreground(active: Boolean) {
        foreground.value = active
        if (!active) typing.value = null
    }

    fun input(room: UUID, active: Boolean) {
        typing.value = if (active && foreground.value && policy.value?.typing == true) room to (System.currentTimeMillis() + 3000) else null
    }

    internal fun receive(frame: Envelope) {
        when (frame.bodyCase) {
            BodyCase.PRESENCE_CHANGED -> with(frame.presenceChanged) {
                val room = roomId.wireUuid()
                valid(targetUserId.wireUuid() != id.user && expiresAtMs >= 0)
                hint.update { if (it.room == room) it.copy(onlineUntil = if (isOnline) expiresAtMs else 0) else it }
            }
            BodyCase.TYPING_STATE_CHANGED -> with(frame.typingStateChanged) {
                val room = roomId.wireUuid()
                val other = userId.wireUuid() != id.user
                hint.update { if (other && it.room == room) it.copy(typingUntil = if (isTyping) expiresAtMs else 0) else it }
            }
            else -> Unit
        }
    }

    internal suspend fun run(session: RealtimeSession, inbox: StateFlow<Inbox>) = coroutineScope {
        suspend fun ack(body: Envelope.Builder): Boolean = try {
            session.request(body.build(), BodyCase.ACKNOWLEDGED)
            true
        } catch (_: ServerFailure) {
            false
        }
        // A privacy change can revoke permission before the sender's stop frame arrives.
        // Expire the original hint even when no more frames reach this subscription.
        launch {
            hint.collectLatest { observed ->
                val next = listOf(observed.typingUntil, observed.onlineUntil).filter { it > 0 }.minOrNull()
                    ?: return@collectLatest
                delay((next - System.currentTimeMillis()).coerceAtLeast(0))
                val now = System.currentTimeMillis()
                hint.compareAndSet(observed, observed.copy(
                    typingUntil = if (observed.typingUntil <= now) 0 else observed.typingUntil,
                    onlineUntil = if (observed.onlineUntil <= now) 0 else observed.onlineUntil))
            }
        }
        launch {
            var published = false
            val allowed = combine(foreground, policy) { resumed, preferences -> resumed && preferences?.online == true }
            allowed.distinctUntilChanged().collect { active ->
                if (active == published || (active && android.os.SystemClock.elapsedRealtime() < publicationRetryAt)) return@collect
                val mode = if (active) 2 else 1
                val command = PresencePublicationControl.newBuilder().setModeValue(mode)
                try {
                    val response = session.request(Envelope.newBuilder().setPresencePublicationControl(command).build(),
                        BodyCase.PRESENCE_PUBLICATION_CONTROLLED)
                    valid(response.presencePublicationControlled.modeValue == mode)
                    published = active
                } catch (failure: ServerFailure) {
                    publicationRetryAt = android.os.SystemClock.elapsedRealtime() + 60_000
                    if (!active && published) throw failure
                }
            }
        }
        val visible = combine(foreground, inbox) { resumed, view ->
            view.activeRoom?.takeIf { room -> resumed && view.online && view.rooms.any {
                it.entry.room == room && it.entry.kind == ConversationKind.DIRECT
            } }
        }.distinctUntilChanged()
        launch {
            var sent: UUID? = null
            var expiry: Job? = null
            combine(visible, typing, policy) { room, value, preferences ->
                value?.takeIf { it.first == room && preferences?.typing == true && it.second > System.currentTimeMillis() }
            }.distinctUntilChanged().collect { value ->
                expiry?.cancel()
                val target = value?.first
                if (sent != target) {
                    sent?.let { ack(Envelope.newBuilder().setSetTypingState(SetTypingState.newBuilder().setRoomId(it.wireBytes()).setIsTyping(false))) }
                    sent = target
                    if (target != null) ack(Envelope.newBuilder().setSetTypingState(SetTypingState.newBuilder().setRoomId(target.wireBytes()).setIsTyping(true)))
                }
                if (value != null) expiry = launch {
                    delay((value.second - System.currentTimeMillis()).coerceAtLeast(0))
                    typing.compareAndSet(value, null)
                }
            }
        }
        try {
            var prior: UUID? = null
            visible.collect { room ->
                hint.value = ActivityHint(room)
                prior?.let {
                    ack(Envelope.newBuilder().setUnsubscribeTyping(UnsubscribeTyping.newBuilder().setRoomId(it.wireBytes())))
                    ack(Envelope.newBuilder().setUnsubscribePresence(UnsubscribePresence.newBuilder().setRoomId(it.wireBytes())))
                }
                prior = room
                if (room != null) {
                    val subscribed = ack(Envelope.newBuilder().setSubscribeTyping(SubscribeTyping.newBuilder().setRoomId(room.wireBytes())))
                    hint.update { it.copy(typingSubscribed = subscribed) }
                    val request = Envelope.newBuilder().setSubscribePresence(SubscribePresence.newBuilder().setRoomId(room.wireBytes()))
                    try {
                        val reply = session.request(request.build(), BodyCase.PRESENCE_SUBSCRIBED).presenceSubscribed
                        valid(reply.roomId.wireUuid() == room && reply.targetUserId.wireUuid() != id.user && reply.expiresAtMs >= 0)
                        hint.update { it.copy(onlineUntil = if (reply.isOnline) reply.expiresAtMs else 0) }
                    } catch (_: ServerFailure) { /* Hidden or unavailable. */ }
                }
            }
        } finally {
            hint.value = ActivityHint()
            typing.value = null
        }
    }
}
