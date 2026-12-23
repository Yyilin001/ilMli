package com.composeim.client

import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.MessageSendMention
import com.composeim.protocol.generated.MessageSendOperation
import java.util.UUID

sealed interface MentionTarget {
    data class User(val id: UUID) : MentionTarget
    data object Everyone : MentionTarget
    companion object { const val LIMIT = 20 }
}

internal fun List<MentionTarget>.checkedTargets(): List<MentionTarget> {
    require(size <= MentionTarget.LIMIT && distinct().size == size)
    return java.util.Collections.unmodifiableList(toList())
}

internal fun MentionTarget.wire(): MessageSendMention = MessageSendMention.newBuilder().apply {
    when (val target = this@wire) {
        is MentionTarget.User -> setUserId(target.id.wireBytes())
        MentionTarget.Everyone -> setEveryone(true)
    }
}.build()

internal fun MessageSendMention.target(): MentionTarget = when {
    hasUserId() -> MentionTarget.User(userId.wireUuid())
    hasEveryone() && everyone -> MentionTarget.Everyone
    else -> throw IllegalArgumentException("Missing mention target")
}

// Preserve the original target order, including the location of @all in the operation digest.
internal fun List<MentionTarget>.mentionBytes() = MessageSendOperation.newBuilder()
    .addAllMentions(map { it.wire() }).build().toByteArray()

internal fun android.database.Cursor.mentions(column: Int): List<MentionTarget> =
    if (isNull(column)) emptyList()
    else MessageSendOperation.parseFrom(getBlob(column)).mentionsList.map { it.target() }.checkedTargets()
