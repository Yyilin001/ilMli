import Foundation
import IMActorContracts

/// Registration and callbacks use one session per physical owner. Only this
/// actor's driver mutates control state. The callback path can advance its own
/// serial while a control RPC is suspended, never a registration generation.
package actor ProfileInterestCoordinator {
    /// A later change to an outstanding key replaces its desired generation
    /// without moving the key to the tail or restarting its admission budget.
    struct PendingInterests {
        private var keys = Set<ProfileInterestKey>()
        private var queue: [(key: ProfileInterestKey, since: ContinuousClock.Instant)] = []
        private var head = 0
        var count: Int { keys.count }
        var isEmpty: Bool { keys.isEmpty }
        var oldest: ContinuousClock.Instant? { isEmpty ? nil : queue[head].since }

        mutating func insert(_ key: ProfileInterestKey, at instant: ContinuousClock.Instant) throws {
            guard !keys.contains(key) else { return }
            guard count < 100_000 else { throw ProfileRouteError.full }
            keys.insert(key)
            queue.append((key, instant))
        }

        mutating func popFirst() -> ProfileInterestKey? {
            guard !isEmpty else { return nil }
            let key = queue[head].key
            keys.remove(key)
            head += 1
            if isEmpty || (head >= 512 && head * 2 >= queue.count) {
                queue.removeFirst(head)
                head = 0
            }
            return key
        }
    }

    private struct Probe {
        let id: UInt64
        let started: ContinuousClock.Instant
        let generations: ProfileBindings
    }
    private final class Lane {
        let stream: UInt64
        let session = UUID().uuidString
        var serial: UInt64 = 0, delivered: UInt64 = 0
        var receiving = false
        var previous: (request: Data, reply: Data)?
        let opened = ContinuousClock.now
        var installing = false
        var dirty = PendingInterests()
        var covered: ProfileBindings = [:]
        var confirmedUntil: ContinuousClock.Instant = .now
        var registered: ProfileBindings = [:]
        var probes: [Probe] = []
        var confirmed: ContinuousClock.Instant?
        var nextProbe: ContinuousClock.Instant = .now
        var nextCheck: ContinuousClock.Instant = .now
        init(_ stream: UInt64) { self.stream = stream }
    }

    private let authors: AuthorPresentationRuntime
    private let descriptor: GatewayRealtimeDescriptor
    private let port: ProfileShardPort
    private let checkLease: @Sendable () async throws -> ProfilePublisherLease?
    private let registrationTimeout: Duration
    private var lease: ProfilePublisherLease?
    private var sessions: [ProfileHost: Lane] = [:]
    private var routes: [Int: RealtimeShardDescriptor] = [:]
    private var desired: ProfileBindings = [:]
    private var stream: UInt64 = 0
    private var activated = false, closed = false
    private var failures = 0, controls = 0, subscriptions = 0, removals = 0, duplicates = 0
    private var latestControl: ContinuousClock.Instant = .now
    private var deadline: ContinuousClock.Instant = .now
    private var coverage = 0
    private enum Interruption: String, Error, CaseIterable {
        case lease, directory, capacity, registration, proof, control
    }
    private var interruptionReasons: [Interruption: Int] = [:]
    private var interruptedAt: ContinuousClock.Instant?

    package init(authors: AuthorPresentationRuntime, descriptor: GatewayRealtimeDescriptor,
                 port: ProfileShardPort,
                 registrationTimeout: Duration = .seconds(2),
                 checkLease: @escaping @Sendable () async throws -> ProfilePublisherLease?) {
        self.registrationTimeout = registrationTimeout
        self.authors = authors
        self.descriptor = descriptor
        self.port = port
        self.checkLease = checkLease
    }

    package func run() async {
        let updates = authors.dispatcher.profileInterestUpdates
        let (ticks, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let changes = Task {
            for await _ in updates {
                do { try await Task.sleep(for: .milliseconds(25)) } catch { break }
                wake.yield(())
            }
        }
        let timer = Task {
            while !Task.isCancelled {
                wake.yield(())
                do { try await Task.sleep(for: .milliseconds(100)) } catch { break }
            }
        }
        for await _ in ticks {
            if Task.isCancelled || closed { break }
            do { try await reconcile() }
            catch {
                if Task.isCancelled { break }
                failures += 1
                if activated {
                    let reason: Interruption
                    if let cause = error as? Interruption { reason = cause }
                    else if case ProfileRouteError.full = error { reason = .capacity }
                    else { reason = .control }
                    interruptionReasons[reason, default: 0] += 1
                    interruptedAt = .now
                }
                sessions.removeAll()
                lease = nil
                coverage = 0
                activated = false
                await authors.routeUnavailable(interrupted: true)
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        closed = true
        sessions.removeAll()
        changes.cancel()
        timer.cancel()
        wake.finish()
        await changes.value
        await timer.value
        await authors.routeUnavailable(interrupted: false)
    }

    private func reconcile() async throws {
        let received = ContinuousClock.now
        let update = await authors.dispatcher.takeProfileInterestChanges(full: sessions.isEmpty)
        if !update.snapshot, update.changes.isEmpty, latestControl > .now { return }
        latestControl = .now + .milliseconds(175)
        if lease == nil || (lease?.validUntil ?? .now) < .now + .seconds(1) {
            guard let value = try? await checkLease(), value.validUntil > .now,
                  lease?.isSameTerm(as: value) != false else { throw Interruption.lease }
            lease = value
        }
        guard let lease else { throw ProfileRouteError.unavailable }
        let began = ContinuousClock.now
        let next = await port.snapshot()
        guard let initial = next.values.min(by: { $0.token.partitionID < $1.token.partitionID }) else {
            throw Interruption.directory
        }
        for (id, old) in routes where sessions[old.token.host] != nil && old.token != next[id]?.token {
            throw Interruption.directory
        }
        routes = next
        var destinations: [ProfileHost: RealtimeShardDescriptor] = [:]
        for value in next.values { destinations[value.token.host] = value }
        if update.snapshot {
            desired = update.changes
            guard desired.count <= 100_000 else { throw ProfileRouteError.full }
            for lane in sessions.values {
                for key in lane.registered.keys where desired[key] == nil {
                    try lane.dirty.insert(key, at: received)
                }
            }
        }
        for (key, generation) in update.changes {
            guard let host = next[key.partitionID()]?.token.host else { throw Interruption.directory }
            if !update.snapshot {
                if generation > 0 { desired[key] = generation } else { desired.removeValue(forKey: key) }
            }
            if sessions[host] == nil, generation > 0 {
                stream += 1
                sessions[host] = Lane(stream)
            }
            if let lane = sessions[host], lane.registered[key] != desired[key] {
                try lane.dirty.insert(key, at: received)
            }
        }
        guard desired.count <= 100_000,
              sessions.values.reduce(0, { $0 + $1.dirty.count }) <= 200_000 else { throw ProfileRouteError.full }
        // One control session proves liveness on an empty Gateway. No fake
        // key is installed. After that, idle peers only need a sparse renewal.
        if sessions.isEmpty {
            stream += 1
            sessions[initial.token.host] = Lane(stream)
        }
        deadline = min(lease.validUntil, began + .milliseconds(next.values.map(\.remainingLeaseMilliseconds).min() ?? 0))
        for host in Array(sessions.keys) {
            try Task.checkCancellation()
            guard let lane = sessions[host], let target = destinations[host] else { throw ProfileRouteError.stale }
            if lane.serial == 0 { _ = try await control(.open, lane, lease, target) }
            if !lane.dirty.isEmpty { try await synchronize(lane: lane, lease: lease, target: target) }
            let idle = lane.registered.isEmpty && lane.dirty.isEmpty
            if idle && sessions.count > 1 {
                _ = try await control(.close, lane, lease, target)
                sessions.removeValue(forKey: host)
                continue
            }
            guard lane.nextCheck <= .now else { continue }
            let dormant = idle && activated
            let probing = !dormant && lane.nextProbe <= .now
            let start = ContinuousClock.now
            let ack = try await control(probing ? .probe : .update, lane, lease, target)
            guard let proof = ack.parts.first, proof.serial <= lane.delivered else { throw ProfileRouteError.stale }
            if probing {
                lane.probes.append(.init(id: ack.challenge, started: start, generations: lane.registered))
                lane.nextProbe = start + .milliseconds(500)
            }
            lane.nextCheck = start + .milliseconds(dormant ? 800 : 175)
            if dormant {
                // A live term and an empty queue suffice for zero keys.
                // No proof is minted or transferred to a later subscription.
                lane.confirmed = start
                continue
            }
            lane.probes.removeAll { $0.started + .seconds(1) <= .now }
            if ack.caughtUp, proof.serial == lane.delivered,
               let success = lane.probes.last(where: { $0.id <= proof.expected }) {
                lane.confirmed = success.started
                lane.confirmedUntil = min(deadline, success.started + .seconds(1))
                lane.covered = success.generations.filter { lane.registered[$0.key] == $0.value }
                lane.probes.removeAll { $0.id <= success.id }
                await authors.dispatcher.confirmProfileCoverage(lane.covered, until: lane.confirmedUntil)
            }
            // Even a first proof can be lost. A responsive control endpoint
            // with an unacknowledged tail must rebuild the session.
            if (lane.confirmed ?? lane.opened) + .seconds(2) <= .now { throw Interruption.proof }
        }
        guard deadline > .now, !Task.isCancelled else { throw ProfileRouteError.stale }
        coverage = sessions.values.reduce(0) { $0 + ($1.confirmedUntil > .now ? $1.covered.count : 0) }
        guard !activated, coverage == desired.count, !sessions.isEmpty,
              sessions.values.allSatisfy({ $0.dirty.isEmpty && $0.confirmedUntil > .now }) else { return }
        activated = true
        interruptedAt = nil
        await authors.routeReady()
    }

    private func synchronize(lane: Lane, lease: ProfilePublisherLease, target: RealtimeShardDescriptor) async throws {
        // A snapshot starts from an empty session. Each independently ACKed
        // delta is bounded. Yield to probes and lease refresh between bursts.
        let stop = ContinuousClock.now + .milliseconds(75)
        for _ in 0..<8 {
            guard let oldest = lane.dirty.oldest, ContinuousClock.now < stop else { break }
            let expiry = oldest + registrationTimeout
            if activated && expiry <= .now { throw Interruption.registration }
            var delta: [(ProfileInterestKey, UInt64, Bool)] = []
            for _ in 0..<128 {
                guard let key = lane.dirty.popFirst() else { break }
                let generation = desired[key]
                if let generation, lane.registered[key] != generation { delta.append((key, generation, false)) }
                else if generation == nil, let old = lane.registered[key] { delta.append((key, old, true)) }
            }
            if delta.isEmpty { continue }
            let parts = try Dictionary(grouping: delta, by: { $0.0.partitionID() }).map { id, values in
                guard let token = routes[id]?.token, token.host == target.token.host else { throw ProfileRouteError.stale }
                return ProfilePart(token, values.map { ProfileKeyRecord($0.0, generation: $0.1, remove: $0.2) })
            }
            lane.installing = true
            defer { lane.installing = false }
            _ = try await control(.update, lane, lease, target, parts: parts)
            if activated && expiry <= .now { throw Interruption.registration }
            var added: ProfileBindings = [:]
            for (key, generation, remove) in delta {
                lane.covered.removeValue(forKey: key)
                if remove { lane.registered.removeValue(forKey: key); removals += 1 }
                else {
                    lane.registered[key] = generation
                    added[key] = generation
                    subscriptions += 1
                }
            }
            if !added.isEmpty {
                lane.nextCheck = .now
                await authors.routeAdded(added)
            }
        }
    }

    private func control(_ op: ProfileOperation, _ lane: Lane, _ lease: ProfilePublisherLease,
                         _ target: RealtimeShardDescriptor, parts: [ProfilePart] = []) async throws -> ProfilePacket {
        try Task.checkCancellation()
        lane.serial += 1
        var packet = ProfilePacket(op, stream: lane.stream, serial: lane.serial, session: lane.session, lease: lease)
        packet.parts = parts
        if op == .open {
            packet.callbackAddress = descriptor.address
            packet.callbackPort = UInt32(descriptor.port)
            packet.callbackReference = descriptor.endpointReference
        }
        controls += 1
        let result = try await profileExchange(packet) { [port] in try await port.send($0, target) }
        guard result.matches(lease), !closed, sessions[target.token.host] === lane else { throw ProfileRouteError.stale }
        return result
    }

    package func receive(from caller: GatewayRealtimeIdentity, bytes: Data) async throws -> Data {
        let packet = try ProfilePacket.decode(bytes)
        guard !closed, let lease, packet.matches(lease), packet.operation == ProfileOperation.deliver.rawValue,
              let peer = sessions[caller], peer.session == packet.nonce, peer.stream == packet.stream,
              !peer.receiving, deadline > .now else { throw ProfileRouteError.stale }
        // Reserve this lane before the first suspension. A second packet
        // cannot claim the same serial while registration is still pending.
        peer.receiving = true
        defer { peer.receiving = false }
        // The callback socket can beat the subscription ACK. Do not
        // mistake the newly installed generation for a removed one.
        while peer.installing {
            try await Task.sleep(for: .milliseconds(2))
            guard !closed, deadline > .now, sessions[caller] === peer else { throw ProfileRouteError.stale }
        }
        if packet.serial == peer.delivered, let old = peer.previous, old.request == bytes {
            duplicates += 1
            return old.reply
        }
        guard packet.serial == peer.delivered + 1 else { throw ProfileRouteError.stale }
        var changes: [AuthorProfileInvalidation] = []
        var generations: ProfileBindings = [:]
        for part in packet.parts {
            guard let token = routes[Int(part.partition)]?.token, token.host == caller else { throw ProfileRouteError.invalid }
            try part.validate(token)
            for item in part.keys {
                let value = try item.invalidation(partition: part.partition)
                guard item.generation > 0 else { throw ProfileRouteError.invalid }
                guard peer.registered[value.key] == item.generation else { continue }
                changes.append(value)
                generations[value.key] = item.generation
            }
        }
        await authors.applyRoute(changes, generations: generations)
        guard !closed, sessions[caller] === peer, deadline > .now, packet.matches(lease) else { throw ProfileRouteError.stale }
        let reply = try packet.ack().encoded()
        peer.delivered = packet.serial
        peer.previous = (bytes, reply)
        return reply
    }

    package func metrics() -> [String: Int] {
        var result = ["desired_keys": desired.count, "registered_keys": sessions.values.reduce(0) { $0 + $1.registered.count },
         "covered_keys": coverage, "control_total": controls, "registrations_total": subscriptions,
         "receiving_peers": sessions.values.filter(\.receiving).count,
         "removals_total": removals, "control_failures_total": failures, "delivery_duplicates_total": duplicates]
        for reason in Interruption.allCases {
            result["interruption_\(reason.rawValue)_total"] = interruptionReasons[reason, default: 0]
        }
        result["interrupted_seconds"] = interruptedAt.map { Int($0.duration(to: .now).components.seconds) } ?? 0
        return result
    }
}
