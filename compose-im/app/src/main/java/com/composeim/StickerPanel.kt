@file:OptIn(ExperimentalMaterial3Api::class)
package com.composeim

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import com.composeim.media.DisplayImage
import com.composeim.media.ImImageRequest
import com.composeim.media.Render
import com.composeim.media.rememberImBitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import kotlinx.collections.immutable.ImmutableList
import kotlinx.coroutines.*

@Composable
private fun StickerTile(model: NativeModel, item: Sticker, description: String, enabled: Boolean, click: () -> Unit) {
    val isGif = item.type.startsWith("image/gif")
    var retry by remember(item.id) { mutableIntStateOf(0) }
    if (!isGif) {
        val accountId = model.ui.value.id?.user
        val request = remember(accountId, item.id, item.type) {
            accountId?.let { ImImageRequest.StickerStill(it, item) }
        }
        val bitmap = rememberImBitmap(model, request, retryKey = retry)
        Box(
            Modifier
                .size(76.dp)
                .clickable(enabled = enabled) {
                    if (bitmap != null) click() else retry++
                }
                .padding(6.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(bitmap.asImageBitmap(), description, Modifier.fillMaxSize())
            } else {
                CircularProgressIndicator(Modifier.size(20.dp))
            }
        }
        return
    }
    var failed by remember(item.id) { mutableStateOf(false) }
    val image by produceState<DisplayImage?>(null, item.id, retry) {
        failed = false
        try { value = model.stickerPreview(item) }
        catch (cancel: CancellationException) { throw cancel }
        catch (_: Exception) { value = null }
        failed = value == null
    }
    Box(Modifier.size(76.dp).clickable(enabled = enabled) {
        if (failed) retry++ else if (image != null) click()
    }.padding(6.dp), contentAlignment = Alignment.Center) {
        image?.let {
            it.Render(description, Modifier.fillMaxSize())
            Surface(Modifier.align(Alignment.BottomEnd),
                shape = MaterialTheme.shapes.small, color = MaterialTheme.colorScheme.inverseSurface) {
                Text("GIF", Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.labelSmall)
            }
        } ?: if (failed) Text("重试") else CircularProgressIndicator(Modifier.size(20.dp))
    }
}

@Composable
internal fun StickerSuggestions(model: NativeModel, items: ImmutableList<Sticker>, draft: String,
    enabled: Boolean, send: (Sticker) -> Unit) {
    if (items.isEmpty()) return
    val matches by key(items, draft) {
        produceState(emptyList<Sticker>()) {
            value = withContext(Dispatchers.Default) { items.matchingStickers(draft) }
        }
    }
    if (matches.isNotEmpty()) LazyRow(contentPadding = PaddingValues(horizontal = 10.dp)) {
        items(matches, key = { it.id }) { item ->
            StickerTile(model, item, "快捷发送 " + item.words.firstOrNull().orEmpty(), enabled) { send(item) }
        }
    }
}

private val quickEmojis = listOf(
    "😀", "😁", "😂", "🤣", "😊", "😍", "🥰", "😘",
    "😎", "🤔", "😅", "😭", "😤", "😡", "😱", "🤯",
    "🥳", "😴", "🤗", "🤭", "🤫", "🙄", "😬", "🥺",
    "👍", "👎", "👏", "🙌", "🤝", "🙏", "💪", "✌️",
    "👌", "🤙", "🫶", "❤️", "🧡", "💛", "💚", "💙",
    "💜", "🖤", "🤍", "💔", "🔥", "✨", "🎉", "🎊",
    "💯", "⭐", "🌟", "☕", "🍻", "🎂", "🚀", "🌈",
)

@Composable
internal fun InlineStickerTray(
    model: NativeModel,
    stickers: ImmutableList<Sticker>,
    enabled: Boolean,
    bottomSafePadding: androidx.compose.ui.unit.Dp,
    onInsertEmoji: (String) -> Unit,
    onSendSticker: (Sticker) -> Unit,
) {
    val palette = currentImPalette()
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var edit by rememberSaveable { mutableStateOf<java.util.UUID?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { it?.let(model::addSticker) }
    LaunchedEffect(model) { model.refreshStickers() }

    Column(Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            FilterChip(
                selected = tab == 0,
                onClick = { tab = 0 },
                label = { Text("我的表情") },
            )
            FilterChip(
                selected = tab == 1,
                onClick = { tab = 1 },
                label = { Text("常用表情") },
            )
            Spacer(Modifier.weight(1f))
            if (tab == 0) {
                TextButton({ picker.launch("image/*") }) { Text("从相册添加") }
            }
        }
        if (tab == 0) {
            if (stickers.isEmpty()) {
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(bottom = bottomSafePadding),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("还没有收藏的表情，可点击右上角从相册添加", color = palette.muted, style = MaterialTheme.typography.bodySmall)
                }
            } else {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(88.dp),
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                    contentPadding = PaddingValues(start = 8.dp, end = 8.dp, bottom = bottomSafePadding + 8.dp),
                ) {
                    itemsIndexed(stickers, key = { _, item -> item.id }) { index, item ->
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            StickerTile(model, item, "发送表情 ${index + 1}", enabled) {
                                onSendSticker(item)
                            }
                            TextButton({ edit = item.id }) {
                                Text(item.words.firstOrNull() ?: "管理", maxLines = 1, color = palette.muted)
                            }
                        }
                    }
                }
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(8),
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(start = 10.dp, end = 10.dp, top = 4.dp, bottom = bottomSafePadding + 10.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                items(quickEmojis, key = { it }) { emoji ->
                    Box(
                        modifier = Modifier
                            .height(42.dp)
                            .clickable(enabled = enabled) { onInsertEmoji(emoji) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(emoji, style = MaterialTheme.typography.headlineSmall)
                    }
                }
            }
        }
    }

    stickers.find { it.id == edit }?.let { item ->
        var text by rememberSaveable(item.id) { mutableStateOf(item.words.joinToString("\n")) }
        var deleting by rememberSaveable(item.id) { mutableStateOf(false) }
        AlertDialog(
            onDismissRequest = { edit = null },
            title = { Text(if (deleting) "删除这张表情？" else "管理表情") },
            text = {
                if (!deleting) Column {
                    OutlinedTextField(
                        text,
                        { text = it },
                        Modifier.testTag("stickerWords"),
                        label = { Text("快捷词") },
                        supportingText = { Text("每行一个，最多 5 个，每个最多 16 个字") },
                        maxLines = 5,
                    )
                    Row {
                        TextButton({ model.changeSticker(item); edit = null }) { Text("移到最前") }
                        TextButton({ deleting = true }) { Text("删除表情") }
                    }
                }
            },
            confirmButton = {
                TextButton({
                    model.changeSticker(item, text.lines(), delete = deleting)
                    edit = null
                }) { Text(if (deleting) "确认删除" else "保存快捷词") }
            },
            dismissButton = { TextButton({ edit = null }) { Text("取消") } },
        )
    }
}

@Composable
internal fun StickerPanel(model: NativeModel, stickers: ImmutableList<Sticker>, enabled: Boolean,
    send: (Sticker) -> Unit, dismiss: () -> Unit) {
    val palette = currentImPalette()
    ModalBottomSheet(
        onDismissRequest = dismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = palette.elevatedSurface,
        contentColor = palette.ink,
    ) {
        StickerLibrary(model, stickers, enabled, send, dismiss)
    }
}

@Composable
internal fun StickerLibrary(model: NativeModel, stickers: ImmutableList<Sticker>, enabled: Boolean = true,
    send: ((Sticker) -> Unit)? = null, dismiss: (() -> Unit)? = null) {
    val palette = currentImPalette()
    var search by rememberSaveable { mutableStateOf("") }
    val results by produceState<List<Sticker>>(stickers, stickers, search) {
        value = if (search.isBlank()) stickers else withContext(Dispatchers.Default) {
            stickers.matchingStickers(search, 500)
        }
    }
    var edit by rememberSaveable { mutableStateOf<java.util.UUID?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { it?.let(model::addSticker) }
    LaunchedEffect(model) { model.refreshStickers() }
    Column {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (send == null) OutlinedTextField(
                search,
                { search = it },
                Modifier.weight(1f).testTag("stickerSearch"),
                singleLine = true,
                label = { Text("搜索快捷词") },
                shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedContainerColor = palette.fieldFocusedSurface,
                    unfocusedContainerColor = palette.fieldSurface,
                    focusedBorderColor = palette.ink.copy(alpha = 0.45f),
                    unfocusedBorderColor = palette.hairline,
                ),
            )
            else Text("我的表情", Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
            TextButton({ picker.launch("image/*") }) { Text("从相册添加") }
            if (dismiss != null) TextButton(dismiss) { Text("关闭") }
        }
        Text("相册图片首次发送成功后同步到其他设备", Modifier.padding(horizontal = 16.dp, vertical = 8.dp), style = MaterialTheme.typography.bodySmall, color = palette.muted)
        if (stickers.isEmpty()) Text("还没有收藏的表情", Modifier.padding(24.dp), color = palette.muted)
        else if (results.isEmpty()) Text("没有匹配的表情", Modifier.padding(24.dp), color = palette.muted)
        val grid = if (send == null) Modifier.weight(1f) else Modifier.heightIn(max = 420.dp).navigationBarsPadding()
        LazyVerticalGrid(GridCells.Adaptive(94.dp), grid) {
            itemsIndexed(results, key = { _, item -> item.id }) { index, item ->
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    val description = if (send == null) "管理表情" else "发送表情"
                    StickerTile(model, item, "$description ${index + 1}", enabled) {
                        if (send == null) edit = item.id else send(item)
                    }
                    TextButton({ edit = item.id }) { Text(item.words.firstOrNull() ?: "管理", maxLines = 1, color = palette.muted) }
                }
            }
        }
    }
    stickers.find { it.id == edit }?.let { item ->
        var text by rememberSaveable(item.id) { mutableStateOf(item.words.joinToString("\n")) }
        var deleting by rememberSaveable(item.id) { mutableStateOf(false) }
        AlertDialog(onDismissRequest = { edit = null }, title = { Text(if (deleting) "删除这张表情？" else "管理表情") },
            text = {
                if (!deleting) Column {
                    OutlinedTextField(text, { text = it }, Modifier.testTag("stickerWords"), label = { Text("快捷词") },
                        supportingText = { Text("每行一个，最多 5 个，每个最多 16 个字") }, maxLines = 5)
                    Row {
                        TextButton({ model.changeSticker(item); edit = null }) { Text("移到最前") }
                        TextButton({ deleting = true }) { Text("删除表情") }
                    }
                }
            },
            confirmButton = { TextButton({
                model.changeSticker(item, text.lines(), delete = deleting)
                edit = null
            }) { Text(if (deleting) "确认删除" else "保存快捷词") } },
            dismissButton = { TextButton({ edit = null }) { Text("取消") } })
    }
}
