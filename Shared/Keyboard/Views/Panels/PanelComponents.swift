import SwiftUI

// Pieces shared by the keyboard's panels (Improve, Translate, Select Language), so every panel
// looks the same and a design change is made in one place.

/// Shapes of the panels.
enum PanelShape {
    /// The glass cards (options, translation, messages).
    static var card: RoundedRectangle {
        RoundedRectangle(cornerRadius: PanelLayout.cardCornerRadius, style: .continuous)
    }
}

/// The top of a panel: a round Back button, the panel's title and the language button.
struct PanelHeader: View {
    let title: Text
    let titleIdentifier: String
    let backIdentifier: String
    let languageName: String
    let languageIdentifier: String
    let onBack: @MainActor () -> Void
    let onLanguage: @MainActor () -> Void

    var body: some View {
        HStack(spacing: PanelLayout.headerSpacing) {
            ToolbarCircleButton(
                icon: .back,
                iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                label: "Back",
                identifier: backIdentifier,
                action: onBack
            )
            title
                .textStyle(KeyboardTextStyle.panelTitle)
                .foregroundStyle(AppColor.keyboardGlassText)
                .singleLineLabel(minimumScale: 0.7)
                .accessibilityIdentifier(titleIdentifier)
            Spacer(minLength: 0)
            PanelLanguageButton(name: languageName, identifier: languageIdentifier, action: onLanguage)
        }
        .padding(.leading, PanelLayout.headerLeading)
        .padding(.trailing, PanelLayout.headerTrailing)
    }
}

/// "文A English ⌃⌄": opens the language list.
struct PanelLanguageButton: View {
    let name: String
    let identifier: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PanelLayout.languageSpacing) {
                KeyboardIconView(.language, size: PanelLayout.languageIconSize)
                    .foregroundStyle(AppColor.keyboardAccent)
                Text(verbatim: name)
                    .textStyle(KeyboardTextStyle.languageButton)
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .singleLineLabel()
                KeyboardIconView(.upDown, size: PanelLayout.languageChevronSize)
                    .foregroundStyle(AppColor.keyboardGlassMutedIcon)
            }
            .padding(.horizontal, PanelLayout.languagePadding)
            .frame(height: PanelLayout.languageHeight)
            .keyboardGlass(in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityIdentifier(identifier)
    }
}

/// The copy button of a card; shows a tick for a moment after copying.
struct PanelCopyButton: View {
    let identifier: String
    let action: @MainActor () -> Void

    @State private var didCopy = false

    var body: some View {
        Button {
            action()
            didCopy = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                didCopy = false
            }
        } label: {
            KeyboardIconView(didCopy ? .checkmark : .copy, size: PanelLayout.copyIconSize)
                .foregroundStyle(didCopy ? AppColor.keyboardAccent : AppColor.keyboardGlassMutedIcon)
                .frame(width: 32.keyboardScaled, height: 32.keyboardScaled)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Copy"))
        .accessibilityIdentifier(identifier)
    }
}

/// A glass placeholder card with light sweeping across it while the AI works.
struct ShimmerCard: View {
    var height: CGFloat = PanelLayout.cardMinHeight

    @State private var phase: CGFloat = -0.6

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [.clear, AppColor.keyboardShimmer, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: proxy.size.width * 0.45)
                    .offset(x: phase * proxy.size.width)
                }
                .clipShape(PanelShape.card)
                .allowsHitTesting(false)
            }
            // The design's placeholders are brighter at the top-left and fade to the right.
            .keyboardGlass(
                in: PanelShape.card,
                fill: AppColor.keyboardGlass.opacity(0.75)
            )
            .background(
                LinearGradient(
                    colors: [AppColor.keyboardShimmer, .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .clipShape(PanelShape.card)
            )
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    phase = 1.2
                }
            }
    }
}

/// Shown in place of a panel's results when they can't be loaded, with a way to try again.
struct PanelMessageCard: View {
    let message: String
    let identifier: String
    let retryIdentifier: String
    let onRetry: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10.keyboardScaled) {
            Text(verbatim: message)
                .textStyle(KeyboardTextStyle.cardText)
                .foregroundStyle(AppColor.keyboardGlassText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
            Button(action: onRetry) {
                Text("Try Again")
                    .textStyle(KeyboardTextStyle.chip)
                    .foregroundStyle(AppColor.keyboardAccentText)
                    .padding(.horizontal, PanelLayout.chipPadding)
                    .frame(height: PanelLayout.chipHeight - 4.keyboardScaled)
                    .background(Capsule().fill(AppColor.keyboardAccent))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(retryIdentifier)
        }
        .padding(PanelLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .keyboardGlass(in: PanelShape.card)
    }
}
