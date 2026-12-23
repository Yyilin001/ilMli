@file:OptIn(ExperimentalMaterial3Api::class)
package com.composeim

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import java.text.DateFormat
import java.util.Date
import java.util.UUID
import kotlinx.coroutines.*

@Composable
internal fun Saved(state: ClientState, model: NativeModel, scroll: LazyListState, open: (UUID) -> Unit) {
    val palette = currentImPalette()
    var removing by remember { mutableStateOf<Favorite?>(null) }
    LazyColumn(
        state = scroll,
        modifier = Modifier.fillMaxSize().background(palette.groupedCanvas),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (state.savedError) item {
            ImGroupedCard {
                ListItem(
                    headlineContent = { Text("刷新失败", color = palette.ink) },
                    supportingContent = { Text("当前仅显示已加载的收藏", color = palette.muted) },
                    trailingContent = { TextButton({ model.favorites() }) { Text("重试") } },
                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                )
            }
        }
        if (state.removingFavorites.isNotEmpty()) item {
            ImGroupedCard {
                ListItem(
                    headlineContent = { Text("取消收藏待同步", color = palette.ink) },
                    trailingContent = { TextButton({ model.retryFavorites() }) { Text("重试同步") } },
                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                )
            }
        }
        items(state.pendingFavorites.filter { pending -> state.saved.none { it.id == pending.id } },
            key = { "pending-${it.id}" }) { pending ->
            val name = state.rooms.find { it.entry.room == pending.source.room }?.displayTitle(state, model) ?: "原会话不可用"
            ImGroupedCard {
                ListItem(
                    headlineContent = { Text(name, color = palette.ink) },
                    supportingContent = { Text(if (pending.failed) "未能收藏，原消息已变化、不可用或过大" else "收藏待同步", color = palette.muted) },
                    trailingContent = {
                        if (pending.failed) TextButton({ model.retryFavorites(discard = pending.id) }) { Text("移除") }
                        else TextButton({ model.retryFavorites() }) { Text("重试同步") }
                    },
                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                )
            }
        }
        if (!state.savedError && !state.savedLoading && state.saved.isEmpty() && state.pendingFavorites.isEmpty() && state.removingFavorites.isEmpty())
            item {
                ImEmptyState(
                    icon = androidx.compose.material.icons.Icons.Default.Star,
                    title = "暂无收藏",
                    subtitle = "长按聊天中的消息即可收藏到这里。",
                )
            }
        items(state.saved.filterNot { it.id in state.removingFavorites }, key = { it.id.toString() }) { item ->
            val label = if (item.spans.any { it.kind == TextStyleKind.SPOILER }) "[隐藏内容]"
                else item.text.ifEmpty { item.attachments.firstOrNull()?.name ?: "[附件]" }
            ImGroupedCard {
                ListItem(
                    headlineContent = { Text(label, maxLines = 3, color = palette.ink, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium) },
                    modifier = Modifier.clickable { open(item.id) },
                    supportingContent = { Text(item.sender + " · " + item.sourceName, color = palette.muted) },
                    trailingContent = {
                        IconButton({ removing = item }) { Icon(Icons.Default.Delete, "取消收藏", tint = palette.muted) }
                    },
                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                )
            }
        }
        if (state.savedLoading) item { LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink) }
        else if (state.savedNext != null) item {
            TextButton({ model.favorites(more = true) }, Modifier.fillMaxWidth()) { Text("加载更多收藏") }
        }
    }
    removing?.let { item -> ConfirmDialog("取消收藏", "确定移除此收藏？", { removing = null }) { model.removeFavorite(item) } }
}

@Composable
internal fun SavedDetail(target: UUID, state: ClientState, model: NativeModel, back: () -> Unit) {
    val item = state.favorite(target)
    Scaffold(topBar = {
        TopAppBar(title = { Text("收藏详情") }, navigationIcon = { BackButton(back) },
            actions = { IconButton({ model.favorites(focus = target) }) { Icon(Icons.Default.Refresh, "刷新收藏") } })
    }) { inset ->
        Column(Modifier.padding(inset).fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (state.savedLoading) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (state.savedError) Text("刷新失败，请重试")
            if (item == null) {
                if (state.savedLoaded && !state.savedLoading && !state.savedError) Text("此收藏已移除")
                return@Column
            }
            Text(item.sender, style = MaterialTheme.typography.titleLarge)
            val format = remember { DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT) }
            Text(item.sourceName + " · " + format.format(Date(item.messageTimeMillis)), style = MaterialTheme.typography.bodySmall)
            item.replyPreview?.let { Text("回复 · $it", color = MaterialTheme.colorScheme.secondary) }
            if (item.text.isNotEmpty()) MessageText(item.text, item.spans)
            MentionSummary(item.mentions)
            for (file in item.attachments) key(item.id, file.media) {
                SavedFile(item, file, model, state.call == null && state.selected == null)
            }
            HorizontalDivider()
            Text("收藏于 " + format.format(Date(item.savedAtMillis)), style = MaterialTheme.typography.bodySmall)
            TextButton({ model.locate(item.source.room, item.source.message) }) { Text("定位原消息") }
        }
    }
}

@Composable
private fun SavedFile(item: Favorite, file: SavedAttachment, model: NativeModel, active: Boolean) {
    val image = file.contentType.startsWith("image/")
    val audio = file.contentType.startsWith("audio/")
    val document = documentKind(file.contentType, file.byteCount)
    val playable = audio || file.contentType.startsWith("video/")
    var preview by rememberSaveable { mutableStateOf(false) }
    var job by remember { mutableStateOf<Job?>(null) }
    var progress by remember { mutableFloatStateOf(0f) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument(file.contentType)) { uri ->
        if (uri != null) {
            progress = 0f
            failed = false
            job = scope.launch {
                try {
                    model.exportFavorite(item, file, uri) { done, total -> progress = done.toFloat() / total }
                    model.notice("附件已保存")
                } catch (cancel: CancellationException) {
                    throw cancel
                } catch (_: Exception) {
                    failed = true
                } finally { job = null }
            }
        }
    }
    ElevatedCard(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp)) {
            Text(file.name)
            Text(android.text.format.Formatter.formatFileSize(androidx.compose.ui.platform.LocalContext.current, file.byteCount))
            if (failed) Text("保存失败，请重试")
            if (job != null) {
                if (progress > 0) LinearProgressIndicator({ progress }) else LinearProgressIndicator()
                TextButton({ job?.cancel() }) { Text("取消下载") }
            } else Row {
                if (document != null) TextButton({ preview = true }, enabled = active) { Text(document.action) }
                if (image || playable) TextButton({ preview = true }, enabled = active) {
                    Text(if (image) "查看图片" else if (audio) "播放音频" else "播放视频")
                }
                TextButton({ picker.launch(file.name) }) { Text(if (failed) "重试保存" else "保存附件") }
            }
        }
    }
    if (!active) LaunchedEffect(Unit) { preview = false }
    else if (preview) {
        if (image) PhotoPreview(false, file.contentType.startsWith("image/gif"),
            load = { _, update -> model.savedImage(item, file, update) }) { preview = false }
        else if (document != null) DocumentPreview(document, file.name, file.byteCount,
            { model.downloadSavedForPlayback(item, file, it) }) { preview = false }
        else if (playable) MediaPreview({ model.savedPlayback(item, file) }, { preview = false }, audio, file.name,
            download = { model.downloadSavedForPlayback(item, file, it) },
            save = if (job == null) ({ picker.launch(file.name) }) else null)
    }
}
