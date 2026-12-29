import SwiftUI

/// The top of a setup step; its switches are in `KeyboardSetupSheet`.
struct SetupPageView: View {
    let content: SetupContent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(content.eyebrow)
                .textStyle(.eyebrow)
                .foregroundStyle(AppColor.soft)

            TwoToneHeadline(primary: content.headline.primary, accent: content.headline.accent)
                .padding(.top, AppSpacing.s8)
        }
        .padding(.top, Layout.pageTopInset)
    }

    private enum Layout {
        static let pageTopInset: CGFloat = 3.scaled
    }
}
