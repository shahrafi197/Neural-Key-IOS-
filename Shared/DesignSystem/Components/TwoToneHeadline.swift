import SwiftUI

struct TwoToneHeadline: View {
    let primary: LocalizedStringKey
    let accent: LocalizedStringKey

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(primary)
                .tallScriptRoom(for: .headline, locale: locale)
                .textStyle(.headline)
                .foregroundStyle(AppColor.textPrimary)
            Text(accent)
                .tallScriptRoom(for: .headline, locale: locale)
                .textStyle(.headline)
                .foregroundStyle(AppColor.accent)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
