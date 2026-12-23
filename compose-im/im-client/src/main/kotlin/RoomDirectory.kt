package com.composeim.client

import com.composeim.network.RealtimeSession
import com.composeim.network.ServerFailure
import com.composeim.protocol.InvalidFrame
import com.composeim.protocol.wireBytes
import com.composeim.protocol.wireUuid
import com.composeim.protocol.generated.*
import com.composeim.protocol.generated.Envelope.BodyCase
import java.io.IOException
import java.util.UUID

enum class ConversationKind { DIRECT, GROUP }
data class DirectoryEntry(val room: UUID, val kind: ConversationKind, val membership: Long, val ownerEpoch: Long)
data class ConversationPreview(
    val message: UUID, val sender: UUID, val sequence: Long, val revision: Long,
    val text: String, val mediaCount: Int, val createdAtMillis: Long,
)
sealed interface ConversationStatus {
    data class Ready(
        val head: Long, val trimmed: Long, val readThrough: Long, val latestOwn: Long, val unreadCount: Int,
        val preview: ConversationPreview?,
    ) : ConversationStatus
    data class Retry(val afterSeconds: Long) : ConversationStatus
    data object Unavailable : ConversationStatus
}

class RoomDirectory(private val session: RealtimeSession) {
    suspend fun subscribe(): UUID {
        val request = Envelope.newBuilder().setAccountRoomChangesStart(AccountRoomChangesStart.getDefaultInstance())
        return session.request(request.build(), BodyCase.ACCOUNT_ROOM_CHANGES_READY)
            .accountRoomChangesReady.connectionEpoch.wireUuid()
    }

    suspend fun list(pageSize: Int = 100): List<DirectoryEntry> {
        require(pageSize in 1..100)
        repeat(3) {
            try {
                return scan(pageSize)
            } catch (e: ServerFailure) {
                if (e.code != "ROOM_DIRECTORY_RESET_REQUIRED") throw e
            } catch (_: TopologyChange) {
                // The old cursor cannot be reused in a different generation.
            }
        }
        throw IOException("Room directory changed during scan")
    }

    private class TopologyChange : IOException()

    private suspend fun scan(size: Int): List<DirectoryEntry> {
        var cursor = ""
        var generation: String? = null
        val seen = hashSetOf<String>()
        val entries = linkedMapOf<UUID, DirectoryEntry>()
        do {
            valid(seen.add(cursor))
            val query = UserRoomDirectoryList.newBuilder().setCursor(cursor).setPageSize(size)
            val page = session.request(Envelope.newBuilder().setUserRoomDirectoryList(query).build(),
                BodyCase.USER_ROOM_DIRECTORY_PAGE).userRoomDirectoryPage
            valid(page.roomsCount <= size && page.topologyGeneration.encodeToByteArray().size in 1..128 &&
                page.nextCursor.encodeToByteArray().size <= 2048)
            if (generation != null && generation != page.topologyGeneration) throw TopologyChange()
            generation = page.topologyGeneration
            for (record in page.roomsList) {
                val id = record.roomId.wireUuid()
                valid(id !in entries && record.ownerEpoch >= 0 && record.viewerMembershipRevision >= 0)
                val kind = when (record.roomKindValue) {
                    1 -> ConversationKind.DIRECT
                    2 -> ConversationKind.GROUP
                    else -> throw InvalidFrame("Unknown room type")
                }
                entries[id] = DirectoryEntry(id, kind, record.viewerMembershipRevision, record.ownerEpoch)
            }
            cursor = page.nextCursor
        } while (cursor.isNotEmpty())
        return entries.values.toList()
    }

    suspend fun status(entries: List<DirectoryEntry>): Map<UUID, ConversationStatus> {
        require(entries.map { it.room }.toSet().size == entries.size)
        val result = linkedMapOf<UUID, ConversationStatus>()
        for (group in entries.chunked(100)) {
            val ids = group.map { it.room.wireBytes() }
            val stateRequest = RoomSyncStateBatch.newBuilder().addAllRoomIds(ids)
            val state = session.request(Envelope.newBuilder().setRoomSyncStateBatch(stateRequest).build(),
                BodyCase.ROOM_SYNC_STATE_BATCH_RESULT).roomSyncStateBatchResult
            val previewRequest = RoomLatestVisibleBatch.newBuilder().addAllRoomIds(ids)
            val preview = session.request(Envelope.newBuilder().setRoomLatestVisibleBatch(previewRequest).build(),
                BodyCase.ROOM_LATEST_VISIBLE_BATCH_RESULT).roomLatestVisibleBatchResult
            val states = state.roomsList.associateBy { it.roomId.wireUuid() }
            val previews = preview.roomsList.associateBy { it.roomId.wireUuid() }
            valid(state.roomsCount == ids.size && preview.roomsCount == ids.size &&
                states.keys == group.map { it.room }.toSet() && previews.keys == states.keys)
            for (entry in group) {
                result[entry.room] = combine(entry, states.getValue(entry.room), previews.getValue(entry.room))
            }
        }
        return result
    }

    private fun combine(entry: DirectoryEntry, progress: RoomSyncStateResult, visible: RoomLatestVisibleResult): ConversationStatus {
        if (progress.hasUnavailable() || visible.hasUnavailable()) return ConversationStatus.Unavailable
        if (progress.hasRetry() || visible.hasRetry()) return ConversationStatus.Retry(maxOf(
            progress.retry.retryAfterSeconds.toUInt().toLong(), visible.retry.retryAfterSeconds.toUInt().toLong()))
        valid(progress.hasState() && visible.hasSnapshot())
        val snapshot = visible.snapshot
        with(progress.state) {
            valid(roomId.wireUuid() == entry.room && ownerEpoch >= 0 && viewerMembershipRevision >= 0 &&
                trimmedThrough in 0..head && readThrough in 0..head && latestOwnMessageSequence in 0..head &&
                unreadCount in 0..500 && unreadCount <= head - readThrough - (if (latestOwnMessageSequence > readThrough) 1 else 0))
            if (entry.membership != viewerMembershipRevision || entry.ownerEpoch != ownerEpoch ||
                snapshot.viewerMembershipRevision != viewerMembershipRevision ||
                snapshot.ownerEpoch != ownerEpoch || snapshot.head != head) return ConversationStatus.Retry(0)
            val preview = if (!snapshot.hasLatest()) null else with(snapshot.latest) {
                valid(roomSequence in 1..head && messageRevision > 0 && mediaCount >= 0 && createdAtMs > 0)
                ConversationPreview(messageId.wireUuid(), senderUserId.wireUuid(), roomSequence, messageRevision,
                    preview, mediaCount, createdAtMs)
            }
            return ConversationStatus.Ready(head, trimmedThrough, readThrough, latestOwnMessageSequence, unreadCount.toInt(), preview)
        }
    }
}
