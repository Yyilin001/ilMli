#if DEBUG && os(iOS)
import Foundation
import IMCore
import SwiftUI

/// 真机/模拟器手势滚动 UI 测试页：覆盖底部收消息、轻微上滑收消息、快速惯性上滑提前加载历史记录与加载后收消息。
struct ChatTimelineScrollUITestView: View {
    @State private var items: [ConversationTimelineItem] = Self.makeRange(191...240)
    @State private var revision: UInt64 = 1
    @State private var oldestSequence: Int = 191
    @State private var newestSequence: Int = 240
    @State private var isLoadingOlder = false
    @State private var loadOlderCount = 0
    @State private var visibleMessage: VisibleConversationMessage?
    @State private var followsOwnSend = false

    private static func makeItem(sequence: Int) -> ConversationTimelineItem {
        .message(
            .init(
                id: "msg-\(sequence)",
                roomSequence: UInt64(sequence),
                revision: 1,
                text: "Message #\(sequence)",
                createdAt: Date(timeIntervalSince1970: TimeInterval(sequence * 60)),
                isOutgoing: sequence % 3 == 0,
                isWithdrawn: false
            ),
            timelineSequence: UInt64(sequence)
        )
    }

    private static func makeRange(_ range: ClosedRange<Int>) -> [ConversationTimelineItem] {
        range.map(makeItem(sequence:))
    }

    private var canLoadOlder: Bool {
        oldestSequence > 1 && !isLoadingOlder
    }

    private func loadOlder() async {
        guard canLoadOlder else { return }
        isLoadingOlder = true
        defer { isLoadingOlder = false }
        try? await Task.sleep(for: .milliseconds(15))
        let nextStart = max(1, oldestSequence - 50)
        let older = Self.makeRange(nextStart...(oldestSequence - 1))
        oldestSequence = nextStart
        items = older + items
        loadOlderCount += 1
        revision += 1
    }

    private func receiveIncoming() {
        newestSequence += 1
        let incoming = Self.makeItem(sequence: newestSequence)
        if items.count >= 50 && oldestSequence == 191 {
            // Sliding window at initial page cap
            oldestSequence += 1
            items = Array(items.dropFirst()) + [incoming]
        } else {
            items.append(incoming)
        }
        revision += 1
    }

    var body: some View {
        NavigationStack {
            ChatTimelineScroll(
                snapshot: .init(timeline: items, pending: [], revision: revision),
                roomID: "scroll-ui-test",
                visibleMessage: $visibleMessage,
                historical: false,
                focusedMessageID: .constant(nil),
                followsOwnSend: $followsOwnSend,
                latestRequest: 0,
                canLoadOlder: canLoadOlder,
                loadOlder: { await loadOlder() }
            ) {
                if isLoadingOlder {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                } else if oldestSequence > 1 {
                    Text("加载更早消息")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                }
            } row: { row in
                if case .committed(.message(let message, _)) = row {
                    let isTall = message.roomSequence % 3 == 0
                    HStack {
                        Text(message.text)
                            .font(.body)
                            .frame(maxWidth: .infinity, minHeight: isTall ? 210 : 56, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isTall ? Color.blue.opacity(0.14) : Color.secondary.opacity(0.12))
                            )
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("im.scrolltest.row.\(message.roomSequence)")
                }
            } composer: {
                HStack(spacing: 12) {
                    Text("c=\(items.count),l=\(loadOlderCount),v=\(visibleMessage?.messageID ?? "nil")")
                        .font(.caption2.monospacedDigit())
                        .accessibilityIdentifier("im.scrolltest.status")
                    Spacer()
                    Button("收消息") {
                        receiveIncoming()
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("im.scrolltest.incoming")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
            .navigationTitle("滚动测试")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
#endif
