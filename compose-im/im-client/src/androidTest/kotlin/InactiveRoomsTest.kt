package com.composeim.client

import android.os.SystemClock
import com.composeim.network.ServerFailure
import java.util.UUID
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.*
import org.junit.Test

class InactiveRoomsTest {
    private val updates = Channel<List<Conversation>>(Channel.CONFLATED)
    private val active = MutableStateFlow<UUID?>(null)
    private val recent = UUID.randomUUID()
    private val older = UUID.randomUUID()
    private fun ready(room: UUID, head: Long = 2) = Conversation(
        DirectoryEntry(room, ConversationKind.DIRECT, 0, 1),
        ConversationStatus.Ready(head, 0, 0, 0, 1, null), ConversationDetails())

    @Test fun onlyReadyRoomsRotateAndForegroundTakesPriority() = runBlocking<Unit> {
        val already = UUID.randomUUID()
        val denied = UUID.randomUUID()
        val absent = UUID.randomUUID()
        val calls = mutableListOf<UUID>()
        updates.send(listOf(ready(older), ready(already), ready(recent),
            ready(denied).copy(status = ConversationStatus.Unavailable),
            ready(UUID.randomUUID()).copy(details = ConversationDetails(groupRevoked = true))))
        withTimeout(5_000) {
            recoverInactiveRooms(updates, active, { mapOf(already to 2L) }, { mapOf(absent to 9L, recent to 2L) }) {
                calls.add(it)
                if (calls.size == 2) active.value = recent
                if (calls.size == 3) updates.close()
                calls.count { id -> id == it }.toLong()
            }
        }
        assertEquals(listOf(recent, older, older), calls)
    }

    @Test fun newerDirectoryRemovesPendingWorkBetweenPages() = runBlocking<Unit> {
        val calls = mutableListOf<UUID>()
        updates.send(listOf(ready(recent), ready(older)))
        withTimeout(5_000) {
            recoverInactiveRooms(updates, active, { emptyMap() }, { emptyMap() }) {
                calls.add(it)
                if (calls.size == 1) updates.send(listOf(ready(older)))
                else updates.close()
                1L
            }
        }
        assertEquals(listOf(recent, older), calls)
    }

    @Test fun retryDelaySurvivesDirectoryWakeupWithoutBlockingOtherRooms() = runBlocking<Unit> {
        val calls = mutableListOf<UUID>()
        val cursors = mutableMapOf<UUID, Long>()
        val rooms = listOf(ready(recent), ready(older))
        updates.send(rooms)
        var failedAt = 0L
        withTimeout(6_000) {
            recoverInactiveRooms(updates, active, { cursors }, { emptyMap() }) { room ->
                calls.add(room)
                if (calls.size == 1) {
                    failedAt = SystemClock.elapsedRealtime()
                    updates.send(listOf(ready(older)))
                    throw ServerFailure("UNAVAILABLE", true, 1L, 0uL)
                }
                if (room == older) updates.send(rooms)
                if (room == recent) {
                    assertTrue(SystemClock.elapsedRealtime() - failedAt >= 1_000)
                    updates.close()
                }
                cursors[room] = 2L
                2L
            }
        }
        assertEquals(listOf(recent, older, recent), calls)
    }
}
