package com.composeim

import com.composeim.client.*
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class AlertIndexTest {
    @Test fun onlyNewUnmutedIncomingMessagesNotifyInBackground() {
        val id = Identity(UUID.randomUUID(), UUID.randomUUID())
        val peer = UUID.randomUUID()
        val room = UUID.randomUUID()
        val index = AlertIndex(id)
        fun advance(seq: Long, mine: Boolean = false, active: Boolean = false, mute: Long = 0,
                    archived: Boolean = false, read: Long = 0): Set<UUID> {
            val preview = ConversationPreview(UUID.randomUUID(), if (mine) id.user else peer, seq, 1, "body", 0, seq)
            val row = Conversation(DirectoryEntry(room, ConversationKind.DIRECT, 1, 1),
                ConversationStatus.Ready(seq, 0, read, 0, 1, preview),
                ConversationDetails(archived = archived, muteUntilMillis = mute))
            return index.advance(Inbox(true, listOf(row)), active, 100)
        }
        assertTrue(advance(1).isEmpty())
        assertTrue(advance(2, active = true).isEmpty())
        assertTrue(advance(3, mine = true).isEmpty())
        assertTrue(advance(4, mute = 101).isEmpty())
        assertTrue(advance(5, archived = true).isEmpty())
        assertTrue(advance(6, read = 6).isEmpty())
        assertEquals(setOf(room), advance(7))
        assertTrue(advance(7).isEmpty())
        assertTrue(advance(4).isEmpty())
    }
}
