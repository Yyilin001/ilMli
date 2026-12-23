import IMClientKit
import IMCore
import LiveKit
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// 挂载在 `RootView` 最外层的全局音视频通话宿主：
/// 遵循应用极简石墨灰 + 连续圆角头像（Squircle）+ Liquid Glass 悬浮胶囊语言，
/// 覆盖全屏通话、自适应 macOS 桌面控制条、可拖拽悬浮胶囊/视频小窗、升级确认卡片与顶部 Toast。
struct CallOverlayHost: View {
    let callManager: AppCallManager

    var body: some View {
        ZStack {
            if callManager.uiState.isInCallOrRinging {
                CallPeerProfileScope(
                    peerUserID: callManager.uiState.peerUserID,
                    fallbackName: callManager.peerDisplayName,
                    avatarSize: callManager.isMinimized ? 44 : 128
                ) { displayName, avatarImage in
                    if callManager.isMinimized {
                        CallFloatingMiniWindow(
                            callManager: callManager,
                            peerName: displayName,
                            peerAvatar: avatarImage
                        )
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.86).combined(with: .opacity),
                            removal: .scale(scale: 0.92).combined(with: .opacity)
                        ))
                    } else {
                        CallFullScreenStage(
                            callManager: callManager,
                            peerName: displayName,
                            peerAvatar: avatarImage
                        )
                        .transition(.opacity)
                    }
                }
            }

            if let toast = callManager.toast {
                VStack {
                    CallFloatingToast(text: toast)
                        .padding(.horizontal, 20)
                        .padding(.top, 56)
                        .accessibilityIdentifier("im.call.toast")
                        .onChange(of: toast, initial: true) { _, message in
                            announceAccessibilityAnnouncement(message)
                        }
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: callManager.uiState.phase)
        .animation(.spring(response: 0.32, dampingFraction: 0.84), value: callManager.isMinimized)
        .animation(.easeInOut(duration: 0.22), value: callManager.toast)
    }
}

// MARK: - Peer Avatar & Display Name Bridge

private struct CallPeerProfileScope<Content: View>: View {
    let peerUserID: UserID?
    let fallbackName: String
    let avatarSize: CGFloat
    @ViewBuilder let content: (String, SendableImage?) -> Content

    var body: some View {
        if let peerUserID {
            ProfilePresentationView(
                key: ProfileViewLookupKey(userID: peerUserID, context: .relationship),
                size: avatarSize,
                observesScrollVisibility: false
            ) { profile in
                let resolvedName: String = {
                    if let name = profile.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                        return name
                    }
                    return fallbackName
                }()
                content(resolvedName, profile.image)
            }
        } else {
            content(fallbackName, nil)
        }
    }
}

// MARK: - Full-Screen Call Stage

private struct CallFullScreenStage: View {
    let callManager: AppCallManager
    let peerName: String
    let peerAvatar: SendableImage?

    @Environment(\.isCompactHeightWindow) private var isCompactHeightWindow
    @State private var chromeHidden = false
    @State private var localPipCorner: CallScreenCorner = .topTrailing
    @State private var localPipDrag: CGSize = .zero
    @State private var localPipDragOrigin: CGSize = .zero
    @State private var isDraggingLocalPip = false
    @State private var hingePosture: DuoHingePosture = .unavailable
    @State private var hasHorizontalDivisionRegion = false

    private var state: CallSessionUIState { callManager.uiState }
    private var isVideoActive: Bool {
        state.currentKind.isVideo && callManager.remoteVideoTrack != nil
    }
    private var shouldShowChrome: Bool {
        if !isVideoActive || state.pendingUpgradePrompt != nil || state.phase != .active {
            return true
        }
        return !chromeHidden
    }
    private var prefersTabletopSplit: Bool {
        DuoLayoutMetrics.prefersCallTabletopLayout(
            posture: hingePosture,
            hasHorizontalDivisionRegion: hasHorizontalDivisionRegion
        )
    }

    var body: some View {
        Group {
            #if os(iOS)
            if #available(iOS 27.1, *), prefersTabletopSplit {
                DuoTabletopMediaContainer {
                    tabletopPrimaryStage
                } secondary: {
                    tabletopControlDeck
                }
            } else {
                standardFullScreenStage
            }
            #else
            standardFullScreenStage
            #endif
        }
        .duoDisableVerticalBar()
        .duoObserveHinge($hingePosture)
        .duoObserveHorizontalDivisionRegion($hasHorizontalDivisionRegion)
        .environment(\.colorScheme, .dark)
        .onChange(of: isVideoActive) { _, active in
            if !active { chromeHidden = false }
        }
        .accessibilityIdentifier("im.call.fullscreen")
    }

    /// iPhone Duo 半折叠悬停态上半屏：纯画面/状态展示区（视频画面、顶栏、本地摄像头小窗）。
    private var tabletopPrimaryStage: some View {
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            ZStack {
                backgroundStage
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard isVideoActive, state.phase == .active else { return }
                        withAnimation(.easeInOut(duration: 0.22)) {
                            chromeHidden.toggle()
                        }
                    }

                if isVideoActive && shouldShowChrome {
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [.black.opacity(0.54), .black.opacity(0.18), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 110 + safeTop)
                        Spacer()
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                if state.currentKind.isVideo, state.isCameraEnabled, let localTrack = callManager.localVideoTrack {
                    localCameraPip(
                        track: localTrack,
                        in: proxy.size,
                        safeTop: safeTop,
                        safeBottom: 0,
                        bottomClearance: 16
                    )
                }

                VStack(spacing: 0) {
                    if shouldShowChrome {
                        topBar
                            .frame(maxWidth: 640)
                            .padding(.horizontal, 20)
                            .padding(.top, topBarTopPadding)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer(minLength: 8)

                    if !isVideoActive {
                        voiceCenterStage(compact: true)
                            .padding(.horizontal, 24)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        Spacer(minLength: 8)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .clipped()
            .coordinateSpace(name: "callFullScreenStage")
        }
        .accessibilityIdentifier("im.call.tabletop.primary")
    }

    /// iPhone Duo 半折叠悬停态下半屏：桌立控制面板（升级提示、状态胶囊与完整通话操作坞）。
    private var tabletopControlDeck: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 8)

            if let prompt = state.pendingUpgradePrompt {
                videoUpgradePromptCard(prompt)
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let banner = effectiveStatusBanner {
                CallStatusPill(text: banner, tint: state.isNetworkPoor ? .orange : .white)
                    .transition(.opacity)
            }

            bottomControlDock
                .padding(.horizontal, 20)
                .padding(.bottom, 16)

            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.06).ignoresSafeArea())
        .accessibilityIdentifier("im.call.tabletop.controls")
    }

    private var standardFullScreenStage: some View {
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            let safeBottom = proxy.safeAreaInsets.bottom
            let compact = isCompactHeightWindow || DuoLayoutMetrics.isCompactHeight(
                containerHeight: proxy.size.height,
                isCompactVerticalSizeClass: false
            )

            ZStack {
                // 1. 底层背景：视频流或基于真实头像的氛围模糊/石墨渐变
                backgroundStage
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard isVideoActive, state.phase == .active else { return }
                        withAnimation(.easeInOut(duration: 0.22)) {
                            chromeHidden.toggle()
                        }
                    }

                // 2. 视频模式下的上下柔和暗角渐层，保证玻璃控件和文字始终高对比度
                if isVideoActive && shouldShowChrome {
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [.black.opacity(0.54), .black.opacity(0.18), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 160 + safeTop)
                        Spacer()
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.24), .black.opacity(0.66)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 220 + safeBottom)
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // 3. 本地摄像头画中画小窗（支持拖拽并弹性吸附屏幕四角）
                if state.currentKind.isVideo, state.isCameraEnabled, let localTrack = callManager.localVideoTrack {
                    localCameraPip(track: localTrack, in: proxy.size, safeTop: safeTop, safeBottom: safeBottom)
                }

                // 4. 前景主层级（顶栏 / 语音中央舞台 / 升级卡片 / 底部悬浮控制坞）
                VStack(spacing: 0) {
                    if shouldShowChrome {
                        topBar
                            .frame(maxWidth: 640)
                            .padding(.horizontal, 20)
                            .padding(.top, topBarTopPadding)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer(minLength: compact ? 8 : 12)

                    if !isVideoActive {
                        voiceCenterStage(compact: compact)
                            .padding(.horizontal, 28)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        Spacer(minLength: compact ? 10 : 16)
                    }

                    if let prompt = state.pendingUpgradePrompt {
                        videoUpgradePromptCard(prompt)
                            .frame(maxWidth: 420)
                            .padding(.horizontal, 20)
                            .padding(.bottom, compact ? 12 : 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if shouldShowChrome {
                        if let banner = effectiveStatusBanner {
                            CallStatusPill(text: banner, tint: state.isNetworkPoor ? .orange : .white)
                                .padding(.bottom, compact ? 12 : 16)
                                .transition(.opacity)
                        }

                        bottomControlDock
                            .padding(.horizontal, 20)
                            .padding(.bottom, compact ? 16 : bottomDockPadding)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .coordinateSpace(name: "callFullScreenStage")
        }
    }

    private var topBarTopPadding: CGFloat {
        #if os(macOS)
        return 22
        #else
        return 12
        #endif
    }

    private var bottomDockPadding: CGFloat {
        #if os(macOS)
        return 28
        #else
        return 26
        #endif
    }

    private var effectiveStatusBanner: String? {
        guard let banner = state.statusBannerText, !banner.isEmpty else { return nil }
        // 语音中心舞台在振铃与建连期已在名字下方直接展示状态，底部不再重复弹胶囊
        if !isVideoActive {
            switch state.phase {
            case .outgoingRinging, .incomingRinging, .connecting:
                return nil
            case .reconnecting:
                return nil
            case .active, .idle, .ended:
                break
            }
        }
        return banner
    }

    // MARK: Background Stage

    @ViewBuilder
    private var backgroundStage: some View {
        ZStack {
            // 极简石墨黑底色，与 App VisualStyle.outgoing 同色系
            LinearGradient(
                colors: [
                    Color(white: 0.13),
                    Color(white: 0.08),
                    Color(white: 0.04)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if isVideoActive, let remoteTrack = callManager.remoteVideoTrack {
                LiveKit.SwiftUIVideoView(remoteTrack, layoutMode: .fill, mirrorMode: .off)
                    .ignoresSafeArea()
            } else if let peerAvatar {
                // 真实头像高半径高斯模糊氛围底图
                GeometryReader { geo in
                    Image(platformImage: peerAvatar.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width * 1.18, height: geo.size.height * 1.18)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        .saturation(1.15)
                        .blur(radius: 56)
                }
                .ignoresSafeArea()
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.62),
                            Color(white: 0.06).opacity(0.72),
                            Color.black.opacity(0.86)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                )
            } else {
                // 无头像时的柔和石墨微光层
                RadialGradient(
                    colors: [Color.white.opacity(0.08), Color.clear],
                    center: .init(x: 0.5, y: 0.34),
                    startRadius: 20,
                    endRadius: 340
                )
                .ignoresSafeArea()
            }
        }
    }

    // MARK: Top Bar

    private var topBar: some View {
        HStack(spacing: 12) {
            if state.phase == .active || state.phase == .connecting || state.phase == .reconnecting {
                Button {
                    callManager.setMinimized(true)
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .callGlassCircle()
                }
                .buttonStyle(CallTactileButtonStyle())
                .accessibilityLabel("缩小通话窗口")
                .accessibilityIdentifier("im.call.minimize")
            } else {
                Spacer().frame(width: 42, height: 42)
            }

            Spacer()

            // 视频铺满时在顶栏显示通透深色玻璃胶囊；语音模式用极简无框轻字标，避免与灵动岛视觉打架
            if isVideoActive {
                HStack(spacing: 8) {
                    CallLiveDot(isActive: state.phase == .active, isWarning: state.isNetworkPoor)
                    Text(peerName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !subtitleText.isEmpty {
                        Text("·")
                            .foregroundStyle(.white.opacity(0.45))
                        Text(subtitleText)
                            .font(.caption.monospacedDigit().weight(.medium))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    if let quality = callManager.videoQualityLabel {
                        Text(quality)
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.16), in: Capsule())
                            .accessibilityLabel("当前画质 \(quality)")
                            .accessibilityIdentifier("im.call.videoQuality")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .callGlassCapsule()
            } else {
                Text(state.currentKind.isVideo ? "视频通话" : "语音通话")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .tracking(0.5)
            }

            Spacer()

            #if os(iOS)
            if state.currentKind.isVideo && state.isCameraEnabled {
                Button {
                    callManager.switchCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .callGlassCircle()
                }
                .buttonStyle(CallTactileButtonStyle())
                .accessibilityLabel("切换前后摄像头")
            } else {
                Spacer().frame(width: 42, height: 42)
            }
            #else
            Spacer().frame(width: 42, height: 42)
            #endif
        }
    }

    private var subtitleText: String {
        switch state.phase {
        case .outgoingRinging: return state.currentKind.isVideo ? "等待对方接受视频邀请…" : "正在等待对方接听…"
        case .incomingRinging: return state.currentKind.isVideo ? "邀请你进行视频通话" : "邀请你进行语音通话"
        case .connecting: return "正在连接…"
        case .active: return callManager.formattedDuration
        case .reconnecting: return "网络波动，正在重连…"
        case .idle, .ended: return ""
        }
    }

    // MARK: Voice / Ringing Center Stage

    private func voiceCenterStage(compact: Bool = false) -> some View {
        let avatarSize = DuoLayoutMetrics.callAvatarSize(isCompactHeight: compact)
        let isRingingOrConnecting = state.phase == .outgoingRinging
            || state.phase == .incomingRinging
            || state.phase == .connecting

        return VStack(spacing: compact ? 14 : 22) {
            ZStack {
                if isRingingOrConnecting {
                    CallPulseHalo(size: avatarSize)
                }

                CallSquircleAvatar(image: peerAvatar, title: peerName, size: avatarSize)
                    .shadow(color: .black.opacity(0.42), radius: 24, y: 12)
            }

            VStack(spacing: compact ? 6 : 8) {
                Text(peerName)
                    .font(.system(size: compact ? 24 : 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                HStack(spacing: 7) {
                    if state.phase == .active {
                        CallLiveDot(isActive: true, isWarning: state.isNetworkPoor)
                    }
                    Text(subtitleText)
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .foregroundStyle(.white.opacity(0.76))
                }

                if state.isRemoteAudioMuted {
                    Label("对方已静音", systemImage: "mic.slash.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .callGlassCapsule()
                        .padding(.top, 4)
                }
            }
        }
    }

    // MARK: Corner-Snapping Local Video PiP

    private func localCameraPip(
        track: VideoTrack,
        in size: CGSize,
        safeTop: CGFloat,
        safeBottom: CGFloat,
        bottomClearance: CGFloat? = nil
    ) -> some View {
        let pipSize = DuoLayoutMetrics.callLocalPipSize(containerSize: size)
        let pipWidth = pipSize.width
        let pipHeight = pipSize.height
        let marginX: CGFloat = 16
        let topAnchor = max(62, safeTop + 62)
        let effectiveBottomClearance = bottomClearance ?? max(190, safeBottom + 186)
        let bottomAnchor = size.height - effectiveBottomClearance - pipHeight
        let clampedBottom = max(topAnchor, bottomAnchor)

        let baseOrigin: CGPoint = {
            switch localPipCorner {
            case .topLeading:
                return CGPoint(x: marginX, y: topAnchor)
            case .topTrailing:
                return CGPoint(x: size.width - marginX - pipWidth, y: topAnchor)
            case .bottomLeading:
                return CGPoint(x: marginX, y: clampedBottom)
            case .bottomTrailing:
                return CGPoint(x: size.width - marginX - pipWidth, y: clampedBottom)
            }
        }()

        let rawCenterX = baseOrigin.x + pipWidth / 2 + localPipDrag.width
        let rawCenterY = baseOrigin.y + pipHeight / 2 + localPipDrag.height
        let minCenterX = marginX + pipWidth / 2
        let maxCenterX = max(minCenterX, size.width - marginX - pipWidth / 2)
        let minCenterY = topAnchor + pipHeight / 2
        let maxCenterY = max(minCenterY, clampedBottom + pipHeight / 2)

        let center = CGPoint(
            x: rubberBandClamp(rawCenterX, min: minCenterX, max: maxCenterX),
            y: rubberBandClamp(rawCenterY, min: minCenterY, max: maxCenterY)
        )

        return LiveKit.SwiftUIVideoView(track, layoutMode: .fill, mirrorMode: .mirror)
            .frame(width: pipWidth, height: pipHeight)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(isDraggingLocalPip ? 0.48 : 0.28), lineWidth: 1)
            )
            .scaleEffect(isDraggingLocalPip ? 1.04 : 1.0)
            .shadow(color: .black.opacity(isDraggingLocalPip ? 0.52 : 0.40), radius: isDraggingLocalPip ? 20 : 14, y: isDraggingLocalPip ? 10 : 6)
            .animation(.interactiveSpring(response: 0.20, dampingFraction: 0.82), value: isDraggingLocalPip)
            .position(center)
            .transaction { transaction in
                if isDraggingLocalPip {
                    transaction.animation = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("callFullScreenStage"))
                    .onChanged { value in
                        if !isDraggingLocalPip {
                            isDraggingLocalPip = true
                            localPipDragOrigin = value.translation
                        }
                        localPipDrag = CGSize(
                            width: value.translation.width - localPipDragOrigin.width,
                            height: value.translation.height - localPipDragOrigin.height
                        )
                    }
                    .onEnded { value in
                        let effectiveW = value.translation.width - localPipDragOrigin.width
                        let effectiveH = value.translation.height - localPipDragOrigin.height
                        let predictedW = value.predictedEndTranslation.width - localPipDragOrigin.width
                        let predictedH = value.predictedEndTranslation.height - localPipDragOrigin.height
                        let predictedX = baseOrigin.x + pipWidth / 2 + effectiveW * 0.4 + predictedW * 0.6
                        let predictedY = baseOrigin.y + pipHeight / 2 + effectiveH * 0.4 + predictedH * 0.6
                        let isLeft = predictedX < size.width / 2
                        let isTop = predictedY < size.height / 2
                        callTriggerEdgeSnapHaptic()
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                            switch (isTop, isLeft) {
                            case (true, true): localPipCorner = .topLeading
                            case (true, false): localPipCorner = .topTrailing
                            case (false, true): localPipCorner = .bottomLeading
                            case (false, false): localPipCorner = .bottomTrailing
                            }
                            localPipDrag = .zero
                            localPipDragOrigin = .zero
                            isDraggingLocalPip = false
                        }
                    }
            )
    }

    // MARK: Video Upgrade Prompt Card

    private func videoUpgradePromptCard(_ prompt: PendingMediaUpgradePrompt) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "video.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("对方邀请开启视频")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text("接受后将同时打开你的摄像头")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button {
                    callManager.respondToVideoUpgrade(accept: false)
                } label: {
                    Text("拒绝")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
                .buttonStyle(CallTactileButtonStyle())

                Button {
                    callManager.respondToVideoUpgrade(accept: true)
                } label: {
                    Text("开启")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.green.opacity(0.92), in: Capsule())
                }
                .buttonStyle(CallTactileButtonStyle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .callGlassRoundedRect(cornerRadius: 22)
    }

    // MARK: Bottom Control Dock

    @ViewBuilder
    private var bottomControlDock: some View {
        if state.phase == .incomingRinging {
            incomingCallActions
        } else {
            #if os(macOS)
            macActiveCallDock
            #else
            iosActiveCallDock
            #endif
        }
    }

    private var incomingCallActions: some View {
        HStack(spacing: 84) {
            CallRoundActionButton(
                icon: "phone.down.fill",
                title: "拒绝",
                style: .destructive,
                size: 70,
                accessibilityID: "im.call.reject"
            ) {
                callManager.rejectIncomingCall()
            }

            CallRoundActionButton(
                icon: state.currentKind.isVideo ? "video.fill" : "phone.fill",
                title: "接听",
                style: .accept,
                size: 70,
                accessibilityID: "im.call.accept"
            ) {
                callManager.acceptIncomingCall()
            }
        }
        .padding(.bottom, 10)
    }

    #if os(iOS)
    private var iosActiveCallDock: some View {
        let buttonCount = state.currentKind.isVideo ? 4 : (state.phase == .active ? 3 : 2)
        let rowSpacing: CGFloat = buttonCount == 2 ? 48 : (buttonCount == 3 ? 30 : 18)
        let buttonSize: CGFloat = buttonCount >= 4 ? 58 : 64

        return VStack(spacing: 30) {
            HStack(spacing: rowSpacing) {
                CallRoundActionButton(
                    icon: state.isMuted ? "mic.slash.fill" : "mic.fill",
                    title: state.isMuted ? "已静音" : "静音",
                    style: state.isMuted ? .activeInverted : .glass,
                    size: buttonSize,
                    accessibilityID: "im.call.mute"
                ) {
                    callManager.toggleMute()
                }

                CallRoundActionButton(
                    icon: state.isSpeakerEnabled ? "speaker.wave.3.fill" : "speaker.wave.1.fill",
                    title: state.isSpeakerEnabled ? "扬声器" : "听筒",
                    style: state.isSpeakerEnabled ? .activeInverted : .glass,
                    size: buttonSize,
                    accessibilityID: "im.call.speaker"
                ) {
                    callManager.toggleSpeaker()
                }

                if state.currentKind.isVideo {
                    CallRoundActionButton(
                        icon: state.isCameraEnabled ? "video.fill" : "video.slash.fill",
                        title: state.isCameraEnabled ? "摄像头" : "已关闭",
                        style: state.isCameraEnabled ? .glass : .activeInverted,
                        size: buttonSize,
                        accessibilityID: "im.call.camera"
                    ) {
                        callManager.toggleCamera()
                    }

                    CallRoundActionButton(
                        icon: "phone.fill",
                        title: "切语音",
                        style: .glass,
                        size: buttonSize,
                        accessibilityID: "im.call.downgrade"
                    ) {
                        callManager.downgradeToAudio()
                    }
                } else if state.phase == .active {
                    CallRoundActionButton(
                        icon: "video.fill",
                        title: state.isAwaitingUpgradeResponse ? "等待中" : "切视频",
                        style: state.isAwaitingUpgradeResponse ? .activeInverted : .glass,
                        size: buttonSize,
                        accessibilityID: "im.call.upgrade"
                    ) {
                        callManager.requestUpgradeToVideo()
                    }
                }
            }

            CallRoundActionButton(
                icon: "phone.down.fill",
                title: state.phase == .outgoingRinging ? "取消" : "挂断",
                style: .destructive,
                size: 68,
                showsLabel: false,
                accessibilityID: "im.call.hangup"
            ) {
                callManager.hangupOrCancel()
            }
        }
        .padding(.bottom, 8)
    }
    #endif

    #if os(macOS)
    /// macOS 桌面端 FaceTime 风格单行悬浮玻璃控制坞。
    private var macActiveCallDock: some View {
        HStack(spacing: 16) {
            CallRoundActionButton(
                icon: state.isMuted ? "mic.slash.fill" : "mic.fill",
                title: state.isMuted ? "已静音" : "静音",
                style: state.isMuted ? .activeInverted : .glass,
                size: 50,
                accessibilityID: "im.call.mute"
            ) {
                callManager.toggleMute()
            }

            if state.currentKind.isVideo {
                CallRoundActionButton(
                    icon: state.isCameraEnabled ? "video.fill" : "video.slash.fill",
                    title: state.isCameraEnabled ? "摄像头" : "已关闭",
                    style: state.isCameraEnabled ? .glass : .activeInverted,
                    size: 50,
                    accessibilityID: "im.call.camera"
                ) {
                    callManager.toggleCamera()
                }

                CallRoundActionButton(
                    icon: "phone.fill",
                    title: "切语音",
                    style: .glass,
                    size: 50,
                    accessibilityID: "im.call.downgrade"
                ) {
                    callManager.downgradeToAudio()
                }
            } else if state.phase == .active {
                CallRoundActionButton(
                    icon: "video.fill",
                    title: state.isAwaitingUpgradeResponse ? "等待中" : "切视频",
                    style: state.isAwaitingUpgradeResponse ? .activeInverted : .glass,
                    size: 50,
                    accessibilityID: "im.call.upgrade"
                ) {
                    callManager.requestUpgradeToVideo()
                }
            }

            Divider()
                .frame(height: 30)
                .overlay(Color.white.opacity(0.22))
                .padding(.horizontal, 2)

            CallRoundActionButton(
                icon: "phone.down.fill",
                title: state.phase == .outgoingRinging ? "取消" : "挂断",
                style: .destructive,
                size: 50,
                accessibilityID: "im.call.hangup"
            ) {
                callManager.hangupOrCancel()
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .callGlassRoundedRect(cornerRadius: 30)
    }
    #endif
}

// MARK: - Draggable Floating Mini-Window (Liquid Glass Pill / Video Card)

private enum CallHorizontalEdge {
    case leading, trailing
}

private struct CallFloatingMiniWindow: View {
    let callManager: AppCallManager
    let peerName: String
    let peerAvatar: SendableImage?

    @State private var dockedEdge: CallHorizontalEdge = .trailing
    @State private var normalizedY: CGFloat = 0.08
    @State private var dragStartCenter: CGPoint?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragOrigin: CGSize = .zero
    @State private var isDragging = false
    @State private var isCollapsed = false
    @State private var isHovering = false
    @State private var collapseTask: Task<Void, Never>?

    private var state: CallSessionUIState { callManager.uiState }
    private var isVideoCard: Bool {
        state.currentKind.isVideo && callManager.remoteVideoTrack != nil
    }
    private var isVoiceCollapsed: Bool {
        !isVideoCard && isCollapsed && !isDragging && !isHovering
    }

    /// 固定各形态尺寸，避免拖动时计时刷新引起布局重测抖动。
    private var currentCardSize: CGSize {
        if isVideoCard {
            return CGSize(width: 100, height: 144)
        }
        return isVoiceCollapsed
            ? CGSize(width: 84, height: 40)
            : CGSize(width: 196, height: 48)
    }

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.size
            let cardSize = currentCardSize
            let edgeMargin: CGFloat = isVoiceCollapsed ? 0 : 12
            #if os(macOS)
            let topInset = max(62, proxy.safeAreaInsets.top + 12)
            #else
            let topInset = max(14, proxy.safeAreaInsets.top + 10)
            #endif
            let bottomInset = max(20, proxy.safeAreaInsets.bottom + 14)

            let halfW = cardSize.width / 2
            let halfH = cardSize.height / 2
            let minX = edgeMargin + halfW
            let maxX = max(minX, container.width - edgeMargin - halfW)
            let minY = topInset + halfH
            let maxY = max(minY, container.height - bottomInset - halfH)

            let dockedX: CGFloat = (dockedEdge == .leading) ? minX : maxX
            let dockedY: CGFloat = minY + (maxY - minY) * min(max(normalizedY, 0), 1)

            // 拖动时锁定起步瞬间中心点，防止收缩态展开成胶囊时中心横移跳动
            let anchorX = dragStartCenter?.x ?? dockedX
            let anchorY = dragStartCenter?.y ?? dockedY
            let dragMinX = 12 + halfW
            let dragMaxX = max(dragMinX, container.width - 12 - halfW)
            let currentX = isDragging
                ? rubberBandClamp(anchorX + dragTranslation.width, min: dragMinX, max: dragMaxX)
                : dockedX
            let currentY = isDragging
                ? rubberBandClamp(anchorY + dragTranslation.height, min: minY, max: maxY)
                : dockedY

            floatingCard
                .frame(width: cardSize.width, height: cardSize.height)
                .scaleEffect(isDragging ? 1.04 : 1.0)
                .shadow(
                    color: .black.opacity(isDragging ? 0.42 : (isVoiceCollapsed ? 0.22 : 0.28)),
                    radius: isDragging ? 20 : (isVoiceCollapsed ? 10 : 14),
                    y: isDragging ? 9 : 5
                )
                .position(x: currentX, y: currentY)
                .transaction { transaction in
                    // 拖动期间关闭位置隐式动画，确保严格 1:1 零延迟跟手
                    if isDragging {
                        transaction.animation = nil
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 2, coordinateSpace: .named("callFloatingStage"))
                        .onChanged { value in
                            if !isDragging {
                                collapseTask?.cancel()
                                collapseTask = nil
                                dragStartCenter = CGPoint(x: dockedX, y: dockedY)
                                dragOrigin = value.translation
                                isDragging = true
                                if isCollapsed {
                                    isCollapsed = false
                                }
                            }
                            dragTranslation = CGSize(
                                width: value.translation.width - dragOrigin.width,
                                height: value.translation.height - dragOrigin.height
                            )
                        }
                        .onEnded { value in
                            let start = dragStartCenter ?? CGPoint(x: dockedX, y: dockedY)
                            let effectiveW = value.translation.width - dragOrigin.width
                            let effectiveH = value.translation.height - dragOrigin.height
                            let predictedW = value.predictedEndTranslation.width - dragOrigin.width
                            let predictedH = value.predictedEndTranslation.height - dragOrigin.height

                            let endX = start.x + effectiveW
                            let predictedX = start.x + predictedW * 0.55
                            let targetEdge: CallHorizontalEdge = ((endX * 0.4 + predictedX * 0.6) < container.width / 2)
                                ? .leading
                                : .trailing

                            let rawEndY = start.y + effectiveH
                            let inertialDeltaY = (predictedH - effectiveH) * 0.28
                            let targetY = min(max(rawEndY + inertialDeltaY, minY), maxY)
                            let spanY = max(1, maxY - minY)
                            let targetNormalizedY = (targetY - minY) / spanY

                            callTriggerEdgeSnapHaptic()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                                dockedEdge = targetEdge
                                normalizedY = targetNormalizedY
                                dragStartCenter = nil
                                dragTranslation = .zero
                                dragOrigin = .zero
                                isDragging = false
                            }
                            scheduleAutoCollapse()
                        }
                )
                #if os(macOS)
                .onHover { hovering in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        isHovering = hovering
                    }
                    if hovering {
                        collapseTask?.cancel()
                        collapseTask = nil
                    } else {
                        scheduleAutoCollapse()
                    }
                }
                #endif
                .accessibilityLabel("恢复通话界面")
                .accessibilityIdentifier("im.call.floating")
        }
        .coordinateSpace(name: "callFloatingStage")
        .environment(\.colorScheme, .dark)
        .onAppear {
            scheduleAutoCollapse()
        }
        .onDisappear {
            collapseTask?.cancel()
            collapseTask = nil
        }
    }

    private func scheduleAutoCollapse() {
        collapseTask?.cancel()
        guard !isVideoCard else { return }
        collapseTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, !isDragging, !isHovering else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                isCollapsed = true
            }
        }
    }

    @ViewBuilder
    private var floatingCard: some View {
        if isVideoCard, let remoteTrack = callManager.remoteVideoTrack {
            ZStack(alignment: .bottom) {
                LiveKit.SwiftUIVideoView(remoteTrack, layoutMode: .fill, mirrorMode: .off)
                HStack(spacing: 5) {
                    CallLiveDot(isActive: state.phase == .active, isWarning: state.isNetworkPoor)
                    Text(callManager.formattedDuration)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(.bottom, 7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(.white.opacity(isDragging ? 0.46 : 0.28), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onTapGesture {
                callManager.setMinimized(false)
            }
        } else if isVoiceCollapsed {
            // 贴边静置收缩态：紧贴左/右边缘的紧凑半圆角耳标，不遮挡聊天内容，点击即刻回到全屏
            let tabShape = UnevenRoundedRectangle(
                cornerRadii: dockedEdge == .trailing
                    ? RectangleCornerRadii(topLeading: 20, bottomLeading: 20, bottomTrailing: 0, topTrailing: 0)
                    : RectangleCornerRadii(topLeading: 0, bottomLeading: 0, bottomTrailing: 20, topTrailing: 20),
                style: .continuous
            )
            HStack(spacing: 6) {
                if dockedEdge == .trailing {
                    collapsedAvatarWithDot
                    Text(state.phase == .active ? callManager.formattedDuration : "通话")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                } else {
                    Text(state.phase == .active ? callManager.formattedDuration : "通话")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                    collapsedAvatarWithDot
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(white: 0.12).opacity(0.86), in: tabShape)
            .overlay(tabShape.stroke(Color.white.opacity(0.18), lineWidth: 0.75))
            .contentShape(tabShape)
            .onTapGesture {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                    isCollapsed = false
                }
                scheduleAutoCollapse()
            }
        } else {
            // 展开态悬浮玻璃横条胶囊 + 快捷挂断
            HStack(spacing: 10) {
                CallSquircleAvatar(image: peerAvatar, title: peerName, size: 32)
                    .overlay(alignment: .bottomTrailing) {
                        CallLiveDot(isActive: state.phase == .active, isWarning: state.isNetworkPoor)
                            .padding(2)
                            .background(Color(white: 0.14), in: Circle())
                            .offset(x: 2, y: 2)
                    }

                VStack(alignment: .leading, spacing: 1) {
                    Text(peerName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(state.phase == .active ? callManager.formattedDuration : "连接中…")
                        .font(.caption2.monospacedDigit().weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    callManager.hangupOrCancel()
                } label: {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Color.red.opacity(0.92), in: Circle())
                }
                .buttonStyle(CallTactileButtonStyle())
                .accessibilityLabel("挂断通话")
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(white: 0.12).opacity(0.84), in: Capsule())
            .callGlassCapsule()
            .contentShape(Capsule())
            .onTapGesture {
                callManager.setMinimized(false)
            }
        }
    }

    private var collapsedAvatarWithDot: some View {
        CallSquircleAvatar(image: peerAvatar, title: peerName, size: 24)
            .overlay(alignment: .bottomTrailing) {
                CallLiveDot(isActive: state.phase == .active, isWarning: state.isNetworkPoor)
                    .padding(1.5)
                    .background(Color(white: 0.14), in: Circle())
                    .offset(x: 2, y: 2)
            }
    }
}

/// 越界拖动时的柔和橡皮筋阻尼，避免小窗被生硬卡死或拖出屏幕。
private func rubberBandClamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
    if value < lower {
        return lower - (lower - value) * 0.25
    }
    if value > upper {
        return upper + (value - upper) * 0.25
    }
    return value
}

@MainActor
private func callTriggerEdgeSnapHaptic() {
    #if os(iOS)
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
    #endif
}

// MARK: - Reusable Call Design System Components

private enum CallScreenCorner {
    case topLeading, topTrailing, bottomLeading, bottomTrailing
}

private enum CallButtonVisualStyle {
    case glass
    case activeInverted
    case destructive
    case accept
}

private struct CallRoundActionButton: View {
    let icon: String
    let title: String
    let style: CallButtonVisualStyle
    var size: CGFloat = 56
    var showsLabel: Bool = true
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                buttonDisc
                if showsLabel {
                    Text(title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(CallTactileButtonStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private var buttonDisc: some View {
        let iconView = Image(systemName: icon)
            .font(.system(size: size * 0.36, weight: .semibold))
            .frame(width: size, height: size)

        switch style {
        case .glass:
            iconView
                .foregroundStyle(.white)
                .callGlassCircle()
        case .activeInverted:
            iconView
                .foregroundStyle(Color(white: 0.10))
                .background(Color.white.opacity(0.96), in: Circle())
                .shadow(color: .white.opacity(0.18), radius: 8, y: 2)
        case .destructive:
            iconView
                .foregroundStyle(.white)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.98, green: 0.28, blue: 0.26), Color(red: 0.85, green: 0.16, blue: 0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Circle()
                )
                .shadow(color: Color.red.opacity(0.42), radius: 14, y: 6)
        case .accept:
            iconView
                .foregroundStyle(.white)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.24, green: 0.84, blue: 0.44), Color(red: 0.14, green: 0.70, blue: 0.34)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    in: Circle()
                )
                .shadow(color: Color.green.opacity(0.42), radius: 14, y: 6)
        }
    }
}

private struct CallTactileButtonStyle: ButtonStyle {
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : (isHovering ? 1.03 : 1.0))
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: isHovering)
            #if os(macOS)
            .onHover { isHovering = $0 }
            #endif
    }
}

private struct CallSquircleAvatar: View {
    let image: SendableImage?
    let title: String
    let size: CGFloat

    var body: some View {
        let radius = size * 0.30
        ZStack {
            if let image {
                Image(platformImage: image.image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [Color(white: 0.28), Color(white: 0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(String(title.prefix(1)).uppercased())
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(.white.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct CallPulseHalo: View {
    let size: CGFloat
    @State private var expanded = false

    var body: some View {
        let radius = size * 0.32
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.white.opacity(expanded ? 0.0 : 0.24), lineWidth: 1.5)
                .frame(width: size, height: size)
                .scaleEffect(expanded ? 1.48 : 1.08)

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.white.opacity(expanded ? 0.04 : 0.16), lineWidth: 1)
                .frame(width: size, height: size)
                .scaleEffect(expanded ? 1.26 : 1.02)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
                expanded = true
            }
        }
        .allowsHitTesting(false)
    }
}

private struct CallLiveDot: View {
    let isActive: Bool
    let isWarning: Bool

    var body: some View {
        Circle()
            .fill(isWarning ? Color.orange : (isActive ? Color(red: 0.25, green: 0.86, blue: 0.46) : Color.white.opacity(0.6)))
            .frame(width: 7, height: 7)
    }
}

private struct CallStatusPill: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint.opacity(0.94))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .callGlassCapsule()
    }
}

private struct CallFloatingToast: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "phone.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(white: 0.14).opacity(0.88), in: Capsule())
        .callGlassCapsule()
        .shadow(color: .black.opacity(0.26), radius: 12, y: 6)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Liquid Glass Surface Helpers (iOS 26 / macOS 26 with Material Fallback)

private extension View {
    @ViewBuilder
    func callGlassCircle() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self.glassEffect(.clear.interactive(), in: Circle())
        } else {
            self
                .background(Color.white.opacity(0.14), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    func callGlassCapsule() -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            self
                .background(Color.black.opacity(0.28), in: Capsule())
                .glassEffect(.clear, in: Capsule())
        } else {
            self
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    func callGlassRoundedRect(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, macOS 26.0, *) {
            self
                .background(Color.black.opacity(0.32), in: shape)
                .glassEffect(.clear, in: shape)
        } else {
            self
                .background(Color.black.opacity(0.48), in: shape)
                .overlay(shape.stroke(.white.opacity(0.16), lineWidth: 0.75))
        }
    }
}
