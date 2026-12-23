package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.net.URI
import java.util.UUID
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

enum class CallPhase { INCOMING, RINGING, CONNECTED }
enum class CallEndReason { COMPLETED, CANCELLED, REJECTED, MISSED, BUSY, FAILED, ANSWERED_ELSEWHERE }
data class DirectCall(
    val id: UUID,
    val room: UUID,
    val peer: UUID,
    val video: Boolean,
    val phase: CallPhase,
    val deadline: Long,
    val upgradeRequested: Boolean = false,
    val outgoing: Boolean = (phase == CallPhase.RINGING),
    val connectedAtMillis: Long? = null,
    val mediaConnected: Boolean = false,
)
data class CallEndedEvent(
    val id: UUID,
    val outgoing: Boolean,
    val reason: CallEndReason,
    val connectedAtMillis: Long?,
)

fun normalizeRemoteCallEndReason(reason: CallEndReason, mediaConnected: Boolean): CallEndReason =
    if (reason == CallEndReason.FAILED && mediaConnected) CallEndReason.COMPLETED else reason

// No data-class rendering of access credentials.
class MediaTicket internal constructor(val call: UUID, grant: CallMediaGrant) {
    val endpoint = grant.signalingUrl
    val token = grant.accessToken
    val expires = grant.expiresAtMs
    init {
        val uri = URI(endpoint)
        valid(uri.scheme == "wss" && !uri.host.isNullOrBlank() && uri.userInfo == null && uri.fragment == null &&
            token.isNotBlank() && expires > System.currentTimeMillis())
    }
}

class DirectCalls internal constructor(private val owner: Identity, private val session: () -> RealtimeSession) {
    private val gate = Mutex()
    private val current = MutableStateFlow<DirectCall?>(null)
    val state = current.asStateFlow()
    private val credential = MutableStateFlow<MediaTicket?>(null)
    val ticket = credential.asStateFlow()
    private val endedEvents = MutableSharedFlow<CallEndedEvent>(extraBufferCapacity = 16)
    val ended = endedEvents.asSharedFlow()

    private fun clear(reason: CallEndReason? = null) {
        val prior = current.value
        credential.value = null
        current.value = null
        if (prior != null && reason != null) {
            endedEvents.tryEmit(CallEndedEvent(prior.id, prior.outgoing, reason, prior.connectedAtMillis))
        }
    }

    internal suspend fun reset() = gate.withLock { clear() }

    // A signaling reconnect is not a media disconnect. Reconcile before draining
    // this connection's queued pushes so a later hangup always wins.
    internal suspend fun reconcile(connection: RealtimeSession) = gate.withLock {
        val request = Envelope.newBuilder().setCallSyncActive(CallSyncActive.getDefaultInstance()).build()
        val response = connection.request(request, BodyCase.CALL_ACTIVE_STATE).callActiveState
        if (!response.hasActiveCall()) return@withLock clear(CallEndReason.COMPLETED)
        val snapshot = response.activeCall
        val id = snapshot.callId.wireUuid()
        val room = snapshot.roomId.wireUuid()
        val caller = snapshot.callerUserId.wireUuid()
        val participants = snapshot.participantsList
        valid(snapshot.topologyValue == 1 && participants.size == 2 && snapshot.ringDeadlineMs > 0)
        val mine = participants.singleOrNull { it.userId.wireUuid() == owner.user }
            ?: throw InvalidFrame("Invalid call participants")
        val other = participants.single { it.userId.wireUuid() != owner.user }.userId.wireUuid()
        valid(caller == owner.user || caller == other)
        val prior = current.value?.takeIf { it.id == id }
        valid(prior == null || (prior.room == room && prior.peer == other))
        val video = video(snapshot.currentKindValue)
        when (snapshot.stateValue) {
            1 -> {
                val outgoing = caller == owner.user
                if (snapshot.ringDeadlineMs <= System.currentTimeMillis() || (outgoing && prior == null))
                    return@withLock clear(CallEndReason.MISSED)
                credential.value = null
                current.value = DirectCall(id, room, other, video,
                    if (outgoing) CallPhase.RINGING else CallPhase.INCOMING, snapshot.ringDeadlineMs, outgoing = outgoing)
            }
            2, 3 -> {
                // Never start capture on a different device or from a stale cold-start snapshot.
                if (prior == null || !response.hasMediaGrant() || !mine.hasActiveDeviceId() ||
                    mine.activeDeviceId.wireUuid() != owner.device) return@withLock clear(CallEndReason.ANSWERED_ELSEWHERE)
                val ticket = MediaTicket(id, response.mediaGrant)
                current.value = prior.copy(
                    video = video,
                    phase = CallPhase.CONNECTED,
                    upgradeRequested = false,
                    connectedAtMillis = prior.connectedAtMillis ?: System.currentTimeMillis(),
                    mediaConnected = prior.mediaConnected || snapshot.stateValue == 3,
                )
                credential.value = ticket
            }
            4 -> clear(CallEndReason.COMPLETED)
            else -> valid(false)
        }
    }

    suspend fun syncActive() {
        val activeSession = try { session() } catch (_: Exception) { return }
        try { reconcile(activeSession) } catch (_: Exception) { }
    }

    private fun video(value: Int): Boolean {
        valid(value in 1..2)
        return value == 2
    }

    suspend fun dial(room: UUID, video: Boolean, operation: UUID = UUID.randomUUID()) = gate.withLock {
        check(current.value == null)
        val request = CallCreate.newBuilder().setClientCallId(operation.wireBytes()).setRoomId(room.wireBytes())
            .setKindValue(if (video) 2 else 1)
        val reply = session().request(Envelope.newBuilder().setCallCreate(request).build(), BodyCase.CALL_CREATED).callCreated
        valid(reply.roomId.wireUuid() == room && reply.topologyValue == 1 && reply.stateValue in 1..3 &&
            reply.peerUserId.wireUuid() != owner.user && reply.ringDeadlineMs > 0)
        val id = reply.callId.wireUuid()
        val grant = if (reply.hasMediaGrant()) MediaTicket(id, reply.mediaGrant) else null
        val phase = if (grant != null) CallPhase.CONNECTED else CallPhase.RINGING
        current.value = DirectCall(
            id = id,
            room = room,
            peer = reply.peerUserId.wireUuid(),
            video = video(reply.kindValue),
            phase = phase,
            deadline = reply.ringDeadlineMs,
            outgoing = true,
            connectedAtMillis = if (phase == CallPhase.CONNECTED) System.currentTimeMillis() else null,
        )
        credential.value = grant
    }

    private fun accepted(reply: CallAccepted) {
        val prior = current.value ?: return
        if (prior.id != reply.callId.wireUuid()) return
        valid(reply.roomId.wireUuid() == prior.room && reply.hasMediaGrant())
        val user = reply.acceptedByUserId.wireUuid()
        valid(user == owner.user || user == prior.peer)
        if (user == owner.user && reply.acceptedDeviceId.wireUuid() != owner.device)
            return clear(CallEndReason.ANSWERED_ELSEWHERE)
        val grant = MediaTicket(prior.id, reply.mediaGrant)
        current.value = prior.copy(
            phase = CallPhase.CONNECTED,
            video = video(reply.kindValue),
            connectedAtMillis = prior.connectedAtMillis ?: System.currentTimeMillis(),
        )
        credential.value = grant
    }

    suspend fun answer(id: UUID) = gate.withLock {
        check(current.value?.let { it.id == id && it.phase == CallPhase.INCOMING } == true)
        val request = CallAccept.newBuilder().setCallId(id.wireBytes())
        val result = session().request(Envelope.newBuilder().setCallAccept(request).build(), BodyCase.CALL_ACCEPTED, BodyCase.ACKNOWLEDGED)
        if (result.hasCallAccepted()) accepted(result.callAccepted) else clear(CallEndReason.ANSWERED_ELSEWHERE)
    }

    /** Clears local call state immediately (0ms UI dismiss, matching iOS) before sending end signaling. */
    suspend fun end(id: UUID, reasonOverride: CallEndReason? = null) {
        val request = gate.withLock {
            val call = current.value?.takeIf { it.id == id } ?: return
            val body = Envelope.newBuilder()
            val reason = reasonOverride ?: when (call.phase) {
                CallPhase.INCOMING -> CallEndReason.REJECTED
                CallPhase.RINGING -> CallEndReason.CANCELLED
                CallPhase.CONNECTED -> CallEndReason.COMPLETED
            }
            when (call.phase) {
                CallPhase.INCOMING -> body.setCallReject(CallReject.newBuilder().setCallId(id.wireBytes()))
                CallPhase.RINGING -> body.setCallCancel(CallCancel.newBuilder().setCallId(id.wireBytes()))
                CallPhase.CONNECTED -> body.setCallHangup(CallHangup.newBuilder().setCallId(id.wireBytes()))
            }
            clear(reason)
            body.build()
        }
        try {
            withTimeoutOrNull(6_000) {
                session().request(request, BodyCase.ACKNOWLEDGED)
            }
        } catch (_: Exception) {
            // Local call is already dismissed; ignore transport errors during teardown.
        }
    }

    suspend fun timeout(id: UUID) = end(id, reasonOverride = CallEndReason.MISSED)

    /** Clears local call state on server/peer teardown without sending a duplicate hangup RPC. */
    suspend fun finishRemotely(id: UUID, reason: CallEndReason = CallEndReason.COMPLETED) = gate.withLock {
        val prior = current.value?.takeIf { it.id == id } ?: return@withLock
        clear(normalizeRemoteCallEndReason(reason, prior.mediaConnected))
    }

    suspend fun markMediaConnected(id: UUID) = gate.withLock {
        val prior = current.value?.takeIf { it.id == id && it.phase == CallPhase.CONNECTED } ?: return@withLock
        if (!prior.mediaConnected || prior.connectedAtMillis == null) {
            current.value = prior.copy(
                connectedAtMillis = prior.connectedAtMillis ?: System.currentTimeMillis(),
                mediaConnected = true,
            )
        }
    }

    suspend fun renew(id: UUID) = gate.withLock {
        check(current.value?.id == id && credential.value?.call == id)
        val body = Envelope.newBuilder().setCallRenewMediaGrant(CallRenewMediaGrant.newBuilder().setCallId(id.wireBytes()))
        val next = session().request(body.build(), BodyCase.CALL_MEDIA_GRANT_RENEWED).callMediaGrantRenewed
        valid(next.callId.wireUuid() == id && next.hasMediaGrant())
        credential.value = MediaTicket(id, next.mediaGrant)
    }

    suspend fun setVideo(id: UUID, enabled: Boolean) = gate.withLock {
        val call = checkNotNull(current.value)
        check(call.id == id && call.phase == CallPhase.CONNECTED)
        val body = Envelope.newBuilder()
        when {
            call.upgradeRequested -> body.setCallMediaUpgradeRespond(CallMediaUpgradeRespond.newBuilder()
                .setCallId(id.wireBytes()).setAccepted(enabled))
            enabled -> body.setCallMediaUpgradeRequest(CallMediaUpgradeRequest.newBuilder().setCallId(id.wireBytes()).setTargetKindValue(2))
            else -> body.setCallMediaDowngrade(CallMediaDowngrade.newBuilder().setCallId(id.wireBytes()).setTargetKindValue(1))
        }
        session().request(body.build(), BodyCase.ACKNOWLEDGED)
        if (call.upgradeRequested || !enabled) current.value = call.copy(upgradeRequested = false, video = enabled)
    }

    private fun mapEndReason(value: Int): CallEndReason = when (value) {
        1 -> CallEndReason.COMPLETED
        2 -> CallEndReason.CANCELLED
        3 -> CallEndReason.REJECTED
        4 -> CallEndReason.MISSED
        5 -> CallEndReason.BUSY
        7 -> CallEndReason.ANSWERED_ELSEWHERE
        else -> CallEndReason.FAILED
    }

    internal suspend fun receive(event: Envelope) = gate.withLock {
        val old = current.value
        when (event.bodyCase) {
            BodyCase.CALL_INCOMING -> with(event.callIncoming) {
                valid(topologyValue == 1 && callerUserId.wireUuid() != owner.user && ringDeadlineMs > serverCreatedAtMs)
                if (old == null && ringDeadlineMs > System.currentTimeMillis()) current.value = DirectCall(
                    callId.wireUuid(), roomId.wireUuid(), callerUserId.wireUuid(), video(kindValue),
                    CallPhase.INCOMING, ringDeadlineMs, outgoing = false)
            }
            BodyCase.CALL_ACCEPTED -> accepted(event.callAccepted)
            BodyCase.CALL_ENDED -> if (old?.id == event.callEnded.callId.wireUuid()) {
                clear(normalizeRemoteCallEndReason(mapEndReason(event.callEnded.reasonValue), old.mediaConnected))
            } else Unit
            BodyCase.CALL_DISMISSED -> if (old?.id == event.callDismissed.callId.wireUuid()) {
                val mapped = mapEndReason(event.callDismissed.reasonValue)
                clear(if (mapped == CallEndReason.FAILED) CallEndReason.ANSWERED_ELSEWHERE else mapped)
            } else Unit
            BodyCase.CALL_MEDIA_UPGRADE_REQUESTED -> if (old != null && old.id == event.callMediaUpgradeRequested.callId.wireUuid())
                current.value = old.copy(upgradeRequested = true) else Unit
            BodyCase.CALL_MEDIA_UPGRADE_RESPONDED -> if (old != null && old.id == event.callMediaUpgradeResponded.callId.wireUuid())
                current.value = old.copy(upgradeRequested = false, video = video(event.callMediaUpgradeResponded.currentKindValue)) else Unit
            BodyCase.CALL_MEDIA_DOWNGRADED -> if (old != null && old.id == event.callMediaDowngraded.callId.wireUuid())
                current.value = old.copy(video = false, upgradeRequested = false) else Unit
            else -> Unit
        }
        Unit
    }
}
