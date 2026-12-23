import Foundation
import IMCore
import Testing
@testable import IMServerApplication

@Suite(.timeLimit(.minutes(1)))
struct AuthorPresentationInterestTests {
    @Test("a single consumer gets only net interest changes and renewed key generations")
    func incrementalInterests() async throws {
        let dispatcher = AuthorPresentationDispatcher(configuration: try .init(), readBatch: { _ in [] })
        let identity = AuthenticatedConnection(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()),
                                               capabilityProfile: "standard")
        let viewer = ProfileInterestKey(kind: .viewer, userID: identity.userID)
        let first = UUID(), second = UUID()
        _ = try await dispatcher.register(connectionID: first, identity: identity, send: { _, _ in .discarded })
        let initial = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(initial.snapshot && initial.changes.count == 1)
        let previousGeneration = try #require(initial.changes[viewer])
        _ = try await dispatcher.register(connectionID: second, identity: identity, send: { _, _ in .discarded })
        await dispatcher.unregister(connectionID: first)
        let shared = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(!shared.snapshot && shared.changes.isEmpty)
        await dispatcher.unregister(connectionID: second)
        _ = try await dispatcher.register(connectionID: first, identity: identity, send: { _, _ in .discarded })
        let renewed = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(!renewed.snapshot && renewed.changes.count == 1)
        let nextGeneration = try #require(renewed.changes[viewer])
        #expect(nextGeneration > previousGeneration)
        let forced = await dispatcher.takeProfileInterestChanges(full: true)
        #expect(forced.snapshot && forced.changes == renewed.changes)
        await dispatcher.unregister(connectionID: first)
        let removed = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(!removed.snapshot && removed.changes == [viewer: 0])
        #expect(await dispatcher.takeProfileInterestChanges(full: false).changes.isEmpty)
        await dispatcher.close()
    }

    @Test("a full change log accepts updates to existing keys and snapshots on the next distinct key")
    func interestChangeOverflow() async throws {
        let dispatcher = AuthorPresentationDispatcher(configuration: try .init(), readBatch: { _ in [] })
        _ = await dispatcher.takeProfileInterestChanges(full: true)
        var connections: [UUID] = []
        for _ in 0..<8_192 {
            let id = UUID()
            let identity = AuthenticatedConnection(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()),
                                                   capabilityProfile: "standard")
            _ = try await dispatcher.register(connectionID: id, identity: identity, send: { _, _ in .discarded })
            connections.append(id)
        }
        await dispatcher.unregister(connectionID: connections[0])
        let fullLog = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(!fullLog.snapshot && fullLog.changes.count == 8_192)
        #expect(fullLog.changes.values.filter { $0 == 0 }.count == 1)
        for id in connections.dropFirst() { await dispatcher.unregister(connectionID: id) }
        for _ in 0..<2 {
            let identity = AuthenticatedConnection(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()),
                                                   capabilityProfile: "standard")
            _ = try await dispatcher.register(connectionID: UUID(), identity: identity, send: { _, _ in .discarded })
        }
        let rebuilt = await dispatcher.takeProfileInterestChanges(full: false)
        let expected = try #require(await dispatcher.profileInterests(since: nil))
        #expect(rebuilt.snapshot && rebuilt.changes == expected.keys && rebuilt.changes.count == 2)
        let next = await dispatcher.takeProfileInterestChanges(full: false)
        #expect(!next.snapshot && next.changes.isEmpty)
        await dispatcher.close()
    }

    @Test("ten thousand subscriptions share one author index and close releases every watcher")
    func indexAtConnectionLimit() async throws {
        let dispatcher = AuthorPresentationDispatcher(configuration: try .init(), readBatch: { requests in
            requests.map { input in Result { try .init(serverNowUnixMilliseconds: 1,
                results: input.request.keys.map { .unavailable($0) }) } }
        })
        let author = UserID(uuid: UUID()), room = RoomID(uuid: UUID())
        let identity = AuthenticatedConnection(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()), capabilityProfile: "standard")
        var subscriptions: [(UUID, UUID)] = []
        for _ in 0..<10_000 {
            let id = UUID(), view = UUID()
            let stream = try await dispatcher.registerFixture(connectionID: id, identity: identity, send: { bytes, _ in
                guard let delta = try? AuthorPresentationDelta.decode(bytes),
                      let receipt = try? AuthorPresentationReceipt(streamID: delta.streamID, viewID: delta.viewID,
                        sequence: delta.sequence, keys: delta.batch.results.map(\.key), minimumRemainingMilliseconds: 0) else { return false }
                // This test measures the watcher index. Acknowledge applied
                // denials so its clients do not also create a retry workload.
                await dispatcher.acknowledge(connectionID: id, receipt: receipt)
                return true
            })
            #expect(await dispatcher.activateRoomFixture(connectionID: id, roomID: room, viewID: view))
            #expect(await dispatcher.replaceVisibleInterests(connectionID: id, interests: try .init(
                streamID: stream, viewID: view, roomID: room, sequence: 1, userIDs: [author])))
            subscriptions.append((id, view))
        }
        #expect(await dispatcher.visibleSubscriptions(for: author).count == 10_000)
        #expect(await dispatcher.statistics().visibleInterests == 10_000)
        for (id, view) in subscriptions.prefix(100) { await dispatcher.deactivateView(connectionID: id, viewID: view) }
        #expect(await dispatcher.visibleSubscriptions(for: author).count == 9_900)
        await dispatcher.close()
        #expect(await dispatcher.statistics().visibleInterests == 0)
        #expect(await dispatcher.visibleSubscriptions(for: author).isEmpty)
    }
    @Test("visible replacement is ordered, page-bound and independent for each recipient")
    func replacement() async throws {
        let dispatcher = AuthorPresentationDispatcher(configuration: try .init(), readBatch: { requests in
            requests.map { input in Result { try .init(serverNowUnixMilliseconds: 1,
                results: input.request.keys.map { .unavailable($0) }) } }
        })
        let a = UUID(), b = UUID(), room = RoomID(uuid: UUID()), firstView = UUID(), secondView = UUID()
        let first = UserID(uuid: UUID()), second = UserID(uuid: UUID())
        let identity = AuthenticatedConnection(userID: .init(uuid: UUID()), deviceID: .init(uuid: UUID()), capabilityProfile: "standard")
        let streamA = try await dispatcher.registerFixture(connectionID: a, identity: identity, send: { _, _ in true })
        let streamB = try await dispatcher.registerFixture(connectionID: b, identity: identity, send: { _, _ in true })
        #expect(await dispatcher.activateRoomFixture(connectionID: a, roomID: room, viewID: firstView))
        #expect(await dispatcher.activateRoomFixture(connectionID: b, roomID: room, viewID: firstView))
        func interests(_ stream: UUID, view: UUID? = nil, sequence: UInt64, users: [UserID]) throws -> AuthorPresentationInterests {
            try .init(streamID: stream, viewID: view ?? firstView, roomID: room, sequence: sequence, userIDs: users)
        }
        #expect(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamA, sequence: 1, users: [first, second])))
        #expect(await dispatcher.replaceVisibleInterests(connectionID: b, interests: try interests(streamB, sequence: 1, users: [first])))
        #expect(await dispatcher.visibleSubscriptions(for: first).count == 2)
        #expect(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamA, sequence: 3, users: [second])))
        #expect(!(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamA, sequence: 2, users: [first]))))
        #expect(await dispatcher.visibleSubscriptions(for: first).map(\.connectionID) == [b])
        #expect(!(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamB, sequence: 4, users: [first]))))
        #expect(await dispatcher.activateRoomFixture(connectionID: a, roomID: room, viewID: secondView))
        #expect(await dispatcher.visibleSubscriptions(for: second).isEmpty)
        #expect(!(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamA, sequence: 5, users: [first]))))
        #expect(await dispatcher.replaceVisibleInterests(connectionID: a, interests: try interests(streamA, view: secondView, sequence: 1, users: [second])))
        #expect(await dispatcher.replaceVisibleInterests(connectionID: b, interests: try interests(streamB, sequence: 2, users: [])))
        #expect(await dispatcher.visibleSubscriptions(for: first).isEmpty)
        await dispatcher.unregister(connectionID: a)
        #expect(await dispatcher.statistics().visibleInterests == 0)
        await dispatcher.close()
    }
}
