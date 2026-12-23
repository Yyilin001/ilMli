package com.composeim

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Unified minimalist neutral design tokens aligned with iOS `VisualStyle.swift`
 * and `MinimalAuthPalette` in `SignInView.swift`.
 */
@Immutable
internal data class ImPalette(
    val dark: Boolean,
    val canvas: Color,
    val groupedCanvas: Color,
    val elevatedSurface: Color,
    val cardSurface: Color,
    val fieldSurface: Color,
    val fieldFocusedSurface: Color,
    val segmentActiveSurface: Color,
    val ink: Color,
    val muted: Color,
    val hairline: Color,
    val primaryButtonBg: Color,
    val primaryButtonFg: Color,
    val outgoingBubble: Color,
    val incomingBubble: Color,
    val unreadBadge: Color,
    val dangerTint: Color,
    val dangerSurface: Color,
    val acceptGreen: Color = Color(0xFF34C759),
    val hangupRed: Color = Color(0xFFFF3B30),
    val accentBlue: Color = Color(0xFF007AFF),
    val accentOrange: Color = Color(0xFFFF9500),
    val accentAmber: Color = Color(0xFFF59E0B),
    val accentTeal: Color = Color(0xFF30B0C7),
    val accentPink: Color = Color(0xFFEC4899),
    val accentSlate: Color = Color(0xFF64748B),
)

internal val LightImPalette = ImPalette(
    dark = false,
    canvas = Color(0xFFFFFFFF),
    groupedCanvas = Color(0xFFF2F2F7),
    elevatedSurface = Color(0xFFFEFEFE),
    cardSurface = Color(0xFFFFFFFF),
    fieldSurface = Color(0xFFF6F6F6),
    fieldFocusedSurface = Color(0xFFFFFFFF),
    segmentActiveSurface = Color(0xFFFFFFFF),
    ink = Color(0xFF141414),
    muted = Color(0xFF757575),
    hairline = Color(0x14000000),
    primaryButtonBg = Color(0xFF171717),
    primaryButtonFg = Color(0xFFFFFFFF),
    outgoingBubble = Color(0xFF3D3D3D),
    incomingBubble = Color(0xFFF2F2F7),
    unreadBadge = Color(0xFFC9212E),
    dangerTint = Color(0xFFC22429),
    dangerSurface = Color(0x12FF3B30),
)

internal val DarkImPalette = ImPalette(
    dark = true,
    canvas = Color(0xFF0D0D0D),
    groupedCanvas = Color(0xFF000000),
    elevatedSurface = Color(0xFF171717),
    cardSurface = Color(0xFF1C1C1E),
    fieldSurface = Color(0xFF1C1C1E),
    fieldFocusedSurface = Color(0xFF212124),
    segmentActiveSurface = Color(0xFF333336),
    ink = Color(0xFFF5F5F5),
    muted = Color(0xFF8F8F94),
    hairline = Color(0x1AFFFFFF),
    primaryButtonBg = Color(0xFFF5F5F5),
    primaryButtonFg = Color(0xFF121212),
    outgoingBubble = Color(0xFF3D3D3D),
    incomingBubble = Color(0xFF1C1C1E),
    unreadBadge = Color(0xFFE03A46),
    dangerTint = Color(0xFFFF8F8A),
    dangerSurface = Color(0x24FF3B30),
)

internal val LocalImPalette = staticCompositionLocalOf { LightImPalette }

internal enum class ImAppearanceMode(val label: String) {
    SYSTEM("跟随系统"),
    LIGHT("浅色"),
    DARK("深色"),
}

internal class ImAppearanceState(
    initial: ImAppearanceMode,
    private val persist: (ImAppearanceMode) -> Unit,
) {
    var mode by androidx.compose.runtime.mutableStateOf(initial)
        private set

    fun select(next: ImAppearanceMode) {
        if (mode == next) return
        mode = next
        persist(next)
    }
}

internal val LocalImAppearance = staticCompositionLocalOf<ImAppearanceState?> { null }

@Composable
internal fun rememberImAppearanceState(): ImAppearanceState {
    val context = androidx.compose.ui.platform.LocalContext.current.applicationContext
    return androidx.compose.runtime.remember(context) {
        val prefs = context.getSharedPreferences("im_appearance", android.content.Context.MODE_PRIVATE)
        val saved = prefs.getString("mode", null)?.let { raw ->
            ImAppearanceMode.entries.firstOrNull { it.name == raw }
        } ?: ImAppearanceMode.SYSTEM
        ImAppearanceState(saved) { next ->
            prefs.edit().putString("mode", next.name).apply()
        }
    }
}

/**
 * Resolves the active monochrome palette from the current `MaterialTheme.colorScheme`
 * so both `NativeTheme` and standalone `MaterialTheme(darkColorScheme())` tests stay consistent.
 */
@Composable
internal fun currentImPalette(): ImPalette {
    val isDark = MaterialTheme.colorScheme.surface.luminance() < 0.5f
    val local = LocalImPalette.current
    return if (local.dark == isDark) local else if (isDark) DarkImPalette else LightImPalette
}

internal fun nativeLightColorScheme(): ColorScheme = lightColorScheme(
    primary = LightImPalette.primaryButtonBg,
    onPrimary = LightImPalette.primaryButtonFg,
    primaryContainer = Color(0xFFEAECEF),
    onPrimaryContainer = LightImPalette.ink,
    secondary = Color(0xFF4A4D52),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFF0F1F4),
    onSecondaryContainer = LightImPalette.ink,
    background = LightImPalette.canvas,
    onBackground = LightImPalette.ink,
    surface = LightImPalette.canvas,
    onSurface = LightImPalette.ink,
    surfaceVariant = LightImPalette.fieldSurface,
    onSurfaceVariant = LightImPalette.muted,
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFFAFAFC),
    surfaceContainer = LightImPalette.groupedCanvas,
    surfaceContainerHigh = Color(0xFFEBEBF0),
    surfaceContainerHighest = Color(0xFFE3E3E8),
    outline = Color(0x33000000),
    outlineVariant = LightImPalette.hairline,
    error = Color(0xFFD92D20),
    onError = Color.White,
    errorContainer = Color(0xFFFEE4E2),
    onErrorContainer = LightImPalette.dangerTint,
)

internal fun nativeDarkColorScheme(): ColorScheme = darkColorScheme(
    primary = DarkImPalette.primaryButtonBg,
    onPrimary = DarkImPalette.primaryButtonFg,
    primaryContainer = Color(0xFF2C2C2E),
    onPrimaryContainer = DarkImPalette.ink,
    secondary = Color(0xFFB5B7BC),
    onSecondary = Color(0xFF121212),
    secondaryContainer = Color(0xFF262629),
    onSecondaryContainer = DarkImPalette.ink,
    background = DarkImPalette.canvas,
    onBackground = DarkImPalette.ink,
    surface = DarkImPalette.canvas,
    onSurface = DarkImPalette.ink,
    surfaceVariant = DarkImPalette.fieldSurface,
    onSurfaceVariant = DarkImPalette.muted,
    surfaceContainerLowest = Color(0xFF000000),
    surfaceContainerLow = Color(0xFF141416),
    surfaceContainer = DarkImPalette.cardSurface,
    surfaceContainerHigh = Color(0xFF242426),
    surfaceContainerHighest = Color(0xFF2E2E32),
    outline = Color(0x40FFFFFF),
    outlineVariant = DarkImPalette.hairline,
    error = Color(0xFFFF6961),
    onError = Color(0xFF1A0505),
    errorContainer = Color(0xFF3A1616),
    onErrorContainer = DarkImPalette.dangerTint,
)

/** Crimson capsule unread badge matching iOS `UnreadBadge`. */
@Composable
internal fun ImUnreadBadge(
    count: Int,
    modifier: Modifier = Modifier,
    muted: Boolean = false,
) {
    if (count <= 0) return
    val palette = currentImPalette()
    val text = if (count > 99) "99+" else count.toString()
    Box(
        modifier = modifier
            .heightIn(min = 20.dp)
            .widthIn(min = 20.dp)
            .clip(CircleShape)
            .background(if (muted) palette.muted.copy(alpha = 0.45f) else palette.unreadBadge)
            .padding(horizontal = 6.dp, vertical = 2.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            color = Color.White,
            fontSize = 11.sp,
            lineHeight = 14.sp,
            fontWeight = FontWeight.SemiBold,
            style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = "tnum"),
            maxLines = 1,
        )
    }
}

/** 30dp tinted rounded icon tile matching iOS `SettingsLabel`. */
@Composable
internal fun ImSettingsIconBadge(
    icon: ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    size: Dp = 30.dp,
) {
    Box(
        modifier = modifier
            .size(size)
            .clip(RoundedCornerShape(9.dp))
            .background(tint),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(size * 0.60f),
        )
    }
}

/** Inset grouped section card matching iOS `systemGroupedBackground` card hierarchy. */
@Composable
internal fun ImGroupedCard(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    val palette = currentImPalette()
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(18.dp),
        color = palette.cardSurface,
        border = BorderStroke(0.75.dp, palette.hairline),
    ) {
        Column(content = content)
    }
}

@Composable
internal fun ImSectionHeader(title: String, modifier: Modifier = Modifier) {
    val palette = currentImPalette()
    Text(
        text = title,
        color = palette.muted,
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.Medium,
        modifier = modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 6.dp),
    )
}

@Composable
internal fun ImSectionFooter(text: String, modifier: Modifier = Modifier) {
    val palette = currentImPalette()
    Text(
        text = text,
        color = palette.muted,
        style = MaterialTheme.typography.bodySmall,
        modifier = modifier.padding(horizontal = 20.dp, vertical = 6.dp),
    )
}

@Composable
internal fun ImChevron(modifier: Modifier = Modifier) {
    val palette = currentImPalette()
    Icon(
        imageVector = Icons.Default.ChevronRight,
        contentDescription = null,
        tint = palette.muted.copy(alpha = 0.60f),
        modifier = modifier.size(18.dp),
    )
}

@Composable
internal fun ImEmptyState(
    icon: ImageVector,
    title: String,
    subtitle: String? = null,
    modifier: Modifier = Modifier,
) {
    val palette = currentImPalette()
    Column(
        modifier = modifier.fillMaxWidth().padding(horizontal = 32.dp, vertical = 56.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(
            modifier = Modifier
                .size(72.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(palette.fieldSurface)
                .border(0.75.dp, palette.hairline, RoundedCornerShape(22.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = palette.muted,
                modifier = Modifier.size(32.dp),
            )
        }
        Spacer(Modifier.height(4.dp))
        Text(
            text = title,
            color = palette.ink,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
        )
        if (!subtitle.isNullOrBlank()) {
            Text(
                text = subtitle,
                color = palette.muted,
                style = MaterialTheme.typography.bodySmall,
                textAlign = TextAlign.Center,
            )
        }
    }
}

