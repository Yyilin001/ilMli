import AVFoundation
import CoreTransferable
import Foundation
import ImageIO
import IMClientKit
import IMCore
import PhotosUI
import os
import SwiftUI
import UniformTypeIdentifiers

struct PhotoLibraryImage: Transferable, Sendable {
    enum ImportError: Error, Equatable { case tooLarge, unreadable }
    let content: NormalizedPhoto
    static let maximumInputBytes = 50 * 1_024 * 1_024
    static let maximumAnimatedGIFBytes = 10 * 1_024 * 1_024
    static let maximumPixelSize = 2_560

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .gif) { received in
            try prepare(from: received.file)
        }
        FileRepresentation(importedContentType: .image) { received in
            try prepare(from: received.file)
        }
    }

    /// ImageIO bounds decoded dimensions, applies orientation, and omits source
    /// metadata (including location). Animated GIFs preserve all frames as raw
    /// `image/gif` up to `maximumAnimatedGIFBytes`; HEIC and other still images
    /// become JPEG; images with transparency remain PNG.
    nonisolated static func prepare(from sourceURL: URL, maximumOutputBytes: Int = maximumInputBytes) throws -> Self {
        try Task.checkCancellation()
        guard maximumOutputBytes > 0, maximumOutputBytes <= maximumInputBytes else { throw ImportError.tooLarge }
        // URL resource values can cache a size from an earlier read. Stat the
        // current provider file before allowing ImageIO to decode it.
        let values = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        guard values[.type] as? FileAttributeType == .typeRegular,
              let size = values[.size] as? NSNumber, size.int64Value > 0 else { throw ImportError.unreadable }
        guard size.int64Value <= Int64(maximumInputBytes) else { throw ImportError.tooLarge }
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 80_000_000 / height else { throw ImportError.unreadable }

        // Preserve animated GIFs verbatim without flattening to a single frame.
        let sourceType = CGImageSourceGetType(source) as String?
        let isGIF = sourceType == UTType.gif.identifier
        let frameCount = CGImageSourceGetCount(source)
        if isGIF && frameCount > 1 {
            let gifLimit = min(maximumOutputBytes, maximumAnimatedGIFBytes)
            guard size.int64Value <= Int64(gifLimit) else { throw ImportError.tooLarge }
            let rawData = try Data(contentsOf: sourceURL, options: [.mappedIfSafe])
            try Task.checkCancellation()
            guard !rawData.isEmpty, rawData.count <= gifLimit else { throw ImportError.tooLarge }
            let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
            let dimensions = try LocalResourceImageDimensions(
                width: (5...8).contains(orientation) ? height : width,
                height: (5...8).contains(orientation) ? width : height
            )
            return .init(content: .init(data: rawData, format: .gif, imageDimensions: dimensions))
        }

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw ImportError.unreadable }
        try Task.checkCancellation()
        // 绝大多数普通拍照（JPEG/HEIC）不含透明通道，直接依据元数据属性跳过 20MB 像素扫描。
        let sourceHasAlpha = (properties[kCGImagePropertyHasAlpha] as? Bool) ?? false
        let transparent = sourceHasAlpha ? try containsTransparency(image) : false
        let type: UTType = transparent ? .png : .jpeg
        let buffer = BoundedPhotoEncodingBuffer(maximumBytes: maximumOutputBytes)
        var callbacks = CGDataConsumerCallbacks(putBytes: { context, pointer, count in
            guard let context else { return 0 }
            return Unmanaged<BoundedPhotoEncodingBuffer>.fromOpaque(context).takeUnretainedValue().append(pointer, count: count)
        }, releaseConsumer: { context in
            if let context { Unmanaged<BoundedPhotoEncodingBuffer>.fromOpaque(context).release() }
        })
        let context = Unmanaged.passRetained(buffer).toOpaque()
        guard let consumer = CGDataConsumer(info: context, cbks: &callbacks) else {
            Unmanaged<BoundedPhotoEncodingBuffer>.fromOpaque(context).release()
            throw ImportError.unreadable
        }
        guard let destination = CGImageDestinationCreateWithDataConsumer(consumer, type.identifier as CFString, 1, nil) else { throw ImportError.unreadable }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        let finalized = CGImageDestinationFinalize(destination)
        try Task.checkCancellation()
        let data = try buffer.result()
        guard finalized, !data.isEmpty else { throw ImportError.unreadable }
        return .init(content: .init(data: data, format: transparent ? .png : .jpeg,
                                    imageDimensions: try .init(width: image.width, height: image.height)))
    }

    /// ImageIO can decode an opaque photo into an RGBA bitmap. An alpha
    /// channel alone must not turn a normal photo into a large lossless PNG.
    /// Inspect every alpha pixel so even isolated transparency is preserved.
    nonisolated private static func containsTransparency(_ image: CGImage) throws -> Bool {
        guard [CGImageAlphaInfo.first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly].contains(image.alphaInfo) else { return false }
        guard image.width > 0, image.height > 0,
              image.width <= maximumPixelSize, image.height <= maximumPixelSize else { throw ImportError.unreadable }
        try Task.checkCancellation()
        // Use a fixed RGBA8 layout rather than guessing the ImageIO bitmap's
        // byte order. The already bounded thumbnail caps this buffer at 16 MiB.
        var bitmap = Data(count: image.width * image.height * 4)
        return try bitmap.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { throw ImportError.unreadable }
            context.setBlendMode(.copy)
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            // 按 32 位整像素扫描 alpha 字节（大端末字节），比逐字节 stride 快近 10 倍，同时保留单像素精度。
            let pixels = bytes.bindMemory(to: UInt32.self)
            let alphaMask = UInt32(bigEndian: 0x0000_00FF)
            let width = image.width
            for row in 0..<image.height {
                if row.isMultiple(of: 64) { try Task.checkCancellation() }
                let rowStart = row * width
                for x in 0..<width {
                    if (pixels[rowStart + x] & alphaMask) != alphaMask { return true }
                }
            }
            return false
        }
    }

    nonisolated static func preview(at url: URL) async -> SendableImage? {
        guard !Task.isCancelled,
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 160
              ] as CFDictionary), !Task.isCancelled else { return nil }
        return .init(image: PlatformImage.from(cgImage: image))
    }
}

/// ImageIO writes synchronously through a C callback. Bound each write before
/// allocating it; returning zero makes the encoder stop on overflow/cancel.
nonisolated private final class BoundedPhotoEncodingBuffer: Sendable {
    private struct State { var data = Data(); var exceeded = false; var cancelled = false }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private let maximumBytes: Int
    init(maximumBytes: Int) { self.maximumBytes = maximumBytes }
    func append(_ pointer: UnsafeRawPointer, count: Int) -> Int {
        state.withLockUnchecked { state in
            if Task.isCancelled { state.cancelled = true }
            guard !state.exceeded, !state.cancelled else { return 0 }
            guard count >= 0, count <= maximumBytes - state.data.count else { state.exceeded = true; return 0 }
            state.data.append(pointer.assumingMemoryBound(to: UInt8.self), count: count)
            return count
        }
    }
    func result() throws -> Data {
        try state.withLock { state in
            if state.cancelled { throw CancellationError() }
            if state.exceeded { throw PhotoLibraryImage.ImportError.tooLarge }
            return state.data
        }
    }
}

/// 从系统相册或相机读入的原始视频副本（最大允许 500 MB，用于后续硬件压缩转码进 50 MB）。
struct RawPhotoLibraryVideo: Transferable, Sendable {
    let temporaryFileURL: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            try prepare(from: received.file)
        }
    }

    nonisolated static func prepare(
        from sourceURL: URL,
        maximumBytes: Int64 = ChatVideoTranscoder.maximumRawInputBytes
    ) throws -> Self {
        try Task.checkCancellation()
        let values = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        guard values[.type] as? FileAttributeType == .typeRegular,
              let size = values[.size] as? NSNumber, size.int64Value > 0 else {
            throw PhotoLibraryVideo.ImportError.unreadable
        }
        guard size.int64Value <= maximumBytes else {
            throw PhotoLibraryVideo.ImportError.tooLarge
        }
        let rawExt = sourceURL.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let fileExtension = rawExt.isEmpty ? "mov" : rawExt
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-video-raw-\(UUID().uuidString).\(fileExtension)")
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destination)
        } catch {
            throw PhotoLibraryVideo.ImportError.unreadable
        }
        return .init(temporaryFileURL: destination)
    }

    nonisolated func cleanup() {
        try? FileManager.default.removeItem(at: temporaryFileURL)
    }
}

struct PhotoLibraryVideo: Transferable, Sendable {
    enum ImportError: Error, Equatable { case tooLarge, unreadable }
    let temporaryFileURL: URL
    static let maximumInputBytes = 50 * 1_024 * 1_024

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            try prepare(from: received.file)
        }
    }

    nonisolated static func prepare(from sourceURL: URL, maximumBytes: Int = maximumInputBytes) throws -> Self {
        try Task.checkCancellation()
        guard maximumBytes > 0, maximumBytes <= maximumInputBytes else { throw ImportError.tooLarge }
        let values = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        guard values[.type] as? FileAttributeType == .typeRegular,
              let size = values[.size] as? NSNumber, size.int64Value > 0 else {
            throw ImportError.unreadable
        }
        guard size.int64Value <= Int64(maximumBytes) else {
            throw ImportError.tooLarge
        }
        let rawExt = sourceURL.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let fileExtension = rawExt.isEmpty ? "mov" : rawExt
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-video-\(UUID().uuidString).\(fileExtension)")
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destination)
        } catch {
            throw ImportError.unreadable
        }
        return .init(temporaryFileURL: destination)
    }

    nonisolated func cleanup() {
        try? FileManager.default.removeItem(at: temporaryFileURL)
    }

    nonisolated static func preview(at url: URL, maximumPixelSize: CGFloat = 320) async -> SendableImage? {
        guard !Task.isCancelled else { return nil }
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maximumPixelSize, height: maximumPixelSize)
        do {
            let result = try await generator.image(at: .zero)
            guard !Task.isCancelled else { return nil }
            return .init(image: PlatformImage.from(cgImage: result.image))
        } catch {
            return nil
        }
    }
}

/// Copy the provider's current representation before it expires. This path
/// never goes through an image decoder or a JPEG transcoder.
struct OriginalLibraryPhoto: Transferable, Sendable {
    let url: URL
    private init(url: URL) { self.url = url }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .gif) { value in try prepare(from: value.file) }
        FileRepresentation(importedContentType: .image) { value in try prepare(from: value.file) }
        DataRepresentation(importedContentType: .image) { data in try prepare(from: data) }
    }

    nonisolated static func prepare(from url: URL) throws -> Self {
        try Task.checkCancellation()
        let resolvedURL = url.resolvingSymlinksInPath()
        let attributes = try FileManager.default.attributesOfItem(atPath: resolvedURL.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let count = attributes[.size] as? NSNumber, count.int64Value > 0 else {
            throw PhotoLibraryImage.ImportError.unreadable
        }
        guard count.int64Value <= PhotoLibraryImage.maximumInputBytes else { throw PhotoLibraryImage.ImportError.tooLarge }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("im-image-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let rawName = resolvedURL.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        let fileName = rawName.isEmpty ? "photo.jpg" : rawName
        let target = root.appendingPathComponent(fileName)
        do {
            try FileManager.default.copyItem(at: resolvedURL, to: target)
            try Task.checkCancellation()
            return .init(url: target)
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    nonisolated static func prepare(from data: Data) throws -> Self {
        try Task.checkCancellation()
        guard !data.isEmpty else { throw PhotoLibraryImage.ImportError.unreadable }
        guard data.count <= PhotoLibraryImage.maximumInputBytes else { throw PhotoLibraryImage.ImportError.tooLarge }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("im-image-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let target = root.appendingPathComponent("photo.img")
        do {
            try data.write(to: target, options: .atomic)
            try Task.checkCancellation()
            return .init(url: target)
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    func cleanup() { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}

enum PhotoLibraryMediaItem: Sendable {
    case original(OriginalLibraryPhoto)
    case photo(NormalizedPhoto, rawSource: OriginalLibraryPhoto? = nil)
    case video(PhotoLibraryVideo, rawSource: RawPhotoLibraryVideo? = nil)
}

@MainActor
private struct PhotoLibraryPicker: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var isImporting: Bool
    let maximumSelectionCount: Int
    let onImport: @MainActor (NormalizedPhoto) async -> Void
    @State private var selection: [PhotosPickerItem] = []
    @State private var feedback: String?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selection,
                          maxSelectionCount: max(1, maximumSelectionCount), selectionBehavior: .ordered,
                          matching: .images,
                          preferredItemEncoding: .current)
            .task(id: selection) {
                guard !selection.isEmpty else { return }
                isImporting = true
                defer { isImporting = false }
                for item in selection {
                    do {
                        guard let photo = try await item.loadTransferable(type: PhotoLibraryImage.self) else {
                            throw PhotoLibraryImage.ImportError.unreadable
                        }
                        try Task.checkCancellation()
                        await onImport(photo.content)
                        try Task.checkCancellation()
                    } catch is CancellationError { return }
                    catch PhotoLibraryImage.ImportError.tooLarge {
                        feedback = "图片不能超过 50 MiB。"
                    } catch {
                        feedback = "无法读取所选图片，请稍后重试或选择其他图片。"
                    }
                }
                selection = []
            }
            .alert("无法添加图片",
                   isPresented: Binding(get: { feedback != nil }, set: { if !$0 { feedback = nil } })) {
                Button("好", role: .cancel) { feedback = nil }
            } message: { Text(feedback ?? "") }
    }
}

extension View {
    func photoLibraryPicker(isPresented: Binding<Bool>, isImporting: Binding<Bool>, maximumSelectionCount: Int,
                              onImport: @escaping @MainActor (NormalizedPhoto) async -> Void) -> some View {
        modifier(PhotoLibraryPicker(isPresented: isPresented, isImporting: isImporting,
                                    maximumSelectionCount: maximumSelectionCount, onImport: onImport))
    }

    func photoAndVideoLibraryPicker(isPresented: Binding<Bool>, maximumSelectionCount: Int,
                                    original: Bool, batch: ChatPhotoBatch,
                                    onImport: @escaping @MainActor (PhotoLibraryMediaItem) async -> Bool) -> some View {
        modifier(ChatPhotoLibraryPicker(isPresented: isPresented, maximumSelectionCount: maximumSelectionCount,
                                        original: original, batch: batch, onImport: onImport))
    }
}

@MainActor
@Observable
final class ChatPhotoBatch {
    struct Entry: Identifiable {
        let id = UUID()
        let item: PhotosPickerItem
        let number: Int
        let original: Bool
        var error: String?
    }
    private(set) var entries: [Entry] = []
    private(set) var activeIDs: Set<UUID> = []
    var next: Entry? { entries.first { $0.error == nil } }
    var isProcessing: Bool { entries.contains { $0.error == nil } }
    var nextUnstarted: Entry? { entries.first { $0.error == nil && !activeIDs.contains($0.id) } }

    func select(_ items: [PhotosPickerItem], original: Bool) {
        let base = entries.count
        entries += items.enumerated().map { Entry(item: $0.element, number: base + $0.offset + 1, original: original) }
    }
    func markActive(_ id: UUID) { activeIDs.insert(id) }
    func markInactive(_ id: UUID) { activeIDs.remove(id) }
    func remove(_ id: UUID) {
        activeIDs.remove(id)
        entries.removeAll { $0.id == id }
    }
    func failed(_ id: UUID, message: String?) {
        activeIDs.remove(id)
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].error = message
    }
}

private struct ChatPhotoLibraryPicker: ViewModifier {
    @Binding var isPresented: Bool
    let maximumSelectionCount: Int
    let original: Bool
    let batch: ChatPhotoBatch
    let onImport: @MainActor (PhotoLibraryMediaItem) async -> Bool
    @State private var selection: [PhotosPickerItem] = []
    @State private var tasks: [UUID: Task<Void, Never>] = [:]
    private static let maxConcurrency = 3

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selection,
                          maxSelectionCount: max(1, maximumSelectionCount), selectionBehavior: .ordered,
                          matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)
            .onChange(of: selection) { _, selected in
                guard !selected.isEmpty else { return }
                batch.select(selected, original: original)
                selection = []
                pumpQueue()
            }
            .onChange(of: batch.entries.map { "\($0.id.uuidString)-\($0.error ?? "")" }) { _, _ in
                let validIDs = Set(batch.entries.map(\.id))
                for (id, task) in tasks where !validIDs.contains(id) {
                    task.cancel()
                    tasks.removeValue(forKey: id)
                }
                pumpQueue()
            }
            .onDisappear {
                for task in tasks.values { task.cancel() }
                tasks.removeAll()
            }
    }

    private func pumpQueue() {
        while batch.activeIDs.count < Self.maxConcurrency, let entry = batch.nextUnstarted {
            batch.markActive(entry.id)
            let entryID = entry.id
            tasks[entryID] = Task { @MainActor in
                defer {
                    tasks.removeValue(forKey: entryID)
                    batch.markInactive(entryID)
                    pumpQueue()
                }
                do {
                    let success = try await stage(entry)
                    guard !Task.isCancelled else { return }
                    if success { batch.remove(entryID) }
                    else { batch.failed(entryID, message: "准备失败") }
                } catch is CancellationError {}
                catch PhotoLibraryImage.ImportError.tooLarge, PhotoLibraryVideo.ImportError.tooLarge {
                    batch.failed(entryID, message: "超过 50 MiB")
                } catch {
                    if !Task.isCancelled { batch.failed(entryID, message: "无法读取") }
                }
            }
        }
    }

    private func stage(_ entry: ChatPhotoBatch.Entry) async throws -> Bool {
        let item = entry.item
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) || $0.conforms(to: .video) }) {
            guard let raw = try await item.loadTransferable(type: RawPhotoLibraryVideo.self) else {
                throw PhotoLibraryVideo.ImportError.unreadable
            }
            var keepRaw = false
            defer { if !keepRaw { raw.cleanup() } }
            try Task.checkCancellation()
            let video = try await ChatVideoTranscoder.prepareForSending(
                sourceURL: raw.temporaryFileURL,
                preserveOriginal: entry.original
            )
            defer { video.cleanup() }
            try Task.checkCancellation()
            let imported = await onImport(.video(video, rawSource: raw))
            keepRaw = imported
            return imported
        }
        let rawFile = try await loadOriginalPhotoWithRetry(item)
        var keepRaw = false
        defer { if !keepRaw { rawFile.cleanup() } }
        try Task.checkCancellation()
        if entry.original {
            let imported = await onImport(.original(rawFile))
            keepRaw = imported
            return imported
        }
        let prepared = try await Task.detached(priority: .userInitiated) {
            try PhotoLibraryImage.prepare(from: rawFile.url)
        }.value
        try Task.checkCancellation()
        let imported = await onImport(.photo(prepared.content, rawSource: rawFile))
        keepRaw = imported
        return imported
    }

    private func loadOriginalPhotoWithRetry(_ item: PhotosPickerItem) async throws -> OriginalLibraryPhoto {
        for attempt in 0..<2 {
            do {
                if let rawFile = try await item.loadTransferable(type: OriginalLibraryPhoto.self) {
                    return rawFile
                }
                if attempt == 0 {
                    try await Task.sleep(for: .milliseconds(300))
                    continue
                }
                throw PhotoLibraryImage.ImportError.unreadable
            } catch is CancellationError {
                throw CancellationError()
            } catch PhotoLibraryImage.ImportError.tooLarge {
                throw PhotoLibraryImage.ImportError.tooLarge
            } catch {
                if attempt == 0 {
                    try await Task.sleep(for: .milliseconds(300))
                    continue
                }
                throw error
            }
        }
        throw PhotoLibraryImage.ImportError.unreadable
    }
}

struct ChatPhotoPreparationRow: View {
    let batch: ChatPhotoBatch
    let entry: ChatPhotoBatch.Entry

    var body: some View {
        let isPreparing = batch.activeIDs.contains(entry.id)
        ZStack(alignment: .topTrailing) {
            Group {
                if let error = entry.error {
                    Button {
                        batch.failed(entry.id, message: nil)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.orange)
                            Text(error)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("点此重试")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.primary)
                        }
                        .padding(6)
                        .frame(width: 76, height: 76)
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(spacing: 6) {
                        if isPreparing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "clock")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Text(isPreparing ? "处理中" : "排队中")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 76, height: 76)
                }
            }
            .background(VisualStyle.incoming, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(VisualStyle.separator, lineWidth: 0.5)
            }
            .padding(.top, 6)
            .padding(.trailing, 6)

            Button {
                batch.remove(entry.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color.black.opacity(0.68), in: Circle())
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
                    }
            }
            .buttonStyle(.plain)
            .frame(width: 30, height: 30, alignment: .topTrailing)
            .contentShape(Rectangle())
            .accessibilityLabel("移除第 \(entry.number) 项")
        }
    }
}
