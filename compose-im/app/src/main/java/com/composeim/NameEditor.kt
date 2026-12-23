package com.composeim

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

internal data class NameEditor(
    val base: NameBaseline, val text: String = base.name.orEmpty(), val pending: PendingName? = null,
    val busy: Boolean = false, val refreshed: Boolean = false, val error: String? = null,
    val session: UUID = UUID.randomUUID()
) {
    val editable get() = !busy && pending?.active != true
    val canSave get() = editable && (pending == null || refreshed) && isValidProfileNameEdit(text)
}

internal class NameEditorController(
    private val api: NameEdits, private val scope: CoroutineScope, private val state: MutableStateFlow<ClientState>,
    private val refreshContacts: () -> Unit
) {
    private val lock = Mutex()
    private var opening: Job? = null
    private val scheduled = mutableMapOf<UUID, Job>()
    private val backoffSeconds = listOf(5L, 15L, 60L, 120L)

    fun open(target: NameTarget) {
        opening?.cancel()
        opening = scope.launch {
            try {
                lock.withLock {
                    val pending = api.pending(target).singleOrNull()
                    val base = pending?.baseline ?: api.read(target)
                    ensureActive()
                    val editor = NameEditor(base, if (pending == null) base.name.orEmpty() else pending.draft, pending)
                    state.update { if (it.id?.user == base.owner && (target.kind != NameKind.NICKNAME ||
                        it.roster?.room == target.id)) it.copy(nameEditor = editor) else it }
                }
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { state.update { it.copy(notice = "无法读取名称，请重试") } }
        }
    }

    private fun display(editor: NameEditor, next: NameEditor?) {
        state.update { if (it.nameEditor?.session == editor.session) it.copy(nameEditor = next) else it }
    }

    fun edit(text: String) {
        state.update { state ->
            val editor = state.nameEditor
            if (editor?.editable == true) state.copy(nameEditor = editor.copy(text = text, error = null)) else state
        }
    }

    fun dismiss(editor: NameEditor) = display(editor, null)

    private fun run(editor: NameEditor, work: suspend () -> Unit) {
        if (editor.busy || state.value.nameEditor != editor) return
        display(editor, editor.copy(busy = true, error = null))
        scope.launch {
            try {
                lock.withLock { work() }
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) {
                display(editor, editor.copy(error = "操作未完成，已保留输入，请重试。"))
            }
        }
    }

    fun refresh(editor: NameEditor) = run(editor) {
        val latest = api.read(editor.base.target)
        display(editor, editor.copy(base = latest, refreshed = true, error = null))
    }

    fun discard(editor: NameEditor) = run(editor) {
        val pending = checkNotNull(editor.pending)
        check(!pending.active && api.discard(pending))
        dismiss(editor)
    }

    fun save(editor: NameEditor) {
        if (!editor.canSave) return
        run(editor) {
            val operation = api.enqueue(editor.base, editor.text, editor.pending?.operation)
            display(editor, editor.copy(busy = true, pending = operation, refreshed = false))
            submit(operation, retry = false)
        }
    }

    fun retry(editor: NameEditor, close: Boolean) = run(editor) {
        submit(checkNotNull(editor.pending), retry = true, close = close)
    }

    suspend fun resume() {
        for (edit in api.pending().filter { it.active }) {
            lock.withLock {
                if (api.pending(edit.baseline.target).singleOrNull() == edit) submit(edit, retry = true)
            }
        }
    }

    // HTTP can fail while the realtime connection stays online. Recheck the same
    // operation after backoff, never a replacement created from a newer baseline.
    private fun schedule(pending: PendingName, failure: Exception, attempt: Int) {
        if (!pending.active || attempt >= backoffSeconds.size || !state.value.online) return
        val wait = when (failure) {
            is java.io.IOException -> backoffSeconds[attempt]
            is AccountFailure -> {
                if (failure.status !in 500..599 && failure.status != 429) return
                maxOf(backoffSeconds[attempt], failure.retryAfterSeconds ?: 0)
            }
            else -> return
        }
        scheduled[pending.operation] = scope.launch {
            delay(wait.coerceAtMost(Long.MAX_VALUE / 1000) * 1000)
            try {
                lock.withLock {
                    scheduled.remove(pending.operation)
                    if (state.value.online && api.pending(pending.baseline.target).singleOrNull() == pending)
                        submit(pending, retry = true, attempt = attempt + 1)
                }
            } catch (e: CancellationException) { throw e }
            catch (_: Exception) { showPending(pending) }
        }
    }

    private suspend fun submit(operation: PendingName, retry: Boolean, close: Boolean = false, attempt: Int = 0) {
        scheduled.remove(operation.operation)?.cancel()
        val saved = try {
            api.execute(operation, retry, close)
        } catch (e: CancellationException) { throw e }
        catch (failure: Exception) {
            val pending = api.pending(operation.baseline.target).singleOrNull() ?: operation
            schedule(pending, failure, attempt)
            showPending(pending)
            return
        }
        if (saved == null) {
            val pending = api.pending(operation.baseline.target).singleOrNull()
            if (pending != null) return showPending(pending)
        }
        currentCoroutineContext().ensureActive()
        state.update { current ->
            val matching = current.nameEditor?.pending?.operation == operation.operation
            val nickname = if (saved != null && saved.target.kind == NameKind.NICKNAME &&
                current.roster?.room == saved.target.id && (current.nickname?.revision ?: 0) <= (saved.revision ?: 0))
                NicknameSnapshot(saved.owner, saved.target.id, saved.revision, saved.name)
            else current.nickname
            current.copy(nameEditor = current.nameEditor.takeUnless { matching }, nickname = nickname)
        }
        if (saved?.target?.kind == NameKind.ALIAS) refreshContacts()
    }

    private fun showPending(pending: PendingName) {
        state.update { current ->
            val editor = current.nameEditor
            if (editor?.pending?.operation == pending.operation)
                current.copy(nameEditor = editor.copy(pending = pending, busy = false, refreshed = false, error = null))
            else current.copy(notice = "名称修改待确认，请重新打开编辑器查看")
        }
    }
}

@Composable
internal fun NameDialog(editor: NameEditor, controller: NameEditorController) {
    val pending = editor.pending
    val status = when {
        editor.busy -> "正在处理，请稍候"
        editor.error != null -> editor.error
        editor.refreshed -> "服务器最新值为「${editor.base.name ?: "未设置"}」，确认后可重新保存。"
        pending?.phase == NamePhase.CONFLICT -> "其他设备已修改名称，请先读取最新值。"
        pending?.phase == NamePhase.EXPIRED -> "修改已超时，已保留输入。请读取最新值后重试。"
        pending?.phase == NamePhase.REJECTED -> "服务器未接受修改，请读取最新值后重试。"
        pending?.phase == NamePhase.CLOSING -> "正在确认原操作能否关闭。"
        pending != null -> "已保存在本机，联网后将继续确认。"
        else -> null
    }
    val title = if (editor.base.target.kind == NameKind.ALIAS) "备注名" else "群昵称"
    AlertDialog(onDismissRequest = { controller.dismiss(editor) }, title = { Text("$title（留空清除）") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                val invalid = !isValidProfileNameEdit(editor.text)
                OutlinedTextField(editor.text, controller::edit, Modifier.testTag("edit-value"), singleLine = true,
                    readOnly = !editor.editable, isError = invalid, label = { Text(title) },
                    supportingText = if (invalid) {{ Text("名称最多 80 字节，不能含控制字符") }} else null)
                if (status != null) Text(status)
                if (pending != null && !editor.busy) {
                    if (pending.active) {
                        if (pending.phase != NamePhase.CLOSING)
                            TextButton({ controller.retry(editor, true) }) { Text("尝试关闭原操作") }
                    } else {
                        TextButton({ controller.refresh(editor) }) { Text("读取最新值（保留输入）") }
                        TextButton({ controller.discard(editor) }) { Text("放弃原修改") }
                    }
                }
            }
        },
        confirmButton = {
            if (pending?.active == true) TextButton({ controller.retry(editor, false) }, enabled = !editor.busy) { Text("继续确认") }
            else TextButton({ controller.save(editor) }, enabled = editor.canSave) { Text("保存") }
        },
        dismissButton = { TextButton({ controller.dismiss(editor) }) { Text(if (pending == null && !editor.busy) "取消" else "完成") } })
}
