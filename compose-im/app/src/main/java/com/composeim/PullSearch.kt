package com.composeim

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.pullToRefresh
import androidx.compose.material3.pulltorefresh.rememberPullToRefreshState
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/** Trigger only for a new pull at the top. Scrolling back from older rows must not enter search. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PullSearch(scroll: LazyListState, open: () -> Unit, content: @Composable () -> Unit) {
    val state = rememberPullToRefreshState()
    val palette = currentImPalette()
    var beganAtTop by remember(scroll) { mutableStateOf(false) }
    val ready = beganAtTop && state.distanceFraction >= 0.95f
    Box(Modifier.fillMaxSize().pointerInput(scroll) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false)
            beganAtTop = !scroll.canScrollBackward && !scroll.isScrollInProgress
        }
    }.pullToRefresh(isRefreshing = false, state = state, onRefresh = {
        if (beganAtTop && !scroll.canScrollBackward) open()
    })) {
        content()
        Surface(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .graphicsLayer {
                    val amount = if (beganAtTop) state.distanceFraction.coerceIn(0f, 1f) else 0f
                    translationY = size.height * (1.5f * amount - 1f)
                    alpha = amount
                },
            shape = CircleShape,
            color = palette.cardSurface,
            border = BorderStroke(0.75.dp, palette.hairline),
            shadowElevation = if (palette.dark) 0.dp else 4.dp,
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(
                    imageVector = Icons.Default.Search,
                    contentDescription = null,
                    tint = if (ready) palette.ink else palette.muted,
                    modifier = Modifier.size(16.dp),
                )
                Text(
                    text = if (ready) "松开搜索" else "下拉搜索",
                    color = if (ready) palette.ink else palette.muted,
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = if (ready) FontWeight.SemiBold else FontWeight.Medium,
                )
            }
        }
    }
}
