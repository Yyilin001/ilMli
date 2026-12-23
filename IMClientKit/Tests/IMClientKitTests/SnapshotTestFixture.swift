import Foundation
import IMCore
@testable import IMClientKit
@testable import IMClientRuntime
@testable import IMClientNetwork
@testable import IMClientApple

struct SnapshotFixture {
    let manifest: ClientSnapshotManifest
    let pages: [ClientSnapshotPage]
}

func makeSnapshotFixture(
    reset: ClientResetRequired,
    pages: [SnapshotProjectionPage],
    capabilityProfile: String = "base"
) throws -> SnapshotFixture {
    var rolling = SnapshotDigest.initial(
        baseSequence: reset.baseSequence,
        capabilityProfile: capabilityProfile
    )
    var totalBytes: UInt64 = 0
    var totalItems: UInt64 = 0
    var encoded: [(payload: Data, digest: String, page: SnapshotProjectionPage)] = []
    for (index, page) in pages.enumerated() {
        let payload = try SnapshotProjectionCodec.encode(page)
        let digest = SnapshotDigest.page(payload)
        rolling = SnapshotDigest.next(
            previous: rolling,
            pageIndex: UInt32(index),
            pageDigest: digest,
            firstKey: page.firstKey,
            lastKey: page.lastKey,
            itemCount: UInt32(page.items.count)
        )
        totalBytes += UInt64(payload.count)
        totalItems += UInt64(page.items.count)
        encoded.append((payload, digest, page))
    }
    let manifest = try ClientSnapshotManifest(
        reset: reset,
        rootDigest: rolling,
        pageCount: pages.count,
        totalItems: totalItems,
        totalBytes: totalBytes,
        nextSyncToken: .init("snapshot-v3-token"),
        receipt: .init("snapshot-v3-receipt"),
        capabilityProfile: capabilityProfile
    )
    return .init(
        manifest: manifest,
        pages: try encoded.enumerated().map { index, value in
            try .init(
                index: index,
                digest: value.digest,
                firstKey: value.page.firstKey,
                lastKey: value.page.lastKey,
                itemCount: value.page.items.count,
                payload: value.payload
            )
        }
    )
}
