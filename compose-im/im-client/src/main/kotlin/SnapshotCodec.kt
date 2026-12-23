package com.composeim.client

import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireUuid
import com.google.protobuf.ByteString
import com.composeim.protocol.generated.*
import java.security.MessageDigest

internal fun valid(condition: Boolean) {
    if (!condition) throw InvalidFrame("Invalid IM response data")
}

internal data class ProjectionKey(val kind: String, val entity: String) : Comparable<ProjectionKey> {
    override fun compareTo(other: ProjectionKey) = compareValuesBy(this, other, ProjectionKey::kind, ProjectionKey::entity)
}

private fun ByteString.identifier() = wireUuid().toString().uppercase()

internal val PreferenceKind.projection: String get() = when (this) {
    PreferenceKind.STRANGER_MESSAGES -> "stranger_message_permission"
    PreferenceKind.FRIEND_REQUESTS -> "user_add_permission"
    PreferenceKind.READ_RECEIPTS -> "read_receipt_preferences"
    PreferenceKind.LIVE_ACTIVITY -> "live_activity_preferences"
}

internal data class SyncedPrivacy(val revision: Long, val updated: Long, val setting: PrivacySetting) {
    init { valid(revision > 0 && updated >= 0) }
}

internal fun PersonalSyncPayload.privacy(): SyncedPrivacy? = when (kindCase) {
    PersonalSyncPayload.KindCase.STRANGER_MESSAGE_PERMISSION -> with(strangerMessagePermission) {
        SyncedPrivacy(revision, updatedAtMs, PrivacySetting.StrangerMessages(allowsStrangerMessages))
    }
    PersonalSyncPayload.KindCase.USER_ADD_PERMISSION -> with(userAddPermission) {
        SyncedPrivacy(revision, updatedAtMs, PrivacySetting.FriendRequests(allowsBeingAdded))
    }
    PersonalSyncPayload.KindCase.LIVE_ACTIVITY_PREFERENCES -> with(liveActivityPreferences) {
        SyncedPrivacy(revision, updatedAtMs, PrivacySetting.LiveActivity(allowsOnlinePresence, allowsTypingIndicators))
    }
    PersonalSyncPayload.KindCase.READ_RECEIPT_PREFERENCES -> with(readReceiptPreferences) {
        SyncedPrivacy(preferenceRevision, updatedAtMs, PrivacySetting.ReadReceipts(allowsDirectReadReceipts, allowsGroupReadReceipts))
    }
    else -> null
}

internal fun SyncRecord.key(): ProjectionKey {
    val event = sourceEventId.identifier()
    valid(userSyncSequence > 0 && hasPayload())
    with(payload) {
        privacy()?.let { return ProjectionKey(it.setting.kind.projection, "singleton") }
        return when (kindCase) {
            PersonalSyncPayload.KindCase.GROUP_CREATED -> ProjectionKey("room", groupCreated.roomId.identifier())
            PersonalSyncPayload.KindCase.MEMBERSHIP_CHANGED -> ProjectionKey("room", membershipChanged.roomId.identifier())
            PersonalSyncPayload.KindCase.OWNERSHIP_TRANSFERRED -> ProjectionKey("room", ownershipTransferred.roomId.identifier())
            PersonalSyncPayload.KindCase.GROUP_DISSOLVED -> ProjectionKey("room", groupDissolved.roomId.identifier())
            PersonalSyncPayload.KindCase.ROOM_HEAD -> with(roomHead) {
                valid(roomSequence > 0 && membershipRevision >= 0)
                if (hasMessageId()) messageId.wireUuid()
                if (hasSenderUserId()) senderUserId.wireUuid()
                ProjectionKey("room_head", roomId.identifier())
            }
            PersonalSyncPayload.KindCase.RELATIONSHIP -> {
                valid(relationship.stateValue in 1..3)
                ProjectionKey("relationship", relationship.targetUserId.identifier())
            }
            PersonalSyncPayload.KindCase.USER_BLOCK -> ProjectionKey("user_block", userBlock.targetUserId.identifier())
            PersonalSyncPayload.KindCase.DIRECT_READ_RECEIPT ->
                ProjectionKey("direct_read_receipt", directReadReceipt.roomId.wireUuid().toString())
            PersonalSyncPayload.KindCase.OWN_READ_WATERMARK ->
                ProjectionKey("own_read_watermark", ownReadWatermark.roomId.wireUuid().toString())
            PersonalSyncPayload.KindCase.CONVERSATION_STATE -> with(conversationState) {
                valid(revision > 0 && updatedAtMs >= 0 && muteUntilMs >= 0)
                ProjectionKey("conversation_state", roomId.identifier())
            }
            PersonalSyncPayload.KindCase.FAVORITE_SNAPSHOT -> ProjectionKey("favorite_snapshot", favoriteSnapshot.id.identifier())
            PersonalSyncPayload.KindCase.CONTACT_ALIAS -> ProjectionKey("contact_alias", contactAlias.targetUserId.identifier())
            PersonalSyncPayload.KindCase.DIRECT_ROOM_PROFILE -> ProjectionKey("direct_room_profile", directRoomProfile.roomId.identifier())
            PersonalSyncPayload.KindCase.TIMELINE_ACTIVITY -> {
                with(timelineActivity) {
                    roomId.wireUuid()
                    valid(timelineSequence > 0 && serverCreatedAtMs >= 0 && kindValue in 1..2)
                }
                ProjectionKey("timeline_activity", event)
            }
            PersonalSyncPayload.KindCase.DIRECT_SENDING_CAPABILITY -> {
                valid(directSendingCapability.stateVersion > 0 && directSendingCapability.updatedAtMs >= 0)
                ProjectionKey("direct_sending_capability", directSendingCapability.roomId.identifier())
            }
            PersonalSyncPayload.KindCase.PROFILE_INVALIDATION -> {
                valid(profileInvalidation.minimumProfileRevision > 0 && profileInvalidation.profileStateValue in 2..4)
                ProjectionKey("profile_invalidation", profileInvalidation.userId.identifier())
            }
            else -> throw InvalidFrame("Unknown or internal-only projection")
        }
    }
}

internal fun SyncRecord.removed() = with(payload) {
    (hasRelationship() && relationship.stateValue == 1) ||
        (hasUserBlock() && !userBlock.isBlocked) || (hasFavoriteSnapshot() && !favoriteSnapshot.hasSnapshot())
}

private const val SCHEMA = 1
internal fun SnapshotManifest.validateFor(reset: ResetRequired) {
    valid(snapshotId == reset.snapshotId && generation == reset.generation &&
        baseUserSyncSequence == reset.baseUserSyncSequence && schemaVersion == SCHEMA &&
        capabilityProfile == "base" && rootDigest.size() == 32 && nextSyncToken.isNotEmpty() &&
        syncReceipt.isNotEmpty() && expiresAtMs > System.currentTimeMillis() && pageCount in 0..4096 &&
        totalItems in pageCount.toLong()..minOf(1_000_000L, pageCount * 500L) &&
        totalBytes in pageCount.toLong()..minOf(256L * 1024 * 1024, pageCount * 61440L))
}

internal fun ByteString.hex() = toByteArray().joinToString("") { "%02x".format(it) }
private fun digest(bytes: ByteArray) = ByteString.copyFrom(MessageDigest.getInstance("SHA-256").digest(bytes))
private fun chain(vararg parts: Any) = digest(parts.joinToString("\u0000").encodeToByteArray()).hex()
internal fun SnapshotManifest.seed() = chain("IM-SNAPSHOT", SCHEMA, baseUserSyncSequence, capabilityProfile)

internal data class VerifiedPage(val records: List<SyncRecord>, val last: ProjectionKey, val hash: String)

internal fun SnapshotPage.verify(
    manifest: SnapshotManifest, index: Int, previous: String, priorKey: ProjectionKey?,
): VerifiedPage {
    valid(snapshotId == manifest.snapshotId && generation == manifest.generation &&
        rootDigest == manifest.rootDigest && pageIndex == index && itemCount in 1..500 &&
        payload.size() in 10..61440 && digest(payload.toByteArray()) == pageDigest)
    val input = payload.asReadOnlyByteBuffer()
    fun bytes(n: Int): ByteArray {
        valid(n in 0..input.remaining())
        return ByteArray(n).also { input.get(it) }
    }
    fun text(length: Int, max: Int): String {
        valid(length in 1..max)
        return bytes(length).decodeToString(throwOnInvalidSequence = true)
    }
    valid(input.int == 0x494d5350 && input.int == SCHEMA && input.short.toInt() == itemCount)
    var previousKey = priorKey
    val records = List(itemCount) {
        valid(input.hasRemaining())
        val kind = text(input.get().toInt() and 255, 64)
        valid(input.remaining() >= 2)
        val key = ProjectionKey(kind, text(input.short.toInt() and 65535, 512))
        valid(previousKey?.let { it < key } != false)
        previousKey = key
        valid(input.remaining() >= 28)
        val event = ByteString.copyFrom(bytes(16))
        val sequence = input.long
        val length = input.int
        valid(sequence in 1..manifest.baseUserSyncSequence && length in 1..45056)
        val record = SyncRecord.newBuilder().setSourceEventId(event).setUserSyncSequence(sequence)
            .setPayload(PersonalSyncPayload.parseFrom(bytes(length))).build()
        valid(record.key() == key && !record.removed())
        record
    }
    valid(!input.hasRemaining())
    val first = records.first().key()
    val last = records.last().key()
    fun SnapshotProjectionKind.keyName() = name.removePrefix("SNAPSHOT_PROJECTION_KIND_").lowercase()
    valid(first == ProjectionKey(firstProjectionKind.keyName(), firstEntityKey) &&
        last == ProjectionKey(lastProjectionKind.keyName(), lastEntityKey))
    return VerifiedPage(records, last, chain(previous, index, pageDigest.hex(), first.kind, first.entity,
        last.kind, last.entity, itemCount))
}
