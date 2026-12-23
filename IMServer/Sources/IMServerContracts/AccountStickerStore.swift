import Foundation
import IMCore

public enum StickerStoreError: Error, Equatable, Sendable {
    case invalid
    case unavailable
    case tooLarge
    case limitExceeded
    case corrupt
}

public protocol AccountStickerStore: Sendable {
    func list(account: UserID) async throws -> AccountStickerPage
    func createFromMessage(
        account: UserID,
        id: UUID,
        roomID: RoomID,
        messageID: MessageID,
        mediaID: MediaID,
        shortcuts: [String]
    ) async throws -> AccountSticker
    func update(
        account: UserID,
        id: UUID,
        request: AccountStickerUpdateRequest
    ) async throws -> AccountSticker
    func remove(account: UserID, id: UUID) async throws
    func authorizeStickerMedia(account: UserID, stickerID: UUID, mediaID: MediaID) async throws
    func readStickerBytes(account: UserID, stickerID: UUID) async throws -> (sticker: AccountSticker, data: Data)
}
