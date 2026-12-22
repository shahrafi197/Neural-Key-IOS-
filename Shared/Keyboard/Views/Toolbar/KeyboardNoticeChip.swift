import SwiftUI

/// In the toolbar, before Settings (variant B): "⚡ 5 · Refill" when rewrites are below
/// Remote Config's `minimum_rewrite`, "⬇ Update" when a newer build is out. The keyboard keeps
/// its height; the whole chip is one button.
struct KeyboardNoticeChip: View {
    let notice: KeyboardBanner
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5.keyboardScaled) {
                icon
                    .foregroundStyle(tint)
                if case .lowRewrites(let left) = notice {
                    Text(left, format: .number)
                        .textStyle(KeyboardTextStyle.noticeCount)
                        .foregroundStyle(AppColor.keyboardGlassText)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(left)))
                }
                Text(actionTitle)
                    .textStyle(KeyboardTextStyle.noticeAction)
                    .foregroundStyle(.white)
                    .singleLineLabel(minimumScale: 0.8)
                    .padding(.horizontal, 8.keyboardScaled)
                    .frame(height: 26.keyboardScaled)
                    .background(Capsule().fill(buttonFill))
            }
            .padding(.leading, 9.keyboardScaled)
            .padding(.trailing, 5.keyboardScaled)
            .frame(height: PanelLayout.circle)
            .keyboardGlass(in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("keyboard.notice")
    }

    @ViewBuilder
    private var icon: some View {
        switch notice {
        case .update:
            Image(systemName: KeyboardSymbol.update)
                .font(.system(size: 14.keyboardScaled, weight: .semibold))
                .accessibilityHidden(true)
        case .lowRewrites:
            KeyboardIconView(.bolt, size: 14)
        }
    }

    private var actionTitle: LocalizedStringKey {
        switch notice {
        case .update: "Update"
        case .lowRewrites: "Refill"
        }
    }

    private var tint: Color {
        switch notice {
        case .update: AppColor.keyboardUpdate
        case .lowRewrites: AppColor.keyboardRefill
        }
    }

    private var buttonFill: Color {
        switch notice {
        case .update: AppColor.keyboardAccent
        case .lowRewrites: AppColor.keyboardRefill
        }
    }

    private var accessibilityText: String {
        switch notice {
        case .update:
            String(localized: "New update available. Update")
        case .lowRewrites(let left):
            left <= 0
                ? String(localized: "No more rewrites left. Refill")
                : String(localized: "You have \(left) rewrites left. Refill")
        }
    }
}

/// SF Symbols the keyboard uses where the design has no asset.
enum KeyboardSymbol {
    static let update = "arrow.down.circle.fill"
}
