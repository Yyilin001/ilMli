package com.composeim

import androidx.lifecycle.SavedStateHandle
import com.composeim.client.Identity
import java.util.UUID

// The task can outlive both the account session and the Activity's ViewModel.
internal fun SavedStateHandle.saveChat(viewer: Identity?, room: UUID?) {
    if (room == null || viewer == null) remove<Any>("chat")
    else set("chat", arrayListOf(viewer.user.toString(), viewer.device.toString(), room.toString()))
}

internal fun SavedStateHandle.restoreChat(viewer: Identity?): UUID? {
    val saved = get<Any>("chat") as? List<*>
    if (viewer != null && saved?.size == 3 && saved[0] == viewer.user.toString() &&
        saved[1] == viewer.device.toString()) {
        val room = saved[2] as? String
        if (room != null) runCatching { UUID.fromString(room) }.getOrNull()?.let { return it }
    }
    remove<Any>("chat")
    return null
}
