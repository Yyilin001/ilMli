package com.composeim.client

import com.composeim.protocol.generated.MessageEntity
import com.composeim.protocol.generated.MessageSendEntity
import com.composeim.protocol.generated.RoomMessageAcceptedPayload
import java.util.Collections

enum class TextStyleKind { BOLD, ITALIC, UNDERLINE, STRIKETHROUGH, SPOILER, CODE, PREFORMATTED, LINK }

data class TextSpan(val start: Int, val length: Int, val kind: TextStyleKind, val url: String? = null) {
    init {
        require(start >= 0 && length > 0 && start <= Int.MAX_VALUE - length)
        require((kind == TextStyleKind.LINK) == (url != null))
        if (url != null) {
            val link = android.net.Uri.parse(url)
            require(link.scheme?.lowercase() in setOf("http", "https") && !link.host.isNullOrBlank())
        }
    }
    internal fun wire(): MessageEntity = MessageEntity.newBuilder()
        .setOffsetUtf16(start).setLengthUtf16(length).setKindValue(kind.ordinal + 1)
        .apply { url?.let { setLinkUrl(it) } }.build()

    internal fun outgoing(): MessageSendEntity = MessageSendEntity.newBuilder()
        .setOffsetUtf16(start).setLengthUtf16(length).setKindValue(kind.ordinal + 1)
        .apply { url?.let { setLinkUrl(it) } }.build()
}

internal fun List<TextSpan>.checked(text: String): List<TextSpan> {
    if (isEmpty()) return emptyList()
    require(size <= 100 && distinct().size == size)
    val boundaries = android.icu.text.BreakIterator.getCharacterInstance(java.util.Locale.ROOT)
    boundaries.setText(text)
    for (span in this) {
        require(span.start + span.length <= text.length && boundaries.isBoundary(span.start) &&
            boundaries.isBoundary(span.start + span.length))
    }
    return Collections.unmodifiableList(toList())
}

internal fun List<TextSpan>.encoded() = RoomMessageAcceptedPayload.newBuilder()
    .addAllEntities(map { it.wire() }).build().toByteArray()

internal fun List<MessageEntity>.spans(): List<TextSpan> = Collections.unmodifiableList(map {
    TextSpan(it.offsetUtf16, it.lengthUtf16, TextStyleKind.entries[it.kindValue - 1], if (it.hasLinkUrl()) it.linkUrl else null)
})

internal fun android.database.Cursor.spans(column: Int): List<TextSpan> =
    if (isNull(column)) emptyList() else RoomMessageAcceptedPayload.parseFrom(getBlob(column)).entitiesList.spans()
