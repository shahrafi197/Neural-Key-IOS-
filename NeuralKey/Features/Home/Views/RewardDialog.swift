import SwiftUI

/// Shown after a rewarded ad was watched to the end: how many rewrites were added, the new
/// balance, and a way to watch another ad for more.
struct RewardDialog: View {
    let amount: Int
    let total: Int
    let isLoadingAd: Bool
    let onGetMore: @MainActor () -> Void
    let onClose: @MainActor () -> Void

    @Environment(\.locale) private var locale
    @State private var isBadgeShown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { if !isLoadingAd { onClose() } }
                .accessibilityHidden(true)

            card
                .padding(.horizontal, Layout.screenMargin)
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            badge
                .padding(.bottom, Layout.badgeToTitle)

            Text("Congratulations!")
                .tallScriptRoom(for: .rewardTitle, locale: locale)
                .textStyle(.rewardTitle)
                .foregroundStyle(AppColor.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text("\(amount) rewrites have been added to your account.")
                .tallScriptRoom(for: .rewardBody, locale: locale)
                .textStyle(.rewardBody)
                .foregroundStyle(AppColor.homeTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Layout.titleToBody)

            balance
                .padding(.top, Layout.bodyToBalance)

            Button(action: onGetMore) {
                // While the next ad loads, Home's "Loading Ad.." box covers the dialog.
                HStack(spacing: Layout.buttonIconSpacing) {
                    Text("Get \(RemoteSettings.current.rewardedAdWords) More Rewrites")
                        .tallScriptRoom(for: .rewardButton, locale: locale)
                        .textStyle(.rewardButton)
                        .singleLineLabel()
                    Text("AD")
                        .textStyle(.chipBadge)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5)
                                .strokeBorder(AppColor.textPrimary.opacity(0.85), lineWidth: 0.8)
                        )
                }
                .foregroundStyle(AppColor.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: Layout.buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: Layout.buttonCornerRadius, style: .continuous)
                        .fill(AppColor.royal)
                )
            }
            .buttonStyle(.pressable)
            .disabled(isLoadingAd)
            .padding(.top, Layout.balanceToButton)
            .accessibilityIdentifier(AccessibilityID.rewardGetMore)

            Button(action: onClose) {
                Text("Done")
                    .tallScriptRoom(for: .rewardBalance, locale: locale)
                    .textStyle(.rewardBalance)
                    .foregroundStyle(AppColor.homeTextSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.secondaryHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .disabled(isLoadingAd)
            .padding(.top, Layout.buttonSpacing)
            .accessibilityIdentifier(AccessibilityID.rewardDone)
        }
        .padding(.horizontal, Layout.padding)
        .padding(.top, Layout.padding + 4)
        .padding(.bottom, Layout.padding - 6)
        .frame(maxWidth: Layout.maxWidth)
        .background(
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .fill(AppColor.groupedSurface)
                .overlay(alignment: .top) {
                    // A soft blue glow behind the badge.
                    RadialGradient(
                        colors: [AppColor.royal.opacity(0.28), .clear],
                        center: .top,
                        startRadius: 0,
                        endRadius: 190
                    )
                    .frame(height: 210)
                    .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.rewardDialog)
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(AppColor.royal.opacity(0.18))
                .frame(width: Layout.badgeHalo, height: Layout.badgeHalo)
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x3B7BFF), AppColor.royal],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: Layout.badgeSize, height: Layout.badgeSize)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .shadow(color: AppColor.royal.opacity(0.6), radius: 16, y: 6)
            Image(.bolt)
                .resizable()
                .scaledToFit()
                .frame(width: Layout.badgeIcon, height: Layout.badgeIcon)
                .foregroundStyle(AppColor.textPrimary)
            sparkle(size: 7, x: -44, y: -26, delay: 0.15)
            sparkle(size: 5, x: 46, y: -34, delay: 0.25)
            sparkle(size: 6, x: 42, y: 30, delay: 0.35)
            sparkle(size: 4, x: -38, y: 34, delay: 0.3)
        }
        .scaleEffect(isBadgeShown ? 1 : 0.5)
        .opacity(isBadgeShown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6).delay(0.05)) {
                isBadgeShown = true
            }
        }
        .accessibilityHidden(true)
    }

    private func sparkle(size: CGFloat, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        Circle()
            .fill(Color.white.opacity(0.85))
            .frame(width: size, height: size)
            .offset(x: x, y: y)
            .scaleEffect(isBadgeShown ? 1 : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.5).delay(delay), value: isBadgeShown)
    }

    private var balance: some View {
        HStack(spacing: 8) {
            Image(.bolt)
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
                .foregroundStyle(AppColor.royal)
            Text("Rewrites left")
                .tallScriptRoom(for: .rewardBalance, locale: locale)
                .textStyle(.rewardBalance)
                .foregroundStyle(AppColor.homeTextSecondary)
            Text(total, format: .number)
                .textStyle(.rewardBalanceValue)
                .foregroundStyle(AppColor.textPrimary)
                .contentTransition(.numericText(value: Double(total)))
                .animation(.snappy, value: total)
                .accessibilityIdentifier(AccessibilityID.rewardTotal)
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(Capsule().fill(Color.white.opacity(0.05)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private enum Layout {
        static let screenMargin: CGFloat = 28.narrowScaled
        static let maxWidth: CGFloat = 340
        static let padding: CGFloat = 24.narrowScaled
        static let cornerRadius: CGFloat = 28.narrowScaled
        static let badgeSize: CGFloat = 64
        static let badgeHalo: CGFloat = 92
        static let badgeIcon: CGFloat = 28
        static let badgeToTitle: CGFloat = 14.narrowScaled
        static let titleToBody: CGFloat = 8.narrowScaled
        static let bodyToBalance: CGFloat = 18.narrowScaled
        static let balanceToButton: CGFloat = 22.narrowScaled
        static let buttonHeight: CGFloat = 50.narrowScaled
        static let buttonCornerRadius: CGFloat = 16.narrowScaled
        static let buttonIconSpacing: CGFloat = 6
        static let buttonSpacing: CGFloat = 4.narrowScaled
        static let secondaryHeight: CGFloat = 44.narrowScaled
    }
}

/// A short note at the bottom of Home, for when no rewarded ad could be shown.
struct HomeToast: View {
    let message: LocalizedStringKey

    var body: some View {
        Text(message)
            .textStyle(.rewardBalance)
            .foregroundStyle(AppColor.textPrimary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Capsule().fill(AppColor.groupedSurface))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
            .padding(.horizontal, 24)
            .accessibilityIdentifier(AccessibilityID.homeToast)
    }
}
