import SwiftUI

struct OnboardingScaffold<Content: View, Footnote: View>: View {
    let pageIndex: Int
    let pageCount: Int
    let action: OnboardingAction
    /// The setup steps have a bottom sheet with iOS's switches; the welcome page only a button.
    var setup: SetupContent?
    let onAction: @MainActor () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footnote: Footnote

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                PageIndicator(count: pageCount, currentIndex: pageIndex)
                    .accessibilityIdentifier(AccessibilityID.onboardingPageIndicator)
                    .padding(.top, AppScale.safeAreaAlignedTop(Layout.indicatorDesignTop, safeAreaTop: proxy.safeAreaInsets.top))
                    .padding(.horizontal, AppSpacing.screenHorizontal)

                ZStack(alignment: .topLeading) {
                    ScrollView {
                        content
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, AppSpacing.screenHorizontal)
                            .padding(.top, Layout.contentTop)
                            .padding(.bottom, AppSpacing.s24)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .id(pageIndex)
                    .transition(AppAnimation.onboardingPage)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .animation(AppAnimation.onboardingContent, value: pageIndex)

                ZStack(alignment: .bottom) {
                    if let setup {
                        KeyboardSetupSheet(content: setup, action: action, onAction: onAction) { pageFootnote }
                            .padding(.bottom, bottomPadding(proxy))
                            .geometryGroup()
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        VStack(spacing: Layout.footnoteToButton) {
                            pageFootnote
                            PrimaryButton(title: action.title, trailingIcon: action.icon, action: onAction)
                                .accessibilityIdentifier(AccessibilityID.onboardingPrimaryAction)
                        }
                        .padding(.horizontal, AppSpacing.screenHorizontal)
                        .padding(.bottom, bottomPadding(proxy))
                        .transition(.opacity)
                    }
                }
                .animation(AppAnimation.onboardingContent, value: pageIndex)
            }
        }
        .background { RadialGlowBackground(glow: .onboarding) }
    }

    private var pageFootnote: some View {
        ZStack {
            footnote
                .textStyle(.caption)
                .foregroundStyle(AppColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .id(pageIndex)
                .transition(.opacity)
        }
    }

    /// Without a home indicator the button needs its own space below.
    private func bottomPadding(_ proxy: GeometryProxy) -> CGFloat {
        proxy.safeAreaInsets.bottom > 0 ? 0 : AppSpacing.s16
    }
}

private enum Layout {
    static let indicatorDesignTop: CGFloat = AppScale.designStatusBarHeight + 25
    static let contentTop: CGFloat = 26.scaled
    static let footnoteToButton: CGFloat = 13.scaled
}

struct OnboardingFootnoteView: View {
    let footnote: OnboardingFootnote

    @Environment(\.locale) private var locale

    var body: some View {
        content.tint(AppColor.pale)
    }

    @ViewBuilder private var content: some View {
        switch footnote {
        case .message(let message):
            Text(message)
                .tallScriptRoom(for: .caption, locale: locale)
        case .legalConsent:
            Text("By enabling, you agree to our ")
                .tallScriptRoom(for: .caption, locale: locale)
                + Text(link("Terms", to: RemoteSettings.current.termsURL))
                + Text(" & ").foregroundStyle(AppColor.pale)
                + Text(link("legal.consent.privacyPolicy", to: RemoteSettings.current.privacyPolicyURL))
        }
    }

    /// Tappable underlined words; the tap opens the page in Safari.
    private func link(_ title: String, to url: URL?) -> AttributedString {
        // In the app's language, not the iPhone's.
        var text = AttributedString(AppLocalization.string(title, locale: locale))
        text.link = url
        text.underlineStyle = .single
        text.foregroundColor = AppColor.pale
        return text
    }
}
