package com.composeim.client

import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class GroupDirectoryTest {
    private fun row(index: Int, title: String, archived: Boolean = false, denied: Boolean = false,
        kind: ConversationKind = ConversationKind.GROUP, status: ConversationStatus = ConversationStatus.Ready(0, 0, 0, 0, 0, null)) =
        Conversation(DirectoryEntry(UUID(0, index.toLong()), kind, 1, 1), status,
            ConversationDetails(name = title, archived = archived, groupRevoked = denied))

    @Test fun directoryMatchesArchivedAndEmptyGroupsWithLiteralSearch() = runBlocking {
        val rows = listOf(row(1, "Alpha", true), row(2, "alpha"), row(3, "中文测试群"),
            row(4, "撤销群", denied = true), row(5, "私聊", kind = ConversationKind.DIRECT),
            row(6, "旧群", status = ConversationStatus.Unavailable), row(7, "等待", status = ConversationStatus.Retry(1)))
        val directory = GroupDirectory.matching(rows.reversed())
        val first = directory.page(limit = 1)
        assertTrue(first.items.single().archived)
        val second = directory.page(checkNotNull(first.next), 1)
        val third = directory.page(checkNotNull(second.next), 1)
        assertNull(third.next)
        assertEquals(rows.take(3).map { it.entry.room }, (first.items + second.items + third.items).map { it.room })
        assertEquals(2, GroupDirectory.matching(rows, " ALPHA ").page().items.size)
        assertEquals("中文测试群", GroupDirectory.matching(rows, "测试").page().items.single().title)
        assertTrue(GroupDirectory.matching(rows, "%").page().items.isEmpty())
        assertTrue(runCatching { GroupDirectory.matching(rows, "群".repeat(134)) }.exceptionOrNull() is IllegalArgumentException)
        assertTrue(runCatching { directory.page(limit = 101) }.isFailure)
    }

    @Test fun moreThanTwoPagesWithIdenticalTitles() = runBlocking {
        val source = (1..103).map { row(it, "同名群") }.reversed()
        val directory = GroupDirectory.matching(source)
        val first = directory.page()
        val second = directory.page(checkNotNull(first.next))
        val last = directory.page(checkNotNull(second.next))
        assertEquals(50, first.items.size)
        assertEquals(50, second.items.size)
        assertEquals(3, last.items.size)
        assertNull(last.next)
        assertEquals(source.reversed().map { it.entry.room }, (first.items + second.items + last.items).map { it.room })
    }
}
