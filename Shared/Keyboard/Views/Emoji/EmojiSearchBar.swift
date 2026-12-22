import SwiftUI

/// While searching emoji: in place of the toolbar, Back, the search field with what is typed,
/// and the emoji found (Frequently Used before anything is typed), as on the iPhone. The letter
/// keys below type into the search.
struct EmojiSearchBar: View {
    let controller: KeyboardController

    private var query: String {
        controller.emojiSearch ?? ""
    }

    private var results: [String] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return controller.recentEmojis
        }
        return EmojiCatalog.shared.search(trimmed, language: controller.configuration.language.rawValue)
            .map { controller.preferredTone(of: $0) }
    }

    var body: some View {
        HStack(spacing: PanelLayout.toolbarSpacing) {
            ToolbarCircleButton(
                icon: .back,
                iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                label: "Back",
                identifier: "keyboard.emoji.searchBack",
                action: controller.endEmojiSearch
            )
            field
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(results, id: \.self) { value in
                        Button {
                            controller.insertEmoji(value)
                        } label: {
                            Text(verbatim: value)
                                .font(.system(size: PanelLayout.circle * 0.72))
                                .frame(width: PanelLayout.circle + 4.keyboardScaled, height: PanelLayout.circle)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: value))
                        .accessibilityIdentifier("keyboard.emoji.result")
                    }
                    if results.isEmpty, !query.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("No Results")
                            .font(.system(size: EmojiLayout.searchTextSize))
                            .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                            .padding(.horizontal, 8.keyboardScaled)
                            .accessibilityIdentifier("keyboard.emoji.noResults")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, PanelLayout.edgeInset)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.emoji.searchBar")
    }

    private var field: some View {
        HStack(spacing: EmojiLayout.searchIconToText) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: EmojiLayout.searchIconSize, weight: .medium))
                .foregroundStyle(AppColor.keyboardGlassSecondaryText)
            ZStack(alignment: .leading) {
                if query.isEmpty {
                    Text("Search Emoji")
                        .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                }
                HStack(spacing: 1) {
                    Text(verbatim: query)
                        .foregroundStyle(AppColor.keyboardGlassText)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Caret()
                }
            }
            .font(.system(size: EmojiLayout.searchTextSize))
        }
        .padding(.horizontal, EmojiLayout.searchPadding)
        .frame(width: 150.keyboardScaled, height: PanelLayout.circle, alignment: .leading)
        .keyboardGlass(in: Capsule())
        .accessibilityElement()
        .accessibilityLabel(Text("Search Emoji"))
        .accessibilityValue(Text(verbatim: query))
        .accessibilityIdentifier("keyboard.emoji.searchField")
    }
}

/// The blinking text cursor of the search field.
private struct Caret: View {
    @State private var isVisible = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(AppColor.keyboardAccent)
            .frame(width: 2, height: EmojiLayout.searchTextSize + 2)
            .opacity(isVisible ? 1 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.5).repeatForever()) {
                    isVisible = false
                }
            }
    }
}
