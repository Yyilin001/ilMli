import Foundation

/// Owns the author read and delivery pipeline. The Actor subscription is
/// stopped by its transport owner before these dependencies are drained.
public actor AuthorPresentationRuntime {
    public nonisolated let dispatcher: AuthorPresentationDispatcher
    public nonisolated let ingress: AuthorPresentationIngress
    public nonisolated let readDiagnostics: @Sendable () -> ProfilePresentationReadDiagnostics.Snapshot
    private let closeReader: @Sendable () async -> Void
    private var closing: Task<Void, Never>?
    private var ready = false
    private var interruptions = 0, received = 0, applied = 0

    public init(configuration: AuthorPresentationDispatcher.Configuration,
                ingressConfiguration: AuthorPresentationIngress.Configuration,
                readBatch: @escaping AuthorPresentationDispatcher.BatchRead,
                readDiagnostics: @escaping @Sendable () -> ProfilePresentationReadDiagnostics.Snapshot = { .init() },
                closeReader: @escaping @Sendable () async -> Void) {
        let dispatcher = AuthorPresentationDispatcher(configuration: configuration, readBatch: readBatch)
        self.dispatcher = dispatcher
        ingress = .init(configuration: ingressConfiguration, dispatcher: dispatcher)
        self.closeReader = closeReader
        self.readDiagnostics = { readDiagnostics().merging(dispatcher.readDiagnostics.snapshot()) }
    }

    package func start() async {
        guard closing == nil else { return }
        await dispatcher.startProfileMaintenance()
    }

    package func profileMetrics() -> [String: Int] {
        ["route_ready": ready ? 1 : 0, "route_interruptions_total": interruptions,
         "route_received_total": received, "route_applied_total": applied]
    }

    package func applyRoute(_ changes: [AuthorProfileInvalidation], generations: ProfileBindings) async {
        guard closing == nil, !changes.isEmpty else { return }
        // Callbacks can arrive before the first coverage probe completes.
        received += changes.count
        let count = await dispatcher.applyProfileInvalidations(changes, generations: generations)
        applied += count
    }

    package func routeAdded(_ generations: ProfileBindings) async {
        guard closing == nil else { return }
        // Read after the subscription ACK, including on reconnect. This covers
        // commits before registration even if no later invalidation arrives.
        await dispatcher.resetProfileInterests(generations)
    }

    package func routeReady() {
        if closing == nil { ready = true }
    }

    package func routeUnavailable(interrupted: Bool) async {
        if ready && interrupted { interruptions += 1 }
        ready = false
        await dispatcher.profileSourceUnavailable()
    }

    public func close() async {
        if let closing { await closing.value; return }
        ready = false
        let task = Task { [ingress, dispatcher, closeReader] in
            await ingress.close()
            await dispatcher.close()
            await closeReader()
        }
        closing = task
        await task.value
    }
}
