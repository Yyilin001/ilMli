package com.composeim

import com.composeim.client.*
import java.util.UUID
import kotlinx.collections.immutable.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

internal data class CreationForm(
    val visible: Boolean = false, val title: String = "", val handles: String = "",
    val chosen: PersistentSet<UUID> = persistentSetOf(), val pending: PendingGroupCreation? = null,
    val busy: Boolean = false, val feedback: String? = null,
)

internal class GroupCreator(
    private val scope: CoroutineScope, client: AccountClient, private val id: Identity,
    private val feed: MessagingClient, private val enter: (UUID) -> Unit, private val notify: (String) -> Unit,
) {
    private val api = client.groupCreations(id)
    private val profiles = client.profiles(id)
    private val lock = Mutex()
    private val form = MutableStateFlow(CreationForm())
    val state = form.asStateFlow()

    init {
        scope.launch {
            feed.state.map { it.online }.distinctUntilChanged().collect { online ->
                reconcile { if (online && it != null) resolve(it) }
            }
        }
    }

    fun show() = form.update { it.copy(visible = true) }
    fun dismiss() = form.update {
        if (it.pending != null || it.busy) it.copy(visible = false) else CreationForm()
    }
    fun edit(title: String = state.value.title, handles: String = state.value.handles,
        chosen: PersistentSet<UUID> = state.value.chosen) = form.update {
        if (it.busy || it.pending != null) it else it.copy(title = title, handles = handles, chosen = chosen, feedback = null)
    }

    fun submit(openOnSuccess: Boolean = false) {
        if (state.value.busy) return
        val original = state.value
        form.update { it.copy(busy = true, feedback = null) }
        scope.launch {
            reconcile { pending ->
                if (original.pending != null && original.pending.command.operation != pending?.command?.operation) return@reconcile
                if (pending != null) return@reconcile resolve(pending, openOnSuccess)
                val draft = form.value
                val handles = draft.handles.trim().split(Regex("[\\s,，]+")).filter(String::isNotEmpty)
                    .map { it.removePrefix("@").lowercase() }
                fun invalid(message: String) = form.update { it.copy(feedback = message) }
                if (handles.any { !it.matches(Regex("[a-z0-9_]{3,32}")) }) return@reconcile invalid("请输入有效的公开 ID")
                val members = draft.chosen.toMutableSet()
                if (handles.toSet().size != handles.size) return@reconcile invalid("成员公开 ID 不能重复")
                for (handle in handles) {
                    val user = try { profiles.resolve(handle).current?.id } catch (error: AccountFailure) {
                        if (error.status != 404) throw error
                        null
                    } ?: return@reconcile invalid("未找到 @$handle，请检查公开 ID")
                    if (user == id.user) return@reconcile invalid("你会自动加入群聊，无需添加自己")
                    if (!members.add(user)) return@reconcile invalid("@$handle 已在成员列表中")
                }
                val command = try { GroupCreation(id.user, draft.title, members) }
                    catch (_: IllegalArgumentException) { return@reconcile invalid("请检查群名和成员数量") }
                if (!form.value.visible && !openOnSuccess) return@reconcile
                api.enqueue(command)
                val saved = checkNotNull(api.pending())
                form.update { it.copy(pending = saved) }
                if (feed.state.value.online) resolve(saved, openOnSuccess)
            }
        }
    }

    fun cancel() {
        val operation = state.value.pending?.command?.operation ?: return
        scope.launch {
            try {
                api.cancel(operation)
                reconcile { if (it != null && feed.state.value.online) resolve(it) }
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { notify("未能保存取消请求，请重试") }
        }
    }

    private suspend fun reconcile(block: suspend (PendingGroupCreation?) -> Unit) = lock.withLock {
        try {
            val pending = api.pending()
            form.update { it.copy(pending = pending, busy = it.busy || pending != null) }
            block(pending)
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) {
            form.update { it.copy(feedback = if (it.pending != null) "建群结果待确认，请稍后继续核对" else "暂时无法创建群聊，请稍后重试") }
        } finally { form.update { it.copy(busy = false) } }
    }

    private suspend fun resolve(work: PendingGroupCreation, openOnSuccess: Boolean = false) {
        val room = try { api.resume(work.command.operation) }
        catch (error: GroupCreationRejected) {
            val message = when (error.reason) {
                "closed" -> if (work.cancelling) "已取消建群" else "建群请求已过期"
                "submissionExpired" -> "建群请求已过期"
                "invalidAudience" -> "无法添加这些成员，请检查成员列表"
                "fingerprintConflict" -> "建群操作编号冲突，无法确认结果"
                else -> "当前无法创建群聊"
            }
            val remaining = api.pending()
            form.update { it.copy(pending = remaining, feedback = message) }
            if (!form.value.visible) notify(message)
            return
        }
        val showRoom = openOnSuccess || form.value.visible
        form.value = CreationForm()
        feed.refresh()
        if (showRoom) enter(room) else notify("群聊已创建，可在消息列表中查看")
    }
}
