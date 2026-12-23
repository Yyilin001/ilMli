package com.composeim

import android.graphics.Bitmap
import android.os.SystemClock
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.composeim.client.*
import com.composeim.media.ImImageRequest
import com.composeim.media.rememberImBitmap
import kotlinx.coroutines.*

internal class GroupPhoto(val view: GroupAvatarView, val pending: AvatarCommand?)

@Composable
internal fun GroupPhotoView(
    conversation: Conversation,
    state: ClientState,
    model: NativeModel,
    manage: Boolean = false,
    size: androidx.compose.ui.unit.Dp = 46.dp,
) {
    val room = conversation.entry.room
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val online = state.online && conversation.status is ConversationStatus.Ready
    val snapshot = key(state.id, room, conversation.entry.membership, online, state.avatarVersion, if (manage) state.roster?.revision else null) {
        produceState<GroupPhoto?>(null, lifecycle) {
            if (!online) return@produceState
            lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
                try {
                    var attempts = 0
                    while (isActive) {
                        var retryDelayMs: Long? = null
                        val next = try {
                            model.groupPhoto(room, manage)
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (failure: AccountFailure) {
                            if (failure.status == 429) {
                                retryDelayMs = ((failure.retryAfterSeconds ?: 2).coerceIn(1, 65) * 1000L) + 200L
                            }
                            null
                        } catch (_: Exception) {
                            null
                        }
                        if (next == null) {
                            attempts++
                            if (manage && attempts > 2) break
                            val backoff = retryDelayMs
                                ?: (1000L * (1 shl minOf(attempts - 1, 4))).coerceAtMost(15000L)
                            delay(backoff)
                            continue
                        }
                        attempts = 0
                        value = next
                        delay((next.view.untilElapsed - SystemClock.elapsedRealtime()).coerceAtLeast(1))
                    }
                } finally { value = null }
            }
        }.value
    }
    // A slow or failed image transfer must not hide authorized management actions.
    val accountId = state.id?.user
    val groupAvatarRequest = remember(accountId, snapshot?.view) {
        val view = snapshot?.view ?: return@remember null
        val mediaId = view.media ?: return@remember null
        val uid = accountId ?: return@remember null
        ImImageRequest.GroupAvatar(
            accountId = uid,
            roomId = view.room,
            mediaId = mediaId,
            revision = view.revision,
            view = view,
        )
    }
    val bitmap = rememberImBitmap(
        model,
        groupAvatarRequest,
        retryKey = (snapshot?.view?.untilElapsed ?: 0L) to online,
    )
    if (!manage) {
        Avatar(conversation.title(), bitmap, size = size, directory = true)
        return
    }
    var removing by remember(room) { mutableStateOf<GroupAvatarView?>(null) }
    var closing by remember(room) { mutableStateOf<AvatarCommand?>(null) }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Avatar(conversation.title(), bitmap)
        val canEdit = snapshot?.view?.canManage == true && snapshot.pending == null && state.savingAvatar == null
        key(room) {
            AvatarPicker(if (canEdit) "更换群头像" else null, canEdit, snapshot?.view?.revision ?: 0) { revision, bytes ->
                if (snapshot != null && canEdit && snapshot.view.revision == revision)
                    model.changeGroupPhoto(snapshot.view, bytes)
                else model.notice("群头像或权限已变化，请重试")
            }
        }
        when {
            state.savingAvatar == room -> Text("正在更新群头像")
            snapshot == null -> TextButton({ model.retryMembers(room) }, enabled = online) { Text("刷新群头像") }
            snapshot.pending != null -> {
                TextButton({ model.changeGroupPhoto(snapshot.view, null, snapshot.pending) }) { Text("核对结果") }
                TextButton({ closing = snapshot.pending }) { Text("结束操作") }
            }
            snapshot.view.canManage && state.savingAvatar == null -> {
                if (snapshot.view.media != null) TextButton({ removing = snapshot.view }) { Text("移除") }
            }
        }
    }
    removing?.let { baseline ->
        ConfirmDialog("移除群头像", "恢复群聊默认头像？", { removing = null }) {
            model.changeGroupPhoto(baseline, null)
        }
    }
    closing?.let { pending ->
        if (snapshot != null) ConfirmDialog("结束头像操作", "如果尚未生效，将结束这次头像更新。", { closing = null }) {
            model.changeGroupPhoto(snapshot.view, null, pending, close = true)
        }
    }
}
