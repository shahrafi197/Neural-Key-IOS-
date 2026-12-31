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
    // MARK: - Files, one row at a time

    /// Calls `body` for each `word frequency` row of a list.
    static func forEachWord(in file: URL, _ body: (Substring, Int) -> Void) throws {
        try forEachLine(in: file) { line in
            if let row = word(in: line) { body(row.word, row.frequency) }
        }
    }

    /// Calls `body` for each row of two or more words followed by a positive frequency.
    static func forEachPhrase(in file: URL, _ body: ([Substring], Int) -> Void) throws {
        try forEachLine(in: file) { line in
            if let row = phrase(in: line) { body(row.words, row.frequency) }
        }
    }

    /// Calls `body` for each row of Neural Key's own additions to a language's lists
    /// (`WordSupplement-<language>.txt`): words the downloaded pack misses (names, chat words…)
    /// and phrases, with a score already on the 10–99 ranking scale. One word, two words (a next
    /// word) or three words (a next word after a pair), then the score; `#` starts a comment line
    /// (the categories).
    static func forEachSupplementRow(in file: URL, _ body: ([Substring], Int) -> Void) throws {
        try forEachLine(in: file) { line in
            if let row = supplementRow(in: line) { body(row.words, row.frequency) }
        }
    }

    /// The file's lines, read in small pieces: the whole text of a long list would take several
    /// megabytes of the keyboard's little memory.
    private static func forEachLine(in file: URL, _ body: (Substring) -> Void) throws {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var rest = Data()
        var isAtEnd = false
        while !isAtEnd {
            try withPool {
                guard let piece = try handle.read(upToCount: 64 * 1024), !piece.isEmpty else {
                    isAtEnd = true
                    return
                }
                rest.append(piece)
                guard let newline = rest.lastIndex(of: 10) else { return }
                lines(of: String(decoding: rest[...newline], as: UTF8.self), body)
                rest = Data(rest[(newline + 1)...])
            }
        }
        lines(of: String(decoding: rest, as: UTF8.self), body)
    }

    /// Frees what Foundation leaves for later (on Apple's systems) after each piece.
    private static func withPool(_ body: () throws -> Void) rethrows {
        #if canImport(ObjectiveC)
        try autoreleasepool(invoking: body)
        #else
        try body()
        #endif
    }

    // MARK: - Counting rows of a download

    /// How many rows of a list of single words, of phrases or of a supplement are valid: a broken download is
    /// rejected before it replaces a good file.
    static func wordCount(in text: String) -> Int {
        count(in: text) { word(in: $0) != nil }
    }

    static func phraseCount(in text: String) -> Int {
        count(in: text) { phrase(in: $0) != nil }
    }

    static func supplementCount(in text: String) -> Int {
        count(in: text) { supplementRow(in: $0) != nil }
    }

    static func validLineCount(in text: String, resource: DictionaryResource) -> Int {
        switch resource {
        case .words: wordCount(in: text)
        case .bigrams: phraseCount(in: text)
        }
    }

    private static func count(in text: String, where isValid: (Substring) -> Bool) -> Int {
        var count = 0
        lines(of: text) { if isValid($0) { count += 1 } }
        return count
    }

    // MARK: - Rows

    private static func word(in line: Substring) -> (word: Substring, frequency: Int)? {
        let fields = fields(of: line)
        guard fields.count == 2, let frequency = Int(fields[1]) else { return nil }
        return (fields[0], frequency)
    }

    private static func phrase(in line: Substring) -> (words: [Substring], frequency: Int)? {
        let fields = fields(of: line)
        guard fields.count >= 3, let frequency = Int(fields[fields.count - 1]), frequency > 0 else { return nil }
        return (fields.dropLast(), frequency)
    }

    private static func supplementRow(in line: Substring) -> (words: [Substring], frequency: Int)? {
        guard !line.hasPrefix("#") else { return nil }
        let fields = fields(of: line)
        guard (2...4).contains(fields.count), let value = Int(fields[fields.count - 1]) else { return nil }
        return (fields.dropLast(), min(max(value, 10), 99))
    }

    private static func lines(of text: String, _ body: (Substring) -> Void) {
        for line in text.split(whereSeparator: \.isNewline) { body(line) }
    }

    private static func fields(of line: Substring) -> [Substring] {
        line.split(whereSeparator: { $0 == " " || $0 == "\t" })
    }
}
