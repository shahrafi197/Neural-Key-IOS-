import SwiftUI

struct KeyboardView: View {
    let controller: KeyboardController

    @Namespace private var topRow

    private var isPhonePad: Bool {
        controller.configuration.type == .phonePad
    }

    var body: some View {
        keyboardContent
        .background(panel)
        .overlay {
            if controller.isConfirmingClipboardClear {
                ClipboardClearDialog(
                    topCornerRadius: KeyboardMetrics.panelTopCornerRadius,
                    onCancel: controller.cancelClearClipboard,
                    onClear: controller.clearClipboard
                )
                .transition(.opacity)
            }
        }
        .overlay {
            if controller.isOutOfRewrites {
                RewritesEmptyDialog(
                    topCornerRadius: KeyboardMetrics.panelTopCornerRadius,
                    onNotNow: controller.dismissOutOfRewrites,
                    onGetMore: controller.getMoreRewrites
                )
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: controller.isConfirmingClipboardClear)
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: controller.isOutOfRewrites)
        .overlay(alignment: .topLeading) {
            if controller.showsLanguageTip, controller.showsToolbar, controller.panel == nil, !isPhonePad,
               controller.layer != .numberPad {
                LanguageTip(languages: controller.languages, onDismiss: controller.dismissLanguageTip)
                    .padding(.top, controller.vertical.toolbarTop + PanelLayout.circle + 6.keyboardScaled)
                    .padding(.leading, LanguageTip.leading)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: controller.showsLanguageTip)
#if DEBUG
        .overlay(alignment: .topLeading) {
            // For UI tests: which appearance the keyboard shows ("Dark" or "Light").
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("keyboard.appearance")
                .accessibilityValue(controller.isDarkAppearance ? "Dark" : "Light")
        }
        .overlay(alignment: .topTrailing) {
            // For UI tests: what the word suggestions have loaded, and how often the keyboard
            // started (a restart means iOS stopped it, e.g. for memory).
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement()
                .accessibilityIdentifier("keyboard.prediction")
                .accessibilityValue(controller.predictionStatus)
        }
#endif
        .ignoresSafeArea()
        .environment(\.colorScheme, controller.isDarkAppearance ? .dark : .light)
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The keys, or the open panel, under the strip.
    private var keyboardContent: some View {
        VStack(spacing: 0) {
            if let panel = controller.panel {
                Group {
                    switch panel {
                    case .improve:
                        ImprovePanel(controller: controller)
                    case .improveLanguages:
                        PanelLanguageList(controller: controller, identifier: "keyboard.improve.languages")
                    case .translate:
                        TranslatePanel(controller: controller)
                    case .translateLanguages:
                        PanelLanguageList(controller: controller, identifier: "keyboard.translate.languages")
                    case .clipboard:
                        ClipboardPanel(controller: controller)
                    case .emoji:
                        EmojiPanel(controller: controller)
                    case .keyboardLanguages:
                        KeyboardLanguagePanel(controller: controller)
                    }
                }
                .frame(height: panelHeight)
                .transition(.opacity)
                if controller.configuration.placement != .systemKeyboard {
                    bottomArea
                }
            } else if controller.layer == .numberPad {
                // No toolbar or suggestions above the number pad.
                Color.clear.frame(height: KeyboardMetrics.compactTopInset - controller.vertical.rowSpacing / 2)
                NumberPadView(controller: controller)
                bottomArea
            } else {
                topArea
                rows
                bottomArea
            }
        }
        .animation(.easeInOut(duration: 0.2), value: controller.panel)
        .frame(maxWidth: .infinity)
        .frame(height: controller.height)
    }

    @ViewBuilder
    private var topArea: some View {
        if isPhonePad {
            Color.clear.frame(height: KeyboardMetrics.phoneTopInset - KeyboardMetrics.phoneRowSpacing / 2)
        } else if controller.configuration.showsSuggestions {
            Group {
                if controller.emojiSearch != nil {
                    EmojiSearchBar(controller: controller)
                        .transition(.opacity)
                } else {
                    HStack(spacing: 0) {
                        ImproveMorphButton(controller: controller, isExpanded: controller.showsToolbar)
                            .padding(.leading, controller.showsToolbar ? PanelLayout.edgeInset : PanelLayout.headerLeading)
                        ZStack {
                            if controller.showsToolbar {
                                KeyboardToolbar(controller: controller, namespace: topRow)
                                    .transition(.opacity)
                            } else {
                                SuggestionBar(controller: controller, namespace: topRow)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .transition(.opacity)
                }
            }
            // The buttons sit at the design's place in the row, whichever bar is showing.
            // Typing turns the toolbar into the suggestions row (and Close turns it back) with a
            // short morph: Improve folds from right to left into its round button (and unfolds
            // from left to right), Settings becomes Close, and the other buttons and the
            // suggestions fade.
            .animation(KeyboardMetrics.topRowMorph, value: controller.showsToolbar)
            .frame(height: PanelLayout.circle)
            .modifier(ToolbarScale(
                scale: controller.isLandscape ? KeyboardMetrics.landscapeToolbarScale : 1,
                width: controller.keyboardWidth
            ))
            .padding(.top, controller.vertical.toolbarTop)
            .frame(height: controller.vertical.suggestionBarHeight - controller.vertical.rowSpacing / 2, alignment: .top)
        } else {
            Color.clear.frame(height: KeyboardMetrics.compactTopInset - controller.vertical.rowSpacing / 2)
        }
    }

    /// As a system keyboard there is nothing below the last row (iOS draws its own strip), so,
    /// like the native keyboard, that row's keys take touches all the way to the bottom edge.
    private var extendsLastRowToBottom: Bool {
        !isPhonePad && controller.configuration.placement == .systemKeyboard
    }

    /// Every key's touch area covers half of each gap around it, the side margins and, for the
    /// outer rows, the space up to the suggestion bar or down to the bottom edge, so a tap
    /// anywhere on the keyboard reaches the nearest key, as on iOS.
    private var rows: some View {
        let rowHeight = isPhonePad ? KeyboardMetrics.phoneRowHeight : controller.vertical.rowHeight
        let spacing = isPhonePad ? KeyboardMetrics.phoneRowSpacing : controller.vertical.rowSpacing
        let rows = controller.rows
        let bottomFill = KeyboardMetrics.bottomHeight(for: controller.configuration, landscape: controller.isLandscape) - spacing / 2
        // The top row's bubble stays inside the keyboard (iOS cuts off anything above it): it
        // rises at most to the keyboard's top edge, less a little for its shadow.
        let spaceAboveTopRow = isPhonePad
            ? KeyboardMetrics.phoneTopInset
            : (controller.configuration.showsSuggestions ? controller.vertical.suggestionBarHeight : KeyboardMetrics.compactTopInset)
        let topRowRise = min(KeyboardMetrics.popupExtraHeight, max(spaceAboveTopRow - 3, KeyboardMetrics.popupNeckHeight + 24))
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let isLastRow = index == rows.count - 1
                KeyboardRowView(
                    row: row,
                    rowHeight: rowHeight,
                    topHitInset: spacing / 2,
                    bottomHitInset: spacing / 2 + (isLastRow && extendsLastRowToBottom ? bottomFill : 0),
                    popupRise: index == 0 ? topRowRise : KeyboardMetrics.popupExtraHeight,
                    width: controller.keyboardWidth,
                    controller: controller
                )
            }
        }
    }

    @ViewBuilder
    private var bottomArea: some View {
        if extendsLastRowToBottom {
            EmptyView()
        } else if isPhonePad {
            Color.clear.frame(height: KeyboardMetrics.phoneBottomHeight - KeyboardMetrics.phoneRowSpacing / 2)
        } else {
            ZStack(alignment: .topLeading) {
                Color.clear
                if controller.configuration.showsSystemRow {
                    systemIcon(.keyboardMic, label: "dictation", identifier: "keyboard.dictation", centerX: controller.keyboardWidth - KeyboardMetrics.micCenterInset, action: .dictation)
                }
            }
            .frame(height: KeyboardMetrics.bottomHeight(for: controller.configuration) - KeyboardMetrics.rowSpacing / 2)
        }
    }

    private func systemIcon(
        _ icon: AppIcon,
        label: String,
        identifier: String,
        centerX: CGFloat,
        action: KeyboardAction
    ) -> some View {
        Button {
            controller.perform(action)
        } label: {
            Image(icon)
                .resizable()
                .frame(width: KeyboardMetrics.systemIconSize, height: KeyboardMetrics.systemIconSize)
                .foregroundStyle(AppColor.keyboardSystemIcon)
                .frame(width: KeyboardMetrics.systemIconSize * 1.8, height: KeyboardMetrics.systemIconSize * 1.8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
        .position(x: centerX, y: KeyboardMetrics.systemIconCenterOffset - KeyboardMetrics.rowSpacing / 2)
    }

    /// The panel takes the place of the suggestion row and the keys (and, in a system keyboard,
    /// the small inset below them).
    private var panelHeight: CGFloat {
        let total = controller.height
        return controller.configuration.placement == .systemKeyboard ? total : total - KeyboardMetrics.bottomAreaHeight
    }

    private var panelColor: Color {
        isPhonePad ? AppColor.keyboardPhonePanel : AppColor.keyboardPanel
    }

    /// In-app the keyboard draws the design's panel. As a system keyboard it draws none: iOS
    /// supplies the keyboard's background (Liquid Glass on iOS 26), exactly as for its own keyboard,
    /// so the keys sit straight on it with no second panel, border or seam.
    @ViewBuilder
    private var panel: some View {
        if controller.configuration.placement == .systemKeyboard {
            // Not fully clear: iOS doesn't deliver touches to fully transparent parts of a keyboard
            // extension, which would make the gaps between keys dead. A 1% tint is invisible on
            // the glass but keeps every gap touchable. Tinted in the glass's own colour: a white
            // tint lifted the dark background from the iPhone keyboard's 23 to 25.
            AppColor.keyboardTouchTint.opacity(0.01)
        } else {
            designPanel
        }
    }

    private var designPanel: some View {
        let topRadius = KeyboardMetrics.panelTopCornerRadius
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: topRadius,
            style: .continuous
        )
        return shape
            .fill(panelColor)
            .overlay {
                if !isPhonePad {
                    ZStack {
                        // The design's inner shadow: a 1 pt white highlight along the top edge.
                        shape
                            .stroke(AppColor.keyboardPanelHighlight, lineWidth: 2)
                            .blur(radius: 1)
                            .offset(y: 1)
                            .mask(shape)
                        shape.stroke(AppColor.keyboardPanelBorder, lineWidth: 1)
                    }
                    // Run the edge past the bottom so only the top and sides are drawn: the
                    // panel's bottom meets the screen edge, which has no border.
                    .padding(.bottom, -topRadius)
                }
            }
            .clipped()
    }
}

private struct KeyboardRowView: View {
    let row: KeyboardRow
    let rowHeight: CGFloat
    let topHitInset: CGFloat
    let bottomHitInset: CGFloat
    let popupRise: CGFloat
    /// The width to fill, in points.
    let width: CGFloat
    let controller: KeyboardController

    /// Between a held key's bubble and the keyboard's edge.
    private static let bubbleMargin: CGFloat = 3

    var body: some View {
        let layout = RowGeometry(row: row, width: width)
        HStack(spacing: 0) {
            ForEach(Array(row.keys.enumerated()), id: \.element.id) { index, key in
                let isFirst = index == 0
                let isLast = index == row.keys.count - 1
                let previousGap = isFirst ? layout.leading : layout.gaps[index - 1] / 2
                let nextGap = isLast ? layout.trailing : layout.gaps[index] / 2
                KeyboardKeyView(
                    key: key,
                    size: CGSize(width: layout.widths[index], height: rowHeight),
                    edge: isFirst ? .leading : (isLast ? .trailing : .none),
                    expandsAlternatesLeading: layout.center(at: index) > width / 2,
                    leadingRoom: layout.center(at: index) - layout.widths[index] / 2 - Self.bubbleMargin,
                    trailingRoom: width - layout.center(at: index) - layout.widths[index] / 2 - Self.bubbleMargin,
                    hitInsets: EdgeInsets(
                        top: topHitInset,
                        leading: previousGap,
                        bottom: bottomHitInset,
                        trailing: nextGap
                    ),
                    popupRise: popupRise,
                    controller: controller
                )
            }
        }
        // Never wider than the keyboard: a wider row would widen the whole keyboard and push
        // the toolbar's end buttons past iOS's edges.
        .frame(width: width)
        .zIndex(1)
    }
}

/// Where a row's keys go across `width` points. The design is 402 pt wide; on a wider keyboard
/// (landscape) the keys widen and the gaps keep their size, as on the native keyboard. Rows with
/// shift, delete, 123 or space give the extra width to those keys so they reach both edges;
/// rows of letters only are centred.
struct RowGeometry {
    let widths: [CGFloat]
    let gaps: [CGFloat]
    let leading: CGFloat
    let trailing: CGFloat

    init(row: KeyboardRow, width: CGFloat) {
        let unit = AppScale.keyboardFactor
        // The letter keys' scale: the top letter row (4 + 10 keys of 34 + 9 gaps of 6 + 4) fills.
        let keyScale = max(unit, (width - 62 * unit) / 340)
        let isWide = width > KeyboardLayout.designWidth * unit + 1
        // Wider than the design (landscape): every letter key as wide as q..p, like native.
        var widths = row.keys.map { key in
            (isWide && key.style == .character && key.width < 36 ? row.letterWidth : key.width) * keyScale
        }
        let gaps = row.keys.map { $0.gapAfter * unit }
        let designTrailing = max(KeyboardLayout.designWidth - row.leadingInset
            - row.keys.reduce(0) { $0 + $1.width + $1.gapAfter }, 0)
        let content = widths.reduce(0, +) + gaps.reduce(0, +)
        let stretchy = row.keys.indices.filter { row.keys[$0].style != .character }
        var leading = row.leadingInset * unit
        if !stretchy.isEmpty, designTrailing <= row.leadingInset + 0.5 {
            // Full-width row: the function keys take what is left, or give up what is too
            // much (the bottom row's keys outgrow the width when every key widens), so the row
            // always ends exactly at both edges and never pushes the keyboard wider than iOS's view.
            // Same margin both sides.
            let extra = width - 2 * leading - content
            let total = stretchy.reduce(0) { $0 + widths[$1] }
            if total > 0 {
                for index in stretchy {
                    widths[index] = max(widths[index] + extra * widths[index] / total, widths[index] * 0.5)
                }
            }
        } else {
            leading = max((width - content) / 2, 0)
        }
        self.widths = widths
        self.gaps = gaps
        self.leading = leading
        self.trailing = max(width - leading - widths.reduce(0, +) - gaps.reduce(0, +), 0)
    }

    func center(at index: Int) -> CGFloat {
        leading + (0..<index).reduce(0) { $0 + widths[$1] + gaps[$1] } + widths[index] / 2
    }
}

/// Draws the top row smaller (landscape) while its ends stay at the keyboard's edges: it is laid
/// out on a wider row and scaled down to the keyboard's width, so buttons, text and gaps shrink
/// together and taps still land where they are drawn.
private struct ToolbarScale: ViewModifier {
    let scale: CGFloat
    let width: CGFloat

    func body(content: Content) -> some View {
        if scale == 1 {
            content
        } else {
            content
                .frame(width: width / scale, height: PanelLayout.circle)
                .scaleEffect(scale)
                .frame(width: width, height: PanelLayout.circle * scale)
        }
    }
}

private struct SuggestionBar: View {
    let controller: KeyboardController
    let namespace: Namespace.ID

    var body: some View {
        // Improve comes first, outside this row (`ImproveMorphButton`).
        HStack(spacing: 0) {
            ForEach(0..<SuggestionProvider.slotCount, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(AppColor.keyboardDivider)
                        .frame(width: 1, height: KeyboardMetrics.suggestionDividerHeight)
                }
                slot(at: index)
            }
            ToolbarCircleButton(
                icon: .close,
                iconSize: CGSize(width: 9.7, height: 9.7),
                label: "Close",
                identifier: "keyboard.suggestions.close",
                action: controller.dismissSuggestions
            )
            .matchedGeometryEffect(id: TopRowSlot.trailing, in: namespace)
        }
        .padding(.trailing, PanelLayout.headerLeading)
    }

    private func slot(at index: Int) -> some View {
        let suggestion = index < controller.suggestions.count ? controller.suggestions[index] : nil
        return Button {
            if let suggestion {
                controller.select(suggestion)
            }
        } label: {
            Text(suggestion?.displayText ?? "")
                .font(.system(size: KeyboardMetrics.suggestionFontSize))
                .foregroundStyle(AppColor.keyboardSuggestion)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(SuggestionButtonStyle())
        .disabled(suggestion == nil)
        .accessibilityIdentifier("keyboard.suggestion.\(index)")
    }
}

/// A suggestion lights up under the finger like the iPhone's: a soft round patch in the key
/// colour behind the word, which fades out after the tap.
private struct SuggestionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Capsule()
                    .fill(AppColor.keyboardSuggestionPressed)
                    .padding(.horizontal, 2.keyboardScaled)
                    .opacity(configuration.isPressed ? 1 : 0)
                    .animation(configuration.isPressed ? nil : .easeOut(duration: 0.25), value: configuration.isPressed)
            )
    }
}
