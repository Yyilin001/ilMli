import Foundation
import IMActorContracts
import IMCore
import Testing
@testable import IMServerApplication

@Suite("Profile routing source isolation", .timeLimit(.minutes(1)))
struct ProfileRoutingSourceIsolationTests {
    @Test("A slow owner loses its lane while other owners keep their stream and serial")
    func slowPeer() async throws {
        let f = try await SourceFixture(count: 7)
        await f.link.hold(["core-0"])
        // A real non-cancellable send is still suspended after the page returns.
        let rescue = Task {
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            await f.link.release()
        }
        defer { rescue.cancel() }
        try await f.page(from: 1)
        let stalled = await f.router.metrics()
        #expect(stalled["source_in_flight"] == 1)
        #expect(stalled["source_resets_total"] == 1)
        #expect(stalled["source_timeouts_total"] == 1)
        #expect(stalled["source_peers"] == 6)
        try await f.page(from: 8)
        let beforeRelease = await f.link.requests
        #expect(beforeRelease["core-0"]?.count == 2)
        for index in 1...6 {
            let packets = beforeRelease["core-\(index)"] ?? []
            #expect(packets.map(\.serial) == [1, 2, 3])
            #expect(Set(packets.map(\.stream)).count == 1)
            #expect(packets.flatMap { $0.parts.flatMap { $0.keys.map(\.sequence) } } == [UInt64(index + 1), UInt64(index + 8)])
        }
        await f.link.release()
        try await waitForSource { await f.router.metrics()["source_in_flight"] == 0 }
        #expect(await f.router.metrics()["source_peers"] == 6)
        try await f.idle(head: 14)
        let rebound = try #require(await f.link.requests["core-0"])
        #expect(rebound.map(\.serial) == [1, 2, 1])
        #expect(rebound.last?.operation == ProfileOperation.bind.rawValue)
        #expect(rebound.last?.through == 14)
        #expect(rebound.first?.stream != rebound.last?.stream)
        #expect(await f.link.maximumActive <= 4)
        #expect(await f.link.overlap == false)
        await f.router.retired(f.lease)
    }

    @Test("Four unresponsive calls still own all four slots and retirement joins their real completion")
    func boundedDrain() async throws {
        let f = try await SourceFixture(count: 7)
        await f.link.hold(Set((0..<7).map { "core-\($0)" }))
        let rescue = Task {
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            await f.link.release()
        }
        defer { rescue.cancel() }
        try await f.page(from: 1)
        #expect(await f.router.metrics()["source_in_flight"] == 4)
        try await f.page(from: 8)
        #expect(await f.link.maximumActive == 4)
        #expect(await f.link.requests.values.reduce(0) { $0 + $1.count } == 11)
        let closing = Task {
            await f.router.retired(f.lease)
            await f.link.markDrained()
        }
        try await waitForSource { await f.router.metrics()["source_peers"] == 0 }
        #expect(await f.link.drained == false)
        #expect(await f.router.metrics()["source_in_flight"] == 4)
        await f.link.release()
        await closing.value
        #expect(await f.link.drained)
        #expect(await f.router.metrics()["source_in_flight"] == 0)
        #expect(await f.router.metrics()["source_peers"] == 0)
    }

    @Test("Retiring a publisher wakes an in-progress pass without leaking blocked sends")
    func retireDuringSend() async throws {
        let f = try await SourceFixture(count: 1)
        await f.link.hold(["core-0"])
        let call = Task { try await f.page(from: 1) }
        try await waitForSource { await f.link.blocked }
        let closing = Task { await f.router.retired(f.lease) }
        try await waitForSource { await f.router.metrics()["source_peers"] == 0 }
        #expect(await f.router.metrics()["source_in_flight"] == 1)
        await f.link.release()
        await closing.value
        await #expect(throws: ProfileRouteError.stale) { try await call.value }
        #expect(await f.router.metrics()["source_in_flight"] == 0)
    }

    @Test("A fresh challenge bypasses the idle heartbeat but waits for another SQL snapshot")
    func heartbeatAndChallenge() async throws {
        let f = try await SourceFixture(count: 1)
        await f.link.challenge(4)
        try await f.page(from: 1)
        try await f.idle(head: 1)
        try await f.idle(head: 1)
        let packets = try #require(await f.link.requests["core-0"])
        #expect(packets.map(\.challenge) == [0, 0, 4])
        #expect(packets.last?.caughtUp == true)
        try await Task.sleep(for: .milliseconds(525))
        try await f.idle(head: 1)
        #expect(await f.link.requests["core-0"]?.count == 4)
        await f.router.retired(f.lease)
    }

    private func waitForSource(_ condition: () async -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !(await condition()) {
            guard deadline > .now else { throw ProfileRouteError.unavailable }
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

private struct SourceFixture: Sendable {
    let router: ProfileSourceRouter
    let lease: ProfilePublisherLease
    let link: BlockingSourceLink
    let users: [UserID]

    init(count: Int) async throws {
        let link = BlockingSourceLink()
        var keys: [UserID] = []
        var routes: [Int: RealtimeShardDescriptor] = [:]
        while keys.count < count {
            let id = UserID(uuid: UUID())
            let partition = ProfileInterestKey(kind: .author, userID: id).partitionID()
            guard routes[partition] == nil else { continue }
            let host = ProfileHost(nodeID: "core-\(keys.count)", serviceID: "core", incarnationID: UUID())
            let token = RealtimeShardToken(partitionID: partition, host: host, epoch: 1, leaseToken: UUID())
            routes[partition] = .init(token: token, endpointReference: Data([1]), address: "localhost",
                                       port: 7400 + keys.count, remainingLeaseMilliseconds: 30_000)
            keys.append(id)
        }
        self.users = keys
        self.link = link
        self.lease = .init(sourceID: UUID(), databaseIncarnation: UUID(),
            identity: .init(nodeID: "publisher", serviceID: "core", incarnationID: UUID()),
            epoch: 1, token: UUID(), validUntil: .now + .seconds(60))
        self.router = ProfileSourceRouter(port: .init(snapshot: { [routes] in routes },
            send: { try await link.send($0, to: $1.token.host.nodeID) }))
        try await router.publish(lease, batch: .init(head: 0, resetRequired: true, changes: []))
    }

    func page(from first: UInt64) async throws {
        let changes = try users.enumerated().map { index, user in
            try AuthorProfileChange(sequence: first + UInt64(index), userID: user, revision: first)
        }
        try await router.publish(lease, batch: .init(head: first + UInt64(users.count - 1),
                                                     resetRequired: false, changes: changes))
    }

    func idle(head: UInt64) async throws {
        try await router.publish(lease, batch: .init(head: head, resetRequired: false, changes: []))
    }
}

/// Deliberately ignores cancellation and returns a valid, late application receipt.
private actor BlockingSourceLink {
    private var held: Set<String> = []
    private var waits: [CheckedContinuation<Void, Never>] = []
    private var active: Set<String> = []
    private var nextChallenge: UInt64 = 0
    private(set) var requests: [String: [ProfilePacket]] = [:]
    private(set) var maximumActive = 0
    private(set) var overlap = false
    private(set) var drained = false
    var blocked: Bool { !waits.isEmpty }

    func hold(_ nodes: Set<String>) { held = nodes }
    func markDrained() { drained = true }
    func challenge(_ number: UInt64) { nextChallenge = number }
    func release() {
        held.removeAll()
        for wait in waits { wait.resume() }
        waits.removeAll()
    }

    func send(_ bytes: Data, to node: String) async throws -> Data {
        let packet = try ProfilePacket.decode(bytes)
        requests[node, default: []].append(packet)
        if !active.insert(node).inserted { overlap = true }
        defer { active.remove(node) }
        maximumActive = max(maximumActive, active.count)
        if held.contains(node) { await withCheckedContinuation { waits.append($0) } }
        var ack = packet.ack()
        ack.challenge = nextChallenge
        return try ack.encoded()
    }
}
