package com.composeim

import android.content.Context
import com.composeim.client.CallEndReason
import com.composeim.client.DirectCall
import com.composeim.client.DirectCalls
import com.composeim.client.MediaTicket
import io.livekit.android.LiveKit
import io.livekit.android.RoomOptions
import io.livekit.android.events.DisconnectReason
import io.livekit.android.events.RoomEvent
import io.livekit.android.room.Room
import io.livekit.android.room.participant.RemoteParticipant
import io.livekit.android.room.participant.VideoTrackPublishDefaults
import io.livekit.android.room.track.LocalVideoTrackOptions
import io.livekit.android.room.track.Track
import io.livekit.android.room.track.VideoPreset169
import io.livekit.android.room.track.VideoTrack
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

internal typealias MediaRoomFactory = (Context, MediaTicket) -> Room
internal val defaultMediaRoom: MediaRoomFactory = { context, _ ->
    LiveKit.create(
        context,
        options = RoomOptions(
            adaptiveStream = true,
            dynacast = true,
            videoTrackCaptureDefaults = LocalVideoTrackOptions(
                captureParams = VideoPreset169.H1080.capture,
            ),
            videoTrackPublishDefaults = VideoTrackPublishDefaults(
                videoEncoding = VideoPreset169.H1080.encoding,
                simulcast = true,
            ),
        ),
    )
}

internal fun isServerEndedDisconnectReason(reason: DisconnectReason): Boolean =
    reason == DisconnectReason.ROOM_DELETED ||
        reason == DisconnectReason.PARTICIPANT_REMOVED ||
        reason == DisconnectReason.ROOM_CLOSED

internal fun formatVideoQualityBadge(width: Int, height: Int): String? {
    val shortEdge = minOf(width, height)
    if (shortEdge <= 0) return null
    return when {
        shortEdge >= 2160 -> "4K"
        shortEdge >= 1440 -> "2K"
        shortEdge >= 1000 -> "1080p"
        shortEdge >= 700 -> "720p"
        shortEdge >= 500 -> "540p"
        shortEdge >= 340 -> "360p"
        else -> "${shortEdge}p"
    }
}

internal data class CallMediaState(
    val id: UUID? = null,
    val room: Room? = null,
    val local: VideoTrack? = null,
    val remote: VideoTrack? = null,
    val videoQuality: String? = null,
    val peerMuted: Boolean = false,
    val peerCameraOff: Boolean = false,
    val reconnecting: Boolean = false,
)

internal data class CallControls(val muted: Boolean = false, val cameraOff: Boolean = false)

/** Owned by the signed-in account. A recreated Activity only replaces its renderers. */
internal class CallMediaSession(private val factory: MediaRoomFactory) {
    private val state = MutableStateFlow(CallMediaState())
    val media = state.asStateFlow()
    private val preferences = MutableStateFlow(CallControls())
    val controls = preferences.asStateFlow()
    val foreground = MutableStateFlow(false)

    fun toggleMute() = preferences.update { it.copy(muted = !it.muted) }
    fun toggleCamera() = preferences.update { it.copy(cameraOff = !it.cameraOff) }

    suspend fun observe(context: Context, calls: DirectCalls, failed: (DirectCall, String) -> Unit) {
        calls.state.distinctUntilChangedBy { it?.id }.collectLatest { call ->
            if (call == null) return@collectLatest
            try {
                // A new join token for the same endpoint does not replace the active room.
                calls.ticket.distinctUntilChangedBy { it?.call to it?.endpoint }.collectLatest join@ { grant ->
                    if (grant?.call != call.id) return@join
                    val room = factory(context, grant)
                    state.value = CallMediaState(id = call.id)
                    try {
                        runRoom(room, call, grant, calls)
                    } finally {
                        state.value = CallMediaState()
                        try { room.disconnect() } finally { room.release() }
                    }
                }
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                if (calls.state.value?.id == call.id) failed(call, "音视频连接失败")
            } finally {
                preferences.value = CallControls()
            }
        }
    }

    private suspend fun runRoom(room: Room, call: DirectCall, grant: MediaTicket, calls: DirectCalls) = coroutineScope {
        launch(start = CoroutineStart.UNDISPATCHED) {
            room.events.events.collect { event ->
                when (event) {
                    is RoomEvent.Disconnected -> {
                        if (isServerEndedDisconnectReason(event.reason)) {
                            calls.finishRemotely(call.id, CallEndReason.COMPLETED)
                        } else {
                            calls.syncActive()
                            if (calls.state.value?.id == call.id) {
                                calls.end(call.id, reasonOverride = CallEndReason.FAILED)
                            }
                        }
                        return@collect
                    }
                    is RoomEvent.Reconnecting -> state.update { it.copy(reconnecting = true) }
                    is RoomEvent.Reconnected -> state.update { it.copy(reconnecting = false) }
                    is RoomEvent.TrackMuted -> if (event.participant is RemoteParticipant)
                        peerMuted(event.publication.source, true)
                    is RoomEvent.TrackUnmuted -> if (event.participant is RemoteParticipant)
                        peerMuted(event.publication.source, false)
                    is RoomEvent.ParticipantDisconnected -> {
                        state.update { it.copy(peerMuted = false, peerCameraOff = false) }
                        if (room.remoteParticipants.isEmpty()) {
                            // Fast-path remote hangup reconciliation if TLS CallEnded push is delayed.
                            launch { calls.syncActive() }
                        }
                    }
                    else -> Unit
                }
                val remoteEntry = room.remoteParticipants.values.firstOrNull()
                    ?.videoTrackPublications?.firstOrNull { it.second is VideoTrack }
                val remote = remoteEntry?.second as? VideoTrack
                val dims = remoteEntry?.first?.dimensions
                    ?: room.localParticipant.videoTrackPublications.firstOrNull()?.first?.dimensions
                val quality = dims?.let { formatVideoQualityBadge(it.width, it.height) }
                state.update { it.copy(remote = remote, videoQuality = quality) }
            }
        }
        launch {
            while (isActive) {
                delay(1000L)
                val remoteEntry = room.remoteParticipants.values.firstOrNull()
                    ?.videoTrackPublications?.firstOrNull { it.second is VideoTrack }
                val dims = remoteEntry?.first?.dimensions
                    ?: room.localParticipant.videoTrackPublications.firstOrNull()?.first?.dimensions
                val quality = dims?.let { formatVideoQualityBadge(it.width, it.height) }
                state.update { it.copy(videoQuality = quality) }
            }
        }
        room.connect(grant.endpoint, grant.token)
        state.update { it.copy(room = room) }
        calls.markMediaConnected(call.id)
        val participant = room.localParticipant
        // Serialize device changes, including the pause/resume pair during rotation.
        combine(foreground, preferences, calls.state) { active, settings, current ->
            val publish = active && current?.id == call.id
            (publish && !settings.muted) to (publish && current?.video == true && !settings.cameraOff)
        }.distinctUntilChanged().collect { (mic, camera) ->
            check(participant.setMicrophoneEnabled(mic) || !mic)
            check(participant.setCameraEnabled(camera) || !camera)
            val track = if (camera) participant.videoTrackPublications.firstNotNullOfOrNull {
                it.second as? VideoTrack
            } else null
            state.update { it.copy(local = track) }
        }
    }

    private fun peerMuted(source: Track.Source, muted: Boolean) {
        when (source) {
            Track.Source.MICROPHONE -> state.update { it.copy(peerMuted = muted) }
            Track.Source.CAMERA -> state.update { it.copy(peerCameraOff = muted) }
            else -> Unit
        }
    }
}
