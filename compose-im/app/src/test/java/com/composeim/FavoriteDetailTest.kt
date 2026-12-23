package com.composeim

import com.composeim.client.Favorite
import com.composeim.client.FavoriteSource
import java.util.UUID
import kotlinx.collections.immutable.persistentListOf
import kotlinx.collections.immutable.persistentSetOf
import org.junit.Assert.*
import org.junit.Test

class FavoriteDetailTest {
    private val detail = Favorite(UUID.randomUUID(), FavoriteSource(UUID.randomUUID(), UUID.randomUUID(), 1),
        "发送人", "会话", "收藏内容", emptyList(), null, 1, 2)

    @Test fun outsideWindowSnapshotDoesNotChangeListOrMatchAnotherSnapshotOfSameMessage() {
        val duplicate = detail.copy(id = UUID.randomUUID(), savedAtMillis = 3)
        val page = persistentListOf(duplicate)
        val state = ClientState(saved = page, savedDetail = detail)
        assertEquals(detail, state.favorite(detail.id))
        assertEquals(duplicate, state.favorite(duplicate.id))
        assertNull(state.favorite(UUID.randomUUID()))
        assertSame(page, state.saved)
        val removing = state.copy(removingFavorites = persistentSetOf(detail.id))
        assertNull(removing.favorite(detail.id))
        assertEquals(duplicate, removing.favorite(duplicate.id))
    }

    @Test fun refreshedListTakesPrecedenceAndPendingRemovalAlwaysWins() {
        val refreshed = detail.copy(sourceName = "更新的会话名")
        val state = ClientState(saved = persistentListOf(refreshed), savedDetail = detail)
        assertEquals(refreshed, state.favorite(detail.id))
        assertNull(state.copy(removingFavorites = persistentSetOf(detail.id)).favorite(detail.id))
    }
}
