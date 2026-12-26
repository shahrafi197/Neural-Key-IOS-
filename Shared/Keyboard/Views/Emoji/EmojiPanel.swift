import SwiftUI

/// The emoji panel, shown in place of the keys inside Neural Key (no switching keyboards), laid
/// out like the Android app's: Back, Search and the categories in one row on top; below it every
/// emoji, six big ones to a row, in one list that scrolls down, each category under its title
/// (Recent first). ABC and delete stay at the bottom, as on the iPhone.
///
/// - Tap an emoji to type it; long-press one with skin tones (it has a small corner mark) for a
///   bar of its tones.
/// - Tapping a category scrolls to it; scrolling lights up the category in view.
/// - Search brings back the letter keys, which type into the search (`EmojiSearchBar`).
struct EmojiPanel: View {
    let controller: KeyboardController

    @State private var visibleCategory: EmojiCategory?
    /// The emoji whose skin-tone bar is open.
    @State private var toneTarget: EmojiToneTarget?
    /// The emoji under Recent. Kept as they were when the panel opened (or Recent was tapped), as
    /// on the iPhone: adding each typed emoji on top would move the rows under the finger.
    @State private var recentValues: [String]

    private let catalog = EmojiCatalog.shared

    init(controller: KeyboardController) {
        self.controller = controller
        _recentValues = State(initialValue: controller.recentEmojis)
    }

    private var recent: [Emoji] {
        recentValues.map { value in
            catalog.emoji(for: value).map { Emoji(value: value, name: $0.name, tones: $0.tones) }
                ?? Emoji(value: value, name: value, tones: [])
        }
    }

    private var sections: [EmojiSectionContent] {
        let used = recent.isEmpty ? [] : [EmojiSectionContent(category: .recent, emojis: recent)]
        return used + catalog.sections.filter { !$0.emojis.isEmpty }
    }

    private var selectedCategory: EmojiCategory {
        visibleCategory ?? (recentValues.isEmpty ? .smileys : .recent)
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(proxy)
                    .padding(.top, PanelLayout.panelTop)
                grid
                    .padding(.top, EmojiLayout.headerToGrid)
                bottomRow
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { toneTarget = nil }
        .overlayPreferenceValue(EmojiToneAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let anchor, let target = toneTarget {
                    EmojiToneBar(emoji: target.emoji, selected: target.shown) { value in
                        toneTarget = nil
                        controller.insertEmoji(value, toneOf: target.emoji)
                    }
                    .position(EmojiToneBar.center(of: target.emoji, above: proxy[anchor], in: proxy.size))
                    .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: toneTarget)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.emoji")
    }

    // MARK: Header: Back, Search, categories

    private func header(_ proxy: ScrollViewProxy) -> some View {
        HStack(spacing: EmojiLayout.headerSpacing) {
            ToolbarCircleButton(
                icon: .back,
                iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                label: "Back",
                identifier: "keyboard.emoji.back",
                action: controller.closePanel
            )
            searchButton
            tabs(proxy)
        }
        .padding(.leading, PanelLayout.headerLeading)
    }

    private var searchButton: some View {
        Button {
            toneTarget = nil
            controller.startEmojiSearch()
        } label: {
            HStack(spacing: EmojiLayout.searchIconToText) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: EmojiLayout.searchIconSize, weight: .medium))
                Text("Search")
                    .font(.system(size: EmojiLayout.searchButtonTextSize, weight: .medium))
            }
            .foregroundStyle(AppColor.keyboardGlassText)
            .padding(.horizontal, EmojiLayout.searchPadding)
            .frame(height: PanelLayout.circle)
            .keyboardGlass(in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Search Emoji"))
        .accessibilityIdentifier("keyboard.emoji.search")
    }

    /// The categories scroll sideways past the keyboard's edge, and follow the one in view.
    private func tabs(_ proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: EmojiLayout.tabSpacing) {
                ForEach(EmojiCategory.allCases) { category in
                    tab(category, proxy)
                        .id(Self.tabID(category))
                }
            }
            .padding(.trailing, PanelLayout.headerTrailing)
        }
        .scrollIndicators(.hidden)
        .frame(height: PanelLayout.circle)
        .onChange(of: selectedCategory) { _, category in
            withAnimation(.easeInOut(duration: 0.2)) {
                proxy.scrollTo(Self.tabID(category), anchor: .center)
            }
        }
    }

    private func tab(_ category: EmojiCategory, _ proxy: ScrollViewProxy) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            controller.tapFeedback()
            toneTarget = nil
            show(category, proxy)
        } label: {
            Image(systemName: category.symbol)
                .font(.system(size: EmojiLayout.tabIconSize, weight: .medium))
                .foregroundStyle(isSelected ? AppColor.keyboardGlassText : AppColor.keyboardGlassSecondaryText)
                .frame(width: PanelLayout.circle, height: PanelLayout.circle)
                .background {
                    if isSelected {
                        Circle().fill(AppColor.keyboardEmojiTab)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(category.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("keyboard.emoji.tab.\(category.rawValue)")
    }

    /// Not the category itself: that is the id of its emoji, in the list below.
    private static func tabID(_ category: EmojiCategory) -> String {
        "tab.\(category.rawValue)"
    }

    private func show(_ category: EmojiCategory, _ proxy: ScrollViewProxy) {
        guard category == .recent else {
            visibleCategory = category
            proxy.scrollTo(category, anchor: .top)
            return
        }
        // Recent shows what was typed since the panel opened too.
        recentValues = controller.recentEmojis
        guard !recentValues.isEmpty else { return }
        visibleCategory = .recent
        // Once its new rows are in the list.
        Task { @MainActor in
            proxy.scrollTo(EmojiCategory.recent, anchor: .top)
        }
    }

    // MARK: Emoji

    private var grid: some View {
        GeometryReader { proxy in
            // Six across as in the Android app; more when the phone is on its side.
            let width = proxy.size.width - 2 * EmojiLayout.gridInset
            let columns = max(EmojiLayout.columns, Int(width / EmojiLayout.widestCell))
            let cell = CGSize(width: max(width, 0) / CGFloat(columns), height: EmojiLayout.rowHeight)
            ScrollView(.vertical) {
                // A plain stack of sections (each lazily draws its emoji), so every category is
                // there for its tab to scroll to.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(sections) { section in
                        EmojiSection(
                            category: section.category,
                            emojis: section.emojis,
                            columns: columns,
                            cell: cell,
                            controller: controller,
                            toneTarget: $toneTarget
                        )
                        .id(section.category)
                    }
                }
                .padding(.horizontal, EmojiLayout.gridInset)
                .background {
                    GeometryReader { content in
                        let offset = -content.frame(in: .named(Self.gridSpace)).minY
                        Color.clear
                            .onChange(of: offset) { _, offset in
                                let top = category(at: offset, columns: columns)
                                if visibleCategory != top { visibleCategory = top }
                            }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .coordinateSpace(.named(Self.gridSpace))
        }
        .clipped()
    }

    private static let gridSpace = "keyboard.emoji.grid"

    /// The category at the top of the list when it is scrolled down by `offset`.
    /// (`scrollPosition(id:)` moves on to the next category while this one still fills the panel.)
    private func category(at offset: CGFloat, columns: Int) -> EmojiCategory {
        let shown = sections
        var bottom: CGFloat = 0
        for section in shown {
            bottom += EmojiSection.height(emojiCount: section.emojis.count, columns: columns)
            // Lit up once its title is nearly at the top.
            if offset < bottom - EmojiLayout.titleHeight / 2 { return section.category }
        }
        return shown.last?.category ?? .smileys
    }

    // MARK: Bottom row: ABC and delete

    private var bottomRow: some View {
        HStack(spacing: 0) {
            // ABC: back to the letters, as on the iPhone.
            Button {
                toneTarget = nil
                controller.closePanel()
            } label: {
                Text(verbatim: controller.configuration.language.lettersLabel)
                    .font(.system(size: EmojiLayout.abcTextSize, weight: .medium))
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: EmojiLayout.bottomButtonWidth, height: EmojiLayout.bottomRowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("ABC"))
            .accessibilityIdentifier("keyboard.emoji.abc")
            Spacer(minLength: 0)
            Button {
                toneTarget = nil
                controller.perform(.backspace)
            } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: EmojiLayout.deleteIconSize, weight: .regular))
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .frame(width: EmojiLayout.bottomButtonWidth, height: EmojiLayout.bottomRowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("delete"))
            .accessibilityIdentifier("keyboard.emoji.delete")
        }
        .padding(.horizontal, EmojiLayout.bottomRowInset)
        .frame(height: EmojiLayout.bottomRowHeight)
    }
}

/// The emoji whose skin-tone bar is open: one can show both under Recent and in its category.
private struct EmojiToneTarget: Equatable {
    let category: EmojiCategory
    /// As it shows in the list, in the tone picked for it.
    let shown: String
    /// The emoji without a skin tone.
    let emoji: Emoji
}

/// One category: its title, and its emoji in rows of `columns`.
private struct EmojiSection: View {
    let category: EmojiCategory
    let emojis: [Emoji]
    let columns: Int
    let cell: CGSize
    let controller: KeyboardController
    @Binding var toneTarget: EmojiToneTarget?

    private static func gridHeight(emojiCount: Int, columns: Int) -> CGFloat {
        CGFloat((emojiCount + columns - 1) / columns) * EmojiLayout.rowHeight
    }

    /// The title and every row.
    static func height(emojiCount: Int, columns: Int) -> CGFloat {
        EmojiLayout.titleHeight + gridHeight(emojiCount: emojiCount, columns: columns)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(category.title)
                .font(.system(size: EmojiLayout.titleTextSize, weight: .medium))
                .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                .lineLimit(1)
                .padding(.leading, EmojiLayout.titleInset)
                .frame(height: EmojiLayout.titleHeight)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("keyboard.emoji.title.\(category.rawValue)")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell.width), spacing: 0), count: columns), spacing: 0) {
                ForEach(emojis) { emoji in
                    item(emoji)
                }
            }
            // Its full height from the start, so a tab scrolls exactly to its category though
            // the rows above it have not been drawn yet.
            .frame(height: Self.gridHeight(emojiCount: emojis.count, columns: columns), alignment: .top)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.emoji.section.\(category.rawValue)")
    }

    private func item(_ emoji: Emoji) -> some View {
        let shown = category == .recent ? emoji.value : controller.preferredTone(of: emoji)
        return EmojiCell(
            shown: shown,
            size: cell,
            hasTones: !emoji.tones.isEmpty,
            isShowingTones: toneTarget?.category == category && toneTarget?.shown == shown,
            onTap: {
                toneTarget = nil
                controller.insertEmoji(shown)
            },
            onLongPress: {
                guard !emoji.tones.isEmpty else { return }
                controller.tapFeedback()
                toneTarget = EmojiToneTarget(
                    category: category,
                    shown: shown,
                    emoji: EmojiCatalog.shared.emoji(for: emoji.value) ?? emoji
                )
            }
        )
    }
}

private struct EmojiCell: View {
    let shown: String
    let size: CGSize
    let hasTones: Bool
    let isShowingTones: Bool
    let onTap: () -> Void
    let onLongPress: () -> Void

    var body: some View {
        Text(verbatim: shown)
            .font(.system(size: EmojiLayout.emojiSize))
            .frame(width: size.width, height: size.height)
            .background {
                if isShowingTones {
                    RoundedRectangle(cornerRadius: EmojiLayout.cellCornerRadius, style: .continuous)
                        .fill(AppColor.keyboardGlass)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if hasTones {
                    ToneMark()
                        .fill(AppColor.keyboardGlassSecondaryText)
                        .frame(width: EmojiLayout.toneMarkSize, height: EmojiLayout.toneMarkSize)
                        .padding(EmojiLayout.toneMarkInset)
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

/// The small triangle in the corner of an emoji with skin tones.
private struct ToneMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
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
    // Header
    static let headerSpacing: CGFloat = 8.keyboardScaled
    static let headerToGrid: CGFloat = 4.keyboardScaled
    static let searchPadding: CGFloat = 12.keyboardScaled
    static let searchIconSize: CGFloat = 15.keyboardScaled
    static let searchIconToText: CGFloat = 6.keyboardScaled
    static let searchTextSize: CGFloat = 16.keyboardScaled
    static let searchButtonTextSize: CGFloat = 15.keyboardScaled
    static let tabSpacing: CGFloat = 0
    static let tabIconSize: CGFloat = 17.keyboardScaled

    // Emoji
    static let gridInset: CGFloat = 4.keyboardScaled
    static let columns = 6
    /// A cell is never much wider than this: a wider keyboard (landscape) gets more columns.
    static let widestCell: CGFloat = 66.keyboardScaled
    static let rowHeight: CGFloat = 48.keyboardScaled
    static let emojiSize: CGFloat = 36.keyboardScaled
    static let titleTextSize: CGFloat = 13.keyboardScaled
    static let titleHeight: CGFloat = 28.keyboardScaled
    static let titleInset: CGFloat = 8.keyboardScaled
    static let toneMarkSize: CGFloat = 5.keyboardScaled
    static let toneMarkInset: CGFloat = 3.keyboardScaled
    static let toneScale: CGFloat = 0.68
    static let cellCornerRadius: CGFloat = 8.keyboardScaled
    /// The panel is this much taller than the keys (the keyboard grows while it shows), for
    /// about five rows of emoji and a title.
    static let extraHeight: CGFloat = 84.keyboardScaled

    // Bottom row
    static let abcTextSize: CGFloat = 16.keyboardScaled
    static let deleteIconSize: CGFloat = 18.keyboardScaled
    static let bottomRowHeight: CGFloat = 36.keyboardScaled
    static let bottomRowInset: CGFloat = 6.keyboardScaled
    static let bottomButtonWidth: CGFloat = 52.keyboardScaled
}
