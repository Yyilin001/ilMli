package com.composeim

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AttachFile
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.FormatSize
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * 聊天底部内联面板类型（与 iOS `ComposerBottomTray`、Flutter `_ComposerBottomTray` 语义对齐）。
 */
internal enum class ComposerBottomTray {
    OPTIONS,
    STICKERS,
}

internal object ChatBottomDockDefaults {
    const val DEFAULT_KEYBOARD_HEIGHT_DP = 290f
    const val MIN_STICKER_TRAY_HEIGHT_DP = 240f
    const val MAX_STICKER_TRAY_HEIGHT_DP = 380f
    const val MIN_VALID_KEYBOARD_SAMPLE_DP = 200f
    const val FOCUS_GRACE_MILLIS = 320L
    const val TRAY_ANIM_DURATION_MS = 250
    val KEYBOARD_MATCH_EASING = CubicBezierEasing(0.38f, 0.70f, 0.125f, 1.0f)
}

/**
 * 跨会话记住实测系统软键盘高度（扣除底部导航栏安全区后的 dp 值），
 * 确保首次直接展开表情面板与键盘聚焦后切表情面板高度完全一致。
 */
internal object RememberedKeyboardHeight {
    var heightDp: Float = ChatBottomDockDefaults.DEFAULT_KEYBOARD_HEIGHT_DP
}

/**
 * 纯函数几何与采样算法（独立可单测，确保单一真相公式无状态漂移）。
 */
internal object ChatBottomDockMath {
    /**
     * 统一底槽唯一高度公式：
     * `dockHeightPx = max(imeBottomPx, animatedTrayPx > 0.5 ? animatedTrayPx + navBottomPx : navBottomPx)`
     */
    fun computeDockHeightPx(
        imeBottomPx: Int,
        navBottomPx: Int,
        animatedTrayPx: Float,
    ): Int {
        val safeNav = navBottomPx.coerceAtLeast(0)
        val safeIme = imeBottomPx.coerceAtLeast(0)
        val trayTotal = if (animatedTrayPx > 0.5f) {
            animatedTrayPx.roundToInt() + safeNav
        } else {
            safeNav
        }
        return maxOf(safeIme, trayTotal)
    }

    /**
     * 仅在输入框聚焦且键盘处于上升/稳态时更新实测键盘高度，
     * 绝不被收起键盘途中的半途帧（如 180dp）污染，防止切表情时面板被截短。
     */
    fun sampleKeyboardHeightDp(
        isInputFocused: Boolean,
        currentImeBottomPx: Int,
        previousImeBottomPx: Int,
        navBottomPx: Int,
        density: Float,
        currentRememberedDp: Float,
    ): Float {
        if (!isInputFocused || density <= 0f) return currentRememberedDp
        if (currentImeBottomPx < previousImeBottomPx - 1) return currentRememberedDp
        val aboveNavPx = (currentImeBottomPx - navBottomPx.coerceAtLeast(0)).coerceAtLeast(0)
        val aboveNavDp = aboveNavPx / density
        if (aboveNavDp < ChatBottomDockDefaults.MIN_VALID_KEYBOARD_SAMPLE_DP) return currentRememberedDp
        val clamped = aboveNavDp.coerceIn(
            ChatBottomDockDefaults.MIN_STICKER_TRAY_HEIGHT_DP,
            ChatBottomDockDefaults.MAX_STICKER_TRAY_HEIGHT_DP,
        )
        return if (abs(clamped - currentRememberedDp) > 2f) clamped else currentRememberedDp
    }

    /**
     * `+` 功能面板固定紧凑高度（与 iOS `ComposerOptionsTray.fixedHeight` / Flutter `_AttachmentPanel.fixedHeight` 对齐），
     * 避免二次测量引起界面上下跳动。
     */
    fun optionsTrayHeightDp(tileCount: Int): Dp =
        if (tileCount <= 4) 112.dp else 212.dp

    fun stickerTrayHeightDp(rememberedKeyboardDp: Float): Dp =
        rememberedKeyboardDp.coerceIn(
            ChatBottomDockDefaults.MIN_STICKER_TRAY_HEIGHT_DP,
            ChatBottomDockDefaults.MAX_STICKER_TRAY_HEIGHT_DP,
        ).dp
}

/**
 * 聊天底部 Dock 状态控制器：统一协调系统 IME、`+` 功能面板与表情/贴纸面板。
 */
@Stable
internal class ChatBottomDockState(
    private val scope: CoroutineScope,
    initialKeyboardHeightDp: Float = RememberedKeyboardHeight.heightDp,
) {
    var activeTray by mutableStateOf<ComposerBottomTray?>(null)
        private set

    /** 面板切键盘时在键盘背后暂留的旧面板，待键盘高度完全覆盖后再撤除（防闪烁、防先塌后弹）。 */
    var keptTray by mutableStateOf<ComposerBottomTray?>(null)
        private set

    var lastKeyboardHeightDp by mutableFloatStateOf(
        initialKeyboardHeightDp.coerceIn(
            ChatBottomDockDefaults.MIN_STICKER_TRAY_HEIGHT_DP,
            ChatBottomDockDefaults.MAX_STICKER_TRAY_HEIGHT_DP,
        ),
    )
        private set

    var isInputFocused by mutableStateOf(false)
        private set

    var lastImeBottomPx by mutableIntStateOf(0)
        private set

    var lastNavBottomPx by mutableIntStateOf(0)
        private set

    val trayHeightAnim = Animatable(0f)

    private var focusGraceJob: Job? = null
    private var animationJob: Job? = null

    val displayedTray: ComposerBottomTray?
        get() = activeTray ?: keptTray

    val isKeyboardVisible: Boolean
        get() = lastImeBottomPx > lastNavBottomPx + 2

    fun currentImeAboveNavDp(density: Float): Float {
        if (density <= 0f) return 0f
        return ((lastImeBottomPx - lastNavBottomPx).coerceAtLeast(0)) / density
    }

    fun targetHeightDp(tray: ComposerBottomTray?, optionsHeightDp: Dp): Float = when (tray) {
        ComposerBottomTray.OPTIONS -> optionsHeightDp.value
        ComposerBottomTray.STICKERS -> ChatBottomDockMath.stickerTrayHeightDp(lastKeyboardHeightDp).value
        null -> 0f
    }

    /**
     * 每当 IME/Nav inset 变化时调用：执行聚焦上升沿键盘采样，并在面板切键盘后键盘覆盖底槽时回收 `keptTray`。
     */
    fun onInsetsObserved(imeBottomPx: Int, navBottomPx: Int, density: Float) {
        val previousIme = lastImeBottomPx
        lastNavBottomPx = navBottomPx.coerceAtLeast(0)
        lastImeBottomPx = imeBottomPx.coerceAtLeast(0)

        val sampled = ChatBottomDockMath.sampleKeyboardHeightDp(
            isInputFocused = isInputFocused,
            currentImeBottomPx = lastImeBottomPx,
            previousImeBottomPx = previousIme,
            navBottomPx = lastNavBottomPx,
            density = density,
            currentRememberedDp = lastKeyboardHeightDp,
        )
        if (abs(sampled - lastKeyboardHeightDp) > 0.5f) {
            lastKeyboardHeightDp = sampled
            RememberedKeyboardHeight.heightDp = sampled
        }

        // 面板 -> 键盘：一旦系统键盘高度覆盖了托底面板高度，立即安全撤除 keptTray
        if (activeTray == null && keptTray != null && isKeyboardVisible && density > 0f) {
            val keptTotalPx = ChatBottomDockMath.computeDockHeightPx(
                imeBottomPx = 0,
                navBottomPx = lastNavBottomPx,
                animatedTrayPx = trayHeightAnim.value * density,
            )
            if (lastImeBottomPx >= keptTotalPx - 2) {
                cancelFocusGrace()
                keptTray = null
                snapTrayDp(0f)
            }
        }
    }

    /**
     * 输入框焦点变化回调：从面板点击输入框获焦时，保留 `keptTray` 托底 `320ms` 等待键盘升起，
     * 防止在键盘首帧到来前底槽塌缩再弹起。
     */
    fun onInputFocusChanged(focused: Boolean) {
        if (isInputFocused == focused) return
        isInputFocused = focused
        if (focused && activeTray != null) {
            keptTray = activeTray
            activeTray = null
            cancelFocusGrace()
            focusGraceJob = scope.launch {
                delay(ChatBottomDockDefaults.FOCUS_GRACE_MILLIS)
                if (activeTray == null && keptTray != null && !isKeyboardVisible) {
                    animateTrayTo(0f)
                }
            }
        }
    }

    /**
     * 切换 `+` 或表情面板；当键盘已展开时先锁定/准备目标面板并等待一帧渲染就绪后再收键盘，
     * 避免出现空白帧、瞬移或先砸到 0 再弹起。
     */
    fun toggleTray(
        tray: ComposerBottomTray,
        optionsHeightDp: Dp,
        density: Float,
        onHideKeyboard: () -> Unit,
        onRequestKeyboard: () -> Unit,
    ) {
        cancelFocusGrace()
        // 表情面板激活时再次点击按钮（此时显示键盘图标），直接切回软键盘，零塌缩回弹
        if (tray == ComposerBottomTray.STICKERS && activeTray == ComposerBottomTray.STICKERS) {
            keptTray = ComposerBottomTray.STICKERS
            activeTray = null
            onRequestKeyboard()
            focusGraceJob = scope.launch {
                delay(ChatBottomDockDefaults.FOCUS_GRACE_MILLIS)
                if (activeTray == null && keptTray != null && !isKeyboardVisible) {
                    animateTrayTo(0f)
                }
            }
            return
        }

        val nextTray = if (activeTray == tray) null else tray
        if (nextTray != null && isKeyboardVisible) {
            val fromDp = currentImeAboveNavDp(density)
            val targetDp = targetHeightDp(nextTray, optionsHeightDp)
            keptTray = null
            activeTray = nextTray
            animationJob?.cancel()
            animationJob = scope.launch {
                // 先同步锁定起点高度，确保本帧面板已在键盘后完成组合与测量
                trayHeightAnim.snapTo(fromDp)
                withFrameNanos { }
                onHideKeyboard()
                if (abs(fromDp - targetDp) > 1f) {
                    trayHeightAnim.animateTo(
                        targetValue = targetDp,
                        animationSpec = tween(
                            durationMillis = ChatBottomDockDefaults.TRAY_ANIM_DURATION_MS,
                            easing = ChatBottomDockDefaults.KEYBOARD_MATCH_EASING,
                        ),
                    )
                } else {
                    trayHeightAnim.snapTo(targetDp)
                }
            }
            return
        }

        if (nextTray == null) {
            dismissTray()
        } else {
            keptTray = null
            activeTray = nextTray
            animateTrayTo(targetHeightDp(nextTray, optionsHeightDp))
        }
    }

    fun dismissTray() {
        cancelFocusGrace()
        if (activeTray == null && keptTray == null && trayHeightAnim.value <= 0.5f) return
        if (activeTray != null) {
            keptTray = activeTray
            activeTray = null
        }
        animateTrayTo(0f)
    }

    fun dismissAll(onHideKeyboard: () -> Unit) {
        dismissTray()
        if (isInputFocused || isKeyboardVisible) {
            onHideKeyboard()
        }
    }

    fun resetImmediate() {
        cancelFocusGrace()
        animationJob?.cancel()
        activeTray = null
        keptTray = null
        snapTrayDp(0f)
    }

    private fun snapTrayDp(targetDp: Float) {
        animationJob?.cancel()
        animationJob = scope.launch {
            trayHeightAnim.snapTo(targetDp)
        }
    }

    private fun animateTrayTo(targetDp: Float) {
        animationJob?.cancel()
        animationJob = scope.launch {
            trayHeightAnim.animateTo(
                targetValue = targetDp,
                animationSpec = tween(
                    durationMillis = ChatBottomDockDefaults.TRAY_ANIM_DURATION_MS,
                    easing = FastOutSlowInEasing,
                ),
            )
            if (targetDp <= 0.5f && activeTray == null) {
                keptTray = null
            }
        }
    }

    private fun cancelFocusGrace() {
        focusGraceJob?.cancel()
        focusGraceJob = null
    }
}

@Composable
internal fun rememberChatBottomDockState(roomKey: Any): ChatBottomDockState {
    val scope = rememberCoroutineScope()
    val state = remember(roomKey, scope) { ChatBottomDockState(scope) }
    DisposableEffect(state) {
        onDispose { state.resetImmediate() }
    }
    return state
}

/**
 * 统一底部 Dock 容器：
 * - 在 `Modifier.layout` 阶段直接读取实时 `WindowInsets.ime`、`WindowInsets.navigationBars` 与 `Animatable`，
 *   键盘滑行期间零重组消息列表与气泡。
 * - 自动接管系统返回手势（`BackHandler` 优先收起底槽）。
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun UnifiedChatBottomDock(
    dockState: ChatBottomDockState,
    optionsHeightDp: Dp,
    enabled: Boolean,
    optionsContent: @Composable () -> Unit,
    stickersContent: @Composable (bottomSafePadding: Dp) -> Unit,
) {
    val palette = currentImPalette()
    val density = LocalDensity.current
    val imeInsets = WindowInsets.ime
    val navInsets = WindowInsets.navigationBars

    // 同步观测 inset（供聚焦采样与 keptTray 回收使用，不在主列表层触发重组）
    LaunchedEffect(dockState, density) {
        snapshotFlow {
            imeInsets.getBottom(density) to navInsets.getBottom(density)
        }.collect { (imeBottom, navBottom) ->
            dockState.onInsetsObserved(imeBottom, navBottom, density.density)
        }
    }

    LaunchedEffect(enabled) {
        if (!enabled) {
            dockState.resetImmediate()
        }
    }

    BackHandler(enabled = dockState.activeTray != null) {
        dockState.dismissTray()
    }

    val displayedTray = if (enabled) dockState.displayedTray else null
    val navBottomDp = with(density) { dockState.lastNavBottomPx.toDp() }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .testTag("chat-unified-bottom-dock")
            .clipToBounds()
            .background(palette.canvas)
            .layout { measurable, constraints ->
                val imeBottomPx = imeInsets.getBottom(this)
                val navBottomPx = navInsets.getBottom(this)
                val trayPx = if (enabled) dockState.trayHeightAnim.value * this.density else 0f
                val dockHeightPx = ChatBottomDockMath.computeDockHeightPx(
                    imeBottomPx = imeBottomPx,
                    navBottomPx = navBottomPx,
                    animatedTrayPx = trayPx,
                ).coerceIn(constraints.minHeight, constraints.maxHeight)
                val childConstraints = constraints.copy(
                    minHeight = dockHeightPx,
                    maxHeight = dockHeightPx,
                )
                val placeable = measurable.measure(childConstraints)
                layout(placeable.width, dockHeightPx) {
                    placeable.placeRelative(0, 0)
                }
            },
        contentAlignment = Alignment.TopCenter,
    ) {
        if (displayedTray != null) {
            Column(Modifier.fillMaxSize()) {
                HorizontalDivider(thickness = 0.5.dp, color = palette.hairline)
                AnimatedContent(
                    targetState = displayedTray,
                    transitionSpec = {
                        fadeIn(tween(140)) togetherWith fadeOut(tween(110))
                    },
                    contentAlignment = Alignment.TopCenter,
                    label = "chat-bottom-tray-switch",
                    modifier = Modifier.fillMaxSize(),
                ) { tray ->
                    when (tray) {
                        ComposerBottomTray.OPTIONS -> Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(optionsHeightDp)
                                .testTag("tray-options"),
                            contentAlignment = Alignment.TopCenter,
                        ) {
                            optionsContent()
                        }

                        ComposerBottomTray.STICKERS -> Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .testTag("tray-stickers"),
                            contentAlignment = Alignment.TopCenter,
                        ) {
                            stickersContent(navBottomDp)
                        }
                    }
                }
            }
        }
    }
}

internal val ComposerControlHeight = 46.dp

/**
 * 左侧 `+` 圆形切换按钮（展开时平滑旋转 45° 为 `×`，传输进行中显示进度环与取消按钮）。
 */
@Composable
internal fun ComposerPlusToggleButton(
    expanded: Boolean,
    enabled: Boolean,
    transferring: Boolean,
    progress: Float,
    onCancelTransfer: () -> Unit,
    onToggle: () -> Unit,
) {
    val palette = currentImPalette()
    val rotation by animateFloatAsState(
        targetValue = if (expanded) 45f else 0f,
        animationSpec = tween(220, easing = FastOutSlowInEasing),
        label = "composer-plus-rotation",
    )
    Surface(
        onClick = { if (transferring) onCancelTransfer() else onToggle() },
        enabled = transferring || enabled,
        shape = CircleShape,
        color = palette.fieldSurface,
        border = BorderStroke(0.75.dp, palette.hairline),
        modifier = Modifier
            .size(ComposerControlHeight)
            .testTag("composer-options-toggle")
            .semantics {
                contentDescription = when {
                    transferring -> "取消传输"
                    expanded -> "收起功能面板"
                    else -> "更多功能"
                }
            },
    ) {
        Box(contentAlignment = Alignment.Center) {
            if (transferring) {
                if (progress > 0f) {
                    CircularProgressIndicator(
                        progress = { progress },
                        modifier = Modifier.size(30.dp),
                        strokeWidth = 2.dp,
                    )
                } else {
                    CircularProgressIndicator(
                        modifier = Modifier.size(30.dp),
                        strokeWidth = 2.dp,
                    )
                }
                Icon(
                    imageVector = Icons.Default.Close,
                    contentDescription = null,
                    tint = palette.ink,
                    modifier = Modifier.size(16.dp),
                )
            } else {
                Icon(
                    imageVector = Icons.Default.Add,
                    contentDescription = null,
                    tint = if (enabled) palette.ink else palette.muted.copy(alpha = 0.45f),
                    modifier = Modifier
                        .size(22.dp)
                        .rotate(rotation),
                )
            }
        }
    }
}

internal data class ComposerOptionTileSpec(
    val id: String,
    val label: String,
    val contentDescription: String,
    val icon: ImageVector? = null,
    val badgeText: String? = null,
    val enabled: Boolean = true,
    val accentTint: Color,
    val onClick: () -> Unit,
)

/**
 * 与 iOS `ComposerOptionsTray` / Flutter `_AttachmentPanel` 对齐的固定紧凑 4 列网格功能面板。
 */
@Composable
internal fun ComposerOptionsTrayGrid(
    tiles: List<ComposerOptionTileSpec>,
    modifier: Modifier = Modifier,
) {
    val palette = currentImPalette()
    val rows = remember(tiles) { tiles.chunked(4) }
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        rows.forEach { rowTiles ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                rowTiles.forEach { tile ->
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(14.dp))
                            .clickable(enabled = tile.enabled, onClick = tile.onClick)
                            .padding(vertical = 4.dp)
                            .testTag(tile.id)
                            .semantics { contentDescription = tile.contentDescription },
                    ) {
                        Surface(
                            shape = RoundedCornerShape(16.dp),
                            color = palette.elevatedSurface,
                            border = BorderStroke(0.5.dp, palette.hairline),
                            modifier = Modifier.size(54.dp),
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                val icon = tile.icon
                                if (icon != null) {
                                    Icon(
                                        imageVector = icon,
                                        contentDescription = null,
                                        tint = if (tile.enabled) tile.accentTint else palette.muted.copy(alpha = 0.45f),
                                        modifier = Modifier.size(24.dp),
                                    )
                                } else if (tile.badgeText != null) {
                                    Text(
                                        text = tile.badgeText,
                                        style = MaterialTheme.typography.titleLarge,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (tile.enabled) tile.accentTint else palette.muted.copy(alpha = 0.45f),
                                    )
                                }
                            }
                        }
                        Spacer(Modifier.height(6.dp))
                        Text(
                            text = tile.label,
                            style = MaterialTheme.typography.labelSmall,
                            color = if (tile.enabled) palette.ink else palette.muted.copy(alpha = 0.55f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                repeat(4 - rowTiles.size) {
                    Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

/**
 * 供 `ChatRoom` 快速构建 `+` 面板功能项列表（固定紧凑高度，避免二次测量）。
 */
internal fun buildComposerOptionTiles(
    palette: ImPalette,
    canAttach: Boolean,
    canRecord: Boolean,
    groupChat: Boolean,
    canCompose: Boolean,
    canStartCall: Boolean,
    hasFormat: Boolean,
    onPickPhotos: () -> Unit,
    onAttach: () -> Unit,
    onVoice: () -> Unit,
    onMentions: () -> Unit,
    onFormat: () -> Unit,
    onAudioCall: () -> Unit,
    onVideoCall: () -> Unit,
): List<ComposerOptionTileSpec> = buildList {
    add(
        ComposerOptionTileSpec(
            id = "option-photos",
            label = "相册",
            contentDescription = "选择多张照片",
            icon = Icons.Default.PhotoLibrary,
            enabled = canAttach,
            accentTint = palette.ink,
            onClick = onPickPhotos,
        ),
    )
    add(
        ComposerOptionTileSpec(
            id = "option-attach",
            label = "文件",
            contentDescription = "发送附件",
            icon = Icons.Default.AttachFile,
            enabled = canAttach,
            accentTint = palette.ink,
            onClick = onAttach,
        ),
    )
    add(
        ComposerOptionTileSpec(
            id = "option-voice",
            label = "语音",
            contentDescription = "录制语音",
            icon = Icons.Default.Mic,
            enabled = canRecord,
            accentTint = palette.ink,
            onClick = onVoice,
        ),
    )
    if (groupChat) {
        add(
            ComposerOptionTileSpec(
                id = "toggle-mentions",
                label = "提及",
                contentDescription = "提及成员",
                badgeText = "@",
                enabled = canCompose,
                accentTint = palette.ink,
                onClick = onMentions,
            ),
        )
    }
    if (hasFormat) {
        add(
            ComposerOptionTileSpec(
                id = "option-format",
                label = "文字样式",
                contentDescription = "文字格式",
                icon = Icons.Default.FormatSize,
                enabled = canCompose,
                accentTint = palette.ink,
                onClick = onFormat,
            ),
        )
    }
    if (canStartCall) {
        add(
            ComposerOptionTileSpec(
                id = "option-audio-call",
                label = "语音通话",
                contentDescription = "发起语音通话",
                icon = Icons.Default.Call,
                enabled = true,
                accentTint = palette.acceptGreen,
                onClick = onAudioCall,
            ),
        )
        add(
            ComposerOptionTileSpec(
                id = "option-video-call",
                label = "视频通话",
                contentDescription = "发起视频通话",
                icon = Icons.Default.Videocam,
                enabled = true,
                accentTint = palette.unreadBadge,
                onClick = onVideoCall,
            ),
        )
    }
}
