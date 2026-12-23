import Foundation
import Testing
import SQLKit
import IMActorContracts
import IMServerContracts
@testable import IMServerApplication
@testable import IMServerInfrastructure

@Suite("Profile publication fence", .serialized, .timeLimit(.minutes(1)),
       .enabled(if: ProcessInfo.processInfo.environment["IM_POSTGRES_TEST_DATABASE_IS_DISPOSABLE"] == "1"))
struct PostgresProfilePublisherLeaseTests {
    @Test("Concurrent Core claims, replay, expiry and stale release")
    func exclusivityAndExpiry() async throws {
        try await withJournalDatabase { database, sql, schema in
            let store = PostgresProfilePublisherLeaseStore(database: database, schema: schema)
            try await store.verifyReadiness()
            #expect(try await store.current() == nil)
            let claims = try await withThrowingTaskGroup(of: ProfilePublisherLease?.self) { group in
                for node in ["a", "b"] {
                    let candidate = identity(node)
                    group.addTask { try await store.claim(identity: candidate, token: UUID()) }
                }
                var winners = [ProfilePublisherLease]()
                for try await result in group {
                    if let result { winners.append(result) }
                }
                return winners
            }
            #expect(claims.count == 1)
            let first = try #require(claims.first)
            #expect(first.epoch == 1 && first.validUntil > .now)
            let replay = try #require(try await store.claim(identity: first.identity, token: first.token))
            #expect(replay.isSameTerm(as: first))
            #expect(try await store.claim(identity: first.identity, token: UUID()) == nil)
            let renewed = try #require(try await store.renew(first))
            #expect(renewed.isSameTerm(as: first))
            try await reinstall(sql, schema: schema)
            #expect(try await store.current()?.isSameTerm(as: first) == true)
            try await sql.raw("""
                UPDATE \(ident: schema).profile_change_publisher_lease
                SET expires_at=clock_timestamp() - interval '1 second'
                """).run()
            #expect(try await store.renew(first) == nil)
            #expect(try await store.current() == nil)
            let next = try #require(try await store.claim(identity: identity("b"), token: UUID()))
            #expect(next.epoch == 2 && next.token != first.token)
            try await store.release(first)
            #expect(try await store.current()?.isSameTerm(as: next) == true)
            try await store.release(next)
            #expect(try await store.current() == nil)
            let third = try #require(try await store.claim(identity: first.identity, token: UUID()))
            #expect(third.epoch == 3)
        }
    }

    @Test("A single snapshot fences H0 and every page before and after a database restore")
    func fencedPagingAndIdentity() async throws {
        try await withJournalDatabase { database, sql, schema in
            let source = try await PostgresRealtimeChangeJournalStore(database: database, schema: schema).sourceIdentity()
            let store = PostgresProfilePublisherLeaseStore(database: database, schema: schema, expectedSource: source)
            let reader = PostgresAuthorProfileChangeReader(database: database, schema: schema, expectedSource: source)
            let first = try #require(try await store.claim(identity: identity("a"), token: UUID()))
            let h0 = try await reader.readChanges(after: nil, lease: first)
            #expect(h0.resetRequired && h0.head == 0)
            try await sql.raw("""
                INSERT INTO \(ident: schema).public_profile_update_outbox(source_event_id,source_user_id,revision,created_at)
                SELECT gen_random_uuid(),gen_random_uuid(),n,clock_timestamp() - interval '12 seconds' FROM generate_series(1,129) n
                """).run()
            let page = try await reader.readChanges(after: h0.head, lease: first)
            #expect(page.head == 129 && page.changes.count == 128 && page.changes.last?.sequence == 128)
            #expect((page.firstPendingAge ?? .zero) >= .seconds(12))
            #expect(h0.firstPendingAge == nil)
            #expect(try await reader.readChanges(after: 129, lease: first).firstPendingAge == nil)
            let last = try await reader.readChanges(after: 128, lease: first)
            #expect(last.head == 129 && last.changes.count == 1 && last.changes.last?.sequence == 129)
            try await sql.raw("DELETE FROM \(ident: schema).public_profile_update_outbox WHERE publication_sequence = 129").run()
            #expect(try await reader.readChanges(after: 128, lease: first).resetRequired)
            try await store.release(first)
            let second = try #require(try await store.claim(identity: identity("a"), token: UUID()))
            await #expect(throws: ProfilePublisherReadError.sourceChanged) {
                try await reader.readChanges(after: nil, lease: first)
            }
            #expect(try await reader.readChanges(after: nil, lease: second).head == 129)
            try await sql.raw("UPDATE \(ident: schema).realtime_journal_source_identity SET database_incarnation=gen_random_uuid()").run()
            await #expect(throws: ProfilePublisherReadError.sourceChanged) {
                try await reader.readChanges(after: 129, lease: second)
            }
            await #expect(throws: RealtimePartitionStoreError.corruptPersistenceState) { try await store.current() }
            await #expect(throws: RealtimePartitionStoreError.corruptPersistenceState) { try await store.renew(second) }
            let restored = PostgresProfilePublisherLeaseStore(database: database, schema: schema)
            #expect(try await restored.current() == nil)
            let third = try #require(try await restored.claim(identity: identity("a"), token: UUID()))
            #expect(third.databaseIncarnation != second.databaseIncarnation && third.epoch == second.epoch + 1)
            try await restored.release(second)
            #expect(try await restored.current()?.isSameTerm(as: third) == true)
        }
    }

    @Test("Readiness rejects missing extensions, missing singleton rows and schema drift without repairs")
    func readiness() async throws {
        try await withUserEventDatabase { database, sql, schema in
            let store = PostgresProfilePublisherLeaseStore(database: database, schema: schema)
            await #expect(throws: RealtimeJournalSchemaReadinessError.unavailableContract) {
                try await store.verifyReadiness()
            }
            try await reinstall(sql, schema: schema)
            try await store.verifyReadiness(requiresWrite: false)
            try await sql.raw("DELETE FROM \(ident: schema).profile_change_publisher_lease").run()
            await #expect(throws: RealtimePartitionStoreError.corruptPersistenceState) { try await store.verifyReadiness() }
            #expect(try await sql.raw("SELECT singleton FROM \(ident: schema).profile_change_publisher_lease").all().isEmpty)
            try await reinstall(sql, schema: schema)
            try await store.verifyReadiness()
            try await sql.raw("ALTER TABLE \(ident: schema).profile_change_publisher_lease DROP CONSTRAINT profile_publisher_assignment").run()
            await #expect(throws: RealtimeJournalSchemaReadinessError.unavailableContract) {
                try await store.verifyReadiness()
            }
            // Ordinary journals on non-control databases have a separate readiness contract.
            try await RealtimeJournalSchemaReadiness.verify(database: database, schema: schema)
        }
    }

    private func identity(_ node: String) -> GatewayRealtimeIdentity {
        .init(nodeID: node, serviceID: "core", incarnationID: UUID())
    }

    private func reinstall(_ sql: any SQLDatabase, schema: String) async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appending(path: "infra/sql/realtime-change-journal.sql"), encoding: .utf8)
            .replacingOccurrences(of: "\\bim(?!-)\\b", with: schema, options: .regularExpression)
        for statement in postgresStatements(in: source) where !statement.isEmpty && statement != "BEGIN" && statement != "COMMIT" {
            try await sql.raw("\(unsafeRaw: statement)").run()
        }
    }
}
