import SwiftUI

/// The bubble under the globe button, the first few times the keyboard has more than one
/// language: "Tap to switch English → اردو". A tap on it, or on the globe, hides it; it also
/// goes by itself after a few seconds.
struct LanguageTip: View {
    let languages: [KeyboardLanguage]
    let onDismiss: @MainActor () -> Void

    /// From the keyboard's leading edge to the bubble: its arrow sits under the globe button
    /// (the third button: Improve, Translate, then the globe).
    static var leading: CGFloat {
        PanelLayout.edgeInset + PanelLayout.improveWidth + PanelLayout.toolbarSpacing * 2 + PanelLayout.circle
            + PanelLayout.circle / 2 - arrowInset - arrowWidth / 2
    }

    private static let arrowInset: CGFloat = 16.keyboardScaled
    private static let arrowWidth: CGFloat = 14.keyboardScaled
    private static let arrowHeight: CGFloat = 7.keyboardScaled

    var body: some View {
        Button(action: onDismiss) {
            VStack(alignment: .leading, spacing: 0) {
                Triangle()
                    .fill(AppColor.keyboardAccent)
                    .frame(width: Self.arrowWidth, height: Self.arrowHeight)
                    .padding(.leading, Self.arrowInset)
                HStack(spacing: 6.keyboardScaled) {
                    KeyboardIconView(image: KeyboardIcon.globe.image, size: CGSize(width: 15, height: 15))
                    Text("Tap to switch")
                        .font(.system(size: 14.keyboardScaled, weight: .semibold))
                    Text(verbatim: languages.map(\.nativeName).joined(separator: " → "))
                        .font(.system(size: 14.keyboardScaled))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(AppColor.keyboardAccentText)
                .padding(.horizontal, 12.keyboardScaled)
                .padding(.vertical, 8.keyboardScaled)
                .background(RoundedRectangle(cornerRadius: 12.keyboardScaled).fill(AppColor.keyboardAccent))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("keyboard.languageTip")
        .task {
            try? await Task.sleep(for: .seconds(8))
            onDismiss()
        }
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}
