package com.composeim

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import com.composeim.client.AccountClient

internal enum class SecurityAction(val title: String, val submit: String) {
    CHANGE("修改登录密码", "更新密码"), SETUP("设置离线恢复码", "启用恢复码"), RECOVER("通过恢复码找回账号", "重置密码")
}

@Composable
private fun SecretField(
    text: String,
    label: String,
    tag: String,
    enabled: Boolean,
    palette: ImPalette,
    update: (String) -> Unit,
) {
    var visible by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(13.dp)
    OutlinedTextField(
        value = text,
        onValueChange = update,
        modifier = Modifier.fillMaxWidth().testTag(tag),
        enabled = enabled,
        singleLine = true,
        shape = shape,
        label = { Text(label) },
        visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
        colors = OutlinedTextFieldDefaults.colors(
            focusedBorderColor = palette.ink,
            unfocusedBorderColor = palette.hairline,
            focusedContainerColor = palette.fieldFocusedSurface,
            unfocusedContainerColor = palette.fieldSurface,
            focusedLabelColor = palette.ink,
            unfocusedLabelColor = palette.muted,
            cursorColor = palette.ink,
        ),
        trailingIcon = {
            IconButton(onClick = { visible = !visible }, enabled = enabled) {
                Icon(
                    imageVector = if (visible) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                    contentDescription = if (visible) "隐藏$label" else "显示$label",
                    tint = if (visible) palette.ink else palette.muted,
                )
            }
        },
    )
}

@Composable
internal fun SecurityDialog(action: SecurityAction, state: ClientState, model: NativeModel) {
    // Secrets must not enter saved instance state or a persistent app store.
    var handle by remember { mutableStateOf("") }
    var current by remember { mutableStateOf("") }
    var next by remember { mutableStateOf("") }
    var confirmation by remember { mutableStateOf("") }
    var code by remember { mutableStateOf("") }
    var saved by remember { mutableStateOf(false) }
    var copied by remember { mutableStateOf(false) }
    var confirming by remember { mutableStateOf(false) }
    val editing = !state.busy && !state.uncertain
    val setup = action == SecurityAction.SETUP
    val recover = action == SecurityAction.RECOVER
    val valid = handle.trim().matches(Regex("[a-zA-Z0-9_-]{3,64}")) &&
        (recover || current.toByteArray().size in 12..1024) &&
        (setup || next.toByteArray().size in 12..1024 && next == confirmation && next != current) &&
        (!setup || saved) && (action == SecurityAction.CHANGE || code.trim().matches(Regex("[a-f0-9]{64}")))
    fun dismiss() { if (!state.busy) model.security(null) }
    val palette = currentImPalette()
    @Suppress("DEPRECATION")
    val clipboard = LocalClipboardManager.current
    val fieldShape = RoundedCornerShape(13.dp)

    Dialog(
        onDismissRequest = ::dismiss,
        properties = DialogProperties(
            securePolicy = SecureFlagPolicy.SecureOn,
            usePlatformDefaultWidth = false,
        ),
    ) {
        Surface(
            modifier = Modifier
                .safeDrawingPadding()
                .padding(horizontal = 16.dp, vertical = 20.dp)
                .widthIn(max = 440.dp)
                .fillMaxWidth(),
            shape = RoundedCornerShape(22.dp),
            color = palette.cardSurface,
            border = BorderStroke(0.75.dp, palette.hairline),
            shadowElevation = if (palette.dark) 0.dp else 8.dp,
        ) {
            Column(
                modifier = Modifier.padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        text = action.title,
                        color = palette.ink,
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                    )
                    TextButton(onClick = ::dismiss, enabled = !state.busy) {
                        Text("关闭", color = palette.muted)
                    }
                }

                if (!recover) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(palette.fieldSurface)
                            .border(0.75.dp, palette.hairline, RoundedCornerShape(12.dp))
                            .padding(4.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        listOf(SecurityAction.CHANGE, SecurityAction.SETUP).forEach { target ->
                            val selected = action == target
                            TextButton(
                                onClick = { if (action != target) model.security(target) },
                                enabled = editing,
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(if (selected) palette.segmentActiveSurface else palette.fieldSurface),
                                colors = ButtonDefaults.textButtonColors(
                                    contentColor = if (selected) palette.ink else palette.muted,
                                ),
                            ) {
                                Text(
                                    text = target.title,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                }

                Column(
                    modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    OutlinedTextField(
                        value = handle,
                        onValueChange = { handle = it },
                        modifier = Modifier.fillMaxWidth().testTag("security-account"),
                        singleLine = true,
                        enabled = editing,
                        shape = fieldShape,
                        label = { Text("登录账号") },
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = palette.ink,
                            unfocusedBorderColor = palette.hairline,
                            focusedContainerColor = palette.fieldFocusedSurface,
                            unfocusedContainerColor = palette.fieldSurface,
                            focusedLabelColor = palette.ink,
                            unfocusedLabelColor = palette.muted,
                            cursorColor = palette.ink,
                        ),
                    )
                    if (!recover) SecretField(current, "当前密码", "security-current", editing, palette) { current = it }
                    if (recover) SecretField(code, "64 位恢复码", "security-code", editing, palette) { code = it }
                    if (setup) {
                        Text(
                            text = "离线记录完整恢复码，妥善保管。启用后旧码失效，客户端不会保存副本。",
                            color = palette.muted,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        if (code.isEmpty()) {
                            OutlinedButton(
                                onClick = { code = AccountClient.recoveryCode(); copied = false },
                                enabled = editing,
                                modifier = Modifier.fillMaxWidth().heightIn(min = 46.dp),
                                shape = RoundedCornerShape(12.dp),
                                border = BorderStroke(0.75.dp, palette.hairline),
                            ) { Text("生成恢复码", color = palette.ink) }
                        } else {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(13.dp))
                                    .background(palette.fieldSurface)
                                    .border(0.75.dp, palette.hairline, RoundedCornerShape(13.dp))
                                    .padding(14.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Text(
                                    text = code.chunked(16).joinToString("\n"),
                                    color = palette.ink,
                                    fontFamily = FontFamily.Monospace,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    TextButton(
                                        onClick = {
                                            clipboard.setText(AnnotatedString(code))
                                            copied = true
                                        },
                                        enabled = editing,
                                    ) {
                                        Icon(
                                            imageVector = if (copied) Icons.Default.Check else Icons.Default.ContentCopy,
                                            contentDescription = null,
                                            tint = if (copied) palette.acceptGreen else palette.ink,
                                            modifier = Modifier.size(16.dp),
                                        )
                                        Spacer(Modifier.width(6.dp))
                                        Text(
                                            text = if (copied) "已复制" else "复制恢复码",
                                            color = if (copied) palette.acceptGreen else palette.ink,
                                        )
                                    }
                                    TextButton(
                                        onClick = {
                                            code = AccountClient.recoveryCode()
                                            saved = false
                                            copied = false
                                        },
                                        enabled = editing,
                                    ) {
                                        Icon(Icons.Default.Refresh, null, tint = palette.muted, modifier = Modifier.size(16.dp))
                                        Spacer(Modifier.width(4.dp))
                                        Text("重新生成", color = palette.muted)
                                    }
                                }
                            }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .toggleable(saved, enabled = editing, role = Role.Checkbox) { saved = it }
                                    .padding(vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Checkbox(saved, null)
                                Text("我已离线保存恢复码", color = palette.ink, style = MaterialTheme.typography.bodyMedium)
                            }
                        }
                    } else {
                        SecretField(next, "新密码", "security-next", editing, palette) { next = it }
                        SecretField(confirmation, "确认新密码", "security-confirm", editing, palette) { confirmation = it }
                        Text(
                            text = "密码须为 12 至 1024 个 UTF-8 字节。更新后所有设备将退出登录，恢复码将失效。",
                            color = palette.muted,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        if (confirmation.isNotEmpty() && confirmation != next) {
                            Text("两次密码不一致", color = palette.dangerTint, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                    state.securityFeedback?.let { feedback ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(11.dp))
                                .background(palette.dangerSurface)
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(Icons.Default.Error, null, tint = palette.hangupRed, modifier = Modifier.size(18.dp))
                            Text(feedback, color = palette.dangerTint, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                    if (state.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                }

                Button(
                    onClick = { confirming = true },
                    enabled = editing && valid,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 50.dp),
                    shape = RoundedCornerShape(13.dp),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.primaryButtonBg,
                        contentColor = palette.primaryButtonFg,
                        disabledContainerColor = palette.fieldSurface,
                        disabledContentColor = palette.muted,
                    ),
                ) {
                    Text(action.submit, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
    if (confirming) ConfirmDialog(
        action.submit,
        if (setup) "启用已保存的新恢复码，并使旧码失效？" else "确认更新密码并退出所有登录设备？",
        { confirming = false },
    ) { model.updatePassword(handle, current, next, code) }
}
