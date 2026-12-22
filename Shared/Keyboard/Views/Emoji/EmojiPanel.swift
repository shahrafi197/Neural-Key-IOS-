import SwiftUI

/// The emoji panel, shown in place of the keys like the iPhone's emoji keyboard, inside Neural
/// Key (no switching keyboards): Back and "Search Emoji" on top; every emoji in four big rows
/// that scroll sideways (Frequently Used first); ABC, the category tabs and delete below.
///
/// - Tap an emoji to type it; long-press one with skin tones for a bar of its tones.
/// - Tapping a tab scrolls to its category; scrolling lights up the category in view.
/// - "Search Emoji" brings back the letter keys, which type into the search
///   (`EmojiSearchBar`).
struct EmojiPanel: View {
    let controller: KeyboardController

    @State private var visibleCategory: EmojiCategory?
    /// The emoji whose skin-tone bar is open.
    @State private var toneEmoji: Emoji?

    private let catalog = EmojiCatalog.shared

    private var recent: [Emoji] {
        controller.recentEmojis.map { value in
            catalog.emoji(for: value).map { Emoji(value: value, name: $0.name, tones: []) }
                ?? Emoji(value: value, name: value, tones: [])
        }
    }

    private var sections: [EmojiSectionContent] {
        let used = recent.isEmpty ? [] : [EmojiSectionContent(category: .recent, emojis: recent)]
        return used + catalog.sections.filter { !$0.emojis.isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, PanelLayout.panelTop)
            ScrollViewReader { proxy in
                VStack(spacing: 0) {
                    grid
                        .padding(.top, EmojiLayout.searchToGrid)
                    tabs(proxy)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { toneEmoji = nil }
        .overlayPreferenceValue(EmojiToneAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let anchor, let emoji = toneEmoji {
                    EmojiToneBar(emoji: emoji, selected: controller.preferredTone(of: emoji)) { value in
                        toneEmoji = nil
                        controller.insertEmoji(value, toneOf: emoji)
                    }
                    .position(EmojiToneBar.center(of: emoji, above: proxy[anchor], in: proxy.size))
                    .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: toneEmoji)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.emoji")
    }

    // MARK: Header and search

    private var header: some View {
        HStack(spacing: PanelLayout.headerSpacing) {
            ToolbarCircleButton(
                icon: .back,
                iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                label: "Back",
                identifier: "keyboard.emoji.back",
                action: controller.closePanel
            )
            // Search fills the rest of the header, as on the iPhone, leaving the panel to the emoji.
            searchField
        }
        .padding(.leading, PanelLayout.headerLeading)
        .padding(.trailing, PanelLayout.headerTrailing)
    }

    private var searchField: some View {
        Button {
            toneEmoji = nil
            controller.startEmojiSearch()
        } label: {
            HStack(spacing: EmojiLayout.searchIconToText) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: EmojiLayout.searchIconSize, weight: .medium))
                Text("Search Emoji")
                    .font(.system(size: EmojiLayout.searchTextSize))
                Spacer(minLength: 0)
            }
            .foregroundStyle(AppColor.keyboardGlassSecondaryText)
            .padding(.horizontal, EmojiLayout.searchPadding)
            .frame(maxWidth: .infinity)
            .frame(height: PanelLayout.circle)
            .keyboardGlass(in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Search Emoji"))
        .accessibilityIdentifier("keyboard.emoji.search")
    }

    // MARK: Emoji

    private var grid: some View {
        GeometryReader { proxy in
            // Four rows filling the height, as on the iPhone, and wider than tall: about six and a
            // half emoji across, so the next ones peek in from the side.
            let rowCount = EmojiLayout.rowCount
            let cell = CGSize(
                width: proxy.size.width / EmojiLayout.columnsAcross,
                height: max(proxy.size.height / CGFloat(rowCount), EmojiLayout.minimumCell)
            )
            ScrollView(.horizontal) {
                // A plain stack of sections (each lazily draws its emoji), so every category is
                // there for its tab to scroll to.
                HStack(alignment: .top, spacing: EmojiLayout.sectionSpacing) {
                    ForEach(sections) { section in
                        EmojiSection(
                            category: section.category,
                            emojis: section.emojis,
                            rowCount: rowCount,
                            cell: cell,
                            controller: controller,
                            toneEmoji: $toneEmoji
                        )
                        .id(section.category)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, EmojiLayout.gridInset)
            }
            .scrollIndicators(.hidden)
            .scrollPosition(id: $visibleCategory, anchor: .leading)
        }
    }

    // MARK: Tabs

    private func tabs(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: 0) {
            // ABC: back to the letters, as on the iPhone.
            Button {
                toneEmoji = nil
                controller.closePanel()
            } label: {
                Text(verbatim: controller.configuration.language.lettersLabel)
                    .font(.system(size: EmojiLayout.abcTextSize, weight: .medium))
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: EmojiLayout.deleteWidth, height: EmojiLayout.tabSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("ABC"))
            .accessibilityIdentifier("keyboard.emoji.abc")
            ForEach(EmojiCategory.allCases) { category in
                let isSelected = (visibleCategory ?? .recent) == category
                Button {
                    controller.tapFeedback()
                    toneEmoji = nil
                    visibleCategory = category
                    proxy.scrollTo(category, anchor: .leading)
                } label: {
                    Image(systemName: category.symbol)
                        .font(.system(size: EmojiLayout.tabIconSize, weight: .medium))
                        .foregroundStyle(isSelected ? AppColor.keyboardGlassText : AppColor.keyboardGlassSecondaryText)
                        .frame(width: EmojiLayout.tabSize, height: EmojiLayout.tabSize)
                        .background {
                            if isSelected {
                                Circle().fill(AppColor.keyboardGlass)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(category.title))
                .accessibilityIdentifier("keyboard.emoji.tab.\(category.rawValue)")
            }
            Button {
                toneEmoji = nil
                controller.perform(.backspace)
            } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: EmojiLayout.tabIconSize + 1, weight: .regular))
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .frame(width: EmojiLayout.deleteWidth, height: EmojiLayout.tabSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("delete"))
            .accessibilityIdentifier("keyboard.emoji.delete")
        }
        .padding(.horizontal, EmojiLayout.tabsInset)
        .frame(height: EmojiLayout.tabsHeight)
    }
}

/// One category: its emoji in columns of `rowCount`, read down then across as on the iPhone
/// (the tab below shows which category is in view).
private struct EmojiSection: View {
    let category: EmojiCategory
    let emojis: [Emoji]
    let rowCount: Int
    let cell: CGSize
    let controller: KeyboardController
    @Binding var toneEmoji: Emoji?

    var body: some View {
        LazyHGrid(rows: Array(repeating: GridItem(.fixed(cell.height), spacing: 0), count: rowCount), spacing: 0) {
            ForEach(emojis) { emoji in
                EmojiCell(
                    emoji: emoji,
                    shown: category == .recent ? emoji.value : controller.preferredTone(of: emoji),
                    size: cell,
                    isShowingTones: toneEmoji == emoji,
                    onTap: {
                        toneEmoji = nil
                        controller.insertEmoji(category == .recent ? emoji.value : controller.preferredTone(of: emoji))
                    },
                    onLongPress: {
                        guard category != .recent, !emoji.tones.isEmpty else { return }
                        controller.tapFeedback()
                        toneEmoji = emoji
                    }
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.emoji.section.\(category.rawValue)")
    }
}

private struct EmojiCell: View {
    let emoji: Emoji
    let shown: String
    let size: CGSize
    let isShowingTones: Bool
    let onTap: () -> Void
    let onLongPress: () -> Void

    var body: some View {
        Text(verbatim: shown)
            .font(.system(size: min(size.height, size.width) * EmojiLayout.emojiScale))
            .frame(width: size.width, height: size.height)
            .background {
                if isShowingTones {
                    RoundedRectangle(cornerRadius: EmojiLayout.cellCornerRadius, style: .continuous)
                        .fill(AppColor.keyboardGlass)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .onLongPressGesture(minimumDuration: 0.35, perform: onLongPress)
            .anchorPreference(key: EmojiToneAnchorKey.self, value: .bounds) { isShowingTones ? $0 : nil }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: shown))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("keyboard.emoji.item")
    }
}

/// A long-pressed emoji's variants, above it as on the iPhone: one row for each form (person,
/// woman, man…), each with its skin tones.
struct EmojiToneBar: View {
    let emoji: Emoji
    let selected: String
    let onPick: (String) -> Void

    static let cell: CGFloat = 50.keyboardScaled
    static let padding: CGFloat = 4.keyboardScaled
    static let maxColumns = 6
    static let dividerPadding: CGFloat = 3.keyboardScaled

    /// The variants in rows: those that are the same apart from the skin tone share a row
    /// (at most six to a row).
    static func rows(of emoji: Emoji) -> [[String]] {
        let modifiers: [Unicode.Scalar] = ["\u{1F3FB}", "\u{1F3FC}", "\u{1F3FD}", "\u{1F3FE}", "\u{1F3FF}"]
        func form(_ value: String) -> String {
            String(String.UnicodeScalarView(value.unicodeScalars.filter { !modifiers.contains($0) && $0 != "\u{FE0F}" }))
        }
        var order: [String] = []
        var groups: [String: [String]] = [:]
        for value in [emoji.value] + emoji.tones {
            let key = form(value)
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(value)
        }
        return order.flatMap { key in
            let values = groups[key] ?? []
            return stride(from: 0, to: values.count, by: maxColumns).map {
                Array(values[$0..<min($0 + maxColumns, values.count)])
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(Self.rows(of: emoji).enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element) { index, value in
                        if rowIndex == 0, index == 1 {
                            // The iPhone's line between the plain emoji and its skin tones.
                            Rectangle()
                                .fill(AppColor.keyboardGlassSecondaryText.opacity(0.35))
                                .frame(width: 1, height: Self.cell * 0.55)
                                .padding(.horizontal, Self.dividerPadding)
                        }
                        Text(verbatim: value)
                            .font(.system(size: Self.cell * EmojiLayout.toneScale))
                            .frame(width: Self.cell, height: Self.cell)
                            .background {
                                if value == selected {
                                    RoundedRectangle(cornerRadius: EmojiLayout.cellCornerRadius, style: .continuous)
                                        .fill(AppColor.keyboardAccent.opacity(0.25))
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { onPick(value) }
                            .accessibilityElement()
                            .accessibilityLabel(Text(verbatim: value))
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("keyboard.emoji.tone")
                    }
                }
            }
        }
        .padding(Self.padding)
        .background(
            RoundedRectangle(cornerRadius: 14.keyboardScaled, style: .continuous)
                .fill(AppColor.keyboardKeyPopup)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
        )
        .fixedSize()
    }

    /// Above the emoji when there is room, else over it; kept inside the panel.
    static func center(of emoji: Emoji, above frame: CGRect, in size: CGSize) -> CGPoint {
        let rows = rows(of: emoji)
        let columns = rows.map(\.count).max() ?? 1
        let width = CGFloat(columns) * cell + 2 * padding + (columns > 1 ? 1 + 2 * dividerPadding : 0)
        let height = CGFloat(rows.count) * cell + 2 * padding
        let x = min(max(frame.midX, width / 2 + 4), size.width - width / 2 - 4)
        let y = min(max(frame.minY - height / 2 - 2, height / 2 + 2), size.height - height / 2 - 2)
        return CGPoint(x: x, y: y)
    }
}

private struct EmojiToneAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

enum EmojiLayout {
    static let searchPadding: CGFloat = 12.keyboardScaled
    static let searchIconSize: CGFloat = 15.keyboardScaled
    static let searchIconToText: CGFloat = 6.keyboardScaled
    static let searchTextSize: CGFloat = 16.keyboardScaled
    static let searchToGrid: CGFloat = 6.keyboardScaled
    static let gridInset: CGFloat = 6.keyboardScaled
    static let sectionSpacing: CGFloat = 8.keyboardScaled
    static let rowCount = 4
    /// Emoji across the panel's width at most (the iPhone shows about six and a half).
    static let columnsAcross: CGFloat = 6.4
    static let minimumCell: CGFloat = 30.keyboardScaled
    /// The emoji's size in its cell: about 44 pt in the iPhone's 56 pt rows.
    static let emojiScale: CGFloat = 0.8
    static let toneScale: CGFloat = 0.68
    /// The panel is this much taller than the keys (the keyboard grows while it shows), so its
    /// four rows are as big as the iPhone's.
    static let extraHeight: CGFloat = 56.keyboardScaled
    static let abcTextSize: CGFloat = 16.keyboardScaled
    static let cellCornerRadius: CGFloat = 8.keyboardScaled
    static let tabsHeight: CGFloat = 38.keyboardScaled
    static let tabsInset: CGFloat = 6.keyboardScaled
    static let tabSize: CGFloat = 32.keyboardScaled
    static let tabIconSize: CGFloat = 17.keyboardScaled
    static let deleteWidth: CGFloat = 44.keyboardScaled
}
