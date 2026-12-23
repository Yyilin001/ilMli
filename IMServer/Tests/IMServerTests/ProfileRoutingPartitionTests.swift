import Foundation
import Testing
import IMActorContracts
import IMCore
@testable import IMServerApplication

@Suite("Profile routing over loopback protobuf", .timeLimit(.minutes(1)))
struct ProfileRoutingPartitionTests {
    private let author = ProfileInterestKey(kind: .author, userID: .init(uuid: UUID()))
    private let viewer = ProfileInterestKey(kind: .viewer, userID: .init(uuid: UUID()))
    private let other = ProfileInterestKey(kind: .viewer, userID: .init(uuid: UUID()))

    @Test("A public, private and two directional invalidations reach only the matching Gateway")
    func targetedChanges() async throws {
        let absent = ProfileInterestKey(kind: .author, userID: other.userID)
        let f = try await Fixture.make(keys: [author, viewer, other, absent])
        let a = host("a"), b = host("b"), c = host("c"), idle = host("idle")
        try await f.register(a, keys: [author])
        try await f.register(b, keys: [viewer])
        try await f.register(c, keys: [other])
        try await f.control(.open, from: idle, serial: 1)
        let changes = try [
            edit(1),
            AuthorProfileChange(sequence: 2, scope: .contactAlias(owner: viewer.userID, target: author.userID), revision: 1),
            AuthorProfileChange(sequence: 3, scope: .relationship(viewer.userID, other.userID), revision: 1),
            AuthorProfileChange(sequence: 4, scope: .userBlock(actor: viewer.userID, target: other.userID), revision: 1),
            AuthorProfileChange(sequence: 5, userID: absent.userID, revision: 1)
        ]
        try await f.publish(changes)
        try await f.settled(deliveries: 3)
        let all = changes.flatMap(\.invalidations)
        for (peer, key) in [(a, author), (b, viewer), (c, other)] {
            let observed = try await f.link.changes(peer)
            #expect(observed == all.filter { $0.key == key })
        }
        #expect(try await f.link.changes(idle).isEmpty)
        let stats = await f.shard.metrics()
        #expect(stats["target_hits_total"] == 6 && stats["target_misses_total"] == 1)
        #expect(stats["subscribed_authors"] == 1 && stats["subscribed_viewers"] == 2)
        try await f.control(.update, from: a, serial: 3, keys: [author], remove: true)
        try await f.publish([edit(6)])
        #expect(await f.shard.metrics()["target_misses_total"] == 2)
        try await f.control(.update, from: a, serial: 4, keys: [author], generation: 2)
        await #expect(throws: ProfileRouteError.invalid) {
            try await f.control(.update, from: a, serial: 5, keys: [author], remove: true)
        }
        try await f.publish([edit(7)])
        try await f.settled(deliveries: 4)
        #expect(try await f.link.changes(a).map(\.sequence) == [1, 7])
        #expect(await f.link.accepted[a]?.last?.parts.first?.keys.first?.generation == 2)
        try await f.control(.close, from: a, serial: 5)
        await #expect(throws: ProfileRouteError.self) {
            try await f.control(.open, from: a, serial: 1)
        }
        #expect(await f.shard.metrics()["subscriptions"] == 2)
        await f.shard.close()
    }

    @Test("Lost replies retry the identical bytes, gaps and altered duplicates do not advance the stream")
    func retriesAndReordering() async throws {
        let f = try await Fixture.make(keys: [author, viewer], limit: 1)
        let a = host("a")
        try await f.control(.open, from: a, serial: 1)
        await #expect(throws: ProfileRouteError.full) {
            try await f.control(.update, from: a, serial: 2, keys: [author, viewer])
        }
        #expect(await f.shard.metrics()["subscriptions"] == 0)
        let ack = try await f.control(.update, from: a, serial: 2, keys: [author])
        #expect(try await f.control(.update, from: a, serial: 2, keys: [author]) == ack)
        await #expect(throws: ProfileRouteError.stale) {
            try await f.control(.update, from: a, serial: 2, keys: [viewer])
        }
        await #expect(throws: ProfileRouteError.stale) {
            try await f.control(.probe, from: a, serial: 4)
        }
        await f.link.loseNextReplies()
        try await f.publish([edit(1)])
        try await f.settled(deliveries: 1)
        let sent = await f.link.requests
        let callbacks = try #require(await f.link.attempts[a])
        #expect(sent.count == 3 && sent[1] == sent[2])
        #expect(callbacks.count == 2 && callbacks.first == callbacks.last)
        #expect(try await f.link.changes(a).count == 1)
        var forged = try ProfilePacket.decode(try #require(sent.first))
        forged.stream += 1
        forged.challenge = .max
        await #expect(throws: ProfileRouteError.stale) { try await f.inject(forged) }
        let last = try ProfilePacket.decode(try #require(sent.last))
        var altered = last
        altered.through = 2
        await #expect(throws: ProfileRouteError.stale) { try await f.inject(altered) }
        var gap = last
        gap.serial += 2
        await #expect(throws: ProfileRouteError.stale) { try await f.inject(gap) }
        var wrong = last
        wrong.serial += 1
        wrong.through = 2
        wrong.parts[0].keys[0].sequence = 2
        wrong.parts[0].token = UUID().uuidString
        await #expect(throws: ProfileRouteError.stale) { try await f.inject(wrong) }
        await #expect(throws: ProfileRouteError.stale) {
            try await f.shard.receive(from: host("spoof"), bytes: last.encoded())
        }
        try await f.publish([edit(2)])
        try await f.settled(deliveries: 2)
        #expect(try await f.link.changes(a).map(\.sequence) == [1, 2])
        #expect(await f.shard.metrics()["target_hits_total"] == 2)
        await f.shard.close()
    }

    @Test("Delivery capacity includes the blocked prefix and overflow revokes the entire stream")
    func deliveryOverflow() async throws {
        let f = try await Fixture.make(keys: [author])
        let a = host("slow")
        try await f.register(a, keys: [author])
        await f.link.faults(slow: a)
        for start in stride(from: 1, to: 1025, by: 128) {
            try await f.publish((start..<(start + 128)).map { try edit(UInt64($0)) }, head: 1025)
        }
        let full = await f.shard.metrics()
        #expect(full["pending"] == 1024 && full["delivery_in_flight"] == 1)
        try await f.publish([edit(1025)])
        try await f.settled(deliveries: 0)
        let after = await f.shard.metrics()
        #expect(after["subscriptions"] == 0 && after["delivery_evictions_total"] == 1)
        await #expect(throws: ProfileRouteError.stale) { try await f.control(.probe, from: a, serial: 3) }
        await f.link.faults()
        try await f.register(a, keys: [author], stream: 2)
        try await f.publish([edit(1026)])
        try await f.settled(deliveries: 1)
        #expect(try await f.link.changes(a).map(\.sequence) == [1026])
        await f.shard.close()
    }

    @Test("Blocked and lost last callbacks do not block another Gateway or falsely prove coverage")
    func slowAndLostTail() async throws {
        let f = try await Fixture.make(keys: [author])
        let slow = host("slow"), lost = host("lost"), healthy = host("healthy")
        for peer in [slow, lost, healthy] { try await f.register(peer, keys: [author]) }
        await f.link.faults(slow: slow, lost: lost)
        try await f.publish([edit(1)])
        try await eventually {
            let stats = await f.shard.metrics()
            return stats["delivery_batches_total"] == 1 && stats["delivery_evictions_total"] == 1
        }
        #expect(try await f.link.changes(healthy).count == 1)
        #expect(await f.link.attempts[lost]?.count == 2)
        await #expect(throws: ProfileRouteError.stale) {
            try await f.control(.probe, from: lost, serial: 3)
        }
        let stalled = try await f.control(.probe, from: slow, serial: 3)
        #expect(!stalled.caughtUp && stalled.parts.first?.serial == 0)
        await f.link.faults()
        try await f.settled(deliveries: 2)
        let drained = try await f.control(.probe, from: slow, serial: 4)
        #expect(drained.caughtUp && drained.parts.first?.serial == 1)
        await f.link.faults(slow: slow)
        try await f.publish([edit(2)])
        try await eventually { await f.link.attempts[slow]?.count == 2 }
        await f.shard.close()
        let final = await f.shard.metrics()
        #expect(final["pending"] == 0 && final["delivery_in_flight"] == 0 && final["subscriptions"] == 0)
    }

    @Test("A 128-row page expands to two frames, and a proof needs a later caught-up scan")
    func splitPageAndChallenge() async throws {
        let f = try await Fixture.make(keys: [viewer, other])
        let a = host("a")
        try await f.register(a, keys: [viewer, other])
        let challenge = try await f.control(.probe, from: a, serial: 3)
        #expect(challenge.challenge > 0 && challenge.parts.first?.expected == 0)
        let rows = try (1...129).map {
            try AuthorProfileChange(sequence: UInt64($0), scope: .relationship(viewer.userID, other.userID), revision: UInt64($0))
        }
        try await f.publish(Array(rows.prefix(128)), head: 129)
        try await f.settled(deliveries: 2)
        let sent = try await f.link.requests.map(ProfilePacket.decode)
        #expect(sent.count == 3)
        #expect(sent[1].through == 0 && !sent[1].caughtUp)
        #expect(sent[2].through == 128 && !sent[2].caughtUp)
        let partial = try await f.control(.probe, from: a, serial: 4)
        #expect(partial.through == 128 && partial.parts.first?.expected == 0)
        try await f.publish([rows[128]])
        try await f.settled(deliveries: 3)
        let full = try await f.control(.probe, from: a, serial: 5)
        #expect(full.through == 129 && full.parts.first?.expected == challenge.challenge)
        #expect(try await f.link.changes(a).count == 258)
        await f.shard.close()
    }

    @Test("A missing source tail retires only the failed owner's lane")
    func sourceLoss() async throws {
        var otherAuthor = ProfileInterestKey(kind: .author, userID: .init(uuid: UUID()))
        while otherAuthor.partitionID() == author.partitionID() {
            otherAuthor = .init(kind: .author, userID: .init(uuid: UUID()))
        }
        let owners = try await Fixture.owners([[author], [otherAuthor]])
        let f = owners[0], independent = owners[1]
        let a = host("a"), b = host("b")
        try await f.register(a, keys: [author])
        try await independent.register(b, keys: [otherAuthor])
        await f.link.dropSource(true)
        try await f.publish([edit(1), AuthorProfileChange(sequence: 2, userID: otherAuthor.userID, revision: 1)])
        #expect(await f.source.metrics()["source_resets_total"] == 1)
        try await independent.settled(deliveries: 1)
        #expect(try await independent.link.changes(b).map(\.sequence) == [2])
        #expect(await independent.shard.metrics()["target_misses_total"] == 0)
        await f.link.dropSource(false)
        try await f.publish([], head: 2)
        #expect(await f.shard.metrics()["subscriptions"] == 0)
        #expect(await independent.shard.metrics()["subscriptions"] == 1)
        await #expect(throws: ProfileRouteError.stale) { try await f.control(.probe, from: a, serial: 3) }
        try await f.register(a, keys: [author], stream: 2)
        try await f.publish([edit(3)])
        try await f.settled(deliveries: 1)
        #expect(try await f.link.changes(a).map(\.sequence) == [3])
        #expect(try await independent.link.changes(b).map(\.sequence) == [2])
        await f.shard.close()
        await independent.shard.close()
    }

    @Test("Expired installation and a publisher takeover invalidate prior controls and late packets")
    func expiryAndTakeover() async throws {
        let f = try await Fixture.make(keys: [author])
        let a = host("a")
        try await f.register(a, keys: [author])
        let oldSource = try #require(await f.link.requests.first)
        await f.install(until: .now)
        await #expect(throws: ProfileRouteError.unavailable) { try await f.control(.probe, from: a, serial: 3) }
        await f.install(until: .now + .seconds(60))
        #expect(await f.shard.metrics()["subscriptions"] == 0)
        let new = ProfilePublisherLease(sourceID: f.lease.sourceID, databaseIncarnation: f.lease.databaseIncarnation,
                                        identity: host("new"), epoch: 2, token: UUID(), validUntil: .now + .seconds(60))
        await f.link.elect(new)
        try await f.source.publish(new, batch: .init(head: 8, resetRequired: true, changes: []))
        await #expect(throws: ProfileRouteError.stale) {
            try await f.shard.receive(from: f.lease.identity, bytes: oldSource)
        }
        await #expect(throws: ProfileRouteError.unavailable) { try await f.control(.open, from: a, serial: 1) }
        await f.source.retired(f.lease)
        try await f.register(a, keys: [author], stream: 2, lease: new)
        try await f.source.publish(new, batch: .init(head: 9, resetRequired: false, changes: [edit(9)]))
        try await f.settled(deliveries: 1)
        #expect(try await f.link.changes(a).map(\.sequence) == [9])
        await f.shard.close()
    }

    @Test("A late callback from an old term cannot commit delivery to a newly created session")
    func lateReceipt() async throws {
        let f = try await Fixture.make(keys: [author])
        let a = host("a")
        try await f.register(a, keys: [author])
        await f.link.holdNextAck()
        try await f.publish([edit(1)])
        try await eventually { await f.link.holding }
        let new = ProfilePublisherLease(sourceID: f.lease.sourceID, databaseIncarnation: f.lease.databaseIncarnation,
                                        identity: host("new"), epoch: 2, token: UUID(), validUntil: .now + .seconds(60))
        await f.link.elect(new)
        try await f.source.publish(new, batch: .init(head: 1, resetRequired: true, changes: []))
        // Reuse the peer, stream number and nonce on purpose. Only the old
        // delivery task's subscription identity still distinguishes the ACK.
        try await f.register(a, keys: [author], lease: new)
        await f.link.resume()
        try await eventually { await f.shard.metrics()["delivery_in_flight"] == 0 }
        let ack = try await f.control(.probe, from: a, serial: 3, lease: new)
        #expect(ack.caughtUp && ack.parts.first?.serial == 0)
        #expect(await f.shard.metrics()["delivery_batches_total"] == 0)
        await f.shard.close()
    }

    private func edit(_ sequence: UInt64) throws -> AuthorProfileChange {
        try .init(sequence: sequence, userID: author.userID, revision: sequence)
    }
}

private func host(_ name: String) -> ProfileHost {
    .init(nodeID: name, serviceID: "im", incarnationID: UUID())
}

private func eventually(_ predicate: @Sendable () async -> Bool) async throws {
    let end = ContinuousClock.now + .seconds(5)
    while !(await predicate()) {
        guard .now < end else { throw ProfileRouteError.unavailable }
        try await Task.sleep(for: .milliseconds(5))
    }
}

private struct Fixture: Sendable {
    let lease: ProfilePublisherLease
    let source: ProfileSourceRouter
    let shard: ProfileSubscriptionPartition
    let routes: [Int: RealtimeShardDescriptor]
    let qualification: UUID
    let link: Loopback

    static func make(keys: [ProfileInterestKey], limit: Int = 1000) async throws -> Self {
        try await owners([keys], limit: limit)[0]
    }

    static func owners(_ groups: [[ProfileInterestKey]], limit: Int = 1000) async throws -> [Self] {
        let lease = ProfilePublisherLease(sourceID: UUID(), databaseIncarnation: UUID(), identity: host("publisher"),
                                          epoch: 1, token: UUID(), validUntil: .now + .seconds(60))
        let nodes = groups.map { keys in
            let link = Loopback(lease: lease), owner = host("owner"), qualification = UUID()
            let shard = ProfileSubscriptionPartition(limit: limit, qualification: { qualification },
                checkLease: { await link.lease }, validateCallback: { try $0.validate() },
                callback: { try await link.deliver($0, to: $1.identity) })
            let routes = Dictionary(uniqueKeysWithValues: Set(keys.map { $0.partitionID() }).map { id in
                let token = RealtimeShardToken(partitionID: id, host: owner, epoch: 1, leaseToken: UUID())
                return (id, RealtimeShardDescriptor(token: token, endpointReference: Data([1]), address: "localhost",
                                                    port: 8000, remainingLeaseMilliseconds: 60_000))
            })
            return (link: link, shard: shard, routes: routes, qualification: qualification)
        }
        let routes = Dictionary(uniqueKeysWithValues: nodes.flatMap { $0.routes.map { ($0.key, $0.value) } })
        let source = ProfileSourceRouter(port: .init(snapshot: { routes }, send: { data, peer in
            guard let node = nodes.first(where: { $0.routes[peer.token.partitionID] == peer })
            else { throw ProfileRouteError.stale }
            return try await node.link.send(data, shard: node.shard)
        }))
        let fixtures = nodes.map {
            Self(lease: lease, source: source, shard: $0.shard, routes: $0.routes,
                 qualification: $0.qualification, link: $0.link)
        }
        for fixture in fixtures { await fixture.install(until: .now + .seconds(60)) }
        try await source.publish(lease, batch: .init(head: 0, resetRequired: true, changes: []))
        return fixtures
    }

    func install(until deadline: ContinuousClock.Instant) async {
        await shard.install(routes.values.map { .init(token: $0.token, deadline: deadline, qualification: qualification) })
    }

    func publish(_ rows: [AuthorProfileChange], head: UInt64? = nil) async throws {
        let batch = try AuthorProfileChangeBatch(head: head ?? rows.last?.sequence ?? 0, resetRequired: false, changes: rows)
        try await source.publish(lease, batch: batch)
    }

    func register(_ host: ProfileHost, keys: [ProfileInterestKey], stream: UInt64 = 1,
                  lease: ProfilePublisherLease? = nil) async throws {
        try await control(.open, from: host, serial: 1, stream: stream, lease: lease)
        try await control(.update, from: host, serial: 2, keys: keys, stream: stream, lease: lease)
    }

    @discardableResult
    func control(_ op: ProfileOperation, from peer: ProfileHost, serial: UInt64,
                 keys: [ProfileInterestKey] = [], generation: UInt64 = 1, remove: Bool = false,
                 stream: UInt64 = 1, lease: ProfilePublisherLease? = nil) async throws -> ProfilePacket {
        var packet = ProfilePacket(op, stream: stream, serial: serial, session: peer.incarnationID.uuidString,
                                   lease: lease ?? self.lease)
        if op == .open {
            packet.callbackReference = Data([1])
            packet.callbackAddress = "localhost"
            packet.callbackPort = 8001
        }
        let groups = Dictionary(grouping: keys, by: { $0.partitionID() })
        for id in groups.keys.sorted() {
            let route = try #require(routes[id])
            packet.parts.append(ProfilePart(route.token, (groups[id] ?? []).map {
                ProfileKeyRecord($0, generation: generation, remove: remove)
            }))
        }
        return try packet.receipt(await shard.receive(from: peer, bytes: packet.encoded()))
    }

    func inject(_ packet: ProfilePacket) async throws {
        _ = try await shard.receive(from: lease.identity, bytes: packet.encoded())
    }

    func settled(deliveries: Int) async throws {
        try await eventually {
            let stats = await shard.metrics()
            return stats["delivery_batches_total"] == deliveries && stats["pending"] == 0
        }
    }
}

/// Both directions run the actual serialized protocol. The fake Gateway
/// distinguishes receipt loss after application from losing a whole frame.
private actor Loopback {
    private(set) var lease: ProfilePublisherLease
    private(set) var requests: [Data] = []
    private(set) var attempts: [ProfileHost: [Data]] = [:]
    private(set) var accepted: [ProfileHost: [ProfilePacket]] = [:]
    private var slow: ProfileHost?, lost: ProfileHost?
    private var sourceAck = false, gatewayAck = false, offline = false
    private var delayAck = false
    private var held: CheckedContinuation<Void, Never>?
    var holding: Bool { held != nil }

    init(lease: ProfilePublisherLease) { self.lease = lease }
    func elect(_ new: ProfilePublisherLease) { lease = new }
    func loseNextReplies() { sourceAck = true; gatewayAck = true }
    func dropSource(_ value: Bool) { offline = value }
    func faults(slow: ProfileHost? = nil, lost: ProfileHost? = nil) { self.slow = slow; self.lost = lost }
    func holdNextAck() { delayAck = true }
    func resume() { held?.resume(); held = nil }

    func send(_ data: Data, shard: ProfileSubscriptionPartition) async throws -> Data {
        requests.append(data)
        if offline { throw ProfileRouteError.unavailable }
        let reply = try await shard.receive(from: lease.identity, bytes: data)
        if sourceAck { sourceAck = false; throw ProfileRouteError.unavailable }
        return reply
    }

    func deliver(_ bytes: Data, to host: ProfileHost) async throws -> Data {
        attempts[host, default: []].append(bytes)
        while host == slow { try await Task.sleep(for: .milliseconds(5)) }
        if host == lost { throw ProfileRouteError.unavailable }
        let packet = try ProfilePacket.decode(bytes)
        guard packet.matches(lease), packet.operation == ProfileOperation.deliver.rawValue else { throw ProfileRouteError.invalid }
        if let last = accepted[host]?.last, last.stream == packet.stream, last.serial == packet.serial {
            guard packet == last else { throw ProfileRouteError.invalid }
        } else {
            accepted[host, default: []].append(packet)
        }
        if gatewayAck { gatewayAck = false; throw ProfileRouteError.unavailable }
        if delayAck {
            delayAck = false
            await withCheckedContinuation { held = $0 }
        }
        return try packet.ack().encoded()
    }

    func changes(_ host: ProfileHost) throws -> [AuthorProfileInvalidation] {
        try (accepted[host] ?? []).flatMap { packet in
            try packet.parts.flatMap { part in
                try part.keys.map { try $0.invalidation(partition: part.partition) }
            }
        }
    }
}
