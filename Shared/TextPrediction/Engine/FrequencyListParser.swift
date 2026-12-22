import Foundation

/// Reads the downloaded word lists.
///
/// Both files are UTF-8 text, one entry per line, separated by spaces, frequency last:
///
///     frequency_dictionary.txt          bigram_frequency_dictionary.txt
///     hello 70                          good morning 72
///     Aaron 36                          New Zealand 🇳🇿 68
///
/// In the bigram list the first word is the previous word and everything between it and the
/// frequency is what follows it (usually one word, sometimes a short phrase). The language packs
/// add a trigram list: two previous words, then what follows. Lines that don't fit the format
/// are skipped. Any whitespace separates fields (each row splits at its last whitespace).
enum FrequencyListParser {
    struct WordEntry: Equatable, Sendable {
        let word: String
        let frequency: Int
    }

    struct BigramEntry: Equatable, Sendable {
        let previous: String
        let next: String
        let frequency: Int
    }

    struct TrigramEntry: Equatable, Sendable {
        let first: String
        let second: String
        let next: String
        let frequency: Int
    }

    /// Neural Key's own additions to a language's lists (`WordSupplement-<language>.txt`, in the
    /// app): words the downloaded pack misses (names, chat words…) and phrases, with a score
    /// already on the 10–99 ranking scale. One word, two words (a next word) or three words (a
    /// next word after a pair), then the score; `#` starts a comment line (the categories).
    struct Supplement: Equatable, Sendable {
        var words: [WordEntry] = []
        var bigrams: [BigramEntry] = []
        var trigrams: [TrigramEntry] = []
    }

    static func supplement(in text: String) -> Supplement {
        var supplement = Supplement()
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard fields.count >= 2, let value = Int(fields[fields.count - 1]) else { continue }
            let score = min(max(value, 10), 99)
            let words = fields.dropLast().map(String.init)
            switch words.count {
            case 1: supplement.words.append(WordEntry(word: words[0], frequency: score))
            case 2: supplement.bigrams.append(BigramEntry(previous: words[0], next: words[1], frequency: score))
            case 3: supplement.trigrams.append(TrigramEntry(first: words[0], second: words[1], next: words[2], frequency: score))
            default: continue
            }
        }
        return supplement
    }

    /// A row of a bigram or trigram list: its words and frequency.
    struct Phrase: Equatable, Sendable {
        let words: [Substring]
        let frequency: Int
    }

    static func words(in text: String) -> [WordEntry] {
        lines(of: text).compactMap { fields in
            guard fields.count == 2, let frequency = Int(fields[1]) else { return nil }
            return WordEntry(word: String(fields[0]), frequency: frequency)
        }
    }

    static func bigrams(in text: String) -> [BigramEntry] {
        phrases(in: text).compactMap { phrase in
            guard phrase.words.count >= 2 else { return nil }
            let next = phrase.words[1...].joined(separator: " ")
            return BigramEntry(previous: String(phrase.words[0]), next: next, frequency: phrase.frequency)
        }
    }

    static func trigrams(in text: String) -> [TrigramEntry] {
        phrases(in: text).compactMap { phrase in
            guard phrase.words.count >= 3 else { return nil }
            let next = phrase.words[2...].joined(separator: " ")
            return TrigramEntry(first: String(phrase.words[0]), second: String(phrase.words[1]), next: next, frequency: phrase.frequency)
        }
    }

    /// Rows of two or more words followed by a positive frequency.
    static func phrases(in text: String) -> [Phrase] {
        lines(of: text).compactMap { fields in
            guard fields.count >= 3, let frequency = Int(fields[fields.count - 1]), frequency > 0 else { return nil }
            return Phrase(words: Array(fields.dropLast()), frequency: frequency)
        }
    }

    /// Counts valid lines, used to reject a broken download before it replaces a good file.
    static func validLineCount(in text: String, resource: DictionaryResource) -> Int {
        switch resource {
        case .words:
            return words(in: text).count
        case .bigrams:
            return bigrams(in: text).count
        }
    }

    private static func lines(of text: String) -> [[Substring]] {
        text.split(whereSeparator: \.isNewline).map { $0.split(whereSeparator: { $0 == " " || $0 == "\t" }) }
    }
}
