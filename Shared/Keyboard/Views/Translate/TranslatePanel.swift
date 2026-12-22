import SwiftUI

/// The Translate panel, shown in place of the keys (Figma › Keyboard/Default, Default-12 and
/// Default-13): the typed text and its translation on two glass cards with a swap button
/// between them, then Copy and Replace.
struct TranslatePanel: View {
    let controller: KeyboardController

    private var session: TranslateSession {
        controller.translate
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: Text("Translate"),
                titleIdentifier: "keyboard.translate.title",
                backIdentifier: "keyboard.translate.back",
                languageName: session.language.shortName,
                languageIdentifier: "keyboard.translate.language",
                onBack: controller.closePanel,
                onLanguage: controller.showLanguages
            )
            .padding(.top, PanelLayout.panelTop)
            ScrollView(.vertical) {
                content
                    .padding(.horizontal, PanelLayout.edgeInset)
                    .padding(.top, PanelLayout.headerToContent)
                    .padding(.bottom, PanelLayout.cardSpacing)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.translate")
    }

    @ViewBuilder
    private var content: some View {
        if case .failed(let message) = session.phase {
            PanelMessageCard(
                message: message,
                identifier: "keyboard.translate.message",
                retryIdentifier: "keyboard.translate.retry",
                onRetry: session.retry
            )
        } else {
            VStack(spacing: PanelLayout.actionsTop) {
                cards
                actions
            }
        }
    }

    /// Original above Translated, with the swap button over the gap between them.
    private var cards: some View {
        VStack(spacing: PanelLayout.cardSpacing) {
            TranslateCard(label: "Original", text: session.original, identifier: "keyboard.translate.original")
            if let translation = session.translation {
                TranslateCard(label: "Translated", text: translation, identifier: "keyboard.translate.result")
            } else {
                ShimmerCard(height: PanelLayout.translateCardHeight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Translating"))
                    .accessibilityIdentifier("keyboard.translate.loading")
            }
        }
        .overlay {
            ToolbarCircleButton(
                icon: .swap,
                iconSize: CGSize(width: PanelLayout.swapIconSize, height: PanelLayout.swapIconSize),
                diameter: PanelLayout.swapDiameter,
                label: "Swap",
                identifier: "keyboard.translate.swap",
                action: controller.swapTranslation
            )
            .disabled(session.translation == nil)
        }
    }

    private var actions: some View {
        HStack {
            ToolbarCircleButton(
                icon: .copy,
                iconSize: CGSize(width: PanelLayout.copyIconSize, height: PanelLayout.copyIconSize),
                diameter: PanelLayout.actionDiameter,
                label: "Copy",
                identifier: "keyboard.translate.copy",
                action: controller.copyTranslation
            )
            Spacer()
            Button(action: controller.applyTranslation) {
                Text("Replace")
                    .textStyle(KeyboardTextStyle.replace)
                    .foregroundStyle(AppColor.keyboardAccentText)
                    .singleLineLabel()
                    .frame(width: PanelLayout.replaceWidth, height: PanelLayout.replaceHeight)
                    .background(Capsule().fill(AppColor.keyboardReplace))
                    .keyboardGlass(in: Capsule(), fill: .clear)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("keyboard.translate.replace")
        }
        .disabled(session.translation == nil)
    }
}

/// "Original" or "Translated" above the text, on a glass card.
private struct TranslateCard: View {
    let label: LocalizedStringKey
    let text: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: PanelLayout.translateLabelToText) {
            Text(label)
                .textStyle(KeyboardTextStyle.cardLabel)
                .foregroundStyle(AppColor.keyboardGlassSecondaryText)
            Text(verbatim: text)
                .textStyle(KeyboardTextStyle.cardText)
                .foregroundStyle(AppColor.keyboardGlassText)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, PanelLayout.cardPadding)
        .padding(.vertical, PanelLayout.translateCardVertical)
        .frame(maxWidth: .infinity, minHeight: PanelLayout.translateCardHeight, alignment: .leading)
        .keyboardGlass(in: PanelShape.card)
    }
}
