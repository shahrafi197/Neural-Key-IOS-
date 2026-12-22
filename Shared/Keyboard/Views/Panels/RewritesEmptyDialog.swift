import SwiftUI

/// Over the keyboard when Improve or Translate needs a rewrite and none are left: Get More opens
/// the app, where a rewarded ad adds more; Not Now goes back to the keys.
struct RewritesEmptyDialog: View {
    /// The keyboard's top corner radius, so the dimming has the keyboard's shape.
    let topCornerRadius: CGFloat
    let onNotNow: @MainActor () -> Void
    let onGetMore: @MainActor () -> Void

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: topCornerRadius,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: topCornerRadius,
                style: .continuous
            )
            .fill(AppColor.keyboardScrim)
            .contentShape(Rectangle())
            .onTapGesture(perform: onNotNow)

            VStack(spacing: ClipboardLayout.dialogSpacing) {
                KeyboardIconView(.bolt, size: 18)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(AppColor.keyboardAccent))
                    .shadow(color: AppColor.keyboardAccent.opacity(0.45), radius: 8, y: 3)
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
                Text("No rewrites left")
                    .textStyle(KeyboardTextStyle.listTitle)
                    .foregroundStyle(AppColor.keyboardGlassText)
                Text("Watch a short ad in Neural Key to get \(RemoteSettings.current.rewardedAdWords) more rewrites.")
                    .textStyle(KeyboardTextStyle.cardLabel)
                    .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: ClipboardLayout.dialogButtonSpacing) {
                    button("Not Now", fill: AppColor.keyboardGlassDivider, color: AppColor.keyboardGlassText,
                           identifier: "keyboard.rewrites.notNow", action: onNotNow)
                    button("Get More", fill: AppColor.keyboardAccent, color: .white,
                           identifier: "keyboard.rewrites.getMore", action: onGetMore)
                }
                .padding(.top, ClipboardLayout.dialogButtonsTop)
            }
            .padding(ClipboardLayout.dialogPadding)
            .frame(width: ClipboardLayout.dialogWidth)
            .background(ClipboardLayout.dialogShape.fill(AppColor.keyboardMenu))
            .overlay(ClipboardLayout.dialogShape.stroke(AppColor.keyboardPopupBorder, lineWidth: 0.5))
            .shadow(color: AppColor.keyboardPopupShadow, radius: 18, y: 6)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("keyboard.rewrites.emptyDialog")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func button(
        _ title: LocalizedStringKey,
        fill: Color,
        color: Color,
        identifier: String,
        action: @escaping @MainActor () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .textStyle(KeyboardTextStyle.chip)
                .foregroundStyle(color)
                .singleLineLabel(minimumScale: 0.8)
                .frame(maxWidth: .infinity)
                .frame(height: ClipboardLayout.dialogButtonHeight)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
