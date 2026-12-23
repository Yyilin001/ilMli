import Foundation
import IMClientKit
import IMCore
import UserNotifications

/// 已送达系统通知的提取摘要，用于跨隔离域进行无副作用对账。
struct DeliveredNotificationDescriptor: Equatable, Sendable {
    let identifier: String
    let roomID: RoomID?
    let messageID: MessageID?
    let roomSequence: UInt64?

    init(
        identifier: String,
        roomID: RoomID?,
        messageID: MessageID?,
        roomSequence: UInt64?
    ) {
        self.identifier = identifier
        self.roomID = roomID
        self.messageID = messageID
        self.roomSequence = roomSequence
    }

    init(
        identifier: String,
        threadIdentifier: String,
        userInfo: [AnyHashable: Any]
    ) {
        let payload = PushNotificationAlertPayload(userInfo: userInfo)
        let resolvedRoom = PushNotificationAlertPayload.targetRoomID(from: userInfo)
            ?? (threadIdentifier.isEmpty ? nil : try? RoomID(threadIdentifier))
        let resolvedMessage = PushNotificationAlertPayload.targetMessageID(from: userInfo)
        let resolvedSequence = payload?.roomSequence ?? Self.extractRoomSequence(from: userInfo)
        self.init(
            identifier: identifier,
            roomID: resolvedRoom,
            messageID: resolvedMessage,
            roomSequence: resolvedSequence
        )
    }

    private static func extractRoomSequence(from userInfo: [AnyHashable: Any]) -> UInt64? {
        if let im = userInfo[PushNotificationAlertPayload.metadataKey] as? [AnyHashable: Any],
           let parsed = parseSequenceValue(im["room_sequence"]) {
            return parsed
        }
        return parseSequenceValue(userInfo["room_sequence"])
    }

    private static func parseSequenceValue(_ raw: Any?) -> UInt64? {
        if let seq = raw as? UInt64, seq > 0 { return seq }
        if let seq = raw as? Int, seq > 0 { return UInt64(seq) }
        if let seq = raw as? Int64, seq > 0 { return UInt64(seq) }
        if let num = raw as? NSNumber, num.int64Value > 0 { return UInt64(num.int64Value) }
        return nil
    }
}

/// 系统已送达通知中心抽象，默认委托给 `UNUserNotificationCenter.current()`，单测可注入内存桩。
protocol DeliveredNotificationCenterProviding: Sendable {
    func deliveredDescriptors() async -> [DeliveredNotificationDescriptor]
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
    func removeAllDeliveredNotifications()
}

struct SystemDeliveredNotificationCenter: DeliveredNotificationCenterProviding {
    func deliveredDescriptors() async -> [DeliveredNotificationDescriptor] {
        await Self.snapshot { complete in
            UNUserNotificationCenter.current().getDeliveredNotifications { notifications in
                complete(notifications.map { notification in
                    let request = notification.request
                    return DeliveredNotificationDescriptor(
                        identifier: request.identifier,
                        threadIdentifier: request.content.threadIdentifier,
                        userInfo: request.content.userInfo
                    )
                })
            }
        }
    }

    // 系统可能一直不回调。超时不移除通知，下次前台或同步时再按本地已读和撤回记录对账。
    static func snapshot(
        timeout: Duration = .seconds(2),
        request: (@escaping @Sendable ([DeliveredNotificationDescriptor]) -> Void) -> Void
    ) async -> [DeliveredNotificationDescriptor] {
        guard !Task.isCancelled else { return [] }
        let (results, continuation) = AsyncStream<[DeliveredNotificationDescriptor]>.makeStream(
            bufferingPolicy: .bufferingOldest(1)
        )
        let deadline = Task {
            do { try await Task.sleep(for: timeout) } catch { return }
            continuation.finish()
        }
        defer {
            deadline.cancel()
            continuation.finish()
        }
        request { descriptors in
            continuation.yield(descriptors)
            continuation.finish()
        }
        var iterator = results.makeAsyncIterator()
        return await iterator.next() ?? []
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func removeAllDeliveredNotifications() {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}

/// 轻量的已送达通知生命周期对账器：
/// - 退出登录时清空全部锁屏/通知中心残留提醒；
/// - 只清理本端或其他设备的已读水位覆盖的提醒。未读计数可能落后于刚到达的推送；
/// - 收到消息撤回时移除对应 `MessageID` 的已送达通知。
struct DeliveredNotificationReconciler: Sendable {
    static let shared = DeliveredNotificationReconciler()

    private let center: any DeliveredNotificationCenterProviding

    init(center: any DeliveredNotificationCenterProviding = SystemDeliveredNotificationCenter()) {
        self.center = center
    }

    func removeAllDelivered() {
        center.removeAllDeliveredNotifications()
    }

    func reconcileRead(roomID: RoomID, readThroughSequence: UInt64) async {
        let descriptors = await center.deliveredDescriptors()
        guard !descriptors.isEmpty else { return }
        let matched = descriptors.compactMap { descriptor -> String? in
            guard descriptor.roomID == roomID, let sequence = descriptor.roomSequence,
                  sequence <= readThroughSequence else { return nil }
            return descriptor.identifier
        }
        if !matched.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matched)
        }
    }

    func reconcileWithdrawnMessage(_ messageID: MessageID) async {
        await reconcileWithdrawnMessages([messageID])
    }

    func reconcileWithdrawnMessages(_ messageIDs: Set<MessageID>) async {
        guard !messageIDs.isEmpty else { return }
        let descriptors = await center.deliveredDescriptors()
        guard !descriptors.isEmpty else { return }
        let matched = descriptors.compactMap { descriptor -> String? in
            guard let candidate = descriptor.messageID, messageIDs.contains(candidate) else { return nil }
            return descriptor.identifier
        }
        if !matched.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matched)
        }
    }

    func reconcile(with localStore: GRDBLocalSyncStore) async {
        let descriptors = await center.deliveredDescriptors()
        guard !descriptors.isEmpty else { return }
        let candidateRooms = Set(descriptors.compactMap(\.roomID))
        let candidateMessages = Set(descriptors.compactMap(\.messageID))
        let status = try? await localStore.deliveredNotificationProjectionStatus(
            roomIDs: candidateRooms,
            messageIDs: candidateMessages
        )
        let matched = descriptors.compactMap { descriptor -> String? in
            if let roomID = descriptor.roomID, let sequence = descriptor.roomSequence,
               let watermark = status?.readThroughByRoom[roomID], sequence <= watermark {
                return descriptor.identifier
            }
            if let messageID = descriptor.messageID,
               status?.withdrawnMessageIDs.contains(messageID) == true {
                return descriptor.identifier
            }
            return nil
        }
        if !matched.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matched)
        }
    }
}
