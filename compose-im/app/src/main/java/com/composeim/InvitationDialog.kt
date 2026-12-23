package com.composeim

import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.composeim.client.*
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import java.text.DateFormat
import java.util.Date
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private fun dateTime(ms: Long) = DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT).format(Date(ms))

internal fun invitationQr(secret: InviteSecret) = qrBitmap(secret.shareUrl())

internal fun qrBitmap(payload: String): Bitmap {
    val matrix = QRCodeWriter().encode(payload, BarcodeFormat.QR_CODE, 512, 512)
    val pixels = IntArray(matrix.width * matrix.height) { i ->
        if (matrix[i % matrix.width, i / matrix.width]) android.graphics.Color.BLACK else android.graphics.Color.WHITE
    }
    return Bitmap.createBitmap(pixels, matrix.width, matrix.height, Bitmap.Config.ARGB_8888)
}

@Composable
private fun LazyItemScope.LinkCard(
    screen: InviteScreen.Manage, link: InviteLink, enabled: Boolean, canShare: () -> Boolean, revoke: () -> Unit
) {
    val context = LocalContext.current
    val expanded = link.id in screen.expanded
    Text("剩余 ${link.remaining} 次 · ${dateTime(link.expires)} 到期")
    if (expanded) {
        val qr by produceState<Bitmap?>(null, link.secret) {
            value = withContext(Dispatchers.Default) { invitationQr(link.secret) }
        }
        qr?.let { Image(it.asImageBitmap(), "群邀请二维码", Modifier.fillMaxWidth().heightIn(max = 224.dp).fillParentMaxHeight()) }
    }
    Row {
        TextButton({
            if (canShare()) screen.expanded = if (expanded) screen.expanded.remove(link.id) else screen.expanded.add(link.id)
        }, enabled = enabled) { Text(if (expanded) "收起" else "二维码") }
        TextButton({
            if (!canShare()) return@TextButton
            val intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, link.secret.shareUrl())
            context.startActivity(Intent.createChooser(intent, "分享群邀请"))
        }, enabled = enabled) { Text("分享") }
        TextButton(revoke, enabled = enabled) { Text("撤销") }
    }
    HorizontalDivider()
}

private class Confirmation(val command: InviteCommand, val title: String, val details: String, val secret: InviteSecret? = null, val close: Boolean = false)

@Composable
internal fun InvitationDialog(screen: InviteScreen, state: InvitationState, controller: InvitationController, inCall: Boolean) {
    var confirmation by remember(screen) { mutableStateOf<Confirmation?>(null) }
    val room = when (screen) {
        is InviteScreen.Input -> null
        is InviteScreen.Manage -> screen.room
        is InviteScreen.Preview -> screen.details?.room
    }
    val enabled = !state.busy && state.pending.none { it.room == room }
    val title = when (screen) {
        is InviteScreen.Input -> "通过邀请加入群聊"
        is InviteScreen.Preview -> "入群邀请"
        is InviteScreen.Manage -> "群邀请与审批"
    }
    AlertDialog(onDismissRequest = controller::dismiss, title = { Text(title) }, text = {
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (state.busy) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
            (state.loadError ?: state.message)?.let { item { Text(it) } }
            items(state.pending.filter { screen is InviteScreen.Input || it.room == room }, key = { it.operation.toString() }) { pending ->
                val action = pending.action
                val name = when (action) {
                    is InviteAction.Create -> "创建邀请"
                    is InviteAction.Revoke -> "撤销邀请"
                    is InviteAction.Submit -> "申请加入"
                    is InviteAction.Cancel -> "撤销申请"
                    is InviteAction.Decide -> if (action.approve) "批准申请" else "拒绝申请"
                }
                Text("待确认 · $name · ${pending.room.toString().take(8)}")
                TextButton({ controller.submit(pending, queryOnly = true) }, enabled = !state.busy) { Text("核对结果") }
                TextButton({
                    confirmation = Confirmation(pending, "结束待确认操作", "仅结束尚未执行的「$name」，已完成的操作会保留原结果。", close = true)
                }, enabled = !state.busy) { Text("结束待确认操作") }
                val auth = (screen as? InviteScreen.Preview)?.takeIf {
                    action is InviteAction.Submit && it.details?.invite == action.invite
                }?.secret
                if (room == pending.room && (action !is InviteAction.Submit || auth != null) &&
                    System.currentTimeMillis() < pending.deadline) {
                    TextButton({
                        confirmation = Confirmation(pending, "继续$name", "将使用同一操作核对结果。尚未执行且仍有效时会继续提交。", auth)
                    }, enabled = !state.busy) { Text("继续原操作") }
                }
            }
            when (screen) {
                is InviteScreen.Input -> item {
                    OutlinedTextField(screen.text, { screen.text = it; screen.invalid = false }, Modifier.testTag("invite-input"),
                        label = { Text("粘贴邀请链接或邀请码") }, isError = screen.invalid,
                        visualTransformation = PasswordVisualTransformation(), singleLine = true)
                    if (screen.invalid) Text("请检查邀请链接或邀请码", color = MaterialTheme.colorScheme.error)
                    TextButton({
                        try { controller.open(InviteScreen.Preview(InviteSecret.parse(screen.text))) }
                        catch (_: IllegalArgumentException) { screen.invalid = true }
                    }, enabled = screen.text.isNotBlank() && !state.busy) { Text("预览邀请") }
                    if (inCall) Text("通话期间请粘贴邀请链接")
                    else ScanInvitation(!state.busy) { controller.open(InviteScreen.Preview(it)) }
                }
                is InviteScreen.Preview -> screen.details?.let { preview ->
                    item {
                        Text(preview.title, style = MaterialTheme.typography.titleLarge)
                        Text("有效期至 " + dateTime(preview.expires))
                    }
                    when {
                        preview.member -> item { Text("已加入该群聊") }
                        preview.status == JoinStatus.PENDING -> item {
                            Text("等待管理员审批")
                            TextButton({
                                confirmation = Confirmation(InviteCommand(preview.room, InviteAction.Cancel(checkNotNull(preview.request))),
                                    "撤销申请", "撤销加入「${preview.title}」的申请？")
                            }, enabled = enabled) { Text("撤销申请") }
                        }
                        preview.status == JoinStatus.APPROVING -> item { Text("正在审批，请稍后刷新") }
                        preview.status == JoinStatus.APPROVED -> item { Text("申请已通过") }
                        else -> item {
                            if (preview.status == JoinStatus.REJECTED) Text("上次申请未通过")
                            if (preview.status == JoinStatus.CANCELLED) Text("上次申请已撤销")
                            val note = screen.note
                            val tooLong = note.trim().toByteArray().size > 500
                            OutlinedTextField(note, { screen.note = it }, Modifier.testTag("join-note"), isError = tooLong,
                                label = { Text("申请说明（可选）") }, maxLines = 3)
                            if (tooLong) Text("申请说明不能超过 500 字节")
                            TextButton({
                                val submit = InviteAction.Submit(preview.invite, screen.secret, note)
                                confirmation = Confirmation(InviteCommand(preview.room, submit), "申请加入",
                                    "向「${preview.title}」提交入群申请？", screen.secret)
                            }, enabled = enabled && !tooLong) { Text("申请加入") }
                        }
                    }
                }
                is InviteScreen.Manage -> screen.revision?.let { revision ->
                    item {
                        TextButton({
                            confirmation = Confirmation(InviteCommand(screen.room, InviteAction.Create(revision)), "创建邀请",
                                "邀请有效期为 7 天，最多批准 100 人入群。持有链接的人可以申请加入。")
                        }, enabled = enabled) { Text("创建邀请") }
                    }
                    items(screen.links, key = { it.id.toString() }) { link ->
                        LinkCard(screen, link, enabled, { controller.isCurrent(screen) }) {
                            confirmation = Confirmation(InviteCommand(screen.room, InviteAction.Revoke(link.id, revision)),
                                "撤销邀请", "撤销「${link.title}」将于 ${dateTime(link.expires)} 到期的链接？")
                        }
                    }
                    item { Text("入群申请", style = MaterialTheme.typography.titleMedium) }
                    if (screen.requests.isEmpty()) item { Text("暂无入群申请") }
                    items(screen.requests, key = { it.id.toString() }) { request ->
                        Text(request.applicant.toString())
                        request.note?.let { Text(it) }
                        Text(dateTime(request.created), style = MaterialTheme.typography.labelSmall)
                        Row {
                            for (approve in listOf(true, false)) {
                                val decision = if (approve) "批准" else "拒绝"
                                TextButton({
                                    val action = InviteAction.Decide(request.id, approve, revision)
                                    confirmation = Confirmation(InviteCommand(screen.room, action),
                                        "${decision}申请", "$decision ${request.applicant} 的入群申请？")
                                }, enabled = enabled) { Text(decision) }
                            }
                        }
                    }
                    if (screen.cursor != null) item {
                        TextButton({ controller.more(screen) }, enabled = enabled) { Text("加载更多") }
                    }
                }
            }
        }
    }, confirmButton = { TextButton(controller::dismiss) { Text("关闭") } },
        dismissButton = {
            if (screen !is InviteScreen.Input) TextButton({ controller.open(screen) }, enabled = !state.busy) { Text("刷新") }
        })
    confirmation?.let { detail ->
        ConfirmDialog(detail.title, detail.details, { confirmation = null }) {
            if (screen !is InviteScreen.Manage || controller.isCurrent(screen))
                controller.submit(detail.command, detail.secret, close = detail.close)
        }
    }
}
