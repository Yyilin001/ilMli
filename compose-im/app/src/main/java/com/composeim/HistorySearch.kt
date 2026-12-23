package com.composeim

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material3.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.graphics.Color
import android.icu.text.BreakIterator
import java.util.Locale
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import java.time.YearMonth
import java.time.ZoneId
import java.util.UUID
import kotlinx.collections.immutable.persistentListOf
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay

private val categories = mapOf(HistoryFilter.TEXT to "全部", HistoryFilter.VISUAL to "图片与视频",
    HistoryFilter.FILE to "文件", HistoryFilter.LINK to "链接", HistoryFilter.AUDIO to "音频",
    HistoryFilter.MEDIA to "所有媒体", HistoryFilter.IMAGE to "图片", HistoryFilter.VIDEO to "视频")

@Composable
internal fun Search(state: ClientState, model: NativeModel, room: UUID? = null, initialQuery: String = "",
    editQuery: (String) -> Unit = {}, showMatches: (UUID) -> Unit = {}, close: () -> Unit = {}) {
    var query by rememberSaveable { mutableStateOf(initialQuery) }
    val focus = remember { FocusRequester() }
    val manager = LocalFocusManager.current
    var autofocus by rememberSaveable { mutableStateOf(room == null && initialQuery.isEmpty()) }
    LaunchedEffect(Unit) {
        if (autofocus) {
            focus.requestFocus()
            autofocus = false
        }
    }
    fun edit(text: String) {
        query = text
        editQuery(text)
    }
    var filter by rememberSaveable { mutableStateOf(HistoryFilter.TEXT) }
    var monthKey by rememberSaveable { mutableStateOf<String?>(null) }
    val month = monthKey?.let(YearMonth::parse)
    val ready = remember(state.rooms) { state.rooms.filter { it.status is ConversationStatus.Ready }.associateBy { it.entry.room } }
    var sender by rememberSaveable(room, state.id, ready[room]?.entry?.membership) { mutableStateOf<UUID?>(null) }
    val enabled = query.isNotBlank() || filter != HistoryFilter.TEXT || sender != null || month != null
    Column {
        val palette = currentImPalette()
        OutlinedTextField(
            value = query,
            onValueChange = ::edit,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp).focusRequester(focus).testTag("query"),
            shape = androidx.compose.foundation.shape.RoundedCornerShape(13.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = palette.ink,
                unfocusedBorderColor = palette.hairline,
                focusedContainerColor = palette.fieldFocusedSurface,
                unfocusedContainerColor = palette.fieldSurface,
                focusedLabelColor = palette.ink,
                unfocusedLabelColor = palette.muted,
                cursorColor = palette.ink,
            ),
            label = { Text(when {
                room == null -> "搜索会话和聊天记录"
                filter == HistoryFilter.TEXT -> "搜索本地消息"
                else -> "筛选聊天记录"
            }) }, singleLine = true,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { manager.clearFocus() }),
            trailingIcon = {
                if (query.isNotEmpty()) IconButton({ edit(""); focus.requestFocus() }) {
                    Icon(Icons.Default.Close, "清除搜索")
                }
            })
        if (room != null) {
            Row(Modifier.testTag("history-categories").horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp), Arrangement.spacedBy(6.dp)) {
                for ((kind, name) in categories) FilterChip(filter == kind, { filter = kind }, { Text(name) })
            }
            Row(Modifier.horizontalScroll(rememberScrollState())) {
                sender?.let { user ->
                    val conversation = ready[room]
                    val label = when {
                        user == state.id?.user -> "我"
                        conversation == null -> null
                        conversation.entry.kind == ConversationKind.GROUP ->
                            observedMemberNames(room, model, state, conversation.entry.membership) { listOf(user) }[user]?.name
                        else -> (conversation.directProfile(state, model) as? ProfileResult.Visible)
                            ?.takeIf { it.profile?.user == user }?.name
                    } ?: "选定成员"
                    Text("已按成员筛选 · $label", Modifier.align(androidx.compose.ui.Alignment.CenterVertically).padding(start = 12.dp))
                    TextButton({ sender = null }, Modifier.testTag("clear-history-sender")) { Text("清除成员筛选") }
                }
                TextButton({ monthKey = if (month == null) YearMonth.now().toString() else null }) {
                    Text(if (month == null) "按月份筛选" else "清除月份")
                }
                if (month != null) {
                    TextButton({ monthKey = month.minusMonths(1).toString() }) { Text("上个月") }
                    Text(month.toString(), Modifier.padding(vertical = 12.dp))
                    TextButton({ monthKey = month.plusMonths(1).toString() }, enabled = month < YearMonth.now()) { Text("下个月") }
                }
            }
        }
        if (!enabled) {
            Text(if (room == null) "输入会话名称或消息关键词" else "输入关键词，或选择媒体类型、月份浏览本地消息。",
                Modifier.padding(horizontal = 16.dp, vertical = 24.dp),
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val needle = remember(query) { query.contactKey() }
        val pending = remember(state.unresolved, room, needle) {
            if (room == null && "私聊请求待确认".contains(needle)) state.unresolved.filter { it.action == null }
            else emptyList()
        }
        // Search only authorized direct presentations. Synced names can select candidates,
        // but cannot authorize displaying a result. Keep subscriptions stable across edits.
        val directory = model.directProfiles
        val profiles = mutableMapOf<UUID, ProfileResult?>()
        val window = 128
        var offset by remember(ready, needle) { mutableIntStateOf(0) }
        val candidates = if (room == null && directory != null && state.online) {
            val direct = remember(directory, ready) {
                ready.values.filter { it.entry.kind == ConversationKind.DIRECT && it.details.target != null && !it.details.archived }
            }
            val recent = remember(directory, ready) { directory.recentRooms() }
            remember(direct, recent, needle) {
                direct.filter { it.entry.room in recent || it.details.aliasRevision > 0 ||
                    it.details.name?.contactKey()?.contains(needle) == true }
            }
        } else emptyList()
        for (index in offset until minOf(offset + window, candidates.size)) {
            val candidate = candidates[index]
            key(candidate.entry.room) { profiles[candidate.entry.room] = candidate.directProfile(state, model) }
        }
        key(query, filter, monthKey, sender, state.id) {
            var rows by remember { mutableStateOf(persistentListOf<HistoryHit>()) }
            var loading by remember { mutableStateOf(true) }
            var failed by remember { mutableStateOf(false) }
            var truncated by remember { mutableStateOf(false) }
            var more by remember { mutableStateOf(false) }
            var attempt by remember { mutableIntStateOf(0) }
            val requests = remember { Channel<Unit>(Channel.CONFLATED) }
            LaunchedEffect(attempt, state.rooms, state.selected) {
                loading = true
                failed = false
                more = false
                rows = persistentListOf()
                val zone = ZoneId.systemDefault()
                val from = month?.atDay(1)?.atStartOfDay(zone)?.toInstant()?.toEpochMilli() ?: Long.MIN_VALUE
                val through = month?.plusMonths(1)?.atDay(1)?.atStartOfDay(zone)?.toInstant()?.toEpochMilli()?.minus(1) ?: Long.MAX_VALUE
                try {
                    delay(180)
                    model.search(query, room, filter, from, through, sender).collect { page ->
                        val visible = page.hits.filter { it.room in ready }
                        rows = rows.addAll(visible)
                        more = page.more
                        truncated = page.truncated
                        if (more && visible.isNotEmpty()) {
                            loading = false
                            requests.receive()
                            loading = true
                        }
                    }
                } catch (cancel: CancellationException) {
                    throw cancel
                } catch (_: Exception) {
                    failed = true
                    more = false
                } finally { loading = false }
            }
            val matches = remember(ready, needle, room, profiles) {
                if (room == null) ready.values.filter {
                    if (it.details.archived) return@filter false
                    when (val display = profiles[it.entry.room]) {
                        ProfileResult.Unavailable -> false
                        is ProfileResult.Visible -> display.name?.contactKey()?.contains(needle) == true ||
                            display.profile?.displayName?.contactKey()?.contains(needle) == true
                        else -> it.entry.kind == ConversationKind.GROUP && it.details.name?.contactKey()?.contains(needle) == true
                    }
                } else emptyList()
            }
            val groups = remember(rows, room) {
                if (room == null) rows.groupBy { it.room }.values.toList() else rows.map { listOf(it) }
            }
            LazyColumn(Modifier.fillMaxSize().testTag("search-results")) {
                if (matches.isNotEmpty() || pending.isNotEmpty() || candidates.size > window) item { SearchSection("会话") }
                items(pending, key = { "pending-${it.operation}" }) { command ->
                    ListItem({ Text("私聊请求待确认") },
                        supportingContent = { Text(command.target.toString().take(8)) },
                        trailingContent = { TextButton({ model.resume(command) }) { Text("继续核对") } })
                }
                items(matches, key = { "room-${it.entry.room}" }) { conversation ->
                    val id = conversation.entry.room
                    val profile = profiles[id]
                    val title = conversation.title(profile)
                    val preview = (conversation.status as ConversationStatus.Ready).preview
                    ListItem(
                        headlineContent = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold) },
                        modifier = Modifier.testTag("search-room-$id").clickable {
                            manager.clearFocus()
                            model.open(id)
                        },
                        leadingContent = {
                            if (conversation.entry.kind == ConversationKind.GROUP) GroupPhotoView(conversation, state, model)
                            else Avatar(title, profileAvatar(profile, model), directory = true)
                        },
                        trailingContent = { ImChevron() },
                        supportingContent = { Text(preview?.text?.ifBlank { "[附件]" } ?: "暂无消息", maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    )
                }
                if (candidates.size > window) item {
                    Row {
                        TextButton({ offset -= window }, enabled = offset > 0) { Text("上一批私聊") }
                        TextButton({ offset += window }, enabled = offset + window < candidates.size) { Text("下一批私聊") }
                    }
                }
                if (room == null && (groups.isNotEmpty() || loading || failed)) item { SearchSection("聊天记录") }
                items(groups, key = { if (room == null) "hits-${it.first().room}" else it.first().message.toString() }) { hits ->
                    val hit = hits.first()
                    val conversation = ready[hit.room] ?: return@items
                    val accent = MaterialTheme.colorScheme.primary
                    val excerpt = remember(hit, accent) { hit.excerpt(accent) }
                    val canFilter = room != null && sender != hit.sender
                    var menu by remember { mutableStateOf(false) }
                    val hitDisplay = if (room == null && conversation.entry.kind == ConversationKind.DIRECT)
                        conversation.directProfile(state, model) else null
                    val hitTitle = conversation.title(hitDisplay)
                    ListItem(
                        headlineContent = { Text(excerpt, maxLines = 3, overflow = TextOverflow.Ellipsis) },
                        modifier = Modifier.testTag("search-hit-${hit.message}").combinedClickable(
                            onLongClickLabel = "消息筛选",
                            onLongClick = if (canFilter) ({ manager.clearFocus(); menu = true }) else null,
                        ) {
                            manager.clearFocus()
                            if (hits.size > 1) showMatches(hit.room) else {
                                close()
                                model.locate(hit.room, hit.message)
                            }
                        },
                        leadingContent = if (room == null) ({
                            if (conversation.entry.kind == ConversationKind.GROUP) GroupPhotoView(conversation, state, model)
                            else Avatar(hitTitle, profileAvatar(hitDisplay, model), size = 44.dp, directory = true)
                        }) else null,
                        trailingContent = if (canFilter) ({
                            Box {
                                IconButton({ manager.clearFocus(); menu = true }, Modifier.testTag("sender-menu-${hit.message}")) {
                                    Icon(Icons.Default.MoreVert, "消息筛选")
                                }
                                DropdownMenu(menu, { menu = false }) {
                                    DropdownMenuItem({ Text("只看此成员的消息") }, {
                                        menu = false
                                        sender = hit.sender
                                    })
                                }
                            }
                        }) else if (room == null) ({ ImChevron() }) else null,
                        supportingContent = if (hits.size > 1) ({
                            Text("${hits.size}${if (more || truncated) "+" else ""} 条相关记录")
                        }) else null,
                        overlineContent = { Text(hitTitle + " · " +
                            java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.SHORT).format(java.util.Date(hit.time))) })
                }
                item {
                    when {
                        loading -> LinearProgressIndicator(Modifier.fillMaxWidth().testTag("history-search-loading"))
                        failed -> TextButton({ attempt++ }) { Text("搜索失败，点此重试") }
                        more -> TextButton({ requests.trySend(Unit) }, Modifier.fillMaxWidth()) { Text("加载更多结果") }
                        truncated -> Text("结果过多，请缩小搜索范围", Modifier.padding(16.dp))
                        rows.isEmpty() && matches.isEmpty() && pending.isEmpty() && candidates.size <= window -> Text(if (room == null) "没有匹配的会话或聊天记录" else "未找到本地消息", Modifier.padding(16.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchSection(title: String) {
    Text(title, Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
        style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

// The index reports UTF-16 ranges in the source text, including any compatibility characters.
internal fun HistoryHit.excerpt(accent: Color): AnnotatedString {
    val first = matches.firstOrNull()?.location ?: return AnnotatedString(text)
    val boundaries = BreakIterator.getCharacterInstance(Locale.ROOT).apply { setText(this@excerpt.text) }
    var start = first
    for (step in 1..12) {
        val previous = boundaries.preceding(start)
        if (previous == BreakIterator.DONE || text[previous] in "\r\n\u2028\u2029") break
        start = previous
    }
    var end = first
    for (step in 1..120) {
        val next = boundaries.following(end)
        if (next == BreakIterator.DONE) break
        end = next
    }
    return buildAnnotatedString {
        if (start > 0) append("…")
        val shift = length - start
        append(this@excerpt.text.substring(start, end))
        if (end < this@excerpt.text.length) append("…")
        val style = SpanStyle(color = accent, fontWeight = FontWeight.Bold)
        for (match in matches) {
            val left = maxOf(start, match.location)
            val right = minOf(end, match.location + match.length)
            if (right > left) addStyle(style, left + shift, right + shift)
        }
    }
}
