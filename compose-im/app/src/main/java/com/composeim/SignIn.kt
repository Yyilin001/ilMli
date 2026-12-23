package com.composeim

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Error
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.composeim.client.Registration
import com.composeim.client.SignInIssue
import com.composeim.client.signInIssue
import kotlinx.coroutines.launch

@Composable
internal fun SignIn(
    busy: Boolean,
    configured: Boolean,
    sessionRejected: Boolean,
    submit: (String, String, Registration?) -> Unit,
    recover: () -> Unit,
) {
    var register by rememberSaveable { mutableStateOf(false) }
    var account by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var show by remember { mutableStateOf(false) }
    var handle by rememberSaveable { mutableStateOf("") }
    var name by rememberSaveable { mutableStateOf("") }
    var feedback by remember { mutableStateOf<String?>(null) }
    var anyFieldFocused by remember { mutableStateOf(false) }

    val focus = LocalFocusManager.current
    val accountFocus = remember { FocusRequester() }
    val passwordFocus = remember { FocusRequester() }
    val handleFocus = remember { FocusRequester() }
    val nameFocus = remember { FocusRequester() }
    val scroll = rememberScrollState()
    val scope = rememberCoroutineScope()
    val palette = currentImPalette()
    val enabled = configured && !busy

    fun confirm() {
        if (!enabled) return
        val publicId = handle.trim()
        val registration = if (register) Registration(publicId, name.trim()) else null
        feedback = when {
            register && (account.isBlank() || password.isEmpty() || publicId.removePrefix("@").isBlank() || name.isBlank()) ->
                "请输入账号、密码、公开 ID 和显示名称。"
            account.isBlank() || password.isEmpty() -> "请输入账号和密码。"
            else -> when (signInIssue(account.trim(), password, registration)) {
                SignInIssue.ACCOUNT -> "账号需为 3 到 64 位，仅限英文字母、数字、下划线和连字符。"
                SignInIssue.PASSWORD -> "密码需为 12 到 1024 字节，不能包含空字符。"
                SignInIssue.PUBLIC_HANDLE -> "公开 ID 需为 3 到 32 位，仅限英文字母、数字和下划线。"
                SignInIssue.DISPLAY_NAME -> "显示名称需为 1 到 80 字节，不能包含控制字符或特殊空白。"
                null -> null
            }
        }
        focus.clearFocus()
        show = false
        if (feedback != null) {
            scope.launch { scroll.animateScrollTo(0) }
            return
        }
        val secret = password
        password = ""
        submit(account.trim(), secret, registration?.copy(handle = publicId.removePrefix("@")))
    }

    val title = if (register) "创建账号" else "登录 ilMli"
    val subtitle = if (register) "设置账号与公开资料，即刻开始沟通" else "输入账号与密码继续"
    val notice = feedback ?: if (!register && sessionRejected) "登录已失效，请重新登录。" else null

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.canvas)
            .safeDrawingPadding()
            .imePadding()
            .pointerInput(Unit) {
                detectTapGestures(onTap = { focus.clearFocus() })
            },
        contentAlignment = Alignment.Center,
    ) {
        val largeText = LocalDensity.current.fontScale > 1.4f
        val wide = maxWidth >= 840.dp && !largeText
        val compact = maxHeight < 600.dp || maxWidth < 360.dp || largeText
        val compactHeader = compact || (anyFieldFocused && !wide)

        Row(
            modifier = Modifier
                .widthIn(max = if (wide) 960.dp else 440.dp)
                .fillMaxWidth()
                .verticalScroll(scroll)
                .padding(
                    horizontal = if (wide) 36.dp else if (compact) 16.dp else 24.dp,
                    vertical = if (compact) 14.dp else 28.dp,
                ),
            horizontalArrangement = Arrangement.spacedBy(48.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (wide) {
                Column(
                    modifier = Modifier.weight(0.95f).padding(end = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(20.dp),
                ) {
                    MinimalBrandMark(size = 52.dp, palette = palette)
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = if (register) "创建你的 ilMli 身份" else "纯粹、即时的跨端沟通",
                            color = palette.ink,
                            style = MaterialTheme.typography.headlineLarge,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.6).sp,
                        )
                        Text(
                            text = "在手机、平板与桌面设备间保持一致的消息、文件与实时通话体验。",
                            color = palette.muted,
                            style = MaterialTheme.typography.bodyLarge,
                        )
                    }
                    HorizontalDivider(color = palette.hairline, thickness = 0.75.dp)
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Icon(Icons.Default.Videocam, null, tint = palette.ink, modifier = Modifier.size(20.dp))
                            Text("端到端同步与高清音视频通话", color = palette.ink, style = MaterialTheme.typography.bodyMedium)
                        }
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Icon(Icons.Default.Security, null, tint = palette.ink, modifier = Modifier.size(20.dp))
                            Text("离线恢复码与登录设备管理", color = palette.ink, style = MaterialTheme.typography.bodyMedium)
                        }
                    }
                }
            }

            val formModifier = if (wide) {
                Modifier
                    .weight(1f)
                    .widthIn(max = 430.dp)
                    .clip(RoundedCornerShape(24.dp))
                    .background(palette.elevatedSurface)
                    .border(1.dp, palette.hairline, RoundedCornerShape(24.dp))
                    .padding(32.dp)
            } else {
                Modifier.weight(1f)
            }

            Column(
                modifier = formModifier,
                horizontalAlignment = Alignment.Start,
                verticalArrangement = Arrangement.spacedBy(if (compactHeader) 16.dp else 24.dp),
            ) {
                // 1. Minimal Brand Header (mirrors iOS SignInView.brandHeader)
                if (wide) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            text = title,
                            modifier = Modifier.semantics { heading() },
                            color = palette.ink,
                            style = MaterialTheme.typography.headlineSmall,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.4).sp,
                        )
                        Text(text = subtitle, color = palette.muted, style = MaterialTheme.typography.bodyMedium)
                    }
                } else if (compactHeader) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        MinimalBrandMark(size = 36.dp, palette = palette)
                        Text(
                            text = title,
                            modifier = Modifier.semantics { heading() },
                            color = palette.ink,
                            style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.SemiBold,
                            letterSpacing = (-0.3).sp,
                        )
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
                        MinimalBrandMark(size = 48.dp, palette = palette)
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = title,
                                modifier = Modifier.semantics { heading() },
                                color = palette.ink,
                                fontSize = 30.sp,
                                lineHeight = 36.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = (-0.6).sp,
                            )
                            Text(
                                text = subtitle,
                                color = palette.muted,
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        }
                    }
                }

                // 2. Monochrome Pill Mode Switcher (mirrors iOS SignInView.modeToggle)
                MinimalModeToggle(
                    register = register,
                    enabled = !busy,
                    palette = palette,
                    onSelect = { nextRegister ->
                        if (register != nextRegister) {
                            focus.clearFocus()
                            feedback = null
                            show = false
                            register = nextRegister
                        }
                    },
                )

                // 3. Feedback Banner (mirrors iOS SignInView.feedbackBanner)
                AnimatedVisibility(
                    visible = notice != null,
                    enter = fadeIn(tween(160)) + expandVertically(tween(180)),
                    exit = fadeOut(tween(120)) + shrinkVertically(tween(140)),
                ) {
                    if (notice != null) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(11.dp))
                                .background(palette.dangerSurface)
                                .padding(horizontal = 12.dp, vertical = 10.dp)
                                .semantics { liveRegion = LiveRegionMode.Polite },
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Default.Error,
                                contentDescription = null,
                                tint = palette.hangupRed,
                                modifier = Modifier.padding(top = 1.dp).size(18.dp),
                            )
                            Text(
                                text = notice,
                                color = palette.dangerTint,
                                style = MaterialTheme.typography.bodySmall,
                            )
                        }
                    }
                }

                // 4. Minimal Label-Above-Field Stack (mirrors iOS SignInView.fieldsStack)
                Column(verticalArrangement = Arrangement.spacedBy(if (compact) 10.dp else 14.dp)) {
                    MinimalAuthField(
                        label = "账号",
                        value = account,
                        onValueChange = { account = it; feedback = null },
                        placeholder = "输入登录账号",
                        tag = "account",
                        enabled = !busy,
                        palette = palette,
                        focusRequester = accountFocus,
                        onFocusChanged = { if (it) anyFieldFocused = true },
                        keyboardOptions = KeyboardOptions(
                            imeAction = ImeAction.Next,
                            autoCorrectEnabled = false,
                        ),
                        keyboardActions = KeyboardActions(onNext = { passwordFocus.requestFocus() }),
                    )

                    MinimalAuthField(
                        label = "密码",
                        value = password,
                        onValueChange = { password = it; feedback = null },
                        placeholder = "输入密码",
                        tag = "password",
                        enabled = !busy,
                        palette = palette,
                        focusRequester = passwordFocus,
                        onFocusChanged = { if (it) anyFieldFocused = true },
                        visualTransformation = if (show) VisualTransformation.None else PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(
                            keyboardType = KeyboardType.Password,
                            imeAction = if (register) ImeAction.Next else ImeAction.Done,
                            autoCorrectEnabled = false,
                        ),
                        keyboardActions = KeyboardActions(
                            onNext = { if (register) handleFocus.requestFocus() },
                            onDone = { confirm() },
                        ),
                        trailing = {
                            IconButton(
                                onClick = { show = !show },
                                enabled = !busy,
                                modifier = Modifier.size(40.dp),
                            ) {
                                Icon(
                                    imageVector = if (show) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                                    contentDescription = if (show) "隐藏密码" else "显示密码",
                                    tint = if (show) palette.ink else palette.muted,
                                    modifier = Modifier.size(20.dp),
                                )
                            }
                        },
                    )

                    if (register) {
                        MinimalAuthField(
                            label = "公开 ID",
                            value = handle,
                            onValueChange = { handle = it; feedback = null },
                            placeholder = "例如 alice",
                            tag = "handle",
                            enabled = !busy,
                            palette = palette,
                            focusRequester = handleFocus,
                            onFocusChanged = { if (it) anyFieldFocused = true },
                            prefix = "@",
                            keyboardOptions = KeyboardOptions(
                                imeAction = ImeAction.Next,
                                autoCorrectEnabled = false,
                            ),
                            keyboardActions = KeyboardActions(onNext = { nameFocus.requestFocus() }),
                        )

                        MinimalAuthField(
                            label = "显示名称",
                            value = name,
                            onValueChange = { name = it; feedback = null },
                            placeholder = "设置显示名称",
                            tag = "name",
                            enabled = !busy,
                            palette = palette,
                            focusRequester = nameFocus,
                            onFocusChanged = { if (it) anyFieldFocused = true },
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                            keyboardActions = KeyboardActions(onDone = { confirm() }),
                        )
                    }
                }

                // 5. High-Contrast Monochrome Primary CTA (mirrors iOS SignInView.submitButton)
                Button(
                    onClick = ::confirm,
                    enabled = enabled,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 52.dp)
                        .testTag("submit"),
                    shape = RoundedCornerShape(13.dp),
                    elevation = ButtonDefaults.buttonElevation(
                        defaultElevation = 0.dp,
                        pressedElevation = 0.dp,
                        disabledElevation = 0.dp,
                    ),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = palette.primaryButtonBg,
                        contentColor = palette.primaryButtonFg,
                        disabledContainerColor = palette.fieldSurface,
                        disabledContentColor = palette.muted,
                    ),
                ) {
                    if (busy) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            color = palette.muted,
                            strokeWidth = 2.dp,
                        )
                        Spacer(Modifier.width(10.dp))
                    }
                    Text(
                        text = if (busy) "正在验证…" else if (register) "创建账号" else "继续",
                        style = MaterialTheme.typography.bodyLarge,
                        fontWeight = FontWeight.SemiBold,
                    )
                }

                if (register) {
                    Text(
                        text = "注册后请在「我的 → 账号安全」设置离线恢复码。若密码和恢复码都丢失，将无法找回账号。",
                        color = palette.muted,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }

                if (!configured) {
                    Text(
                        text = "请在构建时配置账号服务和网关地址",
                        color = palette.dangerTint,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }

                // 6. Subtle Monochrome Footer Link (mirrors iOS SignInView.footerLinks)
                Box(
                    modifier = Modifier.fillMaxWidth(),
                    contentAlignment = Alignment.Center,
                ) {
                    TextButton(
                        onClick = {
                            focus.clearFocus()
                            show = false
                            recover()
                        },
                        enabled = enabled,
                        modifier = Modifier.heightIn(min = 44.dp),
                        colors = ButtonDefaults.textButtonColors(
                            contentColor = palette.muted,
                            disabledContentColor = palette.muted.copy(alpha = 0.45f),
                        ),
                    ) {
                        Text(
                            text = "通过恢复码找回账号",
                            style = MaterialTheme.typography.bodySmall,
                            fontWeight = FontWeight.Medium,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun MinimalBrandMark(size: Dp, palette: ImPalette) {
    val shape = RoundedCornerShape(percent = 28)
    Box(
        modifier = Modifier
            .size(size)
            .clip(shape)
            .background(palette.primaryButtonBg),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = Icons.Default.Forum,
            contentDescription = null,
            tint = palette.primaryButtonFg,
            modifier = Modifier.size(size * 0.48f),
        )
    }
}

@Composable
private fun MinimalModeToggle(
    register: Boolean,
    enabled: Boolean,
    palette: ImPalette,
    onSelect: (Boolean) -> Unit,
) {
    val trackShape = RoundedCornerShape(12.dp)
    val pillShape = RoundedCornerShape(9.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(trackShape)
            .background(palette.fieldSurface)
            .border(0.75.dp, palette.hairline, trackShape)
            .padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        listOf("登录" to false, "注册" to true).forEach { (label, target) ->
            val selected = register == target
            val textColor by animateColorAsState(
                targetValue = if (selected) palette.ink else palette.muted,
                animationSpec = tween(160),
                label = "mode-text-$label",
            )
            Box(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 38.dp)
                    .then(
                        if (selected) {
                            Modifier
                                .shadow(
                                    elevation = if (palette.dark) 2.dp else 1.5.dp,
                                    shape = pillShape,
                                    ambientColor = Color.Black.copy(alpha = 0.14f),
                                    spotColor = Color.Black.copy(alpha = 0.14f),
                                )
                                .clip(pillShape)
                                .background(palette.segmentActiveSurface)
                        } else {
                            Modifier.clip(pillShape)
                        },
                    )
                    .clickable(enabled = enabled, role = Role.Tab) { onSelect(target) }
                    .semantics { this.selected = selected },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    color = textColor,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun MinimalAuthField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    tag: String,
    enabled: Boolean,
    palette: ImPalette,
    focusRequester: FocusRequester,
    onFocusChanged: (Boolean) -> Unit,
    prefix: String? = null,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    trailing: (@Composable () -> Unit)? = null,
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(13.dp)
    val bgColor by animateColorAsState(
        targetValue = if (focused) palette.fieldFocusedSurface else palette.fieldSurface,
        animationSpec = tween(140),
        label = "field-bg-$tag",
    )
    val borderColor by animateColorAsState(
        targetValue = if (focused) palette.ink else palette.hairline,
        animationSpec = tween(140),
        label = "field-border-$tag",
    )
    val labelColor by animateColorAsState(
        targetValue = if (focused) palette.ink else palette.muted,
        animationSpec = tween(140),
        label = "field-label-$tag",
    )

    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            text = label,
            color = labelColor,
            style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.padding(start = 2.dp),
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 50.dp)
                .clip(shape)
                .background(bgColor)
                .border(
                    width = if (focused) 1.25.dp else 0.75.dp,
                    color = borderColor,
                    shape = shape,
                )
                .padding(start = 14.dp, end = if (trailing != null) 4.dp else 14.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (prefix != null) {
                Text(
                    text = prefix,
                    color = palette.muted,
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.padding(end = 2.dp),
                )
            }
            Box(
                modifier = Modifier.weight(1f),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (value.isEmpty()) {
                    Text(
                        text = placeholder,
                        color = palette.muted.copy(alpha = 0.75f),
                        style = MaterialTheme.typography.bodyLarge,
                    )
                }
                BasicTextField(
                    value = value,
                    onValueChange = onValueChange,
                    enabled = enabled,
                    singleLine = true,
                    textStyle = TextStyle(
                        color = palette.ink,
                        fontSize = MaterialTheme.typography.bodyLarge.fontSize,
                        lineHeight = MaterialTheme.typography.bodyLarge.lineHeight,
                    ),
                    cursorBrush = SolidColor(palette.ink),
                    visualTransformation = visualTransformation,
                    keyboardOptions = keyboardOptions,
                    keyboardActions = keyboardActions,
                    modifier = Modifier
                        .fillMaxWidth()
                        .focusRequester(focusRequester)
                        .onFocusChanged {
                            focused = it.isFocused
                            onFocusChanged(it.isFocused)
                        }
                        .testTag(tag),
                )
            }
            trailing?.invoke()
        }
    }
}
