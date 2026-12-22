import SwiftUI

/// The keyboard's glass surface: the translucent white fill of the design's cards, chips and
/// round buttons, with a bright rim that fades from the top-left to the bottom-right, the way
/// light catches a sheet of glass. Use it through `.keyboardGlass(in:)`.
private struct KeyboardGlassBackground<S: InsettableShape>: ViewModifier {
    let shape: S
    var fill: Color = AppColor.keyboardGlass
    var showsRim = true

    func body(content: Content) -> some View {
        content
            .background(shape.fill(fill))
            .overlay {
                if showsRim {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [AppColor.keyboardGlassRim, AppColor.keyboardGlassRimFaint, AppColor.keyboardGlassRim.opacity(0.5)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// Puts the view on the keyboard's glass (cards, chips, round toolbar buttons).
    func keyboardGlass<S: InsettableShape>(in shape: S, fill: Color = AppColor.keyboardGlass, showsRim: Bool = true) -> some View {
        modifier(KeyboardGlassBackground(shape: shape, fill: fill, showsRim: showsRim))
    }
}

/// Text styles of the keyboard's toolbar and panels, measured on the 402 pt design.
enum KeyboardTextStyle {
    /// "Improve" in the toolbar's blue capsule.
    static let toolbarImprove = AppTextStyle(weight: .medium, size: 15, reference: .keyboard)
    /// Panel titles: "Improve", "Simplify", "Translate".
    static let panelTitle = AppTextStyle(weight: .bold, size: 19, tracking: -0.2, reference: .keyboard)
    /// "Select Language".
    static let listTitle = AppTextStyle(family: .system, weight: .semibold, size: 17, reference: .keyboard)
    /// Tone chips.
    static let chip = AppTextStyle(weight: .medium, size: 14, reference: .keyboard)
    /// The language button in panel headers.
    static let languageButton = AppTextStyle(family: .system, weight: .medium, size: 14.9, reference: .keyboard)
    /// "Option 1" above a rewritten option, "Original" / "Translated" above the texts.
    static let cardLabel = AppTextStyle(family: .system, weight: .regular, size: 11, reference: .keyboard)
    /// The rewritten or translated text.
    static let cardText = AppTextStyle(family: .system, weight: .regular, size: 16, reference: .keyboard)
    /// Rows of the language list.
    static let listRow = AppTextStyle(family: .system, weight: .regular, size: 16.5, reference: .keyboard)
    /// The Replace button.
    static let replace = AppTextStyle(family: .system, weight: .bold, size: 16, reference: .keyboard)
    /// The rewrites count in the toolbar's notice chip.
    static let noticeCount = AppTextStyle(weight: .semibold, size: 13, reference: .keyboard)
    /// "Refill" / "Update" in the notice chip's small button.
    static let noticeAction = AppTextStyle(weight: .semibold, size: 11.5, reference: .keyboard)
    /// A copied text on a Clipboard card.
    static let clipText = AppTextStyle(family: .system, weight: .regular, size: 15, reference: .keyboard)
}
