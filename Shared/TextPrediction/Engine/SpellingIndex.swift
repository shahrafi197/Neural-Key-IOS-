import Foundation

/// Finds the dictionary words closest to a misspelled one.
///
/// It gives the same answers as SymSpell (the technique of the Android keyboard), which this
/// keyboard used at first: every word within the allowed number of edits. SymSpell stores each word
/// with 1 or 2 letters left out, some 25 entries a word. For Russian's 100,000 words that was over
/// 20 MB, 40 while it was built, and iOS closed the keyboard for it. Here nothing is stored but 9
/// bytes a word, and a lookup goes through the whole list:
///
/// 1. An edit changes at most one letter on each side, so a word whose length or set of letters
///    differs by more than the allowed edits can't match. That takes two comparisons and drops
///    nearly every word.
/// 2. The real edit distance is computed for the few that are left.
struct SpellingIndex: Sendable {
    struct Match: Equatable, Sendable {
        /// Position of the word in the list the index was built from.
        let wordIndex: Int
        let distance: Int
    }

    private let words: PackedStrings
    /// One bit for each letter a word has.
    private let letterSets: [UInt64]
    /// How many letters each word has (255: that many or more).
    private let lengths: [UInt8]

    /// - Parameter words: lowercase keys (see `WordNormalizer.key(for:)`); a `Match`'s
    ///   `wordIndex` is a position in this list.
    init(words: PackedStrings) {
        self.words = words
        var letterSets: [UInt64] = []
        var lengths: [UInt8] = []
        letterSets.reserveCapacity(words.count)
        lengths.reserveCapacity(words.count)
        var letters: [UInt32] = []
        for index in 0..<words.count {
            words.decode(index, into: &letters)
            letterSets.append(Self.letterSet(of: letters))
            lengths.append(UInt8(clamping: letters.count))
        }
        self.letterSets = letterSets
        self.lengths = lengths
    }

    /// Dictionary words within `maxDistance` edits of `term` (a lowercase key), closest first.
    /// - Parameter includesRepeats: also the words that differ from it only in how often letters
    ///   are repeated ("goooood", "good").
    func matches(for term: String, maxDistance: Int, includesRepeats: Bool = false) -> [Match] {
        let input = WordNormalizer.scalars(of: term)
        guard !input.isEmpty, maxDistance >= 0 else { return [] }
        let inputSet = Self.letterSet(of: input)
        let shortest = UInt8(clamping: input.count - maxDistance)
        let longest = UInt8(clamping: input.count + maxDistance)

        var near: [Int] = []
        letterSets.withUnsafeBufferPointer { letterSets in
            lengths.withUnsafeBufferPointer { lengths in
                for index in 0..<letterSets.count {
                    let set = letterSets[index]
                    if lengths[index] >= shortest, lengths[index] <= longest {
                        if (inputSet & ~set).nonzeroBitCount <= maxDistance, (set & ~inputSet).nonzeroBitCount <= maxDistance {
                            near.append(index)
                        }
                    } else if includesRepeats, set == inputSet {
                        near.append(index)
                    }
                }
            }
        }

        var matches: [Match] = []
        var word: [UInt32] = []
        for index in near {
            words.decode(index, into: &word)
            if let distance = EditDistance.damerauLevenshtein(input, word, maxDistance: maxDistance) {
                matches.append(Match(wordIndex: index, distance: distance))
            } else if includesRepeats, letterSets[index] == inputSet, EditDistance.differOnlyInRepeats(input, word) {
                matches.append(Match(wordIndex: index, distance: max(maxDistance + 1, abs(input.count - word.count))))
            }
        }
        return matches.sorted { $0.distance < $1.distance }
    }

    /// Letters that share a bit only let through a word that could have been skipped.
    private static func letterSet(of word: [UInt32]) -> UInt64 {
        word.reduce(0) { $0 | 1 << UInt64($1 & 63) }
    }
}
