import SwiftUI

enum AppIcon: String {
    case fixGrammar = "IconFixGrammar"
    case changeTone = "IconChangeTone"
    case translate = "IconTranslate"
    case arrowRight = "IconArrowRight"
    case externalLink = "IconExternalLink"
    case check = "IconCheck"
    case lock = "IconLock"
    case crown = "IconCrown"
    case menu = "IconMenu"
    case toggle = "IconToggle"
    case keyboard = "IconKeyboard"
    case globe = "IconGlobe"
    case chevronRight = "IconChevronRight"
    case bolt = "IconBolt"
    case close = "IconClose"
    case adBadge = "IconAdBadge"
    case sliders = "IconSliders"
    case phone = "IconPhone"
    case star = "IconStar"
    case share = "IconShare"
    case shield = "IconShield"
    case moon = "IconMoon"
    case sun = "IconSun"
    case arrowLeft = "IconArrowLeft"
    case checkCircle = "IconCheckCircle"
    case keyboardMic = "IconKeyboardMic"
}

enum AppImage: String {
    case logo = "AppLogo"
    case premiumNetwork = "PremiumNetwork"
    case premiumSparkles = "PremiumSparkles"
    case premiumFeatureBullet = "PremiumFeatureBullet"
    case ditherNoise = "DitherNoise"
    case flagEnglish = "FlagEnglish"
    case flagGerman = "FlagGerman"
    case flagFrench = "FlagFrench"
    case flagSpanish = "FlagSpanish"
    case flagPortuguese = "FlagPortuguese"
    case flagRussian = "FlagRussian"
    case flagArabic = "FlagArabic"
    case flagChinese = "FlagChinese"
    case flagHindi = "FlagHindi"
    case flagUrdu = "FlagUrdu"
    case adSampleLogo = "AdSampleLogo"
}

/// The bundle with the images and the font: the app itself, or in a keyboard the
/// NeuralKeyKeyboardKit framework (one copy in the app for every language's keyboard).
enum AppResources {
    private final class Marker {}
    static let bundle = Bundle(for: Marker.self)

    /// Where the emoji lists are (`Emoji.txt`, `EmojiKeywords-<language>.txt`): only in the keyboard's
    /// framework, which the app carries too, so that they are in the app once.
    static let emojiLists: Bundle = {
        guard bundle.url(forResource: "Emoji", withExtension: "txt") == nil,
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("NeuralKeyKeyboardKit.framework")
        else { return bundle }
        return Bundle(url: framework) ?? bundle
    }()
}

extension Image {
    init(_ icon: AppIcon) {
        self.init(icon.rawValue, bundle: AppResources.bundle)
    }

    init(_ image: AppImage) {
        self.init(image.rawValue, bundle: AppResources.bundle)
    }

    /// An image of the asset catalog by name.
    init(asset name: String) {
        self.init(name, bundle: AppResources.bundle)
    }
}
