import SwiftUI
import UIKit

struct KeyboardKeyView: View {
    let key: KeyboardKey
    let size: CGSize
    let edge: KeyEdge
    let expandsAlternatesLeading: Bool
    /// From the key to the keyboard's left and right edges: a held key's bubble stays inside them.
    var leadingRoom: CGFloat = 0
    var trailingRoom: CGFloat = 0
    let hitInsets: EdgeInsets
    /// How far the bubble may rise above the key (less on the top row, so it stays inside the
    /// keyboard: iOS cuts off whatever a keyboard extension draws above itself).
    var popupRise: CGFloat = KeyboardMetrics.popupExtraHeight
    let controller: KeyboardController

    @State private var isPressed = false
    @State private var alternates: [String] = []
    @State private var selectedAlternate = 0
    /// The one the bubble starts on: it stays picked until the finger really moves.
    @State private var firstAlternate = 0
    @State private var longPressTask: Task<Void, Never>?
    /// Keeps the key bubble up briefly after release so even the quickest tap shows it, as on iOS.
    @State private var isLingering = false
    @State private var lingerTask: Task<Void, Never>?
    /// Where the finger went down (for sliding on the space bar and over a held key's bubble).
    @State private var touchStart: CGPoint = .zero

    private var isPhonePad: Bool {
        controller.layer == .phoneDigits || controller.layer == .phoneSymbols
    }

    /// The phone pad or the number pad: big keys that highlight when pressed, with no bubble
    /// or accents.
    private var isPad: Bool {
        isPhonePad || controller.layer == .numberPad
    }

    private var characterValue: String? {
        if case .character(let value) = key.action { return value }
        return nil
    }

    private var displayedCharacter: String? {
        guard let value = characterValue else { return nil }
        let shown = controller.layer == .letters && controller.isUppercase ? controller.configuration.language.shifted(value) : value
        return Self.keyCap(shown)
    }

    /// What a key shows for what it types, as on the iPhone: curly quotes for " and ', and a
    /// vowel mark (ً ُ ّ) on a dotted circle.
    static func keyCap(_ value: String) -> String {
        switch value {
        case "\"": return "\u{201D}"
        case "'": return "\u{2019}"
        // Hindi's invisible joiners (on ्), with the iPhone's signs for them.
        case "\u{200C}": return "\u{2297}"
        case "\u{200D}": return "\u{2295}"
        default:
            let isMark = value.unicodeScalars.count == 1
                && value.unicodeScalars.first.map { $0.properties.generalCategory == .nonspacingMark } == true
            return isMark ? "\u{25CC}" + value : value
        }
    }

    /// An Extended Arabic-Indic digit (۰ to ۹) on the Urdu keyboard.
    private var showsUrduDigit: Bool {
        guard controller.configuration.language == .urdu,
              let scalar = characterValue?.unicodeScalars.first else { return false }
        return (0x06F0...0x06F9).contains(scalar.value)
    }

    /// Labels of the system keyboard keep the native size on every iPhone (see `KeyboardMetrics`).
    private var nativeSizeScale: CGFloat {
        KeyboardMetrics.nativeSizeScale(systemKeyboard: controller.configuration.placement == .systemKeyboard)
    }

    /// The iPhone draws • as a big dot.
    private var characterScale: CGFloat {
        if characterValue == "•" { return 1.6 }
        return controller.layer == .letters ? controller.configuration.language.letterFontScale : 1
    }

    /// A capital letter: the iPhone keyboard draws capitals smaller than small letters (their
    /// cap height is 87% of ours at the same size), so they sit like the native keys.
    private var showsCapital: Bool {
        guard let value = characterValue, controller.layer == .letters, controller.isUppercase else { return false }
        return value.uppercased() != value.lowercased()
    }

    private var isHighlighted: Bool {
        isPressed || isLingering || controller.configuration.previewKeyID == key.id
    }

    /// Only the latest key pressed shows its bubble (`bubbleKeyID` is read only while this key
    /// is down, so other keys don't redraw on every press).
    private var showsPopup: Bool {
        isHighlighted && displayedCharacter != nil && !isPad && alternates.isEmpty
            && (controller.configuration.previewKeyID == key.id || controller.bubbleKeyID == key.id)
    }

    var body: some View {
        keyFace
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottomLeading) {
                if showsPopup, let displayedCharacter {
                    KeyPopup(label: displayedCharacter, keySize: size, edge: edge, rise: popupRise)
                } else if isPressed, !alternates.isEmpty {
                    KeyAlternatesPopup(
                        alternates: alternates,
                        selectedIndex: selectedAlternate,
                        keySize: size,
                        layout: alternatesLayout
                    )
                }
            }
            .padding(hitInsets)
            .contentShape(Rectangle())
            // UIKit touches, not a SwiftUI gesture: from iOS 27 a zero-distance DragGesture drops
            // the second of two quick taps on a key (shift's caps lock, space's period, "ll").
            .overlay {
                KeyTouchSurface(
                    onBegan: pressBegan,
                    onMoved: pressMoved,
                    onEnded: pressEnded,
                    onCancelled: pressCancelled
                )
            }
            .zIndex(isHighlighted ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel(Text(accessibilityLabel))
            .accessibilityValue(Text(verbatim: key.action == .space ? spaceLanguage.shortCode : ""))
            .accessibilityAddTraits(.isKeyboardKey)
            .accessibilityIdentifier("keyboard.\(key.id)")
    }

    @ViewBuilder
    private var keyFace: some View {
        let shape = RoundedRectangle(cornerRadius: KeyboardMetrics.keyCornerRadius, style: .continuous)
        switch key.style {
        case .transparent:
            label
                .background(shape.fill(isHighlighted ? AppColor.keyboardKeyPressed : .clear))
        case .primary:
            label
                .background(shape.fill(isHighlighted ? AppColor.keyboardPrimaryPressed : AppColor.keyboardPrimary))
        case .function:
            label
                .background(shape.fill(isHighlighted ? AppColor.keyboardKeyPressed : AppColor.keyboardKey))
        case .character:
            label
                .background(shape.fill(isHighlighted && isPad ? AppColor.keyboardKeyPressed : AppColor.keyboardKey))
        }
    }

    @ViewBuilder
    private var label: some View {
        switch key.action {
        case .character:
            if isPad {
                phoneLabel
            } else {
                Text(displayedCharacter ?? "")
                    .font(.system(
                        size: (controller.layer == .letters ? KeyboardMetrics.letterFontSize : KeyboardMetrics.symbolFontSize)
                            * (showsCapital ? KeyboardMetrics.capitalScale : 1)
                            * characterScale
                            * KeyboardMetrics.letterScale(
                                systemKeyboard: controller.configuration.placement == .systemKeyboard,
                                landscape: controller.isLandscape
                            )
                    ))
                    .foregroundStyle(AppColor.keyboardLabel)
                    // Urdu digits (۴ ۶ ۷) take their Urdu shapes, as on the iPhone. Only the
                    // digits: typeset in Urdu, letters and signs turn Nastaliq, which the iPhone's
                    // keys don't use.
                    .typesettingLanguage(Locale.Language(identifier: "ur"), isEnabled: showsUrduDigit)
                    .offset(y: controller.isLandscape ? 0
                        : (controller.layer == .letters ? KeyboardMetrics.letterBaselineNudge : KeyboardMetrics.symbolBaselineNudge))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(showsPopup ? 0 : 1)
            }
        case .shift:
            symbol(shiftSymbol, size: KeyboardMetrics.shiftIconSize, weight: .medium, color: AppColor.keyboardLabel)
        case .backspace:
            symbol("delete.left", size: isPad ? KeyboardMetrics.phoneDeleteIconSize : KeyboardMetrics.deleteIconSize * nativeSizeScale, color: AppColor.keyboardLabel)
        case .returnKey:
            if key.style == .primary {
                symbol("arrow.right", size: KeyboardMetrics.goIconSize, weight: .medium, color: .white)
            } else {
                // Arabic and Urdu: the arrow points the other way, as on the iPhone.
                symbol(
                    controller.configuration.language.isRightToLeft ? "return.right" : "return.left",
                    size: KeyboardMetrics.returnIconSize, color: AppColor.keyboardLabel
                )
            }
        case .layer where key.id == KeyboardLayout.numberPadKey.id:
            // 12 over 34, close together.
            VStack(spacing: KeyboardMetrics.numberPadKeyLineSpacing) {
                Text(verbatim: "12")
                Text(verbatim: "34")
            }
            .font(.system(size: KeyboardMetrics.numberPadKeyFontSize))
            .foregroundStyle(AppColor.keyboardLabel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .layer where isPhonePad && key.subtitle == "+*#":
            HStack(spacing: KeyboardMetrics.phoneToggleSpacing) {
                ForEach(["plus", "asterisk", "number"], id: \.self) { name in
                    Image(systemName: name)
                        .font(.system(size: KeyboardMetrics.phoneToggleIconSize, weight: .light))
                }
            }
            .foregroundStyle(AppColor.keyboardLabel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .layer:
            Text(key.subtitle ?? "")
                .font(.system(
                    size: isPhonePad ? KeyboardMetrics.phoneSymbolFontSize : KeyboardMetrics.functionFontSize * nativeSizeScale,
                    weight: isPhonePad ? .light : .regular
                ))
                .tracking(isPhonePad ? KeyboardMetrics.phoneLetterTracking : 0)
                .foregroundStyle(AppColor.keyboardLabel)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .nextKeyboard:
            symbol("globe", size: KeyboardMetrics.returnIconSize, color: AppColor.keyboardLabel)
        case .emoji:
            // The iPhone keyboard's emoji key: the same outlined face (it opens the emoji panel).
            symbol("face.smiling", size: KeyboardMetrics.emojiIconSize * nativeSizeScale, color: AppColor.keyboardLabel)
        case .space where isPad:
            // The number pad's space: the space sign (␣), so it reads as space.
            symbol("space", size: KeyboardMetrics.phoneDeleteIconSize, color: AppColor.keyboardLabel)
        case .space:
            // The keyboard's language as a small code at the side (EN, UR …); after the globe
            // button switches language, its name shows in the middle for a moment. Both hide
            // while the space bar moves the cursor.
            ZStack {
                if !controller.isMovingCursor {
                    if let language = controller.announcedLanguage {
                        Text(verbatim: language.nativeName)
                            .font(.system(size: KeyboardMetrics.functionFontSize))
                            .foregroundStyle(AppColor.keyboardLabel.opacity(0.55))
                            .lineLimit(1)
                            .transition(.opacity)
                    }
                    Text(verbatim: spaceLanguage.shortCode)
                        .font(.system(size: KeyboardMetrics.spaceLanguageFontSize, weight: .medium))
                        .foregroundStyle(AppColor.keyboardLabel.opacity(0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, KeyboardMetrics.spaceLanguageInset)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.25), value: controller.announcedLanguage)
            .animation(.easeInOut(duration: 0.15), value: controller.isMovingCursor)
        case .dictation:
            Color.clear
        }
    }

    private var phoneLabel: some View {
        VStack(spacing: 0) {
            Text(characterValue ?? "")
                .font(.system(size: KeyboardMetrics.phoneDigitFontSize))
            if let subtitle = key.subtitle {
                Text(subtitle)
                    .font(.system(size: KeyboardMetrics.phoneLetterFontSize, weight: .semibold))
                    .tracking(KeyboardMetrics.phoneLetterTracking)
                    .frame(minHeight: KeyboardMetrics.phoneLetterFontSize)
            }
        }
        .foregroundStyle(AppColor.keyboardLabel)
        .offset(y: KeyboardMetrics.phoneLabelNudge)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func symbol(_ name: String, size: CGFloat, weight: Font.Weight = .regular, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: size, weight: weight))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var shiftSymbol: String {
        switch controller.shift {
        case .off: "shift"
        case .on: "shift.fill"
        case .capsLock: "capslock.fill"
        }
    }

    private var spaceLanguage: KeyboardLanguage {
        controller.announcedLanguage ?? controller.configuration.language
    }

    private var accessibilityLabel: String {
        switch key.action {
        case .character: displayedCharacter ?? ""
        case .shift: "shift"
        case .backspace: "delete"
        case .space: "space"
        case .returnKey: key.style == .primary ? "go" : "return"
        case .layer: key.subtitle ?? ""
        case .emoji: "emoji"
        case .dictation: "dictation"
        case .nextKeyboard: "next keyboard"
        }
    }

    private func pressBegan(_ location: CGPoint) {
        touchStart = location
        lingerTask?.cancel()
        isLingering = false
        isPressed = true
        controller.keyDown(key)
        scheduleAlternates()
    }

    private func pressMoved(_ location: CGPoint) {
        if key.action == .space {
            controller.spaceMoved(dx: location.x - touchStart.x)
            return
        }
        guard !alternates.isEmpty else { return }
        let moved = hypot(location.x - touchStart.x, location.y - touchStart.y) >= Self.alternateSlideStart
        selectedAlternate = moved
            ? alternatesLayout.index(at: CGPoint(x: location.x - hitInsets.leading, y: location.y - hitInsets.top))
            : firstAlternate
    }

    private func pressEnded() {
        longPressTask?.cancel()
        longPressTask = nil
        let showedAlternates = !alternates.isEmpty
        let alternate = showedAlternates ? alternates[selectedAlternate] : nil
        // The bubble goes first, then the key types.
        isPressed = false
        alternates = []
        if let alternate {
            if controller.keyUpWithAlternate(key) {
                controller.insertAlternate(alternate)
            }
        } else {
            controller.keyUp(key)
        }
        if !showedAlternates, displayedCharacter != nil, KeyboardKeyView.bubbleLinger > 0 {
            isLingering = true
            lingerTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(KeyboardKeyView.bubbleLinger))
                guard !Task.isCancelled else { return }
                isLingering = false
            }
        }
    }

    /// iOS took the touch away (a system gesture): the key goes up without typing.
    private func pressCancelled() {
        longPressTask?.cancel()
        longPressTask = nil
        isPressed = false
        alternates = []
        controller.keyCancel(key)
    }

    /// The bubble goes when the finger lifts, as on the iPhone; this only makes sure a very quick
    /// tap still shows it for a frame or two.
    static let bubbleLinger: TimeInterval = 0.03

    /// A resting finger wanders this far without changing the character picked.
    private static let alternateSlideStart: CGFloat = 6

    private var alternatesLayout: KeyAlternatesLayout {
        KeyAlternatesLayout(
            count: alternates.count,
            keyWidth: size.width,
            expandsLeading: expandsAlternatesLeading,
            leadingRoom: leadingRoom,
            trailingRoom: trailingRoom,
            rowRise: popupRise
        )
    }

    /// What holding this key offers, its own character first. Letting go without sliding types
    /// that one, as on the iPhone.
    private var heldCharacters: [String]? {
        guard !isPad, let value = characterValue else { return nil }
        let language = controller.configuration.language
        let isShifted = controller.layer == .letters && controller.isUppercase
        if let held = language.heldCharacters(for: isShifted ? language.shifted(value) : value) {
            return held
        }
        guard let accents = KeyboardLayout.alternates[value] else { return nil }
        let held = [value] + accents
        return isShifted ? held.map { $0.uppercased() } : held
    }

    /// `heldCharacters` in the order the bubble shows them, and the one it starts on.
    private var heldOptions: (characters: [String], selected: Int)? {
        guard let held = heldCharacters else { return nil }
        guard expandsAlternatesLeading else { return (held, 0) }
        // The list runs left from the key: each row turns around, so its first character is
        // still the one at the finger.
        let columns = held.count > KeyAlternatesLayout.maxPerRow ? (held.count + 1) / 2 : held.count
        let rows = stride(from: 0, to: held.count, by: columns).map { held[$0..<min($0 + columns, held.count)] }
        return (rows.flatMap { $0.reversed() }, columns - 1)
    }

    private func scheduleAlternates() {
        guard let held = heldOptions else { return }
        longPressTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.45))
            guard !Task.isCancelled, isPressed else { return }
            alternates = held.characters
            firstAlternate = held.selected
            selectedAlternate = held.selected
        }
    }
}

/// Reports one finger on a key with UIKit's touches (began, moved, ended), which arrive at once
/// and for every tap, however quick.
private struct KeyTouchSurface: UIViewRepresentable {
    let onBegan: @MainActor (CGPoint) -> Void
    let onMoved: @MainActor (CGPoint) -> Void
    let onEnded: @MainActor () -> Void
    let onCancelled: @MainActor () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onBegan = onBegan
        view.onMoved = onMoved
        view.onEnded = onEnded
        view.onCancelled = onCancelled
    }

    final class TouchView: UIView {
        var onBegan: @MainActor (CGPoint) -> Void = { _ in }
        var onMoved: @MainActor (CGPoint) -> Void = { _ in }
        var onEnded: @MainActor () -> Void = {}
        var onCancelled: @MainActor () -> Void = {}
        private var touch: UITouch?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard touch == nil, let first = touches.first else { return }
            touch = first
            onBegan(first.location(in: self))
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch, touches.contains(touch) else { return }
            onMoved(touch.location(in: self))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch, touches.contains(touch) else { return }
            self.touch = nil
            onEnded()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch, touches.contains(touch) else { return }
            self.touch = nil
            onCancelled()
        }
    }
}
