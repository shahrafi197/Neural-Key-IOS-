import SwiftUI

/// The row above the keys while nothing is typed (Figma › Keyboard/Default › Main Action Bar):
/// Improve (`ImproveMorphButton`, shared with the suggestions row and placed before this view),
/// then Translate, the language globe and Clipboard, and Settings at the trailing edge.
/// The buttons come from `KeyboardToolbarItem`; taps go to `KeyboardController.perform(_:)`.
struct KeyboardToolbar: View {
    let controller: KeyboardController
    /// Shared with the suggestions row, so Settings morphs into its Close button when typing
    /// starts (and back when the row is closed).
    let namespace: Namespace.ID

    var body: some View {
        HStack(spacing: PanelLayout.toolbarSpacing) {
            ForEach(KeyboardToolbarItem.leading.filter { $0 != .improve }) { item in
                button(item)
            }
            Spacer(minLength: 0)
            if let notice = controller.banner {
                KeyboardNoticeChip(notice: notice, action: controller.performBannerAction)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            ForEach(KeyboardToolbarItem.trailing) { item in
                button(item)
            }
        }
        .padding(.leading, PanelLayout.toolbarSpacing)
        .padding(.trailing, PanelLayout.edgeInset)
        .frame(maxHeight: .infinity)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: controller.banner)
    }

    @ViewBuilder
    private func button(_ item: KeyboardToolbarItem) -> some View {
        if item == .language {
            languageButton(item)
        } else {
            ToolbarCircleButton(
                icon: item.icon,
                iconSize: item.iconSize,
                style: item.isAccent ? .accent : .glass(iconColor: AppColor.keyboardToolbarIcon),
                label: item.title,
                identifier: item.accessibilityIdentifier
            ) {
                controller.perform(item)
            }
            .modifier(TopRowMatch(slot: item == .settings ? .trailing : nil, namespace: namespace))
        }
    }

    /// The globe: a tap moves to the next language the user turned on, a hold lists them.
    /// Its value is the language the keyboard types in now.
    private func languageButton(_ item: KeyboardToolbarItem) -> some View {
        KeyboardIconView(image: item.icon.image, size: item.iconSize)
            .foregroundStyle(AppColor.keyboardToolbarIcon)
            .frame(width: PanelLayout.circle, height: PanelLayout.circle)
            .keyboardGlass(in: Circle())
            .contentShape(Circle())
            .onTapGesture { controller.perform(item) }
            .onLongPressGesture(minimumDuration: 0.4) { controller.openKeyboardLanguages() }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(item.title))
            .accessibilityValue(Text(verbatim: controller.configuration.language.nativeName))
            .accessibilityAction { controller.perform(item) }
            .accessibilityAction(named: Text("Languages")) { controller.openKeyboardLanguages() }
            .accessibilityIdentifier(item.accessibilityIdentifier)
    }
}

/// Improve, first in the top row: the wide "Improve" capsule of the toolbar folds from right to
/// left into the round button of the suggestions row when typing starts (its name fades), and
/// unfolds from left to right when the row is closed. One view, so its width animates.
struct ImproveMorphButton: View {
    let controller: KeyboardController
    let isExpanded: Bool

    var body: some View {
        let item = KeyboardToolbarItem.improve
        let language = controller.configuration.language
        let title = Text(verbatim: RewriteTone.improve.title(in: language))
        Button {
            controller.perform(item)
        } label: {
            HStack(spacing: isExpanded ? PanelLayout.improveIconToText : 0) {
                KeyboardIconView(image: item.icon.image, size: item.iconSize)
                if isExpanded {
                    title
                        .tallScriptRoom(for: KeyboardTextStyle.toolbarImprove, locale: language.locale)
                        .textStyle(KeyboardTextStyle.toolbarImprove)
                        .singleLineLabel()
                        .transition(.opacity)
                }
            }
            .foregroundStyle(AppColor.keyboardAccentText)
            .padding(.horizontal, isExpanded ? PanelLayout.improvePadding : 0)
            .frame(
                minWidth: isExpanded ? PanelLayout.improveWidth : PanelLayout.circle,
                minHeight: PanelLayout.circle,
                maxHeight: PanelLayout.circle
            )
            .background(Capsule().fill(AppColor.keyboardAccent))
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(isExpanded ? item.accessibilityIdentifier : "keyboard.suggestions.improve")
    }
}

/// The buttons the toolbar and the suggestions row share, matched so one morphs into the other.
enum TopRowSlot: Hashable {
    /// Settings in the toolbar, Close in the suggestions row.
    case trailing
}

/// Matches a button to its partner in the other row, or does nothing when it has none.
struct TopRowMatch: ViewModifier {
    let slot: TopRowSlot?
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if let slot {
            content.matchedGeometryEffect(id: slot, in: namespace)
        } else {
            content
        }
    }
}

/// A 36 pt round button with one icon: blue for the AI features, glass for the others.
struct ToolbarCircleButton: View {
    enum Style {
        case accent
        case glass(iconColor: Color)
    }

    let icon: KeyboardIcon
    var iconSize = CGSize(width: 19, height: 19)
    var style: Style = .glass(iconColor: AppColor.keyboardGlassBackIcon)
    var diameter: CGFloat = 36
    let label: LocalizedStringKey
    let identifier: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            KeyboardIconView(image: icon.image, size: iconSize)
                .foregroundStyle(iconColor)
                .frame(width: diameter.keyboardScaled, height: diameter.keyboardScaled)
                .modifier(CircleFill(style: style))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    private var iconColor: Color {
        switch style {
        case .accent: AppColor.keyboardAccentText
        case .glass(let color): color
        }
    }

    private struct CircleFill: ViewModifier {
        let style: Style

        func body(content: Content) -> some View {
            switch style {
            case .accent:
                content.background(Circle().fill(AppColor.keyboardAccent))
            case .glass:
                content.keyboardGlass(in: Circle())
            }
        }
    }
}

