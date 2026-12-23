package com.composeim

import com.composeim.client.RoomMessage
import com.composeim.client.TimelineNotice
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Test

class ChatTimelineTest {
    private fun message(sequence: Long, position: Long) = RoomMessage(UUID(1, sequence), UUID(2, 1),
        sequence, 1, 10, "正文", false, emptyList(), timelineSequence = position)
    private fun notice(position: Long) = TimelineNotice(UUID(3, position), position,
        TimelineNotice.Kind.DIRECT_MESSAGE_RESTRICTED, 10)

    @Test fun mergesByTimelinePositionAndKeepsKeysAcrossPages() {
        val messages = listOf(message(3, 8), message(2, 5))
        val notices = listOf(notice(9), notice(6), notice(4))
        val partial = chatTimeline(messages, notices, true)
        assertEquals(listOf("notice", "message", "notice", "message"), partial.map { it.type })
        val full = chatTimeline(messages + message(1, 3), notices, false)
        assertEquals(partial.map { it.key }, full.take(4).map { it.key })
        assertEquals("notice-${notices.last().event}", full[4].key)
        assertEquals(6, full.distinctBy { it.key }.size)
    }

    @Test fun noticeAloneCannotBecomeAMessage() {
        val entries = chatTimeline(emptyList(), listOf(notice(5)), false)
        assertEquals(5L, (entries.single() as ChatEntry.Notice).value.timelineSequence)
        assertEquals(0, entries.filterIsInstance<ChatEntry.Message>().size)
    }
}
