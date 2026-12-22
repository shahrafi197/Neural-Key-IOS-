import SwiftUI

/// "New update available" over Home when Remote Config's `latest_version_code` is above this
/// build. Update opens the App Store; Later closes it until the next launch (not offered when
/// `is_force_update` is on).
struct UpdateDialog: View {
    let versionName: String
    let isForced: Bool
    let onUpdate: @MainActor () -> Void
    let onLater: @MainActor () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            card
                .padding(.horizontal, Layout.screenMargin)
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            badge
                .padding(.bottom, Layout.badgeToTitle)

            Text("New update available")
                .textStyle(.rewardTitle)
                .foregroundStyle(AppColor.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(message(for: versionName))
                .textStyle(.rewardBody)
                .foregroundStyle(AppColor.homeTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Layout.titleToBody)

            Button(action: onUpdate) {
                Text("Update Now")
                    .textStyle(.rewardButton)
                    .foregroundStyle(AppColor.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: Layout.buttonCornerRadius, style: .continuous)
                            .fill(AppColor.royal)
                    )
            }
            .buttonStyle(.pressable)
            .padding(.top, Layout.bodyToButton)
            .accessibilityIdentifier(AccessibilityID.updateNow)

            if !isForced {
                Button(action: onLater) {
                    Text("Later")
                        .textStyle(.rewardBalance)
                        .foregroundStyle(AppColor.homeTextSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.secondaryHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .padding(.top, Layout.buttonSpacing)
                .accessibilityIdentifier(AccessibilityID.updateLater)
            }
        }
        .padding(.horizontal, Layout.padding)
        .padding(.top, Layout.padding + 4)
        .padding(.bottom, isForced ? Layout.padding : Layout.padding - 6)
        .frame(maxWidth: Layout.maxWidth)
        .background(
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .fill(AppColor.groupedSurface)
                .overlay(alignment: .top) {
                    RadialGradient(
                        colors: [AppColor.royal.opacity(0.24), .clear],
                        center: .top,
                        startRadius: 0,
                        endRadius: 190
                    )
                    .frame(height: 200)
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
        .accessibilityIdentifier(AccessibilityID.updateDialog)
    }

    private func message(for version: String) -> String {
        version.isEmpty
            ? String(localized: "A newer version of Neural Key is ready with improvements and fixes.")
            : String(localized: "Neural Key \(version) is ready with improvements and fixes.")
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
            Image(systemName: "arrow.down")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(AppColor.textPrimary)
        }
        .accessibilityHidden(true)
    }

    private enum Layout {
        static let screenMargin: CGFloat = 28.narrowScaled
        static let maxWidth: CGFloat = 340
        static let padding: CGFloat = 24.narrowScaled
        static let cornerRadius: CGFloat = 28.narrowScaled
        static let badgeSize: CGFloat = 64
        static let badgeHalo: CGFloat = 92
        static let badgeToTitle: CGFloat = 14.narrowScaled
        static let titleToBody: CGFloat = 8.narrowScaled
        static let bodyToButton: CGFloat = 22.narrowScaled
        static let buttonHeight: CGFloat = 52.narrowScaled
        static let buttonCornerRadius: CGFloat = 16.narrowScaled
        static let buttonSpacing: CGFloat = 4.narrowScaled
        static let secondaryHeight: CGFloat = 44.narrowScaled
    }
}
