import Charts
import Foundation
import IMClientKit
import SwiftUI

struct StorageCategorySegment: Identifiable, Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case otherCache
        case avatarCache
        case retained
        case original
        case temporary
        case index

        var id: String { rawValue }

        var title: String {
            switch self {
            case .otherCache: "普通缓存"
            case .avatarCache: "头像缓存"
            case .retained: "本机保留"
            case .original: "草稿与待发原件"
            case .temporary: "临时传输"
            case .index: "资源索引"
            }
        }

        var subtitle: String {
            switch self {
            case .otherCache: "聊天图片、视频与文件缓存，可安全清理"
            case .avatarCache: "联系人与群组头像缓存，可安全清理"
            case .retained: "手动保留在本机的文件，不会自动清理"
            case .original: "草稿与待发送原始文件，不会自动清理"
            case .temporary: "正在上传或下载中的临时占用"
            case .index: "目录与传输记录数据库，清理缓存时保留"
            }
        }

        var symbol: String {
            switch self {
            case .otherCache: "photo.on.rectangle.angled"
            case .avatarCache: "person.crop.circle"
            case .retained: "pin.fill"
            case .original: "doc.badge.clock"
            case .temporary: "arrow.up.arrow.down"
            case .index: "cylinder.split.1x2"
            }
        }

        var color: Color {
            switch self {
            case .otherCache: .blue
            case .avatarCache: .teal
            case .retained: .green
            case .original: .orange
            case .temporary: .purple
            case .index: .indigo
            }
        }

        var isCleanable: Bool {
            switch self {
            case .otherCache, .avatarCache: true
            case .retained, .original, .temporary, .index: false
            }
        }
    }

    let kind: Kind
    let bytes: Int64
    let fileCount: Int?
    let isUnknown: Bool

    var id: Kind { kind }

    func ratio(of total: Int64) -> Double {
        guard total > 0, bytes > 0 else { return 0 }
        return min(1, max(0, Double(bytes) / Double(total)))
    }
}

struct StorageBreakdown: Equatable {
    let totalBytes: Int64
    let includesIndex: Bool
    let totalFileCount: Int
    let segments: [StorageCategorySegment]
    let otherCacheBytes: Int64
    let avatarCacheBytes: Int64
    let cacheLimitBytes: Int64
    let cacheOverageBytes: Int64
    let hasUnknownIndex: Bool

    init(
        otherCacheBytes: Int64,
        otherCacheCount: Int = 0,
        avatarCacheBytes: Int64,
        avatarCacheCount: Int = 0,
        retainedBytes: Int64,
        retainedCount: Int = 0,
        originalBytes: Int64,
        originalCount: Int = 0,
        temporaryBytes: Int64,
        indexBytes: Int64?,
        totalFileCount: Int,
        cacheLimitBytes: Int64,
        cacheOverageBytes: Int64 = 0
    ) {
        let clampedOtherCache = max(0, otherCacheBytes)
        let clampedAvatarCache = max(0, avatarCacheBytes)
        let clampedRetained = max(0, retainedBytes)
        let clampedOriginal = max(0, originalBytes)
        let clampedTemporary = max(0, temporaryBytes)
        let clampedIndex = indexBytes.map { max(0, $0) }
        let fileSubtotal = clampedOtherCache + clampedAvatarCache + clampedRetained + clampedOriginal + clampedTemporary

        self.otherCacheBytes = clampedOtherCache
        self.avatarCacheBytes = clampedAvatarCache
        self.cacheLimitBytes = max(1, cacheLimitBytes)
        self.cacheOverageBytes = max(0, cacheOverageBytes)
        self.hasUnknownIndex = clampedIndex == nil
        self.includesIndex = clampedIndex != nil
        self.totalBytes = fileSubtotal + (clampedIndex ?? 0)
        self.totalFileCount = max(0, totalFileCount)
        self.segments = [
            .init(kind: .otherCache, bytes: clampedOtherCache, fileCount: otherCacheCount, isUnknown: false),
            .init(kind: .avatarCache, bytes: clampedAvatarCache, fileCount: avatarCacheCount, isUnknown: false),
            .init(kind: .retained, bytes: clampedRetained, fileCount: retainedCount, isUnknown: false),
            .init(kind: .original, bytes: clampedOriginal, fileCount: originalCount, isUnknown: false),
            .init(kind: .temporary, bytes: clampedTemporary, fileCount: nil, isUnknown: false),
            .init(kind: .index, bytes: clampedIndex ?? 0, fileCount: nil, isUnknown: clampedIndex == nil)
        ]
    }

    init(snapshot: ResourceStorageSnapshot) {
        let otherCacheCount = snapshot.files.reduce(into: 0) { count, file in
            if file.retention == .cache && !snapshot.avatarOnlyCacheFileIDs.contains(file.id) {
                count += 1
            }
        }
        let avatarCacheCount = snapshot.files.reduce(into: 0) { count, file in
            if file.retention == .cache && snapshot.avatarOnlyCacheFileIDs.contains(file.id) {
                count += 1
            }
        }
        let retainedCount = snapshot.files.reduce(into: 0) { count, file in
            if file.retention == .retained { count += 1 }
        }
        let originalCount = snapshot.files.reduce(into: 0) { count, file in
            if file.retention == .original { count += 1 }
        }

        self.init(
            otherCacheBytes: snapshot.otherCacheBytes,
            otherCacheCount: otherCacheCount,
            avatarCacheBytes: snapshot.avatarCacheBytes,
            avatarCacheCount: avatarCacheCount,
            retainedBytes: snapshot.bytes(for: .retained),
            retainedCount: retainedCount,
            originalBytes: snapshot.bytes(for: .original),
            originalCount: originalCount,
            temporaryBytes: snapshot.transferAllocatedBytes + snapshot.backgroundAllocatedBytes,
            indexBytes: snapshot.indexBytes,
            totalFileCount: snapshot.files.count,
            cacheLimitBytes: snapshot.quota.policy.maximumCacheBytes,
            cacheOverageBytes: snapshot.quota.cacheOverageBytes
        )
    }

    var chartSegments: [StorageCategorySegment] {
        segments.filter { !$0.isUnknown && $0.bytes > 0 }
    }

    var cacheBytes: Int64 {
        otherCacheBytes + avatarCacheBytes
    }

    var remainingCacheBytes: Int64 {
        max(0, cacheLimitBytes - cacheBytes)
    }

    var cacheUsageRatio: Double {
        guard cacheLimitBytes > 0 else { return 0 }
        return Double(cacheBytes) / Double(cacheLimitBytes)
    }

    func segment(for kind: StorageCategorySegment.Kind) -> StorageCategorySegment? {
        segments.first { $0.kind == kind }
    }

    func segment(atAngleValue value: Double) -> StorageCategorySegment? {
        guard value >= 0 else { return nil }
        var cumulative: Double = 0
        for segment in chartSegments {
            cumulative += Double(segment.bytes)
            if value <= cumulative {
                return segment
            }
        }
        return chartSegments.last
    }
}

private struct CacheQuotaSlice: Identifiable {
    let id: String
    let bytes: Int64
    let color: Color
}

enum CacheLimitPreset: Int64, CaseIterable, Identifiable {
    case mb256 = 256_000_000
    case mb500 = 500_000_000
    case gb1 = 1_000_000_000
    case gb2 = 2_000_000_000
    case gb5 = 5_000_000_000
    case gb10 = 10_000_000_000
    case gb20 = 20_000_000_000

    static let minimumCustomBytes: Int64 = 64_000_000
    static let maximumCustomBytes: Int64 = 50_000_000_000

    var id: Int64 { rawValue }

    var title: String {
        switch self {
        case .mb256: "256 MB"
        case .mb500: "500 MB"
        case .gb1: "1 GB"
        case .gb2: "2 GB"
        case .gb5: "5 GB"
        case .gb10: "10 GB"
        case .gb20: "20 GB"
        }
    }
}

private extension ResourceCleanupScope {
    var actionTitle: String {
        switch self {
        case .olderThan7Days: "清除 7 天前缓存"
        case .olderThan30Days: "清除 1 个月前缓存"
        case .olderThan1Year: "清除 1 年前缓存"
        case .all: "清除全部缓存"
        }
    }

    var alertTitle: String {
        switch self {
        case .olderThan7Days: "清理 7 天前缓存？"
        case .olderThan30Days: "清理 1 个月前缓存？"
        case .olderThan1Year: "清理 1 年前缓存？"
        case .all: "清理全部本机缓存？"
        }
    }

    var emptyMessage: String {
        switch self {
        case .olderThan7Days: "目前没有 7 天前的可清理缓存。"
        case .olderThan30Days: "目前没有 1 个月前的可清理缓存。"
        case .olderThan1Year: "目前没有 1 年前的可清理缓存。"
        case .all: "目前没有可清理的缓存文件。"
        }
    }

    var subtitle: String {
        switch self {
        case .olderThan7Days: "清理最近 7 天未访问的缓存文件"
        case .olderThan30Days: "清理超过 30 天未访问的缓存文件"
        case .olderThan1Year: "清理超过 1 年未访问的缓存文件"
        case .all: "清理全部可重下缓存与可回收临时文件"
        }
    }

    var symbol: String {
        switch self {
        case .olderThan7Days: "clock"
        case .olderThan30Days: "calendar"
        case .olderThan1Year: "calendar.badge.clock"
        case .all: "trash"
        }
    }

    var tint: Color {
        switch self {
        case .olderThan7Days: .blue
        case .olderThan30Days: .teal
        case .olderThan1Year: .orange
        case .all: .red
        }
    }

    var accessibilityID: String {
        switch self {
        case .olderThan7Days: "im.resources.storage.clean.7d"
        case .olderThan30Days: "im.resources.storage.clean.30d"
        case .olderThan1Year: "im.resources.storage.clean.1y"
        case .all: "im.resources.storage.preview"
        }
    }
}

struct ResourceStorageSettings: View {
    @Environment(\.colorScheme) private var colorScheme
    let center: ResourceCenter
    @State private var snapshot: ResourceStorageSnapshot?
    @State private var report: CleanupFeedback?
    @State private var failure: String?
    @State private var pendingCleanup: PendingCleanup?
    @State private var busy = false
    @State private var selectedKind: StorageCategorySegment.Kind?
    @State private var selectedAngle: Double?
    @State private var showingCustomLimitAlert = false
    @State private var customLimitMBText = ""
    @State private var customLimitError: String?

    private struct CleanupFeedback: Equatable {
        let message: String
        let isPositive: Bool
    }

    private struct PendingCleanup: Equatable {
        let scope: ResourceCleanupScope
        let plan: ResourceCleanupPlan
    }

    private var breakdown: StorageBreakdown? {
        snapshot.map(StorageBreakdown.init(snapshot:))
    }

    private var shouldShowFullCanvasState: Bool {
        snapshot == nil
    }

    var body: some View {
        Group {
            if shouldShowFullCanvasState {
                fullCanvasStateView
            } else if let breakdown {
                storageList(breakdown: breakdown)
            }
        }
        .groupedPageSurface()
        .navigationTitle("管理存储空间")
        .platformInlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .platformTopBarTrailing) {
                Button {
                    Task { await reload() }
                } label: {
                    if busy && snapshot != nil {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(busy)
                .accessibilityLabel("刷新存储统计")
                .accessibilityIdentifier("im.resources.storage.refresh")
            }
        }
        .task { await reload() }
        .alert(pendingCleanup?.scope.alertTitle ?? "清理本机缓存？", isPresented: hasPlan, presenting: pendingCleanup) { pending in
            Button("清理", role: .destructive) { Task { await clean(pending) } }
            Button("取消", role: .cancel) {}
        } message: { pending in
            let skippedText = pending.plan.skippedCount > 0 ? "，将跳过 \(pending.plan.skippedCount) 项" : ""
            Text("预计释放 \(ResourceDisplay.bytes(pending.plan.estimatedBytes))（\(pending.plan.fileIDs.count + pending.plan.transferStagingIDs.count) 项）\(skippedText)。清理后再次查看时可能需要重新下载。")
        }
        .alert("自定义缓存上限", isPresented: $showingCustomLimitAlert) {
            TextField("例如 2048（单位 MB）", text: $customLimitMBText)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
            Button("确定") {
                submitCustomCacheLimit()
            }
            Button("取消", role: .cancel) {
                customLimitError = nil
            }
        } message: {
            Text(customLimitError ?? "请输入缓存上限（单位 MB，范围 64 ~ 50000，例如 1000 表示 1 GB）。调低上限时会自动清理超出部分的最久未用缓存。")
        }
    }

    @ViewBuilder
    private var fullCanvasStateView: some View {
        if let failure {
            ContentUnavailableView {
                Label("无法读取存储信息", systemImage: "internaldrive")
            } description: {
                Text(failure)
            } actions: {
                Button("重新读取") {
                    Task { await reload() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(busy)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 12) {
                ProgressView()
                Text("正在统计本机存储…")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func storageList(breakdown: StorageBreakdown) -> some View {
        PlatformGroupedList {
            if let failure {
                Section {
                    statusBanner(
                        symbol: "exclamationmark.triangle.fill",
                        tint: .red,
                        message: failure,
                        actionTitle: "重试"
                    ) {
                        Task { await reload() }
                    }
                }
            }

            if let report {
                Section {
                    statusBanner(
                        symbol: report.isPositive ? "checkmark.circle.fill" : "info.circle.fill",
                        tint: report.isPositive ? .green : .blue,
                        message: report.message,
                        actionTitle: nil,
                        action: nil
                    )
                }
            }

            Section {
                overviewCard(breakdown: breakdown)
            } header: {
                Text("存储概览")
            }

            Section {
                cacheQuotaCard(breakdown: breakdown)
                cacheLimitConfigRow(currentLimitBytes: breakdown.cacheLimitBytes)
            } header: {
                Text("缓存容量配置")
            } footer: {
                Text("缓存超出上限时将自动按最近最少使用顺序淘汰；草稿、待发原件和本机保留文件不受此上限影响。")
            }

            Section {
                ForEach(ResourceCleanupScope.allCases) { scope in
                    cleanupScopeRow(scope: scope, snapshot: snapshot)
                }
            } header: {
                Text("清除缓存资源")
            } footer: {
                Text("按最后访问时间筛选清理可重新下载的缓存。草稿、待发原件、本机保留和正在使用的文件会自动跳过。")
            }

            Section {
                ForEach(breakdown.segments) { segment in
                    breakdownRow(segment: segment, totalBytes: breakdown.totalBytes)
                }
            } header: {
                Text("本机资源明细")
            } footer: {
                Text(breakdown.hasUnknownIndex
                    ? "无法单独统计资源索引，文件小计仅统计本机文件和临时传输。"
                    : "资源索引包含文件目录和传输记录，每 30 秒最多统计一次。清理缓存会保留索引。")
            }
        }
        #if os(iOS)
        .refreshable {
            await reload()
        }
        #endif
    }

    // MARK: - Overview Chart Card

    private func overviewCard(breakdown: StorageBreakdown) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(breakdown.includesIndex ? "共计占用" : "文件小计")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(ResourceDisplay.bytes(breakdown.totalBytes))
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc")
                        .font(.caption2)
                    Text("\(breakdown.totalFileCount) 个文件")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                    in: Capsule()
                )
            }

            #if os(macOS)
            HStack(alignment: .center, spacing: 24) {
                donutChart(breakdown: breakdown)
                    .frame(width: 176, height: 176)
                compactLegend(breakdown: breakdown)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            #else
            VStack(spacing: 16) {
                donutChart(breakdown: breakdown)
                    .frame(height: 190)
                compactLegend(breakdown: breakdown)
            }
            .padding(.vertical, 4)
            #endif

            stackedDistributionBar(breakdown: breakdown)
        }
        .padding(.vertical, 6)
        .onChange(of: selectedAngle) { _, newValue in
            guard let newValue, let matched = breakdown.segment(atAngleValue: newValue) else { return }
            withAnimation(.snappy(duration: 0.2)) {
                selectedKind = matched.kind
            }
        }
    }

    private func donutChart(breakdown: StorageBreakdown) -> some View {
        let segments = breakdown.chartSegments
        return Group {
            if segments.isEmpty {
                Chart {
                    SectorMark(
                        angle: .value("空", 1.0),
                        innerRadius: .ratio(0.65),
                        outerRadius: .ratio(0.94)
                    )
                    .foregroundStyle(Color.secondary.opacity(colorScheme == .dark ? 0.24 : 0.15))
                }
                .chartLegend(.hidden)
                .chartBackground { _ in
                    VStack(spacing: 2) {
                        Text("0 字节")
                            .font(.subheadline.weight(.bold))
                        Text("暂无本地文件")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Chart(segments) { segment in
                    let isSelected = selectedKind == segment.kind
                    SectorMark(
                        angle: .value("占用", Double(segment.bytes)),
                        innerRadius: .ratio(0.64),
                        outerRadius: isSelected ? .ratio(1.0) : .ratio(0.91),
                        angularInset: 2
                    )
                    .cornerRadius(5)
                    .foregroundStyle(segment.kind.color)
                    .opacity(selectedKind == nil || isSelected ? 1.0 : 0.32)
                }
                .chartLegend(.hidden)
                .chartAngleSelection(value: $selectedAngle)
                .chartBackground { proxy in
                    GeometryReader { geometry in
                        if let plotFrame = proxy.plotFrame {
                            let frame = geometry[plotFrame]
                            donutCenterLabel(breakdown: breakdown)
                                .frame(width: frame.width * 0.58, height: frame.height * 0.58)
                                .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }
                .animation(.snappy(duration: 0.22), value: selectedKind)
            }
        }
    }

    private func donutCenterLabel(breakdown: StorageBreakdown) -> some View {
        let activeSegment = selectedKind.flatMap { breakdown.segment(for: $0) }
        return VStack(spacing: 3) {
            if let activeSegment, !activeSegment.isUnknown {
                HStack(spacing: 4) {
                    Circle()
                        .fill(activeSegment.kind.color)
                        .frame(width: 6, height: 6)
                    Text(activeSegment.kind.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(ResourceDisplay.bytes(activeSegment.bytes))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(percentString(activeSegment.ratio(of: breakdown.totalBytes)))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(activeSegment.kind.color)
                    .monospacedDigit()
            } else {
                Text("可清理缓存")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(ResourceDisplay.bytes(breakdown.cacheBytes))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if breakdown.totalBytes > 0 {
                    Text("占比 \(percentString(Double(breakdown.cacheBytes) / Double(breakdown.totalBytes)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .multilineTextAlignment(.center)
        .contentShape(Circle())
        .onTapGesture {
            if selectedKind != nil {
                withAnimation(.snappy(duration: 0.2)) {
                    selectedKind = nil
                }
            }
        }
    }

    private func compactLegend(breakdown: StorageBreakdown) -> some View {
        let visibleSegments = breakdown.segments.filter { !$0.isUnknown }
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(visibleSegments) { segment in
                let isSelected = selectedKind == segment.kind
                Button {
                    guard segment.bytes > 0 else { return }
                    withAnimation(.snappy(duration: 0.2)) {
                        selectedKind = isSelected ? nil : segment.kind
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(segment.kind.color)
                            .frame(width: 8, height: 8)
                        Text(segment.kind.title)
                            .font(.caption.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(ResourceDisplay.bytes(segment.bytes))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? segment.kind.color : .secondary)
                        Text(percentString(segment.ratio(of: breakdown.totalBytes)))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                            .frame(width: 40, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        isSelected
                            ? segment.kind.color.opacity(colorScheme == .dark ? 0.18 : 0.10)
                            : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stackedDistributionBar(breakdown: StorageBreakdown) -> some View {
        let segments = breakdown.chartSegments
        return VStack(alignment: .leading, spacing: 6) {
            if segments.isEmpty {
                Capsule()
                    .fill(Color.secondary.opacity(colorScheme == .dark ? 0.22 : 0.14))
                    .frame(height: 10)
            } else {
                Chart(segments) { segment in
                    BarMark(
                        x: .value("占用", Double(segment.bytes)),
                        stacking: .standard
                    )
                    .foregroundStyle(segment.kind.color)
                    .opacity(selectedKind == nil || selectedKind == segment.kind ? 1.0 : 0.32)
                }
                .chartXScale(domain: 0...max(1, Double(breakdown.totalBytes)))
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(height: 10)
                .clipShape(Capsule())
                .animation(.snappy(duration: 0.22), value: selectedKind)
            }
            if let selectedKind {
                HStack(spacing: 6) {
                    Text("已选中：\(selectedKind.title)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("显示全部") {
                        withAnimation(.snappy(duration: 0.2)) {
                            self.selectedKind = nil
                        }
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.blue)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Cache Quota Card

    private func cacheQuotaCard(breakdown: StorageBreakdown) -> some View {
        let usageRatio = breakdown.cacheUsageRatio
        let isOverLimit = breakdown.cacheOverageBytes > 0 || breakdown.cacheBytes > breakdown.cacheLimitBytes
        let badgeTint: Color = isOverLimit ? .red : (usageRatio >= 0.8 ? .orange : .blue)
        let domainMax = max(1, Double(max(breakdown.cacheLimitBytes, breakdown.cacheBytes)))
        let slices: [CacheQuotaSlice] = [
            .init(id: "otherCache", bytes: breakdown.otherCacheBytes, color: .blue),
            .init(id: "avatarCache", bytes: breakdown.avatarCacheBytes, color: .teal),
            .init(
                id: "remaining",
                bytes: breakdown.remainingCacheBytes,
                color: Color.secondary.opacity(colorScheme == .dark ? 0.24 : 0.14)
            )
        ].filter { $0.bytes > 0 }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("缓存上限")
                        .font(.subheadline.weight(.medium))
                    Text("\(ResourceDisplay.bytes(breakdown.cacheBytes)) / \(ResourceDisplay.bytes(breakdown.cacheLimitBytes))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Text(isOverLimit ? "超出上限" : percentString(min(1, usageRatio)))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(badgeTint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        badgeTint.opacity(colorScheme == .dark ? 0.20 : 0.12),
                        in: Capsule()
                    )
            }

            Chart(slices) { slice in
                BarMark(
                    x: .value("配额", Double(slice.bytes)),
                    stacking: .standard
                )
                .foregroundStyle(slice.color)
            }
            .chartXScale(domain: 0...domainMax)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(height: 10)
            .clipShape(Capsule())

            HStack(spacing: 12) {
                quotaLegendItem(color: .blue, title: "普通缓存", bytes: breakdown.otherCacheBytes)
                quotaLegendItem(color: .teal, title: "头像缓存", bytes: breakdown.avatarCacheBytes)
                Spacer(minLength: 4)
                if isOverLimit {
                    Text("超出 \(ResourceDisplay.bytes(max(breakdown.cacheOverageBytes, breakdown.cacheBytes - breakdown.cacheLimitBytes)))")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.red)
                        .monospacedDigit()
                } else {
                    Text("剩余 \(ResourceDisplay.bytes(breakdown.remainingCacheBytes))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func quotaLegendItem(color: Color, title: String, bytes: Int64) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(title) \(ResourceDisplay.bytes(bytes))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private func cacheLimitConfigRow(currentLimitBytes: Int64) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.blue)
                .frame(width: 30, height: 30)
                .background(
                    Color.blue.opacity(colorScheme == .dark ? 0.20 : 0.11),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("调整缓存上限")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text("当前上限 \(ResourceDisplay.bytes(currentLimitBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer(minLength: 8)

            Menu {
                ForEach(CacheLimitPreset.allCases) { preset in
                    Button {
                        Task { await updateCacheLimit(to: preset.rawValue) }
                    } label: {
                        if currentLimitBytes == preset.rawValue {
                            Label(preset.title, systemImage: "checkmark")
                        } else {
                            Text(preset.title)
                        }
                    }
                }
                Divider()
                Button {
                    let currentMB = max(64, Int((Double(currentLimitBytes) / 1_000_000).rounded()))
                    customLimitMBText = "\(currentMB)"
                    customLimitError = nil
                    showingCustomLimitAlert = true
                } label: {
                    Label("自定义大小…", systemImage: "pencil")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(ResourceDisplay.bytes(currentLimitBytes))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.blue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Color.blue.opacity(colorScheme == .dark ? 0.18 : 0.10),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel("调整缓存上限")
            .accessibilityIdentifier("im.resources.storage.cacheLimit")
        }
        .padding(.vertical, 2)
    }

    private func cleanupScopeRow(scope: ResourceCleanupScope, snapshot: ResourceStorageSnapshot?) -> some View {
        let estimate = estimatedCleanable(for: scope, in: snapshot)
        return Button {
            Task { await preview(scope: scope) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: scope.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(scope.tint)
                    .frame(width: 30, height: 30)
                    .background(
                        scope.tint.opacity(colorScheme == .dark ? 0.20 : 0.11),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(scope.actionTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(scope == .all ? .red : .primary)
                    Text(scope.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 1) {
                    Text(ResourceDisplay.bytes(estimate.bytes))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(estimate.bytes > 0 ? (scope == .all ? .red : .primary) : .secondary)
                    if estimate.count > 0 {
                        Text("\(estimate.count) 项")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(PlatformListRowButtonStyle())
        .disabled(busy)
        .accessibilityIdentifier(scope.accessibilityID)
    }

    private func estimatedCleanable(
        for scope: ResourceCleanupScope,
        in snapshot: ResourceStorageSnapshot?
    ) -> (bytes: Int64, count: Int) {
        guard let snapshot else { return (0, 0) }
        let cutoff = scope.cutoffDate()
        var totalBytes: Int64 = 0
        var totalCount = 0
        for file in snapshot.files {
            guard file.retention == .cache,
                  file.state == .published || file.state == .invalid || file.state == .missing
            else { continue }
            if let cutoff, file.lastAccessAt > cutoff { continue }
            totalBytes += max(0, file.allocatedBytes)
            totalCount += 1
        }
        if scope == .all {
            totalBytes += max(0, snapshot.transferAllocatedBytes)
        }
        return (totalBytes, totalCount)
    }

    // MARK: - Category Breakdown Row

    private func breakdownRow(segment: StorageCategorySegment, totalBytes: Int64) -> some View {
        let isSelected = selectedKind == segment.kind
        let rowContent = HStack(spacing: 12) {
            Image(systemName: segment.kind.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(segment.kind.color)
                .frame(width: 32, height: 32)
                .background(
                    segment.kind.color.opacity(colorScheme == .dark ? 0.20 : 0.11),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(segment.kind.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                    if let count = segment.fileCount, count > 0 {
                        Text("\(count) 项")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(
                                Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                                in: Capsule()
                            )
                    }
                }
                Text(segment.kind.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 2) {
                Text(segment.isUnknown ? "未知" : ResourceDisplay.bytes(segment.bytes))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? segment.kind.color : .primary)
                if !segment.isUnknown && totalBytes > 0 {
                    Text(percentString(segment.ratio(of: totalBytes)))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())

        return Group {
            if segment.kind == .index {
                rowContent
                    .accessibilityIdentifier("im.resources.storage.index")
            } else {
                rowContent
            }
        }
        .onTapGesture {
            guard !segment.isUnknown, segment.bytes > 0 else { return }
            withAnimation(.snappy(duration: 0.2)) {
                selectedKind = isSelected ? nil : segment.kind
            }
        }
    }

    // MARK: - Status Banner

    private func statusBanner(
        symbol: String,
        tint: Color,
        message: String,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.small)
                    .disabled(busy)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Helpers & Actions

    private var hasPlan: Binding<Bool> {
        .init(get: { pendingCleanup != nil }, set: { if !$0 { pendingCleanup = nil } })
    }

    private func percentString(_ ratio: Double) -> String {
        let clamped = max(0, ratio)
        let pct = clamped * 100
        if pct > 0 && pct < 0.1 {
            return "<0.1%"
        }
        if pct >= 10 || pct == 0 {
            return String(format: "%.0f%%", pct)
        }
        return String(format: "%.1f%%", pct)
    }

    private func reload() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let value = try await center.storageSnapshot(reconcile: true)
            try Task.checkCancellation()
            snapshot = value
            failure = nil
            if let selectedKind, StorageBreakdown(snapshot: value).segment(for: selectedKind)?.bytes == 0 {
                self.selectedKind = nil
            }
        } catch is CancellationError {} catch {
            failure = ResourceFailure.message(error)
        }
    }

    private func preview(scope: ResourceCleanupScope) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let value = try await center.planCleanup(scope: scope)
            try Task.checkCancellation()
            failure = nil
            if value.fileIDs.isEmpty && value.transferStagingIDs.isEmpty {
                report = .init(message: scope.emptyMessage, isPositive: false)
            } else {
                pendingCleanup = .init(scope: scope, plan: value)
            }
        } catch is CancellationError {} catch {
            failure = ResourceFailure.message(error)
        }
    }

    private func clean(_ pending: PendingCleanup) async {
        guard !busy else { return }
        busy = true
        do {
            let result = try await center.commitCleanup(pending.plan)
            try Task.checkCancellation()
            let suffix = result.failedCount > 0 ? "，失败 \(result.failedCount) 项" : ""
            report = .init(
                message: "已释放 \(ResourceDisplay.bytes(result.releasedBytes))（清理 \(result.deletedCount) 项，跳过 \(result.skippedCount) 项\(suffix)）。",
                isPositive: result.failedCount == 0
            )
            busy = false
            await reload()
        } catch is CancellationError {
            busy = false
        } catch {
            busy = false
            failure = ResourceFailure.message(error)
        }
    }

    private func submitCustomCacheLimit() {
        let trimmed = customLimitMBText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let mb = Int64(trimmed) else {
            customLimitError = "请输入有效的整数（单位 MB，范围 64 ~ 50000）。"
            showingCustomLimitAlert = true
            return
        }
        let bytes = mb.multipliedReportingOverflow(by: 1_000_000)
        guard !bytes.overflow,
              bytes.partialValue >= CacheLimitPreset.minimumCustomBytes,
              bytes.partialValue <= CacheLimitPreset.maximumCustomBytes
        else {
            customLimitError = "缓存上限需在 64 MB 到 50000 MB（50 GB）之间。"
            showingCustomLimitAlert = true
            return
        }
        customLimitError = nil
        Task { await updateCacheLimit(to: bytes.partialValue) }
    }

    private func updateCacheLimit(to newLimitBytes: Int64) async {
        guard !busy, let currentPolicy = snapshot?.quota.policy else { return }
        guard newLimitBytes != currentPolicy.maximumCacheBytes else { return }
        let beforeCacheBytes = snapshot.map(StorageBreakdown.init(snapshot:)).map(\.cacheBytes) ?? 0
        busy = true
        do {
            let updatedPolicy = try ResourceStoragePolicy(
                maximumCacheBytes: newLimitBytes,
                maximumOriginalBytes: currentPolicy.maximumOriginalBytes,
                maximumTemporaryBytes: currentPolicy.maximumTemporaryBytes,
                maximumManagedBytes: currentPolicy.maximumManagedBytes,
                minimumFreeBytes: currentPolicy.minimumFreeBytes,
                retainedWarningBytes: currentPolicy.retainedWarningBytes
            )
            _ = try await center.setStoragePolicy(updatedPolicy)
            try Task.checkCancellation()
            let refreshed = try await center.storageSnapshot(reconcile: true)
            try Task.checkCancellation()
            snapshot = refreshed
            failure = nil
            let afterCacheBytes = StorageBreakdown(snapshot: refreshed).cacheBytes
            let reclaimed = max(0, beforeCacheBytes - afterCacheBytes)
            if reclaimed > 0 {
                report = .init(
                    message: "缓存上限已调整为 \(ResourceDisplay.bytes(newLimitBytes))，已自动释放 \(ResourceDisplay.bytes(reclaimed)) 超额缓存。",
                    isPositive: true
                )
            } else {
                report = .init(
                    message: "缓存上限已调整为 \(ResourceDisplay.bytes(newLimitBytes))。",
                    isPositive: true
                )
            }
            busy = false
        } catch is CancellationError {
            busy = false
        } catch {
            busy = false
            failure = ResourceFailure.message(error)
        }
    }
}
