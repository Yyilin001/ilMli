@file:OptIn(ExperimentalMaterial3Api::class)
package com.composeim

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.*
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import com.composeim.client.*
import java.util.UUID
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.collections.immutable.persistentListOf

@Composable
internal fun NativeTheme(content: @Composable () -> Unit) {
    val appearance = rememberImAppearanceState()
    val dark = when (appearance.mode) {
        ImAppearanceMode.SYSTEM -> isSystemInDarkTheme()
        ImAppearanceMode.LIGHT -> false
        ImAppearanceMode.DARK -> true
    }
    val palette = if (dark) DarkImPalette else LightImPalette
    val scheme = if (dark) nativeDarkColorScheme() else nativeLightColorScheme()
    CompositionLocalProvider(
        LocalImPalette provides palette,
        LocalImAppearance provides appearance,
    ) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}

@Composable
internal fun NativeApp(model: NativeModel) {
    // Account restoration may still be reading disk when the Activity is paused.
    androidx.lifecycle.compose.LifecycleResumeEffect(model) {
        model.foreground(true)
        onPauseOrDispose { model.foreground(false) }
    }
    val state by model.ui.collectAsStateWithLifecycle()
    NativeTheme {
        Surface(Modifier.fillMaxSize()) {
            key(state.id) {
                when {
                    state.starting -> Box(contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                    state.id == null -> SignIn(state.busy, model.configured, state.sessionRejected, model::signIn) { model.security(SecurityAction.RECOVER) }
                    else -> {
                        Workspace(state, model)
                        model.creator?.let { creator ->
                            val creation by creator.state.collectAsStateWithLifecycle()
                            if (creation.visible) CreateGroupDialog(creation, state.people, creator)
                        }
                        state.nameEditor?.let { editor ->
                            model.names?.let { controller -> key(editor.session) { NameDialog(editor, controller) } }
                        }
                        state.invitations.screen?.let { screen ->
                            model.invitations?.let { controller ->
                                key(state.id) { InvitationDialog(screen, state.invitations, controller, inCall = state.call != null) }
                            }
                        }
                        state.call?.let { call -> key(call.id) { CallOverlay(call, state, model) } }
                    }
                }
                state.security?.let { action -> key(action) { SecurityDialog(action, state, model) } }
                val bar = remember { SnackbarHostState() }
                LaunchedEffect(state.notice) {
                    state.notice?.let {
                        bar.showSnackbar(it)
                        model.notice(null)
                    }
                }
                val chat = state.selected != null
                Box(Modifier.fillMaxSize().safeDrawingPadding().imePadding()
                    .padding(horizontal = 16.dp, vertical = if (chat) 66.dp else 88.dp),
                    contentAlignment = if (chat) Alignment.TopCenter else Alignment.BottomCenter) {
                    // Informational notices have no actions. Keep underlying gestures available.
                    SnackbarHost(bar) { message ->
                        Text(message.visuals.message, Modifier
                            .background(MaterialTheme.colorScheme.inverseSurface, RoundedCornerShape(12.dp))
                            .padding(horizontal = 18.dp, vertical = 12.dp),
                            color = MaterialTheme.colorScheme.inverseOnSurface, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }
}

private data class MatchesPage(val room: UUID)
private enum class Page(val title: String) { HOME(""), SEARCH("搜索"), SAVED("收藏"), STICKERS("表情包"), PRIVACY("隐私设置"), DEVICES("登录设备"), ARCHIVE("已归档"), GROUPS("我的群组"), REQUESTS("新的朋友"),
    LIBRARY("文件与存储"), FILES("浏览文件"), TRANSFERS("传输任务"), STORAGE("管理存储空间"), NETWORK("下载与网络");
    val inLibrary get() = this == FILES || this == TRANSFERS || this == STORAGE || this == NETWORK
}
private data class SavedPage(val id: UUID)
private data class ChatPage(val id: UUID)

@Composable
internal fun Workspace(snapshot: ClientState, model: NativeModel) {
    // NavDisplay retains entries by route while the inbox continues to change.
    val state by rememberUpdatedState(snapshot)
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var page by rememberSaveable { mutableStateOf(Page.HOME) }
    var favorite by rememberSaveable { mutableStateOf<UUID?>(null) }
    val favorites = rememberLazyListState()
    LaunchedEffect(page, favorite, state.online, state.position) {
        if (page == Page.SAVED) model.favorites(focus = favorite)
    }
    val inbox = rememberLazyListState()
    var searchText by rememberSaveable { mutableStateOf("") }
    var resultRoom by rememberSaveable { mutableStateOf<UUID?>(null) }
    val contactFocus = remember { FocusRequester() }
    val keyboard = LocalSoftwareKeyboardController.current
    fun enterSearch() {
        searchText = ""
        page = Page.SEARCH
    }
    var direct by remember { mutableStateOf(false) }
    if (direct) EditDialog("输入对方的公开 ID", "", { direct = false }, model::directByHandle, action = "发起私聊")
    var adding by rememberSaveable { mutableStateOf<String?>(null) }
    LaunchedEffect(state.incomingContact) {
        val handle = state.incomingContact ?: return@LaunchedEffect
        if (state.selected != null) model.open(null)
        direct = false
        resultRoom = null
        favorite = null
        page = Page.HOME
        tab = 1
        adding = handle
        model.consumeContact(handle)
    }
    adding?.let { initial ->
        key(initial) {
            FriendLookup(model, state.profile?.takeIf { it.user == state.id?.user }?.handle, state.call != null, initial,
                incoming = state.people.count { it.status == RelationshipStatus.INCOMING },
                requests = { adding = null; page = Page.REQUESTS },
                dismiss = { adding = null })
        }
    }
    val contacts = rememberLazyListState()
    val groups = rememberLazyListState()
    val requests = rememberLazyListState()
    var groupSearch by rememberSaveable { mutableStateOf("") }
    var groupPages by rememberSaveable { mutableIntStateOf(1) }
    val profile = rememberLazyListState()
    val labels = listOf("消息", "联系人", "我的")
    val stack = persistentListOf<Any>(Page.HOME).builder().apply {
        if (page.inLibrary) add(Page.LIBRARY)
        if (page != Page.HOME) add(page)
        resultRoom?.let { add(MatchesPage(it)) }
        favorite?.let { add(SavedPage(it)) }
        state.selected?.let { add(ChatPage(it)) }
    }.build()
    fun back() {
        when {
            state.selected != null -> model.open(null)
            favorite != null -> favorite = null
            resultRoom != null -> resultRoom = null
            page.inLibrary -> page = Page.LIBRARY
            else -> page = Page.HOME
        }
    }
    fun transitionStyleFor(route: Any): ImNavTransitionStyle = when (route) {
        Page.SEARCH -> ImNavTransitionStyle.SEARCH_FADE
        else -> ImNavTransitionStyle.IOS_SLIDE
    }
    NavDisplay(
        backStack = stack,
        onBack = { back() },
        transitionSpec = ImNavTransitions.iosPush(),
        popTransitionSpec = ImNavTransitions.iosPop(),
        predictivePopTransitionSpec = ImNavTransitions.iosPredictivePop(),
        entryProvider = { route ->
        NavEntry(route, metadata = ImNavTransitions.metadataFor(transitionStyleFor(route))) {
            if (route is ChatPage) {
                ChatRoom(route.id, state, model, ::back)
            } else if (route is MatchesPage) {
                val conversation = state.rooms.firstOrNull { it.entry.room == route.room && it.status is ConversationStatus.Ready }
                if (conversation == null) {
                    LaunchedEffect(route) { if (resultRoom == route.room) resultRoom = null }
                } else Scaffold(topBar = {
                    TopAppBar(title = { Text(conversation.displayTitle(state, model), maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        navigationIcon = { BackButton(::back) })
                }) { padding ->
                    Box(Modifier.padding(padding).consumeWindowInsets(padding).imePadding()) {
                        Search(state, model, route.room, initialQuery = searchText)
                    }
                }
            } else if (route is SavedPage) {
                SavedDetail(route.id, state, model, ::back)
            } else {
                val screen = route as Page
                val home = screen == Page.HOME
                val palette = currentImPalette()
                var showCreateMenu by remember { mutableStateOf(false) }
                var showConnectionSheet by remember { mutableStateOf(false) }
                if (showConnectionSheet) {
                    AlertDialog(
                        onDismissRequest = { showConnectionSheet = false },
                        title = { Text(if (state.online) "连接状态正常" else "正在重新连接") },
                        text = {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Text(if (state.online) "实时通道已建立，消息与会话状态保持同步。" else "当前与实时网关断开，恢复网络后将自动重连并同步。")
                                state.position?.let {
                                    Text("同步状态：已同步", color = palette.muted, style = MaterialTheme.typography.bodySmall)
                                }
                            }
                        },
                        confirmButton = { TextButton({ showConnectionSheet = false }) { Text("好") } },
                    )
                }
                Scaffold(
                    containerColor = if (screen in setOf(Page.PRIVACY, Page.DEVICES, Page.LIBRARY, Page.STORAGE, Page.NETWORK) || (home && tab == 2))
                        palette.groupedCanvas else palette.canvas,
                    topBar = {
                    TopAppBar(
                        colors = TopAppBarDefaults.topAppBarColors(
                            containerColor = if (screen in setOf(Page.PRIVACY, Page.DEVICES, Page.LIBRARY, Page.STORAGE, Page.NETWORK) || (home && tab == 2))
                                palette.groupedCanvas else palette.canvas,
                            titleContentColor = palette.ink,
                            navigationIconContentColor = palette.ink,
                            actionIconContentColor = palette.ink,
                        ),
                        title = {
                            if (home && tab == 0) {
                                Row(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(10.dp))
                                        .clickable { showConnectionSheet = true }
                                        .padding(vertical = 4.dp, horizontal = 2.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text(labels[tab], fontWeight = FontWeight.Bold)
                                    Box(
                                        modifier = Modifier
                                            .size(8.dp)
                                            .clip(CircleShape)
                                            .background(if (state.online) palette.acceptGreen else palette.accentOrange),
                                    )
                                }
                            } else {
                                Text(if (home) labels[tab] else screen.title, fontWeight = FontWeight.Bold)
                            }
                        },
                        navigationIcon = { if (!home) BackButton(::back) },
                        actions = {
                            if (!state.online) Text("连接中…", style = MaterialTheme.typography.labelMedium,
                                color = palette.muted, modifier = Modifier.padding(end = 8.dp))
                            if (home && tab == 0) IconButton(::enterSearch) { Icon(Icons.Default.Search, "搜索") }
                            if (home && tab == 0) {
                                Box {
                                    IconButton({ showCreateMenu = true }) { Icon(Icons.Default.Add, "新建私聊") }
                                    DropdownMenu(showCreateMenu, { showCreateMenu = false }) {
                                        DropdownMenuItem(
                                            text = { Text("新建私聊") },
                                            leadingIcon = { Icon(Icons.Default.ChatBubbleOutline, null) },
                                            onClick = { showCreateMenu = false; direct = true },
                                        )
                                        if (model.creator != null) {
                                            DropdownMenuItem(
                                                text = { Text("发起群聊") },
                                                leadingIcon = { Icon(Icons.Default.GroupAdd, null) },
                                                onClick = { showCreateMenu = false; model.creator?.show() },
                                            )
                                        }
                                        if (model.invitations != null) {
                                            DropdownMenuItem(
                                                text = { Text("通过邀请加入群聊") },
                                                leadingIcon = { Icon(Icons.Default.QrCodeScanner, null) },
                                                onClick = { showCreateMenu = false; model.invitations?.open(InviteScreen.Input()) },
                                            )
                                        }
                                        DropdownMenuItem(
                                            text = { Text("添加好友") },
                                            leadingIcon = { Icon(Icons.Default.PersonAdd, null) },
                                            onClick = { showCreateMenu = false; adding = "" },
                                        )
                                    }
                                }
                            }
                            if (screen == Page.REQUESTS) IconButton({ adding = "" }) { Icon(Icons.Default.PersonAdd, "添加好友") }
                            if (home && tab == 1) {
                                IconButton({ adding = "" }) { Icon(Icons.Default.PersonAdd, "添加好友") }
                                IconButton(model::people) { Icon(Icons.Default.Refresh, "刷新") }
                            }
                        })
                }, bottomBar = {
                    if (home) {
                        Column {
                            HorizontalDivider(thickness = 0.75.dp, color = palette.hairline)
                            NavigationBar(
                                containerColor = palette.canvas,
                                tonalElevation = 0.dp,
                            ) {
                                val icons = listOf(Icons.Default.ChatBubble, Icons.Default.Contacts, Icons.Default.Person)
                                val unreadCount = state.roomSections.unread
                                val incomingRequests = remember(state.people) {
                                    state.people.count { it.status == RelationshipStatus.INCOMING }
                                }
                                labels.forEachIndexed { index, label ->
                                    NavigationBarItem(
                                        selected = tab == index,
                                        onClick = { tab = index },
                                        colors = NavigationBarItemDefaults.colors(
                                            selectedIconColor = palette.ink,
                                            selectedTextColor = palette.ink,
                                            indicatorColor = palette.fieldSurface,
                                            unselectedIconColor = palette.muted,
                                            unselectedTextColor = palette.muted,
                                        ),
                                        icon = {
                                            BadgedBox(badge = {
                                                when {
                                                    index == 0 && unreadCount > 0 -> ImUnreadBadge(unreadCount.coerceAtMost(999L).toInt())
                                                    index == 1 && incomingRequests > 0 -> ImUnreadBadge(incomingRequests)
                                                }
                                            }) {
                                                Icon(icons[index], null)
                                            }
                                        },
                                        label = { Text(label) },
                                        modifier = Modifier.semantics {
                                            if (index == 0 && unreadCount > 0) stateDescription = "$unreadCount 条未读"
                                        },
                                    )
                                }
                            }
                        }
                    }
                }) { padding ->
                    Box(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding).imePadding()) {
                        when (screen) {
                            Page.SEARCH -> Search(state, model, initialQuery = searchText, editQuery = { searchText = it },
                                showMatches = { keyboard?.hide(); resultRoom = it })
                            Page.REQUESTS -> FriendRequests(state, model, requests) { adding = "" }
                            Page.GROUPS -> GroupDirectoryScreen(state, model, groups, groupSearch, groupPages,
                                search = { groupSearch = it; groupPages = 1 }, more = { groupPages++ })
                            Page.SAVED -> Saved(state, model, favorites) { favorite = it }
                            Page.LIBRARY -> LibraryHome({ page = Page.FILES }, { page = Page.TRANSFERS }, { page = Page.STORAGE }, { page = Page.NETWORK })
                            Page.FILES -> FileBrowser(state, model)
                            Page.TRANSFERS -> TransferList(state, model)
                            Page.STORAGE -> StorageManager(model)
                            Page.NETWORK -> state.id?.let { NetworkSettings(it) }
                            Page.STICKERS -> StickerLibrary(model, state.stickers)
                            Page.DEVICES -> DevicesPage(state, model)
                            Page.PRIVACY -> Privacy(state, model)
                            Page.ARCHIVE -> Rooms(state, rememberLazyListState(), true, model) {}
                            Page.HOME -> when (tab) {
                                0 -> PullSearch(inbox, ::enterSearch) {
                                    Rooms(state, inbox, false, model) { page = Page.ARCHIVE }
                                }
                                1 -> PullSearch(contacts, { contactFocus.requestFocus(); keyboard?.show() }) {
                                    People(state, contacts, model, contactFocus, add = { adding = "" },
                                        requests = { page = Page.REQUESTS }, groups = { page = Page.GROUPS })
                                }
                                else -> Me(state, profile, model) { page = it }
                            }
                        }
                    }
                }
            }
        }
    })
}

@Composable
internal fun BackButton(back: () -> Unit) {
    IconButton(back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "返回") }
}

internal fun Conversation.title(display: ProfileResult? = null) = (display as? ProfileResult.Visible)?.name
    ?: details.name?.takeIf { it.isNotBlank() && display != ProfileResult.Unavailable }
    ?: (if (entry.kind == ConversationKind.GROUP) "群聊 " else "会话 ") + entry.room.toString().take(6)

@Composable
internal fun Avatar(
    name: String,
    bitmap: android.graphics.Bitmap? = null,
    size: androidx.compose.ui.unit.Dp = 46.dp,
    directory: Boolean = false,
) {
    val palette = currentImPalette()
    val shape = RoundedCornerShape(percent = 30)
    Surface(
        shape = shape,
        color = if (directory) palette.fieldSurface else palette.segmentActiveSurface,
        border = BorderStroke(0.5.dp, palette.hairline),
    ) {
        Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            if (bitmap != null) {
                Image(
                    bitmap = bitmap.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize(),
                )
            } else {
                Text(
                    text = name.take(name.offsetByCodePoints(0, if (name.isEmpty()) 0 else 1)),
                    color = palette.ink,
                    fontWeight = FontWeight.SemiBold,
                    style = if (size >= 60.dp) MaterialTheme.typography.titleLarge else MaterialTheme.typography.titleMedium,
                )
            }
        }
    }
}

@Composable
internal fun Rooms(state: ClientState, scroll: LazyListState, archived: Boolean, model: NativeModel, archive: () -> Unit) {
    val palette = currentImPalette()
    val hasArchive = state.roomSections.archived.isNotEmpty()
    val rows = if (archived) state.roomSections.archived else state.roomSections.visible
    LazyColumn(
        modifier = Modifier.fillMaxSize().background(palette.canvas).testTag("conversation-list"),
        state = scroll,
    ) {
        if (!archived && hasArchive) {
            item(key = "archived-banner") {
                Column {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(onClick = archive)
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        ImSettingsIconBadge(Icons.Default.Archive, palette.accentSlate, size = 34.dp)
                        Text(
                            text = "已归档",
                            color = palette.ink,
                            style = MaterialTheme.typography.bodyLarge,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = state.roomSections.archived.size.toString(),
                            color = palette.muted,
                            style = MaterialTheme.typography.bodyMedium,
                        )
                        ImChevron()
                    }
                    HorizontalDivider(
                        modifier = Modifier.padding(start = 62.dp),
                        thickness = 0.75.dp,
                        color = palette.hairline,
                    )
                }
            }
        }
        if (rows.isEmpty()) {
            item(key = "empty-inbox") {
                ImEmptyState(
                    icon = if (archived) Icons.Default.Archive else Icons.Default.ChatBubbleOutline,
                    title = if (state.online) "暂无会话" else "正在连接…",
                    subtitle = if (archived) "归档后的会话会显示在这里" else if (state.online) "点击右上角 + 发起新的对话" else "正在同步云端会话列表",
                )
            }
        }
        items(rows, key = { it.entry.room.toString() }) { room ->
            val ready = room.status as? ConversationStatus.Ready
            val preview = ready?.preview
            val failures = if (ready == null) null else state.failedByRoom[room.entry.room]
            val display = room.directProfile(state, model)
            val title = room.title(display)
            var options by remember { mutableStateOf(false) }
            val details = room.details
            val pending = state.pendingConversations[room.entry.room]
            val saving = room.entry.room in state.savingConversations
            var muted by remember(details.muteUntilMillis) { mutableStateOf(details.muteUntilMillis > System.currentTimeMillis()) }
            LaunchedEffect(details.muteUntilMillis) {
                if (muted) {
                    kotlinx.coroutines.delay((details.muteUntilMillis - System.currentTimeMillis()).coerceAtLeast(0))
                    muted = false
                }
            }
            val draft = ready != null && model.hasDraft(room.entry.room)
            val previewText = when {
                ready == null -> "会话暂不可用"
                draft -> "[草稿]"
                preview == null -> "暂无消息"
                else -> {
                    val raw = preview.text.ifBlank { "[附件]" }
                    if (preview.sender == state.id?.user) "我：$raw" else raw
                }
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(if (details.pinned && !archived) palette.fieldSurface.copy(alpha = 0.55f) else Color.Transparent),
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .semantics {
                            if (failures != null) stateDescription = "$failures 条消息未送达"
                        }
                        .testTag("conversation-${room.entry.room}")
                        .combinedClickable(
                            enabled = ready != null,
                            onLongClickLabel = "会话设置",
                            onLongClick = { options = true },
                            onClick = { model.open(room.entry.room) },
                        )
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    if (room.entry.kind == ConversationKind.GROUP) {
                        GroupPhotoView(room, state, model, size = 50.dp)
                    } else {
                        Box(Modifier.testTag("direct-avatar-${room.entry.room}")) {
                            Avatar(title, profileAvatar(display, model), size = 50.dp, directory = true)
                        }
                    }
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(
                                modifier = Modifier.weight(1f),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp),
                            ) {
                                Text(
                                    text = title,
                                    color = palette.ink,
                                    style = MaterialTheme.typography.bodyLarge,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f, fill = false),
                                )
                                if (details.pinned) {
                                    Icon(
                                        imageVector = Icons.Default.PushPin,
                                        contentDescription = "置顶",
                                        tint = palette.muted.copy(alpha = 0.75f),
                                        modifier = Modifier.size(14.dp),
                                    )
                                }
                            }
                            preview?.let {
                                Text(
                                    text = clockTime(it.createdAtMillis),
                                    color = palette.muted,
                                    style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
                                    maxLines = 1,
                                )
                            }
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            if (failures != null) {
                                Icon(
                                    imageVector = Icons.Default.ErrorOutline,
                                    contentDescription = null,
                                    modifier = Modifier.size(16.dp),
                                    tint = palette.dangerTint,
                                )
                            }
                            Text(
                                text = previewText,
                                color = if (draft) palette.dangerTint else palette.muted,
                                style = MaterialTheme.typography.bodyMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            if (pending != null) {
                                Text(
                                    text = "设置待确认",
                                    color = palette.accentOrange,
                                    style = MaterialTheme.typography.labelSmall,
                                    maxLines = 1,
                                )
                            }
                            if (muted) {
                                Icon(
                                    imageVector = Icons.Default.NotificationsOff,
                                    contentDescription = "免打扰",
                                    tint = palette.muted.copy(alpha = 0.75f),
                                    modifier = Modifier.size(15.dp),
                                )
                            }
                            if (ready != null && ready.unreadCount > 0) {
                                ImUnreadBadge(ready.unreadCount, muted = muted)
                            }
                        }
                    }
                }
                HorizontalDivider(
                    modifier = Modifier.align(Alignment.BottomStart).padding(start = 80.dp),
                    thickness = 0.75.dp,
                    color = palette.hairline,
                )
                if (options) DropdownMenu(true, { options = false }) {
                    fun change(next: ConversationDetails) {
                        options = false
                        model.conversation(room.entry.room, next)
                    }
                    if (pending != null || saving) {
                        DropdownMenuItem(
                            text = { Text(if (saving) "正在确认设置" else "重新确认设置") },
                            leadingIcon = { Icon(Icons.Default.Refresh, null) },
                            onClick = { options = false; model.retryConversation(room.entry.room) },
                            enabled = state.online && !saving,
                        )
                    } else {
                        DropdownMenuItem(
                            text = { Text(if (details.pinned) "取消置顶" else "置顶") },
                            leadingIcon = { Icon(Icons.Default.PushPin, null) },
                            onClick = { change(details.copy(pinned = !details.pinned)) },
                        )
                        DropdownMenuItem(
                            text = { Text(if (archived) "移出归档" else "归档") },
                            leadingIcon = { Icon(Icons.Default.Archive, null) },
                            onClick = { change(details.copy(archived = !archived)) },
                        )
                        if (muted) {
                            DropdownMenuItem(
                                text = { Text("取消免打扰") },
                                leadingIcon = { Icon(Icons.Default.Notifications, null) },
                                onClick = { change(details.copy(muteUntilMillis = 0)) },
                            )
                        } else {
                            DropdownMenuItem(
                                text = { Text("免打扰 1 小时") },
                                leadingIcon = { Icon(Icons.Default.NotificationsOff, null) },
                                onClick = { change(details.copy(muteUntilMillis = System.currentTimeMillis() + 3600_000L)) },
                            )
                            DropdownMenuItem(
                                text = { Text("免打扰 8 小时") },
                                leadingIcon = { Icon(Icons.Default.NotificationsOff, null) },
                                onClick = { change(details.copy(muteUntilMillis = System.currentTimeMillis() + 8 * 3600_000L)) },
                            )
                            DropdownMenuItem(
                                text = { Text("永久免打扰") },
                                leadingIcon = { Icon(Icons.Default.DoNotDisturbOn, null) },
                                onClick = { change(details.copy(muteUntilMillis = Long.MAX_VALUE / 2)) },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun People(state: ClientState, scroll: LazyListState, model: NativeModel, focus: FocusRequester,
    add: () -> Unit, requests: () -> Unit, groups: () -> Unit) {
    val palette = currentImPalette()
    val manager = LocalFocusManager.current
    var searching by remember { mutableStateOf(false) }
    var query by rememberSaveable { mutableStateOf("") }
    val creator = model.creator
    var manage by remember { mutableStateOf<UUID?>(null) }
    var confirm by remember { mutableStateOf<Pair<UUID, ContactAction>?>(null) }
    state.people.firstOrNull { it.id == manage && it.status == RelationshipStatus.ACCEPTED }?.let { row ->
        val displayName = row.display?.name ?: "联系人"
        val handle = row.display?.profile?.handle
        val peerPhoto = profileAvatar(row.display, model)
        AlertDialog(
            onDismissRequest = { manage = null },
            containerColor = palette.elevatedSurface,
            titleContentColor = palette.ink,
            textContentColor = palette.ink,
            title = null,
            text = {
                Column(
                    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Avatar(displayName, peerPhoto, size = 68.dp)
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(displayName, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.SemiBold, color = palette.ink)
                        if (handle != null) {
                            Text("@$handle", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                        }
                    }
                    Button(
                        onClick = { manage = null; model.direct(row.id) },
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = palette.primaryButtonBg,
                            contentColor = palette.primaryButtonFg,
                        ),
                    ) {
                        Icon(Icons.Default.ChatBubble, null, Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Text("发消息")
                    }
                    ImGroupedCard {
                        ListItem(
                            headlineContent = { Text("设置备注", color = palette.ink) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.Edit, palette.accentBlue, size = 28.dp) },
                            trailingContent = { ImChevron() },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable { manage = null; model.names?.open(NameTarget(NameKind.ALIAS, row.id)) },
                        )
                        HorizontalDivider(Modifier.padding(start = 56.dp), thickness = 0.5.dp, color = palette.hairline)
                        ListItem(
                            headlineContent = { Text("删除好友", color = palette.dangerTint) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.PersonRemove, palette.accentOrange, size = 28.dp) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable { manage = null; confirm = row.id to ContactAction.REMOVE },
                        )
                        HorizontalDivider(Modifier.padding(start = 56.dp), thickness = 0.5.dp, color = palette.hairline)
                        ListItem(
                            headlineContent = { Text("加入黑名单", color = palette.dangerTint) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.Block, palette.hangupRed, size = 28.dp) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable { manage = null; confirm = row.id to ContactAction.BLOCK },
                        )
                    }
                }
            },
            confirmButton = { TextButton({ manage = null }) { Text("关闭") } },
        )
    }
    confirm?.let { (target, change) ->
        val label = when (change) {
            ContactAction.BLOCK -> "加入黑名单"
            ContactAction.UNBLOCK -> "移出黑名单"
            else -> "删除好友"
        }
        val name = state.people.find { it.id == target }?.display?.name ?: state.blocked[target] ?: target.toString().take(8)
        val message = when (change) {
            ContactAction.BLOCK -> "将 $name 加入黑名单并删除好友关系？"
            ContactAction.UNBLOCK -> "将 $name 移出黑名单？好友关系不会自动恢复。"
            else -> "确定删除好友 $name？"
        }
        ConfirmDialog(label, message, { confirm = null }) { model.manage(target, change) }
    }
    ObserveContacts(state, scroll, model)
    val creation = creator?.state?.collectAsStateWithLifecycle()?.value
    val needle = remember(query) { query.contactKey() }
    val friends = remember(state.people) { state.people.filter { it.status == RelationshipStatus.ACCEPTED } }
    val filtered = if (needle.isEmpty()) friends else friends.filter { it.matchesContact(needle) }
    LazyColumn(Modifier.fillMaxSize().testTag("contacts-list"), state = scroll) {
        item {
            Row(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    query,
                    { query = it },
                    Modifier.weight(1f).focusRequester(focus).onFocusChanged { searching = it.isFocused }.testTag("contact-search"),
                    label = { Text("搜索联系人") },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedContainerColor = palette.fieldFocusedSurface,
                        unfocusedContainerColor = palette.fieldSurface,
                        focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                        unfocusedBorderColor = palette.hairline,
                    ),
                    trailingIcon = { if (query.isNotEmpty()) IconButton({ query = "" }) { Icon(Icons.Default.Close, "清除搜索") } },
                )
                if (searching || query.isNotEmpty()) {
                    TextButton({ query = ""; manager.clearFocus() }) { Text("取消") }
                } else TextButton(add) { Text("添加好友") }
            }
        }
        if (needle.isEmpty()) {
            item("contact-shortcuts") { ContactShortcuts(state.people, requests, groups) }
            item("contact-group-actions") {
                ImGroupedCard(Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
                    ListItem(
                        headlineContent = { Text("通过邀请加入群聊", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.QrCodeScanner, palette.acceptGreen) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { model.invitations?.open(InviteScreen.Input()) },
                    )
                    if (creator != null) {
                        HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                        ListItem(
                            headlineContent = { Text(if (creation?.pending != null) "继续核对建群结果" else "发起群聊", color = palette.ink) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.GroupAdd, palette.accentBlue) },
                            trailingContent = { ImChevron() },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable(onClick = creator::show),
                        )
                    }
                }
            }
            items(state.unresolved, key = { "op-" + it.operation }) { command ->
                ListItem({ Text(if (command.action == null) "私聊请求待确认" else "联系人变更待确认") },
                    supportingContent = { Text(command.target.toString().take(8)) },
                    trailingContent = { TextButton({ model.resume(command) }) { Text("继续核对") } })
            }
            if (state.blocked.isNotEmpty()) item { ImSectionHeader("黑名单", Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) }
            items(state.blocked.keys.toList(), key = { "blocked-$it" }) { target ->
                ListItem({ Text(state.blocked[target] ?: target.toString().take(8)) },
                    trailingContent = { TextButton({ confirm = target to ContactAction.UNBLOCK }) { Text("移出黑名单") } })
            }
            if (friends.isNotEmpty()) item("friends-heading") {
                ImSectionHeader("全部好友 · ${friends.size}", Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
            }
        }
        if (state.loadingContacts) item { LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink) }
        if (state.incompleteContacts) item {
            ListItem({ Text("部分联系人资料加载失败") },
                trailingContent = { TextButton(model::people) { Text("重试") } })
        }
        if (friends.isEmpty()) item {
            ImEmptyState(
                icon = Icons.Default.People,
                title = "暂无联系人",
                subtitle = "点击右上角 + 或「添加好友」查找并添加联系人。",
            )
        }
        else if (filtered.isEmpty() && !state.loadingContacts && !state.incompleteContacts) item {
            ImEmptyState(
                icon = Icons.Default.Search,
                title = "没有匹配的联系人",
                subtitle = "尝试输入其他名称、备注或公开 ID。",
            )
        }
        items(filtered, key = { it.id.toString() }, contentType = { "friend" }) { row ->
            Column {
                ContactIdentity(row, model, Modifier.clickable { manage = row.id }) {
                    IconButton({ model.direct(row.id) }) { Icon(Icons.Default.ChatBubble, "发消息", tint = palette.ink) }
                }
                HorizontalDivider(Modifier.padding(start = 74.dp), thickness = 0.5.dp, color = palette.hairline)
            }
        }
    }
}

@Composable
internal fun ObserveContacts(state: ClientState, scroll: LazyListState, model: NativeModel) {
    LaunchedEffect(state.position, state.online) { model.people() }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val hints = model.profileHints
    val viewer = state.id
    if (state.online && viewer != null && !state.loadingContacts && hints != null) {
        val rows by rememberUpdatedState(remember(state.people) { state.people.associateBy { it.id.toString() } })
        LaunchedEffect(lifecycle, viewer, scroll, hints) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                snapshotFlow {
                    scroll.layoutInfo.visibleItemsInfo.mapNotNull { item ->
                        val key = item.key as? String ?: return@mapNotNull null
                        rows[key]?.id
                    }.toSet()
                }.distinctUntilChanged().collectLatest { users ->
                    if (users.isEmpty()) return@collectLatest
                    hints.contacts(users) { user ->
                        rows[user.toString()]?.display ?: ProfileResult.Unavailable
                    }.collect { changed -> model.refreshContacts(viewer, changed) }
                }
            }
        }
    }
    if (state.online && !state.loadingContacts && !state.incompleteContacts) {
        LaunchedEffect(lifecycle, state.people) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                val lifetime = state.people.asSequence().mapNotNull { it.display?.remainingMillis }
                    .minOrNull() ?: return@repeatOnLifecycle
                kotlinx.coroutines.delay(lifetime.coerceAtLeast(500))
                model.people()
            }
        }
    }
}

@Composable
internal fun ContactIdentity(row: ContactRow, model: NativeModel, modifier: Modifier, trailing: (@Composable () -> Unit)? = null) {
    val display = row.display
    var bitmap by remember(display) { mutableStateOf<android.graphics.Bitmap?>(null) }
    var visible by remember(display) { mutableStateOf(display?.profile != null) }
    LaunchedEffect(display) {
        if (display == null) return@LaunchedEffect
        kotlinx.coroutines.coroutineScope {
            val loading = launch {
                if (display.profile?.avatar != null) try {
                    bitmap = model.avatar(display)
                } catch (e: Exception) {
                    if (e is kotlinx.coroutines.CancellationException) throw e
                }
            }
            kotlinx.coroutines.delay(display.remainingMillis)
            visible = false
            bitmap = null
            loading.cancel()
        }
    }
    val title = display?.takeIf { visible }?.name ?: row.id.toString().take(8)
    ListItem({ Text(title) }, modifier,
        leadingContent = {
            Box(Modifier.testTag("contact-avatar-${row.id}")) { Avatar(title, bitmap.takeIf { visible }, directory = true) }
        },
        supportingContent = { display?.takeIf { visible }?.profile?.handle?.let { Text("@$it") } },
        trailingContent = trailing)
}

@Composable
private fun Me(state: ClientState, scroll: LazyListState, model: NativeModel, navigate: (Page) -> Unit) {
    val palette = currentImPalette()
    val appearance = LocalImAppearance.current
    var confirm by remember { mutableStateOf(false) }
    var edit by remember { mutableStateOf(false) }
    var showQr by remember { mutableStateOf(false) }
    var removeAvatar by remember { mutableStateOf<Long?>(null) }
    val photo = ownPhoto(state, model)
    removeAvatar?.let { revision ->
        ConfirmDialog("移除头像", "确定移除当前头像？", { removeAvatar = null }) { model.setAvatar(revision, null) }
    }
    val permission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { allowed ->
        model.notifications(allowed)
        if (!allowed) model.notice("未获得通知权限")
    }
    val remotePermission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { allowed ->
        model.remoteNotifications(allowed)
        if (!allowed) model.notice("未获得通知权限")
    }
    val title = state.profile?.displayName ?: "我的资料"
    val ownHandle = state.profile?.handle
    LazyColumn(
        Modifier.fillMaxSize().background(palette.groupedCanvas),
        state = scroll,
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item("profile-hero") {
            ImGroupedCard {
                Column(Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(state.profile != null) { edit = true }
                            .padding(horizontal = 16.dp, vertical = 16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Box(if (photo != null) Modifier.testTag("own-avatar") else Modifier) {
                            Avatar(title, photo, size = 64.dp)
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(
                                title,
                                style = MaterialTheme.typography.titleLarge,
                                fontWeight = FontWeight.SemiBold,
                                color = palette.ink,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            ownHandle?.let {
                                Text("@$it", style = MaterialTheme.typography.bodyMedium, color = palette.muted)
                            }
                        }
                        if (ownHandle != null) {
                            IconButton({ showQr = true }) {
                                Icon(Icons.Default.QrCode2, "我的名片二维码", tint = palette.ink)
                            }
                        }
                        IconButton({ edit = true }, enabled = state.profile != null) {
                            Icon(Icons.Default.Edit, "修改名称", tint = palette.muted)
                        }
                    }
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        AvatarPicker("更换头像", state.profile != null && !state.savingPhoto, state.profile?.revision ?: 0, model::setAvatar)
                        if (state.savingPhoto) Text("正在保存头像", Modifier.padding(12.dp), style = MaterialTheme.typography.bodySmall, color = palette.muted)
                        else if (state.profile?.avatar != null) TextButton({ removeAvatar = state.profile.revision }) {
                            Text("移除头像", color = palette.dangerTint)
                        }
                    }
                }
            }
        }

        item("content-section") {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                ImSectionHeader("内容与管理")
                ImGroupedCard {
                    ListItem(
                        headlineContent = { Text("收藏", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Star, palette.accentAmber) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { navigate(Page.SAVED) },
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("表情包", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.EmojiEmotions, palette.accentPink) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { navigate(Page.STICKERS) },
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("文件与存储", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Folder, palette.accentBlue) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { navigate(Page.LIBRARY) },
                    )
                }
            }
        }

        item("account-section") {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                ImSectionHeader("账号与隐私")
                ImGroupedCard {
                    ListItem(
                        headlineContent = { Text("隐私设置", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Shield, palette.accentTeal) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { navigate(Page.PRIVACY) },
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("登录设备", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Devices, palette.accentSlate) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { navigate(Page.DEVICES) },
                    )
                    HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    ListItem(
                        headlineContent = { Text("账号安全", color = palette.ink) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Lock, palette.acceptGreen) },
                        trailingContent = { ImChevron() },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier.clickable { model.security(SecurityAction.CHANGE) },
                    )
                }
            }
        }

        item("notifications-appearance-section") {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                ImSectionHeader("通知与外观")
                ImGroupedCard {
                    ListItem(
                        headlineContent = { Text("新消息提醒", color = palette.ink) },
                        supportingContent = { Text("应用在后台保持连接时提醒", color = palette.muted) },
                        leadingContent = { ImSettingsIconBadge(Icons.Default.Notifications, palette.accentOrange) },
                        trailingContent = {
                            Switch(state.alertsEnabled, { enabled ->
                                if (enabled && android.os.Build.VERSION.SDK_INT >= 33)
                                    permission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                else model.notifications(enabled)
                            })
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                    if (state.pushStatus != PushStatus.UNCONFIGURED) {
                        val status = when (state.pushStatus) {
                            PushStatus.REGISTERING -> "正在同步设置"
                            PushStatus.REGISTERED -> "设备已注册"
                            PushStatus.WAITING -> "正在等待重试"
                            PushStatus.UNAVAILABLE -> "未能确认推送状态"
                            else -> "已关闭"
                        }
                        HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                        ListItem(
                            headlineContent = { Text("远程推送", color = palette.ink) },
                            supportingContent = { Text(status, color = palette.muted) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.CloudDone, palette.accentBlue) },
                            trailingContent = {
                                Switch(state.remoteEnabled, { enabled ->
                                    if (enabled && android.os.Build.VERSION.SDK_INT >= 33)
                                        remotePermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                    else model.remoteNotifications(enabled)
                                }, Modifier.testTag("remote-push"))
                            },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        )
                    }
                    if (appearance != null) {
                        HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                ImSettingsIconBadge(Icons.Default.Contrast, Color(0xFF5856D6))
                                Text("外观", style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                            }
                            Surface(
                                shape = RoundedCornerShape(12.dp),
                                color = palette.fieldSurface,
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Row(Modifier.fillMaxWidth().padding(3.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                                    for (option in ImAppearanceMode.entries) {
                                        val selected = appearance.mode == option
                                        Surface(
                                            onClick = { appearance.select(option) },
                                            modifier = Modifier.weight(1f).height(34.dp),
                                            shape = RoundedCornerShape(9.dp),
                                            color = if (selected) palette.segmentActiveSurface else Color.Transparent,
                                            shadowElevation = if (selected) 1.dp else 0.dp,
                                        ) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Text(
                                                    option.label,
                                                    style = MaterialTheme.typography.labelLarge,
                                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                                    color = if (selected) palette.ink else palette.muted,
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        item("sign-out") {
            ImGroupedCard {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { confirm = true }
                        .padding(vertical = 14.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("退出登录", color = palette.dangerTint, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                }
            }
        }
    }
    if (showQr && ownHandle != null) ContactCard(ownHandle, displayName = title, photo = photo) { showQr = false }
    if (edit) EditDialog("显示名称", title, { edit = false }, model::rename)
    if (confirm) ConfirmDialog("退出登录", "退出后需重新登录才能查看消息。", { confirm = false }, model::signOut)
}

@Composable
internal fun ConfirmDialog(title: String, message: String, dismiss: () -> Unit, submit: () -> Unit) {
    AlertDialog(onDismissRequest = dismiss, title = { Text(title) },
        text = { Text(message, Modifier.verticalScroll(rememberScrollState())) },
        confirmButton = { TextButton({ dismiss(); submit() }) { Text("确认") } },
        dismissButton = { TextButton(dismiss) { Text("取消") } })
}

@Composable
internal fun EditDialog(title: String, initial: String, dismiss: () -> Unit,
    submit: (String) -> Unit, allowEmpty: Boolean = false, action: String = "保存", enabled: Boolean = true) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(onDismissRequest = dismiss, title = { Text(title) },
        text = { OutlinedTextField(text, { text = it }, Modifier.testTag("edit-value")) },
        confirmButton = { TextButton({ dismiss(); submit(text) }, enabled = enabled && (allowEmpty || text.isNotBlank()) && text.toByteArray().size <= 4096) { Text(action) } },
        dismissButton = { TextButton(dismiss) { Text("取消") } })
}

@Composable
private fun Privacy(state: ClientState, model: NativeModel) {
    val palette = currentImPalette()
    LaunchedEffect(state.id, state.online) { if (state.online) model.preferences() }
    Column(
        Modifier
            .fillMaxSize()
            .background(palette.groupedCanvas)
            .verticalScroll(rememberScrollState())
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (!state.online) ImSectionFooter("离线时仅显示本机已确认的设置")
        if (state.preferences.isNotEmpty()) {
            ImSectionHeader("社交互动与可见性")
            ImGroupedCard {
                state.preferences.forEachIndexed { index, snapshot ->
                    @Composable fun toggle(label: String, value: Boolean, tag: String, change: (Boolean) -> PrivacySetting) {
                        val enabled = state.online && snapshot.setting.kind !in state.savingPreferences &&
                            snapshot.setting.kind !in state.pendingPreferences
                        ListItem(
                            headlineContent = { Text(label, color = palette.ink) },
                            modifier = Modifier.testTag("privacy-$tag").toggleable(
                                value, enabled, androidx.compose.ui.semantics.Role.Switch
                            ) { model.setPreference(snapshot, change(it)) },
                            trailingContent = { Switch(value, onCheckedChange = null, enabled = enabled) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        )
                    }
                    when (val setting = snapshot.setting) {
                        is PrivacySetting.StrangerMessages -> toggle("接收陌生人消息", setting.allow, "stranger") { setting.copy(allow = it) }
                        is PrivacySetting.FriendRequests -> toggle("允许好友申请", setting.allow, "friends") { setting.copy(allow = it) }
                        is PrivacySetting.ReadReceipts -> {
                            toggle("单聊已读回执", setting.direct, "direct") { setting.copy(direct = it) }
                            HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                            toggle("群聊已读回执", setting.group, "group") { setting.copy(group = it) }
                        }
                        is PrivacySetting.LiveActivity -> {
                            toggle("显示在线状态", setting.online, "online") { setting.copy(online = it) }
                            HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                            toggle("显示正在输入", setting.typing, "typing") { setting.copy(typing = it) }
                        }
                    }
                    if (index < state.preferences.lastIndex) {
                        HorizontalDivider(Modifier.padding(start = 16.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                }
            }
        }
        if (state.pendingPreferences.isNotEmpty()) {
            ImGroupedCard {
                for (kind in state.pendingPreferences) {
                    val label = when (kind) {
                        PreferenceKind.FRIEND_REQUESTS -> "好友申请"
                        PreferenceKind.STRANGER_MESSAGES -> "陌生人消息"
                        PreferenceKind.READ_RECEIPTS -> "已读回执"
                        PreferenceKind.LIVE_ACTIVITY -> "在线状态与输入提示"
                    }
                    ListItem(
                        headlineContent = { Text("$label · 等待确认", color = palette.ink) },
                        supportingContent = { Text("开关显示上次确认的设置", color = palette.muted) },
                        trailingContent = {
                            if (state.online && kind !in state.savingPreferences) {
                                TextButton({ model.retryPreference(kind) }) { Text("重新确认") }
                            }
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                }
            }
        }
        if (state.online && state.preferences.size < PreferenceKind.entries.size) TextButton(model::preferences) { Text("重新加载") }
    }
}

@Composable
private fun DevicesPage(state: ClientState, model: NativeModel) {
    val palette = currentImPalette()
    var selected by remember { mutableStateOf<List<DeviceSession>?>(null) }
    val currentDevices = state.devices.filter { it.current }
    val others = state.devices.filterNot { it.current }
    val enabled = !state.devicesBusy && state.pendingRevocation == null
    LaunchedEffect(Unit) { model.devices() }
    LazyColumn(
        Modifier.fillMaxSize().background(palette.groupedCanvas),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (state.devicesBusy) item { LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink) }
        state.pendingRevocation?.let { pending ->
            item {
                ImGroupedCard {
                    ListItem(
                        headlineContent = { Text("有 ${pending.targets.size} 台设备的退出结果待确认", color = palette.ink) },
                        trailingContent = {
                            TextButton(model::retryRevocation, enabled = !state.devicesBusy) { Text("继续核对") }
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                }
            }
        }
        if (currentDevices.isNotEmpty()) {
            item("current-header") { ImSectionHeader("当前设备") }
            item("current-card") {
                ImGroupedCard {
                    currentDevices.forEachIndexed { idx, session ->
                        val time = java.text.DateFormat.getDateTimeInstance().format(java.util.Date(session.lastActive))
                        ListItem(
                            headlineContent = { Text(session.name.ifBlank { session.platform }, fontWeight = FontWeight.Medium, color = palette.ink) },
                            supportingContent = { Text("${session.platform} · 最近活跃 $time · ${session.device.toString().takeLast(6)}", color = palette.muted) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.PhoneAndroid, palette.acceptGreen) },
                            trailingContent = { Text("当前设备", style = MaterialTheme.typography.labelMedium, color = palette.acceptGreen) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        )
                        if (idx < currentDevices.lastIndex) HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                }
            }
        }
        if (others.isNotEmpty()) {
            item("others-header") { ImSectionHeader("其他已登录设备") }
            item("others-card") {
                ImGroupedCard {
                    others.forEachIndexed { idx, session ->
                        val time = java.text.DateFormat.getDateTimeInstance().format(java.util.Date(session.lastActive))
                        ListItem(
                            headlineContent = { Text(session.name.ifBlank { session.platform }, fontWeight = FontWeight.Medium, color = palette.ink) },
                            supportingContent = { Text("${session.platform} · 最近活跃 $time · ${session.device.toString().takeLast(6)}", color = palette.muted) },
                            leadingContent = { ImSettingsIconBadge(Icons.Default.Devices, palette.accentSlate) },
                            trailingContent = {
                                TextButton({ selected = listOf(session) }, enabled = enabled) { Text("退出", color = palette.dangerTint) }
                            },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        )
                        if (idx < others.lastIndex) HorizontalDivider(Modifier.padding(start = 60.dp), thickness = 0.5.dp, color = palette.hairline)
                    }
                }
            }
        }
        if (others.size > 1) item {
            ImGroupedCard {
                Box(
                    modifier = Modifier.fillMaxWidth().clickable(enabled = enabled) { selected = others }.padding(vertical = 14.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("退出所有其他设备", color = palette.dangerTint, fontWeight = FontWeight.Medium)
                }
            }
        }
        item {
            TextButton(model::devices, Modifier.fillMaxWidth(), enabled = !state.devicesBusy) { Text("刷新设备列表") }
        }
    }
    selected?.let { sessions ->
        val names = sessions.joinToString("\n") { "${it.name.ifBlank { it.platform }} · ${it.device.toString().takeLast(6)}" }
        AlertDialog(onDismissRequest = { selected = null }, title = { Text("退出其他设备") },
            text = {
                Text("确认退出以下 ${sessions.size} 台设备？当前设备将保持登录。\n\n$names",
                    Modifier.verticalScroll(rememberScrollState()))
            },
            confirmButton = { TextButton({
                selected = null
                model.revoke(sessions, all = sessions.size > 1)
            }, enabled = enabled) { Text("确认") } },
            dismissButton = { TextButton({ selected = null }) { Text("取消") } })
    }
}
