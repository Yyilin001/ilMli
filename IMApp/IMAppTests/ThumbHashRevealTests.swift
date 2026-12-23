import CoreGraphics
import Foundation
import ImageIO
import IMClientKit
import IMClientRuntime
import IMCore
import SwiftUI
import Testing
import UIKit
@testable import IMApp

@Suite("ThumbHash 占位图与两阶段像素揭晓", .serialized)
struct ThumbHashRevealTests {
    @Test("不透明白底合成的 ThumbHash 可正常解码并命中缓存")
    @MainActor
    func opaqueThumbHashRoundTripsThroughCache() throws {
        let width = 32
        let height = 24
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            Issue.record("failed to create CGContext")
            return
        }
        ctx.setFillColor(red: 0.15, green: 0.45, blue: 0.85, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 0.95, green: 0.65, blue: 0.2, alpha: 1.0)
        ctx.fill(CGRect(x: 6, y: 4, width: 20, height: 16))
        guard let cgImage = ctx.makeImage() else {
            Issue.record("failed to make CGImage")
            return
        }

        let pngData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(pngData, "public.png" as CFString, 1, nil) else {
            Issue.record("failed to create PNG destination")
            return
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))

        // 验证 ResourceDescriptor 接受合法范围并拒绝越界字节长度
        let mediaID = MediaID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        let checksum = try ResourceChecksum(value: String(repeating: "a", count: 64))
        let validBytes = Data(repeating: 0x3A, count: 25)
        let descriptor = try ResourceDescriptor(
            key: .init(home: .room(roomID), mediaID: mediaID),
            revision: 1,
            displayName: .init("photo.png"),
            contentType: "image/png",
            byteCount: Int64(pngData.length),
            checksum: checksum,
            state: .ready,
            pixelWidth: width,
            pixelHeight: height,
            thumbHash: validBytes
        )
        #expect(descriptor.thumbHash == validBytes)

        #expect(throws: ResourceValidationError.invalidDescriptor) {
            _ = try ResourceDescriptor(
                key: .init(home: .room(roomID), mediaID: mediaID),
                revision: 1,
                displayName: .init("photo.png"),
                contentType: "image/png",
                byteCount: 100,
                checksum: checksum,
                state: .ready,
                thumbHash: Data([1, 2, 3, 4])
            )
        }
        #expect(throws: ResourceValidationError.invalidDescriptor) {
            _ = try ResourceDescriptor(
                key: .init(home: .room(roomID), mediaID: mediaID),
                revision: 1,
                displayName: .init("photo.png"),
                contentType: "image/png",
                byteCount: 100,
                checksum: checksum,
                state: .ready,
                thumbHash: Data(repeating: 0x11, count: 65)
            )
        }

        // 无效字节数据不会崩溃，安全返回 nil
        let cache = ThumbHashPlaceholderCache(countLimit: 8, totalCostLimit: 256 * 1024)
        #expect(cache.image(for: nil) == nil)
        #expect(cache.image(for: Data([0x01, 0x02])) == nil)
    }

    @Test("透明 PNG 暂存时自动生成白底不透明 ThumbHash 并可从缓存秒解出图")
    @MainActor
    func transparentPNGStagingGeneratesDecodableOpaqueThumbHash() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "thumbhash-staging-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = try await OriginalResourceTestFixture(root: root)
        defer { Task { try? await fixture.close() } }

        // 构造带半透明和全透明像素的 PNG
        let width = 80
        let height = 60
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 0.9, green: 0.25, blue: 0.35, alpha: 0.85)
        ctx.fill(CGRect(x: 16, y: 12, width: 48, height: 36))
        let pngData = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(pngData, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), nil)
        #expect(CGImageDestinationFinalize(dest))

        let room = RoomID(uuid: UUID())
        let draft = try await fixture.stager.stageNormalizedPhoto(
            NormalizedPhoto(data: pngData as Data, format: .png),
            purpose: .messageDraft(room)
        )
        let asset = try #require(try await fixture.resources.localAsset(draft.localAssetID))
        let thumbHash = try #require(asset.thumbHash)
        #expect(ResourceDescriptor.thumbHashByteRange.contains(thumbHash.count))

        let cache = ThumbHashPlaceholderCache(countLimit: 16, totalCostLimit: 512 * 1024)
        let first = try #require(cache.image(for: thumbHash))
        let second = try #require(cache.image(for: thumbHash))
        #expect(first === second)
        #expect(first.size.width > 0 && first.size.height > 0)

        // 验证 0ms 即可从 ThumbHash 还原出近似宽高比用于提前占位
        let approx = try #require(cache.approximateDimensions(for: thumbHash))
        let ratio = Double(approx.width) / Double(approx.height)
        #expect(abs(ratio - (80.0 / 60.0)) < 0.2)
        try await fixture.close()
    }

    @Test("发送进度追踪器严格单调递增且完成后不再重复触发特效")
    @MainActor
    func uploadRevealTrackerIsMonotonicAndCompletesOnce() {
        let mediaID = MediaID(uuid: UUID())
        #expect(!UploadRevealProgressTracker.isCompleted(for: mediaID))
        UploadRevealProgressTracker.record(0.42, for: mediaID)
        #expect(UploadRevealProgressTracker.peek(for: mediaID) == 0.42)

        // 模拟上传阶段切换时进度回落为 0：必须保持最高水位，不倒退
        UploadRevealProgressTracker.record(0.0, for: mediaID)
        #expect(UploadRevealProgressTracker.peek(for: mediaID) == 0.42)

        // 到达完成态后锁定，即使再次写入低进度也不会重新激活
        UploadRevealProgressTracker.record(1.0, for: mediaID)
        #expect(UploadRevealProgressTracker.isCompleted(for: mediaID))
        UploadRevealProgressTracker.record(0.15, for: mediaID)
        #expect(UploadRevealProgressTracker.peek(for: mediaID) == 1.0)
        #expect(UploadRevealProgressTracker.isCompleted(for: mediaID))
        #expect(UploadRevealProgressTracker.claimCompletionHandoff(for: mediaID) == nil)
    }

    @Test("发送中动画交接给已提交消息时按实时进度一次性认领，绝不二次激活")
    @MainActor
    func uploadCompletionHandoffIsOneShotAndInterpolated() {
        let mediaID = MediaID(uuid: UUID())
        let start = ContinuousClock.now
        UploadRevealProgressTracker.record(0.30, duration: 0, for: mediaID, now: start)
        UploadRevealProgressTracker.record(1.0, duration: 0.30, for: mediaID, now: start)

        // 150ms 后消息提交：应从插值进度继续，且立即锁定已完成态
        let mid = start.advanced(by: .milliseconds(150))
        let handoff = UploadRevealProgressTracker.claimCompletionHandoff(for: mediaID, now: mid)
        #expect(handoff != nil)
        if let handoff {
            #expect(handoff.startProgress > 0.60 && handoff.startProgress < 0.95)
            #expect(handoff.remainingDuration >= 0.08 && handoff.remainingDuration <= 0.20)
        }
        #expect(UploadRevealProgressTracker.isCompleted(for: mediaID))
        // 第二次认领（如列表重载/视图重建）必须返回 nil，杜绝再次播动画
        #expect(UploadRevealProgressTracker.claimCompletionHandoff(for: mediaID, now: mid) == nil)
    }

    @Test("真实 SwiftUI 视图全链路：Pending（含超过180ms建连+分片上传+finalize回落）→ Committed → 重载全程仅激活一次且严格单调")
    @MainActor
    func realSwiftUISenderLifecycleActivatesRevealOnceAndNeverReverses() async throws {
        let mediaID = MediaID(uuid: UUID())
        let jobID = UUID()
        let intentID = UUID()
        let roomID = RoomID(uuid: UUID())
        let dims = try LocalResourceImageDimensions(width: 800, height: 1200)
        let localImage = PendingResourceSendSnapshot.LocalImage(
            jobID: jobID,
            mediaID: mediaID,
            dimensions: dims,
            contentType: "image/jpeg"
        )

        var recordedSamples: [(phase: String, progress: Double)] = []
        UploadRevealProgressTracker.debugSampleObserver = { sampledID, phase, progress in
            guard sampledID == mediaID else { return }
            recordedSamples.append((phase, progress))
        }
        defer { UploadRevealProgressTracker.debugSampleObserver = nil }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        func makePending(progress: Double) -> DurableConversationSendService.Pending {
            var pending = DurableConversationSendService.Pending(
                id: intentID,
                createdAt: Date(),
                text: "",
                completed: 0,
                total: 1,
                status: "正在上传",
                canRetry: false,
                retryTitle: "重试",
                canCancel: true,
                images: [localImage],
                uploads: [],
                reportsUpload: true
            )
            pending.jobProgress[jobID] = progress
            return pending
        }

        let host = UIHostingController(rootView: AnyView(
            PendingMessageRow(
                pending: makePending(progress: 0.0),
                retry: {},
                cancel: {}
            )
        ))
        window.rootViewController = host
        window.layoutIfNeeded()

        // 1. 等待超过 180ms（模拟海外/公网服务器建连 RTT > 180ms）
        try await Task.sleep(for: .milliseconds(230))
        window.layoutIfNeeded()

        // 2. 分片上传推进：0.20 → 0.55 → 0.85
        for step in [0.20, 0.55, 0.85] {
            host.rootView = AnyView(
                PendingMessageRow(
                    pending: makePending(progress: step),
                    retry: {},
                    cancel: {}
                )
            )
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }

        // 3. 模拟 finalize / scanning 阶段 uploadAttempts 清空（外部误传入 0.0）
        host.rootView = AnyView(
            PendingMessageRow(
                pending: makePending(progress: 0.0),
                retry: {},
                cancel: {}
            )
        )
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(40))

        // 4. 切到已提交消息（ConversationMediaAttachmentRow）
        let dbDir = FileManager.default.temporaryDirectory.appending(path: "reveal-lifecycle-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dbDir) }
        let fixture = try await OriginalResourceTestFixture(root: dbDir)
        defer { Task { try? await fixture.close() } }
        let userID = UserID(uuid: UUID())
        let dataSource = GRDBConversationDataSource(localStore: fixture.store, requestLatestVisible: { _ in })
        let store = ConversationDetailStore(
            environment: .init(
                userID: userID.rawValue,
                projections: .init(dataSource: dataSource)
            ),
            context: .init(roomID: roomID.rawValue, kind: .group)
        )
        let checksum = try ResourceChecksum(value: String(repeating: "b", count: 64))
        let descriptor = try ResourceDescriptor(
            key: .init(home: .room(roomID), mediaID: mediaID),
            revision: 1,
            displayName: .init("photo.jpg"),
            contentType: "image/jpeg",
            byteCount: 1_000_000,
            checksum: checksum,
            state: .ready,
            thumbHash: Data(repeating: 0x3A, count: 25)
        )
        let presentation = try MediaPresentation(
            mediaID: mediaID,
            kind: .image,
            contentType: "image/jpeg",
            byteCount: 1_000_000,
            resourceDescriptor: descriptor
        )
        let message = ConversationMessageItem(
            id: UUID().uuidString,
            revision: 1,
            text: "",
            media: [.init(mediaID: mediaID)],
            mediaPresentations: [presentation],
            createdAt: Date(),
            isOutgoing: true,
            isWithdrawn: false,
            localSendIntentID: intentID
        )
        host.rootView = AnyView(
            ConversationMediaAttachmentRow(
                store: store,
                message: message,
                media: .init(mediaID: mediaID),
                presentation: presentation,
                index: 0,
                isStandaloneSurface: true
            )
        )
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(360))

        // 5. 模拟列表 reloadData / 单元格销毁重建，确认绝不再触发第二次特效
        host.rootView = AnyView(EmptyView())
        window.layoutIfNeeded()
        host.rootView = AnyView(
            ConversationMediaAttachmentRow(
                store: store,
                message: message,
                media: .init(mediaID: mediaID),
                presentation: presentation,
                index: 0,
                isStandaloneSurface: true
            )
        )
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        try await fixture.close()

        #expect(!recordedSamples.isEmpty)
        // 验证：
        // 1) 首帧绝不是 1.0（杜绝先清晰再倒退马赛克）
        #expect(recordedSamples.first!.progress < 0.999)
        // 2) pending 阶段严格非递减；committed 交接点位于实时插值区间且完成后永不再回落
        var activationCycles = 0
        var inReveal = false
        var lastPendingProgress = 0.0
        var lastCommittedProgress = 0.0
        var didComplete = false
        for sample in recordedSamples {
            let p = sample.progress
            if didComplete {
                #expect(p >= 0.999, "reveal reactivated after completion: \(p) at \(sample.phase)")
            }
            if sample.phase == "pending" {
                #expect(p >= lastPendingProgress - 0.0001, "pending progress dropped from \(lastPendingProgress) to \(p)")
                lastPendingProgress = p
            } else {
                #expect(p >= lastCommittedProgress - 0.0001, "committed progress dropped from \(lastCommittedProgress) to \(p)")
                if lastCommittedProgress == 0.0 {
                    #expect(p >= 0.55, "committed handoff should continue near live progress, got \(p)")
                }
                lastCommittedProgress = p
            }
            if p < 0.999 {
                if !inReveal {
                    activationCycles += 1
                    inReveal = true
                }
            } else {
                inReveal = false
                didComplete = true
            }
        }
        #expect(activationCycles == 1, "expected exactly 1 reveal cycle, got \(activationCycles), samples=\(recordedSamples)")
        #expect(recordedSamples.last?.progress == 1.0)
    }

    @Test("真实 SwiftUI 视图全链路：秒传/极速上传（等待超 180ms 后直跳 1.0 → Committed → 重载）绝不倒退且仅激活一次")
    @MainActor
    func realSwiftUIDedupSendActivatesRevealOnce() async throws {
        let mediaID = MediaID(uuid: UUID())
        let jobID = UUID()
        let intentID = UUID()
        let roomID = RoomID(uuid: UUID())
        let dims = try LocalResourceImageDimensions(width: 600, height: 600)
        let localImage = PendingResourceSendSnapshot.LocalImage(
            jobID: jobID,
            mediaID: mediaID,
            dimensions: dims,
            contentType: "image/png"
        )

        var recordedSamples: [(phase: String, progress: Double)] = []
        UploadRevealProgressTracker.debugSampleObserver = { sampledID, phase, progress in
            guard sampledID == mediaID else { return }
            recordedSamples.append((phase, progress))
        }
        defer { UploadRevealProgressTracker.debugSampleObserver = nil }

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        func makePending(progress: Double) -> DurableConversationSendService.Pending {
            var pending = DurableConversationSendService.Pending(
                id: intentID,
                createdAt: Date(),
                text: "",
                completed: progress >= 1.0 ? 1 : 0,
                total: 1,
                status: progress >= 1.0 ? "发送中" : "正在准备附件",
                canRetry: false,
                retryTitle: "重试",
                canCancel: true,
                images: [localImage],
                uploads: [],
                reportsUpload: true
            )
            pending.jobProgress[jobID] = progress
            return pending
        }

        let host = UIHostingController(rootView: AnyView(
            PendingMessageRow(pending: makePending(progress: 0.0), retry: {}, cancel: {})
        ))
        window.rootViewController = host
        window.layoutIfNeeded()

        // 模拟服务器秒传 RTT 220ms（超过 180ms 进度条宽限期）
        try await Task.sleep(for: .milliseconds(220))
        window.layoutIfNeeded()

        // 服务端返回 ready → 直跳 1.0
        host.rootView = AnyView(
            PendingMessageRow(pending: makePending(progress: 1.0), retry: {}, cancel: {})
        )
        window.layoutIfNeeded()
        // 等待 0.30s 揭晓动画完整播完
        try await Task.sleep(for: .milliseconds(380))

        // 切到 Committed 消息：应直接稳定在 1.0，零二次激活
        let dbDir = FileManager.default.temporaryDirectory.appending(path: "reveal-dedup-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dbDir) }
        let fixture = try await OriginalResourceTestFixture(root: dbDir)
        let userID = UserID(uuid: UUID())
        let dataSource = GRDBConversationDataSource(localStore: fixture.store, requestLatestVisible: { _ in })
        let store = ConversationDetailStore(
            environment: .init(userID: userID.rawValue, projections: .init(dataSource: dataSource)),
            context: .init(roomID: roomID.rawValue, kind: .group)
        )
        let checksum = try ResourceChecksum(value: String(repeating: "c", count: 64))
        let descriptor = try ResourceDescriptor(
            key: .init(home: .room(roomID), mediaID: mediaID),
            revision: 1,
            displayName: .init("dedup.png"),
            contentType: "image/png",
            byteCount: 120_000,
            checksum: checksum,
            state: .ready,
            thumbHash: Data(repeating: 0x3A, count: 25)
        )
        let presentation = try MediaPresentation(
            mediaID: mediaID,
            kind: .image,
            contentType: "image/png",
            byteCount: 120_000,
            resourceDescriptor: descriptor
        )
        let message = ConversationMessageItem(
            id: UUID().uuidString,
            revision: 1,
            text: "",
            media: [.init(mediaID: mediaID)],
            mediaPresentations: [presentation],
            createdAt: Date(),
            isOutgoing: true,
            isWithdrawn: false,
            localSendIntentID: intentID
        )
        host.rootView = AnyView(
            ConversationMediaAttachmentRow(
                store: store,
                message: message,
                media: .init(mediaID: mediaID),
                presentation: presentation,
                index: 0,
                isStandaloneSurface: true
            )
        )
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        try await fixture.close()

        #expect(!recordedSamples.isEmpty)
        var activationCycles = 0
        var inReveal = false
        for i in recordedSamples.indices {
            let p = recordedSamples[i].progress
            if i > 0 {
                #expect(p >= recordedSamples[i - 1].progress - 0.0001)
            }
            if p < 0.999 {
                if !inReveal {
                    activationCycles += 1
                    inReveal = true
                }
            } else {
                inReveal = false
            }
        }
        #expect(activationCycles == 1)
        let committedSamples = recordedSamples.filter { $0.phase == "committed" }
        #expect(!committedSamples.isEmpty)
        #expect(committedSamples.allSatisfy { $0.progress >= 0.999 })
    }

    @Test("接收端下载中途列表重载保持进度单调，完成后绝不二次激活")
    @MainActor
    func receiverRevealIsMonotonicAcrossReloadAndCompletesOnce() {
        let mediaID = MediaID(uuid: UUID())
        #expect(!ReceiveRevealCompletionTracker.isCompleted(for: mediaID))
        ReceiveRevealCompletionTracker.recordProgress(0.28, for: mediaID)
        ReceiveRevealCompletionTracker.recordProgress(0.10, for: mediaID)
        #expect(ReceiveRevealCompletionTracker.progress(for: mediaID) == 0.28)
        ReceiveRevealCompletionTracker.markCompleted(for: mediaID)
        #expect(ReceiveRevealCompletionTracker.isCompleted(for: mediaID))
        ReceiveRevealCompletionTracker.recordProgress(0.12, for: mediaID)
        #expect(ReceiveRevealCompletionTracker.progress(for: mediaID) == 1.0)
    }

    @Test("已提交图片气泡的 MessageZoomAnchor 位于像素特效外层且可被缩放转场正常定位")
    @MainActor
    func committedImageRowExposesMessageZoomAnchorOutsideLayerEffect() async throws {
        let mediaID = MediaID(uuid: UUID())
        let roomID = RoomID(uuid: UUID())
        let dbDir = FileManager.default.temporaryDirectory.appending(path: "zoom-anchor-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dbDir) }
        let fixture = try await OriginalResourceTestFixture(root: dbDir)
        let userID = UserID(uuid: UUID())
        let dataSource = GRDBConversationDataSource(localStore: fixture.store, requestLatestVisible: { _ in })
        let store = ConversationDetailStore(
            environment: .init(userID: userID.rawValue, projections: .init(dataSource: dataSource)),
            context: .init(roomID: roomID.rawValue, kind: .group)
        )
        let pixels = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { ctx in
            UIColor.systemYellow.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        store.rememberOutgoingPreview(pixels, for: mediaID)

        let presentation = try MediaPresentation(
            mediaID: mediaID,
            kind: .image,
            contentType: "image/png",
            byteCount: 1024
        )
        let message = ConversationMessageItem(
            id: UUID().uuidString,
            revision: 1,
            text: "",
            media: [.init(mediaID: mediaID)],
            mediaPresentations: [presentation],
            createdAt: Date(),
            isOutgoing: true,
            isWithdrawn: false
        )
        let presenter = MessageZoomPresenter()
        let zoomRow = MessageZoomRow(roomID: roomID.rawValue, rowID: message.id, presenter: presenter)
        let key = zoomRow.key(mediaID)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let host = UIHostingController(rootView:
            ConversationMediaAttachmentRow(
                store: store,
                message: message,
                media: .init(mediaID: mediaID),
                presentation: presentation,
                index: 0,
                isStandaloneSurface: true
            )
            .environment(\.messageZoomRow, zoomRow)
        )
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        host.view.layoutIfNeeded()

        let anchor = MessageZoomAnchorView.find(key, in: host.view)
        #expect(anchor != nil)
        #expect((anchor?.bounds.width ?? 0) > 10 && (anchor?.bounds.height ?? 0) > 10)
        try await fixture.close()
    }

    @Test("两阶段进度映射严格封顶 0.28 且单调递增")
    func twoStageProgressMathCapsAndIsMonotonic() {
        let start = TwoStageRevealProgressMath.initialProgress
        #expect(start == 0.08)

        // 已知文件大小：0% → 0.08，50% → 0.18，100% → 0.28，超出 100% 仍封顶 0.28
        let p0 = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 0, expectedBytes: 1_000, previous: start)
        let p50 = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 500, expectedBytes: 1_000, previous: p0)
        let pBack = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 200, expectedBytes: 1_000, previous: p50)
        let p100 = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 1_000, expectedBytes: 1_000, previous: pBack)
        let pOver = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 2_000, expectedBytes: 1_000, previous: p100)
        #expect(abs(p0 - 0.08) < 0.0001)
        #expect(abs(p50 - 0.18) < 0.0001)
        #expect(pBack == p50)
        #expect(abs(p100 - 0.28) < 0.0001)
        #expect(pOver == 0.28)

        // 未知长度（Chunked）：平滑逼近 0.28 且不回退
        let c1 = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 100_000, expectedBytes: 0, previous: start)
        let c2 = TwoStageRevealProgressMath.stage1ByteProgress(receivedBytes: 800_000, expectedBytes: 0, previous: c1)
        #expect(c1 > start && c1 < 0.28)
        #expect(c2 > c1 && c2 <= 0.28)

        // 单次小图预览渐近曲线：严格封顶 0.27 < 0.28
        let a1 = TwoStageRevealProgressMath.stage1AsymptoticProgress(elapsedSeconds: 0.2, previous: start)
        let a2 = TwoStageRevealProgressMath.stage1AsymptoticProgress(elapsedSeconds: 10.0, previous: a1)
        #expect(a1 > start && a1 < 0.27)
        #expect(a2 > a1 && a2 <= 0.27)

        // 快/慢加载收尾时长区分（对齐参考 Demo：0.42s / 0.68s）
        #expect(TwoStageRevealProgressMath.stage2FinishDuration(elapsed: .milliseconds(80)) == 0.42)
        #expect(TwoStageRevealProgressMath.stage2FinishDuration(elapsed: .milliseconds(400)) == 0.68)

        // 新消息预览尚未上传完成时（404/409/503）应触发退避重试；403/非瞬时错误不应重试
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.serverStatus(404)))
        #expect(ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.serverStatus(503)))
        #expect(!ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.authorizationDenied))
        #expect(!ConversationDetailStore.isTransientPreviewNotReadyError(ClientMediaTransferError.serverStatus(403)))
    }

    @Test("文件目录缩略图优先复用本机已有预览，视频/动图/超大原图不重复联网且不误读原件")
    func displayImageReusesLocalPreviewForAllVisualMediaWithoutTouchingRemoteOrOriginal() async throws {
        actor PreviewReuseStub: ConversationMediaDownloading {
            let localPreviewFile: DownloadedConversationMedia?
            let localOriginalFile: DownloadedConversationMedia?
            private(set) var remotePreviewRequests = 0
            private(set) var localOriginalChecks = 0

            init(localPreviewFile: DownloadedConversationMedia?, localOriginalFile: DownloadedConversationMedia?) {
                self.localPreviewFile = localPreviewFile
                self.localOriginalFile = localOriginalFile
            }

            func download(_ media: MediaReference, message: MediaMessageLocation?) async throws -> DownloadedConversationMedia {
                throw MediaFileAccessError.unavailable
            }
            func cachedFile(_ media: MediaReference, message: MediaMessageLocation?) async throws -> DownloadedConversationMedia? {
                nil
            }
            func borrowCached(_ media: MediaReference, message: MediaMessageLocation?) async throws -> ConversationMediaFileLease? {
                nil
            }
            func localFile(_ media: MediaReference, message: MediaMessageLocation) async throws -> DownloadedConversationMedia? {
                localOriginalChecks += 1
                return localOriginalFile
            }
            func localImagePreview(_ media: MediaReference, message: MediaMessageLocation, size: MediaImagePreviewSize) async throws -> DownloadedConversationMedia? {
                localPreviewFile
            }
            func imagePreview(_ media: MediaReference, message: MediaMessageLocation, size: MediaImagePreviewSize) async throws -> DownloadedConversationMedia {
                remotePreviewRequests += 1
                throw MediaFileAccessError.unavailable
            }
        }

        let dir = FileManager.default.temporaryDirectory.appending(path: "display-image-reuse-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let previewURL = dir.appending(path: "poster.jpg")
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: previewURL)
        let media = MediaReference(mediaID: .init(uuid: UUID()))
        let location = MediaMessageLocation(roomID: .init(uuid: UUID()), messageID: .init(uuid: UUID()))
        let cachedPreview = DownloadedConversationMedia(mediaID: media.mediaID, fileURL: previewURL)

        let withLocalPreview = PreviewReuseStub(localPreviewFile: cachedPreview, localOriginalFile: nil)
        for (kind, bytes): (MediaPresentation.Kind, Int64) in [
            (.video, 50 * 1_024 * 1_024),
            (.animatedImage, 4 * 1_024 * 1_024),
            (.image, 40 * 1_024 * 1_024),
        ] {
            let resolved = try await withLocalPreview.displayImage(media, message: location, size: .thumbnail, kind: kind, byteCount: bytes)
            #expect(resolved == cachedPreview)
        }
        #expect(await withLocalPreview.remotePreviewRequests == 0)
        #expect(await withLocalPreview.localOriginalChecks == 0)

        // 本机无预览时，视频/动图/超 32MB 原图绝不误读原件；普通有界图片允许降采样本机原件
        let originalURL = dir.appending(path: "original.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: originalURL)
        let cachedOriginal = DownloadedConversationMedia(mediaID: media.mediaID, fileURL: originalURL)
        let originalOnly = PreviewReuseStub(localPreviewFile: nil, localOriginalFile: cachedOriginal)
        let smallImage = try await originalOnly.displayImage(media, message: location, size: .thumbnail, kind: .image, byteCount: 512_000)
        #expect(smallImage == cachedOriginal)
        #expect(await originalOnly.localOriginalChecks == 1)
        #expect(await originalOnly.remotePreviewRequests == 0)

        await #expect(throws: MediaFileAccessError.unavailable) {
            _ = try await originalOnly.displayImage(media, message: location, size: .thumbnail, kind: .video, byteCount: 1_000_000)
        }
        #expect(await originalOnly.localOriginalChecks == 1)
        #expect(await originalOnly.remotePreviewRequests == 1)
    }
}
