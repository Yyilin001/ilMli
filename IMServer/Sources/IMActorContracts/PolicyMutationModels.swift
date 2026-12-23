import Foundation
import IMCore

public struct PolicyAccountDisableCommandWire: Codable, Equatable, Sendable {
    public let userID: UUID
    public let operationID: UUID
    public let reason: String
    public let operatorPrincipal: String
    public let durationSeconds: Int?
    public init(userID: UUID, operationID: UUID, reason: String, operatorPrincipal: String, durationSeconds: Int? = nil) {
        self.userID = userID; self.operationID = operationID; self.reason = reason; self.operatorPrincipal = operatorPrincipal
        self.durationSeconds = durationSeconds
    }
}
public struct PolicyAccountRestoreCommandWire: Codable, Equatable, Sendable {
    public let userID: UUID
    public let operationID: UUID
    public let disableOperationID: UUID
    public let operatorPrincipal: String
    public init(userID: UUID, operationID: UUID, disableOperationID: UUID, operatorPrincipal: String) {
        self.userID = userID
        self.operationID = operationID
        self.disableOperationID = disableOperationID
        self.operatorPrincipal = operatorPrincipal
    }
}
public enum PolicyMutationCommand: Codable, Equatable, Sendable {
    case social(SocialOperationCommand)
    case strangerPreference(AccountPreferenceCommand)
    case disable(PolicyAccountDisableCommandWire)
    case restore(PolicyAccountRestoreCommandWire)
}
public enum PolicyMutationResult: Codable, Equatable, Sendable {
    case social(SocialOperationRecoveryResult)
    case preference(AccountPreferenceRecoveryResult)
    case disable(PolicyAccountDisableReceipt)
    case restore(restored: Bool)
}
public struct PolicyAccountDisableReceipt: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case disabled, idempotent, alreadyDisabled }
    public let kind: Kind
    public let disabledAt: Date
    public init(kind: Kind, disabledAt: Date) { self.kind = kind; self.disabledAt = disabledAt }
}
