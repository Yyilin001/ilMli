import Foundation
import IMClientKit
import IMCore
import Observation
import SwiftUI
import AVKit
import UniformTypeIdentifiers

struct MessageEditSheet: View {
    @State private var editPath = NavigationPath()

    @Bindable var store: ConversationDetailStore
    @State private var message: ConversationMessageItem
    private var latest: ConversationMessageItem? {
        store.messages.first { $0.id == message.id }
    }
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var submissionFeedback: String?

    init(store: ConversationDetailStore, message: ConversationMessageItem) {
        self.store = store
        _message = State(initialValue: message)
        _text = State(initialValue: message.text)
    }

    var body: some View {
        let current = latest
        let stale = current.map { $0.revision != message.revision } ?? false
        let conflict = current.flatMap { store.conflictingEditDraft(for: $0) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack(path: $editPath) {
            PlatformGroupedForm {
                TextEditor(text: $text)
                    .frame(minHeight: 140)
                    .accessibilityLabel("消息内容")
                    .accessibilityIdentifier("im.message.edit-text")
                if stale, let current, !current.isWithdrawn {
                    Text("消息已更新，请先复制需要保留的草稿。")
                    Button("放弃草稿并刷新", role: .destructive) {
                        message = current
                        text = current.text
                    }
                    .accessibilityIdentifier("im.message.edit-reload")
                } else if let feedback = submissionFeedback {
                    Text(feedback)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("im.message.edit-feedback")
                }
                if !stale, let current, let draft = conflict {
                    DisclosureGroup("查看上次冲突草稿") {
                        Text(draft)
                            .textSelection(.enabled)
                        Button("将草稿填入编辑框") { text = draft }
                            .disabled(text != current.text)
                            .accessibilityIdentifier("im.message.edit-restore")
                    }
                }
            }
            .groupedPageSurface()
            .task { await store.observeMessageMutations() }
            .onChange(of: text) { submissionFeedback = nil }
            .onChange(of: current?.isWithdrawn, initial: true) {
                if current?.isWithdrawn == true { dismiss() }
            }
            .platformSheetHeader("编辑消息") {
                Button("取消") { dismiss() }
                    .accessibilityIdentifier("im.message.edit-cancel")
            } trailing: {
                Button("保存") {
                    let editedText = text
                    Task { [message] in
                        if await store.editMessage(message, text: editedText) {
                            dismiss()
                        } else if text == editedText {
                            submissionFeedback = store.messageActionFeedback
                        }
                    }
                }
                .disabled(
                    stale || current?.isWithdrawn == true || trimmed.isEmpty
                        || trimmed == message.text
                        || !store.canEditMessage(message)
                )
                .accessibilityValue(store.isMessageActionInFlight(message) ? "正在保存消息操作" : "")
                .accessibilityIdentifier("im.message.edit-save")
            }
        }
    }
}
