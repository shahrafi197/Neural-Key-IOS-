import Foundation

/// Every language the Neural Key keyboard types in, in one place: its letter layout (as the
/// iPhone's own keyboard for that language has it), its name and whether word suggestions work
/// in it.
///
/// There is one keyboard ("Neural Key" in Settings). The user picks its languages in the app
/// (Home › Keyboards; English always, their region's language to start with), and the globe
/// button in the keyboard's toolbar moves between them (`KeyboardLanguages`). To add a
/// language: a case here (and its language pack).
enum KeyboardLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case german = "de"
    case french = "fr"
    case spanish = "es"
    case portuguese = "pt"
    case urdu = "ur"
    case russian = "ru"
    case arabic = "ar"
    case hindi = "hi"

    var id: String { rawValue }

    /// The language's own name, as the keyboard shows it (the space bar after a switch, the
    /// language list) and the app's Keyboards screen lists it.
    var nativeName: String {
        switch self {
        case .english: "English"
        case .spanish: "Español"
        case .portuguese: "Português"
        case .german: "Deutsch"
        case .french: "Français"
        case .urdu: "اردو"
        case .russian: "Русский"
        case .arabic: "العربية"
        case .hindi: "हिन्दी"
        }
    }

    /// The small code on the space bar: EN, UR, AR …
    var shortCode: String { rawValue.uppercased() }

    /// The letter rows, top to bottom, as the iPhone's keyboard for the language has them.
    var letterRows: [[String]] {
        switch self {
        case .english, .portuguese:
            [
                ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
                ["z", "x", "c", "v", "b", "n", "m"]
            ]
        case .spanish:
            [
                ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ñ"],
                ["z", "x", "c", "v", "b", "n", "m"]
            ]
        case .german:
            [
                ["q", "w", "e", "r", "t", "z", "u", "i", "o", "p", "ü"],
                ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ö", "ä"],
                ["y", "x", "c", "v", "b", "n", "m"]
            ]
        case .french:
            [
                ["a", "z", "e", "r", "t", "y", "u", "i", "o", "p"],
                ["q", "s", "d", "f", "g", "h", "j", "k", "l", "m"],
                ["w", "x", "c", "v", "b", "n", "'"]
            ]
        case .urdu:
            // Left to right on screen, as the iPhone's Urdu keyboard shows them (text still
            // runs right to left in the field).
            [
                ["ق", "و", "ع", "ر", "ت", "ے", "ی", "ئ", "ہ", "پ"],
                ["ا", "س", "د", "ف", "گ", "ھ", "ج", "ک", "ل"],
                ["ز", "ش", "چ", "ط", "ب", "ن", "م"]
            ]
        case .russian:
            [
                ["й", "ц", "у", "к", "е", "н", "г", "ш", "щ", "з", "х"],
                ["ф", "ы", "в", "а", "п", "р", "о", "л", "д", "ж", "э"],
                ["я", "ч", "с", "м", "и", "т", "ь", "б", "ю"]
            ]
        case .arabic:
            // Left to right on screen, as the iPhone's Arabic keyboard shows them.
            [
                ["ض", "ص", "ث", "ق", "ف", "غ", "ع", "ه", "خ", "ح", "ج"],
                ["ش", "س", "ي", "ب", "ل", "ا", "ت", "ن", "م", "ك", "ة"],
                ["ء", "ظ", "ط", "ذ", "د", "ز", "ر", "و", "ى"]
            ]
        case .hindi:
            // The iPhone's Hindi (Devanagari) keyboard: vowel signs on the left, consonants after.
            [
                ["ौ", "ै", "ा", "ी", "ू", "ब", "ह", "ग", "द", "ज", "ड"],
                ["ो", "े", "्", "ि", "ु", "प", "र", "क", "त", "च", "ट"],
                ["ं", "ॉ", "म", "न", "व", "ल", "स", "य"]
            ]
        }
    }

    /// The iPhone's Arabic keyboard has no shift key: its bottom row starts at the edge.
    var hasShiftKey: Bool {
        self != .arabic
    }

    /// What shift shows on each letter key: capitals, or (Urdu, which has none) the other
    /// letters the iPhone's Urdu keyboard has on its shift layer (ٹ ڈ ڑ ں…), key for key.
    func shifted(_ value: String) -> String {
        // Keys that type more than one character (".com") stay as they are.
        guard value.count == 1 else { return value }
        switch self {
        case .urdu: return Self.urduShifted[value] ?? value
        // No capitals; the other letters of their shift layers come in a later step.
        case .hindi: return Self.hindiShifted[value] ?? value
        case .arabic: return value
        default: return value.uppercased()
        }
    }

    private static let urduShifted: [String: String] = {
        let base = KeyboardLanguage.urdu.letterRows.flatMap { $0 }
        let shifted = [
            "ق", "ؤ", "ع", "ڑ", "ٹ", "ۓ", "ی", "ء", "ۂ", "پ",
            "آ", "ص", "ڈ", "ف", "غ", "ح", "ض", "خ", "ل",
            "ذ", "ژ", "ث", "ظ", "ب", "ں", "م"
        ]
        return Dictionary(zip(base, shifted), uniquingKeysWith: { first, _ in first })
    }()

    /// The iPhone's Hindi shift layer, key for key (औ ऐ आ ई ऊ भ ऋ घ…).
    private static let hindiShifted: [String: String] = {
        let base = KeyboardLanguage.hindi.letterRows.flatMap { $0 }
        let shifted = [
            "औ", "ऐ", "आ", "ई", "ऊ", "भ", "ऋ", "घ", "ध", "झ", "ढ",
            "ओ", "ए", "अ", "इ", "उ", "फ", "ृ", "ख", "थ", "छ", "ठ",
            "ँ", "ऑ", "ज्ञ", "ण", "क्ष", "़", "श", "ष"
        ]
        return Dictionary(zip(base, shifted), uniquingKeysWith: { first, _ in first })
    }()

    /// What holding the key that shows `shown` offers: the key's own character first, under the
    /// finger, so letting go without sliding types it, as on the iPhone. The other
    /// keyboards' lists are in `KeyboardLayout.alternates`.
    func heldCharacters(for shown: String) -> [String]? {
        self == .urdu ? Self.urduHeld[shown] : nil
    }

    /// The iPhone's Urdu lists (iOS 26.2, `Keyboard-ur.plist`), the key's own character moved to
    /// the front, where the iPhone shows it: ٹ is next to ت and ڈ next to د, without shift.
    /// Ours, at the end of a list or on keys the iPhone has none for: اً یٰ ئے ئی غ (on ع) لا ﷲ ﷺ
    /// and the Latin punctuation. ₨ comes before ₹. Left out: U+08FF, which iOS 17 may have no
    /// glyph for.
    private static let urduHeld: [String: [String]] = [
        "و": ["و", "ؤ", "ۄ"],
        "ع": ["ع", "غ"],
        "ر": ["ر", "ڑ", "ړ", "ڙ"],
        "ت": ["ت", "ٹ", "ط", "ټ", "ٺ", "ٽ", "ٿ"],
        "ے": ["ے", "ۓ", "ئے"],
        "ی": ["ی", "ي", "ى", "ې", "ۍ", "یٰ"],
        "ئ": ["ئ", "ٸ", "ئی"],
        "ہ": ["ہ", "ۂ", "ۃ", "ه", "ة"],
        "پ": ["پ", "ڦ"],
        "ا": ["ا", "آ", "أ", "إ", "اً"],
        "س": ["س", "ص", "ث", "ښ"],
        "د": ["د", "ڈ", "ډ", "ڌ", "ڏ", "ڊ", "ڍ"],
        "ف": ["ف", "ڤ", "ڦ"],
        "گ": ["گ", "غ", "ڰ", "ڳ", "ڱ"],
        "ھ": ["ھ", "ح"],
        "ج": ["ج", "ض", "ڄ"],
        "ک": ["ک", "خ", "ڪ", "ك", "ګ"],
        "ل": ["ل", "لا", "ﷲ"],
        "ز": ["ز", "ذ", "ض", "ظ", "ژ", "ږ"],
        "ش": ["ش", "ژ"],
        "چ": ["چ", "ث", "څ", "ڇ"],
        "ط": ["ط", "ظ"],
        "ب": ["ب", "ٻ", "ڀ"],
        "ن": ["ن", "ں", "ڻ", "ڼ"],
        "م": ["م", "۾", "ﷺ"],
        // The shift layer's letters.
        "ڑ": ["ڑ", "ڙ"],
        "ٹ": ["ٹ", "ٿ"],
        "ء": ["ء", "\u{0654}", "\u{0655}", "۽"],
        "ڈ": ["ڈ", "ڐ", "ڋ"],
        "غ": ["غ", "ۼ"],
        "ح": ["ح", "ځ", "ڃ", "ڄ"],
        // 123 and #+=.
        "۱": ["۱", "1"], "۲": ["۲", "2"], "۳": ["۳", "3"], "۴": ["۴", "4"], "۵": ["۵", "5"],
        "۶": ["۶", "6"], "۷": ["۷", "7"], "۸": ["۸", "8"], "۹": ["۹", "9"], "۰": ["۰", "0"],
        "\"": ["\"", "”", "“", "„", "«", "»"],
        "(": ["(", "﴿"],
        ")": [")", "﴾"],
        "۔": ["۔", ".", "…"],
        "،": ["،", "٫", "٬", "؍", ","],
        "؟": ["؟", "?"],
        "؛": ["؛", ";"],
        "٪": ["٪", "%"],
        "٭": ["٭", "※", "؞"],
        "$": ["$", "₨", "₹", "€", "£"],
        "€": ["€", "₨", "₹", "£", "$"],
        "£": ["£", "₨", "₹", "€", "$"],
        "₹": ["₹", "₨", "$", "€", "£"],
        "\u{0600}": ["\u{0600}", "\u{0601}", "\u{0604}", "\u{0603}", "؎", "؏", "\u{0602}"],
        "\u{0614}": ["\u{0614}", "\u{0610}", "\u{0611}", "\u{0612}", "\u{0613}", "ﷺ", "ﷲ"],
        // The vowel-mark key next to space.
        "\u{064F}": [
            "\u{064F}", "\u{064E}", "\u{0657}", "\u{0650}", "\u{0658}", "\u{0651}", "\u{0656}", "\u{064C}",
            "\u{0652}", "\u{064B}", "\u{064D}", "\u{0670}", "\u{0614}", "\u{0653}", "\u{0654}", "\u{0640}"
        ]
    ]

    /// The label of the key that opens the numbers, in the keyboard's own digits (as the iPhone).
    /// The letters key on 123 and #+= ("ABC" on the iPhone's Latin keyboards).
    var lettersLabel: String {
        switch self {
        case .russian: "АБВ"
        case .arabic, .urdu: "ابج"
        case .hindi: "क"
        default: "ABC"
        }
    }

    /// The vowel-mark key next to space on the iPhone's Arabic (ً) and Urdu (ُ) letters; nil
    /// for the others. A long press has the other marks.
    var vowelMarkKey: String? {
        switch self {
        case .arabic: "\u{064B}"
        case .urdu: "\u{064F}"
        default: nil
        }
    }

    /// Right-to-left keyboards (their return arrow points the other way, as on the iPhone).
    var isRightToLeft: Bool {
        self == .arabic || self == .urdu
    }

    /// The letter keys' text size next to the Latin keyboards', measured on the iPhone: its
    /// Arabic and Urdu letters are 8% smaller, its Hindi letters 23% smaller.
    var letterFontScale: CGFloat {
        switch self {
        case .arabic, .urdu: 0.925
        case .hindi: 0.77
        default: 1
        }
    }

    var numbersLabel: String {
        switch self {
        case .arabic: "١٢٣"
        case .urdu: "۱۲۳"
        case .hindi: "१२३"
        default: "123"
        }
    }

    /// Shift comes on by itself at the start of a sentence (not in scripts without capitals).
    var capitalizesSentences: Bool {
        ![.urdu, .arabic, .hindi].contains(self)
    }

    /// Word suggestions and corrections need a word list in the language: every language with
    /// a language pack (see `packLocale`) suggests words once the app has installed it; German,
    /// with none yet, types without (English corrections would "fix" German words).
    var predictsWords: Bool {
        packLocale != nil
    }

    /// The keyboard for a language code such as "es" or "pt-BR"; nil if there is none yet.
    init?(languageCode: String) {
        let code = languageCode.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? languageCode
        self.init(rawValue: code.lowercased())
    }
}

extension KeyboardLanguage {
    /// The language pack for this keyboard (`LanguagePackManifest.packs` key), or nil when there
    /// is none (German): the keyboard then types without dictionary suggestions.
    var packLocale: String? {
        switch self {
        case .english: "en-GB"
        case .spanish: "es"
        case .french: "fr"
        case .portuguese: "pt"
        case .hindi: "hi-IN"
        case .urdu: "ur-PK"
        case .arabic: "ar"
        case .russian: "ru"
        case .german: nil
        }
    }
}

extension PredictionService {
    /// Suggestions for `language`'s keyboard, from its installed language pack.
    func prepare(for language: KeyboardLanguage) {
        prepare(language: language.rawValue, packLocale: language.packLocale)
    }
}
