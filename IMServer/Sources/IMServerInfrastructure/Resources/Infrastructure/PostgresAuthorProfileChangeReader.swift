import Foundation
import FluentKit
import SQLKit
import IMCore
import IMServerApplication
import IMServerContracts

/// Every page is fenced by the active publisher lease in the same snapshot.
package struct PostgresAuthorProfileChangeReader: ProfilePublisherChangeReading {
    private let database: any Database
    private let schema: String
    private let expectedSource: RealtimeJournalSourceIdentity

    package init(database: any Database, schema: String = "im", expectedSource: RealtimeJournalSourceIdentity) {
        self.database = database
        self.schema = schema
        self.expectedSource = expectedSource
    }

    package func readChanges(after cursor: UInt64?, lease: ProfilePublisherLease) async throws -> AuthorProfileChangeBatch {
        let identity = RealtimeJournalSourceIdentity(sourceID: lease.sourceID, databaseIncarnation: lease.databaseIncarnation)
        guard lease.validUntil > .now, identity == expectedSource
        else { throw ProfilePublisherReadError.sourceChanged }
        let fence: SQLQueryString = """
            AND EXISTS (
                SELECT FROM \(ident: schema).realtime_journal_source_identity i
                JOIN \(ident: schema).profile_change_publisher_lease p USING (singleton, source_id, database_incarnation)
                WHERE i.singleton AND i.source_id=\(bind: lease.sourceID)
                  AND i.database_incarnation=\(bind: lease.databaseIncarnation)
                  AND p.lease_token=\(bind: lease.token) AND p.lease_epoch=\(bind: lease.epoch)
                  AND p.process_incarnation=\(bind: lease.identity.incarnationID)
                  AND p.host_id=\(bind: lease.identity.nodeID) AND p.service_id=\(bind: lease.identity.serviceID)
                  AND p.expires_at > clock_timestamp() + interval '500 milliseconds')
            """
        let deadline = min(lease.validUntil, .now + .seconds(2))
        return try await withBoundedPostgresStatement(database: database, deadline: deadline) { sql in
            try await read(sql, after: cursor, fence: fence)
        }
    }

    private func read(_ sql: any SQLDatabase, after cursor: UInt64?, fence: SQLQueryString) async throws -> AuthorProfileChangeBatch {
        guard cursor.map({ $0 <= UInt64(Int64.max) }) ?? true else { throw ProfileControlBatchError.corruptResult }
        let rows = try await sql.raw("""
            SELECT h.sequence AS head, e.publication_sequence AS sequence, e.kind, e.owner_user_id, e.target_user_id, e.revision,
                   CASE WHEN e.publication_sequence - 1 = \(bind: Int64(cursor ?? 0))
                        THEN extract(epoch FROM statement_timestamp() - e.created_at)::float8 END AS age
            FROM \(ident: schema).author_presentation_change_head h
            LEFT JOIN LATERAL (
                SELECT * FROM (
                    SELECT publication_sequence, 'public_profile'::text AS kind,
                        NULL::uuid AS owner_user_id, source_user_id AS target_user_id, revision, created_at
                    FROM \(ident: schema).public_profile_update_outbox
                    WHERE \(bind: cursor != nil) AND publication_sequence > \(bind: Int64(cursor ?? 0))
                    UNION ALL
                    SELECT publication_sequence, kind, owner_user_id, target_user_id, revision, created_at
                    FROM \(ident: schema).author_presentation_control_changes
                    WHERE \(bind: cursor != nil) AND publication_sequence > \(bind: Int64(cursor ?? 0))
                ) events
                ORDER BY publication_sequence LIMIT 128
            ) e ON true WHERE h.singleton \(fence)
            ORDER BY e.publication_sequence
            """).all(decoding: Row.self)
        if rows.isEmpty { throw ProfilePublisherReadError.sourceChanged }
        guard let first = rows.first, first.head >= 0, rows.allSatisfy({ $0.head == first.head }) else {
            throw ProfileControlBatchError.corruptResult
        }
        let head = UInt64(first.head)
        let changes = try rows.compactMap { row -> AuthorProfileChange? in
            guard let sequence = row.sequence else {
                guard row.target == nil, row.owner == nil, row.kind == nil, row.revision == nil else { throw ProfileControlBatchError.corruptResult }
                return nil
            }
            guard sequence > 0, let target = row.target, let revision = row.revision, revision > 0 else {
                throw ProfileControlBatchError.corruptResult
            }
            let scope: AuthorProfileChange.Scope
            if row.kind == "public_profile", row.owner == nil { scope = .publicProfile(.init(uuid: target)) }
            else if let owner = row.owner {
                switch row.kind {
                case "contact_alias": scope = .contactAlias(owner: .init(uuid: owner), target: .init(uuid: target))
                case "relationship": scope = .relationship(.init(uuid: owner), .init(uuid: target))
                case "user_block": scope = .userBlock(actor: .init(uuid: owner), target: .init(uuid: target))
                default: throw ProfileControlBatchError.corruptResult
                }
            } else { throw ProfileControlBatchError.corruptResult }
            return try .init(sequence: UInt64(sequence), scope: scope, revision: UInt64(revision))
        }
        guard let cursor, cursor <= head else { return try .init(head: head, resetRequired: true, changes: []) }
        var expected = cursor
        for change in changes {
            guard change.sequence == expected + 1 else { return try .init(head: head, resetRequired: true, changes: []) }
            expected = change.sequence
        }
        if changes.isEmpty && cursor < head { return try .init(head: head, resetRequired: true, changes: []) }
        var page = try AuthorProfileChangeBatch(head: head, resetRequired: false, changes: changes)
        if let seconds = first.age, seconds.isFinite {
            page.firstPendingAge = .seconds(max(0, seconds))
        }
        return page
    }

    private struct Row: Decodable {
        let head: Int64; let sequence: Int64?; let kind: String?; let owner: UUID?; let target: UUID?; let revision: Int64?
        let age: Double?
        enum CodingKeys: String, CodingKey { case head, sequence, kind, owner = "owner_user_id", target = "target_user_id", revision, age }
    }
}
