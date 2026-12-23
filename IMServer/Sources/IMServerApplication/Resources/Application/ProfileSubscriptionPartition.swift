import Foundation
import IMActorContracts

/// A single isolated turn validates the complete physical batch, updates the
/// reverse indexes and admits the next hop. No Journal subscription is touched.
package actor ProfileSubscriptionPartition {
    package struct Installation: Sendable {
        let token: RealtimeShardToken
        let deadline: ContinuousClock.Instant
        let qualification: UUID
        package init(token: RealtimeShardToken, deadline: ContinuousClock.Instant, qualification: UUID) {
            self.token = token
            self.deadline = deadline
            self.qualification = qualification
        }
    }

    private struct Receipt {
        let request: Data
        let reply: Data
        let serial: UInt64
    }

    private final class Subscription {
        let id = UUID()
        let peer: GatewayRealtimeDescriptor
        let stream: UInt64
        let session: String
        var control: Receipt?
        var members: ProfileBindings = [:]
        var pending: [(AuthorProfileInvalidation, UInt64)] = []
        var delivered: UInt64 = 0
        var expires: ContinuousClock.Instant = .now
        init(peer: GatewayRealtimeDescriptor, stream: UInt64, session: String) {
            self.peer = peer
            self.stream = stream
            self.session = session
        }
    }

    private let qualification: @Sendable () -> UUID?
    private let checkLease: @Sendable () async throws -> ProfilePublisherLease?
    private let validateCallback: @Sendable (GatewayRealtimeDescriptor) throws -> Void
    private let callback: @Sendable (Data, GatewayRealtimeDescriptor) async throws -> Data
    private let limit: Int
    private var installed: [Int: Installation] = [:]
    private var tokens: [Int: RealtimeShardToken] = [:]
    private var lease: ProfilePublisherLease?
    private var recheck: ContinuousClock.Instant = .now, liveUntil: ContinuousClock.Instant = .now
    private var sourceStream: UInt64 = 0, through: UInt64 = 0, challenge: UInt64 = 0, proven: UInt64 = 0
    private var sourceSession = ""
    private var last: Receipt?
    private var sessions: [ProfileHost: Subscription] = [:]
    // Do not let a delayed open resurrect a retired session. The high
    // watermark survives queue eviction and rebinds within this lease.
    private var opened: [ProfileHost: UInt64] = [:]
    private var subscribers: [ProfileInterestKey: Set<ProfileHost>] = [:]
    private var tasks: [ProfileHost: Task<Void, Never>] = [:]
    private var count = 0, hits = 0, misses = 0, evictions = 0, deliveries = 0, rejected = 0
    private var closed = false
    private var ready: [ProfileHost] = []
    private var partitionDeadline: ContinuousClock.Instant = .now
    private var boundGeneration: UUID?
    private var sourceBytes = 0, controlBytes = 0, deliveryBytes = 0

    package init(limit: Int = 200_000, qualification: @escaping @Sendable () -> UUID?,
                 checkLease: @escaping @Sendable () async throws -> ProfilePublisherLease?,
                 validateCallback: @escaping @Sendable (GatewayRealtimeDescriptor) throws -> Void,
                 callback: @escaping @Sendable (Data, GatewayRealtimeDescriptor) async throws -> Data) {
        self.limit = limit
        self.qualification = qualification
        self.checkLease = checkLease
        self.validateCallback = validateCallback
        self.callback = callback
    }

    package func install(_ values: [Installation]) {
        let next = Dictionary(uniqueKeysWithValues: values.map { ($0.token.partitionID, $0) })
        if tokens.contains(where: { id, token in
            next[id]?.token != token || installed[id]?.qualification != next[id]?.qualification ||
                (installed[id]?.deadline ?? .now) <= .now
        }) { reset() }
        installed = next
        partitionDeadline = tokens.keys.compactMap { next[$0]?.deadline }.min() ?? .now
    }

    private func reset() {
        for task in tasks.values { task.cancel() }
        ready.removeAll()
        sessions.removeAll()
        subscribers.removeAll()
        count = 0
        tokens.removeAll()
        last = nil
        challenge = 0
        proven = 0
        through = 0
        liveUntil = .now
    }

    private func remove(_ host: ProfileHost) {
        guard let subscription = sessions.removeValue(forKey: host) else { return }
        ready.removeAll { $0 == host }
        tasks[host]?.cancel()
        for key in subscription.members.keys { unsubscribe(host, key) }
    }

    private func unsubscribe(_ host: ProfileHost, _ key: ProfileInterestKey) {
        if subscribers[key]?.remove(host) != nil { count -= 1 }
        if subscribers[key]?.isEmpty == true { subscribers.removeValue(forKey: key) }
    }

    private func valid() -> Bool {
        guard !closed, let generation = qualification(), let lease, lease.validUntil > .now,
              !tokens.isEmpty, liveUntil > .now else { return false }
        // install invalidates the entire binding on any changed token or
        // generation and computes the earliest deadline for the exact set.
        return boundGeneration == generation && partitionDeadline > .now
    }

    package func receive(from caller: GatewayRealtimeIdentity, bytes: Data) async throws -> Data {
        do {
            let packet = try ProfilePacket.decode(bytes)
            guard !closed, let op = ProfileOperation(rawValue: packet.operation) else { throw ProfileRouteError.invalid }
            switch op {
            case .bind, .advance:
                sourceBytes += bytes.count
                if recheck <= .now || lease.map({ !packet.matches($0) }) != false {
                    let observed = ContinuousClock.now
                    guard let proof = try await checkLease(), !closed, packet.matches(proof), proof.identity == caller,
                          proof.epoch >= (lease?.epoch ?? 0) else { throw ProfileRouteError.stale }
                    if lease?.isSameTerm(as: proof) != true {
                        reset()
                        sourceStream = 0
                        opened.removeAll()
                    }
                    lease = proof
                    recheck = observed + .milliseconds(500)
                }
                guard let lease, packet.matches(lease), lease.identity == caller else { throw ProfileRouteError.stale }
                return try source(op, packet, bytes)
            case .open, .update, .probe, .close:
                controlBytes += bytes.count
                guard valid(), let lease, packet.matches(lease) else { throw ProfileRouteError.unavailable }
                return try control(op, packet, bytes, caller)
            default: throw ProfileRouteError.invalid
            }
        } catch { rejected += 1; throw error }
    }

    private func source(_ op: ProfileOperation, _ packet: ProfilePacket, _ bytes: Data) throws -> Data {
        if let last, packet.stream == sourceStream, packet.serial == last.serial {
            guard valid(), last.request == bytes else { throw ProfileRouteError.stale }
            return last.reply
        }
        if op == .bind {
            guard packet.stream > sourceStream, packet.serial == 1, packet.challenge == 0, !packet.parts.isEmpty,
                  let generation = qualification() else { throw ProfileRouteError.stale }
            var bound: [Int: RealtimeShardToken] = [:]
            for part in packet.parts {
                let id = Int(part.partition)
                guard part.keys.isEmpty, let value = installed[id], value.deadline > .now,
                      value.qualification == generation else { throw ProfileRouteError.stale }
                try part.validate(value.token)
                bound[id] = value.token
            }
            reset()
            sourceStream = packet.stream
            sourceSession = packet.nonce
            tokens = bound
            boundGeneration = generation
            partitionDeadline = bound.keys.compactMap { installed[$0]?.deadline }.min() ?? .now
        } else {
            guard valid(), packet.stream == sourceStream, packet.nonce == sourceSession, let last,
                  packet.serial == last.serial &+ 1, packet.challenge <= challenge,
                  packet.through >= through || (packet.through == 0 && !packet.caughtUp) else {
                throw ProfileRouteError.stale
            }
            var records: [AuthorProfileInvalidation] = []
            for part in packet.parts {
                try part.validate(tokens[Int(part.partition)])
                for key in part.keys {
                    guard key.generation == 0, key.sequence > through,
                          packet.through == 0 || key.sequence <= packet.through else { throw ProfileRouteError.invalid }
                    records.append(try key.invalidation(partition: part.partition))
                }
            }
            for change in records {
                let hosts = subscribers[change.key] ?? []
                if hosts.isEmpty { misses += 1 }
                for host in hosts {
                    guard let peer = sessions[host], let generation = peer.members[change.key] else { continue }
                    // Each queued item has two UUIDs and bounded integer fields.
                    // A maximum of 64 peers * 1024 items, including the in-flight prefix.
                    guard peer.expires > .now, peer.pending.count < 1024 else {
                        evictions += 1
                        remove(host)
                        continue
                    }
                    hits += 1
                    if peer.pending.isEmpty && tasks[host] == nil { ready.append(host) }
                    peer.pending.append((change, generation))
                }
            }
        }
        if packet.through != 0 { through = packet.through }
        if packet.caughtUp { proven = max(proven, packet.challenge) }
        liveUntil = .now + .seconds(2)
        for (host, subscription) in sessions where subscription.expires <= .now { remove(host) }
        pump()
        var ack = packet.ack()
        ack.challenge = challenge
        let reply = try ack.encoded()
        last = .init(request: bytes, reply: reply, serial: packet.serial)
        return reply
    }

    private func control(_ op: ProfileOperation, _ packet: ProfilePacket, _ bytes: Data, _ host: ProfileHost) throws -> Data {
        if let old = sessions[host], packet.stream == old.stream, let ack = old.control, packet.serial == ack.serial {
            guard ack.request == bytes, old.expires > .now else { throw ProfileRouteError.stale }
            return ack.reply
        }
        if op == .open {
            guard packet.stream > (opened[host] ?? 0), packet.serial == 1, packet.parts.isEmpty,
                  opened[host] != nil || opened.count < 4096,
                  sessions[host] != nil || sessions.count < 64 else { throw ProfileRouteError.full }
            let descriptor = GatewayRealtimeDescriptor(identity: host, endpointReference: packet.callbackReference,
                                                       address: packet.callbackAddress, port: Int(packet.callbackPort))
            try descriptor.validate()
            try validateCallback(descriptor)
            remove(host)
            opened[host] = packet.stream
            sessions[host] = Subscription(peer: descriptor, stream: packet.stream, session: packet.nonce)
        }
        guard let peer = sessions[host], peer.stream == packet.stream, peer.session == packet.nonce,
              op == .open || peer.expires > .now,
              packet.serial == (peer.control?.serial ?? 0) &+ 1 else { throw ProfileRouteError.stale }
        if op == .close {
            remove(host)
            return try packet.ack().encoded()
        }
        if op == .update {
            var changes: ProfileBindings = [:]
            var growth = 0
            for part in packet.parts {
                try part.validate(tokens[Int(part.partition)])
                for record in part.keys {
                    let key = try record.interest(partition: part.partition)
                    guard record.generation > 0, changes[key] == nil, record.target.isEmpty,
                          record.field == 0, record.revision == 0, record.sequence == 0,
                          record.remove ? peer.members[key] == record.generation : record.generation > (peer.members[key] ?? 0)
                    else { throw ProfileRouteError.invalid }
                    growth += record.remove ? -1 : (peer.members[key] == nil ? 1 : 0)
                    changes[key] = record.remove ? 0 : record.generation
                }
            }
            guard count + growth <= limit, peer.members.count + growth <= 100_000 else { throw ProfileRouteError.full }
            for (key, generation) in changes {
                if generation == 0 {
                    peer.members.removeValue(forKey: key)
                    unsubscribe(host, key)
                } else {
                    peer.members[key] = generation
                    if subscribers[key, default: []].insert(host).inserted { count += 1 }
                }
            }
        } else if !packet.parts.isEmpty { throw ProfileRouteError.invalid }
        if op == .probe { challenge += 1 }
        peer.expires = .now + .seconds(4)
        var ack = packet.ack()
        ack.through = through
        ack.challenge = challenge
        ack.caughtUp = peer.pending.isEmpty
        var proof = ProfilePart()
        proof.expected = proven
        proof.serial = peer.delivered
        ack.parts = [proof]
        let reply = try ack.encoded()
        peer.control = Receipt(request: bytes, reply: reply, serial: packet.serial)
        return reply
    }

    private func pump() {
        guard valid(), let lease else { return }
        // Each of the at most 64 peers appears once. A hot peer rejoins
        // the tail after one batch so a cold peer cannot starve.
        while tasks.count < 4 && !ready.isEmpty {
            let host = ready.removeFirst()
            guard let peer = sessions[host], tasks[host] == nil, !peer.pending.isEmpty else { continue }
            let records = peer.pending.prefix(128)
            var packet = ProfilePacket(.deliver, stream: peer.stream, serial: peer.delivered + 1,
                                       session: peer.session, lease: lease)
            let grouped = Dictionary(grouping: records, by: { $0.0.key.partitionID() })
            for (id, values) in grouped {
                guard let token = tokens[id] else { continue }
                packet.parts.append(ProfilePart(token, values.map { ProfileKeyRecord($0.0, generation: $0.1) }))
            }
            let target = peer.peer, size = records.count, id = peer.id
            let batch = packet
            tasks[host] = Task { [callback] in
                let ack = try? await profileExchange(batch) { bytes in
                    await self.sent(bytes.count)
                    return try await callback(bytes, target)
                }
                self.complete(host, id: id, packet: batch, count: size, accepted: ack != nil)
            }
        }
    }

    private func sent(_ bytes: Int) { deliveryBytes += bytes }

    private func complete(_ host: ProfileHost, id: UUID, packet: ProfilePacket, count: Int, accepted: Bool) {
        tasks.removeValue(forKey: host)
        defer {
            if sessions[host]?.pending.isEmpty == false { ready.append(host) }
            pump()
        }
        guard let peer = sessions[host], peer.id == id, peer.session == packet.nonce, peer.stream == packet.stream else { return }
        guard accepted, valid(), peer.expires > .now, peer.delivered + 1 == packet.serial else {
            evictions += 1
            remove(host)
            return
        }
        peer.delivered = packet.serial
        peer.pending.removeFirst(count)
        deliveries += 1
    }

    package func metrics() -> [String: Int] {
        ["source_bytes_total": sourceBytes, "control_bytes_total": controlBytes,
         "delivery_bytes_total": deliveryBytes, "subscriptions": count, "subscribed_authors": subscribers.keys.filter { $0.kind == .author }.count,
         "subscribed_viewers": subscribers.keys.filter { $0.kind == .viewer }.count,
         "pending": sessions.values.reduce(0) { $0 + $1.pending.count }, "delivery_in_flight": tasks.count,
         "target_hits_total": hits, "target_misses_total": misses, "delivery_batches_total": deliveries,
         "delivery_evictions_total": evictions, "rejected_total": rejected]
    }

    package func close() async {
        closed = true
        reset()
        for task in tasks.values { await task.value }
    }
}
