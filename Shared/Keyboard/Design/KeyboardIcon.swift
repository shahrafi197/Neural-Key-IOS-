import SwiftUI

/// Every icon the keyboard draws, in one place.
///
/// The artwork comes from the Figma file "Neural Key IOS/Android" (page "final ui", the
/// Keyboard/Default frames) and lives in Assets.xcassets › Keyboard as template images, so each
/// icon takes its colour from the view that shows it. To change an icon, replace its SVG in the
/// asset catalog; to add one, add a case here with the asset's name.
enum KeyboardIcon: String, CaseIterable {
    // Toolbar (the row above the keys while nothing is typed)
    case improve = "KeyboardImprove"
    case translate = "KeyboardTranslate"
    /// The keyboard's languages: tap for the next one, hold for the list.
    case globe = "KeyboardGlobe"
    case clipboard = "KeyboardClipboard"
    case settings = "KeyboardSettings"
    case close = "KeyboardClose"

    // Panels (Improve, Translate, Select Language)
    case back = "KeyboardBack"
    case language = "KeyboardLanguage"
    case upDown = "KeyboardUpDown"
    case copy = "KeyboardCopy"
    case swap = "KeyboardSwap"
    /// The tick next to the picked language.
    case checkmark = "KeyboardCheckmark"

    // Tone chips
    case sparkle = "KeyboardSparkle"
    case bolt = "KeyboardBolt"
    case checkCircle = "KeyboardCheckCircle"
    case plus = "KeyboardPlus"
    case toneHumanize = "KeyboardToneHumanize"
    case toneFixGrammar = "KeyboardToneFixGrammar"
    case toneSimplify = "KeyboardToneSimplify"
    case toneEmojify = "KeyboardToneEmojify"
    case trash = "KeyboardTrash"

    // Clipboard
    case pin = "KeyboardPin"
    case pinFilled = "KeyboardPinFilled"

    var image: Image {
        Image(asset: rawValue)
    }

    /// The icon of a tone chip. Tones drawn in the keyboard design use the design's icon; the
    /// others use the icon from the app's AI Tones screen.
    static func image(for tone: RewriteTone) -> Image {
        switch tone {
        case .improve:
            return KeyboardIcon.sparkle.image
        case .rephrase:
            return KeyboardIcon.bolt.image
        case .tone(let aiTone):
            return designedToneIcons[aiTone]?.image ?? Image(asset: aiTone.iconName)
        }
    }

    private static let designedToneIcons: [AITone: KeyboardIcon] = [
        .humanize: .toneHumanize,
        .fixGrammar: .toneFixGrammar,
        .simplify: .toneSimplify,
        .emojify: .toneEmojify
    ]
}

/// A keyboard icon at a fixed size in points of the 402 pt keyboard design.
struct KeyboardIconView: View {
    let image: Image
    let size: CGSize

    init(_ icon: KeyboardIcon, size: CGFloat) {
        self.init(image: icon.image, size: CGSize(width: size, height: size))
    }

    init(_ icon: KeyboardIcon, width: CGFloat, height: CGFloat) {
        self.init(image: icon.image, size: CGSize(width: width, height: height))
    }

    init(image: Image, size: CGSize) {
        self.image = image
        self.size = size
    }

    var body: some View {
        image
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size.width.keyboardScaled, height: size.height.keyboardScaled)
            .accessibilityHidden(true)
    }
}
