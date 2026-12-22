import SwiftUI

/// Holding the globe button: the keyboard's languages (the ones turned on in the app), the one
/// it types in now ticked, and "Add languages", which opens the app's Keyboards screen. It looks
/// like the "Select Language" list of Improve and Translate.
struct KeyboardLanguagePanel: View {
    let controller: KeyboardController

    private static let identifier = "keyboard.languages"

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Keyboard Languages")
                    .textStyle(KeyboardTextStyle.listTitle)
                    .foregroundStyle(AppColor.keyboardGlassText)
                HStack {
                    ToolbarCircleButton(
                        icon: .back,
                        iconSize: CGSize(width: PanelLayout.backIconSize, height: PanelLayout.backIconSize),
                        label: "Back",
                        identifier: "\(Self.identifier).back",
                        action: controller.closePanel
                    )
                    Spacer()
                }
            }
            .padding(.leading, PanelLayout.headerLeading)
            .padding(.trailing, PanelLayout.headerTrailing)
            .padding(.top, PanelLayout.panelTop)

            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(controller.languages) { language in
                        row(language)
                        divider
                    }
                    addRow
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
        .accessibilityIdentifier(Self.identifier)
    }

    private var listShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PanelLayout.listCornerRadius, style: .continuous)
    }

    private var divider: some View {
        Rectangle()
            .fill(AppColor.keyboardGlassDivider)
            .frame(height: 1)
    }

    private func row(_ language: KeyboardLanguage) -> some View {
        let isSelected = language == controller.configuration.language
        return Button {
            controller.selectKeyboardLanguage(language)
        } label: {
            HStack {
                Text(verbatim: language.nativeName)
                    .textStyle(KeyboardTextStyle.listRow)
                    .foregroundStyle(AppColor.keyboardGlassText)
                    .singleLineLabel()
                Spacer()
                if isSelected {
                    KeyboardIconView(.checkmark, size: PanelLayout.listCheckSize)
                        .foregroundStyle(AppColor.keyboardAccent)
                }
            }
            .padding(.horizontal, PanelLayout.listRowPadding)
            .frame(height: PanelLayout.listRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(Self.identifier).\(language.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var addRow: some View {
        Button(action: controller.addKeyboardLanguages) {
            HStack {
                Text("Add Languages")
                    .textStyle(KeyboardTextStyle.listRow)
                    .foregroundStyle(AppColor.keyboardAccent)
                    .singleLineLabel()
                Spacer()
                KeyboardIconView(.plus, size: PanelLayout.listCheckSize)
                    .foregroundStyle(AppColor.keyboardAccent)
            }
            .padding(.horizontal, PanelLayout.listRowPadding)
            .frame(height: PanelLayout.listRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(Self.identifier).add")
    }
}
