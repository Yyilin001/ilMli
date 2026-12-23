import CoreGraphics
import Foundation
import ImageIO
import IMClientKit
import IMCore
import Testing
import UniformTypeIdentifiers
@testable import IMApp

@Suite("Sticker, GIF Fidelity, Shortcut Matching & Dedup")
struct StickerStoreTests {
    private static func makeTwoFrameGIFData(width: Int = 32, height: Int = 24) throws -> Data {
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            buffer,
            UTType.gif.identifier as CFString,
            2,
            nil
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let gifProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(destination, gifProps)

        for frameIndex in 0..<2 {
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                throw CocoaError(.fileWriteUnknown)
            }
            ctx.setFillColor(red: frameIndex == 0 ? 1 : 0, green: 0.4, blue: frameIndex == 0 ? 0 : 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            guard let cgImage = ctx.makeImage() else { throw CocoaError(.fileWriteUnknown) }
            let frameProps = [
                kCGImagePropertyGIFDictionary: [
                    kCGImagePropertyGIFUnclampedDelayTime: frameIndex == 0 ? 0.08 : 0.005 // 0.005 should clamp to >= 0.02
                ]
            ] as CFDictionary
            CGImageDestinationAddImage(destination, cgImage, frameProps)
        }
        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return buffer as Data
    }

    @Test("PhotoLibraryImage preserves multi-frame animated GIF without flattening")
    func photoLibraryPreservesAnimatedGIF() throws {
        let gifData = try Self.makeTwoFrameGIFData(width: 40, height: 30)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("test-animated-\(UUID().uuidString).gif")
        try gifData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let prepared = try PhotoLibraryImage.prepare(from: tempURL)
        #expect(prepared.content.format == .gif)
        #expect(prepared.content.contentType == "image/gif")
        #expect(prepared.content.displayName == "动图.gif")
        #expect(prepared.content.data == gifData)
        #expect(prepared.content.imageDimensions?.width == 40)
        #expect(prepared.content.imageDimensions?.height == 30)

        let metadata = try #require(AnimatedImageMetadata.inspect(data: prepared.content.data))
        #expect(metadata.isAnimated)
        #expect(metadata.frameCount == 2)
        #expect(metadata.frameDurations[0] >= 0.07)
        #expect(metadata.frameDurations[1] >= AnimatedImageMetadata.minimumFrameDuration)
    }

    @Test("AnimatedImageFrameSession decodes each frame lazily")
    func animatedImageFrameSessionDecodesFrames() async throws {
        let gifData = try Self.makeTwoFrameGIFData(width: 36, height: 36)
        let session = try #require(AnimatedImageFrameSession(
            data: gifData,
            cacheNamespace: "test-gif-\(UUID().uuidString)",
            maximumPixelSize: 120
        ))
        let f0 = await session.frame(at: 0)
        let f1 = await session.frame(at: 1)
        #expect(f0 != nil)
        #expect(f1 != nil)
        let frameCount = await session.metadata.frameCount
        #expect(frameCount == 2)
    }

    @Test("Shortcut normalization trims, deduplicates case-insensitively, and enforces caps")
    func shortcutNormalizationEnforcesLimits() {
        let normalized = AccountStickerLimits.normalizeShortcuts([
            " 哈哈 ",
            "OK",
            "ok",
            "",
            "换行\n禁止",
            String(repeating: "a", count: 17),
            "收到",
            "谢谢",
            "加油",
            "第六个被截断"
        ])
        #expect(normalized == ["哈哈", "OK", "收到", "谢谢", "加油"])
    }

    @Test("StickerShortcutIndex prioritizes exact matches before prefix matches and respects limits")
    func shortcutIndexMatchingOrder() throws {
        let checksum1 = try ResourceChecksum(value: String(repeating: "a", count: 64))
        let checksum2 = try ResourceChecksum(value: String(repeating: "b", count: 64))
        let checksum3 = try ResourceChecksum(value: String(repeating: "c", count: 64))

        let s1 = LocalAccountSticker(
            sticker: AccountSticker(
                id: UUID(),
                mediaID: MediaID(uuid: UUID()),
                contentType: "image/gif",
                byteCount: 100,
                checksum: checksum1,
                shortcuts: ["哈哈哈", "开心"],
                sortOrder: 300,
                createdAtMS: 300,
                updatedAtMS: 300
            )
        )
        let s2 = LocalAccountSticker(
            sticker: AccountSticker(
                id: UUID(),
                mediaID: MediaID(uuid: UUID()),
                contentType: "image/png",
                byteCount: 200,
                checksum: checksum2,
                shortcuts: ["哈哈", "ok"],
                sortOrder: 200,
                createdAtMS: 200,
                updatedAtMS: 200
            )
        )
        let s3 = LocalAccountSticker(
            sticker: AccountSticker(
                id: UUID(),
                mediaID: MediaID(uuid: UUID()),
                contentType: "image/jpeg",
                byteCount: 300,
                checksum: checksum3,
                shortcuts: ["OKAY"],
                sortOrder: 100,
                createdAtMS: 100,
                updatedAtMS: 100
            )
        )

        let index = StickerShortcutIndex(stickers: [s1, s2, s3])

        // "哈哈" matches s2 exactly first, then s1 by prefix ("哈哈哈")
        let hahaMatches = index.matches(for: "哈哈")
        #expect(hahaMatches.map(\.id) == [s2.id, s1.id])

        // Case-insensitive exact + prefix match for "ok"
        let okMatches = index.matches(for: "  oK ")
        #expect(okMatches.map(\.id) == [s2.id, s3.id])

        // Multi-line or empty drafts never trigger shortcut bar
        #expect(index.matches(for: "").isEmpty)
        #expect(index.matches(for: "哈哈\n换行").isEmpty)
        #expect(index.matches(for: String(repeating: "哈", count: 17)).isEmpty)
    }

    @Test("Sticker persistence deduplicates identical bytes and protects shared file with consumer refcounts")
    @MainActor
    func stickerPersistenceDedupAndConsumerRefcount() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-sticker-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let userID = UserID(uuid: UUID())
        let scope = AccountStorageScope(
            incarnation: UUID(),
            accountID: userID,
            directory: tempRoot,
            cacheDirectory: tempRoot.appending(path: "cache-scope")
        )
        let localStore = try await LocalStoreBootstrapper(bindingStore: LocalE2EInstallationBindingStore())
            .open(databaseURL: tempRoot.appendingPathComponent("stickers.sqlite"), userID: userID)
        let center = try await ResourceCenter.make(scope: scope, store: localStore)
        let stickerStore = StickerStore(localStore: localStore, resources: center)

        let gifData = try Self.makeTwoFrameGIFData(width: 48, height: 48)
        let photo = NormalizedPhoto(data: gifData, format: .gif, imageDimensions: try .init(width: 48, height: 48))

        // 1. First save stores bytes and creates sticker
        let firstOutcome = await stickerStore.addFromLibrary(photo: photo)
        guard case .saved(let firstRecord) = firstOutcome else {
            Issue.record("Expected first sticker save to succeed, got \(firstOutcome)")
            return
        }
        #expect(stickerStore.stickers.count == 1)
        let sharedFileID = try #require(firstRecord.localFileID)

        // 2. Saving identical bytes a second time deduplicates without creating a second row
        let duplicateOutcome = await stickerStore.addFromLibrary(photo: photo)
        guard case .alreadyExists(let existingRecord) = duplicateOutcome else {
            Issue.record("Expected duplicate sticker to deduplicate, got \(duplicateOutcome)")
            return
        }
        #expect(existingRecord.id == firstRecord.id)
        #expect(stickerStore.stickers.count == 1)

        // 3. Shared file is protected by this sticker's consumer hold (planCleanup skips it!)
        let planWhileProtected = try await center.planCleanup(fileIDs: [sharedFileID])
        #expect(planWhileProtected.fileIDs.isEmpty)
        #expect(planWhileProtected.skippedCount == 1)

        // 4. Updating shortcuts persists and matches immediately
        await stickerStore.updateShortcuts(for: firstRecord.id, shortcuts: ["开心", "lol"])
        #expect(stickerStore.matchingStickers(for: "lol").map(\.id) == [firstRecord.id])

        // 5. Deleting the sticker removes ONLY its consumer hold; cleanup can now reclaim the file
        await stickerStore.delete(id: firstRecord.id)
        #expect(stickerStore.stickers.isEmpty)
        let planAfterDelete = try await center.planCleanup(fileIDs: [sharedFileID])
        #expect(planAfterDelete.fileIDs == [sharedFileID])

        await center.close()
        try await localStore.close()
    }

    @Test("Sticker sends through optimistic freezeSend preserving draft and auto-promotes album stickers")
    @MainActor
    func optimisticStickerSendAndAlbumAutoPromotion() async throws {
        final class FakeStickerClient: AccountStickerClient, @unchecked Sendable {
            var createdCalls: [(id: UUID, roomID: RoomID, messageID: MessageID, mediaID: MediaID)] = []
            let serverChecksum: ResourceChecksum
            let serverBytes: Int64

            init(checksum: ResourceChecksum, bytes: Int64) {
                self.serverChecksum = checksum
                self.serverBytes = bytes
            }

            func list() async throws -> AccountStickerPage {
                AccountStickerPage(items: [], serverTimeMS: 0)
            }

            func createFromMessage(
                id: UUID,
                roomID: RoomID,
                messageID: MessageID,
                mediaID: MediaID,
                shortcuts: [String]
            ) async throws -> AccountSticker {
                createdCalls.append((id, roomID, messageID, mediaID))
                let now: Int64 = 1_700_000_000_000
                return AccountSticker(
                    id: id,
                    mediaID: mediaID,
                    contentType: "image/gif",
                    byteCount: serverBytes,
                    checksum: serverChecksum,
                    pixelWidth: 48,
                    pixelHeight: 48,
                    shortcuts: shortcuts,
                    sortOrder: now,
                    createdAtMS: now,
                    updatedAtMS: now
                )
            }

            func update(id: UUID, request: AccountStickerUpdateRequest) async throws -> AccountSticker {
                throw AccountStickerClientError.unavailableSource
            }

            func delete(id: UUID) async throws {}

            func downloadContent(id: UUID) async throws -> Data { Data() }
        }

        actor RecordingDurableSender: DurableConversationSending {
            var frozenCalls: [(room: RoomID, displayNames: [String])] = []

            func upload(_ attachment: StagedConversationAttachment, usage: ResourceUsage) async throws -> MediaReference {
                MediaReference(mediaID: MediaID(uuid: UUID()))
            }

            func copyAttachments(sources: [ResourceImportSource], to room: RoomID) async throws {}

            func pending(in roomID: RoomID) async throws -> [DurableConversationSendService.Pending] { [] }
            nonisolated func pendingPageUpdates(in roomID: RoomID, page: Int) -> AsyncThrowingStream<DurableConversationSendService.PendingPage, any Error> {
                AsyncThrowingStream { $0.finish() }
            }
            func retry(intentID: UUID, confirmationOnly: Bool) async throws {}
            func cancel(intentID: UUID) async throws {}
            func runRecovery() async throws {}
            func close() async {}
            func freezeSend(text: String, mentions: [MentionTarget], replyTo: MessageReplyReference?, roomID: RoomID, attachments: [StagedConversationAttachment]) async throws {
                frozenCalls.append((roomID, attachments.map(\.displayName)))
            }
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("im-sticker-send-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let userID = UserID(uuid: UUID())
        let scope = AccountStorageScope(
            incarnation: UUID(),
            accountID: userID,
            directory: tempRoot,
            cacheDirectory: tempRoot.appending(path: "cache-scope")
        )
        let localStore = try await LocalStoreBootstrapper(bindingStore: LocalE2EInstallationBindingStore())
            .open(databaseURL: tempRoot.appendingPathComponent("stickers.sqlite"), userID: userID)
        let center = try await ResourceCenter.make(scope: scope, store: localStore)
        let stager = FileConversationAttachmentStager(resources: center)

        let gifData = try Self.makeTwoFrameGIFData(width: 48, height: 48)
        let checksum = try StickerStore.sha256Checksum(of: gifData)
        let fakeClient = FakeStickerClient(checksum: checksum, bytes: Int64(gifData.count))
        let stickerStore = StickerStore(localStore: localStore, resources: center, remoteClient: fakeClient)

        // 1. Add from library -> initially .local
        let photo = NormalizedPhoto(data: gifData, format: .gif, imageDimensions: try .init(width: 48, height: 48))
        let outcome = await stickerStore.addFromLibrary(photo: photo)
        guard case .saved(let localRecord) = outcome else {
            Issue.record("Expected album sticker save to succeed")
            return
        }
        #expect(localRecord.syncState == .local)

        // 2. Sending sticker via sendImmediateSticker preserves draft from tray and clears draft from shortcut bar
        let roomA = RoomID(uuid: UUID())
        let recordingDurable = RecordingDurableSender()
        let composer = ConversationComposerStore(
            roomID: roomA.rawValue,
            kind: .group,
            sender: nil,
            attachmentStager: stager,
            resourceSender: recordingDurable,
            publicIdentityResolver: nil,
            sendingCapabilityReader: nil,
            initialDraft: nil,
            initialMentionHandles: nil
        )
        composer.draft = "未发完的草稿"
        let tempFile1 = try await stickerStore.prepareTemporaryFileForSend(localRecord)
        let sentFromTray = await composer.sendImmediateSticker(fileURL: tempFile1, clearDraft: false)
        #expect(sentFromTray)
        #expect(composer.draft == "未发完的草稿")

        composer.draft = "哈哈"
        let tempFile2 = try await stickerStore.prepareTemporaryFileForSend(localRecord)
        let sentFromShortcut = await composer.sendImmediateSticker(fileURL: tempFile2, clearDraft: true)
        #expect(sentFromShortcut)
        #expect(composer.draft.isEmpty)

        let frozen = await recordingDurable.frozenCalls
        #expect(frozen.count == 2)
        #expect(frozen[0].room == roomA)
        #expect(frozen[0].displayNames == ["sticker.gif"])

        // 3. After first send commits in roomA, auto-promotion syncs sticker to server
        let firstMessageID = MessageID(uuid: UUID())
        let uploadedMediaID = MediaID(uuid: UUID())
        stickerStore.markPendingUploadPromotion(stickerID: localRecord.id, in: roomA.rawValue)
        #expect(stickerStore.hasPendingUploadPromotion(in: roomA.rawValue))

        await stickerStore.promotePendingLocalStickers(
            in: roomA.rawValue,
            candidates: [
                .init(
                    messageID: firstMessageID,
                    mediaID: uploadedMediaID,
                    byteCount: Int64(gifData.count),
                    contentType: "image/gif",
                    checksum: checksum
                )
            ]
        )
        #expect(!stickerStore.hasPendingUploadPromotion(in: roomA.rawValue))
        #expect(fakeClient.createdCalls.count == 1)
        #expect(fakeClient.createdCalls[0].mediaID == uploadedMediaID)
        let synced = try #require(stickerStore.stickers.first(where: { $0.id == localRecord.id }))
        #expect(synced.syncState == .synced)
        #expect(synced.sticker.mediaID == uploadedMediaID)

        await stager.close()
        await center.close()
        try await localStore.close()
    }
}
