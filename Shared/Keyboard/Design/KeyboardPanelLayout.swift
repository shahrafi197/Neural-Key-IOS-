import CoreGraphics
import Foundation

/// Sizes of the toolbar and the panels (Improve, Translate, Select Language),
/// measured on the Figma keyboard frames (402 pt wide) and scaled to the screen.
///
/// Values marked "design pt" are passed to `KeyboardIconView`, which scales them itself; all
/// other values are already scaled.
enum PanelLayout {
    // Toolbar
    static let edgeInset: CGFloat = 8.keyboardScaled
    static let toolbarSpacing: CGFloat = 8.keyboardScaled
    /// As a system keyboard iOS already leaves about 26 pt of its glass above the keyboard's
    /// view on iOS 26 (the native keyboard has the same space above its keys), so the top row
    /// sits almost at the view's top there.
    static let systemKeyboardTopTrim: CGFloat = Bundle.main.bundlePath.hasSuffix(".appex") ? 16.keyboardScaled : 0
    /// Before iOS 26 the keyboard's view starts right at its square top edge, with no glass
    /// above it, so the top row moves down this much (into the space above the keys) instead of
    /// touching the edge. The keyboard's height stays the same.
    /// iOS 27 sometimes starts its glass right at the keyboard's view too (seen on the simulator
    /// after switching keyboards), so there the row moves down a little as well.
    static let preGlassTopGap: CGFloat = {
        guard Bundle.main.bundlePath.hasSuffix(".appex") else { return 0 }
        if #available(iOS 27.0, *) { return 6.keyboardScaled }
        if #available(iOS 26.0, *) { return 0 }
        return 8.keyboardScaled
    }()
    /// From the keyboard's top edge to the toolbar's buttons.
    static let toolbarTop: CGFloat = 17.5.keyboardScaled - systemKeyboardTopTrim + preGlassTopGap
    static let circle: CGFloat = 36.keyboardScaled
    static let improveWidth: CGFloat = 102.keyboardScaled
    static let improvePadding: CGFloat = 11.keyboardScaled
    static let improveIconToText: CGFloat = 6.keyboardScaled

    // Panel header: Back, title, language button
    static let panelTop: CGFloat = 17.5.keyboardScaled - systemKeyboardTopTrim + preGlassTopGap
    static let headerLeading: CGFloat = 6.keyboardScaled
    static let headerTrailing: CGFloat = 10.keyboardScaled
    static let headerSpacing: CGFloat = 10.keyboardScaled
    static let headerToContent: CGFloat = 20.keyboardScaled
    static let backIconSize: CGFloat = 19 // design pt

    static let languageHeight: CGFloat = 34.keyboardScaled
    /// The same space on both sides of the language button and the tone chips (the design has
    /// 11 pt before the icon and 9 pt after the last item, which looks lopsided).
    static let languagePadding: CGFloat = 11.keyboardScaled
    static let languageSpacing: CGFloat = 6.keyboardScaled
    static let languageIconSize: CGFloat = 17 // design pt
    static let languageChevronSize: CGFloat = 14 // design pt

    // Tone chips
    static let chipHeight: CGFloat = 34.keyboardScaled
    static let chipSpacing: CGFloat = 8.keyboardScaled
    static let chipPadding: CGFloat = 11.keyboardScaled
    static let chipIconSize: CGFloat = 16 // design pt
    static let chipIconToText: CGFloat = 6.keyboardScaled

    // Glass cards (Improve options, Translate texts)
    static let chipsToCards: CGFloat = 10.keyboardScaled
    static let cardSpacing: CGFloat = 6.keyboardScaled
    static let cardMinHeight: CGFloat = 54.keyboardScaled
    static let cardCornerRadius: CGFloat = 14.keyboardScaled
    static let cardPadding: CGFloat = 14.keyboardScaled
    static let cardTopPadding: CGFloat = 10.keyboardScaled
    static let cardBottomPadding: CGFloat = 8.keyboardScaled
    static let cardLabelToText: CGFloat = 2.keyboardScaled
    static let copyIconSize: CGFloat = 18 // design pt
    static let copyTrailing: CGFloat = 12.keyboardScaled

    // Translate
    static let translateCardHeight: CGFloat = 68.keyboardScaled
    static let translateLabelToText: CGFloat = 8.keyboardScaled
    static let translateCardVertical: CGFloat = 12.keyboardScaled
    static let swapDiameter: CGFloat = 32 // design pt
    static let swapIconSize: CGFloat = 16 // design pt
    static let actionsTop: CGFloat = 8.keyboardScaled
    static let actionDiameter: CGFloat = 40 // design pt
    static let replaceWidth: CGFloat = 100.keyboardScaled
    static let replaceHeight: CGFloat = 40.keyboardScaled

    // Select Language
    static let listRowHeight: CGFloat = 43.6.keyboardScaled
    static let listInset: CGFloat = 12.keyboardScaled
    static let listRowPadding: CGFloat = 16.5.keyboardScaled
    static let listCornerRadius: CGFloat = 22.keyboardScaled
    static let listCheckSize: CGFloat = 15 // design pt

}
