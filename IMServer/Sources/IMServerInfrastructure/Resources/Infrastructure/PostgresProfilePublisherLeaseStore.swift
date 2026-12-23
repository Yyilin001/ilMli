import Foundation
import FluentKit
import SQLKit
import IMActorContracts
import IMServerApplication
import IMServerContracts

/// The only writer of the control database's profile publication fence.
/// Local deadlines start before connection acquisition, never on receipt.
package struct PostgresProfilePublisherLeaseStore: ProfilePublisherLeaseStore {
    private let database: any Database
    private let schema: String
    private let expectedSource: RealtimeJournalSourceIdentity?
    private static let duration: TimeInterval = 10
    private static let margin: TimeInterval = 0.5
    private static let timeout: Duration = .seconds(2)

    package init(database: any Database, schema: String = "im", expectedSource: RealtimeJournalSourceIdentity? = nil) {
        self.database = database
        self.schema = schema
        self.expectedSource = expectedSource
    }

    /// Check the control database separately from the other journal sources.
    /// Subscribers need SELECT and publisher candidates also need UPDATE.
    package func verifyReadiness(requiresWrite: Bool = true) async throws {
        struct Ready: Decodable { let ready: Bool }
        try await withBoundedPostgresStatement(database: database, deadline: .now + Self.timeout) { sql in
            let check = try await sql.raw("""
                SELECT has_table_privilege(t.oid,'SELECT')
                  AND (NOT \(bind: requiresWrite) OR has_table_privilege(t.oid,'UPDATE'))
                  AND NOT EXISTS (
                    SELECT FROM (VALUES ('singleton','bool',true),('source_id','uuid',false),
                      ('database_incarnation','uuid',false),('host_id','text',false),('service_id','text',false),
                      ('process_incarnation','uuid',false),('lease_epoch','int8',true),('lease_token','uuid',false),
                      ('expires_at','timestamptz',true),('updated_at','timestamptz',true)) x(col,typ,required)
                    WHERE NOT EXISTS (SELECT FROM pg_attribute a JOIN pg_type p ON p.oid=a.atttypid
                      WHERE a.attrelid=t.oid AND NOT a.attisdropped AND a.attname=x.col
                        AND p.typname=x.typ AND a.attnotnull=x.required))
                  AND EXISTS (SELECT FROM pg_constraint c JOIN pg_attribute a ON a.attrelid=t.oid
                    WHERE c.conrelid=t.oid AND c.contype='p' AND c.convalidated AND NOT c.condeferrable
                      AND c.conkey=ARRAY[a.attnum] AND a.attname='singleton')
                  AND NOT EXISTS (
                    SELECT FROM (VALUES ('profile_publisher_singleton',1),('profile_publisher_host',1),
                       ('profile_publisher_service',1),('profile_publisher_time',2),
                       ('profile_publisher_assignment',7)) x(name,cols)
                    WHERE NOT EXISTS (SELECT FROM pg_constraint c WHERE c.conrelid=t.oid AND c.contype='c'
                      AND c.convalidated AND c.conname=x.name AND cardinality(c.conkey)=x.cols
                      AND (x.name!='profile_publisher_singleton' OR pg_get_expr(c.conbin,c.conrelid)='singleton')))
                  AS ready
                FROM pg_class t JOIN pg_namespace n ON n.oid=t.relnamespace
                WHERE n.nspname=\(bind: schema) AND t.relname='profile_change_publisher_lease'
                  AND t.relkind='r' AND t.relpersistence='p'
                """).first(decoding: Ready.self)
            guard check?.ready == true else { throw RealtimeJournalSchemaReadinessError.unavailableContract }
            _ = try await read(sql, lock: false)
        }
    }

    package func current() async throws -> ProfilePublisherLease? {
        let began = ContinuousClock.now
        return try await withBoundedPostgresStatement(database: database, deadline: began + Self.timeout) { sql in
            try await read(sql, lock: false).proof(began: began)
        }
    }

    package func claim(identity: GatewayRealtimeIdentity, token: UUID) async throws -> ProfilePublisherLease? {
        guard (1...128).contains(identity.nodeID.utf8.count), (1...128).contains(identity.serviceID.utf8.count)
        else { throw RealtimePartitionStoreError.invalidInput }
        return try await change(.claim(identity, token))
    }

    package func renew(_ lease: ProfilePublisherLease) async throws -> ProfilePublisherLease? {
        guard lease.validUntil > .now else { return nil }
        return try await change(.renew(lease))
    }

    package func release(_ lease: ProfilePublisherLease) async throws {
        _ = try await change(.release(lease))
    }

    private enum Change: Sendable {
        case claim(GatewayRealtimeIdentity, UUID)
        case renew(ProfilePublisherLease)
        case release(ProfilePublisherLease)
    }

    private func change(_ request: Change) async throws -> ProfilePublisherLease? {
        let began = ContinuousClock.now
        return try await RoomSQLDeadline.$current.withValue(began + Self.timeout) {
            try await withPostgresTransactionRetry(database: database, maximumRetryCount: 0,
                classifyCommitFailure: true, useRoomDeadline: true) { db -> ProfilePublisherLease? in
                guard let sql = db as? any SQLDatabase else { throw RealtimePartitionStoreError.invalidInput }
                let row = try await read(sql, lock: true)
                let identity: GatewayRealtimeIdentity
                let token: UUID
                let epoch: Int64
                let expiry: Date
                switch request {
                case let .claim(candidate, id):
                    if row.active {
                        guard row.identity == candidate, row.lease_token == id else { return nil }
                        return row.proof(began: began)
                    }
                    guard row.lease_epoch < Int64.max else { throw RealtimePartitionStoreError.corruptPersistenceState }
                    identity = candidate
                    token = id
                    epoch = row.lease_epoch + 1
                    expiry = row.sampled_at.addingTimeInterval(Self.duration)
                case let .renew(lease):
                    guard row.active, row.matches(lease), lease.validUntil > .now else { return nil }
                    identity = lease.identity
                    token = lease.token
                    epoch = lease.epoch
                    expiry = row.sampled_at.addingTimeInterval(Self.duration)
                case let .release(lease):
                    guard row.active, row.matches(lease) else { return nil }
                    identity = lease.identity
                    token = lease.token
                    epoch = lease.epoch
                    expiry = row.sampled_at
                }
                let updated = try await sql.raw("""
                    UPDATE \(ident: schema).profile_change_publisher_lease
                    SET source_id=\(bind: row.source.sourceID), database_incarnation=\(bind: row.source.databaseIncarnation),
                        host_id=\(bind: identity.nodeID), service_id=\(bind: identity.serviceID),
                        process_incarnation=\(bind: identity.incarnationID), lease_epoch=\(bind: epoch),
                        lease_token=\(bind: token), expires_at=\(bind: expiry), updated_at=\(bind: row.sampled_at)
                    WHERE singleton
                    RETURNING *, \(bind: row.source.sourceID)::uuid AS actual_source,
                       \(bind: row.source.databaseIncarnation)::uuid AS actual_incarnation,
                       \(bind: row.sampled_at)::timestamptz AS sampled_at
                    """).all(decoding: Row.self)
                guard updated.count == 1, let saved = updated.first, saved.identity == identity,
                      saved.lease_epoch == epoch, saved.lease_token == token, saved.boundToSource,
                      abs(saved.expires_at.timeIntervalSince(expiry)) < 0.000_01
                else { throw RealtimePartitionStoreError.corruptPersistenceState }
                return saved.proof(began: began)
            }
        }
    }

    /// The materialized subquery acquires the row lock before sampling
    /// database time, including when an earlier claimant held the lock.
    private func read(_ sql: any SQLDatabase, lock: Bool) async throws -> Row {
        let locking: SQLQueryString = lock ? "FOR UPDATE OF l" : ""
        let rows = try await sql.raw("""
            WITH observed AS MATERIALIZED (
                SELECT l.*, i.source_id AS actual_source, i.database_incarnation AS actual_incarnation
                FROM \(ident: schema).profile_change_publisher_lease l
                CROSS JOIN \(ident: schema).realtime_journal_source_identity i
                WHERE i.singleton LIMIT 2 \(locking)
            )
            SELECT *, clock_timestamp() AS sampled_at FROM observed
            """).all(decoding: Row.self)
        guard rows.count == 1, let row = rows.first, row.singleton, row.valid,
              expectedSource == nil || expectedSource == row.source else {
            throw RealtimePartitionStoreError.corruptPersistenceState
        }
        return row
    }

    private struct Row: Decodable, Sendable {
        let singleton: Bool
        let actual_source, actual_incarnation: UUID
        let source_id, database_incarnation, process_incarnation, lease_token: UUID?
        let host_id, service_id: String?
        let lease_epoch: Int64
        let expires_at, sampled_at: Date

        var source: RealtimeJournalSourceIdentity {
            .init(sourceID: actual_source, databaseIncarnation: actual_incarnation)
        }
        var boundToSource: Bool { actual_source == source_id && actual_incarnation == database_incarnation }
        var active: Bool { boundToSource && lease_epoch > 0 && expires_at > sampled_at }
        var identity: GatewayRealtimeIdentity? {
            guard let host_id, let service_id, let process_incarnation,
                  (1...128).contains(host_id.utf8.count), (1...128).contains(service_id.utf8.count) else { return nil }
            return .init(nodeID: host_id, serviceID: service_id, incarnationID: process_incarnation)
        }
        var valid: Bool {
            guard postgresTimestampCanEncode(expires_at), postgresTimestampCanEncode(sampled_at) else { return false }
            if lease_epoch == 0 {
                return source_id == nil && database_incarnation == nil && host_id == nil
                    && service_id == nil && process_incarnation == nil && lease_token == nil
            }
            return lease_epoch > 0 && identity != nil && lease_token != nil && source_id != nil && database_incarnation != nil
        }
        func matches(_ lease: ProfilePublisherLease) -> Bool {
            lease.sourceID == source_id && lease.databaseIncarnation == database_incarnation
                && lease.identity == identity && lease.epoch == lease_epoch && lease.token == lease_token
        }
        func proof(began: ContinuousClock.Instant) -> ProfilePublisherLease? {
            guard active, let identity, let lease_token else { return nil }
            let seconds = min(duration, expires_at.timeIntervalSince(sampled_at)) - margin
            let until = began + .seconds(seconds)
            guard until > .now else { return nil }
            return .init(sourceID: actual_source, databaseIncarnation: actual_incarnation, identity: identity,
                         epoch: lease_epoch, token: lease_token, validUntil: until)
        }
    }
}
