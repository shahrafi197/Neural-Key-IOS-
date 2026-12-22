import SwiftUI

/// "Select Language" (Figma › Keyboard/Default, Default-7 and Default-8): picks the language
/// of the open panel. Improve and Translate both use it; the controller knows which one is
/// open, so this view only draws the list.
struct PanelLanguageList: View {
    let controller: KeyboardController
    /// "keyboard.improve.languages" or "keyboard.translate.languages".
    let identifier: String

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Select Language")
                    .textStyle(KeyboardTextStyle.listTitle)
                    .foregroundStyle(AppColor.keyboardGlassText)
                HStack {
                    ToolbarCircleButton(
                        icon: .back,
                        iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                        label: "Back",
                        identifier: "\(identifier).back",
                        action: controller.hideLanguages
                    )
                    Spacer()
                }
            }
            .padding(.leading, PanelLayout.headerLeading)
            .padding(.trailing, PanelLayout.headerTrailing)
            .padding(.top, PanelLayout.panelTop)

            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(Array(controller.panelLanguages.enumerated()), id: \.element.id) { index, language in
                        if index > 0 {
                            Rectangle()
                                .fill(AppColor.keyboardGlassDivider)
                                .frame(height: 1)
                        }
                        row(language)
                    }
                }
                .clipShape(listShape)
                .keyboardGlass(in: listShape)
                .padding(.horizontal, PanelLayout.listInset)
                .padding(.top, PanelLayout.headerToContent)
                .padding(.bottom, PanelLayout.chipsToCards)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var listShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PanelLayout.listCornerRadius, style: .continuous)
    }

    private func row(_ language: RewriteLanguage) -> some View {
        let isSelected = language == controller.panelLanguage
        return Button {
            controller.selectLanguage(language)
        } label: {
            HStack {
                Text(verbatim: language.name)
                    .textStyle(KeyboardTextStyle.listRow)
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .singleLineLabel()
                Spacer()
                if isSelected {
                    KeyboardIconView(.checkmark, size: PanelLayout.listCheckSize)
                        .foregroundStyle(AppColor.keyboardAccent)
                } else if language.isDetect {
                    KeyboardIconView(.sparkle, size: PanelLayout.listCheckSize)
                        .foregroundStyle(AppColor.keyboardAccent)
                }
            }
            .padding(.horizontal, PanelLayout.listRowPadding)
            .frame(height: PanelLayout.listRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(identifier).\(language.id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
