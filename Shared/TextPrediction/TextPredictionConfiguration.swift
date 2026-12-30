import Foundation

/// Every tunable value of word correction, completion, next-word prediction and learning.
///
/// Change behaviour here rather than in the engine code. Frequencies in the downloaded word lists
/// are on a 10–99 scale (higher means more common), so the weights below are on that scale too.
enum TextPredictionConfiguration {
    /// The first English word lists (before the language packs). Still downloaded, and used for
    /// English until its language pack is installed (see `LanguagePackInstaller`).
    enum Remote {
        /// One word per line: `word frequency`. Used for correction and completion.
        static let wordsURL = URL(string: "https://neuralixsmc.info/frequency_dictionary.txt")!
        /// One pair per line: `previous next frequency`. Used for next-word prediction.
        static let bigramsURL = URL(string: "https://neuralixsmc.info/bigram_frequency_dictionary.txt")!
        /// How long a downloaded list is used before the server is asked for a newer one.
        static let refreshInterval: TimeInterval = 7 * 24 * 60 * 60
        static let requestTimeout: TimeInterval = 60
        /// A download with fewer valid lines than this is rejected (an error page, a cut-off file).
        static let minimumValidLines = 1_000
    }

    /// SymSpell spelling correction (see `SymSpellIndex`).
    enum Correction {
        /// The most edits (insert, delete, replace, swap) the SymSpell index answers. Each edit
        /// more would double its memory, so long words with more mistakes are found by a scan
        /// instead (see `maxDistance(forLength:)`).
        static let maxEditDistance = 2
        /// Only the first letters of each word are indexed; longer words are still matched in full.
        /// 7 is SymSpell's recommended balance between memory and speed.
        static let prefixLength = 7
        /// Words shorter than this are never corrected.
        static let minimumWordLength = 3
        /// Words up to this length allow 1 edit; longer words allow `maxEditDistance`.
        static let singleEditMaxLength = 4
        /// Words this long allow 3 edits ("confidentllyyy" → "confidently"). Shorter words with
        /// 3 wrong letters look like too many other words.
        static let threeEditMinLength = 8
        /// Words this long allow 4 edits.
        static let fourEditMinLength = 12
        /// A word found inside what was typed ("confidentlyasdfgh" → "confidently") has at least
        /// this many letters.
        static let containedWordMinLength = 4

        /// How many edits a correction of a word with `length` letters may need.
        static func maxDistance(forLength length: Int) -> Int {
            if length <= singleEditMaxLength { return 1 }
            if length >= fourEditMinLength { return 4 }
            return length >= threeEditMinLength ? 3 : maxEditDistance
        }
    }

    /// How candidates are scored. Higher scores are shown first.
    enum Ranking {
        /// Subtracted from a correction's score for each edit it needs.
        static let penaltyPerEdit = 25
        /// Extra penalty for a correction shorter than what was typed, so a half-typed word is
        /// completed ("hel" → "hello") rather than cut short ("hel" → "he").
        static let shorterCorrectionPenalty = 10
        /// Extra penalty for corrections while the typed letters still start real words: the
        /// user is probably mid-word, so "good mor" offers "morning" before "for".
        static let midWordCorrectionPenalty = 25
        /// Bonus for the most common typos: a skipped, swapped or doubled letter (see `TypoModel`).
        static let likelyTypoBonus = 20
        /// Extra penalty for a correction with more than `Correction.maxEditDistance` edits, so a
        /// common word far from what was typed doesn't push out a rarer one close to it.
        static let farCorrectionPenalty = 50
        /// Subtracted per letter, instead of `penaltyPerEdit`, when the only mistake is letters
        /// typed too often or too few times ("goooood" → "good").
        static let penaltyPerRepeatedLetter = 5
        /// Subtracted from a word found inside what was typed, so real corrections come first.
        static let containedWordPenalty = 400
        /// Added back per letter of that word, so the longest one comes first.
        static let containedWordLetterBonus = 20
        /// Bonus for a letter replaced by a key next to it ("helo" → "help").
        static let neighbouringKeyBonus = 10
        /// Added for a word that completes a known three-word phrase, so "how are" offers "you"
        /// before what follows "are" alone.
        static let trigramBonus = 50
        /// Completions scanned per keystroke before the best are picked.
        static let maxCompletionsScanned = 4_000
        /// Shown after the first word of a sentence when nothing better is known.
        static let sentenceStartWords = ["I", "The", "I’m"]
        /// Shown mid-sentence when the previous word has no known continuation.
        static let midSentenceWords = ["and", "the", "to"]
    }

    /// How the keyboard learns from the user (see `UserDictionary`).
    enum Learning {
        /// Added to a word's frequency each time the user types or picks it.
        static let usageWeight = 4
        /// Added to a word pair's frequency each time the user types it.
        static let bigramUsageWeight = 8
        /// Starting frequency of a word the user taught the keyboard (a name, slang, …).
        static let newWordFrequency = 40
        /// Starting frequency of a word pair only the user has typed.
        static let newBigramFrequency = 40
        /// A learned frequency never goes above this, so one word can't push out everything else.
        static let maxFrequency = 150
        /// An unknown word must be typed this many times before it is offered as a correction of
        /// other typing, so a one-off typo doesn't "fix" real words; until then it is only
        /// offered when its own first letters are typed. Picking the typed word from the
        /// suggestion bar confirms it at once.
        static let usesToConfirmNewWord = 2
        /// A new word typed once is offered again once this many of its letters are typed.
        static let newWordPrefixLength = 2
        /// Learned words kept at most; the least used unconfirmed ones are dropped first.
        static let maxWords = 5_000
        /// Learned continuations kept per word.
        static let maxBigramsPerWord = 20
        /// Words longer than this are not learned (pasted links, codes).
        static let maxWordLength = 32
        /// Learned words are saved this long after the last change, so typing doesn't write to disk.
        static let saveDelay: TimeInterval = 2
    }
}
