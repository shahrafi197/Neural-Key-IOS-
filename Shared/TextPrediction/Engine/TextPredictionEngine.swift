import Foundation

/// Turns what the user is typing into suggestions, and learns from what they type and pick.
///
/// While a word is being typed, candidates come from:
/// - completions: downloaded and learned words that start with the typed letters
/// - corrections: words within 1–2 edits, 3–4 in long words, only when the typed word isn't a
///   real word
/// - words inside what was typed ("confidentlyasdfgh"), when it starts no real word
///
/// After a space, candidates are next words: trigram continuations of the two previous words
/// first, then bigram continuations of the previous word, downloaded and learned.
///
/// Every candidate gets a score — its frequency, plus a bonus when it often follows the previous
/// word, minus a penalty per edit for corrections — and the best are returned. What the user
/// types and picks raises those frequencies (see `UserDictionary`).
///
/// Works before the word lists are downloaded too: it then offers only what the user has taught
/// it, plus a few common sentence starters.
///
/// Not thread-safe: use one engine from one thread (`PredictionService` keeps it on the main actor).
final class TextPredictionEngine {
    private typealias Ranking = TextPredictionConfiguration.Ranking
    private typealias Correction = TextPredictionConfiguration.Correction
    private typealias Learning = TextPredictionConfiguration.Learning

    /// The downloaded vocabulary; nil until the word lists are downloaded and loaded.
    var lexicon: Lexicon?
    private(set) var userDictionary: UserDictionary
    /// The language code ("en", "ur"…). Only English offers its fallback words ("I", "The").
    let language: String

    init(lexicon: Lexicon? = nil, userDictionary: UserDictionary = UserDictionary(), language: String = "en") {
        self.lexicon = lexicon
        self.userDictionary = userDictionary
        self.language = language
    }

    /// The best suggestions for the text around the cursor, best first.
    func predictions(for context: TextContext, limit: Int) -> [Prediction] {
        guard limit > 0 else { return [] }
        if context.currentWord.isEmpty {
            return nextWords(for: context, limit: limit)
        }
        return wordSuggestions(for: context, limit: limit)
    }

    /// Learns from a finished word: raises its frequency, remembers it if it's new, and counts it
    /// as following the previous word.
    func learn(_ word: String, context: TextContext, source: LearningSource) {
        guard WordNormalizer.isLearnable(word) else { return }
        let key = WordNormalizer.key(for: word)
        userDictionary.record(
            word,
            isKnownWord: lexicon?.contains(key) == true,
            previousWord: context.previousWord.flatMap { WordNormalizer.isLearnable($0) ? $0 : nil },
            isSentenceStart: context.isSentenceStart,
            source: source
        )
    }

    /// Whether `key` is a real word: in the downloaded list, or learned and confirmed.
    func isKnownWord(_ key: String) -> Bool {
        lexicon?.contains(key) == true || userDictionary.learnedWord(forKey: key)?.isConfirmed == true
    }

    /// The frequency used for ranking: the downloaded frequency (or `newWordFrequency` for a
    /// learned word), raised by how often the user has used it. Nil for words that may not be
    /// suggested.
    func frequency(ofKey key: String) -> Int? {
        let base: Int
        if let listed = lexicon?.word(forKey: key)?.frequency {
            base = listed
        } else if userDictionary.learnedWord(forKey: key)?.isConfirmed == true {
            base = Learning.newWordFrequency
        } else {
            return nil
        }
        return Self.boost(base, uses: userDictionary.uses(ofKey: key), weight: Learning.usageWeight)
    }

    // MARK: - While typing a word

    private struct Candidate {
        let key: String
        let kind: Prediction.Kind
        let score: Int
    }

    private func wordSuggestions(for context: TextContext, limit: Int) -> [Prediction] {
        let typed = context.currentWord
        let typedKey = WordNormalizer.key(for: typed)
        let previousKey = context.previousWord.map { WordNormalizer.key(for: $0) }
        let firstKey = context.wordBeforePrevious.map { WordNormalizer.key(for: $0) }
        let following = Following(previousKey, firstKey: firstKey, in: lexicon)
        var best: [String: Candidate] = [:]

        func offer(_ key: String, kind: Prediction.Kind, scoreAdjustment: Int = 0, listedFrequency: Int? = nil, newWordUses: Int? = nil) {
            guard key != typedKey,
                  let frequency = listedFrequency.map({ Self.boost($0, uses: userDictionary.uses(ofKey: key), weight: Learning.usageWeight) })
                    ?? frequency(ofKey: key)
                    ?? newWordUses.map({ Self.boost(Learning.newWordFrequency, uses: $0, weight: Learning.usageWeight) })
            else { return }
            let score = frequency + contextBonus(following, key: key) + scoreAdjustment
            if let existing = best[key], existing.score >= score {
                return
            }
            best[key] = Candidate(key: key, kind: kind, score: score)
        }

        let completions = lexicon?.words(withPrefix: typedKey, limit: Ranking.maxCompletionsScanned) ?? []
        for word in completions {
            offer(word.key, kind: .completion, listedFrequency: word.frequency)
        }
        for (key, _) in userDictionary.confirmedWords where key.hasLetterPrefix(typedKey) {
            offer(key, kind: .completion)
        }
        // A new word typed once (a name…) comes back as soon as its first letters are typed;
        // it becomes a correction for misspellings only once confirmed (see `UserDictionary`).
        if typedKey.unicodeScalars.count >= Learning.newWordPrefixLength {
            for (key, word) in userDictionary.newWords where key.hasLetterPrefix(typedKey) && key != typedKey {
                offer(key, kind: .completion, newWordUses: word.uses)
            }
        }
        let isMidWord = !best.isEmpty

        // Lengths count letters as the edit distance does (Unicode scalars), so a Hindi word
        // whose vowel signs join its letters into fewer characters is still corrected.
        if typedKey.unicodeScalars.count >= Correction.minimumWordLength, needsCorrection(typedKey) {
            let typedLetters = WordNormalizer.scalars(of: typedKey)
            for (key, distance) in corrections(for: typedLetters, key: typedKey, isFinished: completions.isEmpty) {
                let letters = WordNormalizer.scalars(of: key)
                var penalty: Int
                if distance > 1, EditDistance.differOnlyInRepeats(typedLetters, letters) {
                    penalty = distance * Ranking.penaltyPerRepeatedLetter
                } else {
                    let typo = distance == 1 ? TypoModel.kind(typed: typedLetters, correction: letters) : .other
                    penalty = distance * Ranking.penaltyPerEdit - TypoModel.bonus(for: typo)
                    if letters.count < typedLetters.count, typo != .doubledLetter {
                        penalty += Ranking.shorterCorrectionPenalty
                    }
                    if distance > Correction.maxEditDistance {
                        penalty += Ranking.farCorrectionPenalty
                    }
                }
                if isMidWord {
                    penalty += Ranking.midWordCorrectionPenalty
                }
                offer(key, kind: .correction, scoreAdjustment: -penalty)
            }
            if completions.isEmpty {
                // Next to real corrections only a word that is most of what was typed counts:
                // "confiddentllyy" is not about "dent".
                let minimumLength = max(Correction.containedWordMinLength, best.isEmpty ? 0 : (typedLetters.count + 1) / 2)
                for word in lexicon?.words(inside: typedKey, minimumLength: minimumLength, limit: limit) ?? [] {
                    let letterBonus = word.key.unicodeScalars.count * Ranking.containedWordLetterBonus
                    offer(word.key, kind: .correction, scoreAdjustment: letterBonus - Ranking.containedWordPenalty)
                }
            }
        }

        return best.values
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.key < $1.key }
            .prefix(limit)
            .map { Prediction(text: WordNormalizer.applyCasing(of: typed, to: display(forKey: $0.key)), kind: $0.kind) }
    }

    /// Whether to look for other spellings of `key`: it isn't in the downloaded list, and the
    /// user hasn't picked it from the bar to keep it. A word only typed, even often, may be the
    /// same mistake made again, so it is still corrected.
    private func needsCorrection(_ key: String) -> Bool {
        lexicon?.contains(key) != true && userDictionary.learnedWord(forKey: key)?.isKept != true
    }

    /// Downloaded and learned words within the allowed number of edits of the typed word.
    /// - Parameter isFinished: no word starts with the typed letters, so this is not a word being
    ///   typed: then long words may have more mistakes, and letters may be repeated.
    private func corrections(for typedLetters: [UInt32], key typedKey: String, isFinished: Bool) -> [(key: String, distance: Int)] {
        let hasRepeats = zip(typedLetters, typedLetters.dropFirst()).contains { $0 == $1 }
        let allowed = Correction.maxDistance(forLength: typedLetters.count)
        let maxDistance = isFinished ? allowed : min(allowed, Correction.maxEditDistance)
        let includesRepeats = isFinished && (allowed > Correction.maxEditDistance || hasRepeats)
        var result = (lexicon?.corrections(for: typedKey, maxDistance: maxDistance, includesRepeats: includesRepeats) ?? [])
            .map { (key: $0.word.key, distance: $0.distance) }

        for (key, _) in userDictionary.confirmedWords where lexicon?.contains(key) != true {
            let letters = WordNormalizer.scalars(of: key)
            if let distance = EditDistance.damerauLevenshtein(typedLetters, letters, maxDistance: maxDistance) {
                result.append((key: key, distance: distance))
            }
        }
        return result
    }

    // MARK: - After a space

    private func nextWords(for context: TextContext, limit: Int) -> [Prediction] {
        var scores: [String: Int] = [:]
        var displays: [String: String] = [:]

        if let previous = context.previousWord {
            let previousKey = WordNormalizer.key(for: previous)
            let firstKey = context.wordBeforePrevious.map { WordNormalizer.key(for: $0) }
            let following = Following(previousKey, firstKey: firstKey, in: lexicon)
            if let firstKey {
                for continuation in lexicon?.continuations(after: firstKey, previousKey) ?? [] {
                    scores[continuation.key] = contextBonus(following, key: continuation.key)
                    displays[continuation.key] = continuation.display
                }
            }
            for continuation in lexicon?.continuations(after: previousKey) ?? [] where scores[continuation.key] == nil {
                scores[continuation.key] = contextBonus(following, key: continuation.key)
                displays[continuation.key] = continuation.display
            }
            for (key, _) in userDictionary.continuations(after: previousKey) where scores[key] == nil && isKnownWord(key) {
                scores[key] = contextBonus(following, key: key)
                displays[key] = display(forKey: key)
            }
        }

        var texts = scores
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .compactMap { displays[$0.key] }

        let fallback = language != "en" ? [] : context.isSentenceStart ? Ranking.sentenceStartWords : Ranking.midSentenceWords
        for word in fallback where texts.count < limit {
            let key = WordNormalizer.key(for: word)
            if !texts.contains(where: { WordNormalizer.key(for: $0) == key }) {
                texts.append(word)
            }
        }

        return texts.map { text in
            Prediction(
                text: context.isSentenceStart ? WordNormalizer.capitalizingFirstLetter(text) : text,
                kind: .nextWord
            )
        }
    }

    // MARK: - Scoring helpers

    /// The downloaded words that follow the one or two words before the cursor, with their
    /// frequencies: looked up once, then asked for every candidate.
    private struct Following {
        let previousKey: String?
        private(set) var afterWord: [String: Int] = [:]
        private(set) var afterPair: [String: Int] = [:]

        init(_ previousKey: String?, firstKey: String?, in lexicon: Lexicon?) {
            self.previousKey = previousKey
            guard let previousKey, let lexicon else { return }
            for continuation in lexicon.continuations(after: previousKey) {
                afterWord[continuation.key] = continuation.frequency
            }
            guard let firstKey else { return }
            for continuation in lexicon.continuations(after: firstKey, previousKey) {
                afterPair[continuation.key] = continuation.frequency
            }
        }
    }

    /// Extra score for a word that often follows the previous one: the downloaded pair frequency
    /// (or `newBigramFrequency` for a pair only the user has typed), raised by the user's uses;
    /// plus, when the three words are a known phrase ("how are" → "you"), its frequency and
    /// `trigramBonus`, so the longer context wins.
    private func contextBonus(_ following: Following, key: String) -> Int {
        guard let previousKey = following.previousKey else { return 0 }
        var bonus = 0
        if let trigram = following.afterPair[key] {
            bonus += trigram + Ranking.trigramBonus
        }
        let downloaded = following.afterWord[key]
        let uses = userDictionary.bigramUses(after: previousKey, key: key)
        guard downloaded != nil || uses > 0 else { return bonus }
        return bonus + Self.boost(downloaded ?? Learning.newBigramFrequency, uses: uses, weight: Learning.bigramUsageWeight)
    }

    /// How a word is written: the downloaded spelling ("Aaron"), else as the user wrote it.
    private func display(forKey key: String) -> String {
        lexicon?.word(forKey: key)?.display ?? userDictionary.learnedWord(forKey: key)?.display ?? key
    }

    private static func boost(_ base: Int, uses: Int, weight: Int) -> Int {
        min(base + uses * weight, max(base, Learning.maxFrequency))
    }
}
