package com.composeim

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.graphics.Bitmap
import android.os.IBinder
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import java.io.OutputStream
import java.io.File
import java.io.IOException
import kotlinx.coroutines.*
import kotlinx.coroutines.selects.select

private class RenderedPage(val number: Int, val count: Int, val image: Bitmap)

private class PdfConnection : ServiceConnection {
    private val connected = CompletableDeferred<IPdfPage>()
    private val lost = CompletableDeferred<Unit>()

    override fun onServiceConnected(name: ComponentName, binder: IBinder) {
        connected.complete(IPdfPage.Stub.asInterface(binder))
    }

    override fun onServiceDisconnected(name: ComponentName) { lost.complete(Unit) }
    override fun onBindingDied(name: ComponentName) { lost.complete(Unit) }
    override fun onNullBinding(name: ComponentName) { lost.complete(Unit) }

    suspend fun render(input: ParcelFileDescriptor, index: Int): RenderedPage = withTimeoutOrNull(20_000L) {
        val result = CompletableDeferred<RenderedPage>()
        val service = select<IPdfPage> {
            connected.onAwait { it }
            lost.onAwait { throw IOException() }
        }
        service.render(input, index, object : IPdfResult.Stub() {
            override fun ready(count: Int, page: Bitmap) {
                if (index !in 0 until count || page.width !in 1..2048 || page.height !in 1..2048) failed()
                else result.complete(RenderedPage(index, count, page))
            }
            override fun failed() { result.completeExceptionally(IOException()) }
        })
        select {
            result.onAwait { it }
            lost.onAwait { throw IOException() }
        }
    } ?: throw IOException()
}

@Composable
internal fun PdfPreview(name: String, download: suspend (OutputStream) -> Unit, close: () -> Unit) {
    val context = LocalContext.current.applicationContext
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var index by rememberSaveable { mutableIntStateOf(0) }
    var page by remember { mutableStateOf<RenderedPage?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    val load by rememberUpdatedState(download)
    LaunchedEffect(attempt, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            failed = false
            try {
                withContext(Dispatchers.IO) {
                    val temp = File.createTempFile("pdf-preview-", ".tmp", context.cacheDir)
                    try {
                        ParcelFileDescriptor.open(temp, ParcelFileDescriptor.MODE_READ_ONLY).use { input ->
                            temp.outputStream().use { output ->
                                check(temp.delete())
                                load(output)
                            }
                            val connection = PdfConnection()
                            val intent = Intent(context, PdfPageService::class.java)
                            try {
                                check(context.bindService(intent, connection, Context.BIND_AUTO_CREATE))
                                snapshotFlow { index }.collect { number ->
                                    page = null
                                    val next = connection.render(input, number)
                                    ensureActive()
                                    page = next
                                }
                            } finally { context.unbindService(connection) }
                        }
                    } finally { temp.delete() }
                }
            } catch (cancel: CancellationException) { throw cancel }
            catch (_: Exception) { failed = true }
            finally { page = null }
        }
    }
    val palette = currentImPalette()
    Dialog(close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = palette.canvas, contentColor = palette.ink) {
            Column(Modifier.safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                val current = page?.takeIf { it.number == index }
                val transform = remember(current) { PageTransform() }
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
                    if (current != null) TextButton(transform::toggle) {
                        Text(if (transform.scale > 1f) "还原" else "放大")
                    }
                    TextButton(close) { Text("关闭预览") }
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                Box(Modifier.weight(1f).fillMaxWidth().clipToBounds(), contentAlignment = Alignment.Center) {
                    when {
                        failed -> Column(Modifier.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("无法预览 PDF，请重试或保存到设备后打开。", color = palette.muted)
                            TextButton({ attempt++ }) { Text("重试") }
                        }
                        current == null -> CircularProgressIndicator(color = palette.ink)
                        else -> key(current) { PdfImage(current, transform) }
                    }
                }
                if (current != null) {
                    HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                    Row(
                        Modifier.fillMaxWidth().padding(vertical = 6.dp),
                        Arrangement.SpaceEvenly,
                        Alignment.CenterVertically,
                    ) {
                        TextButton({ index = current.number - 1 }, enabled = index > 0) { Text("上一页") }
                        Text(
                            "第 ${index + 1} 页，共 ${current.count} 页",
                            style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = "tnum"),
                            color = palette.muted,
                        )
                        TextButton({ index = current.number + 1 }, enabled = index < current.count - 1) { Text("下一页") }
                    }
                }
            }
        }
    }
}

private class PageTransform {
    var scale by mutableFloatStateOf(1f)
    var pan by mutableStateOf(Offset.Zero)

    fun toggle() {
        scale = if (scale > 1f) 1f else 2f
        pan = Offset.Zero
    }
}

@Composable
private fun PdfImage(page: RenderedPage, transform: PageTransform) = with(transform) {
    Image(remember(page) { page.image.asImageBitmap() }, "PDF 第 ${page.number + 1} 页",
        Modifier.fillMaxSize().pointerInput(page) {
            val fit = minOf(size.width.toFloat() / page.image.width, size.height.toFloat() / page.image.height)
            detectTransformGestures { center, delta, factor, _ ->
                val zoom = (scale * factor).coerceIn(1f, 4f)
                val focus = center - Offset(size.width / 2f, size.height / 2f)
                val offset = focus + (pan - focus) * (zoom / scale) + delta
                val x = (page.image.width * fit * zoom - size.width).coerceAtLeast(0f) / 2
                val y = (page.image.height * fit * zoom - size.height).coerceAtLeast(0f) / 2
                pan = Offset(offset.x.coerceIn(-x, x), offset.y.coerceIn(-y, y))
                scale = zoom
            }
        }.graphicsLayer { scaleX = scale; scaleY = scale; translationX = pan.x; translationY = pan.y })
}
