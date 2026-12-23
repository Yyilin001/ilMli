import Foundation
import IMActorContracts
import IMCore

/// Committed content invalidation, never a presentation or an access grant.
public struct AuthorProfileChange: Sendable, Equatable {
    public enum Scope: Sendable, Equatable {
        case publicProfile(UserID)
        case contactAlias(owner: UserID, target: UserID)
        case relationship(UserID, UserID)
        case userBlock(actor: UserID, target: UserID)
    }
    public let sequence: UInt64
    public let scope: Scope
    public let revision: UInt64
    public init(sequence: UInt64, userID: UserID, revision: UInt64) throws {
        try self.init(sequence: sequence, scope: .publicProfile(userID), revision: revision)
    }
    public init(sequence: UInt64, scope: Scope, revision: UInt64) throws {
        let users: [UserID]
        switch scope {
        case .publicProfile(let user): users = [user]
        case .contactAlias(let a, let b), .relationship(let a, let b), .userBlock(let a, let b): users = [a, b]
        }
        guard sequence > 0, sequence <= UInt64(Int64.max), users.allSatisfy({ $0.uuidValue != nil }),
              Set(users).count == users.count,
              revision > 0, revision <= UInt64(Int64.max) else { throw ResourceValidationError.invalidPresentationLease }
        self.sequence = sequence; self.scope = scope; self.revision = revision
    }
}

public enum ProfileInterestKind: UInt8, Sendable, Hashable {
    case author = 1, viewer = 2
}

/// One subscription per gateway and role, independent of device and view.
public struct ProfileInterestKey: Sendable, Hashable {
    public let kind: ProfileInterestKind
    public let userID: UserID

    public init(kind: ProfileInterestKind, userID: UserID) {
        self.kind = kind
        self.userID = userID
    }

    public func partitionID(partitionCount: Int = 256) -> Int {
        realtimePartitionID(kind: kind == .author ? "profileAuthor" : "profileViewer",
                            id: userID.rawValue, partitionCount: partitionCount)
    }
}

/// A single direction of a committed change. The publication sequence may
/// have gaps after filtering, and both directions may have the same sequence.
public struct AuthorProfileInvalidation: Sendable, Equatable {
    public enum Field: UInt8, Sendable {
        case profile = 1, alias, relationship, outgoingBlock, incomingBlock
    }
    public let key: ProfileInterestKey
    public let target: UserID
    public let field: Field
    public let sequence: UInt64
    public let revision: UInt64

    public init(key: ProfileInterestKey, target: UserID, field: Field,
                sequence: UInt64, revision: UInt64) throws {
        let isPublic = field == .profile
        guard key.userID.uuidValue != nil, target.uuidValue != nil,
              isPublic == (key.kind == .author), isPublic == (key.userID == target),
              sequence > 0, sequence <= UInt64(Int64.max),
              revision > 0, revision <= UInt64(Int64.max) else {
            throw ResourceValidationError.invalidPresentationLease
        }
        self.key = key
        self.target = target
        self.field = field
        self.sequence = sequence
        self.revision = revision
    }

    /// The source change already validated both user IDs and version bounds.
    fileprivate init(_ change: AuthorProfileChange, viewer: UserID? = nil,
                     target: UserID, field: Field) {
        key = .init(kind: viewer == nil ? .author : .viewer, userID: viewer ?? target)
        self.target = target
        self.field = field
        sequence = change.sequence
        revision = change.revision
    }
}

extension AuthorProfileChange {
    public var invalidations: [AuthorProfileInvalidation] {
        switch scope {
        case .publicProfile(let author):
            [.init(self, target: author, field: .profile)]
        case .contactAlias(let owner, let target):
            [.init(self, viewer: owner, target: target, field: .alias)]
        case .relationship(let first, let second):
            [.init(self, viewer: first, target: second, field: .relationship),
             .init(self, viewer: second, target: first, field: .relationship)]
        case .userBlock(let actor, let target):
            [.init(self, viewer: actor, target: target, field: .outgoingBlock),
             .init(self, viewer: target, target: actor, field: .incomingBlock)]
        }
    }
}

/// A reset is a retention/startup boundary. Readers must refresh the complete
/// current visible set before relying on this cursor, including on reconnect.
public struct AuthorProfileChangeBatch: Sendable {
    /// Age at the SQL snapshot of the next event in publication order.
    /// Empty pages and new-term baselines have no outstanding event.
    package var firstPendingAge: Duration?
    public let head: UInt64
    public let resetRequired: Bool
    public let changes: [AuthorProfileChange]
    public init(head: UInt64, resetRequired: Bool, changes: [AuthorProfileChange]) throws {
        guard head <= UInt64(Int64.max), changes.count <= 128,
              !resetRequired || changes.isEmpty,
              changes.allSatisfy({ $0.sequence <= head }),
              zip(changes, changes.dropFirst()).allSatisfy({ $0.sequence + 1 == $1.sequence }) else {
            throw ResourceValidationError.invalidPresentationLease
        }
        self.head = head; self.resetRequired = resetRequired; self.changes = changes
    }
}
