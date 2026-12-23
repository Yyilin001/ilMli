import Foundation
import IMActorContracts

/// This is the last consumer of the dense global sequence. The two downstream
/// streams number frames, never filtered SQL rows. No per-partition empty RPC.
package actor ProfileSourceRouter {
    private struct Lane: Sendable {
        let tokens: Set<RealtimeShardToken>
        let stream: UInt64
        let session = UUID().uuidString
        var serial: UInt64 = 0
        var challenge: UInt64 = 0
        var heartbeat: ContinuousClock.Instant = .now
    }

    private struct Work: Sendable {
        let peer: RealtimeShardDescriptor
        let lane: Lane
        let records: [AuthorProfileInvalidation]
    }

    private struct Flight {
        let round: UUID
        let host: ProfileHost
        let task: Task<Void, Never>
    }

    private let port: ProfileShardPort
    private var lanes: [ProfileHost: Lane] = [:]
    private var active: ProfilePublisherLease?
    private var stream: UInt64 = 0
    private var rounds = 0, resets = 0, sent = 0, missed = 0, timeouts = 0

    // A timed-out RPC still owns a physical slot, including across a change
    // of the remote incarnation. Only the actual completion releases it.
    private var flights: [String: Flight] = [:]
    private var round: UUID?
    private var wake: AsyncStream<Void>.Continuation?

    package init(port: ProfileShardPort) { self.port = port }

    package func retired(_ lease: ProfilePublisherLease) async {
        guard active?.isSameTerm(as: lease) == true else { return }
        active = nil
        lanes.removeAll()
        wake?.finish()
        let draining = flights.values.map(\.task)
        for task in draining { task.cancel() }
        for task in draining { await task.value }
    }

    package func metrics() -> [String: Int] {
        ["source_packets_total": rounds, "source_resets_total": resets,
         "source_records_total": sent, "source_unbound_total": missed, "source_peers": lanes.count,
         "source_in_flight": flights.count, "source_timeouts_total": timeouts]
    }

    package func publish(_ lease: ProfilePublisherLease, batch: AuthorProfileChangeBatch) async throws {
        try Task.checkCancellation()
        guard round == nil else { throw ProfileRouteError.full }
        if batch.resetRequired {
            lanes.removeAll()
            active = lease
        }
        guard active?.isSameTerm(as: lease) == true, lease.validUntil > .now else { throw ProfileRouteError.stale }
        let id = UUID()
        round = id
        defer { round = nil }
        let deadline = min(lease.validUntil, ContinuousClock.now + .milliseconds(350))
        let routes = await port.snapshot()
        try Task.checkCancellation()
        guard active?.isSameTerm(as: lease) == true, lease.validUntil > .now else { throw ProfileRouteError.stale }
        let owners = Dictionary(grouping: routes.values, by: { $0.token.host })
        lanes = lanes.filter { owners[$0.key] != nil }
        var targets: [ProfileHost: [AuthorProfileInvalidation]] = [:]
        for row in batch.changes {
            for record in row.invalidations {
                guard let route = routes[record.key.partitionID()] else { missed += 1; continue }
                targets[route.token.host, default: []].append(record)
            }
        }
        let through = batch.changes.last?.sequence ?? batch.head
        var work: [Work] = []
        for (host, group) in owners {
            guard let peer = group.first else { continue }
            // A late call has already lost its lane. Its next bind will cut
            // at the latest page and require a new authoritative baseline.
            guard flights[host.nodeID] == nil else {
                missed += targets[host]?.count ?? 0
                if targets[host] != nil { invalidate(host, timedOut: false) }
                continue
            }
            let tokens = Set(group.map(\.token))
            if lanes[host]?.tokens != tokens {
                stream += 1
                lanes[host] = Lane(tokens: tokens, stream: stream)
            }
            guard let lane = lanes[host], lane.serial == 0 || targets[host] != nil || lane.heartbeat <= .now else { continue }
            work.append(Work(peer: peer, lane: lane, records: targets[host] ?? []))
        }
        guard !work.isEmpty else { return }
        // One deadline for the whole SQL page. Refill the first available
        // slot immediately instead of waiting for the slowest peer of four.
        let (events, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        wake = signal
        let timer = Task {
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            signal.finish()
        }
        defer {
            wake = nil
            timer.cancel()
            signal.finish()
            for flight in flights.values where flight.round == id {
                flight.task.cancel()
                invalidate(flight.host, timedOut: .now >= deadline)
            }
            // Missing an unissued heartbeat does not create a gap. A missed
            // data batch must force a rebind before that lane can advance.
            for item in work where !item.records.isEmpty && item.lane.serial > 0 {
                invalidate(item.peer.token.host, timedOut: .now >= deadline)
            }
        }
        var iterator = events.makeAsyncIterator()
        while !Task.isCancelled, deadline > .now, active?.isSameTerm(as: lease) == true {
            // During replacement two advertised owners may share one stable
            // node ID. Serialize them while allowing unrelated peers through.
            while flights.count < 4, let index = work.lastIndex(where: { flights[$0.peer.token.host.nodeID] == nil }) {
                let item = work.remove(at: index)
                let host = item.peer.token.host
                let task = Task { [port] in
                    let result = try? await Self.send(item, port: port, lease: lease, through: through,
                        head: batch.head, routes: routes, deadline: deadline)
                    self.completed(item, round: id, result: result, deadline: deadline)
                }
                flights[host.nodeID] = Flight(round: id, host: host, task: task)
            }
            if work.isEmpty && !flights.values.contains(where: { $0.round == id }) { break }
            guard await iterator.next() != nil else { break }
        }
        try Task.checkCancellation()
        guard active?.isSameTerm(as: lease) == true, lease.validUntil > .now else { throw ProfileRouteError.stale }
    }

    private func invalidate(_ host: ProfileHost, timedOut: Bool) {
        guard lanes.removeValue(forKey: host) != nil else { return }
        resets += 1
        if timedOut { timeouts += 1 }
    }

    private func completed(_ item: Work, round id: UUID, result: Lane?, deadline: ContinuousClock.Instant) {
        let host = item.peer.token.host
        guard flights[host.nodeID]?.round == id else { return }
        flights.removeValue(forKey: host.nodeID)
        wake?.yield(())
        guard round == id, lanes[host]?.stream == item.lane.stream else { return }
        guard let result, deadline > .now else {
            invalidate(host, timedOut: .now >= deadline)
            return
        }
        lanes[host] = result
        rounds += Int(result.serial - item.lane.serial)
        if item.lane.serial > 0 { sent += item.records.count }
    }

    private static func send(_ item: Work, port: ProfileShardPort, lease: ProfilePublisherLease,
                             through: UInt64, head: UInt64, routes: [Int: RealtimeShardDescriptor],
                             deadline: ContinuousClock.Instant) async throws -> Lane {
        var current = item.lane
        // A bind covers earlier rows with a new baseline. A 128-row page
        // can otherwise expand into two frames of directional invalidations.
        let binding = current.serial == 0
        let count = binding ? 0 : item.records.count
        for index in stride(from: 0, to: max(1, count), by: 128) {
            let slice = item.records.prefix(count).dropFirst(index).prefix(128)
            let final = index + slice.count == count
            current.serial += 1
            var packet = ProfilePacket(binding ? .bind : .advance, stream: current.stream,
                serial: current.serial, session: current.session, lease: lease)
            packet.through = final ? through : 0
            packet.caughtUp = final && through == head
            // A challenge learned mid-page cannot be proven by this snapshot.
            packet.challenge = packet.caughtUp ? item.lane.challenge : 0
            if binding {
                packet.parts = current.tokens.map { ProfilePart($0) }
            } else {
                packet.parts = try Dictionary(grouping: slice, by: { $0.key.partitionID() }).map { id, values in
                    guard let token = routes[id]?.token else { throw ProfileRouteError.stale }
                    return ProfilePart(token, values.map { ProfileKeyRecord($0) })
                }
            }
            let ack = try await profileExchange(packet) { bytes in
                try Task.checkCancellation()
                guard deadline > .now else { throw ProfileRouteError.stale }
                return try await port.send(bytes, item.peer)
            }
            current.challenge = ack.challenge
            current.heartbeat = ack.challenge > packet.challenge ? .now : .now + .milliseconds(500)
        }
        return current
    }
}
