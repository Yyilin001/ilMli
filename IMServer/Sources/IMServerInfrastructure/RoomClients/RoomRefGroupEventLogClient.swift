import IMServerApplication
import IMServerContracts
import Foundation
import IMCore

/// 网关通过 RoomRef 读取房间事件，成员权限由房间查询路径校验。
public struct RoomRefGroupEventLogClient: Sendable, GatewayGroupEventLogHandling {
    private let service: GroupEventLogService

    public init(rooms: RoomRefQueryClient) {
        service = .init(store: RoomRefEventLogStore(rooms: rooms))
    }

    public func pull(roomID: RoomID, actorUserID: UserID,
                     afterRoomSequence: UInt64, pageSize: Int) async throws -> GroupEventLogPage {
        try await service.pull(roomID: roomID, actorUserID: actorUserID,
                               afterRoomSequence: afterRoomSequence, pageSize: pageSize)
    }

    public func pullTail(roomID: RoomID, actorUserID: UserID,
                         beforeRoomSequence: UInt64, pageSize: Int) async throws -> GroupEventTailLogPage {
        try await service.pullTail(roomID: roomID, actorUserID: actorUserID,
                                  beforeRoomSequence: beforeRoomSequence, pageSize: pageSize)
    }

    public func subscribe(roomID: RoomID, actorUserID: UserID) async throws -> GroupEventSubscription {
        try await service.subscribe(roomID: roomID, actorUserID: actorUserID)
    }

}

private struct RoomRefEventLogStore: GroupEventLogStore {
    let rooms: RoomRefQueryClient

    func pull(roomID: RoomID, actorUserID: UserID,
              afterRoomSequence: UInt64, pageSize: Int) async throws -> GroupEventLogPage {
        try await rooms.pull(roomID: roomID, actorUserID: actorUserID,
                             afterRoomSequence: afterRoomSequence, pageSize: pageSize)
    }

    func pullTail(roomID: RoomID, actorUserID: UserID,
                         beforeRoomSequence: UInt64, pageSize: Int) async throws -> GroupEventTailLogPage {
        try await rooms.pullTail(roomID: roomID, actorUserID: actorUserID,
                                  beforeRoomSequence: beforeRoomSequence, pageSize: pageSize)
    }

    func subscribe(roomID: RoomID, actorUserID: UserID) async throws -> GroupEventSubscription {
        try await rooms.subscribeEligibility(roomID: roomID, actorUserID: actorUserID)
    }
}
