package com.composeim

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.composeim.client.ContactAction
import java.text.Normalizer
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive

internal fun String.contactKey() = Normalizer.normalize(trim(), Normalizer.Form.NFKC).lowercase()

internal fun ContactRow.matchesContact(query: String): Boolean {
    if (query.isEmpty()) return true
    val profile = display?.profile ?: return false
    return display.name?.contactKey()?.contains(query) == true ||
        profile.displayName?.contactKey()?.contains(query) == true ||
        profile.handle?.let { "@$it".contactKey().contains(query) } == true
}

@Composable
internal fun FriendLookup(model: NativeModel, ownHandle: String?, inCall: Boolean, initial: String,
    incoming: Int, requests: () -> Unit, dismiss: () -> Unit) {
    var handle by rememberSaveable { mutableStateOf(if (initial.isEmpty()) "" else "@$initial") }
    var resolveOnOpen by rememberSaveable { mutableStateOf(initial.isNotEmpty()) }
    var request by remember { mutableStateOf<String?>(null) }
    var candidate by remember { mutableStateOf<FriendCandidate?>(null) }
    var feedback by remember { mutableStateOf<String?>(null) }
    fun reset() {
        request = null
        candidate = null
        feedback = null
    }
    fun edit(value: String) {
        reset()
        handle = value
    }
    LifecycleResumeEffect(Unit) { onPauseOrDispose { reset() } }
    LaunchedEffect(Unit) {
        if (resolveOnOpen) {
            resolveOnOpen = false
            request = handle
        }
    }
    LaunchedEffect(request) {
        val input = request ?: return@LaunchedEffect
        val result = try {
            model.resolveFriend(input)
        } catch (cancel: CancellationException) {
            throw cancel
        } catch (_: NativeModel.SelfLookup) {
            ensureActive()
            request = null
            feedback = "不能添加自己为好友"
            return@LaunchedEffect
        } catch (_: Exception) { null }
        ensureActive()
        if (input != request) return@LaunchedEffect
        if (result == null) {
            request = null
            feedback = "无法找到此用户或当前无法添加"
            return@LaunchedEffect
        }
        candidate = result
        delay(result.lookup.remainingMillis)
        candidate = null
        request = null
        feedback = "查找结果已过期，请重新查找"
    }
    var withdrawing by remember(candidate) { mutableStateOf(false) }
    val selected = candidate
    val user = selected?.lookup?.current
    if (withdrawing && user != null) {
        ConfirmDialog("撤销好友申请", "撤销发给 ${user.displayName} 的好友申请？", { withdrawing = false }) {
            model.manage(user.id, ContactAction.REMOVE, withdraw = true)
            dismiss()
        }
    }
    val loading = request != null && selected == null && feedback == null
    fun search(focus: FocusManager) {
        focus.clearFocus()
        if (handle.isBlank() || request != null) return
        feedback = null
        request = handle
    }
    val palette = currentImPalette()
    AlertDialog(
        onDismissRequest = dismiss,
        containerColor = palette.elevatedSurface,
        titleContentColor = palette.ink,
        textContentColor = palette.ink,
        title = { Text("添加好友", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold) },
        text = {
            val focus = LocalFocusManager.current
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    handle,
                    ::edit,
                    Modifier.fillMaxWidth().testTag("friend-id"),
                    label = { Text("公开 ID") },
                    singleLine = true,
                    shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedContainerColor = palette.fieldFocusedSurface,
                        unfocusedContainerColor = palette.fieldSurface,
                        focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                        unfocusedBorderColor = palette.hairline,
                    ),
                    trailingIcon = {
                        if (handle.isNotEmpty()) IconButton({ edit("") }) {
                            Icon(Icons.Default.Close, "清除输入")
                        }
                    },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search, autoCorrectEnabled = false),
                    keyboardActions = KeyboardActions(onSearch = { search(focus) }),
                )
                if (handle.isEmpty()) {
                    if (incoming > 0) Surface(
                        onClick = requests,
                        modifier = Modifier.fillMaxWidth(),
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        color = palette.fieldSurface,
                        border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
                    ) {
                        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text("有 $incoming 条待处理的好友申请", style = MaterialTheme.typography.titleSmall, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                            Text("前往「新的朋友」查看并处理", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                        }
                    }
                    ContactCodes(ownHandle, inCall, onFriend = { target ->
                        edit("@$target")
                        search(focus)
                    }, onInvite = { secret ->
                        model.invitations?.let { invitations ->
                            dismiss()
                            invitations.open(InviteScreen.Preview(secret))
                        }
                    })
                }
                if (loading) LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink)
                feedback?.let { Text(it, Modifier.semantics { liveRegion = LiveRegionMode.Polite }, color = palette.dangerTint, style = MaterialTheme.typography.bodySmall) }
                if (user != null) {
                    Surface(
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        color = palette.fieldSurface,
                        border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Row(
                            Modifier.padding(12.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                            verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Avatar(user.displayName, null, size = 44.dp)
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(user.displayName, style = MaterialTheme.typography.titleMedium, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                                Text("@${user.handle}", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                                when (selected.baseline.relationship) {
                                    "accepted" -> Text("你们已经是好友", style = MaterialTheme.typography.labelSmall, color = palette.acceptGreen)
                                    "pending" -> Text(if (selected.baseline.requestedBy == user.id) "对方已申请添加你为好友" else "等待对方验证", style = MaterialTheme.typography.labelSmall, color = palette.muted)
                                }
                            }
                        }
                    }
                    if (selected.baseline.relationship == "pending" && selected.baseline.requestedBy == user.id) {
                        TextButton({ model.respond(user.id, false); dismiss() }, colors = ButtonDefaults.textButtonColors(contentColor = palette.dangerTint)) { Text("拒绝") }
                    }
                }
            }
        },
        confirmButton = {
            val focus = LocalFocusManager.current
            val label = if (LocalDensity.current.fontScale > 1.4f) Modifier.fillMaxWidth() else Modifier
            when {
                selected == null || user == null -> TextButton({ search(focus) },
                    enabled = handle.isNotBlank() && request == null) { Text("查找") }
                selected.baseline.relationship == "none" -> TextButton({
                    model.requestFriend(selected)
                    dismiss()
                }) { Text("发送好友申请", label, textAlign = TextAlign.Center) }
                selected.baseline.relationship == "accepted" -> TextButton({
                    model.direct(user.id)
                    dismiss()
                }) { Text("发消息") }
                selected.baseline.relationship == "pending" && selected.baseline.requestedBy == selected.viewer.user ->
                    TextButton({ withdrawing = true }) { Text("撤销好友申请", label, textAlign = TextAlign.Center) }
                selected.baseline.relationship == "pending" && selected.baseline.requestedBy == user.id -> TextButton({
                    model.respond(user.id, true)
                    dismiss()
                }) { Text("接受好友申请", label, textAlign = TextAlign.Center) }
            }
        },
        dismissButton = { TextButton(dismiss) { Text("取消") } },
    )
}
