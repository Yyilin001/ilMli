package com.composeim

import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.composeim.client.RoomMessage
import com.composeim.client.TimelineNotice

internal sealed interface ChatEntry {
    val key: String
    val type: String

    class Message(val value: RoomMessage) : ChatEntry {
        override val key = value.id.toString()
        override val type = if (value.withdrawn) "removed" else "message"
    }

    class Notice(val value: TimelineNotice) : ChatEntry {
        override val key = "notice-${value.event}"
        override val type = "notice"
    }
}

// Both sources are newest first. A notice before the loaded window belongs to an older page.
internal fun chatTimeline(messages: List<RoomMessage>, notices: List<TimelineNotice>, canLoad: Boolean) =
    buildList<ChatEntry> {
        var next = 0
        for (message in messages) {
            while (next < notices.size && notices[next].timelineSequence > message.timelineSequence) {
                add(ChatEntry.Notice(notices[next++]))
            }
            add(ChatEntry.Message(message))
        }
        if (!canLoad) while (next < notices.size) add(ChatEntry.Notice(notices[next++]))
    }

@Composable
internal fun SystemNotice(notice: TimelineNotice) {
    val label = when (notice.kind) {
        TimelineNotice.Kind.DIRECT_MESSAGE_RESTRICTED -> "当前无法向此会话发送消息"
        TimelineNotice.Kind.SYSTEM_ACCOUNT_READ_ONLY -> "此系统账号仅用于发送通知"
    }
    Text(label, Modifier.fillMaxWidth().testTag("notice-${notice.event}")
        .semantics { contentDescription = "系统提示，$label" }.padding(horizontal = 24.dp, vertical = 14.dp),
        textAlign = TextAlign.Center, style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant)
}
