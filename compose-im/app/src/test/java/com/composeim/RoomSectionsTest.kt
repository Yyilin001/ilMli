package com.composeim

import com.composeim.client.*
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class RoomSectionsTest {
    private fun row(id: Int, archived: Boolean, unread: Int = 1) = Conversation(
        DirectoryEntry(UUID(0, id.toLong()), ConversationKind.DIRECT, 1, 1),
        ConversationStatus.Ready(unread.toLong(), 0, 0, 0, unread, null),
        ConversationDetails(archived = archived)
    )

    @Test fun mixedSnapshotPreservesOrderAndCountsOnlyVisibleReadyRows() {
        val input = MutableList(10_000) { row(it, it % 3 == 1) }
        input[0] = input[0].copy(status = ConversationStatus.Retry(1))
        input[2] = input[2].copy(status = ConversationStatus.Unavailable)
        val snapshot = RoomSections(input)
        assertEquals(input, snapshot.all)
        assertEquals(input.filterNot { it.details.archived }, snapshot.visible)
        assertEquals(input.filter { it.details.archived }, snapshot.archived)
        assertEquals(6665L, snapshot.unread)
        input.clear()
        assertEquals(10000, snapshot.all.size)
    }

    @Test fun archiveAndRestoreCannotLeaveStaleRowsOrOverflowTheBadge() {
        val rows = listOf(row(1, false, Int.MAX_VALUE), row(2, false))
        val original = RoomSections(rows)
        assertSame(original.all, original.visible)
        assertEquals(2147483648L, original.unread)
        val hidden = RoomSections(rows.map { it.copy(details = it.details.copy(archived = true)) })
        assertTrue(hidden.visible.isEmpty())
        assertEquals(hidden.all, hidden.archived)
        assertEquals(0L, hidden.unread)
        assertNotEquals(original, hidden)
        val restored = RoomSections(rows.reversed().dropLast(1))
        assertEquals(listOf(rows.last()), restored.visible)
        assertTrue(restored.archived.isEmpty())
        assertEquals(1L, restored.unread)
        assertTrue(RoomSections.Empty.all.isEmpty())
    }
}
