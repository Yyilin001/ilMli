@file:OptIn(ExperimentalMaterial3Api::class)
package com.composeim

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.automirrored.filled.Forward
import androidx.compose.material.icons.automirrored.filled.InsertDriveFile
import androidx.compose.material.icons.automirrored.filled.Reply
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Archive
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.AttachFile
import androidx.compose.material.icons.filled.BookmarkBorder
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.Campaign
import androidx.compose.material.icons.filled.CheckBox
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.DeleteOutline
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.DoNotDisturbOn
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.EmojiEmotions
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Group
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.NotificationsOff
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import androidx.compose.foundation.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import com.composeim.reveal.ProgressivePixelReveal
import com.composeim.thumbhash.ThumbHash
import com.composeim.media.toPlaceholderBitmap
import com.composeim.media.DisplayImage
import com.composeim.media.ImImageRequest
import com.composeim.media.Render
import com.composeim.media.rememberImBitmap
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.composeim.client.*
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.distinctUntilChanged

private data class SettledScroll(val position: ReadingPosition?, val oldest: Long? = null)

private val muteFormat = DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.MEDIUM)
private val clockFormat = DateTimeFormatter.ofPattern("HH:mm")

private fun AttachmentInfo.audioTitle() = when {
    name.startsWith("im-voice-") && name.endsWith(".m4a") -> "语音消息"
    else -> name.ifBlank { "音频" }
}

internal fun clockTime(time: Long): String = Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault())
    .format(clockFormat)

@Composable
private fun FailedMessageAction(label: String, target: String, action: () -> Unit) {
    Text(label, color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelLarge,
        modifier = Modifier.clip(RoundedCornerShape(50))
            .semantics { contentDescription = label + target }
            .clickable(role = Role.Button, onClick = action)
            .sizeIn(minWidth = 64.dp, minHeight = 48.dp)
            .wrapContentSize().padding(horizontal = 12.dp, vertical = 8.dp))
}

@Composable
internal fun ChatRoom(room: UUID, state: ClientState, model: NativeModel, back: () -> Unit) {
    val scroll = rememberLazyListState()
    val conversation = state.rooms.find { it.entry.room == room }
    val direct = conversation?.directProfile(state, model)
    val title = conversation?.title(direct) ?: "聊天"
    state.readers?.takeIf { state.selected == room }?.let { seen ->
        AlertDialog(onDismissRequest = { model.readers(room, null) }, title = { Text("已读成员") },
            text = {
                LazyColumn {
                    if (seen.users.isEmpty()) item { Text("暂无可见的已读成员") }
                    items(seen.users, key = { it.toString() }) { user ->
                        val name = state.people.find { it.id == user }?.display?.name ?: user.toString().take(8)
                        ListItem({ Text(name) })
                    }
                    if (seen.next != null) item {
                        TextButton({ model.readers(room, seen.message, more = true) }) { Text("加载更多") }
                    }
                }
            }, confirmButton = { TextButton({ model.readers(room, null) }) { Text("关闭") } },
            dismissButton = { TextButton({ model.readers(room, seen.message) }) { Text("刷新") } })
    }
    val access = state.groupAccess(room)
    if (state.selected == room) {
        val panel = state.memberPanel
        if (panel != null) key(state.id, room) { GroupPanel(room, state, model) }
        if (panel != null && panel != MemberPanel.READY) {
            val failed = panel == MemberPanel.FAILED
            AlertDialog(onDismissRequest = { model.members(null) }, title = { Text("群成员") },
                text = {
                    when (panel) {
                        MemberPanel.WAITING -> Text("连接恢复后将自动加载群成员")
                        MemberPanel.FAILED -> Text("暂时无法加载群成员，请重试")
                        else -> Column {
                            LinearProgressIndicator(Modifier.fillMaxWidth())
                            Text("正在加载群成员", Modifier.padding(top = 12.dp))
                        }
                    }
                },
                confirmButton = { TextButton({ model.members(null) }) { Text("关闭") } },
                dismissButton = { if (failed) TextButton({ model.retryMembers(room) }) { Text("重试") } })
        }
    }
    state.groupConfirmation?.takeIf { it.room == room }?.let {
        GroupConfirmation(it, state, model::dismissGroup) { command -> model.saveGroup(command, access) }
    }
    var copySource by rememberSaveable(room) { mutableStateOf<UUID?>(null) }
    copySource?.let { id ->
        val source = state.messages.find { it.id == id && !it.withdrawn && it.media.isNotEmpty() }
        if (source == null || state.selected != room) {
            LaunchedEffect(id) { copySource = null }
        } else {
            val eligible = state.rooms.filter {
                it.entry.room != room && it.status is ConversationStatus.Ready && it.details.allowsSending
            }
            AlertDialog(onDismissRequest = { copySource = null }, title = { Text("复制附件到") },
                text = {
                    Column {
                        Text("仅发送 ${source.media.size} 个附件，不含文字和转发标记")
                        if (eligible.isEmpty()) Text("没有可用的目标会话")
                        LazyColumn {
                            items(eligible, key = { it.entry.room.toString() }) { entry ->
                                ListItem({ Text(entry.displayTitle(state, model)) },
                                    Modifier.testTag("copy-target-${entry.entry.room}").clickable(
                                        role = Role.Button, onClickLabel = "复制附件到此会话"
                                    ) {
                                        copySource = null
                                        model.copyAttachments(room, source, entry.entry.room)
                                    })
                            }
                        }
                    }
                }, confirmButton = { TextButton({ copySource = null }) { Text("返回") } })
        }
    }
    val selected = remember(room) { mutableStateMapOf<UUID, RoomMessage>() }
    var choosingTargets by remember(room) { mutableStateOf(false) }
    var selecting by remember(room) { mutableStateOf(false) }
    fun endSelection() {
        selected.clear()
        selecting = false
        choosingTargets = false
    }
    androidx.activity.compose.BackHandler(selecting && !choosingTargets) { endSelection() }
    if (choosingTargets) {
        val targets = remember { mutableStateListOf<UUID>() }
        val eligible = state.rooms.filter { it.status is ConversationStatus.Ready && it.details.allowsSending }
        val valid = targets.all { id -> eligible.any { it.entry.room == id } }
        fun dismiss() {
            choosingTargets = false
            if (!selecting) selected.clear()
        }
        AlertDialog(onDismissRequest = ::dismiss, title = { Text("转发到") }, text = {
            Column {
                Text("已选 ${selected.size} 条消息 · ${targets.size}/10 个会话")
                if (eligible.isEmpty()) Text("没有可用的目标会话")
                if (!valid) Text("目标会话已变化，请返回重新选择")
                LazyColumn {
                    items(eligible, key = { it.entry.room.toString() }) { entry ->
                        val id = entry.entry.room
                        val checked = id in targets
                        ListItem({ Text(entry.displayTitle(state, model)) }, Modifier.testTag("target-$id").toggleable(
                            value = checked, role = androidx.compose.ui.semantics.Role.Checkbox,
                            enabled = checked || targets.size < 10) { add ->
                            if (add) targets.add(id) else targets.remove(id)
                        }, leadingContent = { Checkbox(checked, null) })
                    }
                }
            }
        }, confirmButton = {
            TextButton({
                val refs = selected.values.sortedBy { it.sequence }.map { ForwardSource(room, it.id, it.revision) }
                model.forward(ForwardPlan(refs, targets))
                endSelection()
            }, enabled = targets.isNotEmpty() && valid, modifier = Modifier.testTag("forward-submit")) { Text("发送") }
        }, dismissButton = { TextButton(::dismiss) { Text("返回") } })
    }
    val draft = model.draft(room)
    var showMentions by rememberSaveable(room) { mutableStateOf(false) }
    val groupChat = conversation?.entry?.kind == ConversationKind.GROUP
    fun handles(input: String) {
        model.draft(room, model.draft(room).copy(handles = input))
    }
    var voiceOpen by remember(room) { mutableStateOf(false) }
    var formatDialogOpen by remember(room) { mutableStateOf(false) }
    var linking by remember(room) { mutableStateOf(false) }
    val dockState = rememberChatBottomDockState(room)
    val inputFocusRequester = remember(room) { FocusRequester() }
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val density = LocalDensity.current
    val dial = rememberDialAction(room, model)
    fun hideKeyboard() {
        focusManager.clearFocus()
        keyboardController?.hide()
    }
    fun showKeyboard() {
        inputFocusRequester.requestFocus()
        keyboardController?.show()
    }
    fun insertEmoji(emoji: String) {
        val currentField = model.draft(room).field
        val sel = currentField.selection
        val start = minOf(sel.start, sel.end).coerceIn(0, currentField.text.length)
        val end = maxOf(sel.start, sel.end).coerceIn(start, currentField.text.length)
        val nextText = currentField.text.replaceRange(start, end, emoji)
        val cursor = start + emoji.length
        val updatedField = currentField.copy(text = nextText, selection = TextRange(cursor))
        model.draft(room, model.draft(room).update(updatedField))
        model.input(room, nextText.isNotEmpty())
    }
    fun style(kind: TextStyleKind?, url: String? = null) {
        try {
            model.draft(room, draft.format(kind, url))
        } catch (_: IllegalArgumentException) {
            model.notice(if (url != null) "请检查链接地址，需使用 http 或 https" else "格式片段不能超过 100 个")
        }
    }
    if (linking) EditDialog("链接地址", "https://", { linking = false }, { style(TextStyleKind.LINK, it) })
    val primary = MaterialTheme.colorScheme.primary
    val styling = remember(draft.spans, draft.whole, draft.url, primary) {
        androidx.compose.ui.text.input.VisualTransformation { source ->
            val styled = androidx.compose.ui.text.buildAnnotatedString {
                append(source)
                draft.whole?.let { addStyle(it.style(primary), 0, source.length) }
                for (span in draft.spans) if (span.start + span.length <= source.length) {
                    addStyle(span.kind.style(primary), span.start, span.start + span.length)
                }
            }
            androidx.compose.ui.text.input.TransformedText(styled, androidx.compose.ui.text.input.OffsetMapping.Identity)
        }
    }
    var resumed by remember { mutableStateOf(false) }
    val rows = state.messages
    val timeline = remember(rows, state.notices, state.canLoad) {
        chatTimeline(rows, state.notices, state.canLoad)
    }
    val authorNames = if (conversation?.entry?.kind == ConversationKind.GROUP) {
        memberNames(room, model, state, scroll, remember(rows, state.id) {
            rows.filterNot { it.withdrawn || it.sender == state.id?.user }.associate { it.id.toString() to it.sender }
        }, conversation.entry.membership)
    } else emptyMap()
    val authors = if (state.selected == room && !selecting && rows.isNotEmpty())
        messageAuthors(state, model, direct, authorNames) else emptyMap()
    val byId = remember(rows) { rows.associateBy { it.id } }
    val reply = draft.reply
    val active = state.selected == room
    val restricted = conversation?.details?.allowsSending == false || state.sendingRestrictedInGroup == room
    val canCompose = active && !restricted
    if (active && conversation?.status is ConversationStatus.Ready) {
        state.messageEdit?.let { draft ->
            MessageEditDialog(draft, byId[draft.message], state.online, restricted, model)
        }
    }
    LaunchedEffect(room, restricted, selecting) {
        if (restricted || selecting) {
            dockState.dismissAll(::hideKeyboard)
            formatDialogOpen = false
            if (restricted) model.input(room, false)
        }
    }
    var searching by rememberSaveable(room) { mutableStateOf(false) }
    var searchFilesInitial by rememberSaveable(room) { mutableStateOf(false) }
    var directSettingsOpen by rememberSaveable(room) { mutableStateOf(false) }
    if (searching && active && conversation?.status is ConversationStatus.Ready) {
        var files by rememberSaveable(room, searchFilesInitial) { mutableStateOf(searchFilesInitial) }
        val searchState = rememberSaveableStateHolder()
        fun backFromSearch() { if (files && !searchFilesInitial) files = false else { searching = false; searchFilesInitial = false } }
        Dialog(::backFromSearch, DialogProperties(usePlatformDefaultWidth = false)) {
            val palette = currentImPalette()
            Scaffold(
                containerColor = palette.canvas,
                topBar = {
                    Column {
                        TopAppBar(
                            title = { Text(if (files) "聊天文件" else "查找聊天记录", fontWeight = FontWeight.SemiBold) },
                            actions = { if (!files) TextButton({ files = true }) { Text("聊天文件") } },
                            navigationIcon = { BackButton(::backFromSearch) },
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
                Box(Modifier.padding(padding).consumeWindowInsets(padding).imePadding()) {
                    if (files) FileBrowser(state, model, room) { searching = false; searchFilesInitial = false }
                    else searchState.SaveableStateProvider("history-$room-${conversation.entry.membership}") {
                        Search(state, model, room) { searching = false; searchFilesInitial = false }
                    }
                }
            }
        }
    }
    if (directSettingsOpen && active && conversation != null && conversation.entry.kind == ConversationKind.DIRECT) {
        DirectChatSettingsSheet(
            room = room,
            conversation = conversation,
            title = title,
            direct = direct,
            state = state,
            model = model,
            onSearch = {
                directSettingsOpen = false
                searchFilesInitial = false
                searching = true
            },
            onFiles = {
                directSettingsOpen = false
                searchFilesInitial = true
                searching = true
            },
            onDismiss = { directSettingsOpen = false },
        )
    }
    val canSendSticker = canCompose && room !in state.activeUploads && state.attachment == null
    val canRecord = canSendSticker && state.call == null
    if (voiceOpen && canRecord) VoiceComposer({ voiceOpen = false }) { clip ->
        voiceOpen = false
        model.upload(room, null, voice = clip) { _, _ -> }
    } else if (voiceOpen) LaunchedEffect(room) { voiceOpen = false }
    if (formatDialogOpen && !restricted) FormatPickerDialog(
        kind = draft.whole,
        select = { if (it == TextStyleKind.LINK) linking = true else style(it) },
        onDismiss = { formatDialogOpen = false },
    )
    var progress by remember { mutableFloatStateOf(0f) }
    var transfer by remember { mutableStateOf<Job?>(null) }
    var playback by rememberSaveable(room) { mutableStateOf<Pair<UUID, UUID>?>(null) }
    var photo by rememberSaveable(room) { mutableStateOf<Pair<UUID, UUID>?>(null) }
    var inline by remember(room) { mutableStateOf<Pair<UUID, DisplayImage>?>(null) }
    val playing = inline
    if (playing != null && (!active || rows.none { !it.withdrawn && playing.first in it.media })) {
        LaunchedEffect(playing) { inline = null }
    }
    fun upload(uri: android.net.Uri?, originalVideo: Boolean = false) {
        val targets = draft.handles
        transfer = model.upload(room, uri, handles = targets, originalVideo = originalVideo, onImported = {
            if (draft.handles == targets && model.draft(room).handles == targets) handles("")
        }) { done, total -> progress = done.toFloat() / total }
    }
    var stagedPhotos by remember(room) { mutableStateOf<List<android.net.Uri>>(emptyList()) }
    val pickPhotos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(10)) { uris ->
        if (canCompose && uris.isNotEmpty()) {
            stagedPhotos = (stagedPhotos + uris).distinct().take(10)
        }
    }
    var picked by rememberSaveable(room) { mutableStateOf<android.net.Uri?>(null) }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (canCompose) picked = uri
    }
    picked?.let { uri ->
        val resolver = LocalContext.current.contentResolver
        var video by remember(uri) { mutableStateOf(false) }
        LaunchedEffect(uri, canCompose) {
            if (!canCompose) {
                picked = null
                return@LaunchedEffect
            }
            val type = try {
                withContext(Dispatchers.IO) { resolver.getType(uri) }
            } catch (_: SecurityException) {
                picked = null
                model.notice("无法读取附件，请重新选择")
                return@LaunchedEffect
            }
            if (type?.startsWith("video/") == true) video = true
            else { picked = null; upload(uri) }
        }
        if (video && canCompose) VideoSendDialog({ picked = null }) { original ->
            picked = null
            upload(uri, original)
        }
    }
    val save = rememberAttachmentExport(state.id, model) { document ->
        if (active && document.room == room) {
            transfer = model.download(document) { done, total -> progress = done.toFloat() / total }
        }
    }
    fun saveAttachment(message: RoomMessage, media: UUID) {
        if (transfer != null || room in state.activeDownloads) return model.notice("正在保存附件")
        val name = message.attachments[media]?.name?.takeIf { it.isNotBlank() && '/' !in it && 92.toChar() !in it }
        save(room, message.id, media, name ?: "attachment-$media")
    }
    photo?.let { (message, media) ->
        val row = byId[message]
        if (active && row != null && !row.withdrawn && media in row.media && state.call == null) {
            val imageIds = row.media.filter { id ->
                val info = row.attachments[id]
                info == null || info.type.startsWith("image/")
            }.ifEmpty { listOf(media) }
            val startIndex = imageIds.indexOf(media).coerceAtLeast(0)
            key(message) {
                MultiPhotoPreview(
                    mediaIds = imageIds,
                    initialIndex = startIndex,
                    attachments = row.attachments,
                    playing = playing,
                    load = { mediaId, original, onProgress ->
                        if (original) model.originalImage(room, message, mediaId, onProgress)
                        else model.thumbnail(room, message, mediaId, large = true)?.let(DisplayImage::Still)
                    },
                    onPlayed = { mediaId, content -> inline = content?.let { mediaId to it } },
                    onSave = { mediaId -> saveAttachment(row, mediaId) },
                    onSaveSticker = { mediaId -> model.saveSticker(room, message, mediaId) },
                    dismiss = { photo = null },
                )
            }
        } else {
            LaunchedEffect(message) { photo = null }
        }
    }
    playback?.let { (message, media) ->
        val row = byId[message]
        if (active && row != null && !row.withdrawn && media in row.media && state.call == null) {
            val attachment = row.attachments[media]
            val audio = attachment?.type?.startsWith("audio/") == true
            key(message, media) {
                val document = attachment?.document
                if (document != null) {
                    DocumentPreview(document, attachment.name, attachment.size, { model.downloadForPlayback(room, message, media, it) }) {
                        playback = null
                    }
                } else MediaPreview({ model.playbackSource(room, message, media) }, { playback = null },
                    audioOnly = audio, title = if (audio) attachment.audioTitle() else "视频",
                    download = { output -> model.downloadForPlayback(room, message, media, output) },
                    save = { saveAttachment(row, media) },
                    onStarted = { if (audio) model.heard(message) })
            }
        } else {
            LaunchedEffect(message) { playback = null }
        }
    }
    LaunchedEffect(transfer) {
        transfer?.join()
        progress = 0f
        transfer = null
    }
    LifecycleResumeEffect(room) {
        resumed = true
        onPauseOrDispose {
            resumed = false
            model.input(room, false)
            model.leaveEditor(room, state.id)
        }
    }
    val unsent = state.queued.size + state.failed.size
    // Before measuring a changed tail, retain the visible message even if a burst
    // moved its key outside LazyColumn's nearby key map. Follow new rows at the live edge.
    DisposableEffect(timeline.firstOrNull()?.key, unsent) {
        if (active && state.anchor == null && !scroll.isScrollInProgress) {
            val first = scroll.firstVisibleItemIndex
            val offset = scroll.firstVisibleItemScrollOffset
            if (first == 0 && offset == 0) {
                scroll.requestScrollToItem(0)
            } else {
                // requestScrollToItem updates the index before the next measure. During
                // a burst that index can already point at a different row in the old layout.
                val key = scroll.layoutInfo.visibleItemsInfo.firstOrNull { it.offset == -offset }?.key
                val index = timeline.indexOfFirst { it.key == key }
                if (index >= 0 && index + unsent != first) scroll.requestScrollToItem(index + unsent, offset)
            }
        }
        onDispose {}
    }
    LaunchedEffect(state.anchor, timeline, state.canLoad, active, unsent) {
        val target = state.anchor ?: return@LaunchedEffect
        if (!active || rows.isEmpty()) return@LaunchedEffect
        val index = timeline.indexOfFirst { it.key == target.toString() }
        when {
            index >= 0 -> {
                // The second history page can arrive before LazyColumn measures its new items.
                snapshotFlow { scroll.layoutInfo.totalItemsCount }.first { it >= timeline.size + unsent }
                scroll.scrollToItem(index + unsent, state.readingOffset ?: 0)
                if (state.readingOffset == null && byId[target]?.withdrawn == true) model.notice("原消息已撤回")
                model.located()
            }
            state.canLoad -> model.more(room)
            else -> {
                model.located()
                if (state.readingOffset == null) model.notice("原消息已不可用")
            }
        }
    }
    LaunchedEffect(active, state.anchor, resumed, timeline, unsent) {
        if (!active || !resumed || state.anchor != null || rows.isEmpty()) return@LaunchedEffect
        snapshotFlow {
            if (scroll.isScrollInProgress) return@snapshotFlow null
            val offset = scroll.firstVisibleItemScrollOffset
            val item = scroll.layoutInfo.visibleItemsInfo.firstOrNull {
                it.index == scroll.firstVisibleItemIndex && it.offset == -offset
            } ?: return@snapshotFlow null
            if (item.index == 0 && offset == 0) return@snapshotFlow SettledScroll(null)
            if (timeline.getOrNull(item.index - unsent)?.key != item.key) return@snapshotFlow null
            val id = (item.key as? String)?.let { runCatching { UUID.fromString(it) }.getOrNull() }
                ?: return@snapshotFlow null
            val oldest = scroll.layoutInfo.visibleItemsInfo.asReversed().firstNotNullOfOrNull { visible ->
                (timeline.getOrNull(visible.index - unsent) as? ChatEntry.Message)?.takeIf { visible.key == it.key }?.value?.sequence
            } ?: return@snapshotFlow null
            SettledScroll(ReadingPosition(id, offset), oldest)
        }.collect { settled ->
            if (settled != null) model.rememberPosition(room, settled.position, settled.oldest)
        }
    }
    val latest = rows.firstOrNull()
    LaunchedEffect(resumed, latest?.id, active, state.anchor) {
        if (active && resumed && latest != null && state.anchor == null) {
            snapshotFlow { scroll.layoutInfo.visibleItemsInfo.any { it.key == latest.id.toString() } }
                .distinctUntilChanged().collect { if (it) model.visible(room, latest.sequence) }
        }
    }
    val hint = state.activity.takeIf { it.room == room }
    var status by remember { mutableStateOf("") }
    LaunchedEffect(hint) {
        status = ""
        if (hint != null) {
            val typing = hint.typingUntil - System.currentTimeMillis()
            if (typing > 0) {
                status = "正在输入…"
                delay(typing)
            }
            val online = hint.onlineUntil - System.currentTimeMillis()
            if (online > 0) {
                status = "在线"
                delay(online)
            }
            status = ""
        }
    }
    // The live edge includes local rows even when no message has reached the server yet.
    val awayFromLatest by remember(scroll) {
        derivedStateOf { scroll.firstVisibleItemIndex > 0 }
    }
    val palette = currentImPalette()
    val headerDirectPhoto = if (conversation?.entry?.kind == ConversationKind.DIRECT) profileAvatar(direct, model) else null
    Scaffold(
        contentWindowInsets = WindowInsets.statusBars,
        containerColor = palette.canvas,
        floatingActionButton = {
        val ready = conversation?.status as? ConversationStatus.Ready
        if (active && ready != null && !selecting && state.anchor == null && (timeline.isNotEmpty() || unsent > 0) && awayFromLatest) {
            val count = ready.unreadCount
            val label = when {
                count >= 500 -> "500+ 条未读"
                count > 0 -> "$count 条未读"
                else -> "返回最新消息"
            }
            Surface(
                onClick = { scroll.requestScrollToItem(0) },
                modifier = Modifier.testTag("jump-latest").semantics { onClick("返回最新消息", null) },
                shape = CircleShape,
                color = palette.elevatedSurface,
                contentColor = palette.ink,
                shadowElevation = 4.dp,
                border = BorderStroke(0.75.dp, palette.hairline),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(Icons.Default.ArrowDownward, null, Modifier.size(16.dp), tint = if (count > 0) palette.unreadBadge else palette.ink)
                    Text(label, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Medium)
                }
            }
        }
    }, topBar = {
        Column {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (conversation != null) {
                            if (conversation.entry.kind == ConversationKind.GROUP) {
                                GroupPhotoView(conversation, state, model, size = 34.dp)
                            } else {
                                Avatar(title, headerDirectPhoto, size = 34.dp)
                            }
                        }
                        Column(Modifier.weight(1f, fill = false)) {
                            Text(
                                title,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.SemiBold,
                            )
                            if (status.isNotEmpty()) {
                                Text(
                                    status,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (status == "在线" || status == "正在输入…") palette.acceptGreen else palette.muted,
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                },
                navigationIcon = { BackButton(back) },
                actions = {
                    if (conversation?.status is ConversationStatus.Ready) IconButton({
                        searchFilesInitial = false
                        searching = true
                    }) {
                        Icon(Icons.Default.Search, "查找聊天记录")
                    }
                    if (conversation?.entry?.kind == ConversationKind.DIRECT && !conversation.details.systemAccount && state.call == null) DialButtons(room, model)
                    if (conversation?.entry?.kind == ConversationKind.DIRECT) IconButton({ directSettingsOpen = true }) {
                        Icon(Icons.Default.MoreHoriz, "会话设置")
                    }
                    if (conversation?.entry?.kind == ConversationKind.GROUP) IconButton({ model.members(room) }) {
                        Icon(Icons.Default.Group, "群成员")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = palette.canvas,
                    titleContentColor = palette.ink,
                    navigationIconContentColor = palette.ink,
                    actionIconContentColor = palette.ink,
                ),
            )
            HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
            if (state.selected == room && state.board.body.isNotEmpty()) {
                Surface(
                    onClick = { model.members(room) },
                    color = palette.fieldSurface,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Icon(Icons.Default.Campaign, null, Modifier.size(16.dp), tint = palette.accentOrange)
                        Text(
                            "公告 · " + state.board.body,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.labelMedium,
                            color = palette.ink,
                        )
                        ImChevron()
                    }
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
            }
        }
    }, bottomBar = {
        val canStartDirectCall = !groupChat && conversation?.details?.systemAccount != true && state.call == null
        val canAttach = canCompose && state.attachment == null && room !in state.activeUploads && transfer == null
        val optionTiles = buildComposerOptionTiles(
            palette = palette,
            canAttach = canAttach,
            canRecord = canRecord,
            groupChat = groupChat,
            canCompose = canCompose,
            canStartCall = canStartDirectCall,
            hasFormat = !restricted,
            onPickPhotos = {
                dockState.dismissTray()
                pickPhotos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
            },
            onAttach = {
                dockState.dismissTray()
                pick.launch(arrayOf("*/*"))
            },
            onVoice = {
                dockState.dismissTray()
                voiceOpen = true
            },
            onMentions = {
                dockState.dismissTray()
                showMentions = !showMentions
            },
            onFormat = {
                dockState.dismissTray()
                formatDialogOpen = true
            },
            onAudioCall = {
                dockState.dismissTray()
                dial(false)
            },
            onVideoCall = {
                dockState.dismissTray()
                dial(true)
            },
        )
        val optionsTrayHeightDp = ChatBottomDockMath.optionsTrayHeightDp(optionTiles.size)
        Surface(color = palette.canvas, contentColor = palette.ink) {
        Column(Modifier.fillMaxWidth()) {
            HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
            if (selecting) {
                Row(
                    Modifier.fillMaxWidth().padding(12.dp).navigationBarsPadding(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextButton(::endSelection) { Text("取消") }
                    Text("已选 ${selected.size}/100", Modifier.weight(1f), fontWeight = FontWeight.Medium)
                    Button(
                        { choosingTargets = true },
                        enabled = selected.isNotEmpty(),
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = palette.primaryButtonBg, contentColor = palette.primaryButtonFg),
                    ) { Text("转发") }
                }
            } else {
                if (active && conversation?.status is ConversationStatus.Ready &&
                    (state.savedEdits.isNotEmpty() || state.withdrawals.isNotEmpty()) &&
                    state.messageEdit == null) {
                    LazyColumn(Modifier.heightIn(max = 120.dp).testTag("saved-edits")) {
                        itemsIndexed(state.withdrawals, key = { _, op -> "withdraw-${op.operation}" }) { index, op ->
                            TextButton({ model.checkWithdrawal(op) },
                                Modifier.fillMaxWidth().testTag("check-withdraw-${op.message}"), enabled = state.online) {
                                val label = "核对撤回结果"
                                Text(if (state.withdrawals.size == 1) label else "$label · ${index + 1}/${state.withdrawals.size}")
                            }
                        }
                        itemsIndexed(state.savedEdits, key = { _, item -> item.message.toString() }) { index, saved ->
                            val label = if (saved.pending == null) "继续编辑消息" else "核对消息编辑"
                            TextButton({ model.resumeEdit(room, saved.message) },
                                Modifier.fillMaxWidth().testTag("resume-edit-${saved.message}")) {
                                Text(if (state.savedEdits.size == 1) label else "$label · ${index + 1}/${state.savedEdits.size}")
                            }
                        }
                    }
                }
                val jobs = state.forwards.filter { plan -> plan.sources.any { it.room == room } }
                val copies = state.copies.filter { it.sourceRoom == room || it.target == room }
                if (jobs.isNotEmpty() || copies.isNotEmpty()) LazyColumn(Modifier.heightIn(max = 150.dp)) {
                    items(copies, key = { "copy-${it.id}" }) { task ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (task.paused) {
                                Text("已暂停复制（${task.count} 个）", Modifier.weight(1f))
                            } else {
                                TextButton({ model.resumeCopy(task) }, Modifier.weight(1f)) {
                                    Text("检查附件复制进度（${task.count} 个）")
                                }
                            }
                            if (!task.cancelling) TextButton({ model.setCopyPaused(task, !task.paused) }) {
                                Text(if (task.paused) "继续复制" else "暂停复制")
                            }
                            TextButton({ model.resumeCopy(task, cancel = true) }) { Text("取消复制") }
                        }
                    }
                    items(jobs, key = { it.operation.toString() }) { plan ->
                        val done = state.forwardProgress[plan.operation]?.items?.size ?: 0
                        var cancelling by remember { mutableStateOf(false) }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TextButton({ model.resumeForward(plan) }, Modifier.weight(1f)) {
                                Text("确认转发进度 $done/${plan.sources.size * plan.targets.size}")
                            }
                            TextButton({ cancelling = true }) { Text("取消剩余") }
                        }
                        if (cancelling) ConfirmDialog("取消剩余转发", "已开始的转发仍可能送达。", { cancelling = false }) {
                            model.resumeForward(plan, cancel = true)
                        }
                    }
                }
                if (transfer == null && active && room in state.activeDownloads) {
                    Row(Modifier.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("正在保存附件", Modifier.weight(1f), color = palette.muted, style = MaterialTheme.typography.bodySmall)
                        TextButton({ model.cancelDownload(room) }) { Text("取消下载") }
                    }
                }
                if (transfer == null && active) state.attachment?.let { name ->
                    Row(Modifier.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (room in state.activeUploads) {
                            TextButton({ model.pauseUpload(room) }) { Text("暂停上传") }
                        } else {
                            TextButton({ upload(null) }, enabled = canCompose) { Text("继续上传") }
                            TextButton({ model.discardUpload(room) }) { Text("移除") }
                        }
                    }
                }
                if (restricted) {
                    Text(when {
                        conversation?.details?.roomFrozen == true -> "会话已冻结，暂时无法发送或编辑消息"
                        groupChat && state.board.memberMuteUntilMillis > 0 -> "你已被禁言至 " +
                            Instant.ofEpochMilli(state.board.memberMuteUntilMillis).atZone(ZoneId.systemDefault()).format(muteFormat)
                        groupChat -> "当前群角色没有发送消息权限"
                        conversation?.details?.systemAccount == true -> "此系统账号仅用于发送通知"
                        else -> "当前无法向此会话发送消息"
                    },
                        Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                        style = MaterialTheme.typography.bodySmall,
                        color = palette.muted)
                }
                reply?.let { id ->
                    Surface(color = palette.fieldSurface, modifier = Modifier.fillMaxWidth()) {
                        Row(
                            Modifier.padding(start = 14.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(
                                Modifier
                                    .width(3.dp)
                                    .height(22.dp)
                                    .clip(RoundedCornerShape(2.dp))
                                    .background(palette.ink.copy(alpha = 0.55f)),
                            )
                            Text(
                                "回复 " + byId[id].quotation(),
                                Modifier.weight(1f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.bodySmall,
                                color = palette.muted,
                            )
                            IconButton({ model.draft(room, draft.copy(reply = null)) }) {
                                Icon(Icons.Default.Close, "取消回复", Modifier.size(18.dp), tint = palette.muted)
                            }
                        }
                    }
                }
                if (groupChat && (showMentions || draft.handles.isNotEmpty())) {
                    OutlinedTextField(
                        draft.handles,
                        ::handles,
                        Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp).testTag("mentions"),
                        enabled = canCompose,
                        label = { Text("提及成员") },
                        placeholder = { Text("@all 或公开 ID，用逗号或换行分隔") },
                        maxLines = 3,
                        shape = RoundedCornerShape(14.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedContainerColor = palette.fieldFocusedSurface,
                            unfocusedContainerColor = palette.fieldSurface,
                            focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                            unfocusedBorderColor = palette.hairline,
                        ),
                        trailingIcon = { IconButton({ handles(""); showMentions = false }) {
                            Icon(Icons.Default.Close, "清除提及")
                        } },
                    )
                }
                if (canCompose && draft.text.isNotBlank() && draft.handles.isBlank()) StickerSuggestions(model, state.stickers, draft.text, canSendSticker) {
                    val sent = draft
                    model.sendSticker(room, it) {
                        if (model.draft(room) == sent) {
                            model.draft(room, MessageDraft(reply = sent.reply))
                            model.input(room, false)
                        }
                        scroll.requestScrollToItem(0)
                    }
                }
                if (stagedPhotos.isNotEmpty() && canCompose) {
                    StagedPhotosStrip(
                        uris = stagedPhotos,
                        enabled = transfer == null && room !in state.activeUploads,
                        onRemove = { target -> stagedPhotos = stagedPhotos.filterNot { it == target } },
                        onAddMore = {
                            pickPhotos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        },
                        onClear = { stagedPhotos = emptyList() },
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    ComposerPlusToggleButton(
                        expanded = dockState.activeTray == ComposerBottomTray.OPTIONS,
                        enabled = canCompose,
                        transferring = transfer != null,
                        progress = progress,
                        onCancelTransfer = { transfer?.cancel() },
                        onToggle = {
                            dockState.toggleTray(
                                tray = ComposerBottomTray.OPTIONS,
                                optionsHeightDp = optionsTrayHeightDp,
                                density = density.density,
                                onHideKeyboard = ::hideKeyboard,
                                onRequestKeyboard = ::showKeyboard,
                            )
                        },
                    )
                    val stickersActive = dockState.activeTray == ComposerBottomTray.STICKERS
                    Surface(
                        modifier = Modifier
                            .weight(1f)
                            .heightIn(min = ComposerControlHeight)
                            .testTag("composer-input-capsule"),
                        shape = RoundedCornerShape(ComposerControlHeight / 2),
                        color = if (dockState.isInputFocused) palette.fieldFocusedSurface else palette.fieldSurface,
                        border = BorderStroke(
                            width = 0.75.dp,
                            color = if (dockState.isInputFocused) palette.ink.copy(alpha = 0.35f) else palette.hairline,
                        ),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Bottom,
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(width = 42.dp, height = ComposerControlHeight)
                                    .clip(CircleShape)
                                    .clickable(enabled = canCompose) {
                                        dockState.toggleTray(
                                            tray = ComposerBottomTray.STICKERS,
                                            optionsHeightDp = optionsTrayHeightDp,
                                            density = density.density,
                                            onHideKeyboard = ::hideKeyboard,
                                            onRequestKeyboard = ::showKeyboard,
                                        )
                                    }
                                    .testTag("composer-emoji-toggle")
                                    .semantics {
                                        contentDescription = if (stickersActive) "切换到键盘" else "表情包"
                                    },
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    imageVector = if (stickersActive) Icons.Default.Keyboard else Icons.Default.EmojiEmotions,
                                    contentDescription = null,
                                    tint = if (stickersActive) palette.acceptGreen else if (canCompose) palette.ink else palette.muted.copy(alpha = 0.45f),
                                    modifier = Modifier.size(22.dp),
                                )
                            }
                            BasicTextField(
                                value = draft.field,
                                onValueChange = {
                                    // Losing focus as Navigation removes this editor collapses the selection.
                                    if (model.ui.value.selected != room || model.ui.value.id != state.id) return@BasicTextField
                                    val textChanged = draft.text != it.text
                                    model.draft(room, model.draft(room).update(it))
                                    if (textChanged) model.input(room, it.text.isNotEmpty())
                                },
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = ComposerControlHeight)
                                    .focusRequester(inputFocusRequester)
                                    .onFocusChanged { dockState.onInputFocusChanged(it.isFocused) }
                                    .testTag("message"),
                                enabled = canCompose,
                                textStyle = TextStyle(
                                    fontSize = 15.sp,
                                    lineHeight = 22.sp,
                                    color = if (canCompose) palette.ink else palette.muted,
                                ),
                                cursorBrush = SolidColor(palette.ink),
                                maxLines = 5,
                                visualTransformation = styling,
                                decorationBox = { innerTextField ->
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(min = ComposerControlHeight)
                                            .padding(top = 11.dp, bottom = 11.dp, end = 14.dp),
                                        contentAlignment = Alignment.CenterStart,
                                    ) {
                                        if (draft.text.isEmpty()) {
                                            Text(
                                                text = "输入消息",
                                                fontSize = 15.sp,
                                                lineHeight = 22.sp,
                                                color = palette.muted,
                                            )
                                        }
                                        innerTextField()
                                    }
                                },
                            )
                        }
                    }
                    val hasDraftPayload = draft.text.isNotBlank() || stagedPhotos.isNotEmpty()
                    val sendEnabled = canCompose && hasDraftPayload &&
                        draft.text.toByteArray().size <= 4096 &&
                        (stagedPhotos.isEmpty() || (transfer == null && room !in state.activeUploads))
                    if (hasDraftPayload) {
                        FilledIconButton(
                            onClick = {
                                val sent = draft
                                val replying = reply
                                if (stagedPhotos.isNotEmpty()) {
                                    val batch = stagedPhotos
                                    stagedPhotos = emptyList()
                                    transfer = model.uploadPhotos(
                                        room = room,
                                        uris = batch,
                                        draft = sent,
                                        reply = replying,
                                        onSent = {
                                            if (!model.hasDraft(room)) {
                                                showMentions = false
                                                model.input(room, false)
                                            }
                                            scroll.requestScrollToItem(0)
                                        },
                                    ) { done, total ->
                                        progress = if (total > 0) done.toFloat() / total else 0f
                                    }
                                } else {
                                    model.send(room, sent, replying) {
                                        if (!model.hasDraft(room)) { showMentions = false; model.input(room, false) }
                                        scroll.requestScrollToItem(0)
                                    }
                                }
                            },
                            enabled = sendEnabled,
                            modifier = Modifier.size(ComposerControlHeight),
                            colors = IconButtonDefaults.filledIconButtonColors(
                                containerColor = palette.primaryButtonBg,
                                contentColor = palette.primaryButtonFg,
                                disabledContainerColor = palette.fieldSurface,
                                disabledContentColor = palette.muted.copy(alpha = 0.55f),
                            ),
                        ) {
                            Icon(Icons.AutoMirrored.Filled.Send, "发送")
                        }
                    } else {
                        Surface(
                            onClick = {
                                dockState.dismissAll(::hideKeyboard)
                                voiceOpen = true
                            },
                            enabled = canRecord,
                            shape = CircleShape,
                            color = palette.fieldSurface,
                            border = BorderStroke(0.75.dp, palette.hairline),
                            modifier = Modifier.size(ComposerControlHeight),
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    imageVector = Icons.Default.Mic,
                                    contentDescription = "录制语音",
                                    tint = if (canRecord) palette.ink else palette.muted.copy(alpha = 0.45f),
                                    modifier = Modifier.size(21.dp),
                                )
                            }
                        }
                    }
                }
                UnifiedChatBottomDock(
                    dockState = dockState,
                    optionsHeightDp = optionsTrayHeightDp,
                    enabled = canCompose,
                    optionsContent = {
                        ComposerOptionsTrayGrid(tiles = optionTiles)
                    },
                    stickersContent = { bottomSafePadding ->
                        InlineStickerTray(
                            model = model,
                            stickers = state.stickers,
                            enabled = canSendSticker,
                            bottomSafePadding = bottomSafePadding,
                            onInsertEmoji = ::insertEmoji,
                            onSendSticker = { sticker ->
                                model.sendSticker(room, sticker) { scroll.requestScrollToItem(0) }
                            },
                        )
                    },
                )
            }
        }
        }
    }) { padding ->
        val dismissOnScroll = remember(dockState) {
            object : NestedScrollConnection {
                override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset {
                    if (source == NestedScrollSource.UserInput && kotlin.math.abs(available.y) > 0.5f) {
                        if (dockState.activeTray != null || dockState.isKeyboardVisible || dockState.isInputFocused) {
                            dockState.dismissAll(::hideKeyboard)
                        }
                    }
                    return Offset.Zero
                }
            }
        }
        Box(
            modifier = Modifier
                .padding(padding)
                .fillMaxSize()
                .pointerInput(dockState) {
                    detectTapGestures {
                        if (dockState.activeTray != null || dockState.isKeyboardVisible || dockState.isInputFocused) {
                            dockState.dismissAll(::hideKeyboard)
                        }
                    }
                },
        ) {
        LazyColumn(
            Modifier
                .fillMaxSize()
                .nestedScroll(dismissOnScroll)
                .testTag("chat-history"),
            state = scroll,
            reverseLayout = true,
            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.Bottom),
        ) {
            if (active) {
                items(state.queued.asReversed(), key = { "pending-" + it.clientId }, contentType = { "pending" }) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                        Surface(
                            shape = RoundedCornerShape(16.dp),
                            color = palette.outgoingBubble.copy(alpha = 0.65f),
                            contentColor = Color.White,
                            modifier = Modifier.widthIn(max = 280.dp),
                        ) {
                            Column(Modifier.padding(horizontal = 14.dp, vertical = 9.dp)) {
                                Text(it.text.ifBlank { "[附件]" } + " · 等待发送", style = MaterialTheme.typography.bodyMedium)
                                MentionSummary(it.mentions)
                            }
                        }
                    }
                }
                itemsIndexed(state.failed, key = { _, failed -> "failed-" + failed.message.clientId },
                    contentType = { _, _ -> "failed" }) { index, (item, reason) ->
                    // reverseLayout places the last failed item at the top of the group.
                    val target = "第 ${state.failed.size - index} 条未送达消息"
                    Surface(
                        modifier = Modifier.fillMaxWidth().semantics { isTraversalGroup = true },
                        shape = RoundedCornerShape(14.dp),
                        color = palette.dangerSurface,
                        border = BorderStroke(0.75.dp, palette.dangerTint.copy(alpha = 0.35f)),
                    ) {
                        Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(item.text.ifBlank { "[附件]" } + " · 未送达（" + reason.explanation() + "）", color = palette.dangerTint, style = MaterialTheme.typography.bodyMedium)
                                MentionSummary(item.mentions)
                            }
                            if (!restricted) FailedMessageAction("重试", target) { model.resolveFailed(item.clientId, true) }
                            FailedMessageAction("移除", target) { model.resolveFailed(item.clientId, false) }
                        }
                    }
                }
                items(timeline, key = { it.key }, contentType = { it.type }) { entry ->
                    val message = when (entry) {
                        is ChatEntry.Notice -> {
                            SystemNotice(entry.value)
                            return@items
                        }
                        is ChatEntry.Message -> entry.value
                    }
                    if (selecting) {
                        val checked = message.id in selected
                        val enabled = checked || (!message.withdrawn && message.call == null && selected.size < 100)
                        ListItem({ Text(message.quotation(), maxLines = 3) },
                            Modifier.testTag("source-${message.id}").toggleable(checked, enabled = enabled,
                                role = androidx.compose.ui.semantics.Role.Checkbox) { add ->
                                if (add) selected[message.id] = message else selected.remove(message.id)
                            }, leadingContent = { Checkbox(checked, null, enabled = enabled) })
                    } else Bubble(message, message.sender == state.id?.user, message.id in state.board.pinned, authors[message.sender],
                        if (conversation?.entry?.kind == ConversationKind.GROUP && message.sender != state.id?.user)
                            authorNames[message.sender]?.name ?: message.sender.toString().take(8) else null,
                        message.sequence <= (conversation?.details?.peerReadThrough ?: 0), { model.save(room, message) }, { copySource = message.id }, { multiple ->
                            selected[message.id] = message
                            selecting = multiple
                            choosingTargets = !multiple
                        },
                        if (conversation?.entry?.kind == ConversationKind.GROUP && message.sender == state.id?.user)
                            ({ model.readers(room, message.id) }) else null,
                        if (conversation?.entry?.kind == ConversationKind.GROUP && message.call == null)
                            ({ model.messageAdministration(room, message.id) }) else null,
                        if (conversation?.entry?.kind == ConversationKind.GROUP && message.sender != state.id?.user && message.call == null)
                            ({ model.messageAdministration(room, message.id, message.revision) }) else null,
                        access, { model.permissions(room) },
                        { mediaId ->
                            val uid = state.id?.user
                            val req = remember(uid, room, message.id, mediaId) {
                                uid?.let { ImImageRequest.MessageThumbnail(it, room, message.id, mediaId, large = false) }
                            }
                            rememberImBitmap(model, req, retryKey = message.revision to state.online)
                        },
                        message.id in state.heard,
                        playing?.takeIf { it.first in message.media && photo == null && playback == null && state.call == null },
                        { model.editMessage(room, message) }, { model.withdraw(room, message) }, !restricted, { model.draft(room, draft.copy(reply = message.id)) },
                        message.reply?.let { byId[it].quotation() }, { message.reply?.let { model.locate(room, it) } },
                        { media -> model.saveSticker(room, message.id, media) },
                        { media ->
                            if (transfer == null) {
                                val info = message.attachments[media]
                                val type = info?.type.orEmpty()
                                if (type.startsWith("audio/") || type.startsWith("video/") || info?.document != null)
                                    playback = message.id to media
                                else photo = message.id to media
                            }
                        }) { media -> saveAttachment(message, media) }
                }
                if (state.canLoad) item { TextButton({ model.more(room) }, Modifier.fillMaxWidth()) { Text("加载更早消息") } }
                else if (state.historyIncomplete) item(key = "history-boundary") {
                    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                        Text("更早的消息已不可用", style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        }
    }
}

internal fun RoomMessage?.quotation() = when {
    this == null -> "查看原消息"
    withdrawn -> "消息已撤回"
    spans.any { it.kind == TextStyleKind.SPOILER } -> "[隐藏内容]"
    else -> text.ifBlank { "[附件]" }
}

private fun formatAttachmentSize(bytes: Long): String = when {
    bytes >= 1024L * 1024L -> "%.1f MB".format(bytes / (1024.0 * 1024.0))
    bytes >= 1024L -> "%.1f KB".format(bytes / 1024.0)
    else -> "$bytes B"
}

@Composable
private fun DirectChatSettingsSheet(
    room: UUID,
    conversation: Conversation,
    title: String,
    direct: ProfileResult?,
    state: ClientState,
    model: NativeModel,
    onSearch: () -> Unit,
    onFiles: () -> Unit,
    onDismiss: () -> Unit,
) {
    val palette = currentImPalette()
    val details = conversation.details
    val muted = details.muteUntilMillis > System.currentTimeMillis()
    val pending = state.pendingConversations[room]
    val saving = room in state.savingConversations
    val photo = profileAvatar(direct, model)
    val handle = (direct as? ProfileResult.Visible)?.profile?.handle
    fun change(next: ConversationDetails) {
        model.conversation(room, next)
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = palette.groupedCanvas,
        contentColor = palette.ink,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            ImGroupedCard {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Avatar(title, photo, size = 56.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = palette.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (handle != null) {
                            Text("@$handle", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                        }
                    }
                }
            }
            if (conversation.status is ConversationStatus.Ready) {
                ImGroupedCard {
                    ListItem(
                        headlineContent = { Text("查找聊天记录", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Search, palette.accentBlue) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable(role = Role.Button, onClick = onSearch),
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("聊天文件", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Folder, palette.accentOrange) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable(role = Role.Button, onClick = onFiles),
                    )
                }
            }
            ImGroupedCard {
                if (pending != null || saving) {
                    ListItem(
                        headlineContent = { Text(if (saving) "正在确认会话设置" else "重新确认会话设置", color = palette.ink) },
                        trailingContent = {
                            TextButton({ model.retryConversation(room) }, enabled = state.online && !saving) { Text("重试") }
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                } else {
                    ListItem(
                        headlineContent = { Text("置顶会话", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.PushPin, palette.accentAmber) },
                        trailingContent = { Switch(checked = details.pinned, onCheckedChange = { change(details.copy(pinned = it)) }) },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("归档会话", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Archive, palette.accentSlate) },
                        trailingContent = { Switch(checked = details.archived, onCheckedChange = { change(details.copy(archived = it)) }) },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("消息免打扰", color = palette.ink) },
                        supportingContent = { Text(if (muted) "已开启免打扰" else "正常接收通知", color = palette.muted, style = MaterialTheme.typography.bodySmall) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.NotificationsOff, palette.accentTeal) },
                        trailingContent = {
                            Switch(
                                checked = muted,
                                onCheckedChange = { enable ->
                                    change(details.copy(muteUntilMillis = if (enable) Long.MAX_VALUE / 2 else 0L))
                                },
                            )
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                }
            }
        }
    }
}

@Composable
private fun Bubble(row: RoomMessage, mine: Boolean, pinned: Boolean, sender: MessageAuthor?, author: String?, read: Boolean, save: () -> Unit, copyAttachments: () -> Unit, forward: (Boolean) -> Unit, readers: (() -> Unit)?, pin: (() -> Unit)?, redact: (() -> Unit)?,
    access: GroupAccess?, permissions: suspend () -> Set<GroupPermission>, thumbnail: @Composable (UUID) -> android.graphics.Bitmap?,
    heard: Boolean, playing: Pair<UUID, DisplayImage>?, edit: () -> Unit, retract: () -> Unit,
    canPublish: Boolean, respond: () -> Unit, quotation: String?, locate: () -> Unit, sticker: (UUID) -> Unit, preview: (UUID) -> Unit, download: (UUID) -> Unit) {
    val palette = currentImPalette()
    if (row.withdrawn) {
        Box(Modifier.fillMaxWidth().padding(vertical = 4.dp), contentAlignment = Alignment.Center) {
            Surface(shape = CircleShape, color = palette.fieldSurface) {
                Text(
                    "消息已撤回",
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
                    style = MaterialTheme.typography.labelSmall,
                    color = palette.muted,
                )
            }
        }
        return
    }
    var menu by remember { mutableStateOf(false) }
    var withdraw by remember { mutableStateOf(false) }
    val imageMedia = remember(row.media, row.attachments) {
        row.media.filter { id ->
            val info = row.attachments[id]
            info == null || info.type.startsWith("image/")
        }
    }
    val otherMedia = remember(row.media, row.attachments) {
        row.media.filter { id ->
            val info = row.attachments[id]
            info != null && !info.type.startsWith("image/")
        }
    }
    val videoOnly = row.media.singleOrNull()?.let { row.attachments[it]?.type?.startsWith("video/") } == true &&
        row.text.isBlank() && quotation == null && row.mentions.isEmpty()
    val imageOnly = imageMedia.isNotEmpty() && otherMedia.isEmpty() &&
        row.text.isBlank() && quotation == null && row.mentions.isEmpty() && row.call == null
    val standaloneMedia = videoOnly || imageOnly
    MessageAuthorRow(row.id, mine, sender) { showProfile ->
        Column(horizontalAlignment = if (mine) Alignment.End else Alignment.Start) {
            if (author != null) Text(
                author,
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
                color = palette.muted,
                modifier = Modifier.clickable(enabled = sender?.profile != null, role = Role.Button, onClick = showProfile).padding(bottom = 3.dp),
            )
            val timestamp = clockTime(row.createdAtMillis) + if (mine && read) " · 已读" else ""
            val bubbleBg = when {
                standaloneMedia -> Color.Transparent
                mine -> palette.outgoingBubble
                else -> palette.incomingBubble
            }
            val bubbleFg = when {
                standaloneMedia -> palette.ink
                mine -> Color.White
                else -> palette.ink
            }
            val bubbleMuted = if (mine && !standaloneMedia) Color.White.copy(alpha = 0.72f) else palette.muted
            val actionButtonColors = ButtonDefaults.textButtonColors(
                contentColor = if (mine && !standaloneMedia) Color.White.copy(alpha = 0.92f) else palette.ink,
            )
            Surface(
                Modifier.widthIn(max = 310.dp).combinedClickable(
                    onClickLabel = "打开消息菜单", onLongClick = { menu = true }, onClick = { menu = true }
                ).semantics {
                    stateDescription = buildString {
                        if (row.forwardedFrom != null) append("转发的消息 · ")
                        if (pinned) append("已置顶 · ")
                        append(timestamp)
                    }
                    customActions = buildList {
                        if (canPublish) add(CustomAccessibilityAction("回复消息") { respond(); true })
                        if (row.call == null) add(CustomAccessibilityAction("转发消息") { forward(false); true })
                        if (row.media.isNotEmpty()) add(CustomAccessibilityAction("复制附件") { copyAttachments(); true })
                        add(CustomAccessibilityAction("收藏") { save(); true })
                        if (mine) {
                            if (canPublish && row.text.isNotEmpty()) add(CustomAccessibilityAction("编辑消息") { edit(); true })
                            add(CustomAccessibilityAction("撤回消息") { withdraw = true; true })
                        }
                    }
                },
                shape = RoundedCornerShape(16.dp),
                color = bubbleBg,
                contentColor = bubbleFg,
                border = if (!mine && !standaloneMedia) BorderStroke(0.5.dp, palette.hairline) else null,
            ) {
                Column(if (standaloneMedia) Modifier else Modifier.padding(horizontal = 13.dp, vertical = 9.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (quotation != null) {
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (mine) Color.White.copy(alpha = 0.10f) else palette.canvas.copy(alpha = 0.65f))
                                .clickable(onClick = locate)
                                .padding(horizontal = 8.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            Box(
                                Modifier
                                    .width(2.5.dp)
                                    .height(18.dp)
                                    .clip(RoundedCornerShape(2.dp))
                                    .background(bubbleMuted),
                            )
                            Text(
                                quotation,
                                color = bubbleMuted,
                                style = MaterialTheme.typography.bodySmall,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    if (row.text.isNotEmpty()) MessageText(row)
                    MentionSummary(row.mentions)
                    row.call?.let { summary ->
                        val kind = if (summary.video) "视频通话" else "语音通话"
                        val duration = summary.durationMillis / 1000
                        val result = when (summary.reason) {
                            1 -> "%02d:%02d".format(duration / 60, duration % 60)
                            2 -> "已取消"
                            3 -> "已拒绝"
                            4 -> "未接听"
                            5 -> "忙线"
                            7 -> "其他设备已接听"
                            else -> "未接通"
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(28.dp)
                                    .clip(CircleShape)
                                    .background(if (mine) Color.White.copy(alpha = 0.16f) else palette.canvas),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    if (summary.video) Icons.Default.Videocam else Icons.Default.Call,
                                    contentDescription = null,
                                    modifier = Modifier.size(16.dp),
                                    tint = bubbleFg,
                                )
                            }
                            Text("$kind · $result", style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                    if (imageMedia.isNotEmpty()) {
                        val imageRadius = if (standaloneMedia) 14.dp else 10.dp
                        Column(
                            modifier = Modifier.testTag(
                                if (imageMedia.size > 1) "multi-image-grid-${row.id}" else "single-image-${row.id}",
                            ),
                            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            imageMedia.forEach { id ->
                                val attachment = row.attachments[id]
                                key(row.id, id) {
                                    val placeholder = remember(attachment?.thumb) {
                                        attachment?.thumb?.let { hash ->
                                            runCatching { ThumbHash.parse(hash.toByteArray()).toPlaceholderBitmap() }.getOrNull()
                                        }
                                    }
                                    if (playing?.first == id) {
                                        val image = playing.second
                                        val ratio = (image.width.toFloat() / image.height.coerceAtLeast(1)).coerceAtLeast(0.01f)
                                        val heightDp = (220f / ratio).coerceIn(80f, 320f).dp
                                        image.Render(
                                            "消息动图",
                                            Modifier
                                                .width(220.dp)
                                                .height(heightDp)
                                                .clip(RoundedCornerShape(imageRadius))
                                                .testTag("multi-image-tile-${row.id}-$id")
                                                .combinedClickable(
                                                    role = Role.Button,
                                                    onClickLabel = "预览图片",
                                                    onClick = { preview(id) },
                                                    onLongClickLabel = "打开消息菜单",
                                                    onLongClick = { menu = true },
                                                ),
                                        )
                                    } else {
                                        val loaded = thumbnail(id)
                                        val display = loaded ?: placeholder
                                        val ratio = display?.let {
                                            (it.width.toFloat() / it.height.coerceAtLeast(1)).coerceAtLeast(0.01f)
                                        } ?: (4f / 3f)
                                        val heightDp = (220f / ratio).coerceIn(80f, 320f).dp
                                        Box(
                                            modifier = Modifier
                                                .width(220.dp)
                                                .height(heightDp)
                                                .clip(RoundedCornerShape(imageRadius))
                                                .background(palette.fieldSurface)
                                                .testTag("multi-image-tile-${row.id}-$id")
                                                .combinedClickable(
                                                    role = Role.Button,
                                                    onClickLabel = "预览图片",
                                                    onClick = { preview(id) },
                                                    onLongClickLabel = "打开消息菜单",
                                                    onLongClick = { menu = true },
                                                ),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            if (display != null) {
                                                Image(
                                                    bitmap = display.asImageBitmap(),
                                                    contentDescription = if (loaded == null) "图片占位" else "图片缩略图",
                                                    modifier = Modifier.fillMaxSize(),
                                                    contentScale = ContentScale.Crop,
                                                )
                                            } else {
                                                Icon(
                                                    Icons.Default.Image,
                                                    contentDescription = "图片加载中",
                                                    modifier = Modifier.size(26.dp),
                                                    tint = palette.muted.copy(alpha = 0.6f),
                                                )
                                            }
                                            if (attachment?.type?.startsWith("image/gif") == true) {
                                                Text(
                                                    "GIF",
                                                    modifier = Modifier
                                                        .align(Alignment.BottomEnd)
                                                        .padding(8.dp)
                                                        .background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(6.dp))
                                                        .padding(horizontal = 6.dp, vertical = 2.dp),
                                                    color = Color.White,
                                                    style = MaterialTheme.typography.labelSmall,
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    otherMedia.forEachIndexed { index, id ->
                        val attachment = row.attachments[id]
                        val placeholder = remember(attachment?.thumb) {
                            attachment?.thumb?.let { hash ->
                                runCatching { ThumbHash.parse(hash.toByteArray()).toPlaceholderBitmap() }.getOrNull()
                            }
                        }
                        if (placeholder != null) key(row.id, id) {
                            val loaded = thumbnail(id)
                            val image = loaded ?: placeholder
                            val description = if (loaded == null) "视频占位" else "视频封面"
                            val video = attachment?.type?.startsWith("video/") == true
                            val size = Modifier.width(if (video) 210.dp else 156.dp).heightIn(max = 260.dp)
                                .aspectRatio(image.width.toFloat() / image.height)
                            if (video) {
                                Box(size.clip(RoundedCornerShape(14.dp)).background(Color.Black).combinedClickable(
                                    role = Role.Button, onClickLabel = "播放视频", onClick = { preview(id) }, onLongClickLabel = "打开消息菜单", onLongClick = { menu = true }
                                ), contentAlignment = Alignment.Center) {
                                    Image(image.asImageBitmap(), description, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                                    Icon(Icons.Default.PlayArrow, null, Modifier.size(44.dp)
                                        .background(Color.Black.copy(alpha = .55f), CircleShape)
                                        .padding(8.dp), tint = Color.White)
                                    attachment.durationMillis?.let { duration ->
                                        Text(playbackTime(duration), Modifier.align(Alignment.BottomEnd).padding(8.dp)
                                            .background(Color.Black.copy(alpha = .6f), RoundedCornerShape(6.dp))
                                            .padding(horizontal = 6.dp, vertical = 2.dp), color = Color.White,
                                            style = MaterialTheme.typography.labelMedium)
                                    }
                                }
                            }
                        }
                        attachment?.let {
                            val time = it.durationMillis?.let { ms -> " · " + playbackTime(ms) }.orEmpty()
                            when {
                                it.type.startsWith("audio/") -> {
                                    Row(
                                        modifier = Modifier.clickable { preview(id) }.padding(vertical = 2.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(30.dp)
                                                .clip(CircleShape)
                                                .background(if (mine) Color.White.copy(alpha = 0.16f) else palette.canvas),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Icon(Icons.Default.GraphicEq, null, Modifier.size(16.dp), tint = bubbleFg)
                                        }
                                        Column(Modifier.weight(1f, fill = false)) {
                                            Text(it.audioTitle() + time, maxLines = 2, style = MaterialTheme.typography.bodyMedium)
                                            if (!mine && !heard) Text("未听", style = MaterialTheme.typography.labelSmall, color = palette.unreadBadge)
                                        }
                                    }
                                }
                                !videoOnly || placeholder == null -> {
                                    if (!it.type.startsWith("video/")) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                                            modifier = Modifier.padding(vertical = 2.dp),
                                        ) {
                                            val docIcon = when (it.document) {
                                                DocumentKind.PDF -> Icons.Default.PictureAsPdf
                                                DocumentKind.TEXT -> Icons.Default.Description
                                                null -> Icons.AutoMirrored.Filled.InsertDriveFile
                                            }
                                            val docTint = when (it.document) {
                                                DocumentKind.PDF -> palette.hangupRed
                                                DocumentKind.TEXT -> palette.accentBlue
                                                null -> palette.accentSlate
                                            }
                                            ImSettingsIconBadge(docIcon, docTint, size = 32.dp)
                                            Column(Modifier.weight(1f, fill = false)) {
                                                Text(it.name.ifBlank { it.type }, maxLines = 2, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodyMedium)
                                                Text(formatAttachmentSize(it.size) + time, style = MaterialTheme.typography.labelSmall, color = bubbleMuted)
                                            }
                                        }
                                    } else {
                                        Text(
                                            it.name.ifBlank { it.type } + time + " · " + formatAttachmentSize(it.size),
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                            style = MaterialTheme.typography.labelSmall,
                                            color = bubbleMuted,
                                        )
                                    }
                                }
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            if (attachment?.type?.startsWith("audio/") == true)
                                TextButton(
                                    onClick = { preview(id) },
                                    colors = actionButtonColors,
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                                ) { Text("播放音频", style = MaterialTheme.typography.labelMedium) }
                            if (attachment?.type?.startsWith("video/") == true)
                                TextButton(
                                    onClick = { preview(id) },
                                    colors = actionButtonColors,
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                                ) { Text("播放视频", style = MaterialTheme.typography.labelMedium) }
                            attachment?.document?.let { document ->
                                TextButton(
                                    onClick = { preview(id) },
                                    colors = actionButtonColors,
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                                ) { Text(document.action, style = MaterialTheme.typography.labelMedium) }
                            }
                            TextButton(
                                onClick = { download(id) },
                                colors = actionButtonColors,
                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp),
                            ) { Text("保存附件 ${index + 1}", style = MaterialTheme.typography.labelMedium) }
                        }
                    }
                }
            }
            // Announce metadata with the bubble instead of separate stops after the avatar.
            val metadata = Modifier.semantics { hideFromAccessibility() }
            if (row.forwardedFrom != null) Text(
                "转发的消息",
                metadata.padding(top = 2.dp),
                style = MaterialTheme.typography.labelSmall,
                color = palette.muted,
            )
            if (pinned) {
                Row(metadata.padding(top = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(Icons.Default.PushPin, null, Modifier.size(13.dp), tint = palette.muted)
                    Text("已置顶", style = MaterialTheme.typography.labelSmall, color = palette.muted)
                }
            }
            Text(
                timestamp,
                metadata.padding(top = 2.dp),
                style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
                color = palette.muted,
            )
            val allowed = if (menu && access != null && (redact != null || pin != null)) {
                // Recreate the state too, so the old grant is never displayed during the next request.
                key(access, row.id, row.revision) {
                    produceState(emptySet<GroupPermission>()) { value = permissions() }.value
                }
            } else emptySet()
            DropdownMenu(
                expanded = menu,
                onDismissRequest = { menu = false },
                containerColor = palette.elevatedSurface,
                shape = RoundedCornerShape(14.dp),
            ) {
                if (redact != null && GroupPermission.MODERATE_MESSAGES in allowed) DropdownMenuItem(
                    text = { Text("移除群消息", color = palette.dangerTint) },
                    leadingIcon = { Icon(Icons.Default.DeleteOutline, null, tint = palette.dangerTint) },
                    onClick = { menu = false; redact() },
                )
                if (pin != null && GroupPermission.PIN_MESSAGES in allowed) {
                    DropdownMenuItem(
                        text = { Text(if (pinned) "取消置顶消息" else "置顶消息") },
                        leadingIcon = { Icon(Icons.Default.PushPin, null) },
                        onClick = { menu = false; pin() },
                    )
                }
                if (readers != null) DropdownMenuItem(
                    text = { Text("已读成员") },
                    leadingIcon = { Icon(Icons.Default.Visibility, null) },
                    onClick = { menu = false; readers() },
                )
                if (canPublish) DropdownMenuItem(
                    text = { Text("回复") },
                    leadingIcon = { Icon(Icons.AutoMirrored.Filled.Reply, null) },
                    onClick = { menu = false; respond() },
                )
                if (row.call == null) {
                    DropdownMenuItem(
                        text = { Text("转发") },
                        leadingIcon = { Icon(Icons.AutoMirrored.Filled.Forward, null) },
                        onClick = { menu = false; forward(false) },
                    )
                    DropdownMenuItem(
                        text = { Text("多选") },
                        leadingIcon = { Icon(Icons.Default.CheckBox, null) },
                        onClick = { menu = false; forward(true) },
                    )
                }
                if (row.media.isNotEmpty()) DropdownMenuItem(
                    text = { Text("复制附件") },
                    leadingIcon = { Icon(Icons.Default.ContentCopy, null) },
                    onClick = { menu = false; copyAttachments() },
                )
                DropdownMenuItem(
                    text = { Text("收藏") },
                    leadingIcon = { Icon(Icons.Default.BookmarkBorder, null) },
                    onClick = { menu = false; save() },
                )
                if (mine) {
                    if (canPublish && row.text.isNotEmpty()) DropdownMenuItem(
                        text = { Text("编辑") },
                        leadingIcon = { Icon(Icons.Default.Edit, null) },
                        onClick = { menu = false; edit() },
                    )
                    DropdownMenuItem(
                        text = { Text("撤回", color = palette.dangerTint) },
                        leadingIcon = { Icon(Icons.AutoMirrored.Filled.Undo, null, tint = palette.dangerTint) },
                        onClick = { menu = false; withdraw = true },
                    )
                }
            }
        }
    }
    if (withdraw) ConfirmDialog("撤回消息", "确定撤回这条消息？", { withdraw = false }, retract)
}

@Composable
private fun StagedPhotosStrip(
    uris: List<android.net.Uri>,
    enabled: Boolean,
    onRemove: (android.net.Uri) -> Unit,
    onAddMore: () -> Unit,
    onClear: () -> Unit,
) {
    val palette = currentImPalette()
    val context = LocalContext.current
    Surface(
        color = palette.fieldSurface,
        modifier = Modifier.fillMaxWidth().testTag("staged-photos-strip"),
    ) {
        Column(Modifier.padding(horizontal = 12.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                Text(
                    "已选 ${uris.size}/10 张照片",
                    style = MaterialTheme.typography.labelMedium,
                    color = palette.muted,
                    modifier = Modifier.weight(1f),
                )
                TextButton(
                    onClick = onClear,
                    enabled = enabled,
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                ) { Text("清空", style = MaterialTheme.typography.labelMedium) }
            }
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                items(uris, key = { it.toString() }) { uri ->
                    var thumb by remember(uri) { mutableStateOf<android.graphics.Bitmap?>(null) }
                    LaunchedEffect(uri) {
                        thumb = withContext(Dispatchers.IO) {
                            runCatching {
                                val opts = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                                context.contentResolver.openInputStream(uri)?.use {
                                    android.graphics.BitmapFactory.decodeStream(it, null, opts)
                                }
                                val maxEdge = maxOf(opts.outWidth, opts.outHeight).coerceAtLeast(1)
                                var sample = 1
                                while (maxEdge / (sample * 2) >= 180) sample *= 2
                                val decodeOpts = android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }
                                context.contentResolver.openInputStream(uri)?.use {
                                    android.graphics.BitmapFactory.decodeStream(it, null, decodeOpts)
                                }
                            }.getOrNull()
                        }
                    }
                    Box(Modifier.size(64.dp)) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .clip(RoundedCornerShape(10.dp))
                                .background(palette.canvas),
                            contentAlignment = Alignment.Center,
                        ) {
                            val bmp = thumb
                            if (bmp != null) {
                                Image(bmp.asImageBitmap(), "待发送照片", Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                            } else {
                                Icon(Icons.Default.Image, null, Modifier.size(20.dp), tint = palette.muted)
                            }
                        }
                        if (enabled) {
                            Box(
                                modifier = Modifier
                                    .align(Alignment.TopEnd)
                                    .padding(3.dp)
                                    .size(20.dp)
                                    .clip(CircleShape)
                                    .background(Color.Black.copy(alpha = 0.65f))
                                    .clickable { onRemove(uri) },
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(Icons.Default.Close, "移除照片", Modifier.size(13.dp), tint = Color.White)
                            }
                        }
                    }
                }
                if (uris.size < 10 && enabled) {
                    item(key = "add-more-photo") {
                        Box(
                            modifier = Modifier
                                .size(64.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(palette.canvas)
                                .border(1.dp, palette.hairline, RoundedCornerShape(10.dp))
                                .clickable(onClick = onAddMore),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Default.Add, "继续添加照片", tint = palette.muted)
                        }
                    }
                }
            }
        }
    }
}

@Composable
internal fun MultiPhotoPreview(
    mediaIds: List<UUID>,
    initialIndex: Int,
    attachments: Map<UUID, AttachmentInfo>,
    playing: Pair<UUID, DisplayImage>?,
    load: suspend (UUID, Boolean, (Long, Long) -> Unit) -> DisplayImage?,
    onPlayed: (UUID, DisplayImage?) -> Unit,
    onSave: (UUID) -> Unit,
    onSaveSticker: (UUID) -> Unit,
    dismiss: () -> Unit,
) {
    val safeStart = initialIndex.coerceIn(0, (mediaIds.size - 1).coerceAtLeast(0))
    val pagerState = rememberPagerState(initialPage = safeStart) { mediaIds.size }
    var chromeVisible by remember { mutableStateOf(true) }
    var pageZoomed by remember { mutableStateOf(false) }
    val currentMedia = mediaIds.getOrNull(pagerState.currentPage) ?: return
    val currentAttachment = attachments[currentMedia]
    val currentGif = currentAttachment?.type?.startsWith("image/gif") == true
    val canSaveSticker = currentAttachment?.type?.startsWith("image/") == true &&
        currentAttachment.size in 1..MAX_STICKER_BYTES.toLong()

    // Per-page "original requested" toggle & retry counter keyed by media UUID.
    val originalRequested = remember { mutableStateMapOf<UUID, Boolean>() }
    val retryAttempts = remember { mutableStateMapOf<UUID, Int>() }
    val loadedImages = remember { mutableStateMapOf<UUID, DisplayImage?>() }
    val loadingPages = remember { mutableStateMapOf<UUID, Boolean>() }
    val failedPages = remember { mutableStateMapOf<UUID, Boolean>() }
    val progressPages = remember { mutableStateMapOf<UUID, Float>() }
    var gifPlaying by rememberSaveable { mutableStateOf(true) }

    fun close() {
        if (currentGif) {
            onPlayed(currentMedia, loadedImages[currentMedia]?.takeIf { it !is DisplayImage.Still && gifPlaying })
        }
        dismiss()
    }

    Dialog(::close, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            HorizontalPager(
                state = pagerState,
                userScrollEnabled = !pageZoomed,
                key = { mediaIds[it] },
                modifier = Modifier.fillMaxSize().testTag("multi-photo-pager"),
            ) { page ->
                val mediaId = mediaIds[page]
                val info = attachments[mediaId]
                val gif = info?.type?.startsWith("image/gif") == true
                val wantOriginal = originalRequested[mediaId] ?: gif
                val attempt = retryAttempts[mediaId] ?: 0
                val cached = playing?.takeIf { it.first == mediaId }?.second
                var scale by remember(mediaId) { mutableFloatStateOf(1f) }
                var pan by remember(mediaId) { mutableStateOf(Offset.Zero) }

                LaunchedEffect(pagerState.currentPage, scale) {
                    if (pagerState.currentPage == page) {
                        pageZoomed = scale > 1.02f
                    }
                }

                LaunchedEffect(mediaId, wantOriginal, attempt) {
                    loadingPages[mediaId] = true
                    failedPages[mediaId] = false
                    progressPages[mediaId] = 0f
                    try {
                        val result = cached ?: load(mediaId, wantOriginal) { done, total ->
                            progressPages[mediaId] = if (total > 0) done.toFloat() / total else 0f
                        }
                        if (result == null) {
                            failedPages[mediaId] = true
                        } else {
                            loadedImages[mediaId] = result
                        }
                    } catch (cancel: kotlinx.coroutines.CancellationException) {
                        throw cancel
                    } catch (_: Exception) {
                        failedPages[mediaId] = true
                    } finally {
                        loadingPages[mediaId] = false
                    }
                }

                val content = loadedImages[mediaId] ?: cached
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .clipToBounds()
                        .pointerInput(mediaId, content) {
                            detectTapGestures(
                                onDoubleTap = {
                                    if (scale > 1.05f) {
                                        scale = 1f
                                        pan = Offset.Zero
                                    } else {
                                        scale = 2.5f
                                    }
                                },
                                onTap = { chromeVisible = !chromeVisible },
                            )
                        }
                        .then(
                            if (scale > 1.02f) {
                                Modifier.pointerInput(mediaId, content) {
                                    detectTransformGestures { _, drag, zoom, _ ->
                                        val nextScale = (scale * zoom).coerceIn(1f, 5f)
                                        val maxX = ((size.width * (nextScale - 1f)) / 2f).coerceAtLeast(0f)
                                        val maxY = ((size.height * (nextScale - 1f)) / 2f).coerceAtLeast(0f)
                                        val nextPan = if (nextScale <= 1.01f) Offset.Zero else Offset(
                                            (pan.x + drag.x).coerceIn(-maxX, maxX),
                                            (pan.y + drag.y).coerceIn(-maxY, maxY),
                                        )
                                        scale = nextScale
                                        pan = nextPan
                                    }
                                }
                            } else {
                                Modifier
                            },
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    if (content != null) {
                        val ratio = (content.width.toFloat() / content.height.coerceAtLeast(1)).coerceIn(0.1f, 10f)
                        val stageModifier = Modifier
                            .fillMaxWidth()
                            .aspectRatio(ratio, matchHeightConstraintsFirst = false)
                            .graphicsLayer {
                                scaleX = scale
                                scaleY = scale
                                translationX = pan.x
                                translationY = pan.y
                            }
                        if (content is DisplayImage.Still) {
                            val reveal = remember(content) { Animatable(0f) }
                            LaunchedEffect(content) { reveal.animateTo(1f, tween(300)) }
                            ProgressivePixelReveal(
                                content.image,
                                { reveal.value },
                                stageModifier,
                                if (wantOriginal) "附件原图" else "附件预览",
                            )
                        } else {
                            content.Render("附件动图", stageModifier, gifPlaying)
                        }
                    } else if (loadingPages[mediaId] == true) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.5.dp)
                    }
                }
            }

            val isLoading = loadingPages[currentMedia] == true
            val isFailed = failedPages[currentMedia] == true
            val currentProgress = progressPages[currentMedia] ?: 0f
            val isOriginal = originalRequested[currentMedia] ?: currentGif
            val currentContent = loadedImages[currentMedia]

            if (chromeVisible || isLoading || isFailed) {
                Row(
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .fillMaxWidth()
                        .background(Color.Black.copy(alpha = 0.52f))
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = if (mediaIds.size > 1) {
                            "${pagerState.currentPage + 1} / ${mediaIds.size}"
                        } else if (currentGif) {
                            "GIF 动图"
                        } else if (isOriginal) {
                            "原图"
                        } else {
                            "图片预览"
                        },
                        modifier = Modifier.weight(1f),
                        color = Color.White,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.14f)) {
                        IconButton(::close) {
                            Icon(Icons.Default.Close, "关闭预览", tint = Color.White)
                        }
                    }
                }

                Column(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(Color.Black.copy(alpha = 0.56f))
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (isLoading) {
                        if (currentProgress > 0f) LinearProgressIndicator(
                            progress = { currentProgress },
                            modifier = Modifier.fillMaxWidth(),
                            color = Color.White,
                            trackColor = Color.White.copy(alpha = 0.2f),
                        ) else LinearProgressIndicator(
                            modifier = Modifier.fillMaxWidth(),
                            color = Color.White,
                            trackColor = Color.White.copy(alpha = 0.2f),
                        )
                    }
                    if (isFailed) {
                        Text("加载失败，请重试或保存后打开", color = Color(0xFFFF8F8A), style = MaterialTheme.typography.bodySmall)
                        TextButton(
                            onClick = { retryAttempts[currentMedia] = (retryAttempts[currentMedia] ?: 0) + 1 },
                            colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                        ) { Text("重试") }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (currentContent != null && currentContent !is DisplayImage.Still) {
                            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                                TextButton(
                                    onClick = { gifPlaying = !gifPlaying },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                                ) { Text(if (gifPlaying) "暂停动图" else "继续播放") }
                            }
                        }
                        if (!isOriginal) {
                            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                                TextButton(
                                    onClick = { originalRequested[currentMedia] = true },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                                ) { Text("查看原图") }
                            }
                        }
                        if (canSaveSticker) {
                            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                                TextButton(
                                    onClick = { onSaveSticker(currentMedia) },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                                ) { Text("添表情") }
                            }
                        }
                        Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                            TextButton(
                                onClick = { onSave(currentMedia) },
                                colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                            ) {
                                Icon(Icons.Default.Download, null, Modifier.size(16.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("保存")
                            }
                        }
                    }
                }
            }
        }
    }
}


@Composable
internal fun PhotoPreview(hasPreview: Boolean,
    gif: Boolean, cached: DisplayImage? = null,
    load: suspend (Boolean, (Long, Long) -> Unit) -> DisplayImage?,
    onPlayed: (DisplayImage?) -> Unit = {}, dismiss: () -> Unit) {
    var original by rememberSaveable { mutableStateOf(!hasPreview) }
    var attempt by remember { mutableIntStateOf(0) }
    var image by remember { mutableStateOf(cached) }
    var playing by rememberSaveable { mutableStateOf(true) }
    var progress by remember { mutableFloatStateOf(0f) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var scale by remember { mutableFloatStateOf(1f) }
    var pan by remember { mutableStateOf(Offset.Zero) }
    var chromeVisible by remember { mutableStateOf(true) }
    LaunchedEffect(original, attempt) {
        loading = true
        failed = false
        progress = 0f
        try {
            val result = cached ?: load(original) { done, total ->
                progress = done.toFloat() / total
            }
            if (result == null) failed = true else image = result
        } catch (cancel: kotlinx.coroutines.CancellationException) {
            throw cancel
        } catch (_: Exception) {
            failed = true
        } finally { loading = false }
    }
    fun close() {
        if (gif) onPlayed(image?.takeIf { it !is DisplayImage.Still && playing })
        dismiss()
    }
    Dialog(::close, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black),
        ) {
            // Zoomable full-screen image stage
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .clipToBounds()
                    .pointerInput(image) {
                        detectTapGestures(
                            onDoubleTap = {
                                if (scale > 1.05f) {
                                    scale = 1f
                                    pan = Offset.Zero
                                } else {
                                    scale = 2.5f
                                }
                            },
                            onTap = { chromeVisible = !chromeVisible },
                        )
                    }
                    .pointerInput(image) {
                        detectTransformGestures { _, drag, zoom, _ ->
                            val nextScale = (scale * zoom).coerceIn(1f, 5f)
                            val maxX = ((size.width * (nextScale - 1f)) / 2f).coerceAtLeast(0f)
                            val maxY = ((size.height * (nextScale - 1f)) / 2f).coerceAtLeast(0f)
                            val nextPan = if (nextScale <= 1.01f) Offset.Zero else Offset(
                                (pan.x + drag.x).coerceIn(-maxX, maxX),
                                (pan.y + drag.y).coerceIn(-maxY, maxY),
                            )
                            scale = nextScale
                            pan = nextPan
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                image?.let { content ->
                    val ratio = (content.width.toFloat() / content.height.coerceAtLeast(1)).coerceIn(0.1f, 10f)
                    val stageModifier = Modifier
                        .fillMaxWidth()
                        .aspectRatio(ratio, matchHeightConstraintsFirst = false)
                        .graphicsLayer {
                            scaleX = scale
                            scaleY = scale
                            translationX = pan.x
                            translationY = pan.y
                        }
                    if (content is DisplayImage.Still) {
                        val reveal = remember(content) { Animatable(0f) }
                        LaunchedEffect(content) { reveal.animateTo(1f, tween(350)) }
                        ProgressivePixelReveal(
                            content.image,
                            { reveal.value },
                            stageModifier,
                            if (original && !loading && !failed) "附件原图" else "附件预览",
                        )
                    } else {
                        content.Render("附件动图", stageModifier, playing)
                    }
                }
            }

            // Floating translucent top bar
            if (chromeVisible || loading || failed) {
                Row(
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .fillMaxWidth()
                        .background(Color.Black.copy(alpha = 0.52f))
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = if (gif) "GIF 动图" else if (original) "原图" else "图片预览",
                        modifier = Modifier.weight(1f),
                        color = Color.White,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Surface(
                        shape = CircleShape,
                        color = Color.White.copy(alpha = 0.14f),
                    ) {
                        IconButton(::close) {
                            Icon(Icons.Default.Close, "关闭预览", tint = Color.White)
                        }
                    }
                }
            }

            // Floating translucent bottom HUD
            if (chromeVisible || loading || failed) {
                Column(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(Color.Black.copy(alpha = 0.56f))
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (image is DisplayImage.Still && gif) {
                        Text("仅显示静态预览", color = Color.White.copy(alpha = 0.78f), style = MaterialTheme.typography.bodySmall)
                    }
                    if (loading) {
                        if (progress > 0f) LinearProgressIndicator(
                            progress = { progress },
                            modifier = Modifier.fillMaxWidth(),
                            color = Color.White,
                            trackColor = Color.White.copy(alpha = 0.2f),
                        ) else LinearProgressIndicator(
                            modifier = Modifier.fillMaxWidth(),
                            color = Color.White,
                            trackColor = Color.White.copy(alpha = 0.2f),
                        )
                        TextButton(dismiss, colors = ButtonDefaults.textButtonColors(contentColor = Color.White)) {
                            Text("取消加载")
                        }
                    }
                    if (failed) {
                        Text("加载失败，请重试或保存后打开", color = Color(0xFFFF8F8A), style = MaterialTheme.typography.bodySmall)
                        TextButton({ attempt++ }, colors = ButtonDefaults.textButtonColors(contentColor = Color.White)) {
                            Text("重试")
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (image != null && image !is DisplayImage.Still) {
                            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                                TextButton(
                                    onClick = { playing = !playing },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                                ) { Text(if (playing) "暂停动图" else "继续播放") }
                            }
                        }
                        if (!original) {
                            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                                TextButton(
                                    onClick = { original = true },
                                    colors = ButtonDefaults.textButtonColors(contentColor = Color.White),
                                ) { Text("查看原图") }
                            }
                        }
                    }
                }
            }
        }
    }
}


@Composable
internal fun VideoSendDialog(cancel: () -> Unit, send: (Boolean) -> Unit) {
    var original by rememberSaveable { mutableStateOf(false) }
    AlertDialog(onDismissRequest = cancel, title = { Text("发送视频") },
        properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
        modifier = Modifier.padding(horizontal = 20.dp),
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Row(Modifier.fillMaxWidth().toggleable(original, role = Role.Checkbox) { original = it }
                    .heightIn(min = 48.dp).padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(original, null)
                    Text("发送原视频", Modifier.padding(start = 8.dp))
                }
                Text(if (original) "保留原始画质和拍摄信息，文件不能超过 50 MB。"
                    else "压缩为 MP4，最大 50 MB。设备无法转码时，符合大小限制的原视频将直接发送。")
            }
        },
        confirmButton = { TextButton({ send(original) }) { Text(if (original) "发送" else "压缩并发送") } },
        dismissButton = { TextButton(cancel) { Text("取消") } })
}
