import SwiftUI

struct PrimaryButton: View {
    struct Style {
        let background: AnyShapeStyle
        let height: CGFloat
        let cornerRadius: CGFloat
        let textStyle: AppTextStyle
        let titleBaselineNudge: CGFloat
        /// Keeps Urdu's tall letters whole.
        var hasTallScriptRoom = false

        static let standard = Style(
            background: AnyShapeStyle(AppColor.primary),
            height: AppSize.primaryButtonHeight,
            cornerRadius: AppRadius.lg,
            textStyle: .button,
            titleBaselineNudge: 1,
            hasTallScriptRoom: true
        )

        static let premium = Style(
            background: AnyShapeStyle(AppGradient.brand),
            height: AppSize.premiumButtonHeight,
            cornerRadius: AppRadius.xl,
            textStyle: .premiumButton,
            titleBaselineNudge: 0.3
        )

        static let offer = Style(
            background: AnyShapeStyle(AppGradient.brand),
            height: AppSize.offerButtonHeight,
            cornerRadius: AppRadius.offerButton,
            textStyle: .offerButton,
            titleBaselineNudge: -0.3,
            hasTallScriptRoom: true
        )
    }

    let title: LocalizedStringKey
    var trailingIcon: AppIcon?
    var style: Style = .standard
    /// Light sweeps across the button every few seconds.
    var shines = false
    let action: @MainActor () -> Void

    @Environment(\.locale) private var locale

    private var titleText: Text {
        let text = Text(title)
        return style.hasTallScriptRoom ? text.tallScriptRoom(for: style.textStyle, locale: locale) : text
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.s10) {
                titleText
                    .textStyle(style.textStyle)
                    .singleLineLabel()
                    .offset(y: style.titleBaselineNudge)
                if let trailingIcon {
                    Image(trailingIcon)
                        .resizable()
                        .frame(width: AppSize.Icon.medium, height: AppSize.Icon.medium)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(AppColor.textPrimary)
            .padding(.horizontal, AppSpacing.s16)
            .frame(maxWidth: .infinity)
            .frame(height: style.height)
            .background(RoundedRectangle(cornerRadius: style.cornerRadius).fill(style.background))
            .shine(in: RoundedRectangle(cornerRadius: style.cornerRadius), isOn: shines, strength: 0.4)
        }
        .buttonStyle(.pressable)
    }
}

#Preview {
    VStack(spacing: AppSpacing.s16) {
        PrimaryButton(title: "Set Up Keyboard", trailingIcon: .arrowRight) {}
        PrimaryButton(title: "Subscribe Now", style: .premium) {}
    }
    .padding()
    .background(AppColor.onboardingBackground)
}
