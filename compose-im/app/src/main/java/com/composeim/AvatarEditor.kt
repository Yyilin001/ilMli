package com.composeim

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

@Composable
internal fun AvatarPicker(label: String?, enabled: Boolean, revision: Long, save: (Long, ByteArray) -> Unit) {
    var source by rememberSaveable { mutableStateOf<Uri?>(null) }
    var baseline by rememberSaveable { mutableLongStateOf(0) }
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { source = it }
    if (label != null) TextButton({
        baseline = revision
        picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
    }, enabled = enabled) { Text(label) }
    source?.let { uri ->
        key(uri) {
            AvatarEditor(uri, { source = null }) { bytes ->
                source = null
                save(baseline, bytes)
            }
        }
    }
}

@Composable
internal fun AvatarEditor(uri: Uri, dismiss: () -> Unit, save: (ByteArray) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var image by remember { mutableStateOf<Bitmap?>(null) }
    var error by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var zoom by rememberSaveable { mutableFloatStateOf(1f) }
    var x by rememberSaveable { mutableFloatStateOf(.5f) }
    var y by rememberSaveable { mutableFloatStateOf(.5f) }
    fun crop() = AvatarCrop(zoom, x, y)
    LaunchedEffect(uri) {
        try { image = selectedAvatar(context, uri) }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Exception) { error = true }
    }
    AlertDialog(onDismissRequest = { if (!busy) dismiss() },
        title = { Text("裁剪头像") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                val bitmap = image
                when {
                    error -> Text("无法处理这张照片，请重新选择")
                    bitmap == null -> CircularProgressIndicator()
                    else -> {
                        val paint = remember { Paint(Paint.FILTER_BITMAP_FLAG) }
                        Canvas(Modifier.sizeIn(maxWidth = 262.dp).fillMaxWidth().aspectRatio(1f).clip(androidx.compose.foundation.shape.RoundedCornerShape(percent = 30))
                            .testTag("avatar-crop").semantics { contentDescription = "头像预览" }
                            .pointerInput(bitmap) {
                                detectTransformGestures { _, pan, scale, _ ->
                                    zoom = (zoom * scale).coerceIn(1f, 4f)
                                    val side = crop().rect(bitmap).width()
                                    fun move(value: Float, delta: Float, length: Int) =
                                        if (length == side) .5f else
                                            (value - delta * side / size.width / (length - side)).coerceIn(0f, 1f)
                                    x = move(x, pan.x, bitmap.width)
                                    y = move(y, pan.y, bitmap.height)
                                }
                            }) {
                            drawRect(androidx.compose.ui.graphics.Color.White)
                            drawContext.canvas.nativeCanvas.drawBitmap(bitmap, crop().rect(bitmap),
                                RectF(0f, 0f, size.width, size.height), paint)
                        }
                        Text("拖动调整位置，双指缩放", style = MaterialTheme.typography.bodyMedium)
                        CropSlider("缩放", zoom, 1f..4f) { zoom = it }
                        val side = crop().rect(bitmap).width()
                        if (bitmap.width > side) CropSlider("水平", x) { x = it }
                        if (bitmap.height > side) CropSlider("垂直", y) { y = it }
                        TextButton({ zoom = 1f; x = .5f; y = .5f }) { Text("重置") }
                    }
                }
            }
        },
        confirmButton = {
            TextButton({
                val bitmap = image ?: return@TextButton
                val selection = crop()
                busy = true
                scope.launch {
                    val jpeg = try { selection.jpeg(bitmap) }
                    catch (cancelled: CancellationException) { throw cancelled }
                    catch (_: Exception) { error = true; busy = false; return@launch }
                    save(jpeg)
                }
            }, enabled = image != null && !error && !busy) { Text("使用头像") }
        },
        dismissButton = { TextButton(dismiss, enabled = !busy) { Text("取消") } })
}

@Composable
private fun CropSlider(label: String, value: Float, range: ClosedFloatingPointRange<Float> = 0f..1f,
                       change: (Float) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, style = MaterialTheme.typography.labelLarge, modifier = Modifier.clearAndSetSemantics {})
        Slider(value, change, Modifier.weight(1f).semantics { contentDescription = label }, valueRange = range)
    }
}
