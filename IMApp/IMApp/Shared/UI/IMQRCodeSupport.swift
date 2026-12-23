import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import IMClientKit
import IMCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import Vision
#if canImport(UIKit)
import UIKit
import VisionKit
#endif

// MARK: - Payload Parsing & URL Builder

/// 客户端统一二维码与深链接载荷：自动区分「添加好友」与「加入群聊」。
enum IMQRCodePayload: Equatable, Sendable {
    case addFriend(handle: String)
    case groupInvite(rawValue: String)

    /// 生成个人好友名片深链接：`iim://add-friend?handle=<canonical>`。
    static func addFriendURL(handle: String) -> URL? {
        let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let canonical = try? PublicHandle(trimmed) else { return nil }
        var components = URLComponents()
        components.scheme = "iim"
        components.host = "add-friend"
        components.queryItems = [.init(name: "handle", value: canonical.rawValue)]
        return components.url
    }

    static func parse(url: URL) -> IMQRCodePayload? {
        parse(url.absoluteString)
    }

    static func parse(_ raw: String) -> IMQRCodePayload? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed), url.scheme?.lowercased() == "iim" {
            let host = url.host?.lowercased()
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

            if host == "add-friend" || host == "user" {
                if let value = queryItems.first(where: { $0.name == "handle" })?.value,
                   let canonical = try? PublicHandle(value) {
                    return .addFriend(handle: canonical.rawValue)
                }
                let pathCandidate = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if !pathCandidate.isEmpty, let canonical = try? PublicHandle(pathCandidate) {
                    return .addFriend(handle: canonical.rawValue)
                }
                return nil
            }

            if host == "group-invite" {
                if let token = queryItems.first(where: { $0.name == "token" })?.value,
                   (try? GroupInviteSecret(token)) != nil {
                    return .groupInvite(rawValue: trimmed)
                }
                return nil
            }
        }

        if (try? GroupInviteSecret(trimmed)) != nil {
            return .groupInvite(rawValue: trimmed)
        }

        return nil
    }
}

// MARK: - QR Image Generator & Vision Detector

enum IMQRCodeGenerator {
    static func generateImage(for value: String, scale: CGFloat = 10) -> PlatformImage? {
        guard !value.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        filter.correctionLevel = "M"
        guard let rawOutput = filter.outputImage else { return nil }
        let scaled = rawOutput.transformed(by: .init(scaleX: scale, y: scale))
        let margin = scale * 2
        let paddedRect = scaled.extent.insetBy(dx: -margin, dy: -margin)
        let background = CIImage(color: .white).cropped(to: paddedRect)
        let composed = scaled.composited(over: background)
        let context = CIContext()
        guard let cgImage = context.createCGImage(composed, from: paddedRect) else {
            return nil
        }
        return PlatformImage.from(cgImage: cgImage)
    }
}

enum IMQRCodeImageDetector {
    /// 使用 Vision 与 CoreImage 联合在后台线程解析图片字节中的首个二维码内容（全平台通用）。
    static func detectFirstQRCode(in data: Data) async -> String? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return nil
            }
            if let visionResult = detectWithVision(cgImage: cgImage) {
                return visionResult
            }
            return detectWithCoreImage(cgImage: cgImage)
        }.value
    }

    private static func detectWithVision(cgImage: CGImage) -> String? {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        return request.results?
            .compactMap(\.payloadStringValue)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    private static func detectWithCoreImage(cgImage: CGImage) -> String? {
        let ciImage = CIImage(cgImage: cgImage)
        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: CIContext(),
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        let features = detector?.features(in: ciImage) ?? []
        return features
            .compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

// MARK: - My Personal QR Card Sheet

/// 个人名片二维码弹窗：支持展示、一键复制公开账号、分享名片以及快捷进入「扫一扫」。
struct MyQRCodeSheet: View {
    let displayName: String
    let handle: String
    let avatarKey: ProfileViewLookupKey?
    let avatar: AvatarReference?
    var onOpenScanner: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var didCopyHandle = false
    @State private var copyResetTask: Task<Void, Never>?

    private var formattedHandle: String {
        let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed.hasPrefix("@") ? trimmed : "@\(trimmed)"
    }

    private var shareURL: URL? {
        IMQRCodePayload.addFriendURL(handle: handle)
    }

    private var qrImage: PlatformImage? {
        guard let url = shareURL else { return nil }
        return IMQRCodeGenerator.generateImage(for: url.absoluteString, scale: 12)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    qrCard
                    actionBar
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 28)
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
            }
            .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
            .platformSheetHeader("我的二维码") {
                Button("关闭") { dismiss() }
                    .accessibilityIdentifier("im.my-qr.close")
            } trailing: {
                if let onOpenScanner {
                    Button {
                        dismiss()
                        onOpenScanner()
                    } label: {
                        Label("扫一扫", systemImage: "qrcode.viewfinder")
                    }
                    .accessibilityIdentifier("im.my-qr.scan")
                } else {
                    EmptyView()
                }
            }
        }
        .platformSheetSize(.standard)
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    private var qrCard: some View {
        let cardShape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return VStack(spacing: 20) {
            HStack(spacing: 14) {
                if let avatarKey {
                    AuthorizedAvatarView(key: avatarKey, size: 54)
                        .id(avatar?.mediaID)
                } else {
                    AvatarPlaceholder(title: displayName, size: 54)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName.isEmpty ? "我的资料" : displayName)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !formattedHandle.isEmpty {
                        Text(verbatim: formattedHandle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if let qrImage {
                let frameShape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                Image(platformImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 224, height: 224)
                    .padding(18)
                    .background(Color.white, in: frameShape)
                    .overlay {
                        frameShape
                            .strokeBorder(Color.black.opacity(0.06), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.05), radius: 12, y: 4)
                    .accessibilityLabel("我的好友名片二维码")
                    .accessibilityIdentifier("im.my-qr.image")
            } else {
                ContentUnavailableView(
                    "暂未设置公开账号",
                    systemImage: "qrcode",
                    description: Text("完善公开 ID 后即可生成个人名片二维码。")
                )
                .frame(minHeight: 200)
            }

            Text("扫一扫上面的二维码，加我为好友")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(VisualStyle.surface, in: cardShape)
        .overlay {
            cardShape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.06), radius: 18, y: 8)
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            if !formattedHandle.isEmpty {
                Button {
                    PlatformClipboard.copy(formattedHandle)
                    withAnimation(.snappy(duration: 0.2)) {
                        didCopyHandle = true
                    }
                    copyResetTask?.cancel()
                    copyResetTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.8))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.2)) {
                            didCopyHandle = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: didCopyHandle ? "checkmark" : "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                        Text(didCopyHandle ? "已复制账号" : "复制账号")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(didCopyHandle ? VisualStyle.AccountIcon.security : .primary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        VisualStyle.surface,
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                            .allowsHitTesting(false)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if let qrImage {
                let shareTitle = formattedHandle.isEmpty ? "iIM 个人名片二维码" : "添加 \(displayName)（\(formattedHandle)）"
                ShareLink(
                    item: Image(platformImage: qrImage),
                    preview: SharePreview(shareTitle, image: Image(platformImage: qrImage))
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                        Text("分享二维码")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        VisualStyle.outgoing,
                        in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("im.my-qr.share")
            }
        }
    }
}

// MARK: - Unified QR Scanner Sheet (Camera + Photo Library + macOS Drop/File)

/// 统一扫一扫界面：
/// - iOS / iPadOS：支持实时摄像头扫码（VisionKit）与相册选图识码（Vision）；
/// - macOS：支持相册选图、选取本地图片文件、拖拽图片识别与粘贴链接识别。
struct UnifiedQRScannerSheet: View {
    /// 当识别到二维码文本时回调；返回非空错误文案将在当前页展示并允许继续扫描，返回 `nil` 表示已接管处理。
    let onDetectedCode: @MainActor (String) -> String?
    var onOpenMyQRCode: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isDecodingImage = false
    @State private var feedbackMessage: String?
    @State private var lastRejectedCode: String?
    @State private var isScannerPaused = false
    #if os(macOS)
    @State private var isImportingFile = false
    @State private var isDropTargeted = false
    @State private var manualInput = ""
    #endif

    var body: some View {
        #if canImport(UIKit)
        iOSBody
        #else
        macOSBody
        #endif
    }

    // MARK: - iOS / iPadOS Body

    #if canImport(UIKit)
    private var supportsLiveCamera: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    private var iOSBody: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if supportsLiveCamera {
                LiveQRScannerView(isPaused: isScannerPaused) { rawValue in
                    handleRecognized(rawValue, fromCamera: true)
                }
                .ignoresSafeArea()

                scannerReticleOverlay
            } else {
                cameraUnavailableView
            }

            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.ultraThinMaterial, in: Circle())
                            .environment(\.colorScheme, .dark)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭扫一扫")
                    .accessibilityIdentifier("im.qr-scanner.close")

                    Spacer()

                    Text("扫一扫")
                        .font(.headline)
                        .foregroundStyle(.white)

                    Spacer()

                    Color.clear.frame(width: 40, height: 40)
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)

                Spacer()

                if let feedbackMessage {
                    scannerFeedbackPill(feedbackMessage)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                if isDecodingImage {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text("正在识别二维码…")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.colorScheme, .dark)
                    .padding(.bottom, 16)
                }

                HStack(spacing: 24) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        ScannerBottomActionLabel(symbol: "photo.on.rectangle.angled", title: "相册")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("im.qr-scanner.album")

                    if let onOpenMyQRCode {
                        Button {
                            dismiss()
                            onOpenMyQRCode()
                        } label: {
                            ScannerBottomActionLabel(symbol: "qrcode", title: "我的二维码")
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("im.qr-scanner.my-qr")
                    }
                }
                .padding(.bottom, 34)
            }
            .animation(.snappy(duration: 0.22), value: feedbackMessage)
        }
        .preferredColorScheme(.dark)
        .onChange(of: selectedPhotoItem) { _, nextItem in
            guard let nextItem else { return }
            selectedPhotoItem = nil
            decodePhotoPickerItem(nextItem)
        }
    }

    private var scannerReticleOverlay: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.65), lineWidth: 2)
                    .frame(width: 248, height: 248)
                    .shadow(color: .black.opacity(0.35), radius: 10)
            }
            Text("对准好友名片或群邀请二维码自动识别")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.90))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.black.opacity(0.38), in: Capsule())
            Spacer()
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var cameraUnavailableView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
            Text("当前设备无法使用实时扫码")
                .font(.headline)
                .foregroundStyle(.white)
            Text("你可以点击下方「相册」，直接从图片中识别好友名片或群邀请二维码。")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.70))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
    }

    #endif

    // MARK: - macOS Body

    #if os(macOS)
    private var macOSBody: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    dropZoneCard

                    if let feedbackMessage {
                        macFeedbackBanner(feedbackMessage)
                    }

                    manualInputCard
                }
                .padding(20)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .background(PlatformSystemColors.systemGroupedBackground.ignoresSafeArea())
            .platformSheetHeader("识别二维码") {
                Button("关闭") { dismiss() }
                    .accessibilityIdentifier("im.qr-scanner.close")
            } trailing: {
                if let onOpenMyQRCode {
                    Button {
                        dismiss()
                        onOpenMyQRCode()
                    } label: {
                        Label("我的二维码", systemImage: "qrcode")
                    }
                    .accessibilityIdentifier("im.qr-scanner.my-qr")
                } else {
                    EmptyView()
                }
            }
        }
        .platformSheetSize(.standard)
        .onChange(of: selectedPhotoItem) { _, nextItem in
            guard let nextItem else { return }
            selectedPhotoItem = nil
            decodePhotoPickerItem(nextItem)
        }
        .fileImporter(
            isPresented: $isImportingFile,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            guard case let .success(urls) = result, let url = urls.first else { return }
            decodeFileURL(url)
        }
    }

    private var dropZoneCard: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(spacing: 16) {
            Image(systemName: isDecodingImage ? "sparkles" : "qrcode.viewfinder")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(isDropTargeted ? VisualStyle.AccountIcon.privacy : .primary)
                .frame(width: 68, height: 68)
                .background(
                    PlatformSystemColors.secondarySystemBackground,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )

            VStack(spacing: 4) {
                Text(isDecodingImage ? "正在识别二维码…" : "拖拽或选取二维码图片")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text("自动识别好友名片码与群邀请二维码")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if isDecodingImage {
                ProgressView()
                    .controlSize(.small)
            } else {
                HStack(spacing: 10) {
                    Button {
                        isImportingFile = true
                    } label: {
                        Label("选取图片文件", systemImage: "folder")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 40)
                            .background(VisualStyle.outgoing, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("im.qr-scanner.pick-file")

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("从照片图库选取", systemImage: "photo")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(
                                PlatformSystemColors.secondarySystemBackground,
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("im.qr-scanner.album")
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape
                .strokeBorder(
                    isDropTargeted ? VisualStyle.AccountIcon.privacy : VisualStyle.separator,
                    style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: isDropTargeted ? [6, 4] : [])
                )
                .allowsHitTesting(false)
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
    }

    private var manualInputCard: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let fieldShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let trimmed = manualInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 10) {
            Text("或粘贴二维码链接")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            HStack(spacing: 8) {
                TextField("粘贴 iim:// 链接或群邀请令牌", text: $manualInput)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .onSubmit {
                        if !trimmed.isEmpty {
                            handleRecognized(trimmed, fromCamera: false)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background(PlatformSystemColors.secondarySystemBackground, in: fieldShape)

                Button("识别") {
                    handleRecognized(trimmed, fromCamera: false)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(trimmed.isEmpty ? Color.secondary : Color.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background(
                    trimmed.isEmpty ? PlatformSystemColors.secondarySystemBackground : VisualStyle.outgoing,
                    in: fieldShape
                )
                .buttonStyle(.plain)
                .disabled(trimmed.isEmpty)
            }
        }
        .padding(16)
        .background(VisualStyle.surface, in: shape)
        .overlay {
            shape
                .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func macFeedbackBanner(_ message: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.10), in: shape)
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        if let fileProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) {
            fileProvider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let resolvedURL: URL? = if let data = item as? Data {
                    URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    item as? URL
                }
                guard let resolvedURL else { return }
                Task { @MainActor in
                    decodeFileURL(resolvedURL)
                }
            }
            return true
        }
        if let imageProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) {
            imageProvider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task { @MainActor in
                    await decodeImageData(data)
                }
            }
            return true
        }
        return false
    }

    private func decodeFileURL(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            feedbackMessage = "无法读取所选图片文件。"
            return
        }
        Task { @MainActor in
            await decodeImageData(data)
        }
    }
    #endif

    // MARK: - Shared Recognition Logic

    private func scannerFeedbackPill(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .environment(\.colorScheme, .dark)
    }

    private func decodePhotoPickerItem(_ item: PhotosPickerItem) {
        isDecodingImage = true
        feedbackMessage = nil
        Task { @MainActor in
            defer { isDecodingImage = false }
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                feedbackMessage = "无法读取所选图片，请重试。"
                return
            }
            await decodeImageData(data)
        }
    }

    private func decodeImageData(_ data: Data) async {
        isDecodingImage = true
        feedbackMessage = nil
        let decoded = await IMQRCodeImageDetector.detectFirstQRCode(in: data)
        isDecodingImage = false
        guard let decoded else {
            feedbackMessage = "未在图片中检测到二维码。"
            return
        }
        handleRecognized(decoded, fromCamera: false)
    }

    private func handleRecognized(_ value: String, fromCamera: Bool) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if fromCamera && lastRejectedCode == trimmed { return }

        if let error = onDetectedCode(trimmed) {
            lastRejectedCode = trimmed
            feedbackMessage = error
        } else {
            isScannerPaused = true
            feedbackMessage = nil
            dismiss()
        }
    }
}

#if canImport(UIKit)
private struct ScannerBottomActionLabel: View {
    let symbol: String
    let title: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(.white.opacity(0.22), lineWidth: 0.75)
                }
                .environment(\.colorScheme, .dark)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}

/// 使用 VisionKit 实时识别二维码的底层视图包装。
private struct LiveQRScannerView: UIViewControllerRepresentable {
    let isPaused: Bool
    let found: @MainActor (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(found: found)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        try? controller.startScanning()
        return controller
    }

    func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {
        context.coordinator.found = found
        if isPaused {
            uiViewController.stopScanning()
        } else if !uiViewController.isScanning {
            try? uiViewController.startScanning()
        }
    }

    static func dismantleUIViewController(_ uiViewController: DataScannerViewController, coordinator: Coordinator) {
        uiViewController.stopScanning()
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var found: @MainActor (String) -> Void
        init(found: @escaping @MainActor (String) -> Void) {
            self.found = found
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .barcode(let barcode) = item, let value = barcode.payloadStringValue {
                found(value)
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard let item = addedItems.first,
                  case .barcode(let barcode) = item,
                  let value = barcode.payloadStringValue else { return }
            found(value)
        }
    }
}
#endif
