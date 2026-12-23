import Foundation
import IMClientKit
import IMCore
import SwiftUI

/// All file views use the same authenticated account services as the chat.
struct AccountResourceLibrary: Sendable {
    let center: ResourceCenter
    let downloader: any ConversationMediaDownloading
    let reader: any RoomResourceDirectoryReading
    let changes: ProjectionChangeNotifier
}

private enum AccountResourceLibraryKey: EnvironmentKey {
    static let defaultValue: AccountResourceLibrary? = nil
}

extension EnvironmentValues {
    var accountResourceLibrary: AccountResourceLibrary? {
        get { self[AccountResourceLibraryKey.self] }
        set { self[AccountResourceLibraryKey.self] = newValue }
    }
}

extension ResourceCategory {
    var displayTitle: String {
        switch self {
        case .all: "全部"
        case .image: "图片"
        case .video: "视频"
        case .audio: "音频"
        case .file: "文件"
        }
    }
}

enum ResourceDisplay {
    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
    static func symbol(_ kind: MediaPresentation.Kind) -> String {
        switch kind {
        case .image, .animatedImage: "photo"
        case .video: "film"
        case .audio: "waveform"
        case .file: "doc"
        }
    }
}

struct AccountResourceHome: View {
    let library: AccountResourceLibrary

    var body: some View {
        PlatformGroupedList {
            Section {
                NavigationLink(value: AccountResourceRoute.directory(room: nil)) {
                    PlatformNavigationRowLabel { Label("浏览文件", systemImage: "folder") }
                }
                .buttonStyle(PlatformListRowButtonStyle())
                .accessibilityIdentifier("im.resources.directory")
                NavigationLink(value: AccountResourceRoute.transfers) {
                    PlatformNavigationRowLabel { Label("传输任务", systemImage: "arrow.up.arrow.down.circle") }
                }
                .buttonStyle(PlatformListRowButtonStyle())
                .accessibilityIdentifier("im.resources.transfers")
            }
            Section {
                NavigationLink(value: AccountResourceRoute.storage) {
                    PlatformNavigationRowLabel { Label("管理存储空间", systemImage: "internaldrive") }
                }
                .buttonStyle(PlatformListRowButtonStyle())
                .accessibilityIdentifier("im.resources.storage")
                NavigationLink(value: AccountResourceRoute.network) {
                    PlatformNavigationRowLabel { Label("下载与网络", systemImage: "network") }
                }
                .buttonStyle(PlatformListRowButtonStyle())
                .accessibilityIdentifier("im.resources.network")
            }
        }
        .groupedPageSurface()
        .navigationTitle("文件与存储")
        .platformInlineNavigationTitle()
    }
}

struct ResourceNetworkSettings: View {
    let center: ResourceCenter
    @State private var preferences = ResourceDownloadNetworkPreferences()
    @State private var enabled: Set<ResourceCategory> = []
    @State private var limit: Int64 = 10
    @State private var saved: ResourceDownloadNetworkPreferences?
    @State private var failure: String?
    @State private var saving = false

    var body: some View {
        PlatformGroupedForm {
            if saved != nil {
                Section {
                    Toggle("允许蜂窝网络下载", isOn: $preferences.allowsCellular)
                    Toggle("允许低数据模式下载", isOn: $preferences.allowsConstrained)
                } header: { Text("手动下载") } footer: {
                    Text("设置对新请求和重试生效，已经开始的系统任务会继续。")
                }
                Section {
                    ForEach(ResourceCategory.allCases.filter { $0 != .all }, id: \.self) { category in
                        Toggle(category.displayTitle, isOn: selection(category))
                    }
                    Picker("单个原件上限", selection: $limit) {
                        ForEach(Array(Set([1, 5, 10, 20, 50, limit])).sorted(), id: \.self) { value in
                            Text("\(value) MiB").tag(value)
                        }
                    }.disabled(enabled.isEmpty)
                } header: { Text("自动下载原件") } footer: {
                    Text("仅在非蜂窝且不受限的网络上自动下载。全部关闭时，仍可查看预览并手动下载。")
                }
            }
            if let failure {
                Section {
                    Text(failure).foregroundStyle(.secondary)
                    if saved == nil { Button("重新读取") { Task { await load() } } }
                }
            } else if saved == nil { ProgressView("正在读取网络设置") }
        }
        .groupedPageSurface()
        .disabled(saving)
        .navigationTitle("下载与网络")
        .platformInlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { Task { await save() } }
                    .disabled(saved == nil || saving || edited == saved)
                    .accessibilityIdentifier("im.resources.network.save")
            }
        }
        .task { if saved == nil { await load() } }
    }

    private func selection(_ category: ResourceCategory) -> Binding<Bool> {
        .init(get: { enabled.contains(category) }, set: { value in
            if value { enabled.insert(category) } else { enabled.remove(category) }
        })
    }

    private var edited: ResourceDownloadNetworkPreferences? {
        guard let policy = try? ResourceAutomaticDownloadPolicy(categories: enabled, maximumByteCount: limit * 1_024 * 1_024) else { return nil }
        return .init(allowsCellular: preferences.allowsCellular, allowsConstrained: preferences.allowsConstrained, automaticDownloads: policy)
    }

    private func load() async {
        do {
            let value = try await center.downloadNetworkPreferences()
            try Task.checkCancellation()
            preferences = value
            enabled = value.automaticDownloads.categories
            limit = max(1, value.automaticDownloads.maximumByteCount / 1_024 / 1_024)
            saved = value
            failure = nil
        } catch is CancellationError {} catch { failure = ResourceFailure.message(error) }
    }

    private func save() async {
        guard let value = edited, !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await center.setDownloadNetworkPreferences(value)
            failure = nil
            saved = value
        } catch is CancellationError {} catch { failure = ResourceFailure.message(error) }
    }
}
