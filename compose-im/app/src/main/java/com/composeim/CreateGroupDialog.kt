package com.composeim

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.composeim.client.RelationshipStatus
import kotlinx.collections.immutable.ImmutableList

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun CreateGroupDialog(form: CreationForm, people: ImmutableList<ContactRow>, creator: GroupCreator) {
    val friends = remember(people) { people.filter { it.status == RelationshipStatus.ACCEPTED } }
    val missing = remember(form.chosen, friends) { form.chosen - friends.map { it.id }.toSet() }
    val pending = form.pending
    val focus = LocalFocusManager.current
    val scroll = rememberLazyListState()
    LaunchedEffect(form.feedback, pending?.command?.operation) {
        if (form.feedback != null || pending != null) scroll.scrollToItem(0)
    }
    val palette = currentImPalette()
    val valid = form.title.trim().encodeToByteArray().size in 1..120 && form.title.trim().none { it.isISOControl() }
    Dialog(creator::dismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Scaffold(
            Modifier.fillMaxSize().imePadding(),
            containerColor = palette.canvas,
            topBar = {
                Column {
                    TopAppBar(
                        title = { Text("新建群聊", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold) },
                        navigationIcon = {
                            TextButton(creator::dismiss) { Text(if (pending != null || form.busy) "关闭" else "取消") }
                        },
                        actions = {
                            if (form.busy) CircularProgressIndicator(Modifier.padding(12.dp).size(22.dp), color = palette.ink)
                            else if (pending == null) TextButton({ focus.clearFocus(); creator.submit() }, enabled = valid && missing.isEmpty()) { Text("创建", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold) }
                        },
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = palette.canvas,
                            titleContentColor = palette.ink,
                            navigationIconContentColor = palette.ink,
                            actionIconContentColor = palette.ink,
                        ),
                    )
                    HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                }
            },
        ) { padding ->
            LazyColumn(
                Modifier.padding(padding).fillMaxSize().testTag("creation-list"),
                state = scroll,
                contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                form.feedback?.let { message ->
                    item("feedback") {
                        Surface(
                            shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                            color = palette.dangerSurface,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                message,
                                Modifier.padding(12.dp).semantics { liveRegion = LiveRegionMode.Polite },
                                color = palette.dangerTint,
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                }
                if (pending != null) {
                    item("work") {
                        ImGroupedCard {
                            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(pending.command.title, style = MaterialTheme.typography.titleLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                                Text("群成员（${pending.command.members.size + 1}）", color = palette.muted)
                                Text(if (pending.cancelling) "正在核对取消结果" else "建群请求已保存，重连后自动核对。", color = palette.muted, style = MaterialTheme.typography.bodySmall)
                                Button(
                                    { creator.submit() },
                                    enabled = !form.busy,
                                    shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                                    colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                                ) { Text("继续核对建群结果") }
                                if (!pending.cancelling) TextButton(creator::cancel) { Text("取消建群", color = palette.dangerTint) }
                            }
                        }
                    }
                    return@LazyColumn
                }
                item("name") {
                    OutlinedTextField(
                        form.title,
                        { creator.edit(title = it) },
                        Modifier.fillMaxWidth().testTag("group-name"),
                        enabled = !form.busy,
                        singleLine = true,
                        isError = form.title.isNotBlank() && !valid,
                        label = { Text("群名称") },
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = palette.fieldFocusedSurface,
                            unfocusedContainerColor = palette.fieldSurface,
                            focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                            unfocusedBorderColor = palette.hairline,
                        ),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                    )
                    if (form.title.isNotBlank() && !valid) Text("群名最多 120 字节，不能包含控制字符", color = palette.dangerTint, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(top = 4.dp))
                }
                item("handles") {
                    OutlinedTextField(
                        form.handles,
                        { creator.edit(handles = it) },
                        Modifier.fillMaxWidth().testTag("group-handles"),
                        enabled = !form.busy,
                        singleLine = true,
                        label = { Text("通过公开 ID 添加") },
                        placeholder = { Text("@alice, @bob") },
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = palette.fieldFocusedSurface,
                            unfocusedContainerColor = palette.fieldSurface,
                            focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                            unfocusedBorderColor = palette.hairline,
                        ),
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
                    )
                    Text(
                        "多个 ID 用逗号或空格分隔。你会自动加入，也可以建群后再邀请好友。",
                        modifier = Modifier.padding(top = 6.dp),
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.muted,
                    )
                }
                if (missing.isNotEmpty()) item("missing") {
                    Text("有 ${missing.size} 位已选好友不在当前列表中，请刷新联系人或移除后再创建。", color = palette.dangerTint, style = MaterialTheme.typography.bodySmall)
                    TextButton({ creator.edit(chosen = form.chosen.removeAll(missing)) }, enabled = !form.busy) {
                        Text("移除不在列表中的成员")
                    }
                }
                if (friends.isNotEmpty()) item("friends") { ImSectionHeader("已选好友（${form.chosen.size}）") }
                items(friends, key = { it.id.toString() }) { contact ->
                    val selected = contact.id in form.chosen
                    val name = contact.display?.name ?: contact.id.toString().take(8)
                    Column {
                        ListItem(
                            headlineContent = { Text(name, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium, color = palette.ink) },
                            supportingContent = contact.display?.profile?.handle?.let { h -> { Text("@$h", color = palette.muted) } },
                            leadingContent = { Avatar(name, null, size = 38.dp) },
                            modifier = Modifier.testTag("group-${contact.id}").toggleable(selected, enabled = !form.busy, role = Role.Checkbox) {
                                creator.edit(chosen = if (it) form.chosen.add(contact.id) else form.chosen.remove(contact.id))
                            },
                            trailingContent = { Checkbox(selected, null) },
                            colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                        )
                        HorizontalDivider(Modifier.padding(start = 66.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                }
            }
        }
    }
}
