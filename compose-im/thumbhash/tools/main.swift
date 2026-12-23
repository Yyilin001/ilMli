// SwiftThumbHash 782540b074df4d97931543ec6c7e90a48e323876, Tests/ThumbHashTests (see ../LICENSE).
// From thumbhash/: swiftc "$SWIFT_THUMBHASH"/Sources/ThumbHash/Core/*.swift tools/main.swift -o /tmp/thumb-vectors && /tmp/thumb-vectors > src/test/resources/vectors.txt
import Foundation
func emit(_ w: Int, _ h: Int, _ input: Data) throws {
    let hash = try ThumbHash(width: w, height: h, rgba: input)
    let image = hash.decodeRGBA()
    print(w, h, input.base64EncodedString(), hash.base64EncodedString, image.width, image.height, image.rgba.base64EncodedString())
}
private func makeRGBA(
    width: Int,
    height: Int,
    pixel: (Int, Int, Int, Int) -> (UInt8, UInt8, UInt8, UInt8)
) -> Data {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let (r, g, b, a) = pixel(x, y, width, height)
            let idx = (y * width + x) * 4
            bytes[idx] = r
            bytes[idx + 1] = g
            bytes[idx + 2] = b
            bytes[idx + 3] = a
        }
    }
    return Data(bytes)
}
    let landscapeRGBA = makeRGBA(width: 24, height: 16) { x, y, w, h in
        let u = Double(x) / Double(w)
        let v = Double(y) / Double(h)
        let r = UInt8(min(255, max(0, Int(floor(40 + 180 * sin(u * 2.1 + 0.3) * cos(v * 1.4) + 50 * u * v)))))
        let g = UInt8(min(255, max(0, Int(floor(60 + 140 * cos(u * 1.7 - v * 2.3) + 40 * v)))))
        let b = UInt8(min(255, max(0, Int(floor(90 + 130 * sin(v * 2.7 + 0.8) - 30 * u)))))
        return (r, g, b, 255)
    }
    let alphaPortraitRGBA = makeRGBA(width: 20, height: 24) { x, y, w, h in
        let u = Double(x) / Double(w)
        let v = Double(y) / Double(h)
        let d = (u - 0.42) * (u - 0.42) + (v - 0.56) * (v - 0.56)
        let a: UInt8 = d < 0.16 ? 255 : (d < 0.24 ? UInt8(floor((0.24 - d) / 0.08 * 255)) : 0)
        let r = UInt8(min(255, max(0, Int(floor(120 + 110 * sin(u * 3.1 + v * 1.3))))))
        let g = UInt8(min(255, max(0, Int(floor(80 + 120 * cos(v * 2.5 - u * 1.1))))))
        let b = UInt8(min(255, max(0, Int(floor(140 + 95 * sin((u + v) * 2.2))))))
        return (r, g, b, a)
    }
try emit(24, 16, landscapeRGBA)
try emit(20, 24, alphaPortraitRGBA)
try emit(1, 1, Data([0, 0, 0, 0]))
try emit(8, 8, Data(repeating: 255, count: 256))
try emit(1, 100, Data((0..<400).map { UInt8(truncatingIfNeeded: $0) }))
