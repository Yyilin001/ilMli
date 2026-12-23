import FluentKit
import Foundation
import IMCore
import IMServerApplication
import IMServerContracts
import SQLKit

/// Only routing metadata crosses the notification channel boundary.
public struct AccountAlert: Sendable {
    public let userID: UUID
    public let roomID: UUID
    public let messageID: UUID
    public let sequence: Int64
    public let isMention: Bool
    public let badge: Int
    public let now: Date
}

public enum PushChannelResult: Sendable, Equatable {
    case accepted
    case invalidEndpoint
    case retry
}

public protocol AccountNotificationChannel: Sendable {
    var provider: PushEndpointProvider { get }
    func send(_ alert: AccountAlert, to endpoint: PushDeviceEndpoint) async throws -> PushChannelResult
}

public enum NotificationChannelError: Error { case invalidConfiguration, timeout }

/// Shared eligibility, per-device idempotency, deadlines and generation-fenced invalidation.
/// Channel order determines preference if a device has more than one alert endpoint.
public struct AccountNotificationDeliverer: AccountNotificationDelivering {
    private let database: any Database
    private let endpointStore: any AccountPushEndpointListing
    private let channels: [any AccountNotificationChannel]
    private let sendTimeout: TimeInterval
    private let now: @Sendable () -> Date

    public init(database: any Database, endpointStore: any AccountPushEndpointListing,
                channels: [any AccountNotificationChannel], sendTimeout: TimeInterval = 10,
                now: @escaping @Sendable () -> Date = Date.init) throws {
        let providers = channels.map { $0.provider.rawValue }
        guard !channels.isEmpty, Set(providers).count == channels.count,
              !channels.contains(where: { $0.provider == .apnsVoip }),
              sendTimeout.isFinite, sendTimeout > 0, sendTimeout <= 30
        else { throw NotificationChannelError.invalidConfiguration }
        self.database = database
        self.endpointStore = endpointStore
        self.channels = channels
        self.sendTimeout = sendTimeout
        self.now = now
    }

    private struct Target: Sendable {
        let device: UUID
        let endpoint: PushDeviceEndpoint
        let channel: any AccountNotificationChannel
    }

    public func deliver(_ notification: AccountNotification) async throws -> AccountNotificationOutcome {
        try Task.checkCancellation()
        let currentNow = now()
        guard postgresTimestampCanEncode(currentNow),
              let sql = database as? any SQLDatabase,
              let userUUID = notification.userID.uuidValue,
              let roomUUID = notification.roomID.uuidValue,
              let messageUUID = notification.messageID.uuidValue,
              let roomSequence = Int64(exactly: notification.roomSequence),
              let membershipRevision = Int64(exactly: notification.membershipRevision)
        else {
            return .suppressed
        }

        guard let preflight = try await sql.raw("""
            WITH gate AS (
                SELECT (
                    NOT EXISTS (SELECT 1 FROM im.account_disables AS d WHERE d.user_id = \(bind: userUUID))
                    AND EXISTS (
                        SELECT 1 FROM im.rooms AS r
                        JOIN im.room_memberships AS active_m
                          ON active_m.room_id = r.room_id
                         AND active_m.user_id = \(bind: userUUID)
                         AND active_m.left_revision IS NULL
                         AND active_m.joined_revision <= r.membership_revision
                        WHERE r.room_id = \(bind: roomUUID)
                          AND r.dissolved_at IS NULL
                    )
                    AND EXISTS (
                        SELECT 1 FROM im.room_memberships AS hist_m
                        WHERE hist_m.room_id = \(bind: roomUUID)
                          AND hist_m.user_id = \(bind: userUUID)
                          AND hist_m.joined_revision <= \(bind: membershipRevision)
                          AND (hist_m.left_revision IS NULL OR hist_m.left_revision > \(bind: membershipRevision))
                    )
                    AND NOT EXISTS (
                        SELECT 1 FROM im.user_room_preferences AS pref
                        WHERE pref.room_id = \(bind: roomUUID)
                          AND pref.user_id = \(bind: userUUID)
                          AND pref.mute_until > \(bind: currentNow)
                    )
                    AND NOT EXISTS (
                        SELECT 1 FROM im.room_read_receipts AS rr
                        WHERE rr.room_id = \(bind: roomUUID)
                          AND rr.user_id = \(bind: userUUID)
                          AND rr.read_through_room_sequence >= \(bind: roomSequence)
                    )
                    AND EXISTS (
                        SELECT 1 FROM im.messages AS msg
                        WHERE msg.room_id = \(bind: roomUUID)
                          AND msg.message_id = \(bind: messageUUID)
                          AND msg.withdrawn_at IS NULL
                    )
                ) AS eligible
            )
            SELECT gate.eligible,
                   CASE
                       WHEN gate.eligible THEN ARRAY(
                           SELECT d.device_id
                           FROM im.account_notification_deliveries AS d
                           WHERE d.user_id = \(bind: userUUID)
                             AND d.source_event_id = \(bind: notification.eventID)
                       )::uuid[]
                       ELSE ARRAY[]::uuid[]
                   END AS completed_device_ids
            FROM gate
            """).first(decoding: NotificationPreflightRow.self),
              preflight.eligible
        else {
            return .suppressed
        }

        try Task.checkCancellation()
        var seen = Set(preflight.completedDeviceIDs)
        var pending: [Target] = []
        for channel in channels {
            let endpoints = try await endpointStore.activeEndpoints(
                for: notification.userID, provider: channel.provider, now: currentNow)
            for endpoint in endpoints {
                guard endpoint.provider == channel.provider, let device = endpoint.deviceID.uuidValue
                else { throw PushDeviceEndpointError.malformedPersistence }
                if seen.insert(device).inserted {
                    pending.append(Target(device: device, endpoint: endpoint, channel: channel))
                }
            }
        }
        guard !pending.isEmpty else { return seen.isEmpty ? .suppressed : .accepted }
        let badgeCount = try await queryAccountUnreadBadgeCount(
            userUUID: userUUID,
            now: currentNow,
            on: sql
        )
        let alert = AccountAlert(userID: userUUID, roomID: roomUUID, messageID: messageUUID,
                                 sequence: roomSequence, isMention: notification.isMention, badge: badgeCount, now: currentNow)
        var anyTransientFailure = false
        var anyDelivered = !preflight.completedDeviceIDs.isEmpty
        var receipts: [DeliveryReceipt] = []
        var endpointsToDisable: [PushDeviceEndpoint] = []

        if pending.count == 1 {
            let item = pending[0]
            switch try await send(item, alert: alert) {
            case .delivered(let receipt):
                anyDelivered = true
                receipts.append(receipt)
            case .terminalRejected(let endpoint, let receipt):
                endpointsToDisable.append(endpoint)
                receipts.append(receipt)
            case .transientFailure:
                anyTransientFailure = true
            }
        } else if !pending.isEmpty {
            let maxConcurrentEndpoints = min(8, pending.count)
            try await withThrowingTaskGroup(of: EndpointSendOutcome.self) { group in
                var iterator = pending.makeIterator()

                func enqueueNext() throws {
                    guard let item = iterator.next() else { return }
                    try Task.checkCancellation()
                    group.addTask {
                        try await send(item, alert: alert)
                    }
                }

                for _ in 0..<maxConcurrentEndpoints {
                    try enqueueNext()
                }

                while let outcome = try await group.next() {
                    switch outcome {
                    case .delivered(let receipt):
                        anyDelivered = true
                        receipts.append(receipt)
                    case .terminalRejected(let endpoint, let receipt):
                        endpointsToDisable.append(endpoint)
                        receipts.append(receipt)
                    case .transientFailure:
                        anyTransientFailure = true
                    }
                    try enqueueNext()
                }
            }
        }

        for endpoint in endpointsToDisable {
            try await endpointStore.disable(endpoint, now: now())
        }
        if !receipts.isEmpty {
            try await recordDeliveries(
                userID: userUUID,
                sourceEventID: notification.eventID,
                receipts: receipts,
                on: sql
            )
        }

        if anyTransientFailure {
            return .retry
        }
        return anyDelivered ? .accepted : .suppressed
    }

    private func send(_ target: Target, alert: AccountAlert) async throws -> EndpointSendOutcome {
        try Task.checkCancellation()
        let endpoint = target.endpoint
        do {
            let result = try await withThrowingTaskGroup(of: PushChannelResult.self) { group in
                group.addTask { try await target.channel.send(alert, to: endpoint) }
                group.addTask {
                    try await Task.sleep(for: .seconds(sendTimeout))
                    throw NotificationChannelError.timeout
                }
                defer { group.cancelAll() }
                return try await group.next() ?? .retry
            }
            switch result {
            case .accepted:
                return .delivered(.init(deviceID: target.device, generation: endpoint.generation, status: "sent"))
            case .invalidEndpoint:
                return .terminalRejected(endpoint, .init(deviceID: target.device, generation: endpoint.generation, status: "suppressed"))
            case .retry: return .transientFailure
            }
        } catch is CancellationError { throw CancellationError() }
        catch { return .transientFailure }
    }

    private func recordDeliveries(
        userID: UUID,
        sourceEventID: UUID,
        receipts: [DeliveryReceipt],
        on sql: any SQLDatabase
    ) async throws {
        guard !receipts.isEmpty else { return }
        let recordedAt = now()
        guard postgresTimestampCanEncode(recordedAt) else { return }
        if receipts.count == 1 {
            let receipt = receipts[0]
            try await sql.raw("""
                INSERT INTO im.account_notification_deliveries
                    (user_id, source_event_id, device_id, endpoint_generation, status, delivered_at)
                VALUES
                    (\(bind: userID), \(bind: sourceEventID), \(bind: receipt.deviceID),
                     \(bind: receipt.generation), \(bind: receipt.status), \(bind: recordedAt))
                ON CONFLICT (user_id, source_event_id, device_id) DO NOTHING
                """).run()
            return
        }
        let deviceIDs = receipts.map(\.deviceID)
        let generations = receipts.map(\.generation)
        let statuses = receipts.map(\.status)
        try await sql.raw("""
            INSERT INTO im.account_notification_deliveries
                (user_id, source_event_id, device_id, endpoint_generation, status, delivered_at)
            SELECT \(bind: userID),
                   \(bind: sourceEventID),
                   batch.device_id,
                   batch.endpoint_generation,
                   batch.status,
                   \(bind: recordedAt)
            FROM unnest(\(bind: deviceIDs)::uuid[], \(bind: generations)::uuid[], \(bind: statuses)::text[])
                AS batch(device_id, endpoint_generation, status)
            ON CONFLICT (user_id, source_event_id, device_id) DO NOTHING
            """).run()
    }
}

private struct DeliveryReceipt: Sendable {
    let deviceID: UUID
    let generation: UUID
    let status: String
}

private enum EndpointSendOutcome: Sendable {
    case delivered(DeliveryReceipt)
    case terminalRejected(PushDeviceEndpoint, DeliveryReceipt)
    case transientFailure
}

private struct NotificationPreflightRow: Decodable {
    let eligible: Bool
    let completedDeviceIDs: [UUID]

    enum CodingKeys: String, CodingKey {
        case eligible
        case completedDeviceIDs = "completed_device_ids"
    }
}
