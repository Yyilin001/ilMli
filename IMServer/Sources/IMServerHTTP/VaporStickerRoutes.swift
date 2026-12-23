import Foundation
import HTTPTypes
import IMCore
import IMServerContracts
import Vapor

public struct VaporStickerRoutes: Sendable {
    private let authenticator: any GatewayAuthenticator
    private let store: any AccountStickerStore

    public init(authenticator: any GatewayAuthenticator, store: any AccountStickerStore) {
        self.authenticator = authenticator
        self.store = store
    }

    public func register(on routes: RoutesBuilder) {
        let stickers = routes.grouped("api", "me", "stickers")
        stickers.get { request async throws -> Response in
            let actor = try await request.authenticatedAccountIdentity(using: authenticator)
            return try await respond {
                try encodedOperationResponse(await store.list(account: actor.userID))
            }
        }
        stickers.on(.put, ":id", maxBodySize: "8kb") { request async throws -> Response in
            let actor = try await request.authenticatedAccountIdentity(using: authenticator)
            let input: AccountStickerCreateRequest = try await decodeOperationInput(request)
            let id = try identifier(request)
            return try await respond {
                switch input.source {
                case .message(let roomID, let messageID, let mediaID):
                    let sticker = try await store.createFromMessage(
                        account: actor.userID,
                        id: id,
                        roomID: roomID,
                        messageID: messageID,
                        mediaID: mediaID,
                        shortcuts: input.shortcuts
                    )
                    return try encodedOperationResponse(sticker)
                }
            }
        }
        stickers.on(.patch, ":id", maxBodySize: "4kb") { request async throws -> Response in
            let actor = try await request.authenticatedAccountIdentity(using: authenticator)
            let input: AccountStickerUpdateRequest = try await decodeOperationInput(request)
            let id = try identifier(request)
            return try await respond {
                try encodedOperationResponse(await store.update(account: actor.userID, id: id, request: input))
            }
        }
        stickers.delete(":id") { request async throws -> Response in
            let actor = try await request.authenticatedAccountIdentity(using: authenticator)
            let id = try identifier(request)
            return try await respond {
                try await store.remove(account: actor.userID, id: id)
                return .init(status: .noContent, headers: [.cacheControl: "no-store"])
            }
        }
        stickers.get(":id", "content") { request async throws -> Response in
            let actor = try await request.authenticatedAccountIdentity(using: authenticator)
            let id = try identifier(request)
            return try await respond {
                let (sticker, data) = try await store.readStickerBytes(account: actor.userID, stickerID: id)
                let etag = "\"\(sticker.checksum.value)\""
                if request.headers[.ifNoneMatch] == etag {
                    return Response(status: .notModified, headers: [
                        .eTag: etag,
                        .cacheControl: "private, max-age=86400"
                    ])
                }
                var headers: HTTPFields = [
                    .contentType: sticker.contentType,
                    .eTag: etag,
                    .cacheControl: "private, max-age=86400"
                ]
                if let nosniff = HTTPField.Name("X-Content-Type-Options") {
                    headers[nosniff] = "nosniff"
                }
                return Response(status: .ok, headers: headers, body: .init(data: data))
            }
        }
    }

    private func identifier(_ request: Request) throws -> UUID {
        guard let raw = request.parameters.get("id"), let id = UUID(uuidString: raw) else {
            throw Abort(.badRequest, headers: [.cacheControl: "no-store"])
        }
        return id
    }

    private func respond(_ operation: () async throws -> Response) async throws -> Response {
        do { return try await operation() }
        catch StickerStoreError.invalid { throw Abort(.badRequest, headers: [.cacheControl: "no-store"]) }
        catch StickerStoreError.unavailable { throw Abort(.notFound, headers: [.cacheControl: "no-store"]) }
        catch StickerStoreError.tooLarge { throw Abort(.contentTooLarge, headers: [.cacheControl: "no-store"]) }
        catch StickerStoreError.limitExceeded { throw Abort(.unprocessableContent, headers: [.cacheControl: "no-store"]) }
    }
}
