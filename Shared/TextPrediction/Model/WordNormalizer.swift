import Foundation

/// Turns words into the lookup keys every prediction table uses, and applies the typed casing
/// back onto suggestions.
///
/// Keys are lowercase with a straight apostrophe, so "Don’t", "don't" and "DON'T" are one word.
enum WordNormalizer {
    /// Always in Unicode's composed form (NFC), as in the lists: "é" is one letter however it was typed.
    static func key(for word: some StringProtocol) -> String {
        let key = word.lowercased()
        if key.utf8.allSatisfy({ $0 < 0x80 }) { return key }
        return key.replacingOccurrences(of: "’", with: "'").precomposedStringWithCanonicalMapping
    }

    /// The Unicode scalar values of a key, the form the edit distance works on.
    static func scalars(of key: some StringProtocol) -> [UInt32] {
        key.unicodeScalars.map(\.value)
    }

    /// Whether `character` can be part of a word the user is typing.
    static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character == "'" || character == "’"
    }

    /// Whether a word is worth learning: real letters, not a link, number or pasted code.
    static func isLearnable(_ word: String) -> Bool {
        let count = word.count
        guard count >= 2, count <= TextPredictionConfiguration.Learning.maxWordLength else { return false }
        guard word.contains(where: \.isLetter) else { return false }
        return word.allSatisfy { isWordCharacter($0) || $0 == "-" }
    }

    /// Gives `suggestion` the casing the user is typing in: "HEL" → "HELLO", "Hel" → "Hello".
    /// Words that are capitalized in the dictionary (names) keep their capital.
    static func applyCasing(of typed: String, to suggestion: String) -> String {
        if typed.count > 1, typed == typed.uppercased(), typed != typed.lowercased() {
            return suggestion.uppercased()
        }
        if let first = typed.first, first.isUppercase {
            return capitalizingFirstLetter(suggestion)
        }
        return suggestion
    }

    /// How a dictionary word is shown. The English packs are all lowercase, so "i", "i'm",
    /// days and months get their capital ("I", "I'm", "Monday"); other words and languages
    /// are shown as listed.
    static func displayForm(of word: String, language: String) -> String {
        guard language == "en" else { return word }
        return word.split(separator: " ", omittingEmptySubsequences: false).map { part -> String in
            let text = String(part)
            let key = Self.key(for: text)
            if key == "i" || key.hasPrefix("i'") {
                return "I" + text.dropFirst()
            }
            return englishCapitalized.contains(key) ? capitalizingFirstLetter(text) : text
        }
        .joined(separator: " ")
    }

    private static let englishCapitalized: Set<String> = [
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "january", "february", "april", "june", "july", "august", "september", "october",
        "november", "december", "english", "christmas", "easter", "ramadan", "eid"
    ]

    static func capitalizingFirstLetter(_ word: String) -> String {
        guard let first = word.first else { return word }
        return first.uppercased() + word.dropFirst()
    }
}
