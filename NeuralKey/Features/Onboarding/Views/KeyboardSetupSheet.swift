import SwiftUI

/// The setup steps' bottom sheet, laid out like iOS's own Keyboards page (Settings › Neural Key ›
/// Keyboards), so the user knows the switches again there. Only names and switches, no icons.
///
/// An app can't switch a keyboard on: tapping the next switch opens Settings, like the button.
struct KeyboardSetupSheet<Footnote: View>: View {
    let content: SetupContent
    let action: OnboardingAction
    let onAction: @MainActor () -> Void
    @ViewBuilder let footnote: Footnote

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            Text("Keyboards")
                .font(.system(size: Layout.titleSize, weight: .semibold))
                .foregroundStyle(AppColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            switches
                .padding(.top, Layout.titleToSwitches)
            // The step's text fades to the next one's.
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: Layout.detailToNote) {
                    Text(content.detail)
                        .tallScriptRoom(for: .body, locale: locale)
                    if let note = content.note {
                        Text(note)
                            .tallScriptRoom(for: .body, locale: locale)
                    }
                }
                .textStyle(.body)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(content.isKeyboardOn)
                .transition(.opacity)
            }
            .padding(.horizontal, Layout.rowPadding)
            .padding(.top, Layout.switchesToDetail)
            PrimaryButton(title: action.title, trailingIcon: action.icon, shines: true, action: onAction)
                .accessibilityIdentifier(AccessibilityID.onboardingPrimaryAction)
                .padding(.top, Layout.detailToButton)
            footnote
                .padding(.top, Layout.buttonToFootnote)
        }
        .padding(.horizontal, AppSpacing.screenHorizontal)
        .padding(.top, Layout.top)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: Layout.cornerRadius, topTrailingRadius: Layout.cornerRadius)
                .fill(AppColor.offerSurface)
                .strokeBorder(AppColor.offerEdge, lineWidth: 1)
                // Its sides and foot stay out of sight.
                .padding(.horizontal, -1)
                .padding(.bottom, -1)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var switches: some View {
        VStack(spacing: 0) {
            KeyboardSwitchRow(title: "Neural Key", isOn: content.isKeyboardOn, isNext: !content.isKeyboardOn, onTap: onAction)
            Rectangle()
                .fill(AppColor.offerSeparator)
                .frame(height: 1)
                .padding(.leading, Layout.rowPadding)
            KeyboardSwitchRow(title: "Allow Full Access", isOn: false, isNext: content.isKeyboardOn, onTap: onAction)
        }
        .background(RoundedRectangle(cornerRadius: Layout.cardRadius).fill(AppColor.setupCard))
    }
}

/// A name and iOS's own switch, showing how it is now. Only the next one can be tapped.
private struct KeyboardSwitchRow: View {
    let title: LocalizedStringKey
    let isOn: Bool
    let isNext: Bool
    let onTap: @MainActor () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: AppSpacing.s12) {
                Text(title)
                    .font(.system(size: Layout.titleSize))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Toggle(isOn: .constant(isOn)) { EmptyView() }
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, Layout.rowPadding)
            .frame(height: Layout.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Full Access waits for the keyboard, as in Settings.
        .opacity(isOn || isNext ? 1 : 0.45)
        .allowsHitTesting(isNext)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isOn ? "On ✓" : "Off"))
        .accessibilityAddTraits(isNext ? .isButton : [])
        .accessibilityAction { if isNext { onTap() } }
    }
}

private enum Layout {
    static let top: CGFloat = 20.scaled
    static let cornerRadius: CGFloat = 30.scaled
    static let titleSize: CGFloat = 17.scaled
    static let titleToSwitches: CGFloat = 18.scaled
    static let cardRadius: CGFloat = 22.scaled
    static let rowHeight: CGFloat = 54.scaled
    static let rowPadding: CGFloat = 16.scaled
    static let switchesToDetail: CGFloat = 10.scaled
    static let detailToNote: CGFloat = 8.scaled
    static let detailToButton: CGFloat = 20.scaled
    static let buttonToFootnote: CGFloat = 13.scaled
}
