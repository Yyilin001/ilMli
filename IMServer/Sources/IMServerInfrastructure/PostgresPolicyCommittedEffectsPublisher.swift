import IMActorContracts
import Foundation
import IMCore
import IMServerApplication
import IMServerContracts

/// Reconstructs post-commit propagation from durable commands, including work
/// recovered without the original HTTP caller. No authorization is granted here.
package struct PostgresPolicyCommittedEffectsPublisher: Sendable {
    private let journal: PostgresPolicyAuthorizationJournal
    private let delivery: any UserShardProjectionDelivering
    package init(journal: PostgresPolicyAuthorizationJournal, delivery: any UserShardProjectionDelivering) {
        self.journal = journal; self.delivery = delivery
    }
    package func publish(_ notification: PolicyCommitNotification) async throws {
        let change = try await journal.committedPublication(notification)
        let mutation = try ServerJSON.decode(DurablePolicyMutation.self, from: Data(change.commandJSON.utf8))
        try mutation.validate()
        guard try mutation.scope.key == change.scopeKey, mutation.operationKey == change.operationKey,
              try mutation.fingerprint == change.fingerprint, let receipt = change.receipt else {
            throw PolicyAuthorizationLifecycleError.corruptPersistence
        }
        let result = try ServerJSON.decode(PolicyMutationResult.self, from: receipt)
        var requests: [UserShardProjectionDeliveryRequest] = []
        switch (mutation, result) {
        case (.social(let command), .social(let result)):
            if case .receipt(let receipt) = result, case .applied = receipt.outcome {
                let event = try EventID(command.identity.operation.rawOperationID)
                switch command.action {
                case .relationship:
                    requests = [command.actorUserID, command.targetUserID].map {
                        .init(userID: $0, sourceEventID: event, projectionKinds: ["relationship"])
                    }
                case .userBlock(let action):
                    // The block list belongs only to the actor. Require a target
                    // acknowledgement only when a relationship was also removed.
                    let removed: Bool
                    if action == .block {
                        removed = try await journal.blockRemovedRelationship(
                            actor: command.actorUserID.requireUUID(), operation: event.requireUUID())
                    } else {
                        removed = false
                    }
                    requests = [.init(userID: command.actorUserID, sourceEventID: event,
                        projectionKinds: removed ? ["user_block", "relationship"] : ["user_block"])]
                    if removed {
                        requests.append(.init(userID: command.targetUserID, sourceEventID: event,
                                              projectionKinds: ["relationship"]))
                    }
                }
            }
        case (.strangerPreference(let command), .preference(let result)):
            if case .receipt(let receipt) = result, case .applied = receipt.outcome {
                requests = [.init(userID: command.identity.accountID,
                    sourceEventID: try EventID(command.identity.operation.rawOperationID), projectionKinds: ["stranger_message_permission"])]
            }
        case (.disable, .disable), (.restore, .restore):
            // Existing workers consume the transactional profile outbox and
            // the device revocations emitted only when disabling an account.
            break
        default: throw PolicyAuthorizationLifecycleError.corruptPersistence
        }
        if !requests.isEmpty {
            let acknowledgements = try await delivery.deliverToCurrentShard(requests)
            guard acknowledgements.count == requests.count, acknowledgements.allSatisfy({ ($0 ?? 0) > 0 }) else {
                throw PolicyAuthorizationLifecycleError.notDrained
            }
        }
    }
}
