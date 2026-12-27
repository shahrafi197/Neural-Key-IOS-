import SwiftUI

enum KeyboardMetrics {
    /// The row above the keys (toolbar, suggestions): 71 pt in the Figma keyboard
    /// frames (Keyboard/Default), with its 36 pt controls 17.5 pt below the top edge.
    static let suggestionBarHeight: CGFloat = 71.keyboardScaled - PanelLayout.systemKeyboardTopTrim
    static let compactTopInset: CGFloat = 16.keyboardScaled
    static let bottomAreaHeight: CGFloat = 80.keyboardScaled
    /// Space under the last row of keys, above iOS's globe and microphone row. Measured on the
    /// iPhone keyboard (Pro Max simulator): its last row ends 5 pt above that row, so the rows of
    /// both keyboards sit at the same height when switching between them.
    static let systemKeyboardBottomInset: CGFloat = 5
    static let systemIconCenterOffset: CGFloat = 39.5.keyboardScaled
    /// The iPhone keyboard's keys are 45 pt tall on every big phone (measured on the Pro Max: 45 pt
    /// keys, 11 pt apart); they only get shorter on narrower phones.
    static let rowHeight: CGFloat = min(KeyboardLayout.rowHeight, KeyboardLayout.rowHeight.keyboardScaled)
    static let rowSpacing: CGFloat = KeyboardLayout.rowSpacing.keyboardScaled

    static let phoneTopInset: CGFloat = 18.keyboardScaled
    static let phoneBottomHeight: CGFloat = 74.keyboardScaled
    static let phoneRowHeight: CGFloat = KeyboardLayout.phoneRowHeight.keyboardScaled
    static let phoneRowSpacing: CGFloat = KeyboardLayout.phoneRowSpacing.keyboardScaled

    static let keyCornerRadius: CGFloat = 8.5.keyboardScaled
    static let panelTopCornerRadius: CGFloat = 27.keyboardScaled

    static let letterFontSize: CGFloat = 25.keyboardScaled
    /// Capitals against small letters, as the iPhone keyboard draws them.
    static let capitalScale: CGFloat = 0.87
    static let letterBaselineNudge: CGFloat = -2.4.keyboardScaled
    static let symbolFontSize: CGFloat = 22.keyboardScaled
    static let symbolBaselineNudge: CGFloat = 0.7.keyboardScaled
    static let functionFontSize: CGFloat = 16.keyboardScaled
    static let shiftIconSize: CGFloat = 19.keyboardScaled
    static let deleteIconSize: CGFloat = 17.keyboardScaled
    static let returnIconSize: CGFloat = 18.keyboardScaled
    /// The emoji key's face: 19 pt on the iPhone keyboard (Pro Max).
    static let emojiIconSize: CGFloat = 17.4.keyboardScaled
    static let goIconSize: CGFloat = 18.keyboardScaled
    static let systemIconSize: CGFloat = 28.5.keyboardScaled

    /// From the keyboard's right edge.
    static let micCenterInset: CGFloat = 42.keyboardScaled

    static let suggestionFontSize: CGFloat = 17.5.keyboardScaled
    static let suggestionDividerHeight: CGFloat = 24.keyboardScaled

    static let phoneDigitFontSize: CGFloat = 24.keyboardScaled
    /// The language code at the space bar's side (EN).
    static let spaceLanguageFontSize: CGFloat = 11.keyboardScaled
    static let spaceLanguageInset: CGFloat = 10.keyboardScaled
    /// The 12/34 key on the 123 keys: two small lines, almost touching.
    static let numberPadKeyFontSize: CGFloat = 12.5.keyboardScaled
    static let numberPadKeyLineSpacing: CGFloat = -3.keyboardScaled
    static let phoneLetterFontSize: CGFloat = 10.keyboardScaled
    static let phoneLetterTracking: CGFloat = 2.keyboardScaled
    static let phoneSymbolFontSize: CGFloat = 21.keyboardScaled
    static let phoneDeleteIconSize: CGFloat = 19.keyboardScaled
    static let phoneToggleIconSize: CGFloat = 16.keyboardScaled
    static let phoneToggleSpacing: CGFloat = 2.keyboardScaled
    static let phoneLabelNudge: CGFloat = -1.5.keyboardScaled

    /// The pressed-key bubble, measured on the iPhone keyboard (Pro Max simulator): it rises
    /// 68.3 pt above the key, is 11.8 pt wider on each side, and its letter is 38.4 pt. Like the
    /// keys, it only gets smaller on narrower phones.
    static let popupExtraHeight: CGFloat = min(68.3, 68.3.keyboardScaled)
    static let popupOverhang: CGFloat = min(11.8, 11.8.keyboardScaled)
    static let popupNeckHeight: CGFloat = 10.keyboardScaled
    static let popupCornerRadius: CGFloat = 10.keyboardScaled
    static let popupFontSize: CGFloat = min(38.4, 38.4.keyboardScaled)
    static let alternateWidth: CGFloat = 34.keyboardScaled
    static let alternateFontSize: CGFloat = 26.keyboardScaled

    /// The heights that change with the phone's orientation. Landscape follows the native iOS
    /// keyboard in landscape (measured on an iPhone Pro Max): 26 pt keys 8 pt apart, and a
    /// shorter row above them.
    struct Vertical: Equatable {
        let rowHeight: CGFloat
        let rowSpacing: CGFloat
        let suggestionBarHeight: CGFloat
        let toolbarTop: CGFloat
        let systemBottomInset: CGFloat
    }

    static let portrait = Vertical(
        rowHeight: rowHeight,
        rowSpacing: rowSpacing,
        suggestionBarHeight: suggestionBarHeight,
        toolbarTop: PanelLayout.toolbarTop,
        systemBottomInset: systemKeyboardBottomInset
    )

    static let landscape = Vertical(
        rowHeight: 26,
        rowSpacing: 8,
        suggestionBarHeight: 40,
        toolbarTop: 3,
        systemBottomInset: 4
    )

    /// In landscape the toolbar's round buttons, pills and text are drawn this much smaller, to
    /// sit with the shorter keys.
    static let landscapeToolbarScale: CGFloat = 0.78

    /// Letter size against the design's. The native keyboard's letters are the same size on
    /// every iPhone, while the design's sizes grow with the screen's width: measured on an iPhone
    /// Pro Max (440 pt), ours were about 10% too big in portrait and a further 10% in landscape,
    /// so the letters keep the Pro Max size on every iPhone (on a 390 pt iPhone they were 12% too
    /// small).
    static func letterScale(systemKeyboard: Bool, landscape: Bool) -> CGFloat {
        guard systemKeyboard else { return 1 }
        return (landscape ? 0.79 : 0.91) * nativeSizeScale(systemKeyboard: true)
    }

    /// The same for the other keys' labels (123, ABC, the emoji and delete icons): the size they
    /// have on an iPhone Pro Max, where they match the native keys, on every iPhone.
    static func nativeSizeScale(systemKeyboard: Bool) -> CGFloat {
        guard systemKeyboard else { return 1 }
        return (440 / KeyboardLayout.designWidth) / AppScale.keyboardFactor
    }

    /// The Improve button folding into its round button (typing) and back (Close). DEBUG builds
    /// slow it down with `-NKSlowTopRowMorph YES`, for screenshots in the middle of it.
    static var topRowMorph: Animation {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "NKSlowTopRowMorph") {
            return .easeInOut(duration: 3)
        }
        #endif
        return .spring(response: 0.35, dampingFraction: 0.86)
    }

    /// Landscape sizes only for the system keyboard's text layouts (the app is portrait only).
    static func vertical(for configuration: KeyboardConfiguration, landscape: Bool) -> Vertical {
        landscape && configuration.placement == .systemKeyboard && configuration.type == .text ? Self.landscape : portrait
    }

    static func bottomHeight(for configuration: KeyboardConfiguration, landscape: Bool = false) -> CGFloat {
        configuration.placement == .systemKeyboard
            ? vertical(for: configuration, landscape: landscape).systemBottomInset
            : bottomAreaHeight
    }

    static func height(for configuration: KeyboardConfiguration, landscape: Bool = false) -> CGFloat {
        switch configuration.type {
        case .phonePad:
            return phoneTopInset + 4 * phoneRowHeight + 3 * phoneRowSpacing + phoneBottomHeight
        case .text:
            let v = vertical(for: configuration, landscape: landscape)
            return (configuration.showsSuggestions ? v.suggestionBarHeight : compactTopInset)
                + 4 * v.rowHeight + 3 * v.rowSpacing + bottomHeight(for: configuration, landscape: landscape)
        }
    }
}
