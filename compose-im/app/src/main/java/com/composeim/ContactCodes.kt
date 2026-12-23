package com.composeim

import android.content.ClipData
import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.composeim.client.InviteSecret
import com.google.zxing.*
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.net.URI
import java.net.URLDecoder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val handlePattern = Regex("[a-z0-9_]{3,32}")
private fun canonicalHandle(value: String) = value.removePrefix("@").lowercase().takeIf(handlePattern::matches)

internal fun contactLink(handle: String) = "iim://add-friend?handle=" + requireNotNull(canonicalHandle(handle.trim()))

internal fun contactHandle(input: String): String? {
    val url = try { URI(input.trim()) } catch (_: java.net.URISyntaxException) { return null }
    if (!url.scheme.equals("iim", true) || url.host?.lowercase() !in setOf("add-friend", "user") ||
        url.userInfo != null || url.port != -1) return null
    val handle = url.rawQuery?.split('&')?.firstOrNull { it.startsWith("handle=") }?.substringAfter('=')
    // URL query values use percent escapes, not form-url-encoded spaces.
    return handle?.let { canonicalHandle(URLDecoder.decode(it.replace("+", "%2B"), "UTF-8")) }
        ?: canonicalHandle(url.path.trim('/'))
}

internal fun readQr(bitmap: Bitmap): String? {
    val w = bitmap.width
    val h = bitmap.height
    val pixels = IntArray(w * h)
    bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
    val image = BinaryBitmap(HybridBinarizer(RGBLuminanceSource(w, h, pixels)))
    return try {
        QRCodeReader().decode(image, mapOf(DecodeHintType.TRY_HARDER to true)).text
    } catch (_: ReaderException) { null }
}

private suspend fun decodePhoto(resolver: ContentResolver, uri: Uri): String? = withContext(Dispatchers.IO) {
    if (uri.scheme != ContentResolver.SCHEME_CONTENT) return@withContext null
    try {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
        if (options.outWidth <= 0 || options.outHeight <= 0) return@withContext null
        options.inJustDecodeBounds = false
        options.inSampleSize = 1
        val longest = maxOf(options.outWidth, options.outHeight)
        while (longest / options.inSampleSize > 2048) options.inSampleSize *= 2
        val bitmap = resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
            ?: return@withContext null
        try { readQr(bitmap) } finally { bitmap.recycle() }
    } catch (cancel: CancellationException) {
        throw cancel
    } catch (_: Exception) { null }
}

@Composable
internal fun ContactCodes(ownHandle: String?, inCall: Boolean, onFriend: (String) -> Unit, onInvite: (InviteSecret) -> Unit) {
    val context = LocalContext.current
    var photo by rememberSaveable { mutableStateOf<Uri?>(null) }
    var invalid by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { photo = it }
    fun accept(value: String): Boolean {
        contactHandle(value)?.let { onFriend(it); return true }
        val secret = try { InviteSecret.parse(value) } catch (_: IllegalArgumentException) { return false }
        onInvite(secret)
        return true
    }
    LaunchedEffect(photo) {
        val source = photo ?: return@LaunchedEffect
        val value = decodePhoto(context.contentResolver, source)
        photo = null
        invalid = value == null || !accept(value)
    }
    if (inCall) Text("通话期间可输入公开 ID 或从相册识别")
    else ScanCode(photo == null, "好友名片或群邀请", "输入公开 ID") { accept(it) }
    TextButton({
        invalid = false
        picker.launch(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
    }, enabled = photo == null) { Text(if (photo == null) "从相册识别二维码" else "正在识别二维码…") }
    if (invalid) Text("未识别到好友名片或群邀请", Modifier.semantics { liveRegion = LiveRegionMode.Polite })
    ownHandle?.let(::canonicalHandle)?.let { handle ->
        var showing by rememberSaveable(handle) { mutableStateOf(false) }
        TextButton({ showing = true }) { Text("我的名片二维码") }
        if (showing) key(handle) { ContactCard(handle) { showing = false } }
    }
}

@Composable
internal fun ContactCard(
    handle: String,
    displayName: String? = null,
    photo: Bitmap? = null,
    close: () -> Unit,
) {
    val palette = currentImPalette()
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboard.current
    var copied by remember { mutableStateOf(false) }
    val qr by produceState<Bitmap?>(null, handle) {
        value = withContext(Dispatchers.Default) { qrBitmap(contactLink(handle)) }
    }
    AlertDialog(
        onDismissRequest = close,
        containerColor = palette.elevatedSurface,
        titleContentColor = palette.ink,
        textContentColor = palette.ink,
        title = { Text("我的名片", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold) },
        text = {
            Column(
                Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
                horizontalAlignment = androidx.compose.ui.Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                if (displayName != null) {
                    Row(
                        Modifier.fillMaxWidth(),
                        verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Avatar(displayName, photo, size = 48.dp)
                        Column(Modifier.weight(1f)) {
                            Text(displayName, style = MaterialTheme.typography.titleMedium, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = palette.ink)
                            Text("@$handle", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                        }
                    }
                }
                Surface(
                    shape = androidx.compose.foundation.shape.RoundedCornerShape(20.dp),
                    color = androidx.compose.ui.graphics.Color.White,
                    border = androidx.compose.foundation.BorderStroke(0.75.dp, palette.hairline),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Box(Modifier.fillMaxWidth().padding(18.dp), contentAlignment = androidx.compose.ui.Alignment.Center) {
                        val bitmap = qr
                        if (bitmap != null) {
                            Image(bitmap.asImageBitmap(), "好友名片二维码", Modifier.size(216.dp))
                        } else {
                            CircularProgressIndicator(Modifier.size(28.dp), color = androidx.compose.ui.graphics.Color.Black)
                        }
                    }
                }
                if (displayName == null) {
                    Text("@$handle", style = MaterialTheme.typography.titleMedium, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium, color = palette.ink)
                }
                Text("扫描上方二维码即可添加我为好友", style = MaterialTheme.typography.bodySmall, color = palette.muted)
                Button(
                    onClick = {
                        scope.launch {
                            clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("公开 ID", "@$handle")))
                            copied = true
                        }
                    },
                    modifier = Modifier.fillMaxWidth(),
                    shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.primaryButtonBg,
                        contentColor = palette.primaryButtonFg,
                    ),
                ) { Text(if (copied) "已复制公开 ID" else "复制公开 ID") }
            }
        },
        confirmButton = { TextButton(close) { Text("关闭") } },
    )
}
