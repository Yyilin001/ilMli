import Foundation
import IMActorCluster
import IMActorContracts
import IMServer
import IMServerContracts
import IMServerApplication
import IMServerInfrastructure
import Synchronization

/// One service per physical control database in this process. A Core can
/// serve remote subscribers even without a resource provider or TLS listener.
final class GatewayProfileRouting: Sendable {
    private let publisher: ProfileOutboxPublisher?
    private let source: ProfileSourceRouter?
    private let partition: ProfileSubscriptionPartition?
    private let receiver: ProfileInterestCoordinator?
    private let workers = Mutex<[Task<Void, Never>]>([])
    private let closing = Mutex<Task<Void, Never>?>(nil)

    private init(publisher: ProfileOutboxPublisher?, source: ProfileSourceRouter?,
                 partition: ProfileSubscriptionPartition?, receiver: ProfileInterestCoordinator?) {
        self.publisher = publisher
        self.source = source
        self.partition = partition
        self.receiver = receiver
    }

    static func build(configuration: GatewayRuntimeConfiguration, prepared: GatewayPreparedAssembly,
                      catalog: GatewayJournalSourceCatalog, handle: RealtimeTransportHandle,
                      shard: RealtimeShardTransportHandle, qualification: ActorServiceQualification,
                      authors: AuthorPresentationRuntime?) async throws -> GatewayProfileRouting? {
        let actor = prepared.roomOwners.actorConfiguration
        let serve = !actor.isSingleCoreIngress
        guard serve || authors != nil else { return nil }
        let control = try catalog.entry(logicalAlias: "control")
        let database = prepared.topology.maintenanceDatabase
        let schema = configuration.fixedStorage.room.schema
        let leases = PostgresProfilePublisherLeaseStore(database: database, schema: schema, expectedSource: control.identity)
        try await leases.verifyReadiness(requiresWrite: serve)
        let owners = actor.allowedRealtimeOwnerNodeIDs
        let current: @Sendable () async throws -> ProfilePublisherLease? = {
            guard let value = try await leases.current(), owners.contains(value.identity.nodeID) else { return nil }
            return value
        }
        let port = ProfileShardPort(snapshot: { await shard.profileRouteSnapshot() },
                                    send: { try await shard.sendProfileRouting($0, to: $1) })
        var partition: ProfileSubscriptionPartition?
        var publisher: ProfileOutboxPublisher?
        var source: ProfileSourceRouter?
        if serve {
            let router = ProfileSourceRouter(port: port)
            let service = ProfileSubscriptionPartition(qualification: { qualification.snapshot()?.generation },
                checkLease: current, validateCallback: { try handle.validateProfileCallback($0) },
                callback: { try await handle.sendProfileRouting($0, to: $1) })
            try await shard.configureProfileRouting { [weak service] caller, bytes in
                guard let service else { throw RealtimeDirectoryError.invalidInput }
                return try await service.receive(from: caller, bytes: bytes)
            }
            source = router
            partition = service
            let reader = PostgresAuthorProfileChangeReader(database: database, schema: schema, expectedSource: control.identity)
            publisher = ProfileOutboxPublisher(reader: reader, store: leases, identity: handle.descriptor.identity,
                preferred: owners.min() == configuration.gatewayNodeID,
                qualified: { qualification.snapshot() != nil },
                publish: { try await router.publish($0, batch: $1) }, retired: { await router.retired($0) })
        }
        var receiver: ProfileInterestCoordinator?
        if let authors {
            let coordinator = ProfileInterestCoordinator(authors: authors, descriptor: handle.descriptor,
                                                          port: port, checkLease: current)
            try await handle.configureProfileRouting { [weak coordinator] caller, bytes in
                guard let coordinator else { throw RealtimeDirectoryError.invalidInput }
                return try await coordinator.receive(from: caller, bytes: bytes)
            }
            receiver = coordinator
        }
        return .init(publisher: publisher, source: source, partition: partition, receiver: receiver)
    }

    func install(_ values: [GatewayRealtimePartitionControl.Installed]) async {
        await partition?.install(values.map { .init(token: $0.token, deadline: $0.deadline, qualification: $0.qualificationGeneration) })
    }

    func start(_ supervisor: GatewayWorkerSupervisor) {
        if let publisher {
            let task = supervisor.start { await publisher.run() }
            workers.withLock { $0.append(task) }
        }
        if let receiver {
            let task = supervisor.start { await receiver.run() }
            workers.withLock { $0.append(task) }
        }
    }

    func close() async {
        let task = closing.withLock { slot in
            if let task = slot { return task }
            let active = workers.withLock { $0 }
            for task in active { task.cancel() }
            let result = Task { [partition] in
                await partition?.close()
                for task in active { await task.value }
            }
            slot = result
            return result
        }
        await task.value
    }

    func metrics() async -> [String: Int] {
        var values = ["service_enabled": partition == nil ? 0 : 1]
        if let stats = await publisher?.statistics() {
            values["publisher_active"] = stats.active ? 1 : 0
            values["publisher_scans_total"] = stats.scans
            values["publisher_empty_scans_total"] = stats.emptyScans
            values["publisher_rows_total"] = stats.rows
            values["publisher_failures_total"] = stats.failures
            values["publisher_resets_total"] = stats.resets
            values["publisher_backlog"] = Int(stats.head - min(stats.cursor, stats.head))
            values["publisher_lease_ms"] = Self.milliseconds(stats.leaseRemaining)
            values["publisher_backlog_ms"] = Self.milliseconds(stats.backlogAge)
            values["publisher_read_ms_total"] = Self.milliseconds(stats.readTime)
        }
        if let source { values.merge(await source.metrics()) { _, value in value } }
        if let partition { values.merge(await partition.metrics()) { _, value in value } }
        if let receiver { values.merge(await receiver.metrics()) { _, value in value } }
        return values
    }

    private static func milliseconds(_ value: Duration) -> Int {
        let parts = value.components
        return Int(parts.seconds * 1_000 + parts.attoseconds / 1_000_000_000_000_000)
    }
}
