import SwiftUI
import UIKit

/// Home › Keyboard Languages: every language the Neural Key keyboard types in (English,
/// Deutsch, Français, Español…), each with a switch. The ones turned on are the keyboard's: its
/// globe button moves between them, and their word suggestions download. English is always on;
/// the phone's region's language comes first.
struct KeyboardsSelectionView: View {
    let onDone: @MainActor () -> Void

    @Environment(\.locale) private var locale
    @State private var enabled = KeyboardLanguages.enabled

    /// The app language's keyboard, then English, then the region's, then the rest in order.
    private var keyboards: [KeyboardLanguage] {
        let region = AppLanguage.forRegion(AppLanguage.deviceRegion)
            .flatMap { KeyboardLanguage(languageCode: $0.localizationCode) }
        let appLanguage = locale.language.languageCode.flatMap { KeyboardLanguage(languageCode: $0.identifier) }
        var first: [KeyboardLanguage] = []
        for language in [appLanguage, .english, region].compactMap({ $0 }) where !first.contains(language) {
            first.append(language)
        }
        return first + KeyboardLanguage.allCases.filter { !first.contains($0) }
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                header
                    .pageColumn()
                    .padding(
                        .top,
                        AppScale.safeAreaAlignedTop(Layout.headerDesignTop, safeAreaTop: proxy.safeAreaInsets.top, reference: .compact)
                    )
                ScrollView {
                    VStack(spacing: Layout.optionSpacing) {
                        ForEach(keyboards) { keyboard in
                            KeyboardOptionRow(
                                keyboard: keyboard,
                                isOn: enabled.contains(keyboard),
                                onToggle: { toggle(keyboard, on: $0) }
                            )
                        }
                    }
                    .padding(.horizontal, Layout.horizontalMargin)
                    .padding(.top, Layout.subtitleToList)
                    .padding(.bottom, Layout.listBottom)
                    .pageColumn()
                }
                .scrollIndicators(.hidden)
            }
        }
        .background { RadialGlowBackground(glow: .languageSelection) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Layout.titleToSubtitle) {
            HStack(alignment: .top, spacing: Layout.titleToDone) {
                Text("Keyboard Languages")
                    .textStyle(.languageTitle)
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, Layout.titleTop)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.keyboardsTitle)
                Spacer(minLength: 0)
                Button(action: onDone) {
                    Text("Done")
                        .textStyle(.languageDone)
                        .singleLineLabel(minimumScale: 0.7)
                        .padding(.horizontal, Layout.doneTextInset)
                        .foregroundStyle(AppColor.textPrimary)
                        .frame(width: Layout.doneSize.width, height: Layout.doneSize.height)
                        .background(RoundedRectangle(cornerRadius: Layout.doneCornerRadius).fill(AppGradient.brand))
                }
                .buttonStyle(.pressable)
                .accessibilityIdentifier(AccessibilityID.keyboardsDone)
            }
            Text("Turn on the languages you type in. Tap 🌐 on the keyboard to switch between them.")
                .textStyle(.languageSubtitle)
                .foregroundStyle(AppColor.optionSubtitle)
        }
        .padding(.leading, Layout.horizontalMargin)
        .padding(.trailing, Layout.doneTrailing)
    }

    /// Turns a language on (its word suggestions download in the background) or off.
    private func toggle(_ language: KeyboardLanguage, on isOn: Bool) {
        KeyboardLanguages.set(language, enabled: isOn)
        enabled = KeyboardLanguages.enabled
        if isOn {
            AppAnalytics.keyboardLanguageAdded(language)
            LanguagePackSync.start()
        }
    }

    private enum Layout {
        static let doneTextInset: CGFloat = 4.compactScaled
        static let headerDesignTop: CGFloat = 49
        static let horizontalMargin: CGFloat = 20.compactScaled
        static let titleTop: CGFloat = 1.compactScaled
        static let titleToDone: CGFloat = 12.compactScaled
        static let titleToSubtitle: CGFloat = 11.9.compactScaled
        static let doneTrailing: CGFloat = 26.compactScaled
        static let doneSize = CGSize(width: 62.compactScaled, height: 27.compactScaled)
        static let doneCornerRadius: CGFloat = 10.compactScaled
        static let subtitleToList: CGFloat = 19.7.compactScaled
        static let optionSpacing: CGFloat = 8.compactScaled
        static let listBottom: CGFloat = 16.compactScaled
    }
}

/// One language: its flag, its own name, whether the keyboard types in it, and a switch
/// (English's stays on).
private struct KeyboardOptionRow: View {
    let keyboard: KeyboardLanguage
    let isOn: Bool
    let onToggle: @MainActor (Bool) -> Void

    private var flag: AppImage {
        AppLanguage.allCases.first { KeyboardLanguage(languageCode: $0.localizationCode) == keyboard }?.flag ?? .flagEnglish
    }

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: Layout.cornerRadius)
        Toggle(isOn: Binding(get: { isOn }, set: { onToggle($0) })) {
            HStack(spacing: Layout.tileToText) {
                Image(flag)
                    .resizable()
                    .frame(width: Layout.flagSize.width, height: Layout.flagSize.height)
                    .frame(width: Layout.tileSize, height: Layout.tileSize)
                    .background(RoundedRectangle(cornerRadius: Layout.tileCornerRadius).fill(AppColor.optionTile))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Layout.titleToSubtitle) {
                    Text(verbatim: keyboard.nativeName)
                        .textStyle(.languageOptionTitle)
                        .foregroundStyle(AppColor.textPrimary)
                    Text(keyboard == .english ? "Always on" : isOn ? "On ✓" : "Off")
                        .textStyle(.languageOptionSubtitle)
                        .foregroundStyle(AppColor.optionSubtitle)
                }
            }
        }
        .toggleStyle(.appSwitch(.compact))
        .padding(.leading, Layout.leadingPadding)
        .padding(.trailing, Layout.trailingPadding)
        .frame(height: Layout.height)
        .background(cardShape.fill(AppColor.optionSurface))
        .overlay(cardShape.strokeBorder(AppColor.optionBorder, lineWidth: Layout.borderWidth))
        .accessibilityIdentifier(AccessibilityID.keyboardOption(keyboard))
    }

    private enum Layout {
        static let height: CGFloat = 66.compactScaled
        static let cornerRadius: CGFloat = 12.compactScaled
        static let borderWidth: CGFloat = 1
        static let leadingPadding: CGFloat = 12.compactScaled
        static let trailingPadding: CGFloat = 16.compactScaled
        static let tileSize: CGFloat = 40.compactScaled
        static let tileCornerRadius: CGFloat = 10.compactScaled
        static let flagSize = CGSize(width: 28.compactScaled, height: 24.compactScaled)
        static let tileToText: CGFloat = 12.compactScaled
        static let titleToSubtitle: CGFloat = 5.compactScaled
    }
}
