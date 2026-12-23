package com.composeim

import com.composeim.client.MessageOutbox
import java.util.UUID
import kotlinx.coroutines.runBlocking

internal fun MentionTest.checkOutboxWithTalkBack(nonce: String, model: NativeModel, room: UUID, queue: MessageOutbox) {
    with(TalkBackSession(this, nonce)) {
        focus("2 条消息未送达")
        gesture("2 条消息未送达", "tap")
        await("failed rows") { model.ui.value.selected == room && model.ui.value.failed.size == 2 }
        val before = model.ui.value.failed
        automation.waitForIdle(700, 6000)
        focus("群广播-1")
        gesture("群广播-1", "right")
        gesture("重试第 1 条未送达消息", "tap")
        await("retry") {
            val rows = model.ui.value.failed
            rows.size == 2 && rows.last().message.clientId != before.last().message.clientId
        }
        val after = model.ui.value.failed
        check(after.first() == before.first() && after.last().message.text == before.last().message.text)
        automation.waitForIdle(700, 6000)
        focus("群广播-0")
        gesture("群广播-0", "right")
        gesture("重试第 2 条未送达消息", "right")
        gesture("移除第 2 条未送达消息", "tap")
        await("remove") { model.ui.value.failed.singleOrNull() == after.last() }
        check(runBlocking { queue.failed().single() == after.last() && queue.pending().isEmpty() })
    }
}
