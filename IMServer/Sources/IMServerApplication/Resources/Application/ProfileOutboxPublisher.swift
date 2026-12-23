import Foundation
import IMActorContracts

/// validUntil is deliberately process-local and is never put on the wire.
package struct ProfilePublisherLease: Sendable, Equatable {
    package let sourceID: UUID
    package let databaseIncarnation: UUID
    package let identity: GatewayRealtimeIdentity
    package let epoch: Int64
    package let token: UUID
    package let validUntil: ContinuousClock.Instant

    package init(sourceID: UUID, databaseIncarnation: UUID, identity: GatewayRealtimeIdentity,
                 epoch: Int64, token: UUID, validUntil: ContinuousClock.Instant) {
        self.sourceID = sourceID
        self.databaseIncarnation = databaseIncarnation
        self.identity = identity
        self.epoch = epoch
        self.token = token
        self.validUntil = validUntil
    }

    package func isSameTerm(as other: Self) -> Bool {
        sourceID == other.sourceID && databaseIncarnation == other.databaseIncarnation
            && identity == other.identity && epoch == other.epoch && token == other.token
    }
}

package protocol ProfilePublisherLeaseStore: Sendable {
    func claim(identity: GatewayRealtimeIdentity, token: UUID) async throws -> ProfilePublisherLease?
    func current() async throws -> ProfilePublisherLease?
    func renew(_ lease: ProfilePublisherLease) async throws -> ProfilePublisherLease?
    func release(_ lease: ProfilePublisherLease) async throws
}

/// Production readers verify the term and control database in the same
/// snapshot as the page.
package protocol ProfilePublisherChangeReading: Sendable {
    func readChanges(after cursor: UInt64?, lease: ProfilePublisherLease) async throws -> AuthorProfileChangeBatch
}

package enum ProfilePublisherReadError: Error { case sourceChanged }

/// A cursor belongs to a single confirmed term. The publisher holds at most
/// one page until the routing layer has accepted it or invalidated its streams.
package actor ProfileOutboxPublisher {
    package struct Statistics: Sendable {
        package fileprivate(set) var active = false
        package fileprivate(set) var scans = 0
        package fileprivate(set) var emptyScans = 0
        package fileprivate(set) var rows = 0
        package fileprivate(set) var failures = 0
        package fileprivate(set) var resets = 0
        package fileprivate(set) var claims = 0
        package fileprivate(set) var renewals = 0
        package fileprivate(set) var releases = 0
        package fileprivate(set) var readFailures = 0
        package fileprivate(set) var publishFailures = 0
        package fileprivate(set) var leaseFailures = 0
        package fileprivate(set) var epoch: Int64 = 0
        package fileprivate(set) var head: UInt64 = 0
        package fileprivate(set) var cursor: UInt64 = 0
        package fileprivate(set) var readTime: Duration = .zero
        package fileprivate(set) var lastReadTime: Duration = .zero
        package fileprivate(set) var backlogAge: Duration = .zero
        package fileprivate(set) var leaseRemaining: Duration = .zero
    }

    private let reader: any ProfilePublisherChangeReading
    private let store: any ProfilePublisherLeaseStore
    private let identity: GatewayRealtimeIdentity
    private let qualified: @Sendable () -> Bool
    private let publish: @Sendable (ProfilePublisherLease, AuthorProfileChangeBatch) async throws -> Void
    private let retired: @Sendable (ProfilePublisherLease) async -> Void
    private let preferred: Bool
    private let activeInterval: Duration
    private var running = false
    private var lease: ProfilePublisherLease?
    private var counters = Statistics()
    private var backlogSince: ContinuousClock.Instant?

    package init(reader: any ProfilePublisherChangeReading, store: any ProfilePublisherLeaseStore,
                 identity: GatewayRealtimeIdentity, preferred: Bool = true, activeInterval: Duration = .milliseconds(50),
                 qualified: @escaping @Sendable () -> Bool,
                 publish: @escaping @Sendable (ProfilePublisherLease, AuthorProfileChangeBatch) async throws -> Void,
                 retired: @escaping @Sendable (ProfilePublisherLease) async -> Void) {
        self.reader = reader
        self.store = store
        self.identity = identity
        self.preferred = preferred
        self.activeInterval = min(.milliseconds(250), max(.milliseconds(20), activeInterval))
        self.qualified = qualified
        self.publish = publish
        self.retired = retired
    }

    package func statistics() -> Statistics {
        var result = counters
        if let lease, lease.validUntil > .now, qualified() {
            result.active = true
            result.leaseRemaining = max(.zero, ContinuousClock.now.duration(to: lease.validUntil))
            if let backlogSince { result.backlogAge = backlogSince.duration(to: .now) }
        }
        return result
    }

    package func run() async {
        guard !running else { return }
        running = true
        defer { running = false }
        if !preferred { try? await Task.sleep(for: .seconds(2)) }
        while !Task.isCancelled {
            if qualified(), let acquired = await acquire() {
                await runTerm(acquired)
            }
            try? await Task.sleep(for: .milliseconds(Int.random(in: 500...1_000)))
        }
    }

    private func acquire() async -> ProfilePublisherLease? {
        let token = UUID()
        do {
            return try await store.claim(identity: identity, token: token)
        } catch {
            guard !Task.isCancelled else { return nil }
            counters.failures += 1
            counters.leaseFailures += 1
            // A COMMIT reply may be lost. Confirm only this exact claim.
            guard let current = try? await store.current(), current.identity == identity,
                  current.token == token else { return nil }
            return current
        }
    }

    private func runTerm(_ acquired: ProfilePublisherLease) async {
        lease = acquired
        counters.claims += 1
        counters.epoch = acquired.epoch
        counters.cursor = 0
        counters.head = 0
        backlogSince = nil
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.scan(acquired) }
            group.addTask { await self.watchEligibility() }
            _ = await group.next()
            lease = nil
            group.cancelAll()
            // Structured cancellation drains any actual in-flight read or send.
        }
        if !Task.isCancelled { counters.resets += 1 }
        // The PostgreSQL deadline wrapper rejects already-cancelled tasks.
        // Cleanup has its own cancellation context, joined before run returns.
        let cleanup = Task { [retired, store] in
            await retired(acquired)
            try await store.release(acquired)
        }
        do {
            try await cleanup.value
            counters.releases += 1
        } catch {
            counters.failures += 1
            counters.leaseFailures += 1
        }
    }

    private func valid(_ term: ProfilePublisherLease) -> Bool {
        !Task.isCancelled && qualified() && lease?.isSameTerm(as: term) == true && term.validUntil > .now
    }

    private func watchEligibility() async {
        while let lease, valid(lease) {
            try? await Task.sleep(until: min(lease.validUntil, .now + .milliseconds(200)), clock: .continuous)
        }
    }

    private func scan(_ acquired: ProfilePublisherLease) async {
        var proof = acquired
        var renewAt = ContinuousClock.now + .seconds(2)
        var cursor: UInt64?
        var interval = activeInterval
        while valid(proof) {
            if .now >= renewAt {
                renewAt = .now + .seconds(2)
                do {
                    guard let renewed = try await store.renew(proof), valid(proof),
                          proof.isSameTerm(as: renewed), renewed.validUntil > .now else {
                        throw ProfilePublisherReadError.sourceChanged
                    }
                    proof = renewed
                    lease = renewed
                    counters.renewals += 1
                } catch {
                    if !Task.isCancelled {
                        counters.failures += 1
                        counters.leaseFailures += 1
                    }
                    return
                }
            }

            let batch: AuthorProfileChangeBatch
            let began = ContinuousClock.now
            counters.scans += 1
            do {
                batch = try await reader.readChanges(after: cursor, lease: proof)
            } catch {
                guard valid(proof) else { return }
                counters.failures += 1
                counters.readFailures += 1
                if error is ProfilePublisherReadError { return }
                try? await Task.sleep(for: .milliseconds(500))
                continue
            }
            guard valid(proof) else { return }
            counters.lastReadTime = began.duration(to: .now)
            counters.readTime += counters.lastReadTime
            counters.rows += batch.changes.count
            if batch.changes.isEmpty { counters.emptyScans += 1 }
            if let cursor {
                guard !batch.resetRequired, batch.head >= counters.head,
                      batch.changes.first.map({ $0.sequence == cursor + 1 }) ?? (batch.head == cursor)
                else { return }
            } else {
                guard batch.resetRequired else { return }
            }
            counters.head = batch.head
            if let age = batch.firstPendingAge {
                backlogSince = .now - age
            } else if !batch.resetRequired && counters.head > counters.cursor && backlogSince == nil {
                backlogSince = began
            }

            do {
                try await publish(proof, batch)
            } catch {
                if !Task.isCancelled {
                    counters.failures += 1
                    counters.publishFailures += 1
                }
                return
            }
            guard valid(proof) else { return }
            // Only H0 can skip to head. Empty non-reset pages necessarily
            // have head == cursor, checked above.
            counters.cursor = batch.changes.last?.sequence ?? batch.head
            cursor = counters.cursor
            if counters.cursor < counters.head {
                interval = activeInterval
                try? await Task.sleep(for: .milliseconds(1))
            } else {
                backlogSince = nil
                let pause = min(batch.changes.isEmpty ? interval : activeInterval,
                                ContinuousClock.now.duration(to: renewAt))
                if pause > .zero { try? await Task.sleep(for: pause) }
                interval = batch.changes.isEmpty ? min(.milliseconds(250), interval * 2) : activeInterval
            }
        }
    }
}
