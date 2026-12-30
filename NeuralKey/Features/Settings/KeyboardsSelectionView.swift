import SwiftUI
import UIKit

/// Home › Keyboard Languages: every language the Neural Key keyboard types in (English,
/// Deutsch, Français, Español…), each with a switch. The ones turned on are the keyboard's: its
/// globe button moves between them, and their word suggestions download. English is always on;
/// the phone's region's language comes first. Laid out like iOS's own Keyboards page (Settings ›
/// Neural Key › Keyboards): names and switches only, no flags.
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
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.listToNote) {
                    list
                    Text("Turn on the languages you type in. Tap 🌐 on the keyboard to switch between them.")
                        .tallScriptRoom(for: .caption, locale: locale)
                        .font(.system(size: Layout.noteSize))
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Layout.rowPadding)
                }
                .padding(.horizontal, Layout.horizontalMargin)
                .padding(.top, Layout.headerToList)
                .padding(.bottom, Layout.listBottom)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { AppColor.offerSurface.ignoresSafeArea() }
    }

    /// As in Settings: the page's name in the middle, back at its side.
    private var header: some View {
        Text("Keyboard Languages")
            .font(.system(size: Layout.titleSize, weight: .semibold))
            .foregroundStyle(AppColor.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(AccessibilityID.keyboardsTitle)
            .padding(.horizontal, Layout.backSize + Layout.backToTitle)
            .frame(maxWidth: .infinity, minHeight: Layout.backSize)
            .overlay(alignment: .leading) {
                Button(action: onDone) {
                    // Points the other way by itself in Arabic and Urdu.
                    Image(systemName: "chevron.backward")
                        .font(.system(size: Layout.titleSize, weight: .semibold))
                        .foregroundStyle(AppColor.textPrimary)
                        .frame(width: Layout.backSize, height: Layout.backSize)
                        .background(Circle().fill(AppColor.setupCard))
                        .contentShape(Circle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text("Back"))
                .accessibilityIdentifier(AccessibilityID.keyboardsDone)
            }
            .padding(.horizontal, Layout.horizontalMargin)
            .padding(.top, Layout.headerTop)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(keyboards) { keyboard in
                if keyboard != keyboards.first {
                    Rectangle()
                        .fill(AppColor.offerSeparator)
                        .frame(height: 1)
                        .padding(.leading, Layout.rowPadding)
                }
                row(keyboard)
            }
        }
        .background(RoundedRectangle(cornerRadius: Layout.cardRadius).fill(AppColor.setupCard))
    }

    /// The language's own name and iOS's switch. English has none: it can't be turned off.
    @ViewBuilder
    private func row(_ keyboard: KeyboardLanguage) -> some View {
        let name = Text(verbatim: keyboard.nativeName)
            .font(.system(size: Layout.titleSize))
            .foregroundStyle(AppColor.textPrimary)
        Group {
            if keyboard == .english {
                HStack(spacing: AppSpacing.s12) {
                    name
                    Spacer(minLength: 0)
                    Text("Always on")
                        .font(.system(size: Layout.titleSize))
                        .foregroundStyle(AppColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            } else {
                Toggle(isOn: Binding(get: { enabled.contains(keyboard) }, set: { toggle(keyboard, on: $0) })) { name }
                    .toggleStyle(.switch)
            }
        }
        .padding(.horizontal, Layout.rowPadding)
        .frame(height: Layout.rowHeight)
        .accessibilityIdentifier(AccessibilityID.keyboardOption(keyboard))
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
        static let horizontalMargin: CGFloat = 20.scaled
        static let headerTop: CGFloat = 6.scaled
        static let titleSize: CGFloat = 17.scaled
        static let backSize: CGFloat = 44.scaled
        static let backToTitle: CGFloat = 8.scaled
        static let headerToList: CGFloat = 24.scaled
        static let cardRadius: CGFloat = 22.scaled
        static let rowHeight: CGFloat = 54.scaled
        static let rowPadding: CGFloat = 16.scaled
        static let listToNote: CGFloat = 10.scaled
        static let noteSize: CGFloat = 13.scaled
        static let listBottom: CGFloat = 16.scaled
    }
}
