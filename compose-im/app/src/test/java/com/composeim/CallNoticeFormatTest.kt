package com.composeim

import com.composeim.client.CallEndReason
import com.composeim.client.CallEndedEvent
import com.composeim.client.normalizeRemoteCallEndReason
import io.livekit.android.events.DisconnectReason
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CallNoticeFormatTest {
    private val id = UUID.randomUUID()

    @Test fun formatsDurationAndCompletedNoticesLikeIos() {
        assertEquals("00:00", formatCallDuration(0))
        assertEquals("01:05", formatCallDuration(65))
        assertEquals("01:02:03", formatCallDuration(3723))

        val base = 1_700_000_000_000L
        assertEquals(
            "通话时长 01:05",
            formatCallEndedNotice(
                CallEndedEvent(id, outgoing = true, reason = CallEndReason.COMPLETED, connectedAtMillis = base),
                nowMillis = base + 65_000L,
            ),
        )
        assertEquals(
            "通话已结束",
            formatCallEndedNotice(
                CallEndedEvent(id, outgoing = true, reason = CallEndReason.COMPLETED, connectedAtMillis = null),
                nowMillis = base,
            ),
        )
    }

    @Test fun distinguishesOutgoingAndIncomingEndReasonsLikeIos() {
        assertEquals("已取消", formatCallEndedNotice(CallEndedEvent(id, outgoing = true, reason = CallEndReason.CANCELLED, connectedAtMillis = null)))
        assertEquals("对方已取消", formatCallEndedNotice(CallEndedEvent(id, outgoing = false, reason = CallEndReason.CANCELLED, connectedAtMillis = null)))
        assertEquals("对方已拒绝", formatCallEndedNotice(CallEndedEvent(id, outgoing = true, reason = CallEndReason.REJECTED, connectedAtMillis = null)))
        assertEquals("已拒绝", formatCallEndedNotice(CallEndedEvent(id, outgoing = false, reason = CallEndReason.REJECTED, connectedAtMillis = null)))
        assertEquals("对方无应答", formatCallEndedNotice(CallEndedEvent(id, outgoing = true, reason = CallEndReason.MISSED, connectedAtMillis = null)))
        assertEquals("未接来电", formatCallEndedNotice(CallEndedEvent(id, outgoing = false, reason = CallEndReason.MISSED, connectedAtMillis = null)))
        assertEquals("对方正在通话中", formatCallEndedNotice(CallEndedEvent(id, outgoing = true, reason = CallEndReason.BUSY, connectedAtMillis = null)))
        assertEquals("通话连接失败，请稍后重试", formatCallEndedNotice(CallEndedEvent(id, outgoing = true, reason = CallEndReason.FAILED, connectedAtMillis = null)))
        assertEquals("已在其他设备接听", formatCallEndedNotice(CallEndedEvent(id, outgoing = false, reason = CallEndReason.ANSWERED_ELSEWHERE, connectedAtMillis = null)))
    }

    @Test fun normalizesDelayedWebhookFailedReasonOnlyAfterMediaConnected() {
        assertEquals(CallEndReason.COMPLETED, normalizeRemoteCallEndReason(CallEndReason.FAILED, mediaConnected = true))
        assertEquals(CallEndReason.FAILED, normalizeRemoteCallEndReason(CallEndReason.FAILED, mediaConnected = false))
        assertEquals(CallEndReason.REJECTED, normalizeRemoteCallEndReason(CallEndReason.REJECTED, mediaConnected = true))
    }

    @Test fun identifiesServerEndedLiveKitDisconnectReasons() {
        assertTrue(isServerEndedDisconnectReason(DisconnectReason.ROOM_DELETED))
        assertTrue(isServerEndedDisconnectReason(DisconnectReason.PARTICIPANT_REMOVED))
        assertTrue(isServerEndedDisconnectReason(DisconnectReason.ROOM_CLOSED))
        assertFalse(isServerEndedDisconnectReason(DisconnectReason.MEDIA_FAILURE))
        assertFalse(isServerEndedDisconnectReason(DisconnectReason.SIGNAL_CLOSE))
        assertFalse(isServerEndedDisconnectReason(DisconnectReason.JOIN_FAILURE))
    }

    @Test fun formatsVideoQualityBadgeFromLandscapeAndPortraitDimensions() {
        assertEquals("1080p", formatVideoQualityBadge(1920, 1080))
        assertEquals("1080p", formatVideoQualityBadge(1080, 1920))
        assertEquals("720p", formatVideoQualityBadge(1280, 720))
        assertEquals("540p", formatVideoQualityBadge(540, 960))
        assertEquals("360p", formatVideoQualityBadge(640, 360))
        assertEquals(null, formatVideoQualityBadge(0, 1080))
    }
}
