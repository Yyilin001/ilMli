package com.composeim

import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import com.composeim.client.TextSpan
import com.composeim.client.TextStyleKind.*
import org.junit.Assert.*
import org.junit.Test

class MessageDraftTest {
    @Test fun selectionAndPlainTextSplitWholeStyle() {
        val all = MessageDraft().format(BOLD).update(TextFieldValue("甲😀乙", TextRange(4)))
        val selected = all.update(all.field.copy(selection = TextRange(3, 1))).format(null)
        assertEquals(listOf(TextSpan(0, 1, BOLD), TextSpan(3, 1, BOLD)), selected.outgoing())
        assertEquals(TextSpan(1, 2, ITALIC), selected.format(ITALIC).outgoing().last())
        assertEquals(listOf(TextSpan(0, 4, BOLD)), all.outgoing())
    }

    @Test fun editingBeforeAndInsideFormattedTextAdjustsOffsets() {
        val original = MessageDraft(TextFieldValue("今天开会", TextRange(2, 4))).format(UNDERLINE)
        val shifted = original.update(original.field.copy(selection = TextRange(0)))
            .update(TextFieldValue("😀今天开会", TextRange(2)))
        assertEquals(TextSpan(4, 2, UNDERLINE), shifted.outgoing().single())
        val longer = shifted.update(shifted.field.copy(selection = TextRange(5)))
            .update(TextFieldValue("😀今天开例会", TextRange(6)))
        assertEquals(TextSpan(4, 3, UNDERLINE), longer.outgoing().single())
        val deleted = longer.update(longer.field.copy(selection = TextRange(4, 7)))
            .update(TextFieldValue("😀今天", TextRange(4)))
        assertTrue(deleted.outgoing().isEmpty())
    }

    @Test fun repeatedTextUsesCaretToIdentifyDeletion() {
        val value = MessageDraft(TextFieldValue("哈哈哈", TextRange(2, 3))).format(SPOILER)
        val shorter = value.update(value.field.copy(selection = TextRange(1))).update(TextFieldValue("哈哈", TextRange(0)))
        assertEquals(TextSpan(1, 1, SPOILER), shorter.outgoing().single())
    }
}
