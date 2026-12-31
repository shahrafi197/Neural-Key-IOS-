import Foundation

/// What follows a word (or a pair of words), with how often it does: "good" → "morning 72",
/// "luck 60"… Kept in a few blocks of memory (see `PackedStrings`).
struct ContinuationTable: Sendable {
    /// The words before, sorted.
    private var contexts = PackedStrings()
    /// Where each context's continuations end; they start where the one before ends.
    private var ends: [UInt32] = []
    /// The continuations as they are written, most frequent first in each context.
    private var texts = PackedStrings()
    private var frequencies: [UInt8] = []

    /// Collects the rows of the lists, in any order.
    struct Builder {
        fileprivate var contexts = PackedStrings()
        fileprivate var texts = PackedStrings()
        fileprivate var frequencies: [Int32] = []

        /// - Parameter frequency: scaled later, with the highest one added (see `scale`).
        mutating func add(context: String, next: some StringProtocol, frequency: Int) {
            contexts.append(context)
            texts.append(next)
            frequencies.append(Int32(clamping: frequency))
        }

        /// Puts the frequencies added so far on the 10–99 scale.
        mutating func scale() {
            let scale = FrequencyScale(maximum: Int(frequencies.max() ?? 0))
            for index in frequencies.indices {
                frequencies[index] = Int32(clamping: scale.scaled(Int(frequencies[index])))
            }
        }
    }

    init() {}

    init(_ rows: Builder, language: String) {
        // Rows of the same context next to each other, in the order they were added.
        let order = (0..<UInt32(rows.contexts.count)).sorted {
            let order = rows.contexts.order(Int($0), Int($1))
            return order != 0 ? order < 0 : $0 < $1
        }
        var start = 0
        while start < order.count {
            let first = Int(order[start])
            var end = start + 1
            while end < order.count, rows.contexts.order(first, Int(order[end])) == 0 {
                end += 1
            }
            // The same word listed twice keeps its higher frequency.
            var best: [String: (text: String, frequency: Int32)] = [:]
            for row in order[start..<end].lazy.map(Int.init) {
                let text = rows.texts[row]
                let key = WordNormalizer.key(for: text)
                if let existing = best[key], existing.frequency >= rows.frequencies[row] { continue }
                best[key] = (text, rows.frequencies[row])
            }
            let sorted = best.sorted {
                $0.value.frequency != $1.value.frequency ? $0.value.frequency > $1.value.frequency : $0.key < $1.key
            }
            contexts.append(first, of: rows.contexts)
            for (_, continuation) in sorted {
                texts.append(WordNormalizer.displayForm(of: continuation.text, language: language))
                frequencies.append(UInt8(clamping: continuation.frequency))
            }
            ends.append(UInt32(frequencies.count))
            start = end
        }
        contexts.trim()
        texts.trim()
        ends = PackedStrings.trimmed(ends)
        frequencies = PackedStrings.trimmed(frequencies)
    }

    /// What follows `context`, most frequent first.
    func continuations(after context: String) -> [Lexicon.Continuation] {
        guard let index = contexts.index(of: context) else { return [] }
        return ((index == 0 ? 0 : Int(ends[index - 1]))..<Int(ends[index])).map {
            let text = texts[$0]
            return Lexicon.Continuation(key: WordNormalizer.key(for: text), display: text, frequency: Int(frequencies[$0]))
        }
    }
}
