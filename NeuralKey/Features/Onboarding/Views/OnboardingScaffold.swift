import SwiftUI

struct OnboardingScaffold<Content: View, Footnote: View>: View {
    let pageIndex: Int
    let pageCount: Int
    let action: OnboardingAction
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

                VStack(spacing: Layout.footnoteToButton) {
                    ZStack {
                        footnote
                            .textStyle(.caption)
                            .foregroundStyle(AppColor.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .id(pageIndex)
                            .transition(.opacity)
                    }
                    PrimaryButton(title: action.title, trailingIcon: action.icon, action: onAction)
                        .accessibilityIdentifier(AccessibilityID.onboardingPrimaryAction)
                }
                .animation(AppAnimation.onboardingContent, value: pageIndex)
                .padding(.horizontal, AppSpacing.screenHorizontal)
                .padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? 0 : AppSpacing.s16)
            }
            .pageColumn()
        }
        .background { RadialGlowBackground(glow: .onboarding) }
    }
}

private enum Layout {
    static let indicatorDesignTop: CGFloat = AppScale.designStatusBarHeight + 25
    static let contentTop: CGFloat = 26.scaled
    static let footnoteToButton: CGFloat = 13.scaled
}

struct OnboardingFootnoteView: View {
    let footnote: OnboardingFootnote

    var body: some View {
        content.tint(AppColor.pale)
    }

    @ViewBuilder private var content: some View {
        switch footnote {
        case .message(let message):
            Text(message)
        case .legalConsent:
            Text("By enabling, you agree to our ")
                + Text(link("Terms", to: RemoteSettings.current.termsURL))
                + Text(" & ").foregroundStyle(AppColor.pale)
                + Text(link("legal.consent.privacyPolicy", to: RemoteSettings.current.privacyPolicyURL))
        }
    }

    /// Tappable underlined words; the tap opens the page in Safari.
    private func link(_ title: String.LocalizationValue, to url: URL?) -> AttributedString {
        var text = AttributedString(localized: title)
        text.link = url
        text.underlineStyle = .single
        text.foregroundColor = AppColor.pale
        return text
    }
}
