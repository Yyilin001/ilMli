package com.composeim

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.composeim.client.*
import java.util.UUID
import kotlinx.collections.immutable.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

internal sealed interface InviteScreen {
    // The account-scoped controller survives configuration changes. Never save the
    // invite token or draft into the Activity bundle or share them across invites.
    class Input : InviteScreen {
        var text by mutableStateOf("")
        var invalid by mutableStateOf(false)
    }
    class Preview(val secret: InviteSecret, val details: InvitePreview? = null) : InviteScreen {
        var note by mutableStateOf("")
    }
    data class Manage(val room: UUID, val access: GroupAccess? = null, val revision: Long? = null, val links: ImmutableList<InviteLink> = persistentListOf(),
        val requests: ImmutableList<JoinRequest> = persistentListOf(), val cursor: String? = null,
        val seen: ImmutableSet<String> = persistentSetOf()) : InviteScreen {
        // Keep expansion only for this authorized list, never in the Activity bundle.
        var expanded by mutableStateOf(persistentSetOf<UUID>())
    }
}

internal data class InvitationState(val screen: InviteScreen? = null, val busy: Boolean = false,
    val pending: ImmutableList<InviteCommand> = persistentListOf(), val message: String? = null,
    val loadError: String? = null)

internal class InvitationController(private val api: Invitations, private val scope: CoroutineScope,
    private val refresh: () -> Unit, private val client: StateFlow<ClientState>) {
    private val current = MutableStateFlow(InvitationState())
    val state = current.asStateFlow()
    private var loading: Job? = null
    private var writing = false
    private var incoming: InviteSecret? = null

    init {
        scope.launch {
            client.map { snapshot -> snapshot.selected to snapshot.selected?.let { snapshot.groupAccess(it) } }
                .distinctUntilChanged().collect { (selected, access) ->
                    val screen = current.value.screen as? InviteScreen.Manage ?: return@collect
                    if (selected != screen.room) dismiss()
                    else if (access != screen.access) {
                        // Never carry invite secrets, applicants or a confirmation across a change of authority.
                        loading?.cancel()
                        val cleared = InviteScreen.Manage(screen.room, access)
                        current.update { it.copy(screen = cleared, busy = true, loadError = null) }
                        if (!writing) load(cleared)
                    }
                }
        }
    }

    fun isCurrent(screen: InviteScreen.Manage): Boolean =
        current.value.screen === screen && screen.access != null && screen.access == client.value.groupAccess(screen.room)

    fun restore() {
        scope.launch {
            try {
                val pending = api.pending()
                current.update { it.copy(pending = pending.toPersistentList()) }
                for (item in pending) {
                    try {
                        if (api.reconcile(item) is InviteResult.Saved) refresh()
                    } catch (e: CancellationException) { throw e } catch (_: Exception) { continue }
                }
                reload()
            } catch (e: CancellationException) { throw e } catch (_: Exception) {
                current.update { it.copy(message = "邀请记录暂时无法加载") }
            }
        }
    }

    private suspend fun reload() {
        val pending = api.pending().toPersistentList()
        current.update { it.copy(pending = pending) }
    }

    fun dismiss() {
        if (!writing) loading?.cancel()
        current.update { it.copy(screen = null, message = null, loadError = null) }
    }

    fun open(screen: InviteScreen) {
        if (writing) {
            if (screen is InviteScreen.Preview) incoming = screen.secret
            return
        }
        loading?.cancel()
        val next = if (screen is InviteScreen.Manage) {
            InviteScreen.Manage(screen.room, client.value.groupAccess(screen.room))
        } else screen
        current.update { it.copy(screen = next, message = null, loadError = null, busy = false) }
        // StateFlow can retain an equal, already empty management screen.
        current.value.screen?.let { if (it !is InviteScreen.Input) load(it) }
    }

    fun more(screen: InviteScreen.Manage) {
        if (!current.value.busy && screen.cursor != null && isCurrent(screen)) load(screen, more = true)
    }

    private fun load(screen: InviteScreen, more: Boolean = false) {
        if (screen is InviteScreen.Manage && !isCurrent(screen)) {
            current.update { it.copy(busy = false, loadError = "连接恢复后将重新核对邀请权限") }
            return
        }
        loading = scope.launch {
            current.update { it.copy(busy = true) }
            try {
                val updated = when (screen) {
                    is InviteScreen.Preview -> {
                        val details = api.preview(screen.secret)
                        InviteScreen.Preview(screen.secret, details).also {
                            if (details.invite == screen.details?.invite && !details.member &&
                                details.status == screen.details.status) it.note = screen.note
                        }
                    }
                    is InviteScreen.Manage -> {
                        val revision = if (more) screen.revision else api.revision(screen.room)
                        check(checkNotNull(revision) >= checkNotNull(screen.access).membership)
                        val links = if (more) screen.links else api.links(screen.room).toPersistentList()
                        val page = api.requests(screen.room, if (more) screen.cursor else null)
                        val rows = if (more) screen.requests + page.requests else page.requests
                        val seen = if (more) screen.seen.toPersistentSet().add(checkNotNull(screen.cursor)) else persistentSetOf()
                        check(rows.distinctBy { it.id }.size == rows.size && page.next !in seen)
                        screen.copy(revision = revision, links = links, requests = rows.toPersistentList(), cursor = page.next, seen = seen)
                    }
                    is InviteScreen.Input -> screen
                }
                ensureActive()
                if (screen is InviteScreen.Manage && !isCurrent(screen)) return@launch
                if (current.value.screen === screen) current.update { it.copy(screen = updated, busy = false, loadError = null) }
            } catch (e: CancellationException) { throw e } catch (e: Exception) {
                ensureActive()
                if (current.value.screen !== screen) return@launch
                val cleared = if (e is AccountFailure && e.status in listOf(401, 403, 404, 410)) {
                    when (screen) {
                        is InviteScreen.Manage -> InviteScreen.Manage(screen.room, screen.access)
                        is InviteScreen.Preview -> InviteScreen.Preview(screen.secret)
                        is InviteScreen.Input -> screen
                    }
                } else screen
                current.update { it.copy(screen = cleared, busy = false, loadError = when {
                    e is AccountFailure && e.status == 403 -> if (screen is InviteScreen.Manage)
                        "当前账号没有邀请管理权限" else "当前账号无法查看该邀请"
                    e is AccountFailure && e.status in listOf(404, 410) -> "邀请已失效或群聊不存在"
                    else -> "暂时无法加载邀请，请刷新重试"
                }) }
            }
        }
    }

    fun submit(command: InviteCommand, secret: InviteSecret? = null, queryOnly: Boolean = false, close: Boolean = false) {
        if (writing || current.value.busy) return
        if (!queryOnly && !close && command.action.revision != null) {
            val screen = current.value.screen as? InviteScreen.Manage ?: return
            if (!isCurrent(screen) || screen.room != command.room || screen.revision != command.action.revision) return
        }
        writing = true
        scope.launch {
            current.update { it.copy(busy = true, message = null, loadError = null) }
            try {
                try {
                    val result = if (queryOnly || close) api.reconcile(command, closeIfAbsent = close) else api.apply(command, secret)
                    if (result is InviteResult.Saved) refresh()
                    current.update { it.copy(message = when (result) {
                        is InviteResult.Saved -> when (command.action) {
                            is InviteAction.Create -> "邀请已创建"
                            is InviteAction.Revoke -> "邀请已撤销"
                            is InviteAction.Submit -> "已提交入群申请"
                            is InviteAction.Cancel -> "已撤销入群申请"
                            is InviteAction.Decide -> "已处理入群申请"
                        }
                        is InviteResult.Rejected -> if (result.reason == "closed") "已结束未执行的操作"
                            else "操作未生效，请确认权限、邀请有效期和最新成员状态"
                        InviteResult.Pending -> "操作待确认，请核对原操作"
                    }) }
                } catch (e: CancellationException) { throw e } catch (_: Exception) {
                    current.update { it.copy(message = "未能确认操作结果，请核对原操作") }
                }
                // Keep actions disabled until pending commands and the latest membership have
                // been reconciled. An access change during reload replaces the screen to load.
                try { reload() } catch (e: CancellationException) { throw e } catch (_: Exception) {
                    current.update { it.copy(message = "待确认记录暂时无法加载") }
                }
            } finally {
                writing = false
            }
            val next = incoming
            incoming = null
            val screen = current.value.screen
            when {
                next != null -> open(InviteScreen.Preview(next))
                screen == null || screen is InviteScreen.Input -> current.update { it.copy(busy = false) }
                else -> load(screen)
            }
        }
    }
}
