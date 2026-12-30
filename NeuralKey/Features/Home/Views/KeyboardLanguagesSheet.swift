import SwiftUI
import UIKit

/// Home › Keyboard Languages: a small bottom sheet with every language the Neural Key keyboard
/// types in (English, Deutsch, Français, Español…), each with the app's blue switch: names only, no
/// flags. The ones turned on are the keyboard's: its globe button moves between them, and their word
/// suggestions download. English is always on. Attach it with `.keyboardLanguagesSheet(isPresented:)`.
private struct KeyboardLanguagesSheet: View {
    /// The home indicator's space, under the list.
    let bottomInset: CGFloat
    let onClose: @MainActor () -> Void

    @Environment(\.locale) private var locale
    @State private var enabled = KeyboardLanguages.enabled
    @State private var dragOffset: CGFloat = 0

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
            ForEach(keyboards) { keyboard in
                if keyboard != keyboards.first {
                    Rectangle()
                        .fill(AppColor.offerSeparator)
                        .frame(height: 1)
                }
                row(keyboard)
            }
        }
        .padding(.horizontal, Layout.horizontal)
        .padding(.top, Layout.top)
        .padding(.bottom, bottomInset + Layout.bottom)
        .background { background }
        .overlay(alignment: .top) {
            Capsule()
                .fill(AppColor.offerGrabber)
                .frame(width: Layout.grabberSize.width, height: Layout.grabberSize.height)
                .padding(.top, Layout.grabberTop)
                .accessibilityHidden(true)
        }
        .offset(y: dragOffset)
        .gesture(dragToClose)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onClose() }
    }

    private var header: some View {
        HStack(spacing: AppSpacing.s12) {
            Text("Keyboard Languages")
                .tallScriptRoom(for: .languagesSheetTitle, locale: locale)
                .textStyle(.languagesSheetTitle)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.keyboardsTitle)
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(.close)
                    .resizable()
                    .frame(width: Layout.closeIconSize, height: Layout.closeIconSize)
                    .foregroundStyle(AppColor.textPrimary)
                    .frame(width: Layout.closeSize, height: Layout.closeSize)
                    .background(RoundedRectangle(cornerRadius: Layout.closeCornerRadius).fill(AppColor.offerClose))
                    .padding(Layout.closeHitSlop)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .padding(-Layout.closeHitSlop)
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier(AccessibilityID.keyboardsDone)
        }
        .padding(.bottom, Layout.headerToList)
    }

    /// The language's own name and the app's switch. English has none: it can't be turned off.
    @ViewBuilder
    private func row(_ keyboard: KeyboardLanguage) -> some View {
        let name = Text(verbatim: keyboard.nativeName)
            .textStyle(.languagesSheetRow)
            .foregroundStyle(AppColor.textPrimary)
        Group {
            if keyboard == .english {
                HStack(spacing: AppSpacing.s12) {
                    name
                    Spacer(minLength: 0)
                    Text("Always on")
                        .tallScriptRoom(for: .languagesSheetNote, locale: locale)
                        .textStyle(.languagesSheetNote)
                        .foregroundStyle(AppColor.homeTextSecondary)
                }
                .frame(height: Layout.rowHeight)
                .accessibilityElement(children: .combine)
            } else {
                Toggle(isOn: Binding(get: { enabled.contains(keyboard) }, set: { toggle(keyboard, on: $0) })) {
                    name.frame(height: Layout.rowHeight)
                }
                .toggleStyle(.appSwitch(.compact))
            }
        }
        .accessibilityIdentifier(AccessibilityID.keyboardOption(keyboard))
    }

    /// The hairline is on the top edge only, and fades out down the round corners.
    private var background: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: Layout.cornerRadius,
            topTrailingRadius: Layout.cornerRadius
        )
        return shape
            .fill(AppColor.offerSurface)
            .overlay(alignment: .top) {
                shape
                    .strokeBorder(AppColor.offerEdge, lineWidth: 1)
                    .mask(alignment: .top) {
                        LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: Layout.cornerRadius)
                    }
            }
    }

    private var dragToClose: some Gesture {
        DragGesture()
            .onChanged { dragOffset = max(0, $0.translation.height) }
            .onEnded { drag in
                if drag.predictedEndTranslation.height > Layout.dragToClose {
                    onClose()
                } else {
                    withAnimation(AppAnimation.drawer) { dragOffset = 0 }
                }
            }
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

    /// Points on a 440 wide screen, scaled to the phone's width.
    private enum Layout {
        static let horizontal: CGFloat = 24.largeScaled
        static let top: CGFloat = 32.largeScaled
        static let bottom: CGFloat = 8.largeScaled
        static let cornerRadius: CGFloat = 30.largeScaled
        static let dragToClose: CGFloat = 180
        static let headerToList: CGFloat = 10.largeScaled
        static let rowHeight: CGFloat = 52.largeScaled

        static let grabberSize = CGSize(width: 41.3.largeScaled, height: 5.largeScaled)
        static let grabberTop: CGFloat = 10.largeScaled
        static let closeSize: CGFloat = 33.largeScaled
        static let closeIconSize: CGFloat = 26.3.largeScaled
        static let closeCornerRadius: CGFloat = 10.largeScaled
        static let closeHitSlop: CGFloat = 8.largeScaled
    }
}

extension View {
    /// Slides the keyboard's languages up over the view while `isPresented` is true. The X, a tap
    /// outside or a drag down closes them.
    func keyboardLanguagesSheet(isPresented: Binding<Bool>) -> some View {
        overlay {
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    if isPresented.wrappedValue {
                        Color.black.opacity(0.6)
                            .contentShape(Rectangle())
                            .onTapGesture { isPresented.wrappedValue = false }
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        KeyboardLanguagesSheet(
                            bottomInset: proxy.safeAreaInsets.bottom,
                            onClose: { isPresented.wrappedValue = false }
                        )
                        // Moves as one piece.
                        .geometryGroup()
                        .transition(.move(edge: .bottom))
                        // Home's keyboard would cover it.
                        .onAppear {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
            }
            .ignoresSafeArea(.keyboard)
        }
        .animation(AppAnimation.drawer, value: isPresented.wrappedValue)
    }
}
