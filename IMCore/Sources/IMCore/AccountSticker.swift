import Foundation

public enum AccountStickerLimits {
    public static let maxShortcutsPerSticker = 5
    public static let maxShortcutLength = 16
    public static let maxStickerBytes: Int64 = 10 * 1_024 * 1_024
    public static let maxStickerCount = 500

    /// Trims whitespace, drops empty/newline-containing entries, enforces length
    /// bounds, deduplicates case-insensitively while preserving order, and caps
    /// at `maxShortcutsPerSticker`.
    public static func normalizeShortcuts(_ raw: [String]) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        result.reserveCapacity(min(raw.count, maxShortcutsPerSticker))
        for item in raw {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.contains(where: \.isNewline),
                  trimmed.count <= maxShortcutLength else {
                continue
            }
            let key = trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            guard seen.insert(key).inserted else { continue }
            result.append(trimmed)
            if result.count >= maxShortcutsPerSticker { break }
        }
        return result
    }
}

/// An account-owned saved sticker referencing an immutable media blob.
/// Multiple devices sync the same collection; deduplication keys on
/// `(checksum, byteCount)` so identical images/GIFs are never uploaded or stored twice.
public struct AccountSticker: Hashable, Codable, Sendable, Identifiable {
    public let id: UUID
    public let mediaID: MediaID
    public let contentType: String
    public let byteCount: Int64
    public let checksum: ResourceChecksum
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let shortcuts: [String]
    public let sortOrder: Int64
    public let createdAtMS: Int64
    public let updatedAtMS: Int64

    public var isAnimated: Bool {
        MediaPresentation.kind(forContentType: contentType) == .animatedImage
    }

    public var preferredFileExtension: String {
        switch contentType.lowercased() {
        case "image/gif": "gif"
        case "image/png": "png"
        case "image/webp": "webp"
        case "image/heic": "heic"
        default: "jpg"
        }
    }

    public var stickerDisplayName: String {
        "sticker.\(preferredFileExtension)"
    }

    public init(
        id: UUID,
        mediaID: MediaID,
        contentType: String,
        byteCount: Int64,
        checksum: ResourceChecksum,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        shortcuts: [String] = [],
        sortOrder: Int64,
        createdAtMS: Int64,
        updatedAtMS: Int64
    ) {
        self.id = id
        self.mediaID = mediaID
        self.contentType = contentType
        self.byteCount = byteCount
        self.checksum = checksum
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.shortcuts = AccountStickerLimits.normalizeShortcuts(shortcuts)
        self.sortOrder = sortOrder
        self.createdAtMS = createdAtMS
        self.updatedAtMS = updatedAtMS
    }
}

public enum AccountStickerCreateSource: Hashable, Codable, Sendable {
    case message(roomID: RoomID, messageID: MessageID, mediaID: MediaID)
}

public struct AccountStickerCreateRequest: Hashable, Codable, Sendable {
    public let source: AccountStickerCreateSource
    public let shortcuts: [String]

    public init(source: AccountStickerCreateSource, shortcuts: [String] = []) {
        self.source = source
        self.shortcuts = AccountStickerLimits.normalizeShortcuts(shortcuts)
    }
}

public struct AccountStickerUpdateRequest: Hashable, Codable, Sendable {
    public let shortcuts: [String]?
    public let sortOrder: Int64?

    public init(shortcuts: [String]? = nil, sortOrder: Int64? = nil) {
        self.shortcuts = shortcuts.map(AccountStickerLimits.normalizeShortcuts)
        self.sortOrder = sortOrder
    }
}

public struct AccountStickerPage: Hashable, Codable, Sendable {
    public let items: [AccountSticker]
    public let serverTimeMS: Int64

    public init(items: [AccountSticker], serverTimeMS: Int64) {
        self.items = items
        self.serverTimeMS = serverTimeMS
    }
}
