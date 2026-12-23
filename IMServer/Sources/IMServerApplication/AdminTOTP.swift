import Crypto
import Foundation

/// RFC 6238, 6 位，30 秒窗口，允许相邻窗口的轻微时钟偏差。
/// 仅由管理进程验证。匹配的时间步需与新会话原子提交，禁止重复使用。
package enum AdminTOTP {
    package static func verify(_ otp: String?, secret: String?, at date: Date) -> Int64? {
        guard let otp, otp.utf8.count == 6, otp.utf8.allSatisfy({ (48...57).contains($0) }),
              let secret, let bytes = Data(base64Encoded: secret), bytes.count == 20,
              date.timeIntervalSince1970 >= 30, date.timeIntervalSince1970 < 1e12 else { return nil }
        let step = Int64(date.timeIntervalSince1970 / 30)
        let key = SymmetricKey(data: bytes)
        var found: Int64?
        for counter in (step - 1)...(step + 1) {
            var big = counter.bigEndian
            let mac = withUnsafeBytes(of: &big) { Array(HMAC<Insecure.SHA1>.authenticationCode(for: $0, using: key)) }
            let offset = Int(mac[19] & 0x0f)
            let code = mac[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) } & 0x7fff_ffff
            let expected = String(format: "%06d", code % 1_000_000)
            if zip(otp.utf8, expected.utf8).reduce(UInt8(0), { $0 | ($1.0 ^ $1.1) }) == 0 {
                found = counter
            }
        }
        return found
    }
}
