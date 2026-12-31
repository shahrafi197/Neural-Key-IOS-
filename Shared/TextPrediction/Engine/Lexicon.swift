import Foundation

/// The downloaded vocabulary of one language, for the lookups prediction makes: spelling
/// corrections, completions (by prefix) and next words (trigrams, then bigrams).
///
/// It is built to use little memory: iOS closes a keyboard that uses too much, and the iPhone's
/// own keyboard then takes its place. So the lists stay in a few packed blocks (`PackedStrings`),
/// and the files are read in small pieces, never held as text.
///
/// Frequencies are kept on the 10–99 scale the ranking uses. A list counted in raw occurrences
/// (the Urdu pack: 1 to 1,146) is mapped onto it logarithmically, so lists from different
/// sources rank alike.
///
/// A `Lexicon` never changes once built, so it is built off the main thread (building takes
/// a fraction of a second) and then read from anywhere. What the user teaches the keyboard is
/// kept separately in `UserDictionary`.
final class Lexicon: Sendable {
    struct Word: Equatable, Sendable {
        /// Lowercase lookup key (see `WordNormalizer`).
        let key: String
        /// How the word is written when suggested: lowercase for ordinary words, capitalized
        /// for names ("Aaron").
        let display: String
        let frequency: Int
    }

    /// A word (or short phrase) that follows another, with how often it does.
    struct Continuation: Equatable, Sendable {
        let key: String
        let display: String
        let frequency: Int
    }

    /// Every word's key, sorted, so that words sharing a prefix sit next to each other.
    private let keys: PackedStrings
    private let frequencies: [UInt8]
    /// The words not written like their key ("Aaron"): their positions, sorted, and spellings.
    private let respelled: [UInt32]
    private let spellings: PackedStrings
    private let spelling: SpellingIndex
    /// What follows each word.
    private let afterWord: ContinuationTable
    /// What follows each pair of words ("how are" → "you").
    private let afterPair: ContinuationTable

    /// The lists of one language, added line by line.
    struct Builder {
        private let language: String
        private var keys = PackedStrings()
        private var texts = PackedStrings()
        private var frequencies: [Int32] = []
        private var listed = 0
        private var pairs = ContinuationTable.Builder()
        private var triples = ContinuationTable.Builder()

        init(language: String) {
            self.language = language
        }

        mutating func addWord(_ word: some StringProtocol, frequency: Int) {
            let key = WordNormalizer.key(for: word)
            guard !key.isEmpty else { return }
            keys.append(key)
            texts.append(word)
            frequencies.append(Int32(clamping: frequency))
        }

        mutating func addPair(_ previous: some StringProtocol, next: some StringProtocol, frequency: Int) {
            pairs.add(context: WordNormalizer.key(for: previous), next: next, frequency: frequency)
        }

        mutating func addTriple(_ first: some StringProtocol, _ second: some StringProtocol, next: some StringProtocol, frequency: Int) {
            triples.add(
                context: Lexicon.pairKey(WordNormalizer.key(for: first), WordNormalizer.key(for: second)),
                next: next, frequency: frequency
            )
        }

        /// The downloaded lists are all in: what comes after is Neural Key's own supplement, already on
        /// the 10–99 scale. It adds what the lists miss; a word in both keeps the higher score,
        /// and a name's capital ("Zeeshan") wins over the list's lowercase.
        mutating func finishLists() {
            listed = keys.count
            pairs.scale()
            triples.scale()
        }

        fileprivate func words() -> (keys: PackedStrings, frequencies: [UInt8], respelled: [UInt32], spellings: PackedStrings) {
            let scale = FrequencyScale(maximum: Int(frequencies.prefix(listed).max() ?? 0))
            let order = (0..<UInt32(keys.count)).sorted {
                let order = keys.order(Int($0), Int($1))
                return order != 0 ? order < 0 : $0 < $1
            }
            var sortedKeys = PackedStrings()
            var sortedFrequencies: [UInt8] = []
            var respelled: [UInt32] = []
            var spellings = PackedStrings()
            var start = 0
            while start < order.count {
                let first = Int(order[start])
                var end = start + 1
                while end < order.count, keys.order(first, Int(order[end])) == 0 {
                    end += 1
                }
                let word = merge(order[start..<end], scale: scale)
                if !keys.equals(first, word.text) {
                    respelled.append(UInt32(sortedKeys.count))
                    spellings.append(word.text)
                }
                sortedKeys.append(first, of: keys)
                sortedFrequencies.append(UInt8(clamping: word.frequency))
                start = end
            }
            sortedKeys.trim()
            spellings.trim()
            return (sortedKeys, PackedStrings.trimmed(sortedFrequencies), respelled, spellings)
        }

        /// One word from the rows with the same key. The word list has some words in several
        /// casings ("air 58", "Air 71"): they become one word with the highest frequency,
        /// written in lowercase when a lowercase form exists.
        private func merge(_ rows: ArraySlice<UInt32>, scale: FrequencyScale) -> (text: String, frequency: Int) {
            var text = ""
            var frequency = -1
            for row in rows.lazy.map(Int.init) where row < listed {
                let rowText = texts[row]
                let rowFrequency = Int(frequencies[row])
                if frequency < 0 {
                    (text, frequency) = (rowText, rowFrequency)
                    continue
                }
                let isLowercase = text == text.lowercased()
                let rowIsLowercase = rowText == rowText.lowercased()
                if rowIsLowercase != isLowercase ? rowIsLowercase : rowFrequency > frequency {
                    text = rowText
                }
                frequency = max(frequency, rowFrequency)
            }
            if frequency >= 0 {
                text = WordNormalizer.displayForm(of: text, language: language)
                frequency = scale.scaled(frequency)
            }
            for row in rows.lazy.map(Int.init) where row >= listed {
                let rowText = texts[row]
                if frequency < 0 {
                    text = WordNormalizer.displayForm(of: rowText, language: language)
                } else if rowText != rowText.lowercased(), text == text.lowercased() {
                    text = rowText
                }
                frequency = max(frequency, Int(frequencies[row]))
            }
            return (text, frequency)
        }

        fileprivate func continuations() -> (afterWord: ContinuationTable, afterPair: ContinuationTable) {
            (ContinuationTable(pairs, language: language), ContinuationTable(triples, language: language))
        }
    }

    init(_ lists: Builder) {
        (keys, frequencies, respelled, spellings) = lists.words()
        (afterWord, afterPair) = lists.continuations()
        spelling = SpellingIndex(words: keys)
    }

    /// Builds the lexicon from the downloaded files (the trigram list is optional).
    ///
    /// - Parameter language: the language code ("en", "ur"…), for how words are written (English
    ///   lists are all lowercase: "i" is shown as "I").
    static func load(
        wordsFile: URL,
        bigramsFile: URL,
        trigramsFile: URL? = nil,
        supplementFile: URL? = nil,
        language: String = "en"
    ) throws -> Lexicon {
        var lists = Builder(language: language)
        try FrequencyListParser.forEachWord(in: wordsFile) { lists.addWord($0, frequency: $1) }
        try? FrequencyListParser.forEachPhrase(in: bigramsFile) { words, frequency in
            lists.addPair(words[0], next: words[1...].joined(separator: " "), frequency: frequency)
        }
        if let trigramsFile {
            try? FrequencyListParser.forEachPhrase(in: trigramsFile) { words, frequency in
                guard words.count >= 3 else { return }
                lists.addTriple(words[0], words[1], next: words[2...].joined(separator: " "), frequency: frequency)
            }
        }
        lists.finishLists()
        if let supplementFile {
            try? FrequencyListParser.forEachSupplementRow(in: supplementFile) { words, score in
                switch words.count {
                case 1: lists.addWord(words[0], frequency: score)
                case 2: lists.addPair(words[0], next: words[1], frequency: score)
                default: lists.addTriple(words[0], words[1], next: words[2], frequency: score)
                }
            }
        }
        return Lexicon(lists)
    }

    static func pairKey(_ first: String, _ second: String) -> String {
        first + " " + second
    }

    var wordCount: Int {
        keys.count
    }

    private func word(at index: Int) -> Word {
        let key = keys[index]
        return Word(key: key, display: spelling(at: index) ?? key, frequency: Int(frequencies[index]))
    }

    /// How the word is written, when that isn't its key.
    private func spelling(at index: Int) -> String? {
        var low = 0
        var high = respelled.count
        while low < high {
            let middle = (low + high) / 2
            if respelled[middle] < index { low = middle + 1 } else { high = middle }
        }
        return low < respelled.count && respelled[low] == index ? spellings[low] : nil
    }

    func word(forKey key: String) -> Word? {
        keys.index(of: key).map(word(at:))
    }

    func contains(_ key: String) -> Bool {
        keys.index(of: key) != nil
    }

    /// Words starting with `prefix` (a key), in alphabetical order, at most `limit` of them.
    func words(withPrefix prefix: String, limit: Int) -> [Word] {
        var words: [Word] = []
        var index = keys.firstIndex(notBefore: prefix)
        while index < keys.count, words.count < limit, keys.hasPrefix(index, prefix) {
            words.append(word(at: index))
            index += 1
        }
        return words
    }

    /// Dictionary words within `maxDistance` edits of `key`, closest first.
    /// - Parameter includesRepeats: also words that differ from it only in how often letters are
    ///   repeated.
    func corrections(for key: String, maxDistance: Int, includesRepeats: Bool = false) -> [(word: Word, distance: Int)] {
        spelling.matches(for: key, maxDistance: maxDistance, includesRepeats: includesRepeats)
            .map { (word(at: $0.wordIndex), $0.distance) }
    }

    /// The longest words found inside `key` ("xconfidentlyab" → "confidently"), longest first,
    /// leaving out words that are part of a longer one found ("confident", "dent").
    func words(inside key: String, minimumLength: Int, limit: Int) -> [Word] {
        let letters = Array(key.unicodeScalars)
        var found: [(range: Range<Int>, word: Word)] = []
        var length = letters.count - 1
        while length >= minimumLength, found.count < limit {
            for start in 0...(letters.count - length) where found.count < limit {
                let range = start..<(start + length)
                guard !found.contains(where: { $0.range.lowerBound <= range.lowerBound && $0.range.upperBound >= range.upperBound }) else { continue }
                var part = String.UnicodeScalarView()
                part.append(contentsOf: letters[range])
                if let word = word(forKey: String(part)) {
                    found.append((range, word))
                }
            }
            length -= 1
        }
        return found.map(\.word)
    }

    /// What follows `previousKey`, most frequent first.
    func continuations(after previousKey: String) -> [Continuation] {
        afterWord.continuations(after: previousKey)
    }

    /// What follows the two words `firstKey secondKey`.
    func continuations(after firstKey: String, _ secondKey: String) -> [Continuation] {
        afterPair.continuations(after: Self.pairKey(firstKey, secondKey))
    }
}

/// Maps a list's frequencies onto the 10–99 scale the ranking uses. Lists already on it are
/// kept as they are; raw counts (1…1,146) are mapped logarithmically, so 1 → 10 and the most
/// common → 99.
struct FrequencyScale: Sendable {
    let maximum: Int

    func scaled(_ frequency: Int) -> Int {
        guard maximum > 99 else { return frequency }
        let value = max(frequency, 1)
        return 10 + Int((89 * log(Double(value)) / log(Double(maximum))).rounded())
    }
}

extension String {
    /// Whether this key starts with `prefix`, letter by letter (Unicode scalars). `hasPrefix`
    /// compares whole characters, so in Hindi "शर्मा" does not start with "शर्म": the vowel sign
    /// joins the last letter into a different character. Typing goes one scalar at a time.
    func hasLetterPrefix(_ prefix: String) -> Bool {
        unicodeScalars.starts(with: prefix.unicodeScalars)
    }
}
