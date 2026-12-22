import SwiftUI

/// The Clipboard panel, shown in place of the keys: a header with Back, the title and a pin
/// button; then the copied texts as glass cards in two columns, pinned first.
///
/// - Tap a card to type it; long-press it for a small menu below it with Pin and Delete.
/// - The pin button starts selecting: each card gets a round tick, and Done pins the ticked
///   texts (and unpins the rest), so several texts are pinned at once.
/// - Clear all asks first, in a small dialog over the whole keyboard (`ClipboardClearDialog`,
///   shown by `KeyboardView`).
///
/// The panel only draws `ClipboardHistory` and forwards actions to the controller; the rules
/// (30 minutes, duplicates, pins) live in `ClipboardHistory`.
struct ClipboardPanel: View {
    let controller: KeyboardController

    /// The card whose Pin / Delete menu is open.
    @State private var menuItemID: ClipboardItem.ID?
    /// The ticked texts while selecting texts to pin; nil when not selecting.
    @State private var pinSelection: Set<ClipboardItem.ID>?

    private var history: ClipboardHistory {
        controller.clipboard
    }

    private var menuItem: ClipboardItem? {
        menuItemID.flatMap { id in history.items.first { $0.id == id } }
    }

    private var isSelecting: Bool {
        pinSelection != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, PanelLayout.panelTop)
            Group {
                if isSelecting {
                    selectionGuide
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    sectionRow
                        .transition(.opacity)
                }
            }
            .padding(.top, ClipboardLayout.headerToSection)
            .padding(.horizontal, ClipboardLayout.sectionInset)
            ScrollView(.vertical) {
                content
                    .padding(.horizontal, PanelLayout.edgeInset)
                    .padding(.top, ClipboardLayout.sectionToCards)
                    .padding(.bottom, PanelLayout.cardSpacing)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { closeMenu() }
        // The menu is drawn over the whole panel, so the scroll view never cuts it off.
        .overlayPreferenceValue(ClipboardMenuAnchorKey.self) { anchor in
            GeometryReader { proxy in
                if let anchor, let item = menuItem {
                    ClipboardMenuPopup(
                        isPinned: item.isPinned,
                        onPin: {
                            menuItemID = nil
                            controller.toggleClipPin(item)
                        },
                        onDelete: {
                            menuItemID = nil
                            controller.deleteClip(item)
                        }
                    )
                    .position(ClipboardMenuPopup.center(below: proxy[anchor], in: proxy.size))
                    .transition(.scale(scale: 0.85, anchor: .top).combined(with: .opacity))
                }
            }
        }
        .animation(ClipboardLayout.spring, value: history.visibleItems)
        .animation(ClipboardLayout.spring, value: menuItemID)
        .animation(ClipboardLayout.spring, value: pinSelection)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.clipboard")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: PanelLayout.headerSpacing) {
            ToolbarCircleButton(
                icon: .back,
                iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                label: isSelecting ? "Cancel" : "Back",
                identifier: "keyboard.clipboard.back",
                action: {
                    if isSelecting {
                        pinSelection = nil
                    } else {
                        controller.closePanel()
                    }
                }
            )
            Text(isSelecting ? "Select to Pin" : "Clipboard")
                .textStyle(KeyboardTextStyle.panelTitle)
                .foregroundStyle(AppColor.keyboardGlassText)
                .singleLineLabel(minimumScale: 0.7)
                .contentTransition(.opacity)
                .accessibilityIdentifier("keyboard.clipboard.title")
            Spacer(minLength: 0)
            if let pinSelection {
                let changesPins = pinSelection != Set(history.items.filter(\.isPinned).map(\.id))
                Button {
                    controller.pinClips(pinSelection)
                    self.pinSelection = nil
                } label: {
                    HStack(spacing: ClipboardLayout.doneIconToText) {
                        KeyboardIconView(.pinFilled, size: ClipboardLayout.doneIconSize)
                        Text("Done")
                            .textStyle(KeyboardTextStyle.chip)
                    }
                    .foregroundStyle(AppColor.keyboardAccentText)
                    .padding(.horizontal, PanelLayout.chipPadding + 3.keyboardScaled)
                    .frame(height: PanelLayout.circle)
                    .background(Capsule().fill(AppColor.keyboardAccent))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!changesPins)
                .opacity(changesPins ? 1 : 0.45)
                .accessibilityIdentifier("keyboard.clipboard.pinDone")
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else {
                ToolbarCircleButton(
                    icon: .pin,
                    iconSize: CGSize(width: ClipboardLayout.pinIconSize, height: ClipboardLayout.pinIconSize),
                    label: "Select texts to pin",
                    identifier: "keyboard.clipboard.pinMode",
                    action: startSelecting
                )
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(.leading, PanelLayout.headerLeading)
        .padding(.trailing, PanelLayout.headerTrailing)
    }

    private var sectionRow: some View {
        HStack {
            Text("Recent")
                .textStyle(KeyboardTextStyle.cardLabel)
                .foregroundStyle(AppColor.keyboardGlassSecondaryText)
            Spacer(minLength: 0)
            if history.hasUnpinnedItems {
                Button {
                    closeMenu()
                    controller.askToClearClipboard()
                } label: {
                    Text("Clear all")
                        .textStyle(KeyboardTextStyle.cardLabel)
                        .foregroundStyle(AppColor.keyboardAccent)
                        .padding(.vertical, ClipboardLayout.clearPadding)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("keyboard.clipboard.clear")
                .transition(.opacity)
            }
        }
        .frame(height: ClipboardLayout.sectionHeight)
    }

    /// Tells the user what to do while selecting.
    private var selectionGuide: some View {
        HStack(spacing: ClipboardLayout.guideSpacing) {
            KeyboardIconView(.pin, size: ClipboardLayout.guideIconSize)
                .foregroundStyle(AppColor.keyboardAccent)
            Text("Tick the texts you want to keep, then tap Done. Untick a pinned text to unpin it.")
                .textStyle(KeyboardTextStyle.cardLabel)
                .foregroundStyle(AppColor.keyboardGlassText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, ClipboardLayout.guidePadding)
        .padding(.vertical, ClipboardLayout.guideVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: ClipboardLayout.guideCornerRadius, style: .continuous)
                .fill(AppColor.keyboardAccentSoft)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("keyboard.clipboard.pinGuide")
    }

    // MARK: Cards

    @ViewBuilder
    private var content: some View {
        let items = history.visibleItems
        if items.isEmpty {
            ClipboardEmptyCard()
                .transition(.opacity)
        } else {
            // A staggered layout: each card goes to the shorter column, newest first.
            let columns = Self.staggered(items)
            HStack(alignment: .top, spacing: PanelLayout.cardSpacing) {
                column(columns.left)
                column(columns.right)
            }
        }
    }

    private func column(_ items: [ClipboardItem]) -> some View {
        VStack(spacing: PanelLayout.cardSpacing) {
            ForEach(items) { item in
                ClipboardCard(
                    item: item,
                    showsMenu: menuItemID == item.id,
                    selection: pinSelection.map { $0.contains(item.id) },
                    onTap: { tap(item) },
                    onLongPress: {
                        guard !isSelecting else { return }
                        controller.clipboardMenuFeedback()
                        menuItemID = item.id
                    }
                )
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// Splits the texts into two columns of about the same height. A card's height is guessed
    /// from its text: about 20 characters a line, at most `ClipboardLayout.textLines` lines.
    static func staggered(_ items: [ClipboardItem]) -> (left: [ClipboardItem], right: [ClipboardItem]) {
        var left: [ClipboardItem] = []
        var right: [ClipboardItem] = []
        var leftHeight = 0.0
        var rightHeight = 0.0
        for item in items {
            let lines = item.text.split(separator: "\n", omittingEmptySubsequences: false)
                .reduce(0.0) { $0 + max(1, (Double($1.count) / 20).rounded(.up)) }
            let height = 1.6 + min(lines, Double(ClipboardLayout.textLines))
            if leftHeight <= rightHeight {
                left.append(item)
                leftHeight += height
            } else {
                right.append(item)
                rightHeight += height
            }
        }
        return (left, right)
    }

    // MARK: Actions

    private func tap(_ item: ClipboardItem) {
        if var selection = pinSelection {
            controller.clipboardMenuFeedback()
            if selection.contains(item.id) {
                selection.remove(item.id)
            } else {
                selection.insert(item.id)
            }
            pinSelection = selection
        } else if menuItemID != nil {
            closeMenu()
        } else {
            controller.pasteClip(item)
        }
    }

    /// Starts selecting, with the pinned texts already ticked.
    private func startSelecting() {
        closeMenu()
        controller.clipboardMenuFeedback()
        pinSelection = Set(history.items.filter(\.isPinned).map(\.id))
    }

    private func closeMenu() {
        menuItemID = nil
    }
}

/// One copied text on a glass card. While its menu is open it lifts a little and tells the
/// panel where it is (`ClipboardMenuAnchorKey`), so the menu can open just below it. While
/// selecting, it shows a round tick instead of the pin.
private struct ClipboardCard: View {
    let item: ClipboardItem
    let showsMenu: Bool
    /// nil when not selecting; otherwise whether this card is ticked.
    let selection: Bool?
    let onTap: @MainActor () -> Void
    let onLongPress: @MainActor () -> Void

    private var isHighlighted: Bool {
        showsMenu || selection == true
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Text(verbatim: item.text)
                .textStyle(KeyboardTextStyle.clipText)
                .foregroundStyle(AppColor.keyboardGlassText)
                .multilineTextAlignment(.leading)
                .lineLimit(ClipboardLayout.textLines)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, badgeSpace)
                .padding(ClipboardLayout.cardPadding)
            if let selection {
                SelectionTick(isSelected: selection)
                    .padding(ClipboardLayout.tickInset)
                    .transition(.scale.combined(with: .opacity))
            } else if item.isPinned {
                KeyboardIconView(.pinFilled, size: ClipboardLayout.pinBadgeSize)
                    .foregroundStyle(AppColor.keyboardAccent)
                    .padding(ClipboardLayout.pinBadgeInset)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(minHeight: ClipboardLayout.cardMinHeight)
        .keyboardGlass(in: PanelShape.card)
        .overlay {
            if isHighlighted {
                PanelShape.card.strokeBorder(AppColor.keyboardAccent, lineWidth: 1.5)
            }
        }
        .contentShape(PanelShape.card)
        .scaleEffect(showsMenu ? 1.03 : 1)
        .anchorPreference(key: ClipboardMenuAnchorKey.self, value: .bounds) { showsMenu ? $0 : nil }
        .onTapGesture(perform: onTap)
        .onLongPressGesture(minimumDuration: 0.35, perform: onLongPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: item.text))
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(selection == true ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("keyboard.clipboard.item")
    }

    private var badgeSpace: CGFloat {
        if selection != nil { return ClipboardLayout.tickSpace }
        return item.isPinned ? ClipboardLayout.pinBadgeSpace : 0
    }

    private var accessibilityValue: Text {
        switch selection {
        case true?: Text("Selected")
        case false?: Text("Not selected")
        case nil: item.isPinned ? Text("Pinned") : Text("")
        }
    }
}

/// The round tick of a card while selecting: an empty ring, or a blue circle with a tick.
private struct SelectionTick: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(AppColor.keyboardGlassMutedIcon, lineWidth: 1.5)
                .opacity(isSelected ? 0 : 1)
            Circle()
                .fill(AppColor.keyboardAccent)
                .scaleEffect(isSelected ? 1 : 0.4)
                .opacity(isSelected ? 1 : 0)
            KeyboardIconView(.checkmark, size: ClipboardLayout.tickIconSize)
                .foregroundStyle(AppColor.keyboardAccentText)
                .scaleEffect(isSelected ? 1 : 0.4)
                .opacity(isSelected ? 1 : 0)
        }
        .frame(width: ClipboardLayout.tickSize, height: ClipboardLayout.tickSize)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
    }
}

/// Where the card with the open menu is.
private struct ClipboardMenuAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// The small menu under a long-pressed card: Pin (or Unpin) and Delete, one per row.
private struct ClipboardMenuPopup: View {
    let isPinned: Bool
    let onPin: @MainActor () -> Void
    let onDelete: @MainActor () -> Void

    static let width: CGFloat = 176.keyboardScaled
    static let rowHeight: CGFloat = 44.keyboardScaled
    static let inset: CGFloat = 6.keyboardScaled
    static var height: CGFloat { rowHeight * 2 + 1 + inset * 2 }

    /// Just below the card, or above it when there is no room below; always inside the panel.
    static func center(below card: CGRect, in size: CGSize) -> CGPoint {
        let gap = 6.keyboardScaled
        let margin = 8.keyboardScaled
        let x = min(max(card.midX, width / 2 + margin), size.width - width / 2 - margin)
        var y = card.maxY + gap + height / 2
        if y + height / 2 > size.height - margin {
            y = card.minY - gap - height / 2
        }
        y = min(max(y, height / 2 + margin), size.height - height / 2 - margin)
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        VStack(spacing: 0) {
            ClipboardMenuRow(
                icon: isPinned ? .pinFilled : .pin,
                title: isPinned ? "Unpin" : "Pin",
                color: AppColor.keyboardGlassText,
                tint: AppColor.keyboardAccent,
                identifier: "keyboard.clipboard.pin",
                action: onPin
            )
            ClipboardMenuDivider()
            ClipboardMenuRow(
                icon: .trash,
                title: "Delete",
                color: AppColor.keyboardDanger,
                tint: AppColor.keyboardDanger,
                identifier: "keyboard.clipboard.delete",
                action: onDelete
            )
        }
        .padding(Self.inset)
        .frame(width: Self.width)
        .clipboardGlassSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.clipboard.menu")
    }
}

private struct ClipboardMenuRow: View {
    let icon: KeyboardIcon
    let title: LocalizedStringKey
    let color: Color
    /// The colour of the icon and the soft circle behind it.
    let tint: Color
    let identifier: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: ClipboardLayout.menuIconToText) {
                KeyboardIconView(icon, size: ClipboardLayout.menuIconSize)
                    .foregroundStyle(tint)
                    .frame(width: ClipboardLayout.menuIconCircle, height: ClipboardLayout.menuIconCircle)
                    .background(Circle().fill(tint.opacity(0.14)))
                Text(title)
                    .textStyle(KeyboardTextStyle.languageButton)
                    .foregroundStyle(color)
                    .singleLineLabel()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, ClipboardLayout.menuRowPadding)
            .frame(height: ClipboardMenuPopup.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(ClipboardMenuRowStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// A row lights up softly while it is pressed.
private struct ClipboardMenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: ClipboardLayout.menuRowRadius, style: .continuous)
                    .fill(AppColor.keyboardGlassDivider.opacity(configuration.isPressed ? 1 : 0))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct ClipboardMenuDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppColor.keyboardGlassDivider)
            .frame(height: 1)
            .padding(.horizontal, ClipboardLayout.menuRowPadding)
    }
}

/// "Clear all texts?" over the whole dimmed keyboard, with Cancel and Clear All. `KeyboardView`
/// shows it, so the dimming covers the keyboard's top edge and bottom row too.
struct ClipboardClearDialog: View {
    /// The keyboard's top corner radius, so the dimming has the keyboard's shape.
    let topCornerRadius: CGFloat
    let onCancel: @MainActor () -> Void
    let onClear: @MainActor () -> Void

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: topCornerRadius,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: topCornerRadius,
                style: .continuous
            )
            .fill(AppColor.keyboardScrim)
            .contentShape(Rectangle())
            .onTapGesture(perform: onCancel)
            VStack(spacing: ClipboardLayout.dialogSpacing) {
                Text("Clear all texts?")
                    .textStyle(KeyboardTextStyle.listTitle)
                    .foregroundStyle(AppColor.keyboardGlassText)
                Text("Every copied text will be removed. Pinned texts stay.")
                    .textStyle(KeyboardTextStyle.cardLabel)
                    .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: ClipboardLayout.dialogButtonSpacing) {
                    dialogButton("Cancel", fill: AppColor.keyboardGlassDivider, color: AppColor.keyboardGlassText,
                                 identifier: "keyboard.clipboard.clearCancel", action: onCancel)
                    dialogButton("Clear All", fill: AppColor.keyboardDanger, color: .white,
                                 identifier: "keyboard.clipboard.clearConfirm", action: onClear)
                }
                .padding(.top, ClipboardLayout.dialogButtonsTop)
            }
            .padding(ClipboardLayout.dialogPadding)
            .frame(width: ClipboardLayout.dialogWidth)
            .background(ClipboardLayout.dialogShape.fill(AppColor.keyboardMenu))
            .overlay(ClipboardLayout.dialogShape.stroke(AppColor.keyboardPopupBorder, lineWidth: 0.5))
            .shadow(color: AppColor.keyboardPopupShadow, radius: 18, y: 6)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("keyboard.clipboard.clearDialog")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dialogButton(
        _ title: LocalizedStringKey,
        fill: Color,
        color: Color,
        identifier: String,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .textStyle(KeyboardTextStyle.chip)
                .foregroundStyle(color)
                .singleLineLabel(minimumScale: 0.8)
                .frame(maxWidth: .infinity)
                .frame(height: ClipboardLayout.dialogButtonHeight)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// Shown while nothing was copied in the last 30 minutes and nothing is pinned.
private struct ClipboardEmptyCard: View {
    var body: some View {
        VStack(spacing: ClipboardLayout.emptySpacing) {
            KeyboardIconView(.clipboard, size: ClipboardLayout.emptyIconSize)
                .foregroundStyle(AppColor.keyboardGlassMutedIcon)
            Text("Nothing copied yet")
                .textStyle(KeyboardTextStyle.listTitle)
                .foregroundStyle(AppColor.keyboardGlassText)
            Text("Texts you copy stay here for 30 minutes. Pin the ones you want to keep.")
                .textStyle(KeyboardTextStyle.cardLabel)
                .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PanelLayout.cardPadding)
        .frame(maxWidth: .infinity)
        .frame(minHeight: ClipboardLayout.emptyMinHeight)
        .keyboardGlass(in: PanelShape.card)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("keyboard.clipboard.empty")
    }
}

private extension View {
    /// The card menu's frosted glass: a blur of the cards behind it, a light tint, and the
    /// keyboard's bright glass rim, floating on a soft shadow.
    func clipboardGlassSurface() -> some View {
        background {
            ClipboardLayout.menuShape
                .fill(.ultraThinMaterial)
                .overlay(ClipboardLayout.menuShape.fill(AppColor.keyboardMenuGlass))
        }
        .keyboardGlass(in: ClipboardLayout.menuShape, fill: .clear)
        .shadow(color: AppColor.keyboardPopupShadow.opacity(0.7), radius: 22, y: 10)
        .shadow(color: AppColor.keyboardPopupShadow.opacity(0.4), radius: 3, y: 1)
    }
}

/// Sizes of the Clipboard panel, in the same 402 pt keyboard scale as `PanelLayout`.
enum ClipboardLayout {
    static let spring = Animation.spring(response: 0.32, dampingFraction: 0.86)

    static let pinIconSize: CGFloat = 18 // design pt
    static let doneIconSize: CGFloat = 15 // design pt
    static let doneIconToText: CGFloat = 6.keyboardScaled
    static let headerToSection: CGFloat = 12.keyboardScaled
    static let sectionInset: CGFloat = 14.keyboardScaled
    static let sectionHeight: CGFloat = 24.keyboardScaled
    static let clearPadding: CGFloat = 4.keyboardScaled
    static let sectionToCards: CGFloat = 8.keyboardScaled

    static let guideSpacing: CGFloat = 8.keyboardScaled
    static let guideIconSize: CGFloat = 15 // design pt
    static let guidePadding: CGFloat = 12.keyboardScaled
    static let guideVerticalPadding: CGFloat = 8.keyboardScaled
    static let guideCornerRadius: CGFloat = 12.keyboardScaled

    static let cardPadding: CGFloat = 12.keyboardScaled
    static let cardMinHeight: CGFloat = 48.keyboardScaled
    static let textLines = 4
    static let pinBadgeSize: CGFloat = 13 // design pt
    static let pinBadgeInset: CGFloat = 8.keyboardScaled
    static let pinBadgeSpace: CGFloat = 10.keyboardScaled
    static let tickSize: CGFloat = 22.keyboardScaled
    static let tickIconSize: CGFloat = 11 // design pt
    static let tickInset: CGFloat = 8.keyboardScaled
    static let tickSpace: CGFloat = 20.keyboardScaled

    static var menuShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14.keyboardScaled, style: .continuous)
    }
    static let menuRowPadding: CGFloat = 14.keyboardScaled
    static let menuIconSize: CGFloat = 18 // design pt
    static let menuIconToText: CGFloat = 10.keyboardScaled
    static let menuIconCircle: CGFloat = 30.keyboardScaled
    static let menuRowRadius: CGFloat = 12.keyboardScaled

    static var dialogShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 26.keyboardScaled, style: .continuous)
    }
    static let dialogWidth: CGFloat = 290.keyboardScaled
    static let dialogPadding: CGFloat = 20.keyboardScaled
    static let dialogSpacing: CGFloat = 6.keyboardScaled
    static let dialogButtonsTop: CGFloat = 10.keyboardScaled
    static let dialogButtonSpacing: CGFloat = 10.keyboardScaled
    static let dialogButtonHeight: CGFloat = 40.keyboardScaled

    static let emptySpacing: CGFloat = 6.keyboardScaled
    static let emptyIconSize: CGFloat = 26 // design pt
    static let emptyMinHeight: CGFloat = 150.keyboardScaled
}
