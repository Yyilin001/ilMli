package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.ListReadReceiptReaders
import java.util.UUID

data class ReaderPage(val users: List<UUID>, val next: String?)

suspend fun RealtimeSession.readers(room: UUID, message: UUID, cursor: String? = null, size: Int = 50): ReaderPage {
    require(size in 1..100 && (cursor == null || cursor.encodeToByteArray().size in 1..512))
    val query = ListReadReceiptReaders.newBuilder().setRoomId(room.wireBytes()).setMessageId(message.wireBytes())
        .setPageSize(size).setCursor(cursor.orEmpty())
    val page = request(Envelope.newBuilder().setListReadReceiptReaders(query).build(),
        Envelope.BodyCase.READ_RECEIPT_READERS_PAGE).readReceiptReadersPage
    val next = page.nextCursor.takeIf { it.isNotEmpty() }
    valid(page.roomId.wireUuid() == room && page.messageId.wireUuid() == message &&
        page.readersCount <= size && (next == null || next != cursor && next.encodeToByteArray().size <= 512))
    val users = page.readersList.map { it.userId.wireUuid() }
    valid(users.distinct().size == users.size)
    return ReaderPage(java.util.Collections.unmodifiableList(users), next)
}
