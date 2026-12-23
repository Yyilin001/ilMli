import Foundation
import IMCore

enum AccountRoute: Hashable {
    case favorites
    case stickers
    case resources
    case favoriteDetail(UUID)
    case privacy
    case deviceSessions
    case accountSecurity
    case settings
}

enum AccountResourceRoute: Hashable {
    case directory(room: RoomID?)
    case transfers
    case storage
    case network
    case detail(ResourceKey)
}
