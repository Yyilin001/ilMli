package com.composeim

import com.composeim.client.RoomMessage
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class MessageEditorTest {
    private val row = RoomMessage(UUID.randomUUID(), UUID.randomUUID(), 1, 3, 1, "原文", false, emptyList())
    private val draft = MessageEditDraft(row.id, row.revision, "新内容")

    @Test fun bindsEditToOriginalMessageAndRevision() {
        assertTrue(draft.canSubmit(row))
        assertFalse(draft.canSubmit(row.copy(id = UUID.randomUUID())))
        assertFalse(draft.canSubmit(row.copy(revision = 4)))
        assertFalse(draft.canSubmit(row.copy(withdrawn = true)))
    }

    @Test fun validatesTheTrimmedWireText() {
        val full = "📢".repeat(1024)
        assertTrue(draft.copy(text = " $full ").canSubmit(row))
        for (text in listOf(" \n ", " 原文\n", "$full!", "a\uD800")) {
            assertFalse(draft.copy(text = text).canSubmit(row))
        }
    }
}
