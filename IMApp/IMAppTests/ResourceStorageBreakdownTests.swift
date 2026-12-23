import Foundation
import Testing
@testable import IMApp

struct ResourceStorageBreakdownTests {
    @Test("storage breakdown computes category totals, counts, quota and angle mapping")
    func breakdownAndAngleMapping() {
        let breakdown = StorageBreakdown(
            otherCacheBytes: 300,
            otherCacheCount: 2,
            avatarCacheBytes: 100,
            avatarCacheCount: 1,
            retainedBytes: 400,
            retainedCount: 3,
            originalBytes: 200,
            originalCount: 1,
            temporaryBytes: 50,
            indexBytes: nil,
            totalFileCount: 7,
            cacheLimitBytes: 1_000,
            cacheOverageBytes: 0
        )

        #expect(breakdown.totalBytes == 1_050)
        #expect(breakdown.hasUnknownIndex)
        #expect(!breakdown.includesIndex)
        #expect(breakdown.totalFileCount == 7)
        #expect(breakdown.otherCacheBytes == 300)
        #expect(breakdown.avatarCacheBytes == 100)
        #expect(breakdown.cacheBytes == 400)
        #expect(breakdown.remainingCacheBytes == 600)
        let expectedKinds: [StorageCategorySegment.Kind] = [.otherCache, .avatarCache, .retained, .original, .temporary]
        #expect(breakdown.chartSegments.map(\.kind) == expectedKinds)

        #expect(breakdown.segment(atAngleValue: 150)?.kind == .otherCache)
        #expect(breakdown.segment(atAngleValue: 350)?.kind == .avatarCache)
        #expect(breakdown.segment(atAngleValue: 600)?.kind == .retained)
        #expect(breakdown.segment(atAngleValue: 900)?.kind == .original)
        #expect(breakdown.segment(atAngleValue: 1_025)?.kind == .temporary)
    }

    @Test("known index bytes are included in total and chart segments")
    func knownIndexIncluded() {
        let breakdown = StorageBreakdown(
            otherCacheBytes: 500,
            avatarCacheBytes: 100,
            retainedBytes: 0,
            originalBytes: 0,
            temporaryBytes: 0,
            indexBytes: 400,
            totalFileCount: 2,
            cacheLimitBytes: 500,
            cacheOverageBytes: 100
        )

        #expect(breakdown.includesIndex)
        #expect(!breakdown.hasUnknownIndex)
        #expect(breakdown.totalBytes == 1_000)
        #expect(breakdown.remainingCacheBytes == 0)
        #expect(breakdown.cacheOverageBytes == 100)
        let expectedKinds: [StorageCategorySegment.Kind] = [.otherCache, .avatarCache, .index]
        #expect(breakdown.chartSegments.map(\.kind) == expectedKinds)
        #expect(breakdown.segment(atAngleValue: 800)?.kind == .index)
    }

    @Test("empty snapshot yields empty chart segments without dividing by zero")
    func emptySnapshot() {
        let breakdown = StorageBreakdown(
            otherCacheBytes: 0,
            avatarCacheBytes: 0,
            retainedBytes: 0,
            originalBytes: 0,
            temporaryBytes: 0,
            indexBytes: 0,
            totalFileCount: 0,
            cacheLimitBytes: 1_024
        )

        #expect(breakdown.totalBytes == 0)
        #expect(breakdown.chartSegments.isEmpty)
        #expect(breakdown.cacheBytes == 0)
        #expect(breakdown.remainingCacheBytes == 1_024)
        #expect(breakdown.segment(atAngleValue: 10) == nil)
        for segment in breakdown.segments {
            #expect(segment.ratio(of: breakdown.totalBytes) == 0)
        }
    }
}
