package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.Envelope
import com.composeim.protocol.generated.SetConversationState
import java.util.UUID

/** Retrying an uncertain write must reuse this value, including its deadline. */
data class ConversationChange(
    val room: UUID, val pinned: Boolean, val archived: Boolean, val muteUntilMillis: Long, val revision: Long,
    val operation: UUID = UUID.randomUUID(), val deadline: Long = System.currentTimeMillis() + 300_000,
) {
    init { require(muteUntilMillis >= 0 && revision in 0 until Long.MAX_VALUE && deadline > 0) }

    internal fun request(): SetConversationState = SetConversationState.newBuilder()
        .setRoomId(room.wireBytes()).setOperationId(operation.wireBytes())
        .setIsPinned(pinned).setIsArchived(archived).setMuteUntilMs(muteUntilMillis)
        .setExpectedRevision(revision).setFirstSubmissionDeadlineMs(deadline).build()

    internal fun fingerprint(user: UUID) = operationDigest("conversationPreference", mapOf(
        "actor" to user.toString().uppercase(), "operation" to operation.toString().uppercase(),
        "room" to room.toString().uppercase(), "pinned" to pinned, "archived" to archived,
        "muteUntil" to muteUntilMillis.takeIf { it > 0 }, "expectedRevision" to revision, "firstSubmissionDeadline" to deadline))

    suspend fun submit(session: RealtimeSession): Boolean {
        val receipt = session.request(Envelope.newBuilder().setSetConversationState(request()).build(),
            Envelope.BodyCase.PERSONAL_PREFERENCE_RECEIPT).personalPreferenceReceipt
        val digest = fingerprint(session.info.user)
        valid(receipt.actorUserId.wireUuid() == session.info.user && receipt.roomId.wireUuid() == room &&
            receipt.operationId.wireUuid() == operation && receipt.kindValue == 1 && receipt.resolvedAtMs > 0 &&
            receipt.fingerprintVersion == 1 && receipt.fingerprint.toByteArray().contentEquals(digest))
        if (receipt.hasRejected()) {
            val reason = receipt.rejected
            valid(reason.reasonValue in 1..4 && reason.hasCurrentRevision() == (reason.reasonValue == 1))
            valid(!reason.hasCurrentRevision() || reason.currentRevision >= 0)
            return false
        }
        if (receipt.closed) return false
        with(receipt.conversationState) {
            valid(receipt.hasConversationState() && roomId.wireUuid() == room && isPinned == pinned &&
                isArchived == archived && muteUntilMs == muteUntilMillis && updatedAtMs > 0 &&
                revision > 0 && revision - 1 == this@ConversationChange.revision)
        }
        return true
    }
}
