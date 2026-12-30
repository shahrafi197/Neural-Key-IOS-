import SwiftUI

/// The Improve panel, shown in place of the keys (Figma › Keyboard/Default, Default-4 to
/// Default-11): a header with Back, the tone's name and the output language; a row of tone
/// chips ending with Add Tone; and three rewritten options on glass cards, or shimmering glass
/// placeholders while the AI works.
struct ImprovePanel: View {
    let controller: KeyboardController

    private var session: ImproveSession {
        controller.improve
    }

    private var keyboardLanguage: KeyboardLanguage {
        controller.configuration.language
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(
                title: Text(verbatim: session.tone.title(in: keyboardLanguage))
                    .tallScriptRoom(for: KeyboardTextStyle.panelTitle, locale: keyboardLanguage.locale),
                titleIdentifier: "keyboard.improve.title",
                backIdentifier: "keyboard.improve.back",
                languageName: session.language.shortName,
                languageIdentifier: "keyboard.improve.language",
                onBack: controller.closePanel,
                onLanguage: controller.showLanguages
            )
            .padding(.top, PanelLayout.panelTop)
            ToneChipsRow(
                tones: session.tones,
                selected: session.tone,
                language: keyboardLanguage,
                onSelect: controller.selectTone,
                onAdd: controller.openAddTone
            )
            .padding(.top, PanelLayout.headerToContent)
            ScrollView(.vertical) {
                content
                    .padding(.horizontal, PanelLayout.edgeInset)
                    .padding(.top, PanelLayout.chipsToCards)
                    .padding(.bottom, PanelLayout.cardSpacing)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyboard.improve")
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .loading:
            VStack(spacing: PanelLayout.cardSpacing) {
                ForEach(0..<AIConfiguration.Rewrite.optionCount, id: \.self) { _ in
                    ShimmerCard()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Improving your text"))
            .accessibilityIdentifier("keyboard.improve.loading")
        case .loaded(let options):
            VStack(spacing: PanelLayout.cardSpacing) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    RewriteOptionCard(number: index + 1, language: keyboardLanguage, text: option) {
                        controller.applyRewrite(option)
                    } onCopy: {
                        controller.copyRewrite(option)
                    }
                }
            }
        case .failed(let message):
            PanelMessageCard(
                message: message,
                identifier: "keyboard.improve.message",
                retryIdentifier: "keyboard.improve.retry",
                onRetry: session.retry
            )
        }
    }
}

/// The horizontally scrolling tone chips. The picked one is blue with a tick; the last chip,
/// Add Tone, opens the app's AI Tones screen.
private struct ToneChipsRow: View {
    let tones: [RewriteTone]
    let selected: RewriteTone
    /// The language the keyboard types in, which the chips' names are in.
    let language: KeyboardLanguage
    let onSelect: @MainActor (RewriteTone) -> Void
    let onAdd: @MainActor () -> Void

    /// True once the row is scrolled to its end: the fade goes away so Add Tone keeps the same
    /// clear space after it as the first chip has before it.
    @State private var isAtEnd = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: PanelLayout.chipSpacing) {
                    ForEach(tones) { tone in
                        KeyboardToneChip(
                            icon: KeyboardIcon.image(for: tone),
                            title: chipTitle(tone.title(in: language)),
                            isSelected: tone == selected,
                            identifier: "keyboard.improve.tone.\(tone.id)"
                        ) {
                            onSelect(tone)
                        }
                        .id(tone.id)
                    }
                    KeyboardToneChip(
                        icon: KeyboardIcon.plus.image,
                        title: chipTitle(KeyboardStrings.string("Add Tone", in: language)),
                        isSelected: false,
                        identifier: "keyboard.improve.addTone",
                        action: onAdd
                    )
                }
                .padding(.horizontal, PanelLayout.edgeInset)
            }
            .scrollIndicators(.hidden)
            .modifier(ScrollEndReader(isAtEnd: $isAtEnd))
            .frame(height: PanelLayout.chipHeight)
            // The design fades the chips out at the trailing edge, hinting that the row scrolls.
            .mask(
                LinearGradient(
                    stops: [.init(color: .black, location: 0.92), .init(color: isAtEnd ? .black : .clear, location: 1)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .onChange(of: selected) { _, tone in
                withAnimation { proxy.scrollTo(tone.id, anchor: .center) }
            }
        }
    }

    private func chipTitle(_ name: String) -> Text {
        Text(verbatim: name).tallScriptRoom(for: KeyboardTextStyle.chip, locale: language.locale)
    }
}

/// Reports whether a horizontal scroll view is at its end (iOS 18 and later; on iOS 17 the
/// fade simply stays).
private struct ScrollEndReader: ViewModifier {
    @Binding var isAtEnd: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.x + geometry.containerSize.width >= geometry.contentSize.width - 1
            } action: { _, atEnd in
                withAnimation(.easeOut(duration: 0.15)) { isAtEnd = atEnd }
            }
        } else {
            content
        }
    }
}

/// One chip: glass with a grey icon, or blue with a white icon when picked. No outline in
/// either look (light and dark).
private struct KeyboardToneChip: View {
    let icon: Image
    let title: Text
    let isSelected: Bool
    let identifier: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: PanelLayout.chipIconToText) {
                KeyboardIconView(image: icon, size: CGSize(width: PanelLayout.chipIconSize, height: PanelLayout.chipIconSize))
                    .foregroundStyle(isSelected ? AppColor.keyboardAccentText : AppColor.keyboardGlassMutedIcon)
                title
                    .textStyle(KeyboardTextStyle.chip)
                    .foregroundStyle(isSelected ? AppColor.keyboardAccentText : AppColor.keyboardGlassText)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, PanelLayout.chipPadding)
            .frame(height: PanelLayout.chipHeight)
            .modifier(ChipBackground(isSelected: isSelected))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private struct ChipBackground: ViewModifier {
        let isSelected: Bool

        func body(content: Content) -> some View {
            if isSelected {
                content.background(Capsule().fill(AppColor.keyboardAccent))
            } else {
                content.keyboardGlass(in: Capsule(), showsRim: false)
            }
        }
    }
}

/// One rewritten option on a glass card: tap it to put it in the text field, or copy it.
private struct RewriteOptionCard: View {
    let number: Int
    let language: KeyboardLanguage
    let text: String
    let onApply: @MainActor () -> Void
    let onCopy: @MainActor () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: PanelLayout.cardPadding) {
            Button(action: onApply) {
                VStack(alignment: .leading, spacing: PanelLayout.cardLabelToText) {
                    Text(verbatim: KeyboardStrings.option(number, in: language))
                        .tallScriptRoom(for: KeyboardTextStyle.cardLabel, locale: language.locale)
                        .textStyle(KeyboardTextStyle.cardLabel)
                        .foregroundStyle(AppColor.keyboardGlassSecondaryText)
                    Text(verbatim: text)
                        .textStyle(KeyboardTextStyle.cardText)
                        .foregroundStyle(AppColor.keyboardGlassText)
                        .multilineTextAlignment(.leading)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("keyboard.improve.option.\(number)")

            PanelCopyButton(identifier: "keyboard.improve.copy.\(number)", action: onCopy)
        }
        .padding(.leading, PanelLayout.cardPadding)
        .padding(.trailing, PanelLayout.copyTrailing - 7.keyboardScaled)
        .padding(.top, PanelLayout.cardTopPadding)
        .padding(.bottom, PanelLayout.cardBottomPadding)
        .frame(minHeight: PanelLayout.cardMinHeight)
        .keyboardGlass(in: PanelShape.card)
    }
}
