import Foundation
import Testing
import IMCore
import IMActorContracts
@testable import IMServerApplication

@Suite("Single profile outbox reader", .timeLimit(.minutes(1)))
struct ProfileOutboxPublisherTests {
    @Test("Only one page is in flight and a failed read retries from the last accepted end")
    func paginationAndBackpressure() async throws {
        let probe = Probe()
        await probe.script([
            .page(try page(head: 0, reset: true)),
            .page(try page(head: 129, sequences: 1...128)),
            .fail,
            .page(try page(head: 129, sequences: 129...129)),
            .page(try page(head: 129))
        ], holdFirstPage: true)
        let publisher = publisher(probe)
        let run = Task { await publisher.run() }
        defer { run.cancel() }
        try await eventually { await probe.holding }
        let stalled = await publisher.statistics()
        #expect(stalled.head == 129 && stalled.cursor == 0 && stalled.scans == 2)
        #expect(await probe.reads == [nil, 0])
        await probe.resume()
        try await eventually { await probe.deliveries.count >= 4 }
        run.cancel()
        await run.value
        let stats = await publisher.statistics()
        #expect(stats.rows == 129 && stats.emptyScans == 2 && stats.failures == 1)
        #expect(stats.cursor == 129 && stats.head == 129 && !stats.active && stats.backlogAge == .zero)
        #expect(await probe.reads.prefix(5) == [nil, 0, 128, 128, 129])
        #expect(await probe.deliveries.map(\.epoch) == [1, 1, 1, 1])
        #expect(await probe.retirements == [1])
        #expect(await probe.current() == nil)
    }

    @Test("Retention gaps, jumps and failed sends force a fresh H0 under a new term")
    func resetAndRebuild() async throws {
        let probe = Probe()
        await probe.script([
            .page(try page(head: 10, reset: true)),
            .page(try page(head: 15, reset: true)),
            .page(try page(head: 16, reset: true)),
            .page(try page(head: 18, sequences: 18...18)),
            .page(try page(head: 18, reset: true)),
            .page(try page(head: 19, sequences: 19...19)),
            .page(try page(head: 20, reset: true)),
            .page(try page(head: 20))
        ], rejectSequence: 19)
        let publisher = publisher(probe)
        let run = Task { await publisher.run() }
        defer { run.cancel() }
        try await eventually { await probe.deliveries.count >= 6 }
        run.cancel()
        await run.value
        let delivers = await probe.deliveries
        #expect(delivers.map(\.epoch) == [1,2,3,3,4,4])
        #expect(delivers.map(\.head) == [10,16,18,19,20,20])
        #expect(delivers.map(\.reset) == [true,true,true,false,true,false])
        #expect(await probe.reads.prefix(8) == [nil,10,nil,16,nil,18,nil,20])
        #expect(await probe.retirements == [1,2,3,4])
        #expect(await publisher.statistics().resets == 3)
    }

    @Test("Cancelling a blocked send drains it before releasing the exact term")
    func cancellation() async throws {
        let probe = Probe()
        await probe.script([.page(try page(head: 0, reset: true)),
                            .page(try page(head: 1, sequences: 1...1))], holdFirstPage: true)
        let publisher = publisher(probe)
        let run = Task { await publisher.run() }
        defer { run.cancel() }
        try await eventually { await probe.holding }
        run.cancel()
        await run.value
        #expect(await publisher.statistics().cursor == 0)
        #expect(await probe.retirements == [1])
        #expect(await probe.current() == nil)
        #expect(await !probe.holding)
    }

    private func page(head: UInt64, reset: Bool = false, sequences: ClosedRange<UInt64>? = nil) throws -> AuthorProfileChangeBatch {
        let changes = try sequences?.map {
            try AuthorProfileChange(sequence: $0, userID: .init(uuid: UUID()), revision: 1)
        } ?? []
        return try .init(head: head, resetRequired: reset, changes: changes)
    }

    private func publisher(_ probe: Probe) -> ProfileOutboxPublisher {
        .init(reader: probe, store: probe, identity: .init(nodeID: "a", serviceID: "core", incarnationID: UUID()),
              qualified: { true }, publish: { try await probe.accept($0, $1) }, retired: { await probe.retire($0) })
    }

    private func eventually(_ predicate: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(8)
        while !(await predicate()) {
            guard .now < deadline else { throw Failure.timeout }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private enum Failure: Error { case timeout, unavailable }
    private actor Probe: ProfilePublisherChangeReading, ProfilePublisherLeaseStore {
        enum Step: Sendable { case page(AuthorProfileChangeBatch), fail }
        struct Delivery: Sendable { let epoch: Int64; let head: UInt64; let reset: Bool }
        private var steps: [Step] = []
        private var hold = false
        private var rejected: UInt64?
        private var lease: ProfilePublisherLease?
        private var epoch: Int64 = 0
        private(set) var holding = false
        private(set) var reads: [UInt64?] = []
        private(set) var deliveries: [Delivery] = []
        private(set) var retirements: [Int64] = []

        func script(_ steps: [Step], holdFirstPage: Bool = false, rejectSequence: UInt64? = nil) {
            self.steps = steps
            hold = holdFirstPage
            rejected = rejectSequence
        }

        func claim(identity: GatewayRealtimeIdentity, token: UUID) -> ProfilePublisherLease? {
            guard lease == nil else { return nil }
            epoch += 1
            lease = .init(sourceID: UUID(), databaseIncarnation: UUID(), identity: identity,
                          epoch: epoch, token: token, validUntil: .now + .seconds(10))
            return lease
        }

        func current() -> ProfilePublisherLease? { lease }
        func renew(_ expected: ProfilePublisherLease) -> ProfilePublisherLease? { lease }
        func release(_ expected: ProfilePublisherLease) {
            #expect(lease?.isSameTerm(as: expected) == true)
            #expect(retirements.last == expected.epoch)
            lease = nil
        }

        func readChanges(after cursor: UInt64?, lease expected: ProfilePublisherLease) async throws -> AuthorProfileChangeBatch {
            #expect(lease?.isSameTerm(as: expected) == true)
            reads.append(cursor)
            guard !steps.isEmpty else {
                try await Task.sleep(for: .seconds(30))
                throw Failure.timeout
            }
            switch steps.removeFirst() {
            case let .page(batch): return batch
            case .fail: throw Failure.unavailable
            }
        }

        func accept(_ lease: ProfilePublisherLease, _ page: AuthorProfileChangeBatch) async throws {
            deliveries.append(.init(epoch: lease.epoch, head: page.head, reset: page.resetRequired))
            if let first = page.changes.first {
                if first.sequence == rejected { throw Failure.unavailable }
                holding = hold
                defer { holding = false }
                while hold { try await Task.sleep(for: .milliseconds(5)) }
            }
        }
        func resume() { hold = false }
        func retire(_ term: ProfilePublisherLease) {
            #expect(!holding)
            retirements.append(term.epoch)
        }
    }
}
