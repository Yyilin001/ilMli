import Foundation
import IMClientKit
import IMCore
import SwiftUI

/// Dedicated sticker browser tray embedded below `MessageComposerBar` on iOS or shown
/// inside a `.popover` anchored to the composer on macOS.
struct StickerPickerTray: View {
    @Bindable var store: StickerStore
    let onSend: (LocalAccountSticker) -> Void
    var onOpenManagement: (() -> Void)? = nil

    @State private var isPresentingPhotoPicker = false
    @State private var isImportingPhoto = false
    @State private var isManaging = false
    @State private var editingSticker: LocalAccountSticker?

    private var columns: [GridItem] {
        #if os(macOS)
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)
        #else
        Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().opacity(0.5)
            if store.stickers.isEmpty {
                emptyState
            } else {
                stickerGrid
            }
        }
        .background(VisualStyle.surface)
        .photoLibraryPicker(
            isPresented: $isPresentingPhotoPicker,
            isImporting: $isImportingPhoto,
            maximumSelectionCount: 10
        ) { photo in
            _ = await store.addFromLibrary(photo: photo)
        }
        .sheet(item: $editingSticker) { sticker in
            StickerShortcutEditorSheet(record: sticker, store: store)
                .platformSheetSize(.compact)
        }
        .accessibilityIdentifier("im.sticker.picker")
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            Label("表情包", systemImage: "face.smiling")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            if !store.stickers.isEmpty {
                Text("\(store.stickers.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if isImportingPhoto {
                ProgressView()
                    .controlSize(.small)
            }
            Spacer()
            if !store.stickers.isEmpty {
                Button(isManaging ? "完成" : "管理") {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        isManaging.toggle()
                    }
                }
                .font(.subheadline)
                .buttonStyle(.plain)
                .foregroundStyle(VisualStyle.accent)
                .accessibilityIdentifier("im.sticker.manage-toggle")
            }
            Button {
                isPresentingPhotoPicker = true
            } label: {
                Label("添加", systemImage: "plus")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("从相册添加表情包")
            .accessibilityIdentifier("im.sticker.add")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 12)
            Image(systemName: "face.smiling")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
            Text("还没有收藏的表情包")
                .font(.subheadline.weight(.medium))
            Text("从相册添加图片或 GIF，或长按聊天图片存为表情包")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button("从相册添加") {
                isPresentingPhotoPicker = true
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            .controlSize(.small)
            .padding(.top, 2)
            .accessibilityIdentifier("im.sticker.empty-add")
            Spacer(minLength: 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var stickerGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(store.stickers) { record in
                    stickerCell(record)
                }
            }
            .padding(12)
        }
        .scrollIndicators(.hidden)
    }

    private func stickerCell(_ record: LocalAccountSticker) -> some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Button {
                    if isManaging {
                        editingSticker = record
                    } else {
                        onSend(record)
                    }
                } label: {
                    StickerThumbnailView(
                        record: record,
                        store: store,
                        maximumPixelSize: 200,
                        animate: true,
                        showsGIFBadge: true
                    )
                    .frame(height: 68)
                    .frame(maxWidth: .infinity)
                    .padding(4)
                    .background(
                        Color.primary.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(record.sticker.shortcuts.first ?? "表情包")
                .accessibilityIdentifier("im.sticker.tile.\(record.id.uuidString)")

                if isManaging {
                    Button(role: .destructive) {
                        Task { await store.delete(id: record.id) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white, .red)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 4, y: -4)
                    .accessibilityLabel("删除表情包")
                }
            }

            if let primaryShortcut = record.sticker.shortcuts.first {
                Text(primaryShortcut)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .contextMenu {
            Button("设置快捷输入", systemImage: "text.badge.plus") {
                editingSticker = record
            }
            Button("移到最前", systemImage: "arrow.up.to.line") {
                Task { await store.moveToFront(id: record.id) }
            }
            Divider()
            Button("删除", systemImage: "trash", role: .destructive) {
                Task { await store.delete(id: record.id) }
            }
        }
    }
}

/// Sheet for configuring up to 5 shortcut keywords (1–16 chars each) on a sticker.
struct StickerShortcutEditorSheet: View {
    let record: LocalAccountSticker
    @Bindable var store: StickerStore
    @Environment(\.dismiss) private var dismiss

    @State private var shortcuts: [String]
    @State private var newKeyword = ""
    @State private var validationHint: String?

    init(record: LocalAccountSticker, store: StickerStore) {
        self.record = record
        self.store = store
        _shortcuts = State(initialValue: record.sticker.shortcuts)
    }

    var body: some View {
        NavigationStack {
            PlatformGroupedForm {
                Section {
                    HStack {
                        Spacer()
                        StickerThumbnailView(
                            record: record,
                            store: store,
                            maximumPixelSize: 280,
                            animate: true,
                            showsGIFBadge: true
                        )
                        .frame(width: 120, height: 120)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }

                Section {
                    HStack(spacing: 8) {
                        TextField("例如：哈哈、ok、收到", text: $newKeyword)
                            .onSubmit { addKeyword() }
                            .accessibilityIdentifier("im.sticker.shortcut-input")
                        Button("添加") { addKeyword() }
                            .disabled(newKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      || shortcuts.count >= AccountStickerLimits.maxShortcutsPerSticker)
                            .accessibilityIdentifier("im.sticker.shortcut-add")
                    }
                    if let validationHint {
                        Text(validationHint)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text("添加快捷输入词（\(shortcuts.count)/\(AccountStickerLimits.maxShortcutsPerSticker)）")
                } footer: {
                    Text("在聊天输入框输入这些词时，输入框上方会自动弹出此表情包，点击即可发送。")
                }

                if !shortcuts.isEmpty {
                    Section("已设置的快捷输入词") {
                        ForEach(shortcuts, id: \.self) { keyword in
                            HStack {
                                Text(keyword)
                                    .lineLimit(1)
                                Spacer()
                                Button(role: .destructive) {
                                    shortcuts.removeAll { $0 == keyword }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("移除快捷词 \(keyword)")
                            }
                        }
                    }
                }
            }
            .groupedPageSurface()
            .platformSheetHeader("设置快捷输入") {
                Button("取消") { dismiss() }
            } trailing: {
                Button("保存") {
                    if !newKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        addKeyword()
                    }
                    Task {
                        await store.updateShortcuts(for: record.id, shortcuts: shortcuts)
                        dismiss()
                    }
                }
                .accessibilityIdentifier("im.sticker.shortcut-save")
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }

    private func addKeyword() {
        let trimmed = newKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard trimmed.count <= AccountStickerLimits.maxShortcutLength else {
            validationHint = "单个快捷词最多 \(AccountStickerLimits.maxShortcutLength) 个字符。"
            return
        }
        guard shortcuts.count < AccountStickerLimits.maxShortcutsPerSticker else {
            validationHint = "每个表情包最多设置 \(AccountStickerLimits.maxShortcutsPerSticker) 个快捷词。"
            return
        }
        let merged = AccountStickerLimits.normalizeShortcuts(shortcuts + [trimmed])
        if merged.count == shortcuts.count {
            validationHint = "该快捷词已存在。"
            return
        }
        validationHint = nil
        shortcuts = merged
        newKeyword = ""
    }
}

/// Dedicated full-screen sticker management view accessible from AccountHomeView ("我的 → 我的表情包").
struct AccountStickersManagementView: View {
    @Bindable var store: StickerStore
    @State private var searchText = ""
    @State private var isPresentingPhotoPicker = false
    @State private var isImportingPhoto = false
    @State private var editingSticker: LocalAccountSticker?

    private var filteredStickers: [LocalAccountSticker] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return store.stickers }
        return store.matchingStickers(for: trimmed, limit: AccountStickerLimits.maxStickerCount)
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 84, maximum: 112), spacing: 12)]
    }

    var body: some View {
        Group {
            if store.stickers.isEmpty {
                ContentUnavailableView {
                    Label("还没有表情包", systemImage: "face.smiling")
                } description: {
                    Text("可以从相册添加静态图片或 GIF 动图，或在聊天中长按图片点击「存为表情包」。")
                } actions: {
                    Button("从相册添加") {
                        isPresentingPhotoPicker = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .groupedPageSurface()
            } else {
                ScrollView {
                    if let feedback = store.feedbackMessage {
                        Text(feedback)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                            .task(id: feedback) {
                                try? await Task.sleep(for: .seconds(2.5))
                                if store.feedbackMessage == feedback { store.clearFeedback() }
                            }
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(filteredStickers) { record in
                            VStack(spacing: 5) {
                                Button {
                                    editingSticker = record
                                } label: {
                                    StickerThumbnailView(
                                        record: record,
                                        store: store,
                                        maximumPixelSize: 240,
                                        animate: true,
                                        showsGIFBadge: true
                                    )
                                    .frame(height: 84)
                                    .frame(maxWidth: .infinity)
                                    .padding(6)
                                    .background(
                                        VisualStyle.surface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)

                                Text(record.sticker.shortcuts.isEmpty ? "点按设快捷词" : record.sticker.shortcuts.joined(separator: " / "))
                                    .font(.caption2)
                                    .foregroundStyle(record.sticker.shortcuts.isEmpty ? .tertiary : .secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            .contextMenu {
                                Button("设置快捷输入", systemImage: "text.badge.plus") {
                                    editingSticker = record
                                }
                                Button("移到最前", systemImage: "arrow.up.to.line") {
                                    Task { await store.moveToFront(id: record.id) }
                                }
                                Divider()
                                Button("删除", systemImage: "trash", role: .destructive) {
                                    Task { await store.delete(id: record.id) }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .background(PlatformSystemColors.systemGroupedBackground)
            }
        }
        .navigationTitle("我的表情包")
        .platformInlineNavigationTitle()
        .searchable(text: $searchText, prompt: "按快捷词查找表情包")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isPresentingPhotoPicker = true
                } label: {
                    if isImportingPhoto {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("添加表情包", systemImage: "plus")
                    }
                }
                .accessibilityIdentifier("im.stickers.management.add")
            }
        }
        .photoLibraryPicker(
            isPresented: $isPresentingPhotoPicker,
            isImporting: $isImportingPhoto,
            maximumSelectionCount: 10
        ) { photo in
            _ = await store.addFromLibrary(photo: photo)
        }
        .sheet(item: $editingSticker) { sticker in
            StickerShortcutEditorSheet(record: sticker, store: store)
                .platformSheetSize(.compact)
        }
        .task {
            await store.refreshFromServer()
        }
    }
}
