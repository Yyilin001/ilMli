import Foundation
import IMActorContracts
import IMActorSystem

typealias ProfileRoutingHandler = @Sendable (GatewayRealtimeIdentity, Data) async throws -> Data

/// Actor-confined, fail-fast admission. Incarnation changes cannot double the
/// in-flight budget of a physical peer while a previous call is still running.
struct ProfileRoutingAdmission {
    private var nodes: Set<String> = []
    var count: Int { nodes.count }
    func contains(_ peer: GatewayRealtimeIdentity) -> Bool { nodes.contains(peer.nodeID) }

    mutating func acquire(_ peer: GatewayRealtimeIdentity, limits: RealtimeTransportLimits) throws {
        guard count < min(4, limits.maximumConcurrentCalls), nodes.insert(peer.nodeID).inserted else {
            throw ActorAuthenticationError.overloaded
        }
    }

    mutating func release(_ peer: GatewayRealtimeIdentity) {
        let removed = nodes.remove(peer.nodeID)
        assert(removed != nil)
    }
}

extension RealtimeTransportLimits {
    var profilePacketBytes: Int { min(maximumPacketBytes, 64 * 1024) }

    func validateProfilePayload(_ payload: Data) throws {
        guard !payload.isEmpty else { throw ActorAuthenticationError.invalidRequest }
        guard payload.count <= profilePacketBytes else { throw ActorAuthenticationError.oversized }
    }
}

/// The profile envelope owns its MAC domain and is bound to the same physical
/// endpoint, incarnation and replay window as the rest of the realtime session.
/// The payload is a fixed-field protobuf decoded by the application after auth.
struct ProfileRoutingCall: Codable, Sendable, ActorSessionBoundCall, ActorMACBody {
    static let macDomain = Data("IMActorCluster.ProfileRoutingCall.v1".utf8)
    let caller: GatewayRealtimeIdentity
    let recipient: GatewayRealtimeIdentity
    let sessionID: UUID
    let sequence: UInt64
    let attemptID: UUID
    let payload: Data

    static func preflight(_ packet: ActorSignedPacket, limits: RealtimeTransportLimits) throws {
        try Task.checkCancellation()
        guard packet.signature.count == 32 else { throw ActorAuthenticationError.invalidSignature }
        guard packet.body.count <= limits.profilePacketBytes else { throw ActorAuthenticationError.oversized }
        if let deadline = IMRemoteCall.deadline, deadline <= .now { throw IMActorError.deadlineExceeded }
    }

    func authenticate(peer: ActorTrustedService, receiving identity: GatewayRealtimeIdentity, trust: ActorTrustStore) throws {
        guard peer.serviceID.rawValue == caller.serviceID, peer.permissions.contains(.realtimePublish) else {
            throw ActorAuthenticationError.forbidden
        }
        _ = try trust.validateProfilePeer(caller)
        guard recipient == identity else { throw ActorAuthenticationError.wrongRecipient }
    }

    func apply(_ handler: ProfileRoutingHandler, mac: ActorSessionMAC, limits: RealtimeTransportLimits) async throws -> ActorSignedPacket {
        let result = try await handler(caller, payload)
        try limits.validateProfilePayload(result)
        let reply = ProfileRoutingReply(recipient: recipient, sessionID: sessionID, sequence: sequence,
            attemptID: attemptID, payload: result)
        return try mac.seal(reply, reply: true, maximumBytes: limits.profilePacketBytes)
    }

    func send(mac: ActorSessionMAC, limits: RealtimeTransportLimits,
              invoke: @Sendable (ActorSignedPacket) async throws -> ActorSignedPacket) async throws -> Data {
        let packet = try mac.seal(self, reply: false, maximumBytes: limits.profilePacketBytes)
        let response = try await IMRemoteCall.with(timeout: limits.callTimeout) {
            try await invoke(packet)
        }
        try Self.preflight(response, limits: limits)
        let reply = try mac.open(response, as: ProfileRoutingReply.self, reply: true, maximumBytes: limits.profilePacketBytes)
        guard reply.recipient == recipient, reply.sessionID == sessionID, reply.sequence == sequence,
              reply.attemptID == attemptID else { throw ActorAuthenticationError.wrongRecipient }
        return reply.payload
    }
}

struct ProfileRoutingReply: Codable, Sendable, ActorMACBody {
    static let macDomain = Data("IMActorCluster.ProfileRoutingReply.v1".utf8)
    let recipient: GatewayRealtimeIdentity
    let sessionID: UUID
    let sequence: UInt64
    let attemptID: UUID
    let payload: Data
}

/// Both publication and interest control share a physical peer. Serialize these
/// bursts without queueing behind a busy unrelated peer or reserving chat slots.
/// The queue holds at most 64 already size-checked frames (4 MiB), eight per peer.
actor ProfileRoutingQueue {
    private struct Waiter {
        let id: UUID
        let peer: GatewayRealtimeIdentity
        let deadline: ContinuousClock.Instant
        let continuation: CheckedContinuation<Void, any Error>
    }
    private var pending: [Waiter] = []
    var pendingCount: Int { pending.count }
    private var active = ProfileRoutingAdmission()
    private var accepting = true
    private var timer: Task<Void, Never>?
    private var timerDeadline: ContinuousClock.Instant?
    let limits: RealtimeTransportLimits

    init(limits: RealtimeTransportLimits) { self.limits = limits }

    func perform(_ payload: Data, to peer: GatewayRealtimeIdentity, deadline: ContinuousClock.Instant? = nil,
                 operation: @Sendable () async throws -> Data) async throws -> Data {
        try Task.checkCancellation()
        try limits.validateProfilePayload(payload)
        guard accepting else { throw ActorAuthenticationError.overloaded }
        let latest = ContinuousClock.now + limits.callTimeout
        let until = min(deadline ?? latest, IMRemoteCall.deadline ?? latest, latest)
        guard until > .now else { throw IMActorError.deadlineExceeded }
        if active.contains(peer) || active.count >= min(4, limits.maximumConcurrentCalls) {
            guard pending.count < 64, pending.lazy.filter({ $0.peer.nodeID == peer.nodeID }).count < 8 else {
                throw ActorAuthenticationError.overloaded
            }
            let id = UUID()
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                    pending.append(.init(id: id, peer: peer, deadline: until, continuation: continuation))
                    reschedule()
                }
            } onCancel: {
                Task { await self.cancel(id) }
            }
        } else {
            try active.acquire(peer, limits: limits)
        }
        defer { active.release(peer); admit() }
        try Task.checkCancellation()
        guard accepting else { throw ActorAuthenticationError.overloaded }
        return try await IMRemoteCall.with(timeout: ContinuousClock.now.duration(to: until), operation: operation)
    }

    private func cancel(_ id: UUID) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending.remove(at: index).continuation.resume(throwing: CancellationError())
        reschedule()
    }

    private func admit() {
        var index = 0
        while index < pending.count {
            let waiter = pending[index]
            if waiter.deadline <= .now {
                pending.remove(at: index).continuation.resume(throwing: IMActorError.deadlineExceeded)
            } else if (try? active.acquire(waiter.peer, limits: limits)) != nil {
                pending.remove(at: index).continuation.resume()
            } else {
                index += 1
            }
        }
        reschedule()
    }

    private func reschedule() {
        let next = pending.map(\.deadline).min()
        guard timerDeadline != next else { return }
        timer?.cancel()
        timer = nil
        timerDeadline = next
        guard let next else { return }
        timer = Task {
            do { try await Task.sleep(until: next, clock: .continuous) } catch { return }
            guard timerDeadline == next else { return }
            timerDeadline = nil
            timer = nil
            admit()
        }
    }

    func stop() {
        accepting = false
        for waiter in pending { waiter.continuation.resume(throwing: ActorAuthenticationError.overloaded) }
        pending.removeAll()
        reschedule()
    }
}
