import Foundation
import IMClientKit
import IMCore
import SwiftUI

/// Horizontal quick-send suggestion strip displayed directly above `MessageComposerBar`
/// whenever the user's current short input matches one or more sticker shortcut keywords.
struct StickerShortcutBar: View {
    let matches: [LocalAccountSticker]
    let store: StickerStore
    let onSelect: (LocalAccountSticker) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(matches) { record in
                    Button {
                        onSelect(record)
                    } label: {
                        StickerThumbnailView(
                            record: record,
                            store: store,
                            maximumPixelSize: 160,
                            animate: true,
                            showsGIFBadge: true
                        )
                        .frame(width: 58, height: 58)
                        .padding(4)
                        .background(
                            VisualStyle.surface,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(VisualStyle.separator.opacity(0.6), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("发送快捷表情")
                    .accessibilityIdentifier("im.sticker.shortcut.\(record.id.uuidString)")
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("im.sticker.shortcut-bar")
    }
}
