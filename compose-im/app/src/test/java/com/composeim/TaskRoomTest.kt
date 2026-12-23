package com.composeim

import androidx.lifecycle.SavedStateHandle
import com.composeim.client.Identity
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class TaskRoomTest {
    private val viewer = Identity(UUID.randomUUID(), UUID.randomUUID())
    private val room = UUID.randomUUID()

    @Test fun backClearsTheRestoredConversation() {
        val task = SavedStateHandle()
        task.saveChat(viewer, room)
        assertEquals(room, task.restoreChat(viewer))
        task.saveChat(viewer, null)
        assertNull(task.restoreChat(viewer))
    }

    @Test fun malformedLaunchExtrasCannotRestoreARoom() {
        for (invalid in listOf("wrong type", arrayListOf(viewer.user.toString(), viewer.device.toString(), "bad-id"))) {
            val task = SavedStateHandle(mapOf("chat" to invalid))
            assertNull(task.restoreChat(viewer))
            assertFalse(task.contains("chat"))
        }
    }

    @Test fun switchingUserDeviceOrSigningOutInvalidatesTheRoute() {
        for (other in listOf(null, viewer.copy(user = UUID.randomUUID()), viewer.copy(device = UUID.randomUUID()))) {
            val task = SavedStateHandle()
            task.saveChat(viewer, room)
            assertNull(task.restoreChat(other))
            assertNull(task.restoreChat(viewer))
        }
    }
}
