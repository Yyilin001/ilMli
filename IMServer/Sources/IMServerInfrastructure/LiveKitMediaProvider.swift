import AsyncHTTPClient
import Crypto
import Foundation
import IMCore
import IMServerContracts
import NIOCore
import NIOHTTP1

/// LiveKit 控制面连接与签名配置。
public struct LiveKitMediaProviderConfiguration: Equatable, Sendable {
    /// 下发给客户端的信令地址（Debug 裸 IP：`ws://203.0.113.10:7880`；Release：`wss://rtc.example.com`）。
    public let publicSignalingURL: String
    /// IMServer 调用 LiveKit Twirp RoomService 的内网地址（如 `http://127.0.0.1:7880`）。
    public let internalAPIURL: String
    public let apiKey: String
    public let apiSecret: String
    public let iceServers: [CallIceServer]

    public init(
        publicSignalingURL: String,
        internalAPIURL: String,
        apiKey: String,
        apiSecret: String,
        iceServers: [CallIceServer] = []
    ) {
        self.publicSignalingURL = publicSignalingURL
        self.internalAPIURL = internalAPIURL.hasSuffix("/") ? String(internalAPIURL.dropLast()) : internalAPIURL
        self.apiKey = apiKey
        self.apiSecret = apiSecret
        self.iceServers = iceServers
    }
}

public enum LiveKitMediaProviderError: Error, Equatable, Sendable {
    case invalidConfiguration
    case invalidWebhookAuthorization
    case invalidWebhookSignature
    case expiredWebhookToken
    case webhookDigestMismatch
    case invalidWebhookPayload
    case upstreamFailed(Int)
}

/// 基于 LiveKit 开源 SFU 的 `CallMediaProvider` 实现。
///
/// - 使用 `Crypto.HMAC<SHA256>` 原生签发 180s 短期 LiveKit Access Token（零第三方 JWT 依赖）；
/// - 通过 `AsyncHTTPClient` 调用 LiveKit Twirp `RoomService`（`CreateRoom`/`DeleteRoom`/`RemoveParticipant`/`ListRooms`）；
/// - 校验 LiveKit Webhook 的 HS256 JWT 签名、`exp` 有效期以及 Body SHA-256 摘要。
public final class LiveKitMediaProvider: CallMediaProvider, Sendable {
    public let configuration: LiveKitMediaProviderConfiguration
    private let httpClient: HTTPClient
    private let requestTimeout: TimeAmount

    public init(
        configuration: LiveKitMediaProviderConfiguration,
        httpClient: HTTPClient = .shared,
        requestTimeout: TimeAmount = .seconds(5)
    ) {
        self.configuration = configuration
        self.httpClient = httpClient
        self.requestTimeout = requestTimeout
    }

    public func issueGrant(
        callID: CallID,
        roomName: String,
        userID: UserID,
        deviceID: DeviceID,
        ttlSeconds: Int64,
        now: Date
    ) throws -> CallMediaGrant {
        guard !configuration.apiKey.isEmpty, !configuration.apiSecret.isEmpty,
              !configuration.publicSignalingURL.isEmpty, ttlSeconds > 0
        else { throw LiveKitMediaProviderError.invalidConfiguration }

        let nowSec = Int64(now.timeIntervalSince1970.rounded(.down))
        let expSec = nowSec + ttlSeconds
        let identity = "\(userID.rawValue):\(deviceID.rawValue)"

        let payload = LiveKitAccessTokenPayload(
            iss: configuration.apiKey,
            sub: identity,
            jti: "\(callID.rawValue):\(deviceID.rawValue):\(nowSec)",
            nbf: max(0, nowSec - 5),
            exp: expSec,
            video: LiveKitVideoGrant(
                roomJoin: true,
                room: roomName,
                roomCreate: false,
                roomAdmin: nil,
                roomList: nil,
                canPublish: true,
                canSubscribe: true,
                canPublishData: true
            )
        )
        let jwt = try signHS256JWT(payload: payload, secret: configuration.apiSecret)
        return CallMediaGrant(
            signalingURL: configuration.publicSignalingURL,
            accessToken: jwt,
            expiresAtUnixMilliseconds: expSec * 1_000,
            iceServers: configuration.iceServers
        )
    }

    public func ensureRoomExists(roomName: String, emptyTimeoutSeconds: Int, departureTimeoutSeconds: Int) async throws {
        struct CreateRoomBody: Encodable {
            let name: String
            let empty_timeout: Int
            let departure_timeout: Int
            let max_participants: Int
        }
        _ = try await callTwirp(
            path: "/twirp/livekit.RoomService/CreateRoom",
            body: CreateRoomBody(
                name: roomName,
                empty_timeout: emptyTimeoutSeconds,
                departure_timeout: departureTimeoutSeconds,
                max_participants: 8
            ),
            grant: LiveKitVideoGrant(roomJoin: nil, room: roomName, roomCreate: true, roomAdmin: true, roomList: nil, canPublish: nil, canSubscribe: nil, canPublishData: nil)
        )
    }

    public func deleteRoom(roomName: String) async throws {
        struct DeleteRoomBody: Encodable { let room: String }
        _ = try await callTwirp(
            path: "/twirp/livekit.RoomService/DeleteRoom",
            body: DeleteRoomBody(room: roomName),
            grant: LiveKitVideoGrant(roomJoin: nil, room: roomName, roomCreate: true, roomAdmin: true, roomList: nil, canPublish: nil, canSubscribe: nil, canPublishData: nil),
            ignoreNotFound: true
        )
    }

    public func removeParticipant(roomName: String, identity: String) async throws {
        struct RemoveBody: Encodable { let room: String; let identity: String }
        _ = try await callTwirp(
            path: "/twirp/livekit.RoomService/RemoveParticipant",
            body: RemoveBody(room: roomName, identity: identity),
            grant: LiveKitVideoGrant(roomJoin: nil, room: roomName, roomCreate: nil, roomAdmin: true, roomList: nil, canPublish: nil, canSubscribe: nil, canPublishData: nil),
            ignoreNotFound: true
        )
    }

    public func roomExists(roomName: String) async throws -> Bool {
        struct ListRoomsBody: Encodable { let names: [String] }
        struct ListRoomsResponse: Decodable {
            struct Room: Decodable {
                let name: String
                let num_participants: Int?
            }
            let rooms: [Room]?
        }
        let data = try await callTwirp(
            path: "/twirp/livekit.RoomService/ListRooms",
            body: ListRoomsBody(names: [roomName]),
            grant: LiveKitVideoGrant(roomJoin: nil, room: nil, roomCreate: nil, roomAdmin: nil, roomList: true, canPublish: nil, canSubscribe: nil, canPublishData: nil)
        )
        let decoded = try JSONDecoder().decode(ListRoomsResponse.self, from: data)
        return decoded.rooms?.contains(where: { $0.name == roomName }) ?? false
    }

    public func activeParticipantCount(roomName: String) async throws -> Int {
        struct ListRoomsBody: Encodable { let names: [String] }
        struct ListRoomsResponse: Decodable {
            struct Room: Decodable {
                let name: String
                let num_participants: Int?
            }
            let rooms: [Room]?
        }
        let data = try await callTwirp(
            path: "/twirp/livekit.RoomService/ListRooms",
            body: ListRoomsBody(names: [roomName]),
            grant: LiveKitVideoGrant(roomJoin: nil, room: nil, roomCreate: nil, roomAdmin: nil, roomList: true, canPublish: nil, canSubscribe: nil, canPublishData: nil)
        )
        let decoded = try JSONDecoder().decode(ListRoomsResponse.self, from: data)
        return decoded.rooms?.first(where: { $0.name == roomName })?.num_participants ?? 0
    }

    public func verifyAndDecodeWebhook(authorizationHeader: String, body: Data, now: Date) throws -> LiveKitWebhookEvent {
        let trimmed = authorizationHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        let token: String
        if trimmed.lowercased().hasPrefix("bearer ") {
            token = String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            token = trimmed
        }
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3 else { throw LiveKitMediaProviderError.invalidWebhookAuthorization }

        let signingInput = "\(segments[0]).\(segments[1])"
        guard let signatureBytes = base64URLDecode(String(segments[2])),
              let headerBytes = base64URLDecode(String(segments[0])),
              let payloadBytes = base64URLDecode(String(segments[1]))
        else { throw LiveKitMediaProviderError.invalidWebhookAuthorization }

        let header = try? JSONDecoder().decode(JWTHeader.self, from: headerBytes)
        guard header?.alg == "HS256" else { throw LiveKitMediaProviderError.invalidWebhookSignature }

        let key = SymmetricKey(data: Data(configuration.apiSecret.utf8))
        let isValid = HMAC<SHA256>.isValidAuthenticationCode(
            signatureBytes,
            authenticating: Data(signingInput.utf8),
            using: key
        )
        guard isValid else { throw LiveKitMediaProviderError.invalidWebhookSignature }

        let claims: WebhookJWTClaims
        do {
            claims = try JSONDecoder().decode(WebhookJWTClaims.self, from: payloadBytes)
        } catch {
            throw LiveKitMediaProviderError.invalidWebhookAuthorization
        }

        guard claims.iss == configuration.apiKey else {
            throw LiveKitMediaProviderError.invalidWebhookSignature
        }
        let nowSec = Int64(now.timeIntervalSince1970.rounded(.down))
        if let exp = claims.exp, nowSec > exp + 30 {
            throw LiveKitMediaProviderError.expiredWebhookToken
        }
        if let nbf = claims.nbf, nowSec + 30 < nbf {
            throw LiveKitMediaProviderError.invalidWebhookSignature
        }

        let expectedSHA256 = Data(SHA256.hash(data: body)).base64EncodedString()
        guard let claimDigest = claims.sha256,
              constantTimeEqual(claimDigest, expectedSHA256)
        else { throw LiveKitMediaProviderError.webhookDigestMismatch }

        let decoded: WebhookBodyDTO
        do {
            decoded = try JSONDecoder().decode(WebhookBodyDTO.self, from: body)
        } catch {
            throw LiveKitMediaProviderError.invalidWebhookPayload
        }
        guard let roomName = decoded.room?.name, !roomName.isEmpty else {
            throw LiveKitMediaProviderError.invalidWebhookPayload
        }
        let kind = LiveKitWebhookEvent.EventKind(rawValue: decoded.event) ?? .other
        return LiveKitWebhookEvent(
            kind: kind,
            roomName: roomName,
            participantIdentity: decoded.participant?.identity,
            createdAtUnixSeconds: decoded.createdAt
        )
    }

    /// 供测试构造合法 Webhook Authorization 头的公开辅助方法。
    public func signWebhookToken(body: Data, now: Date = Date()) throws -> String {
        let nowSec = Int64(now.timeIntervalSince1970.rounded(.down))
        let sha256 = Data(SHA256.hash(data: body)).base64EncodedString()
        let claims = WebhookJWTClaims(
            iss: configuration.apiKey,
            nbf: nowSec - 5,
            exp: nowSec + 60,
            sha256: sha256
        )
        return try signHS256JWT(payload: claims, secret: configuration.apiSecret)
    }

    // MARK: - Private HTTP & JWT Helpers

    private func callTwirp<Body: Encodable>(
        path: String,
        body: Body,
        grant: LiveKitVideoGrant,
        ignoreNotFound: Bool = false
    ) async throws -> Data {
        let url = "\(configuration.internalAPIURL)\(path)"
        let nowSec = Int64(Date().timeIntervalSince1970.rounded(.down))
        let adminPayload = LiveKitAccessTokenPayload(
            iss: configuration.apiKey,
            sub: nil,
            jti: UUID().uuidString.lowercased(),
            nbf: max(0, nowSec - 5),
            exp: nowSec + 60,
            video: grant
        )
        let jwt = try signHS256JWT(payload: adminPayload, secret: configuration.apiSecret)
        let encodedBody = try JSONEncoder().encode(body)

        var request = HTTPClientRequest(url: url)
        request.method = .POST
        request.headers.add(name: "Content-Type", value: "application/json")
        request.headers.add(name: "Authorization", value: "Bearer \(jwt)")
        request.body = .bytes(ByteBuffer(data: encodedBody))

        let response = try await httpClient.execute(request, timeout: requestTimeout)
        let buffer = try await response.body.collect(upTo: 1_048_576)
        let responseData = Data(buffer.readableBytesView)
        let status = Int(response.status.code)
        if status == 404 && ignoreNotFound {
            return responseData
        }
        guard (200..<300).contains(status) else {
            throw LiveKitMediaProviderError.upstreamFailed(status)
        }
        return responseData
    }

    private func signHS256JWT<Payload: Encodable>(payload: Payload, secret: String) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let headerData = try encoder.encode(JWTHeader(alg: "HS256", typ: "JWT"))
        let payloadData = try encoder.encode(payload)
        let signingInput = "\(base64URLEncode(headerData)).\(base64URLEncode(payloadData))"
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(signingInput.utf8), using: key)
        return "\(signingInput).\(base64URLEncode(Data(mac)))"
    }

    private func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func base64URLDecode(_ input: String) -> Data? {
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }

    private func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for index in a.indices { diff |= a[index] ^ b[index] }
        return diff == 0
    }
}

private struct JWTHeader: Codable {
    let alg: String
    let typ: String?
}

private struct LiveKitVideoGrant: Encodable {
    let roomJoin: Bool?
    let room: String?
    let roomCreate: Bool?
    let roomAdmin: Bool?
    let roomList: Bool?
    let canPublish: Bool?
    let canSubscribe: Bool?
    let canPublishData: Bool?
}

private struct LiveKitAccessTokenPayload: Encodable {
    let iss: String
    let sub: String?
    let jti: String
    let nbf: Int64
    let exp: Int64
    let video: LiveKitVideoGrant
}

private struct WebhookJWTClaims: Codable {
    let iss: String?
    let nbf: Int64?
    let exp: Int64?
    let sha256: String?
}

private struct WebhookBodyDTO: Decodable {
    struct Room: Decodable { let name: String }
    struct Participant: Decodable { let identity: String }
    let event: String
    let room: Room?
    let participant: Participant?
    let createdAt: Int64?

    private enum CodingKeys: CodingKey { case event, room, participant, createdAt }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        event = try values.decode(String.self, forKey: .event)
        room = try values.decodeIfPresent(Room.self, forKey: .room)
        participant = try values.decodeIfPresent(Participant.self, forKey: .participant)
        // LiveKit uses protobuf JSON, which encodes int64 fields as decimal strings.
        if let seconds = try? values.decode(String.self, forKey: .createdAt) {
            guard let timestamp = Int64(seconds) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .createdAt, in: values, debugDescription: "Invalid LiveKit timestamp"
                )
            }
            createdAt = timestamp
        } else {
            createdAt = try values.decodeIfPresent(Int64.self, forKey: .createdAt)
        }
    }
}
