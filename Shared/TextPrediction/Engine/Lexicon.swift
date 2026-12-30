import Foundation

/// The downloaded vocabulary of one language, indexed for the lookups prediction makes:
/// spelling corrections (SymSpell), completions (by prefix) and next words (trigrams, then
/// bigrams).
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

    /// Every word, sorted by key so that words sharing a prefix sit next to each other.
    private let words: [Word]
    private let indexByKey: [String: Int]
    private let spelling: SymSpellIndex
    /// Continuations of each previous-word key, most frequent first.
    private let continuationsByKey: [String: [Continuation]]
    /// Continuations of each pair of previous words ("how are" → "you"), most frequent first.
    private let continuationsByPair: [String: [Continuation]]

    /// - Parameters:
    ///   - language: the language code ("en", "ur"…), for how words are written (English lists
    ///     are all lowercase: "i" is shown as "I").
    ///   - supplement: Neural Key's own words and phrases for the language, already on the 10–99
    ///     scale. They add what the lists miss; a word in both keeps the higher score, and a
    ///     name's capital ("Zeeshan") wins over the list's lowercase.
    init(
        words entries: [FrequencyListParser.WordEntry],
        bigrams: [FrequencyListParser.BigramEntry],
        trigrams: [FrequencyListParser.TrigramEntry] = [],
        language: String = "en",
        supplement: FrequencyListParser.Supplement = .init()
    ) {
        let wordScale = FrequencyScale(entries.map(\.frequency))
        var byKey: [String: Word] = [:]
        for word in Self.mergeCaseVariants(entries) {
            byKey[word.key] = Word(key: word.key, display: WordNormalizer.displayForm(of: word.display, language: language), frequency: wordScale.scaled(word.frequency))
        }
        for entry in supplement.words {
            let key = WordNormalizer.key(for: entry.word)
            guard !key.isEmpty else { continue }
            if let existing = byKey[key] {
                let isName = entry.word != entry.word.lowercased()
                byKey[key] = Word(
                    key: key,
                    display: isName && existing.display == existing.display.lowercased() ? entry.word : existing.display,
                    frequency: max(existing.frequency, entry.frequency)
                )
            } else {
                byKey[key] = Word(key: key, display: WordNormalizer.displayForm(of: entry.word, language: language), frequency: entry.frequency)
            }
        }
        let words = byKey.values.sorted { $0.key < $1.key }
        self.words = words
        indexByKey = Dictionary(words.enumerated().map { ($1.key, $0) }, uniquingKeysWith: { first, _ in first })
        spelling = SymSpellIndex(words: words.map(\.key))
        let bigramScale = FrequencyScale(bigrams.map(\.frequency))
        continuationsByKey = Self.groupContinuations(bigrams.map {
            (WordNormalizer.key(for: $0.previous), $0.next, bigramScale.scaled($0.frequency))
        } + supplement.bigrams.map {
            (WordNormalizer.key(for: $0.previous), $0.next, $0.frequency)
        }, language: language)
        let trigramScale = FrequencyScale(trigrams.map(\.frequency))
        continuationsByPair = Self.groupContinuations(trigrams.map {
            (Self.pairKey(WordNormalizer.key(for: $0.first), WordNormalizer.key(for: $0.second)), $0.next, trigramScale.scaled($0.frequency))
        } + supplement.trigrams.map {
            (Self.pairKey(WordNormalizer.key(for: $0.first), WordNormalizer.key(for: $0.second)), $0.next, $0.frequency)
        }, language: language)
    }

    /// Builds the lexicon from the downloaded files (the trigram list is optional).
    static func load(
        wordsFile: URL,
        bigramsFile: URL,
        trigramsFile: URL? = nil,
        supplementFile: URL? = nil,
        language: String = "en"
    ) throws -> Lexicon {
        let wordsText = try String(contentsOf: wordsFile, encoding: .utf8)
        let bigramsText = (try? String(contentsOf: bigramsFile, encoding: .utf8)) ?? ""
        let trigramsText = trigramsFile.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let supplementText = supplementFile.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return Lexicon(
            words: FrequencyListParser.words(in: wordsText),
            bigrams: FrequencyListParser.bigrams(in: bigramsText),
            trigrams: FrequencyListParser.trigrams(in: trigramsText),
            language: language,
            supplement: FrequencyListParser.supplement(in: supplementText)
        )
    }

    static func pairKey(_ first: String, _ second: String) -> String {
        first + " " + second
    }

    var wordCount: Int {
        words.count
    }

    func word(forKey key: String) -> Word? {
        indexByKey[key].map { words[$0] }
    }

    func contains(_ key: String) -> Bool {
        indexByKey[key] != nil
    }

    /// Words starting with `prefix` (a key), in alphabetical order, at most `limit` of them.
    func words(withPrefix prefix: String, limit: Int) -> ArraySlice<Word> {
        var low = 0
        var high = words.count
        while low < high {
            let middle = (low + high) / 2
            if words[middle].key < prefix {
                low = middle + 1
            } else {
                high = middle
            }
        }
        var end = low
        while end < words.count, end - low < limit, words[end].key.hasLetterPrefix(prefix) {
            end += 1
        }
        return words[low..<end]
    }

    /// Dictionary words within `maxDistance` edits of `key`, closest first.
    /// - Parameter scansAll: look at every word instead of the SymSpell index, which finds more
    ///   edits than the index holds, and words with letters repeated any number of times.
    func corrections(for key: String, maxDistance: Int, scansAll: Bool = false) -> [(word: Word, distance: Int)] {
        let matches = scansAll
            ? spelling.scan(key, maxDistance: maxDistance)
            : spelling.lookup(key, maxDistance: maxDistance)
        return matches.map { (words[$0.wordIndex], $0.distance) }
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

    func continuations(after previousKey: String) -> [Continuation] {
        continuationsByKey[previousKey] ?? []
    }

    func continuation(after previousKey: String, key: String) -> Continuation? {
        continuationsByKey[previousKey]?.first { $0.key == key }
    }

    /// What follows the two words `firstKey secondKey`.
    func continuations(after firstKey: String, _ secondKey: String) -> [Continuation] {
        continuationsByPair[Self.pairKey(firstKey, secondKey)] ?? []
    }

    func continuation(after firstKey: String, _ secondKey: String, key: String) -> Continuation? {
        continuationsByPair[Self.pairKey(firstKey, secondKey)]?.first { $0.key == key }
    }

    /// The word list has some words in several casings ("air 58", "Air 71"). They become one
    /// word with the highest frequency, written in lowercase when a lowercase form exists.
    private static func mergeCaseVariants(_ entries: [FrequencyListParser.WordEntry]) -> [Word] {
        var merged: [String: Word] = [:]
        for entry in entries {
            let key = WordNormalizer.key(for: entry.word)
            guard let existing = merged[key] else {
                merged[key] = Word(key: key, display: entry.word, frequency: entry.frequency)
                continue
            }
            let existingIsLowercase = existing.display == existing.display.lowercased()
            let entryIsLowercase = entry.word == entry.word.lowercased()
            let prefersEntry = entryIsLowercase != existingIsLowercase
                ? entryIsLowercase
                : entry.frequency > existing.frequency
            merged[key] = Word(
                key: key,
                display: prefersEntry ? entry.word : existing.display,
                frequency: max(existing.frequency, entry.frequency)
            )
        }
        return merged.values.sorted { $0.key < $1.key }
    }

    /// Groups (context key, next words, frequency) rows by context.
    private static func groupContinuations(_ entries: [(context: String, next: String, frequency: Int)], language: String) -> [String: [Continuation]] {
        var grouped: [String: [String: Continuation]] = [:]
        for entry in entries {
            let key = WordNormalizer.key(for: entry.next)
            if let existing = grouped[entry.context]?[key], existing.frequency >= entry.frequency {
                continue
            }
            let display = WordNormalizer.displayForm(of: entry.next, language: language)
            grouped[entry.context, default: [:]][key] = Continuation(key: key, display: display, frequency: entry.frequency)
        }
        return grouped.mapValues { continuations in
            continuations.values.sorted { $0.frequency != $1.frequency ? $0.frequency > $1.frequency : $0.key < $1.key }
        }
    }
}

/// Maps a list's frequencies onto the 10–99 scale the ranking uses. Lists already on it are
/// kept as they are; raw counts (1…1,146) are mapped logarithmically, so 1 → 10 and the most
/// common → 99.
struct FrequencyScale: Sendable {
    private let maximum: Int

    init(_ frequencies: [Int]) {
        maximum = frequencies.max() ?? 0
    }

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
