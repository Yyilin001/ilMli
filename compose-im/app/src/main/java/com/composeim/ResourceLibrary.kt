package com.composeim

import android.text.format.Formatter
import java.util.UUID
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.platform.testTag
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.composeim.client.*
import kotlinx.collections.immutable.ImmutableList
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

internal data class ShelfStorage(val cached: Long, val originals: Long, val removed: Long)
internal data class CacheUsage(val quota: CacheQuota, val originals: OriginalUsage, val shelf: ShelfStorage) {
    val used get() = originals.cached + shelf.cached
    val removed get() = originals.removed + shelf.removed
}
internal data class LibraryStorage(val cache: CacheUsage, val uploads: Long, val temporary: Long) {
    val originals get() = cache.originals
    val shelf get() = cache.shelf
}
internal data class TransferSnapshot(val uploads: ImmutableList<AttachmentUpload>,
    val downloads: ImmutableList<DocumentSave>, val copies: ImmutableList<AttachmentCopy>)

@Composable
private fun bytes(size: Long) = Formatter.formatShortFileSize(LocalContext.current, size)

@Composable
internal fun LibraryHome(files: () -> Unit, transfers: () -> Unit, storage: () -> Unit, network: () -> Unit) {
    val palette = currentImPalette()
    Column(
        Modifier
            .fillMaxSize()
            .background(palette.groupedCanvas)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        ImSectionHeader("文件与缓存")
        ImGroupedCard {
            ListItem(
                headlineContent = { Text("浏览文件", color = palette.ink) },
                supportingContent = { Text("按名称和类型查找本机已同步的聊天附件", color = palette.muted) },
                leadingContent = { ImSettingsIconBadge(androidx.compose.material.icons.Icons.Default.Folder, palette.accentBlue) },
                trailingContent = { ImChevron() },
                colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                modifier = Modifier.clickable(onClick = files),
            )
            HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
            ListItem(
                headlineContent = { Text("传输任务", color = palette.ink) },
                supportingContent = { Text("管理上传、保存和复制任务", color = palette.muted) },
                leadingContent = { ImSettingsIconBadge(androidx.compose.material.icons.Icons.Default.SwapVert, palette.accentTeal) },
                trailingContent = { ImChevron() },
                colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                modifier = Modifier.clickable(onClick = transfers),
            )
            HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
            ListItem(
                headlineContent = { Text("下载与网络", color = palette.ink) },
                supportingContent = { Text("设置蜂窝网络和省流量模式下的下载权限", color = palette.muted) },
                leadingContent = { ImSettingsIconBadge(androidx.compose.material.icons.Icons.Default.Wifi, palette.acceptGreen) },
                trailingContent = { ImChevron() },
                colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                modifier = Modifier.clickable(onClick = network),
            )
            HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
            ListItem(
                headlineContent = { Text("管理存储空间", color = palette.ink) },
                supportingContent = { Text("查看本机占用，清理可重新下载的缓存", color = palette.muted) },
                leadingContent = { ImSettingsIconBadge(androidx.compose.material.icons.Icons.Default.Storage, palette.accentOrange) },
                trailingContent = { ImChevron() },
                colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                modifier = Modifier.clickable(onClick = storage),
            )
        }
    }
}

private val ChatFile.key get() = "$room/$message/$media"
private val ChatFile.label get() = info.name.ifBlank { "附件-$media" }
internal val libraryCategories = mapOf(FileCategory.ALL to "全部", FileCategory.IMAGE to "图片",
    FileCategory.VIDEO to "视频", FileCategory.AUDIO to "音频", FileCategory.FILE to "文件")

@Composable
private fun accessibleRooms(state: ClientState) = remember(state.rooms) {
    state.rooms.filter { it.status is ConversationStatus.Ready &&
        (it.entry.kind != ConversationKind.GROUP || it.groupDirectoryItem() != null) }
        .associate { it.entry.room to it.title() }
}

@Composable
private fun DirectorySync(query: RoomFileQuery, model: NativeModel, reset: () -> Unit) {
    var progress by remember { mutableStateOf(RoomFileProgress.NEW) }
    var request by remember { mutableIntStateOf(0) }
    var pending by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    val onReset by rememberUpdatedState(reset)
    LaunchedEffect(request) {
        pending = true
        failed = false
        try {
            progress = model.roomFiles(query, request != 0)
            if (request != 0) onReset()
        } catch (cancel: CancellationException) { throw cancel }
        catch (_: Exception) { failed = true }
        finally { pending = false }
    }
    TextButton({ request++ }, enabled = !pending) {
        Text(when {
            pending -> "正在同步聊天文件"
            failed -> "同步失败，点此重试"
            progress == RoomFileProgress.DENIED -> "无访问权限，重新检查"
            progress == RoomFileProgress.COMPLETE -> "刷新聊天文件"
            progress == RoomFileProgress.MORE -> "同步更早的文件"
            else -> "同步本会话文件"
        })
    }
}

// Use the available width, so bringing up the IME cannot move the focused field.
@Composable
private fun FileSearchHeader(search: @Composable (Modifier) -> Unit, filters: @Composable () -> Unit) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        if (maxWidth >= 720.dp) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                search(Modifier.weight(2f))
                Column(Modifier.weight(3f)) { filters() }
            }
        } else {
            Column {
                search(Modifier.fillMaxWidth())
                filters()
            }
        }
    }
}

@Composable
internal fun FileBrowser(state: ClientState, model: NativeModel, room: UUID? = null, close: () -> Unit = {}) {
    val viewer = state.id ?: return
    var name by rememberSaveable(viewer, room) { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf(FileCategory.ALL) }
    val rooms = accessibleRooms(state)
    var retainedOnly by rememberSaveable { mutableStateOf(false) }
    val query = FileQuery(category, name.trim(), room, retainedOnly)
    val pager = rememberFilePager(viewer, query)
    val after = pager.after
    var page by remember(state.id, query, after) { mutableStateOf<ChatFilePage?>(null) }
    var selected by rememberSaveable(state.id, query) { mutableStateOf<String?>(null) }
    var retry by remember { mutableIntStateOf(0) }
    var failed by remember { mutableStateOf(false) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle, state.id, query, after, rooms.keys, retry) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            failed = false
            try {
                model.filePages(query, after).collect { page = it }
            } catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) { page = null; failed = true }
        }
    }
    val files = page?.entries.orEmpty().filter { it.room in rooms }
    val destination = rememberAttachmentExport(viewer, model) { document ->
        if (room == null || room == document.room) model.download(document) { _, _ -> }
    }
    val detail = files.find { it.key == selected }
    if (selected != null && detail == null && (page != null || failed)) {
        LaunchedEffect(selected) { selected = null }
    }
    detail?.let { file ->
        key(viewer, file.key) {
            FileDetail(file, rooms.getValue(file.room), viewer, model,
                busy = file.room in state.activeDownloads, canPlay = state.call == null,
                dismiss = { selected = null },
                save = {
                    selected = null
                    destination(file.room, file.message, file.media, file.label.replace('/', '_'))
                },
                locate = { selected = null; close(); model.locateFile(file) })
        }
    }
    Column(Modifier.fillMaxSize()) {
        FileSearchHeader(search = { modifier ->
            OutlinedTextField(name, { name = it }, modifier.padding(horizontal = 16.dp),
                label = { Text("搜索文件名") }, singleLine = true)
        }) {
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
                libraryCategories.forEach { (type, title) -> FilterChip(type == category, { category = type }, { Text(title) }) }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
                FilterChip(retainedOnly, { retainedOnly = !retainedOnly }, { Text("仅本机保留") })
                if (room != null && room in rooms) {
                    key(state.id, room, category) {
                        DirectorySync(RoomFileQuery(room, category), model, pager::reset)
                    }
                }
            }
        }
        when {
            failed -> TextButton({ retry++ }) { Text("加载失败，点此重试") }
            page == null -> LinearProgressIndicator(Modifier.fillMaxWidth())
            files.isEmpty() -> Text("没有匹配的文件", Modifier.padding(16.dp))
        }
        key(query, after) {
            LazyColumn(Modifier.weight(1f).testTag("file-list"), state = pager.scroll) {
                items(files, key = { it.key }, contentType = { "file" }) { file ->
                    ListItem({ Text(file.label) }, Modifier.clickable { selected = file.key },
                        supportingContent = {
                            val status = if (file.retained) " · 已保留" else if (file.cached) " · 已缓存" else ""
                            Text("${rooms[file.room]} · ${bytes(file.info.size)}$status")
                        })
                }
            }
        }
        if (after != null || page?.next != null) Row(Modifier.fillMaxWidth(), Arrangement.SpaceEvenly) {
            TextButton(pager::back, enabled = after != null) { Text(if (pager.jumpToStart) "首页" else "上一页") }
            TextButton({ page?.next?.let(pager::next) }, enabled = page?.next != null) { Text("下一页") }
        }
    }
}

internal enum class OriginalAction { DOWNLOAD, PIN, UNPIN, REMOVE }

@Composable
private fun FileDetail(file: ChatFile, room: String, viewer: Identity, model: NativeModel,
    busy: Boolean, canPlay: Boolean, dismiss: () -> Unit, save: () -> Unit, locate: () -> Unit) {
    var confirm by rememberSaveable { mutableStateOf(false) }
    var preview by rememberSaveable { mutableStateOf(false) }
    val local = file.cached || file.retained
    val type = file.info.kind.category
    val document = file.info.document
    fun change(operation: OriginalAction) {
        dismiss()
        model.changeOriginal(file, operation)
    }
    if (preview && !canPlay) LaunchedEffect(Unit) { preview = false }
    if (preview && canPlay) {
        when (type) {
            FileCategory.IMAGE -> PhotoPreview(false, file.info.type == "image/gif",
                load = { _, progress -> model.libraryImage(viewer, file, progress) }) { preview = false }
            FileCategory.VIDEO, FileCategory.AUDIO -> MediaPreview({ model.libraryPlayback(viewer, file) },
                { preview = false }, audioOnly = type == FileCategory.AUDIO, title = file.label,
                download = { model.libraryDownload(viewer, file, it) }, preferLocal = local,
                save = if (busy) null else save,
                onStarted = { if (type == FileCategory.AUDIO) model.heard(file.message, file) })
            FileCategory.FILE -> if (document != null) {
                DocumentPreview(document, file.label, file.info.size, { model.libraryDownload(viewer, file, it) }) {
                    preview = false
                }
            } else LaunchedEffect(Unit) { preview = false }
            else -> LaunchedEffect(Unit) { preview = false }
        }
        return
    }
    if (confirm && file.cached) {
        AlertDialog(onDismissRequest = { confirm = false },
            title = { Text("清理本机副本？") },
            text = { Text("预计释放 ${bytes(file.info.size)}。聊天消息和已导出的文件会保留。") },
            confirmButton = { TextButton({ change(OriginalAction.REMOVE) }, enabled = !busy) {
                Text("清理", color = MaterialTheme.colorScheme.error)
            } },
            dismissButton = { TextButton({ confirm = false }) { Text("取消") } })
        return
    }
    AlertDialog(onDismissRequest = dismiss,
        title = { Text(file.label, maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text("$room · ${bytes(file.info.size)}")
                Text(when {
                    file.retained -> "已保留，不会自动清理"
                    file.cached -> "已缓存，空间不足时可自动清理"
                    else -> "尚未下载到本机"
                }, style = MaterialTheme.typography.bodySmall)
                if (type == FileCategory.IMAGE || type == FileCategory.VIDEO || type == FileCategory.AUDIO) {
                    TextButton({ preview = true }, enabled = canPlay && !busy) {
                        Text(if (type == FileCategory.IMAGE) "打开原图" else "播放")
                    }
                }
                if (document != null) TextButton({ preview = true }, enabled = canPlay && !busy) {
                    Text(document.detailAction)
                }
                if (!local) TextButton({ change(OriginalAction.DOWNLOAD) }, enabled = !busy) { Text("下载到本机") }
                TextButton({ change(if (file.retained) OriginalAction.UNPIN else OriginalAction.PIN) }, enabled = !busy) {
                    Text(if (file.retained) "取消保留" else "保留在本机")
                }
                if (file.cached) TextButton({ confirm = true }, enabled = !busy) {
                    Text("清理本机副本", color = MaterialTheme.colorScheme.error)
                }
            }
        },
        confirmButton = { TextButton(save, enabled = !busy) { Text("保存到设备") } },
        dismissButton = { TextButton(locate) { Text("查看原消息") } })
}

@Composable
private fun QuotaDialog(cache: CacheUsage, dismiss: () -> Unit, save: (CacheQuota) -> Unit) {
    var value by rememberSaveable { mutableStateOf("") }
    val mb = value.toLongOrNull()?.takeIf { it in 64L..50_000L }
    val limit = mb?.let { it * 1_000_000 }
    AlertDialog(onDismissRequest = dismiss, title = { Text("调整缓存上限") }, text = {
        Column(Modifier.verticalScroll(rememberScrollState())) {
            Text("当前上限 ${bytes(cache.quota.bytes)}")
            Row(Modifier.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(6.dp)) {
                for (size in listOf(256, 500, 1000, 2000, 5000, 10000, 20000)) {
                    FilterChip(mb == size.toLong(), { value = size.toString() },
                        { Text(if (size < 1000) "$size MB" else "${size / 1000} GB") })
                }
            }
            OutlinedTextField(value, { value = it }, Modifier.testTag("quotaMB"), singleLine = true,
                label = { Text("自定义上限（MB）") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                isError = value.isNotEmpty() && limit == null, supportingText = { Text("请输入 64 到 50000 之间的整数") })
            if (limit != null && limit < cache.used) {
                Text("超出上限 ${bytes(cache.used - limit)}，保存后将优先清理最久未用的缓存。")
            }
            Text("已保留的原件、草稿和传输任务不计入缓存上限。")
        }
    }, confirmButton = {
        TextButton({ limit?.let { save(CacheQuota(it)) } }, enabled = limit != null && limit != cache.quota.bytes) {
            Text("保存上限")
        }
    }, dismissButton = { TextButton(dismiss) { Text("取消") } })
}

@Composable
internal fun StorageManager(model: NativeModel) {
    var usage by remember { mutableStateOf<LibraryStorage?>(null) }
    var days by rememberSaveable { mutableIntStateOf(30) }
    var confirm by remember { mutableStateOf(false) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var cutoff by remember { mutableStateOf<Long?>(null) }
    var update by remember { mutableStateOf<CacheQuota?>(null) }
    var refresh by remember { mutableIntStateOf(0) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(refresh) {
        failed = false
        usage = null
        try {
            usage = model.storage(cutoff, update)
        } catch (cancel: CancellationException) { throw cancel }
        catch (_: Exception) { failed = true }
    }
    if (confirm) ConfirmDialog("清理缓存", "仅删除可重新下载的表情和聊天附件缓存。保留本地原件、草稿和传输任务。",
        { confirm = false }, {
            update = null
            cutoff = if (days == 0) Long.MAX_VALUE else System.currentTimeMillis() - days * 86_400_000L
            refresh++
        })
    Column(Modifier.verticalScroll(rememberScrollState())) {
        if (failed) TextButton({ cutoff = null; update = null; refresh++ }) { Text("操作失败，重新统计") }
        else if (usage == null) LinearProgressIndicator(Modifier.fillMaxWidth())
        usage?.let { data ->
            val cache = data.cache
            if (editing) QuotaDialog(cache, { editing = false }) {
                editing = false
                cutoff = null
                update = it
                refresh++
            }
            ListItem({ Text("调整缓存上限") }, Modifier.clickable { editing = true },
                supportingContent = { Text("已使用 ${bytes(cache.used)}，上限 ${bytes(cache.quota.bytes)}") })
            LinearProgressIndicator(progress = { (cache.used.toFloat() / cache.quota.bytes).coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp))
            if (cache.used > cache.quota.bytes)
                Text("超出上限 ${bytes(cache.used - cache.quota.bytes)}，部分缓存仍在使用或暂时无法清理。",
                    Modifier.padding(16.dp), color = MaterialTheme.colorScheme.error)
            if (update != null) Text("缓存上限已保存", Modifier.padding(start = 16.dp, top = 8.dp))
            if (cutoff != null || cache.removed > 0) Text("已释放 ${bytes(cache.removed)}", Modifier.padding(horizontal = 16.dp))
            ListItem({ Text("聊天附件缓存") }, trailingContent = { Text(bytes(data.originals.cached)) })
            ListItem({ Text("表情缓存") }, trailingContent = { Text(bytes(data.shelf.cached)) })
            Text("清理多久未使用的缓存？", Modifier.padding(16.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp)) {
                for (age in listOf(7, 30, 365, 0)) FilterChip(days == age, { days = age },
                    { Text(if (age == 0) "全部" else "$age 天") })
            }
            Button({ confirm = true }, Modifier.padding(16.dp), enabled = cache.used > 0) { Text("清理缓存") }
            HorizontalDivider()
            ListItem({ Text("已保留的聊天原件") }, trailingContent = { Text(bytes(data.originals.retained)) })
            ListItem({ Text("本地表情原件") }, trailingContent = { Text(bytes(data.shelf.originals)) })
            ListItem({ Text("待发附件") }, trailingContent = { Text(bytes(data.uploads)) })
            ListItem({ Text("传输临时文件") }, trailingContent = { Text(bytes(data.temporary)) })
        }
    }
}

@Composable
internal fun TransferList(state: ClientState, model: NativeModel) {
    val rooms = accessibleRooms(state)
    var snapshot by remember(state.id) { mutableStateOf<TransferSnapshot?>(null) }
    var retry by remember { mutableIntStateOf(0) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(lifecycle, state.id, state.copies, state.activeUploads, state.activeDownloads, retry) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            failed = false
            try { snapshot = model.transferSnapshot() }
            catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) { snapshot = null; failed = true }
        }
    }
    var discard by remember { mutableStateOf<AttachmentUpload?>(null) }
    discard?.let { upload ->
        ConfirmDialog("移除待发附件", "将删除本机的待发副本。", { discard = null }) {
            scope.launch { model.discardUpload(upload.room, upload.operation)?.join(); retry++ }
        }
    }
    LazyColumn {
        item { TextButton({ retry++ }) { Text(if (failed) "加载失败，重新加载" else "刷新任务") } }
        val data = snapshot ?: return@LazyColumn
        if (data.uploads.isEmpty() && data.downloads.isEmpty() && data.copies.isEmpty() &&
            state.activeUploads.isEmpty() && state.activeDownloads.isEmpty())
            item { Text("暂无传输任务", Modifier.padding(16.dp)) }
        items(data.uploads, key = { "upload/${it.operation}" }, contentType = { "upload" }) { upload ->
            val room = upload.room
            ListItem({ Text(upload.name) }, supportingContent = { Text(rooms[room] ?: "会话不可用") },
                trailingContent = {
                    if (room in state.activeUploads) TextButton({ model.pauseUpload(room) }) { Text("暂停上传") }
                    else Row {
                        TextButton({ model.upload(room, null, expected = upload.operation) { _, _ -> } },
                            enabled = room in rooms) { Text("继续上传") }
                        TextButton({ discard = upload }) { Text("移除") }
                    }
                })
        }
        for (room in state.activeUploads) if (data.uploads.none { it.room == room })
            item("import/$room") { ListItem({ Text("正在准备附件") }, supportingContent = { Text(rooms[room].orEmpty()) }) }
        for (room in state.activeDownloads)
            item("active/$room") {
                ListItem({ Text("正在保存附件") }, supportingContent = { Text(rooms[room].orEmpty()) },
                    trailingContent = { TextButton({ model.cancelDownload(room) }) { Text("取消保存") } })
            }
        items(data.downloads.filterNot { it.room in state.activeDownloads },
            key = { "download/${it.room}" }, contentType = { "download" }) { save ->
            ListItem({ Text("待保存附件") }, supportingContent = { Text(rooms[save.room] ?: "会话不可用") },
                trailingContent = { Row {
                    TextButton({ model.retryDocument(save) }, enabled = save.room in rooms) { Text("继续保存") }
                    TextButton({ scope.launch { model.removeDocument(save)?.join(); retry++ } }) { Text("移除") }
                } })
        }
        items(data.copies, key = { "copy/${it.id}" }, contentType = { "copy" }) { task ->
            val status = when {
                task.cancelling -> "正在取消复制"
                task.paused -> "已暂停复制"
                else -> "复制中"
            }
            ListItem({ Text("$status（${task.count} 个）") }, supportingContent = { Text(rooms[task.target] ?: "会话不可用") },
                trailingContent = { if (!task.cancelling) Row {
                    TextButton({ model.setCopyPaused(task, !task.paused) }, enabled = !task.paused || task.target in rooms) {
                        Text(if (task.paused) "继续复制" else "暂停复制")
                    }
                    TextButton({ model.resumeCopy(task, cancel = true) }) { Text("取消复制") }
                } })
        }
    }
}
