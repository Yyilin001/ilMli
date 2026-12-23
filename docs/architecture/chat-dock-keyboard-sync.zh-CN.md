# iOS、Flutter 与 Android Compose 聊天底槽、键盘联动与消息列表避让架构方案

本文档沉淀 IM 三端客户端（iOS 原生、Flutter 跨端与 Android Jetpack Compose 原生）在聊天页中处理**消息列表、悬浮输入栏、自定义底部面板（表情 / `+` 功能面板）、系统软键盘与物理底部安全区**联动时的完整架构设计与已踩坑根因对策，作为后续维护、重构与跨端对齐的权威参考。

---

## 1. 设计目标与共同不变量

无论底层框架是 UIKit + SwiftUI（iOS）还是 Flutter RenderObject（Flutter），聊天页在任意状态切换下都必须满足以下六条可观察不变量：

1. **零压底遮挡（Initial Alignment）**：首次进入会话、异步加载大图/长消息、或在底部切换预览条/回复条后，最后一条消息的底边严格位于输入栏顶边之上（误差 $\le 1\text{pt/px}$），绝不出现部分消息被压在输入栏下方。
2. **单一物理安全区基线（Stable Safe Area）**：物理底部安全区（如 Face ID iPhone 恒定 `34pt`）不能随键盘弹起、TabBar 隐藏或容器瞬态重排而塌缩为 `0` 后再跳回 `34`。
3. **同曲线、零回弹的键盘与面板切换（Smooth Monotonic Sync）**：
   - 关闭 ↔ 键盘：输入栏与消息列表必须与系统键盘同帧、同曲线运动，严禁出现先反向弹飞再回落或滞后拖尾。
   - 键盘 ↔ 表情面板：表情面板高度对齐实测键盘高度（扣除底部安全区后），切换时输入栏与消息列表保持静止（零下沉、零空白缝隙），且表情内容必须在键盘滑落前就已完成渲染。
   - 键盘 ↔ `+` 功能面板：两者高度不同时（如键盘 `~329pt` vs 功能面板 `200pt`），输入栏、已渲染面板与消息列表应平滑过渡至目标高度，严禁 `duration = 0` 瞬移或先砸到 `0` 再弹起。
   - 面板 ↔ 键盘：保留旧面板在系统键盘背后直至键盘完全盖住（`didShow` / 高度覆盖），避免出现瞬间黑底或底槽塌缩再弹起。
4. **阅读历史与搜索定位不误跳底（Reading Context Preservation）**：用户向上翻看历史消息，或通过搜索结果携带 `focusedMessageID` 进入会话时，输入栏自增高（多行输入、116pt 媒体预览条）或开关底部面板必须精确更新底部避让空间，但**绝不**将列表强制拉回最新消息底部。
5. **非重入、无状态缓存漂移（SSOT, Single Source of Truth）**：所有底部高度与列表 inset 均由当前实时几何真值公式直接推导，不维护多份易脱节的中间缓存字段，且显式过渡与被动布局校准在结构上互不重入。
6. **手势边界清晰（Clean Gesture Ownership）**：点击聊天列表空白处或拖动列表可收起键盘/面板；点击输入栏、按钮边缘边距或底部面板内部绝不误触窗口级收键盘手势。

---

## 2. iOS 原生方案（UIKit 同步约束 + SwiftUI 业务承载）

### 2.1 为什么不采用纯 SwiftUI `.safeAreaInset`

SwiftUI 的 `.safeAreaInset(edge: .bottom)` 依赖 SwiftUI 布局事务驱动，与系统 `UIKeyboard` 的 `CATransaction` 存在跨帧延迟且无法直接采用 UIKit 私有键盘曲线 `curve 7`（`UIView.AnimationOptions(rawValue: 7 << 16)`，叠加型临界阻尼弹簧），会导致输入栏与列表轻微跟不上键盘或与自定义面板切换时出现双曲线打架。

因此 iOS 端在 [ChatTimelineScroll.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/Components/ChatTimelineScroll.swift) 采用 **UIKit 掌控几何与动画曲线 + SwiftUI 承载业务视图** 的混合分层：

```text
NavigationStack
 └─ ConversationDetailView (.ignoresSafeArea(.keyboard, edges: .bottom))
     └─ ChatTimelineScroll
         └─ NativeChatTimelineView (.ignoresSafeArea(.all, edges: .vertical))
             └─ TimelineCollectionViewController (全屏物理窗口高度，如 874pt)
                 ├─ TimelineCollectionView (全屏铺满，穿透顶部导航栏与底部悬浮玻璃输入栏)
                 ├─ trayContainerView (顶部贴紧 composerHost.bottom，底部贴紧 view.bottom)
                 │   └─ trayHost: UIHostingController<AnyView> (safeAreaRegions = [])
                 └─ composerHost: ComposerHostingController (sizingOptions = [.intrinsicContentSize], safeAreaRegions = [])
                     └─ bottomConstraint 绑定到 view.bottomAnchor (constant = -dockOffset)
```

关键约束设计：
- `NativeChatTimelineView` 必须使用 `.ignoresSafeArea(.all, edges: .vertical)`（同时忽略 `.container` 与 `.keyboard`），保证 `TimelineCollectionViewController.view.bounds.height` 在键盘弹起与收起期间恒等于屏幕物理高度，不会被 SwiftUI 临时压矮 `34pt`。
- `TimelineCollectionView` 保持 `contentInsetAdjustmentBehavior = .automatic`，保留 iOS 26 导航栏顶部 Liquid Glass 滚动边缘效果以及 `UIHostingConfiguration` Cell 的原生安全区行为；仅隐藏 `bottomEdgeEffect`。
- `ComposerHostingController` 继承 `UIHostingController<AnyView>`，在 `viewDidLayoutSubviews()` 中监听 `view.bounds.height` 真实变化（`height > 0` 且变化 `> 0.5pt`），主动通知 `Coordinator`（解决多行文本、116pt 预览条、回复条自测高时不触发父控制器 `viewDidLayoutSubviews` 的问题）。

### 2.2 单一真相几何公式（SSOT）

彻底删除易漂移的历史缓存（旧版的 `lastComposerHeight`、`currentTotalBottom`、`hasLaidOutDockOnce` 与间接 `extraBottom`），由两个纯函数实时计算：

```swift
// 1. 物理窗口底部安全区（Face ID 机型恒定 34pt），不受瞬态 TabBar 影响
var baseBottomSafeArea: CGFloat {
    view.window?.safeAreaInsets.bottom ?? view.safeAreaInsets.bottom
}

// 2. 输入栏底边距离物理底边的目标偏移
func desiredDockBottomOffset(for controller: TimelineCollectionViewController) -> CGFloat {
    let baseBottom = controller.baseBottomSafeArea
    let trayTotal: CGFloat = activeTrayHeight > 0 ? activeTrayHeight + baseBottom : 0
    return max(keyboardOverlapFromBottom, trayTotal, baseBottom)
}

// 3. 列表底部 contentInset，使 adjustedContentInset.bottom 恒等于 dockOffset + composerHeight
func desiredCollectionBottomInset(
    dockOffset: CGFloat,
    composerHeight: CGFloat,
    collectionView: UICollectionView
) -> CGFloat {
    max(0, dockOffset + composerHeight - collectionView.safeAreaInsets.bottom)
}
```

> **核心约束**：当 `composerHost.view.bounds.height == 0`（首次入栈尚未完成 SwiftUI 测高）时，**绝对不向 `collectionView.contentInset.bottom` 写入脏值**；待 `ComposerHostingController` 首次测出真实非零高度后一次性按公式精准收敛。

### 2.3 两条互不重叠、结构性非重入的控制路径

| 路径 | 职责范围 | 重入与布局规则 | 动画策略 |
| --- | --- | --- | --- |
| `reconcileGeometryIfIdle(animateComposerResize:)` | 首次进页、安全区变化（`viewWillAppear` / `viewSafeAreaInsetsDidChange` / `collectionView.safeAreaInsetsDidChange`）、输入栏自测高（多行 / 116pt 预览条 / 回复条）、旋转 | `guard !isApplyingDockTransition`；**绝不调用 `view.layoutIfNeeded()`**；**绝不篡改 `hasCompletedInitialScroll`**；动画进行中仅静默同步 `contentInset.bottom` 而不打断 `curve 7` / spring | 首次对齐或安全区变化无动画贴底；后续仅在 `animateComposerResize && shouldFollowTail` 时用 `0.20s curveEaseOut` 平滑跟底 |
| `performDockTransition(duration:keyboardCurveRaw:animated:)` | 显式底槽过渡：系统键盘弹收、交互式拖键盘、底部面板开关、切换会话 | `isApplyingDockTransition = true` + `defer { false }` **彻底阻断重入**；无动画路径在 `view.layoutIfNeeded()` 之后才读最新 `composerHeight` 再写 `contentInset` | 键盘通知使用原生 `curveRaw << 16`（`curve 7`）同帧推进 `composerBottomConstraint` 与 `contentOffset`；面板切换使用 iOS 17+ `springDuration: 0.28, bounce: 0.0`；动画 `completion` 再次调用 `reconcileGeometryIfIdle(animateComposerResize: false)` + `handleLayoutMetricsChanged()` 保证 `0.0pt` 收敛 |

### 2.4 键盘切面板的两阶段协同（`ChatBottomDockController`）

在 [ConversationDetailView.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/ConversationDetailView.swift) 中，当键盘处于聚焦展开态、用户点击表情或 `+` 更多按钮时：

1. **阶段 1（同步预置 + 渲染就绪）**：
   - 调用 `dockController.stagePendingTrayHeight(trayHeight(for: nextTray), dismissKeyboardAfterUpdate: true)`，立即将 `activeTrayHeight` 与 `trayHeightConstraint` 锁入 UIKit 控制器并显示 `trayContainerView`（此时仍位于系统键盘窗口之下，用户不可见）；
   - 更新 `@State activeBottomTray = nextTray`，触发 SwiftUI `updateUIViewController`。
2. **阶段 2（渲染完成后脱离 SwiftUI 事务收键盘）**：
   - `updateUIViewController` 将真实面板（`StickerPickerTray` / `ComposerOptionsTray`）写入 `trayHost.rootView` 并执行 `controller.trayContainerView.layoutIfNeeded()`；
   - 随后通过 `DispatchQueue.main.async` 脱离 SwiftUI 禁用隐式动画的按钮事务，再执行 `KeyboardDismissal.dismiss()`；
   - UIKit 以真实的 `duration ≈ 0.25–0.38s, curve = 7` 滑落键盘：
     - 若切向表情面板（高度 `= lastKeyboardBottomInset`），输入栏与列表保持静止，已渲染好的表情面板从滑落的键盘后平滑露出；
     - 若切向 `+` 功能面板（高度 `105pt` 或 `200pt`），输入栏、已渲染面板与消息列表以同一 `curve 7` 平滑滑落到位。

### 2.5 iOS 端已踩坑与根因对策表

| 现象 | 实测根因 | 彻底修复 |
| --- | --- | --- |
| 进入聊天页最后一条消息被输入栏盖住约 `34pt` | 外层 `applyDockLayout` 在 `composerHeight == 0` 时缓存局部旧 `targetInsetBottom`，随后 `view.layoutIfNeeded()` 触发内层重入写对 `68pt`，内层返回后外层又用旧值覆写回 `34pt` | 拆分为非重入的 `reconcileGeometryIfIdle` 与 `performDockTransition`；`composerHeight == 0` 不写 inset；无动画路径仅在 `layoutIfNeeded()` 之后读取最新高度 |
| 键盘聚焦后点击聊天空白处收键盘，消息列表猛向上窜 `+182pt` 再砸下 | 同帧内先后收到 `keyboardWillChangeFrame` 和 `keyboardWillHide`，期间 `safeAreaInsets.bottom` 发生 `0 → 34` 跳变导致 `performDockTransition` 二次重入，两次叠加 Core Animation 叠加型 `curve 7` 弹簧 | `NativeChatTimelineView` 改用 `.ignoresSafeArea(.all, edges: .vertical)`；且在 `handleKeyboardNotification` 中拦截同帧重复的 `keyboardWillHide`（`if isHide && keyboardOverlapFromBottom <= 0.5 && isAnimatingComposerInset { return }`） |
| 键盘聚焦时点击 `+` 瞬移无动画，或切面板闪空白一帧 | 在 SwiftUI 按钮回调事务内同步调用 `resignFirstResponder`，处于 `UIView.areAnimationsEnabled == false` 上下文导致系统键盘以 `duration = 0` 收起，且此时 `trayHost.rootView` 仍是空占位 | 通过 `stagePendingTrayHeight(_:dismissKeyboardAfterUpdate: true)` 等 `trayHost` 更新并 `layoutIfNeeded()` 后再 `DispatchQueue.main.async` 调 `KeyboardDismissal.dismiss()` |
| 键盘切表情面板时输入框下掉 `34pt` | 旧代码仅忽略 `.container` 未忽略 `.keyboard`，键盘弹起时控制器视图被压矮 `34pt`，导致测得的 `lastKeyboardBottomInset` 少 `34pt` | `.ignoresSafeArea(.all, edges: .vertical)` 消除视图 `34pt` 缩高，实测键盘高度精确对齐 |
| 点击输入栏按钮外边缘偶尔误收键盘 | [MessageComposerBar.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/Components/MessageComposerBar.swift) 中 `KeyboardDismissal.PreservedRegion()` 挂在 `.padding` 内侧，未覆盖外边距 | 将 `.background(KeyboardDismissal.PreservedRegion())` 移至 `MessageComposerPanel` 最外层 |
| 点击状态栏回到顶部后再操作输入栏，列表误跳回底部 | 未实现 `scrollViewDidScrollToTop(_:)`，导致 `followsTail` 仍停留在 `true` | 补齐 `scrollViewDidScrollToTop(_:)` 同步刷新 `followsTail` |

---

## 3. Flutter 跨端方案（关闭系统顶起 + 统一 `max(keyboard, tray)` 底槽）

### 3.1 为什么不依赖 `Scaffold` 默认键盘顶起

Flutter 默认 `Scaffold(resizeToAvoidBottomInset: true)` 会由框架隐式压缩页面高度来避让键盘。当业务层同时存在自定义底部面板（表情 / `+` 面板）时，系统键盘与自定义面板分属两套布局来源，在切换瞬间必然出现「先塌缩到 0 再撑开」或「双倍高度」的跳动。

因此在 [mobile_workspace.dart](../../flutter-im/app/lib/ui/chat/mobile_workspace.dart) 与 [chat_pane.dart](../../flutter-im/app/lib/ui/chat/chat_pane.dart) 中采用 **关闭 Scaffold 自动避让 + 单一底槽盒统一裁决** 架构：

```text
Scaffold(resizeToAvoidBottomInset: false)
 └─ Column
     ├─ Expanded
     │   └─ GestureDetector (onTap / 列表开始拖动时收起键盘与面板)
     │       └─ MessageList (滚动区域自动随底槽高度同步避让，无二次计算误差)
     ├─ ComposerBar (含 116px 固定高度媒体预览条、回复条与输入框)
     └─ AnimatedBuilder(animation: _trayController)
         └─ SizedBox(key: 'chat-unified-bottom-dock', height: dockHeight)
             └─ ClipRect -> SingleChildScrollView(NeverScrollableScrollPhysics)
                 └─ AnimatedSwitcher(alignment: Alignment.topCenter, 140ms)
                     ├─ _AttachmentPanel (固定紧凑高度：105px 或 200px)
                     └─ _EmojiPickerPanel (撑满 max(dockHeight, emojiHeight + baseBottom))
```

### 3.2 单一真相底槽公式

所有状态（关闭、键盘、表情、`+` 面板及任意中间过渡态）由同一组公式决定唯一容器高度 `dockHeight`：

```dart
// 1. 恒定物理底部安全区（严禁单用会在键盘弹起时塌缩为 0 的 MediaQuery.padding.bottom）
final baseBottom = widget.mobile
    ? max(mediaQuery.viewPadding.bottom, mediaQuery.padding.bottom)
    : 0.0;

// 2. 系统键盘实时覆盖高度（包含底部安全区）
final keyboardInset = widget.mobile ? mediaQuery.viewInsets.bottom : 0.0;
final keyboardAboveSafe = max(0.0, keyboardInset - baseBottom);

// 3. 当前面板动画高度（扣除底部安全区），叠加安全区得到 trayTotal
final animatedTray = deleted ? 0.0 : _currentTrayHeight;
final trayTotal = animatedTray > 0.5 ? animatedTray + baseBottom : baseBottom;

// 4. 统一底槽唯一高度
final dockHeight = max(keyboardInset, trayTotal);
```

由于消息列表处于 `Expanded` 中且与底槽同属一个 `Column`，`dockHeight` 的每一帧变化都自动同步驱动输入栏位置与消息列表可视区高度，天然做到 0 帧差避让。

### 3.3 键盘高度采样与跨会话一致性

- 全局持久化 `_rememberedKeyboardHeight`（iOS 默认 `295.0`，Android 默认 `280.0`），确保未弹过键盘时直接展开表情面板，与聚焦弹过键盘后再切表情面板拥有一致高度。
- **聚焦上升沿采样守卫**：仅在同时满足 `inputFocus.hasFocus && keyboardInset >= prevKeyboardInset - 0.5 && keyboardAboveSafe >= 200` 时更新 `_lastKeyboardHeight` 与 `_rememberedKeyboardHeight`，彻底防止键盘收起途中的半途帧（如 `210px`）污染表情面板目标高度。
- `_EmojiPickerPanel` 固定占满 `max(dockHeight, displayedTrayContentHeight + baseBottom)`，内部底部留出 `bottomInset: baseBottom` 安全区，并扩充至 56 个常用表情，消除直接展开与聚焦切换时的底部空白差异。

### 3.4 状态机切换与补帧策略

| 切换路径 | 核心机制 |
| --- | --- |
| **关闭 ↔ 表情 / `+`** | `_trayController` 以 `260ms Curves.easeOutCubic` 驱动 `_currentTrayHeight` 在 `0 ↔ targetHeight` 间插值 |
| **键盘 → 表情** | `_activeTray = emoji`，目标高度 `= _emojiTrayHeight` 与 `currentAboveSafe` 差值 `<= 1px` 时 `_snapTrayHeight(targetAboveSafe)` 保持静止，随后 `inputFocus.unfocus()` 让系统键盘滑落露出表情面板 |
| **键盘 → `+` 功能面板** | `_activeTray = attachments`，以 `250ms` 系统键盘近似曲线 `Cubic(0.38, 0.70, 0.125, 1.0)` 从 `currentAboveSafe` 平滑动画到 `attachmentsHeight`（`105px` 或 `200px`），随后 `inputFocus.unfocus()`，避免 `+` 比键盘矮时单帧骤降 |
| **键盘单帧骤降兜底（iOS Flutter 特性）** | 在 `build` 中检测 `!_trayController.isAnimating && prevKeyboardInset - keyboardInset > 140 && keyboardInset <= baseBottom + 1`，自动接管以 `250ms Cubic(0.38, 0.70, 0.125, 1.0)` 从 `prevKeyboardInset - baseBottom` 平滑落回目标高度 |
| **面板 → 键盘（320ms 缓冲窗口）** | 输入框获焦时保留 `_keptTray` 托住原底槽高度不提前塌缩；一旦 `keyboardInset >= keptTotal - 1.0`，在 post-frame 清理 `_keptTray` 并归零 `_trayController`；若 `320ms` 后键盘仍未弹起（如连接外接键盘），由 `_focusGraceTimer` 自动平滑收起底槽 |
| **聊天区收起手势** | 移除会吞掉子交互的 `Listener.onPointerDown`，改为列表点击（`GestureDetector.onTap`）及滚动拖动开始（`ScrollStartNotification`）时收起键盘与面板 |

### 3.5 Flutter 端已踩坑与根因对策表

| 现象 | 实测根因 | 彻底修复 |
| --- | --- | --- |
| 每次键盘/面板切换底槽跳动 `34px` | 读取了会在键盘弹起时塌缩为 `0` 的 `MediaQuery.padding.bottom` | 改用 `max(mediaQuery.viewPadding.bottom, mediaQuery.padding.bottom)` |
| 聚焦态切表情底部多出一块空白，且与直接展开不一致 | 收键盘途中的中间帧覆盖了 `_lastKeyboardHeight`，且 `_EmojiPickerPanel` 未撑满底槽 | 仅在聚焦稳态/上升帧更新 `_lastKeyboardHeight` 并跨会话记忆 `_rememberedKeyboardHeight`；`_EmojiPickerPanel` 撑满 `max(dockHeight, ...)` 并透传 `baseBottom` |
| 聚焦态点击 `+` 界面突变无动画 | Flutter iOS `unfocus()` 时 `viewInsets.bottom` 单帧归零，底槽直接从 `~329px` 掉到 `200px` | `_toggleTray` 在键盘展开态切异高面板时显式启动 `250ms Cubic(0.38, 0.70, 0.125, 1.0)`；`build` 同时对单帧 `> 140px` 键盘骤降做平滑接管 |
| 面板切回键盘时底槽先下掉再弹起 | 聚焦瞬间立刻清空了 `_activeTray`，而系统键盘首帧 `viewInsets.bottom` 仍为 `0` | 引入 `_keptTray` + `320ms` `_focusGraceTimer` 托底，等键盘高度真正覆盖后再撤除 |
| 切换表情与 `+` 时子面板短暂居中错位 | `AnimatedSwitcher` 默认 `Stack` 对齐为 `Alignment.center` | 显式设置 `layoutBuilder` 的 `Stack(alignment: Alignment.topCenter)` |

---

## 4. Android Compose 原生方案（Layout 阶段零重组读取 + 统一底槽）

### 4.1 布局层级与 `WindowInsets` 边界

在 [ChatRoom.kt](../../compose-im/app/src/main/java/com/composeim/ChatRoom.kt) 与 [ChatBottomDock.kt](../../compose-im/app/src/main/java/com/composeim/ChatBottomDock.kt) 中，遵循《Jetpack Compose 完全指南》的 Layout 阶段状态读取与 `LazyColumn` 性能铁律：

```text
Scaffold(contentWindowInsets = WindowInsets.statusBars)   // 移除外层 .imePadding()，避免双重叠加
 ├─ Body: Box(pointerInput detectTapGestures -> dismissAll)
 │   └─ LazyColumn(reverseLayout = true, nestedScroll = dismissOnScroll)
 └─ bottomBar: Column
     ├─ ComposerRow (左侧 + 旋转切换按钮 + 输入胶囊[内含表情/键盘切换] + 右侧语音/发送按钮，移除 BoxWithConstraints)
     └─ UnifiedChatBottomDock (Modifier.layout 阶段直读 WindowInsets.ime / navigationBars / Animatable)
         └─ AnimatedContent(alignment = Alignment.TopCenter)
             ├─ ComposerOptionsTrayGrid (固定紧凑高度：112.dp 或 212.dp)
             └─ InlineStickerTray (我的表情 + 56 个常用表情，底部留出 navBottom 安全区)
```

### 4.2 单一真相公式与 120Hz 零重组同步

- 纯函数 `ChatBottomDockMath.computeDockHeightPx` 统一裁决底槽唯一像素高度：
  ```kotlin
  val safeNav = navBottomPx.coerceAtLeast(0)
  val safeIme = imeBottomPx.coerceAtLeast(0)
  val trayTotal = if (animatedTrayPx > 0.5f) animatedTrayPx.roundToInt() + safeNav else safeNav
  return maxOf(safeIme, trayTotal)
  ```
- `UnifiedChatBottomDock` 将 `WindowInsets.ime.getBottom(this)`、`WindowInsets.navigationBars.getBottom(this)` 与 `dockState.trayHeightAnim.value` 的读取严格限定在 **`Modifier.layout`** 阶段：Android 11+ 系统 IME 逐帧动画期间仅触发底槽与容器的 Layout 阶段，消息列表 `LazyColumn` 与各行 `Bubble` **零重组**。

### 4.3 聚焦采样、防闪烁切换与手势协同

- **聚焦上升沿采样**：`ChatBottomDockMath.sampleKeyboardHeightDp` 仅在 `isInputFocused && currentImeBottomPx >= previousImeBottomPx - 1 && aboveNavDp >= 200f` 时更新并跨会话持久化 `RememberedKeyboardHeight.heightDp`（范围 `[240dp, 380dp]`），绝不被收键盘半途帧污染。
- **键盘 → 面板（一帧渲染就绪再收键盘）**：`toggleTray` 在键盘展开态切向 `+` 或表情面板时，先将 `trayHeightAnim.snapTo(fromDp)` 锁定当前高度并切换 `activeTray`，等待 `withFrameNanos { }` 让目标面板完成首次组合与布局后再调用 `onHideKeyboard()`；切向异高 `+` 面板时以 `250ms CubicBezierEasing(0.38f, 0.70f, 0.125f, 1.0f)` 平滑过渡，切向等高表情面板时保持静止零位移。
- **面板 → 键盘（320ms 缓冲托底）**：点击输入框获焦或在表情态点击键盘图标时，将旧面板转入 `keptTray` 托住原底槽高度；一旦 `lastImeBottomPx >= keptTotalPx - 2` 立即安全回收 `keptTray` 并归零 `trayHeightAnim`；若连接外接键盘 `320ms` 内无软键盘升起，由 `focusGraceJob` 自动平滑收起。
- **系统返回与手势**：`UnifiedChatBottomDock` 内置 `BackHandler(enabled = dockState.activeTray != null)` 优先收底槽；聊天区通过 `detectTapGestures`（点击空白）与 `NestedScrollConnection.onPreScroll`（用户手动拖动列表）统一收起键盘与面板；`LazyColumn(reverseLayout = true)` 天然保证最新消息不压底且翻历史不跳底。

---

## 5. 三端架构对比

| 维度 | iOS 原生（`IMApp`） | Flutter（`flutter-im`） | Android Compose（`compose-im`） |
| --- | --- | --- | --- |
| **布局承载模型** | 覆盖式：`UICollectionView` 全屏铺底，悬浮玻璃输入栏与底槽叠在上方，通过 `contentInset.bottom` + `contentOffset` 精确联动 | 流式：`Column([Expanded(MessageList), Composer, UnifiedBottomDock])`，`Scaffold(resizeToAvoidBottomInset: false)` | 流式：`Scaffold(contentWindowInsets = statusBars)` + `LazyColumn(reverseLayout = true)` + `UnifiedChatBottomDock` |
| **安全区来源** | `window.safeAreaInsets.bottom` + `.ignoresSafeArea(.all, edges: .vertical)` | `max(MediaQuery.viewPadding.bottom, MediaQuery.padding.bottom)` | `WindowInsets.navigationBars.getBottom(this)`（独立于 IME，恒定不塌缩） |
| **键盘曲线同步** | 原生 `NotificationCenter` 同 RunLoop + `UIView.AnimationOptions(rawValue: 7 << 16)`（零延迟 1:1 跟手） | 跟随 `MediaQuery.viewInsets.bottom` + 单帧骤降/异高面板切换使用 `250ms Cubic(0.38, 0.70, 0.125, 1.0)` 平滑补帧 | `Modifier.layout` 阶段直读 `WindowInsets.ime` 逐帧同步（零重组）+ 异高面板 `250ms CubicBezierEasing(0.38f, 0.70f, 0.125f, 1.0f)` |
| **面板防闪策略** | `ChatBottomDockController` 先让 `trayHost` 完成真实渲染与布局，再 `DispatchQueue.main.async` 脱离 SwiftUI 事务收键盘 | `_keptTray` + `320ms` 缓冲窗口托住底槽，避免塌缩再弹起 | `withFrameNanos` 等真实面板完成组合后再收键盘；面板切键盘用 `keptTray` + `320ms` 缓冲窗口托底 |
| **历史阅读保护** | `followsTail` + `hasCompletedInitialScroll` + `focusedMessageID` 严格门控，仅贴底时跟底 | `Expanded` 视口缩小时列表自然保持锚点，不强制滚底 | `LazyColumn(reverseLayout = true)` 锚定当前可见项，开关面板与键盘绝不误跳最新 |

---

## 6. 关键源码与自动化验收索引

### 6.1 关键源码文件

- **iOS**：
  - [ChatTimelineScroll.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/Components/ChatTimelineScroll.swift)（`TimelineCollectionViewController`、`ComposerHostingController`、`ChatBottomDockController`、SSOT 公式与非重入状态机）
  - [ConversationDetailView.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/ConversationDetailView.swift)（`toggleBottomTray`、键盘高度记录与底槽内容分发）
  - [MessageComposerBar.swift](../../IMApp/IMApp/Features/Chat/ChatRoom/Components/MessageComposerBar.swift)（`MessageComposerPanel`、`PreservedRegion`、`ComposerOptionsTray`）
  - [KeyboardDismissal.swift](../../IMApp/IMApp/Shared/UI/KeyboardDismissal.swift)（窗口级点击收键盘与 `PreservedRegion` 豁免机制）
- **Flutter**：
  - [mobile_workspace.dart](../../flutter-im/app/lib/ui/chat/mobile_workspace.dart)（`Scaffold(resizeToAvoidBottomInset: false)`）
  - [workspace.dart](../../flutter-im/app/lib/ui/workspace.dart)（`_ChatPaneState` 统一底槽公式、聚焦采样、补帧动画、`_AttachmentPanel`、`_EmojiPickerPanel`）
- **Android Compose**：
  - [ChatBottomDock.kt](../../compose-im/app/src/main/java/com/composeim/ChatBottomDock.kt)（`ChatBottomDockMath`、`ChatBottomDockState`、`UnifiedChatBottomDock`、`ComposerPlusToggleButton`、`ComposerOptionsTrayGrid`）
  - [ChatRoom.kt](../../compose-im/app/src/main/java/com/composeim/ChatRoom.kt)（单行输入栏、统一底槽接入、点击/拖动收起手势）
  - [StickerPanel.kt](../../compose-im/app/src/main/java/com/composeim/StickerPanel.kt)（`InlineStickerTray` 我的表情 + 56 个常用表情内联面板）

### 6.2 自动化测试与验证命令

- **iOS 自动化验收**（位于 [ChatTimelineDockArchitectureTests.swift](../../IMApp/IMAppTests/ChatTimelineDockArchitectureTests.swift)、[PhotoLibraryImageTests.swift](../../IMApp/IMAppTests/PhotoLibraryImageTests.swift)、[MessageTimelinePresentationTests.swift](../../IMApp/IMAppTests/MessageTimelinePresentationTests.swift)、[KeyboardDismissalTests.swift](../../IMApp/IMAppTests/KeyboardDismissalTests.swift)）：
  - 覆盖：`TabView → NavigationStack` 入栈异步加载大图行、116pt 预览条展开/收起、200pt 面板开关、翻历史不跳底、搜索定位 `focusedMessageID` 不跳底、真实软件键盘点击收起零过冲、真实键盘切 `+` 逐帧平滑、真实键盘切表情零下沉。
  - 验证命令：
    ```sh
    cd IMApp && xcodebuild test -project IMApp.xcodeproj -scheme IMApp \
      -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
      -only-testing:IMAppTests/ChatTimelineDockArchitectureTests \
      -only-testing:IMAppTests/MessageTimelinePresentationTests \
      -only-testing:IMAppTests/PhotoLibraryImageTests \
      -only-testing:IMAppTests/KeyboardDismissalTests
    ```
- **Flutter 自动化验收**（位于 [composer_alignment_test.dart](../../flutter-im/app/test/composer_alignment_test.dart) 与 [keyboard_dock_test.dart](../../flutter-im/app/integration_test/keyboard_dock_test.dart)）：
  - 覆盖：`viewPadding.bottom` 抗塌缩、聚焦切表情与直接展开表情底部完全一致、聚焦切 `+` 平滑过渡、单帧键盘骤降补帧、真机模拟器逐帧无跳动验证。
  - 验证命令：
    ```sh
    cd flutter-im/app && flutter analyze && flutter test test/composer_alignment_test.dart
    ```
- **Android Compose 自动化验收**（位于 [ChatBottomDockTest.kt](../../compose-im/app/src/test/java/com/composeim/ChatBottomDockTest.kt) 与 [ChatBottomDockUiTest.kt](../../compose-im/app/src/androidTest/java/com/composeim/ChatBottomDockUiTest.kt)）：
  - 覆盖：`computeDockHeightPx` 统一公式、聚焦上升沿采样防半途帧污染、固定紧凑功能面板高度、`keptTray` + `320ms` 托底缓冲、键盘切表情/功能面板一帧渲染就绪与平滑过渡、API 36 真机/模拟器末条消息不压底、翻历史开面板不跳底、`BackHandler` 优先收底槽。
  - 验证命令：
    ```sh
    cd compose-im && ./gradlew :app:testDebugUnitTest \
      :app:connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.composeim.ChatBottomDockUiTest
    ```
