import Foundation

enum KeyboardLayer: Equatable {
    case letters
    case numbers
    case symbols
    case phoneDigits
    case phoneSymbols
    /// The number pad (from the 12/34 key on the 123 keys): drawn by `NumberPadView`.
    case numberPad
}

enum ShiftState: Equatable {
    case off
    case on
    case capsLock
}

enum KeyboardAction: Equatable {
    case character(String)
    case backspace
    case space
    case shift
    case layer(KeyboardLayer)
    case returnKey
    case emoji
    case dictation
    case nextKeyboard
}

struct KeyboardKey: Identifiable, Equatable {
    enum Style: Equatable {
        case character
        case function
        case primary
        case transparent
    }

    let id: String
    let action: KeyboardAction
    var width: CGFloat
    var gapAfter: CGFloat
    var style: Style = .character
    var subtitle: String?

    static func character(_ value: String, width: CGFloat, gapAfter: CGFloat, subtitle: String? = nil) -> KeyboardKey {
        KeyboardKey(id: "key.\(value)", action: .character(value), width: width, gapAfter: gapAfter, subtitle: subtitle)
    }
}

struct KeyboardRow: Identifiable, Equatable {
    let id: Int
    let leadingInset: CGFloat
    let keys: [KeyboardKey]
    /// Landscape: every letter key gets this design width (as wide as the top row's keys).
    var letterWidth: CGFloat = 34
}

enum KeyboardLayout {
    static let designWidth: CGFloat = 402
    static let rowHeight: CGFloat = 45
    static let rowSpacing: CGFloat = 10
    static let phoneRowHeight: CGFloat = 50
    static let phoneRowSpacing: CGFloat = 6

    static func rows(for layer: KeyboardLayer, configuration: KeyboardConfiguration) -> [KeyboardRow] {
        switch layer {
        case .letters:
            letterRows(for: configuration.language) + [bottomRow(switchTo: .numbers, label: "123", configuration: configuration)]
        case .numbers:
            numberRows(for: configuration.language) + [bottomRow(switchTo: .letters, label: "ABC", configuration: configuration, showsNumberPadKey: true)]
        case .symbols:
            symbolRows(for: configuration.language) + [bottomRow(switchTo: .letters, label: "ABC", configuration: configuration)]
        case .phoneDigits:
            phoneRows(phoneDigitKeys, toggleTo: .phoneSymbols, toggleLabel: "+*#", pad: configuration.numberPad)
        case .phoneSymbols:
            phoneRows(phoneSymbolKeys, toggleTo: .phoneDigits, toggleLabel: "123")
        case .numberPad:
            []
        }
    }

    /// What holding a key offers after its own character, on every keyboard; a language's own
    /// lists come first (`KeyboardLanguage.heldCharacters`).
    static let alternates: [String: [String]] = [
        "a": ["à", "á", "â", "ä", "æ", "ã", "å", "ā"],
        "c": ["ç", "ć", "č"],
        "e": ["è", "é", "ê", "ë", "ē", "ė", "ę"],
        "i": ["î", "ï", "í", "ī", "į", "ì"],
        "l": ["ł"],
        "n": ["ñ", "ń"],
        "o": ["ô", "ö", "ò", "ó", "œ", "ø", "ō", "õ"],
        "s": ["ß", "ś", "š"],
        "u": ["û", "ü", "ù", "ú", "ū"],
        "y": ["ÿ"],
        "z": ["ž", "ź", "ż"],
        "0": ["°"],
        "-": ["–", "—", "•"],
        "/": ["\\"],
        "€": ["$", "£", "¥", "₩", "₽", "¢"],
        "&": ["§"],
        ".": ["…"],
        "?": ["¿"],
        "!": ["¡"],
        "'": ["‘", "’", "`"],
        "\"": ["„", "“", "”", "«", "»"]
    ]

    private static func characterRow(_ id: Int, _ characters: [String], inset: CGFloat, width: CGFloat, gap: CGFloat) -> KeyboardRow {
        let keys = characters.enumerated().map { index, value in
            KeyboardKey.character(value, width: width, gapAfter: index == characters.count - 1 ? 0 : gap)
        }
        return KeyboardRow(id: id, leadingInset: inset, keys: keys)
    }

    /// The letter rows of a language (`KeyboardLanguage.letterRows`), sized like the iPhone's:
    /// 10 keys fill a row, 9 are centred with wider keys, 11 (German) make every key narrower.
    private static func letterRows(for language: KeyboardLanguage) -> [KeyboardRow] {
        let letters = language.letterRows
        let topCount = letters[0].count
        // As the iPhone keyboard: the top row's keys with gaps of 6 fill the width inside the
        // edge margins, and every letter key in the other rows is as wide (rows are centred).
        let keyWidth = (designWidth - 2 * edgeInset - CGFloat(topCount - 1) * letterGap) / CGFloat(topCount)
        let middle = letters[1]
        let middleRow = characterRow(1, middle, inset: edgeInset, width: keyWidth, gap: letterGap)
        // Bottom row: shift, the letters, backspace; the space either side of the letters takes the rest.
        let bottom = letters[2]
        let lettersWidth = CGFloat(bottom.count) * keyWidth + CGFloat(bottom.count - 1) * letterGap
        let sideGap = max((designWidth - 2 * edgeInset - 2 * sideKeyWidth - lettersWidth) / 2, letterGap)
        // No shift key (Arabic): the letters start at the edge and backspace takes the rest.
        let bottomRow = language.hasShiftKey
            ? KeyboardRow(
                id: 2,
                leadingInset: edgeInset,
                keys: [KeyboardKey(id: "key.shift", action: .shift, width: sideKeyWidth, gapAfter: sideGap, style: .function)]
                    + characterRow(2, bottom, inset: 0, width: keyWidth, gap: letterGap).keys.withLastGap(sideGap)
                    + [backspaceKey]
            )
            : KeyboardRow(
                id: 2,
                leadingInset: edgeInset,
                keys: characterRow(2, bottom, inset: 0, width: keyWidth, gap: letterGap).keys
                    .withLastGap(max(designWidth - 2 * edgeInset - lettersWidth - sideKeyWidth, letterGap))
                    + [backspaceKey]
            )
        let rows = [
            characterRow(0, letters[0], inset: edgeInset, width: keyWidth, gap: letterGap),
            middleRow,
            bottomRow
        ]
        return rows.map { row in
            var row = row
            row.letterWidth = min(keyWidth, 34)
            return row
        }
    }

    private static let letterGap: CGFloat = 6
    /// The keyboard's side margins and shift/delete width (the iPhone keyboard on a Pro Max:
    /// 6.7 pt margins and 48 pt shift).
    private static let edgeInset: CGFloat = 6
    private static let sideKeyWidth: CGFloat = 44

    /// The phone's currency on the 123 keys, as on the iPhone ($ in the US, € in France, £ in the
    /// UK…); the #+= keys have the others.
    static var regionCurrency: String {
        let symbol = Locale.current.currencySymbol ?? "$"
        return symbol.count == 1 ? symbol : "$"
    }

    private static var otherCurrencies: [String] {
        let primary = regionCurrency
        let others = ["€", "£", "¥"]
        if let index = others.firstIndex(of: primary) {
            var list = others
            list[index] = "$"
            return list
        }
        return primary == "$" ? others : ["$", "€", "£"]
    }

    /// The iPhone's 123 keys, in the language's digits and punctuation (١٢٣ ؛ ، ؟ for Arabic,
    /// ۱۲۳ ۔ for Urdu, १२३ ः ऽ ॰ । ॥ for Hindi); the currency is the phone's region's.
    private static func numberRows(for language: KeyboardLanguage) -> [KeyboardRow] {
        let currency = regionCurrency
        let digits: [String]
        let middle: [String]
        let punctuation: [String]
        switch language {
        case .arabic:
            digits = ["١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "٠"]
            middle = ["-", "/", ":", "؛", "(", ")", currency, "&", "@", "\""]
            punctuation = [".", "،", "؟", "!", "'"]
        case .urdu:
            digits = ["۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹", "۰"]
            middle = ["-", "/", ":", "؛", "(", ")", currency, "&", "@", "\""]
            // The last key is the Arabic number sign (؀), as on the iPhone's Urdu keyboard.
            punctuation = ["۔", "،", "؟", "!", "\u{0600}"]
        case .hindi:
            digits = ["१", "२", "३", "४", "५", "६", "७", "८", "९", "०"]
            middle = ["-", "/", "ः", "ऽ", "॰", "(", ")", currency, "@", "\""]
            punctuation = ["।", "॥", ".", ",", "?", "!"]
        default:
            digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
            middle = ["-", "/", ":", ";", "(", ")", currency, "&", "@", "\""]
            punctuation = [".", ",", "?", "!", "'"]
        }
        return [
            characterRow(0, digits, inset: 6, width: 33.6, gap: 6),
            characterRow(1, middle, inset: 6, width: 33.6, gap: 6),
            punctuationRow(switchTo: .symbols, label: "#+=", subtitle: "#+=", punctuation: punctuation)
        ]
    }

    /// The iPhone's #+= keys: the currencies the 123 keys don't have (€ £ ¥ on a US phone).
    private static func symbolRows(for language: KeyboardLanguage) -> [KeyboardRow] {
        let percent = language == .arabic || language == .urdu ? "٪" : "%"
        let middle: [String]
        let punctuation: [String]
        switch language {
        case .urdu:
            // Urdu: the takhallus mark (ؔ) and the Arabic star in place of £ and ¥.
            middle = ["_", "\\", "|", "~", "<", ">", otherCurrencies[0], "\u{0614}", "٭", "•"]
            punctuation = [".", ",", "?", "!", "\u{0600}"]
        case .hindi:
            middle = ["_", "\\", "&", "~", "<", ">"] + otherCurrencies + ["•"]
            punctuation = ["।", "॥", "ॐ", ":", ";", "'"]
        default:
            middle = ["_", "\\", "|", "~", "<", ">"] + otherCurrencies + ["•"]
            punctuation = [".", ",", "?", "!", "'"]
        }
        return [
            characterRow(0, ["[", "]", "{", "}", "#", percent, "^", "*", "+", "="], inset: 6, width: 33.6, gap: 6),
            characterRow(1, middle, inset: 6, width: 33.6, gap: 6),
            punctuationRow(switchTo: .numbers, label: "123", subtitle: language.numbersLabel, punctuation: punctuation)
        ]
    }

    private static let backspaceKey = KeyboardKey(id: "key.delete", action: .backspace, width: sideKeyWidth, gapAfter: 0, style: .function)

    /// #+= (or 123), five punctuation keys 50 wide (six for Hindi, narrower), backspace.
    private static func punctuationRow(switchTo layer: KeyboardLayer, label: String, subtitle: String, punctuation: [String]) -> KeyboardRow {
        let room = designWidth - 2 * edgeInset - 2 * sideKeyWidth - 2 * 14
        let width = (room - CGFloat(punctuation.count - 1) * 6) / CGFloat(punctuation.count)
        return KeyboardRow(
            id: 2,
            leadingInset: edgeInset,
            keys: [KeyboardKey(id: "key.layer.\(label)", action: .layer(layer), width: sideKeyWidth, gapAfter: 14, style: .function, subtitle: subtitle)]
                + characterRow(2, punctuation, inset: 0, width: width, gap: 6).keys.withLastGap(14)
                + [backspaceKey]
        )
    }

    /// The 12/34 key next to ABC on the 123 keys: opens the number pad.
    static let numberPadKey = KeyboardKey(id: "key.layer.numpad", action: .layer(.numberPad), width: 42, gapAfter: 6, style: .function, subtitle: "1234")

    private static func bottomRow(
        switchTo layer: KeyboardLayer,
        label: String,
        configuration: KeyboardConfiguration,
        showsNumberPadKey: Bool = false
    ) -> KeyboardRow {
        // The number pad key takes its room (and its gap) from the space bar.
        let padRoom: CGFloat = showsNumberPadKey ? 48 : 0
        let padKey = showsNumberPadKey ? [numberPadKey] : []
        // iPhone Duo is wide enough for the globe beside the emoji key and the field's own keys;
        // on the small iPhones that need a globe it takes their place.
        let globeKey = KeyboardKey(id: "key.globe", action: .nextKeyboard, width: 41, gapAfter: 6, style: .function)
        let extraGlobeKey = configuration.showsGlobeKey && AppScale.isFoldable ? [globeKey] : []
        if configuration.showsGlobeKey, !AppScale.isFoldable {
            return KeyboardRow(id: 3, leadingInset: edgeInset, keys: [
                KeyboardKey(id: "key.layer.\(label)", action: .layer(layer), width: 44, gapAfter: 6, style: .function, subtitle: label)
            ] + padKey + [
                globeKey,
                KeyboardKey(id: "key.space", action: .space, width: 200 - padRoom, gapAfter: 6, style: .function),
                KeyboardKey(id: "key.return", action: .returnKey, width: 91, gapAfter: 0, style: .function)
            ])
        }
        let layerKey = KeyboardKey(id: "key.layer.\(label)", action: .layer(layer), width: 91, gapAfter: 6, style: .function, subtitle: label)
        switch configuration.returnKey {
        case .return:
            // As the iPhone keyboard: 123, emoji, space, return (46, 46, 209 and 100 pt on a Pro Max),
            // with the field's keys on the letters: @ and "." for e-mail, "." "/" ".com" for web
            // addresses, "." for searches.
            let field = layer == .numbers ? configuration.field : .text
            // Fields with their own keys next to space (e-mail, web) keep them instead.
            let fieldPadKey = field == .text || field == .search ? padKey : []
            let fieldPadRoom: CGFloat = fieldPadKey.isEmpty ? 0 : padRoom
            // The iPhone's Search key is narrower (69 pt on a Pro Max) and its space longer.
            let returnKey = KeyboardKey(
                id: "key.return", action: .returnKey, width: field == .search ? 63 : 92, gapAfter: 0,
                style: configuration.primaryReturn ? .primary : .function
            )
            func fieldKey(_ value: String, width: CGFloat) -> KeyboardKey {
                var key = KeyboardKey.character(value, width: width, gapAfter: 6)
                key.style = .function
                return key
            }
            let middle: [KeyboardKey]
            switch field {
            case .text:
                if let mark = configuration.language.vowelMarkKey, layer == .numbers {
                    // Arabic and Urdu: a vowel-mark key between space and return, as on the iPhone.
                    middle = [
                        KeyboardKey(id: "key.space", action: .space, width: 148, gapAfter: 6, style: .function),
                        KeyboardKey.character(mark, width: 42, gapAfter: 6)
                    ]
                } else {
                    middle = [KeyboardKey(id: "key.space", action: .space, width: 196, gapAfter: 6, style: .function)]
                }
            case .email:
                middle = [
                    KeyboardKey(id: "key.space", action: .space, width: 98, gapAfter: 6, style: .function),
                    fieldKey("@", width: 43),
                    fieldKey(".", width: 43)
                ]
            case .url:
                middle = [fieldKey(".", width: 61.3), fieldKey("/", width: 61.3), fieldKey(".com", width: 61.4)]
            case .search:
                middle = [
                    KeyboardKey(id: "key.space", action: .space, width: 185, gapAfter: 6, style: .function),
                    fieldKey(".", width: 34)
                ]
            }
            // The emoji key opens Neural Key's emoji panel, on the letters only (`layer` is where
            // the 123/ABC key goes): the 123 and #+= keys give its place to space.
            let showsEmoji = layer == .numbers
            var middleKeys = middle
            if !showsEmoji {
                middleKeys[0].width += 48
            }
            middleKeys[0].width -= fieldPadRoom
            let emojiKey = showsEmoji
                ? [KeyboardKey(id: "key.emoji", action: .emoji, width: 42, gapAfter: 6, style: .function)]
                : []
            return KeyboardRow(id: 3, leadingInset: edgeInset, keys: [
                KeyboardKey(
                    id: "key.layer.\(label)", action: .layer(layer), width: 42, gapAfter: 6, style: .function,
                    subtitle: label == "123" ? configuration.language.numbersLabel
                        : label == "ABC" ? configuration.language.lettersLabel : label
                )
            ] + extraGlobeKey + fieldPadKey + emojiKey + middleKeys + [returnKey])
        case .go:
            return KeyboardRow(id: 3, leadingInset: edgeInset, keys: [layerKey] + extraGlobeKey + padKey + [
                KeyboardKey(id: "key.space", action: .space, width: 177 - padRoom, gapAfter: 6, style: .function),
                KeyboardKey.character(".", width: 44, gapAfter: 6),
                KeyboardKey(id: "key.return", action: .returnKey, width: 64, gapAfter: 0, style: .primary)
            ])
        }
    }

    private static let phoneDigitKeys: [(String, String?)] = [
        ("1", nil), ("2", "ABC"), ("3", "DEF"),
        ("4", "GHI"), ("5", "JKL"), ("6", "MNO"),
        ("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ")
    ]

    private static let phoneSymbolKeys: [(String, String?)] = [
        ("+", nil), ("*", nil), ("#", nil),
        ("(", nil), (")", nil), ("/", nil),
        (",", nil), (";", nil), ("-", nil)
    ]

    private static func phoneRows(
        _ keys: [(String, String?)],
        toggleTo layer: KeyboardLayer,
        toggleLabel: String,
        pad: KeyboardConfiguration.NumberPad = .phone
    ) -> [KeyboardRow] {
        let width: CGFloat = 123
        let gap: CGFloat = 6
        var rows: [KeyboardRow] = stride(from: 0, to: keys.count, by: 3).map { start in
            let rowKeys = keys[start..<start + 3].enumerated().map { offset, key in
                KeyboardKey.character(key.0, width: width, gapAfter: offset == 2 ? 0 : gap, subtitle: key.1)
            }
            return KeyboardRow(id: start / 3, leadingInset: 10.5, keys: rowKeys)
        }
        // Bottom left: +*# on a phone pad, "." on a decimal pad, nothing on a number pad.
        let bottomLeft: KeyboardKey
        switch pad {
        case .phone:
            bottomLeft = KeyboardKey(id: "key.layer.\(toggleLabel)", action: .layer(layer), width: width, gapAfter: gap, style: .transparent, subtitle: toggleLabel)
        case .decimal:
            var decimal = KeyboardKey.character(".", width: width, gapAfter: gap)
            decimal.style = .transparent
            bottomLeft = decimal
        case .number:
            bottomLeft = KeyboardKey(id: "key.blank", action: .dictation, width: width, gapAfter: gap, style: .transparent)
        }
        rows.append(KeyboardRow(id: 3, leadingInset: 10.5, keys: [
            bottomLeft,
            KeyboardKey.character("0", width: width, gapAfter: gap, subtitle: ""),
            KeyboardKey(id: "key.delete", action: .backspace, width: width, gapAfter: 0, style: .transparent)
        ]))
        return rows
    }
}

private extension Array where Element == KeyboardKey {
    func withLastGap(_ gap: CGFloat) -> [KeyboardKey] {
        guard var last = self.last else { return self }
        last.gapAfter = gap
        return Array(dropLast()) + [last]
    }
}
