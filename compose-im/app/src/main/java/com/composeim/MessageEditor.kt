package com.composeim

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.composeim.client.MessageChange
import com.composeim.client.Mutation
import com.composeim.client.RoomMessage
import java.util.UUID

// Owned by the open conversation, independently of lazy list item lifetimes.
internal data class MessageEditDraft(
    val message: UUID,
    val revision: Long,
    val text: String,
    val pending: Mutation? = null,
    val saving: Boolean = false,
    val error: String? = null,
) {
    val bytes = try {
        text.trim().encodeToByteArray(throwOnInvalidSequence = true).size
    } catch (_: java.nio.charset.CharacterCodingException) {
        null
    }

    fun canSubmit(row: RoomMessage) = row.id == message && row.revision == revision &&
        !row.withdrawn && text.trim() != row.text && bytes != null && bytes in 1..MessageChange.Edit.MAX_UTF8_BYTES
}

@Composable
internal fun MessageEditDialog(draft: MessageEditDraft, row: RoomMessage?, online: Boolean,
                               restricted: Boolean, model: NativeModel) {
    val stale = row != null && row.revision != draft.revision
    val limit = MessageChange.Edit.MAX_UTF8_BYTES
    val hint = when {
        draft.saving -> "正在确认编辑结果…"
        draft.pending != null -> "编辑结果待确认。核对时会取消尚未生效的请求，保留草稿。"
        stale -> "消息已更新，请先复制需要保留的草稿。"
        row == null -> "原消息暂不可用。"
        restricted -> "当前无法编辑消息。"
        !online -> "恢复连接后可保存。"
        else -> draft.error
    }
    AlertDialog(onDismissRequest = model::cancelEdit, title = { Text("编辑消息") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                if (hint != null) Text(hint)
                OutlinedTextField(draft.text, model::editText, Modifier.testTag("edit-value"),
                    readOnly = draft.pending != null, label = { Text("消息内容") }, maxLines = 6,
                    isError = draft.bytes == null || draft.bytes > limit,
                    supportingText = { Text(draft.bytes?.let { "$it / $limit 字节" } ?: "包含无效字符") })
            }
        },
        confirmButton = {
            when {
                draft.pending != null -> TextButton(model::saveEdit, enabled = online && !draft.saving) {
                    Text("核对结果")
                }
                stale -> TextButton({ model.reloadEdit(draft) }) { Text("放弃草稿并刷新") }
                else -> TextButton(model::saveEdit, enabled = online && !restricted && row != null && draft.canSubmit(row)) {
                    Text("保存")
                }
            }
        },
        dismissButton = {
            TextButton(model::cancelEdit, enabled = !draft.saving) { Text(if (draft.pending == null) "取消" else "关闭") }
        })
}
