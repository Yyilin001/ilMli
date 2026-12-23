import Foundation
import IMActorContracts
import IMCore
import SwiftProtobuf

typealias ProfilePacket = Im_Actor_V1_ProfileRoutePacket
typealias ProfilePart = Im_Actor_V1_ProfileRoutePart
typealias ProfileKeyRecord = Im_Actor_V1_ProfileRouteKey
typealias ProfileHost = GatewayRealtimeIdentity
package typealias ProfileBindings = [ProfileInterestKey: UInt64]

enum ProfileRouteError: Error { case stale, invalid, full, unavailable }

/// A stream covers one physical peer's exact set of partition leases.
/// Control revisions, delivery numbers and source cursors have distinct domains.
enum ProfileOperation: UInt32 {
    case bind = 1, advance, open, update, probe, close, deliver, receipt
}

package struct ProfileShardPort: Sendable {
    let snapshot: @Sendable () async -> [Int: RealtimeShardDescriptor]
    let send: @Sendable (Data, RealtimeShardDescriptor) async throws -> Data

    package init(snapshot: @escaping @Sendable () async -> [Int: RealtimeShardDescriptor],
                 send: @escaping @Sendable (Data, RealtimeShardDescriptor) async throws -> Data) {
        self.snapshot = snapshot
        self.send = send
    }
}

extension ProfilePacket {
    init(_ op: ProfileOperation, stream: UInt64, serial: UInt64, session: String, lease: ProfilePublisherLease? = nil) {
        self.init()
        self.operation = op.rawValue
        self.stream = stream
        self.serial = serial
        nonce = session
        if let lease {
            source = lease.sourceID.uuidString
            database = lease.databaseIncarnation.uuidString
            epoch = lease.epoch
            token = lease.token.uuidString
        }
    }

    func matches(_ lease: ProfilePublisherLease) -> Bool {
        source == lease.sourceID.uuidString && database == lease.databaseIncarnation.uuidString &&
            epoch == lease.epoch && token == lease.token.uuidString && lease.validUntil > .now
    }

    static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= 63 * 1024 else { throw ProfileRouteError.full }
        let value = try Self(serializedBytes: bytes)
        guard value.serial > 0, value.stream > 0, UUID(uuidString: value.nonce) != nil,
              value.parts.count <= 256, value.parts.reduce(0, { $0 + $1.keys.count }) <= 128,
              value.through <= UInt64(Int64.max), value.unknownFields.data.isEmpty,
              Set(value.parts.map(\.partition)).count == value.parts.count else { throw ProfileRouteError.invalid }
        return value
    }

    func receipt(_ reply: Data) throws -> Self {
        let ack = try Self.decode(reply)
        guard ack.operation == ProfileOperation.receipt.rawValue, ack.stream == stream, ack.serial == serial,
              ack.nonce == nonce, ack.source == source, ack.database == database,
              ack.epoch == epoch, ack.token == token else { throw ProfileRouteError.stale }
        return ack
    }

    func encoded() throws -> Data {
        let bytes = try serializedData()
        guard bytes.count <= 63 * 1024 else { throw ProfileRouteError.full }
        return bytes
    }

    func ack() -> Self {
        var value = self
        value.operation = ProfileOperation.receipt.rawValue
        value.parts = []
        value.callbackReference = Data()
        value.callbackAddress = ""
        value.callbackPort = 0
        return value
    }
}

extension ProfilePart {
    init(_ value: RealtimeShardToken, _ records: [ProfileKeyRecord] = []) {
        self.init()
        partition = UInt32(value.partitionID)
        epoch = value.epoch
        token = value.leaseToken.uuidString
        keys = records
    }

    func validate(_ value: RealtimeShardToken?) throws {
        guard let value, Int(partition) == value.partitionID, epoch == value.epoch,
              token == value.leaseToken.uuidString, unknownFields.data.isEmpty else { throw ProfileRouteError.stale }
    }
}

extension ProfileKeyRecord {
    init(_ key: ProfileInterestKey, generation: UInt64, remove: Bool = false) {
        self.init()
        kind = UInt32(key.kind.rawValue)
        id = key.userID.rawValue
        self.generation = generation
        self.remove = remove
    }

    init(_ change: AuthorProfileInvalidation, generation: UInt64 = 0) {
        self.init(change.key, generation: generation)
        target = change.target.rawValue
        field = UInt32(change.field.rawValue)
        sequence = change.sequence
        revision = change.revision
    }

    func interest(partition: UInt32) throws -> ProfileInterestKey {
        guard let raw = UInt8(exactly: kind), let kind = ProfileInterestKind(rawValue: raw),
              let uuid = UUID(uuidString: id), unknownFields.data.isEmpty else { throw ProfileRouteError.invalid }
        let key = ProfileInterestKey(kind: kind, userID: .init(uuid: uuid))
        guard key.partitionID() == Int(partition) else { throw ProfileRouteError.invalid }
        return key
    }

    func invalidation(partition: UInt32) throws -> AuthorProfileInvalidation {
        guard !remove, let raw = UInt8(exactly: field), let dimension = AuthorProfileInvalidation.Field(rawValue: raw),
              let uuid = UUID(uuidString: target) else { throw ProfileRouteError.invalid }
        return try .init(key: interest(partition: partition), target: .init(uuid: uuid),
                         field: dimension, sequence: sequence, revision: revision)
    }
}

/// The sender retries the identical operation once. A lost ACK cannot
/// allocate another batch number or extend the original proof deadline.
func profileExchange(_ packet: ProfilePacket, send: @Sendable (Data) async throws -> Data) async throws -> ProfilePacket {
    let bytes = try packet.encoded()
    do { return try packet.receipt(await send(bytes)) }
    catch {
        try await Task.sleep(for: .milliseconds(20))
        return try packet.receipt(await send(bytes))
    }
}
