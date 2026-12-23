package com.composeim

import androidx.compose.animation.AnimatedContentTransitionScope
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.navigation3.scene.Scene
import androidx.navigation3.ui.NavDisplay
import kotlin.math.roundToInt

/**
 * 统一的页面转场风格声明：
 * - [IOS_SLIDE]：默认全局入栈/出栈与侧滑返回（iOS 风格右进左出 + 28% 底层视差 + 轻微暗化）；
 * - [SEARCH_FADE]：搜索页专用轻量淡入淡出 + 4% 纵向微位移，并保留预测性返回双页预览；
 * - [MODAL_VERTICAL]：全屏模态页专用自底向上滑入 / 向下收起；
 * - [NONE]：无动画直切。
 */
internal enum class ImNavTransitionStyle {
    IOS_SLIDE,
    SEARCH_FADE,
    MODAL_VERTICAL,
    NONE,
}

/**
 * 统一的 Android Compose Navigation 3 转场与侧滑返回配置：
 * - Push / Pop 统一采用 iOS `UINavigationController` 曲线与 28% 底层视差；
 * - Android 14+ 边缘侧滑返回通过 `predictivePopTransitionSpec` 使用线性插值 1:1 跟手，
 *   且 `targetContentZIndex = -1f` 确保被关闭页始终浮在底页之上，与 iOS 侧滑层次完全一致；
 * - 特殊页面通过 `NavEntry(route, metadata = ImNavTransitions.metadataFor(style))` 单独覆盖。
 */
internal object ImNavTransitions {
    /** 贴近 iOS UINavigationController 的无回弹快出慢停曲线。 */
    val IosEasing = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)
    const val IOS_DURATION_MS = 350
    const val SEARCH_DURATION_MS = 200
    const val MODAL_DURATION_MS = 320
    const val UNDERLAY_PARALLAX_FRACTION = 0.28f
    const val UNDERLAY_DIM_ALPHA = 0.88f

    fun <T : Any> iosPush(): AnimatedContentTransitionScope<Scene<T>>.() -> ContentTransform = {
        ContentTransform(
            targetContentEnter = slideInHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                initialOffsetX = { fullWidth -> fullWidth },
            ),
            initialContentExit = slideOutHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                targetOffsetX = { fullWidth -> -(fullWidth * UNDERLAY_PARALLAX_FRACTION).roundToInt() },
            ) + fadeOut(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                targetAlpha = UNDERLAY_DIM_ALPHA,
            ),
            targetContentZIndex = 1f,
        )
    }

    fun <T : Any> iosPop(): AnimatedContentTransitionScope<Scene<T>>.() -> ContentTransform = {
        ContentTransform(
            targetContentEnter = slideInHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                initialOffsetX = { fullWidth -> -(fullWidth * UNDERLAY_PARALLAX_FRACTION).roundToInt() },
            ) + fadeIn(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                initialAlpha = UNDERLAY_DIM_ALPHA,
            ),
            initialContentExit = slideOutHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = IosEasing),
                targetOffsetX = { fullWidth -> fullWidth },
            ),
            // 关键：出栈时让即将退出的顶页保持在底页之上滑出屏幕，还原 iOS 侧滑层次。
            targetContentZIndex = -1f,
        )
    }

    fun <T : Any> iosPredictivePop(): AnimatedContentTransitionScope<Scene<T>>.(Int) -> ContentTransform = { _ ->
        ContentTransform(
            targetContentEnter = slideInHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = LinearEasing),
                initialOffsetX = { fullWidth -> -(fullWidth * UNDERLAY_PARALLAX_FRACTION).roundToInt() },
            ) + fadeIn(
                animationSpec = tween(IOS_DURATION_MS, easing = LinearEasing),
                initialAlpha = UNDERLAY_DIM_ALPHA,
            ),
            initialContentExit = slideOutHorizontally(
                animationSpec = tween(IOS_DURATION_MS, easing = LinearEasing),
                targetOffsetX = { fullWidth -> fullWidth },
            ),
            targetContentZIndex = -1f,
        )
    }

    /**
     * 为特殊路由生成 Navigation 3 `NavEntry.metadata` 覆写映射；
     * 默认 [ImNavTransitionStyle.IOS_SLIDE] 返回空 Map，直接继承 `NavDisplay` 全局 iOS 侧滑规范。
     */
    fun metadataFor(style: ImNavTransitionStyle): Map<String, Any> = when (style) {
        ImNavTransitionStyle.IOS_SLIDE -> emptyMap()

        ImNavTransitionStyle.SEARCH_FADE -> buildMap {
            putAll(
                NavDisplay.transitionSpec {
                    ContentTransform(
                        targetContentEnter = fadeIn(tween(SEARCH_DURATION_MS, easing = IosEasing)) +
                            slideInVertically(tween(SEARCH_DURATION_MS, easing = IosEasing)) { (it * 0.04f).roundToInt() },
                        initialContentExit = fadeOut(tween(SEARCH_DURATION_MS, easing = IosEasing), targetAlpha = 0.94f),
                        targetContentZIndex = 1f,
                    )
                },
            )
            putAll(
                NavDisplay.popTransitionSpec {
                    ContentTransform(
                        targetContentEnter = fadeIn(tween(SEARCH_DURATION_MS, easing = IosEasing), initialAlpha = 0.94f),
                        initialContentExit = fadeOut(tween(SEARCH_DURATION_MS, easing = IosEasing)) +
                            slideOutVertically(tween(SEARCH_DURATION_MS, easing = IosEasing)) { (it * 0.04f).roundToInt() },
                        targetContentZIndex = -1f,
                    )
                },
            )
            putAll(
                NavDisplay.predictivePopTransitionSpec { _ ->
                    ContentTransform(
                        targetContentEnter = fadeIn(tween(SEARCH_DURATION_MS, easing = LinearEasing), initialAlpha = 0.92f),
                        initialContentExit = fadeOut(tween(SEARCH_DURATION_MS, easing = LinearEasing), targetAlpha = 0.2f) +
                            slideOutVertically(tween(SEARCH_DURATION_MS, easing = LinearEasing)) { (it * 0.08f).roundToInt() },
                        targetContentZIndex = -1f,
                    )
                },
            )
        }

        ImNavTransitionStyle.MODAL_VERTICAL -> buildMap {
            putAll(
                NavDisplay.transitionSpec {
                    ContentTransform(
                        targetContentEnter = slideInVertically(
                            animationSpec = tween(MODAL_DURATION_MS, easing = IosEasing),
                            initialOffsetY = { fullHeight -> fullHeight },
                        ),
                        initialContentExit = fadeOut(
                            animationSpec = tween(MODAL_DURATION_MS, easing = IosEasing),
                            targetAlpha = 0.92f,
                        ),
                        targetContentZIndex = 1f,
                    )
                },
            )
            putAll(
                NavDisplay.popTransitionSpec {
                    ContentTransform(
                        targetContentEnter = fadeIn(
                            animationSpec = tween(MODAL_DURATION_MS, easing = IosEasing),
                            initialAlpha = 0.92f,
                        ),
                        initialContentExit = slideOutVertically(
                            animationSpec = tween(MODAL_DURATION_MS, easing = IosEasing),
                            targetOffsetY = { fullHeight -> fullHeight },
                        ),
                        targetContentZIndex = -1f,
                    )
                },
            )
            putAll(
                NavDisplay.predictivePopTransitionSpec { _ ->
                    ContentTransform(
                        targetContentEnter = fadeIn(
                            animationSpec = tween(MODAL_DURATION_MS, easing = LinearEasing),
                            initialAlpha = 0.92f,
                        ),
                        initialContentExit = slideOutVertically(
                            animationSpec = tween(MODAL_DURATION_MS, easing = LinearEasing),
                            targetOffsetY = { fullHeight -> fullHeight },
                        ),
                        targetContentZIndex = -1f,
                    )
                },
            )
        }

        ImNavTransitionStyle.NONE -> buildMap {
            putAll(NavDisplay.transitionSpec { fadeIn(tween(0)) togetherWith fadeOut(tween(0)) })
            putAll(NavDisplay.popTransitionSpec { fadeIn(tween(0)) togetherWith fadeOut(tween(0)) })
            putAll(NavDisplay.predictivePopTransitionSpec { _ -> fadeIn(tween(0)) togetherWith fadeOut(tween(0)) })
        }
    }
}
