import SwiftUI
import UIKit

struct HomeSettingsCard: View {
    let viewModel: HomeViewModel
    var isLoadingReward = false
    var onKeyboards: @MainActor () -> Void = {}
    var onGetMore: @MainActor () -> Void = {}

    @Environment(\.openURL) private var openURL

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: RowLayout.cardCornerRadius)
    }

    var body: some View {
        VStack(spacing: 0) {
            HomeToggleRow(
                icon: .toggle,
                title: "Enable Keyboard",
                subtitle: viewModel.isKeyboardEnabled ? "Keyboard Enabled ✓" : "Keyboard Disabled",
                isOn: settingsBinding(viewModel.isKeyboardEnabled)
            )
            .accessibilityIdentifier(AccessibilityID.homeEnableKeyboard)
            HomeRowDivider()
            HomeToggleRow(
                icon: .shield,
                title: "Allow Full Access",
                subtitle: viewModel.hasFullAccess ? "Full Access Allowed ✓" : "Full Access Not Allowed",
                isOn: settingsBinding(viewModel.hasFullAccess)
            )
            .accessibilityIdentifier(AccessibilityID.homeAllowFullAccess)
            HomeRowDivider()
            HomeLinkRow(
                icon: .keyboard,
                title: "Keyboard Languages",
                subtitle: LocalizedStringKey(stringLiteral: viewModel.keyboardLanguages.map(\.nativeName).joined(separator: ", ")),
                action: onKeyboards
            )
            .accessibilityIdentifier(AccessibilityID.homeKeyboards)
            HomeRowDivider()
            RewritesFooter(
                count: viewModel.rewritesLeft,
                // Premium (or free mode): no count, no ads to watch.
                isUnlimited: PremiumStore.shared.isPremium || RemoteSettings.current.isFreeMode,
                isLoading: isLoadingReward,
                onGetMore: onGetMore
            )
        }
        .background(AppColor.groupedSurface)
        .clipShape(cardShape)
        .overlay(cardShape.strokeBorder(AppColor.groupedBorder, lineWidth: RowLayout.borderWidth))
    }

    /// Both switches show what is set in the Settings app, where only the user can change them,
    /// so flipping one opens NeuralKey's Settings page (Keyboards → NeuralKey, Allow Full Access).
    private func settingsBinding(_ value: Bool) -> Binding<Bool> {
        Binding(
            get: { value },
            set: { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                FullAccessTrip.begin()
                openURL(url)
            }
        )
    }
}

private struct HomeRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppColor.groupedDivider)
            .frame(height: RowLayout.dividerThickness)
            .accessibilityHidden(true)
    }
}

private struct HomeRowLabel: View {
    let icon: AppIcon
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        HStack(spacing: RowLayout.iconToText) {
            IconTile(icon: icon, style: .setting)
            VStack(alignment: .leading, spacing: RowLayout.titleToSubtitle) {
                Text(title)
                    .textStyle(.rowTitle)
                    .foregroundStyle(AppColor.textPrimary)
                Text(subtitle)
                    .textStyle(.rowSubtitle)
                    .foregroundStyle(AppColor.textSubdued)
                    .contentTransition(.opacity)
            }
        }
    }
}

/// A row that opens another screen: label, then a chevron (Setup's Keyboard Languages).
private struct HomeLinkRow: View {
    let icon: AppIcon
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RowLayout.iconToText) {
                HomeRowLabel(icon: icon, title: title, subtitle: subtitle)
                Spacer(minLength: RowLayout.iconToText)
                Image(.chevronRight)
                    .resizable()
                    .frame(width: RowLayout.chevronSize, height: RowLayout.chevronSize)
                    .foregroundStyle(AppColor.textSubdued)
                    .accessibilityHidden(true)
            }
            .homeRowLayout(height: AppSize.settingRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }
}

private struct HomeToggleRow: View {
    let icon: AppIcon
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HomeRowLabel(icon: icon, title: title, subtitle: subtitle)
        }
        .toggleStyle(.appSwitch(.compact))
        .homeRowLayout(height: AppSize.settingRowHeight)
    }
}

private struct RewritesFooter: View {
    let count: Int
    var isUnlimited = false
    var isLoading = false
    var onGetMore: @MainActor () -> Void = {}

    var body: some View {
        HStack(spacing: RowLayout.iconToText) {
            IconTile(icon: .bolt, style: .setting)

            Group {
                if isUnlimited {
                    (Text("Rewrites: ") + Text("Unlimited").foregroundStyle(AppColor.royal))
                        .accessibilityIdentifier(AccessibilityID.homeRewritesUnlimited)
                } else {
                    (Text("Rewrites left: ") + Text(count, format: .number).foregroundStyle(AppColor.royal))
                        .contentTransition(.numericText(value: Double(count)))
                        .animation(.snappy, value: count)
                }
            }
            .textStyle(.rowTitle)
            .foregroundStyle(AppColor.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            Spacer(minLength: RowLayout.iconToText)

            if !isUnlimited {
                getMoreButton
            }
        }
        .homeRowLayout(height: AppSize.rewritesFooterHeight)
        .background(AppColor.groupedFooter)
    }

    private var getMoreButton: some View {
        Button(action: onGetMore) {
            HStack(spacing: RowLayout.chipTextToBadge) {
                Text("Get More")
                    .textStyle(.chip)
                    .singleLineLabel()
                AdMark()
            }
            .foregroundStyle(AppColor.textPrimary)
            .padding(.leading, RowLayout.chipLeadingPadding)
            .padding(.trailing, RowLayout.chipTrailingPadding)
            .frame(height: AppSize.chipHeight)
            .background(Capsule().fill(AppColor.royal))
            .shine(in: Capsule(), isOn: shines)
        }
        .buttonStyle(.pressable)
        .disabled(isLoading)
        .accessibilityIdentifier(AccessibilityID.homeGetMore)
    }

    private var shines: Bool {
        #if DEBUG
        !isLoading && (LaunchOverrides.showsShine || !LaunchOverrides.freezesHomeHeadline)
        #else
        !isLoading
        #endif
    }
}

private struct AdMark: View {
    var body: some View {
        Text("AD")
            .textStyle(.chipBadge)
            .frame(width: RowLayout.adMarkSize.width, height: RowLayout.adMarkSize.height)
            .overlay(
                RoundedRectangle(cornerRadius: RowLayout.adMarkCornerRadius)
                    .strokeBorder(AppColor.textPrimary, lineWidth: RowLayout.adMarkBorder)
            )
            .accessibilityLabel(Text("Ad"))
    }
}

private enum RowLayout {
    static let cardCornerRadius: CGFloat = 12.narrowScaled
    static let borderWidth: CGFloat = 1
    static let dividerThickness: CGFloat = 1
    static let leadingPadding: CGFloat = 12.narrowScaled
    static let trailingPadding: CGFloat = 12.narrowScaled
    static let iconToText: CGFloat = 10.narrowScaled
    static let titleToSubtitle: CGFloat = 0.6.narrowScaled
    static let chevronSize: CGFloat = 15.narrowScaled
    static let chipLeadingPadding: CGFloat = 8.5.narrowScaled
    static let chipTrailingPadding: CGFloat = 8.narrowScaled
    static let chipTextToBadge: CGFloat = 4.narrowScaled
    static let adMarkSize = CGSize(width: 11.5.narrowScaled, height: 9.5.narrowScaled)
    static let adMarkCornerRadius: CGFloat = 2.narrowScaled
    static let adMarkBorder: CGFloat = 0.8.narrowScaled
}

private extension View {
    func homeRowLayout(height: CGFloat) -> some View {
        padding(.leading, RowLayout.leadingPadding)
            .padding(.trailing, RowLayout.trailingPadding)
            .frame(height: height)
    }
}
