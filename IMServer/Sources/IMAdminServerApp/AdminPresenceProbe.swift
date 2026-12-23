import AsyncHTTPClient
import Foundation
import IMServerContracts

/// 与网关共享回环网络及独立密钥时显式启用。多网关未汇总时应保持关闭，避免局部观测冒充全局状态。
enum AdminPresenceProbe {
    static func make(http: HTTPClient) -> AdminPresenceReader? {
        let env = ProcessInfo.processInfo.environment
        guard let secret = env["IM_ADMIN_PRESENCE_SECRET_BASE64"], Data(base64Encoded: secret)?.count == 32,
              let rawPort = env["IM_ADMIN_PRESENCE_PORT"], let port = UInt16(rawPort), port > 0 else { return nil }
        return { deviceIDs in
            guard deviceIDs.count <= AdminPresenceRequest.maximumDevices else { throw AdminError.invalidInput }
            var request = HTTPClientRequest(url: "http://127.0.0.1:\(port)/internal/admin/presence")
            request.method = .POST
            request.headers.add(name: "Authorization", value: "Bearer \(secret)")
            request.headers.add(name: "Content-Type", value: "application/json")
            request.body = .bytes(try ServerJSON.encode(AdminPresenceRequest(deviceIDs: deviceIDs)))
            let response = try await http.execute(request, timeout: .seconds(1))
            guard response.status == .ok else { throw AdminError.unavailable }
            let body = try await response.body.collect(upTo: 4096)
            let snapshot = try ServerJSON.decode(AdminPresenceSnapshot.self, from: Data(body.readableBytesView))
            guard snapshot.userCount >= 0, snapshot.onlineDeviceIDs.isSubset(of: Set(deviceIDs)) else {
                throw AdminError.unavailable
            }
            return snapshot
        }
    }
}
