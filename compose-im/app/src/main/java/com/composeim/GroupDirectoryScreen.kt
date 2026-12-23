package com.composeim

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.composeim.client.*
import kotlinx.collections.immutable.toPersistentList
import kotlinx.coroutines.delay

@Composable
internal fun GroupDirectoryScreen(
    state: ClientState, model: NativeModel, scroll: LazyListState, query: String, pages: Int,
    search: (String) -> Unit, more: () -> Unit,
) {
    val focus = LocalFocusManager.current
    val creator = model.creator
    val creation = creator?.state?.collectAsStateWithLifecycle()?.value
    val needle = query.trim()
    val tooLong = needle.encodeToByteArray().size > 400
    val rooms = state.rooms
    val known = remember(rooms) { rooms.filter { it.entry.kind == ConversationKind.GROUP }.associateBy { it.entry.room } }
    // Changes to previews, read receipts and inbox ordering should not restart a search.
    val visible = remember(known) { known.values.mapNotNull { it.groupDirectoryItem() }.associateBy { it.room } }
    val retry = remember(rooms) { rooms.any { it.entry.kind == ConversationKind.GROUP && it.status is ConversationStatus.Retry } }
    // Use a new result holder for every grant set. Never display a previous account or a revoked row while sorting.
    val directory = key(state.id, visible, needle) {
        produceState<GroupDirectory?>(null) {
            if (tooLong) return@produceState
            if (needle.isNotEmpty()) delay(200)
            value = GroupDirectory.matching(known.values.toList(), needle)
        }.value
    }
    fun change(text: String) {
        if (text == query) return
        search(text)
        scroll.requestScrollToItem(0)
    }
    val palette = currentImPalette()
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(
            query,
            ::change,
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp).testTag("group-query"),
            singleLine = true,
            label = { Text("搜索群名称") },
            isError = tooLong,
            shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = palette.fieldFocusedSurface,
                unfocusedContainerColor = palette.fieldSurface,
                focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                unfocusedBorderColor = palette.hairline,
            ),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
            trailingIcon = { if (query.isNotEmpty()) IconButton({ change("") }) { Icon(Icons.Default.Close, "清除搜索") } },
        )
        val result = remember(directory, pages) {
            if (directory == null) return@remember null
            val rows = mutableListOf<GroupDirectoryItem>()
            var offset: Int? = 0
            for (page in 1..pages) {
                val next = directory.page(offset ?: break)
                rows.addAll(next.items)
                offset = next.next
            }
            rows.toPersistentList() to (offset != null)
        }
        // Measuring only the action rows during a refresh would clamp the restored page position.
        val loadingScroll = rememberLazyListState()
        LazyColumn(Modifier.fillMaxSize().testTag("group-directory"),
            state = if (result == null) loadingScroll else scroll) {
            item("actions") {
                ImGroupedCard(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                    if (creator != null) {
                        ListItem(
                            headlineContent = { Text(if (creation?.pending == null) "新建群聊" else "继续核对建群结果", color = palette.ink) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.GroupAdd, palette.accentBlue) },
                            trailingContent = { ImChevron() },
                            colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                            modifier = Modifier.clickable { focus.clearFocus(); creator.show() },
                        )
                        HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                    ListItem(
                        headlineContent = { Text("加入群聊", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.QrCodeScanner, palette.acceptGreen) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                        modifier = Modifier.clickable { focus.clearFocus(); model.invitations?.open(InviteScreen.Input()) },
                    )
                }
                ImSectionHeader("我加入的群组", Modifier.padding(horizontal = 16.dp, vertical = 10.dp).semantics { heading() })
            }
            if (result == null) {
                item("status") {
                    if (tooLong) {
                        Text("搜索内容过长，请缩短后重试。",
                            Modifier.padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite },
                            color = palette.dangerTint)
                    } else {
                        LinearProgressIndicator(Modifier.fillMaxWidth().padding(16.dp)
                            .semantics { contentDescription = "正在读取群组" }, color = palette.ink)
                    }
                }
                return@LazyColumn
            }
            if (retry) item("retry") {
                TextButton(model::refreshDirectory, Modifier.padding(horizontal = 12.dp)) { Text("部分群组正在同步，点此重试") }
            }
            if (result.first.isEmpty() && !retry) item("empty") {
                Box(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
                    ImEmptyState(
                        icon = Icons.Default.Groups,
                        title = when {
                            needle.isNotEmpty() -> "未找到群组"
                            !state.online -> "本机暂无群组，连接后自动更新"
                            else -> "暂无群组"
                        },
                        subtitle = "可以创建群聊，或通过邀请链接和二维码申请加入。",
                    )
                }
            }
            items(result.first, key = { it.room.toString() }, contentType = { "group" }) { item ->
                val room = known.getValue(item.room)
                Column {
                    ListItem(
                        headlineContent = { Text(item.title, maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium, color = palette.ink) },
                        modifier = Modifier.testTag("group-room-${item.room}").clickable(onClickLabel = "打开群聊") {
                            focus.clearFocus()
                            model.open(item.room)
                        },
                        leadingContent = { GroupPhotoView(room, state, model, size = 44.dp) },
                        supportingContent = if (item.archived) ({ Text("已归档", color = palette.muted) }) else null,
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                    HorizontalDivider(Modifier.padding(start = 74.dp), thickness = 0.5.dp, color = palette.hairline)
                }
            }
            if (result.second) item("more") {
                TextButton(more, Modifier.fillMaxWidth()) { Text("加载更多群组") }
            }
        }
    }
}
