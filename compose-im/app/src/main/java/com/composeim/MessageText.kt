package com.composeim

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import com.composeim.client.RoomMessage
import com.composeim.client.TextStyleKind
import com.composeim.client.TextSpan

private val labels = listOf("粗体", "斜体", "下划线", "删除线", "隐藏内容", "代码", "预格式文本", "链接")

@Composable
internal fun FormatButton(kind: TextStyleKind?, select: (TextStyleKind?) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Column {
        TextButton({ open = true }) { Text(kind?.let { labels[it.ordinal] } ?: "Aa") }
        DropdownMenu(open, { open = false }) {
            DropdownMenuItem({ Text("普通文本") }, { select(null); open = false })
            for (style in TextStyleKind.entries) {
                DropdownMenuItem({ Text(labels[style.ordinal]) }, { select(style); open = false })
            }
        }
    }
}

@Composable
internal fun FormatPickerDialog(
    kind: TextStyleKind?,
    select: (TextStyleKind?) -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("文字样式") },
        text = {
            Column {
                TextButton({ select(null); onDismiss() }) {
                    Text(if (kind == null) "✓ 普通文本" else "普通文本")
                }
                for (style in TextStyleKind.entries) {
                    val label = labels[style.ordinal]
                    TextButton({ select(style); onDismiss() }) {
                        Text(if (kind == style) "✓ $label" else label)
                    }
                }
            }
        },
        confirmButton = { TextButton(onDismiss) { Text("关闭") } },
    )
}

@Composable
internal fun MessageText(row: RoomMessage) = key(row.id, row.revision) { MessageText(row.text, row.spans) }

@Composable
internal fun MessageText(content: String, spans: List<TextSpan>) {
    if (spans.isEmpty()) return Text(content)
    val palette = currentImPalette()
    val onDarkBubble = LocalContentColor.current == androidx.compose.ui.graphics.Color.White
    val linkColor = if (onDarkBubble) androidx.compose.ui.graphics.Color(0xFF93C5FD) else palette.accentBlue
    var reveal by remember(content, spans) { mutableStateOf(false) }
    val spoiler = spans.any { it.kind == TextStyleKind.SPOILER }
    val body = remember(content, spans, linkColor, reveal) {
        val text = content.toCharArray()
        if (!reveal) for (span in spans) if (span.kind == TextStyleKind.SPOILER)
            text.fill('█', span.start, span.start + span.length)
        buildAnnotatedString {
            append(text.concatToString())
            for (span in spans) {
                if (span.kind == TextStyleKind.SPOILER) continue
                val style = span.kind.style(linkColor)
                addStyle(style, span.start, span.start + span.length)
            }
        }
    }
    Text(body)
    val buttonColors = ButtonDefaults.textButtonColors(contentColor = linkColor)
    if (spoiler) TextButton({ reveal = !reveal }, colors = buttonColors) { Text(if (reveal) "隐藏内容" else "显示隐藏内容") }
    if (!spoiler || reveal) {
        val handler = LocalUriHandler.current
        var selected by remember(content, spans) { mutableStateOf<String?>(null) }
        var error by remember { mutableStateOf(false) }
        for (url in spans.mapNotNull(TextSpan::url).distinct()) {
            TextButton({ selected = url }, colors = buttonColors) { Text(url, maxLines = 2) }
        }
        selected?.let { url ->
            ConfirmDialog("在浏览器中打开链接", url, { selected = null }) {
                try { handler.openUri(url) } catch (_: IllegalArgumentException) { error = true }
            }
        }
        if (error) Text("无法打开此链接")
    }
}

internal fun TextStyleKind.style(primary: androidx.compose.ui.graphics.Color) = when (this) {
    TextStyleKind.BOLD -> SpanStyle(fontWeight = FontWeight.Bold)
    TextStyleKind.ITALIC -> SpanStyle(fontStyle = FontStyle.Italic)
    TextStyleKind.UNDERLINE -> SpanStyle(textDecoration = TextDecoration.Underline)
    TextStyleKind.STRIKETHROUGH -> SpanStyle(textDecoration = TextDecoration.LineThrough)
    TextStyleKind.CODE, TextStyleKind.PREFORMATTED -> SpanStyle(fontFamily = FontFamily.Monospace)
    TextStyleKind.LINK -> SpanStyle(color = primary, textDecoration = TextDecoration.Underline)
    TextStyleKind.SPOILER -> SpanStyle(background = primary.copy(alpha = 0.2f))
}
