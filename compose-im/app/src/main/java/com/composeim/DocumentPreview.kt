package com.composeim

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.composeim.client.AttachmentInfo
import java.io.OutputStream
import java.nio.ByteBuffer
import kotlinx.collections.immutable.ImmutableList
import kotlinx.collections.immutable.toPersistentList
import kotlinx.coroutines.*

private const val MAX_TEXT_BYTES = 256L * 1024

internal enum class DocumentKind(val action: String, val detailAction: String) {
    PDF("查看 PDF", "预览 PDF"), TEXT("查看文本", "预览文本")
}

internal fun documentKind(type: String, size: Long): DocumentKind? = when {
    type == "application/pdf" -> DocumentKind.PDF
    type == "text/plain" && size in 1..MAX_TEXT_BYTES -> DocumentKind.TEXT
    else -> null
}

internal val AttachmentInfo.document get() = documentKind(type, size)

internal suspend fun readPreviewText(size: Long, download: suspend (OutputStream) -> Unit): ImmutableList<String> =
    withContext(Dispatchers.IO) {
        require(size in 1..MAX_TEXT_BYTES)
        val buffer = ByteBuffer.allocate(size.toInt())
        download(object : OutputStream() {
            override fun write(value: Int) { buffer.put(value.toByte()) }
            override fun write(bytes: ByteArray, offset: Int, length: Int) { buffer.put(bytes, offset, length) }
        })
        check(!buffer.hasRemaining())
        val text = buffer.array().decodeToString(throwOnInvalidSequence = true).removePrefix("\uFEFF")
        require('\u0000' !in text)
        text.lineSequence().onEach { ensureActive() }.toList().toPersistentList()
    }

@Composable
internal fun DocumentPreview(kind: DocumentKind, name: String, size: Long,
    download: suspend (OutputStream) -> Unit, close: () -> Unit) {
    when (kind) {
        DocumentKind.PDF -> PdfPreview(name, download, close)
        DocumentKind.TEXT -> TextFilePreview(name, size, download, close)
    }
}

@Composable
private fun TextFilePreview(name: String, size: Long, download: suspend (OutputStream) -> Unit, close: () -> Unit) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val load by rememberUpdatedState(download)
    val scroll = rememberLazyListState()
    var lines by remember { mutableStateOf<ImmutableList<String>?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(lifecycle, size, attempt) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            failed = false
            try {
                lines = readPreviewText(size, load)
                awaitCancellation()
            } catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) { failed = true }
            finally { lines = null }
        }
    }
    val palette = currentImPalette()
    Dialog(close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = palette.canvas, contentColor = palette.ink) {
            Column(Modifier.safeDrawingPadding()) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        name,
                        Modifier.weight(1f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                        color = palette.ink,
                    )
                    TextButton(close) { Text("关闭预览") }
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                val content = lines
                when {
                    failed -> Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("无法读取 UTF-8 文本，请重试或保存到设备后打开。", color = palette.muted)
                        TextButton({ attempt++ }) { Text("重试") }
                    }
                    content == null -> LinearProgressIndicator(Modifier.fillMaxWidth(), color = palette.ink)
                    else -> SelectionContainer {
                        LazyColumn(
                            Modifier.fillMaxSize(),
                            state = scroll,
                            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        ) {
                            items(content.size, key = { it }, contentType = { "line" }) { index ->
                                Text(content[index], style = MaterialTheme.typography.bodyLarge, color = palette.ink)
                            }
                        }
                    }
                }
            }
        }
    }
}
