import Foundation
import IMCore

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum AccountStickerClientError: Error, Equatable, Sendable {
    case endpointUnavailable
    case unavailableSource
    case limitExceeded
    case invalidResponse
}

public protocol AccountStickerClient: Sendable {
    func list() async throws -> AccountStickerPage
    func createFromMessage(
        id: UUID,
        roomID: RoomID,
        messageID: MessageID,
        mediaID: MediaID,
        shortcuts: [String]
    ) async throws -> AccountSticker
    func update(id: UUID, request: AccountStickerUpdateRequest) async throws -> AccountSticker
    func delete(id: UUID) async throws
    func downloadContent(id: UUID) async throws -> Data
}

public struct HTTPAccountStickerClient: AccountStickerClient {
    private let endpoint: URL
    private let credentials: any ClientMediaEdgeCredentialProvider
    private let transport: any ClientMediaEdgeHTTPTransport

    public init(
        baseURL: URL,
        credentials: any ClientMediaEdgeCredentialProvider,
        transport: any ClientMediaEdgeHTTPTransport
    ) throws {
        guard baseURL.scheme == "https", baseURL.host != nil, baseURL.user == nil,
              baseURL.password == nil, baseURL.fragment == nil, baseURL.query == nil else {
            throw HTTPFailure(kind: .invalidEndpoint, service: "accountAPI")
        }
        self.endpoint = baseURL.appending(path: "api/me/stickers")
        self.credentials = credentials
        self.transport = transport
    }

    public func list() async throws -> AccountStickerPage {
        let data = try await send("GET", url: endpoint)
        return try JSONDecoder().decode(AccountStickerPage.self, from: data)
    }

    public func createFromMessage(
        id: UUID,
        roomID: RoomID,
        messageID: MessageID,
        mediaID: MediaID,
        shortcuts: [String]
    ) async throws -> AccountSticker {
        let payload = AccountStickerCreateRequest(
            source: .message(roomID: roomID, messageID: messageID, mediaID: mediaID),
            shortcuts: shortcuts
        )
        let data = try await send(
            "PUT",
            url: endpoint.appending(path: id.uuidString),
            body: try JSONEncoder().encode(payload)
        )
        return try JSONDecoder().decode(AccountSticker.self, from: data)
    }

    public func update(id: UUID, request: AccountStickerUpdateRequest) async throws -> AccountSticker {
        let data = try await send(
            "PATCH",
            url: endpoint.appending(path: id.uuidString),
            body: try JSONEncoder().encode(request)
        )
        return try JSONDecoder().decode(AccountSticker.self, from: data)
    }

    public func delete(id: UUID) async throws {
        _ = try await send("DELETE", url: endpoint.appending(path: id.uuidString))
    }

    public func downloadContent(id: UUID) async throws -> Data {
        let auth = try await credentials.mediaEdgeCredentials()
        guard !auth.accessToken.isEmpty else { throw ClientMediaTransferError.authorizationUnavailable }
        var request = URLRequest(
            url: endpoint.appending(path: id.uuidString).appending(path: "content"),
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 30
        )
        request.httpMethod = "GET"
        request.setValue("Bearer " + auth.accessToken, forHTTPHeaderField: "Authorization")
        request.setValue(auth.deviceID.rawValue, forHTTPHeaderField: "X-IM-Device-ID")
        HTTPRequestDeadline.attach(auth.requestDeadline, to: &request)
        let (data, response) = try await transport.data(for: request)
        try Task.checkCancellation()
        if [404, 405, 501].contains(response.statusCode) {
            throw AccountStickerClientError.endpointUnavailable
        }
        guard response.statusCode == 200 else {
            throw HTTPFailure.status(response, service: "accountAPI")
        }
        guard !data.isEmpty, Int64(data.count) <= AccountStickerLimits.maxStickerBytes else {
            throw AccountStickerClientError.invalidResponse
        }
        return data
    }

    private func send(_ method: String, url: URL, body: Data? = nil) async throws -> Data {
        let auth = try await credentials.mediaEdgeCredentials()
        guard !auth.accessToken.isEmpty,
              !auth.accessToken.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else {
            throw ClientMediaTransferError.authorizationUnavailable
        }
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 15
        )
        request.httpMethod = method
        request.httpBody = body
        request.setValue("Bearer " + auth.accessToken, forHTTPHeaderField: "Authorization")
        request.setValue(auth.deviceID.rawValue, forHTTPHeaderField: "X-IM-Device-ID")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        HTTPRequestDeadline.attach(auth.requestDeadline, to: &request)
        let (data, response) = try await transport.data(for: request)
        try Task.checkCancellation()
        if [405, 501].contains(response.statusCode) {
            throw AccountStickerClientError.endpointUnavailable
        }
        if response.statusCode == 404 {
            if method == "GET" && url == endpoint {
                throw AccountStickerClientError.endpointUnavailable
            }
            throw AccountStickerClientError.unavailableSource
        }
        if response.statusCode == 422 {
            throw AccountStickerClientError.limitExceeded
        }
        if method == "PUT", [400, 403, 413].contains(response.statusCode) {
            throw AccountStickerClientError.unavailableSource
        }
        guard response.statusCode == (method == "DELETE" ? 204 : 200) else {
            throw HTTPFailure.status(response, service: "accountAPI")
        }
        guard data.count <= 16 * 1_024 * 1_024, method == "DELETE" || HTTPContract.isJSON(response) else {
            throw AccountStickerClientError.invalidResponse
        }
        return data
    }
}
