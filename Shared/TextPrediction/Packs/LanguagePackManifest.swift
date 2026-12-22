import Foundation

/// `neural-key-language-packs/manifest.json` in Firebase Storage: one offline dictionary pack
/// (a ZIP) for each language, with where it is, its size and SHA-256, and which files in it are
/// the word lists.
struct LanguagePackManifest: Codable, Equatable, Sendable {
    struct Pack: Codable, Equatable, Sendable {
        /// "en-GB", "ur-PK", "zh-Hans"…
        let locale: String
        let displayName: String?
        let version: String
        /// The ZIP's path in the bucket ("neural-key-language-packs/neural-key-en-GB-….zip").
        let storagePath: String
        /// Lowercase hex SHA-256 of the ZIP.
        let sha256: String
        let sizeBytes: Int
        let uncompressedBytes: Int?
        /// Paths inside the ZIP: "unigram", "bigram", "trigram", "supplement" (Neural Key's own
        /// words and phrases) and, for Chinese, "pinyin".
        let files: [String: String]
        let counts: [String: Int]?
        /// "ranked-next-word", or "pinyin-composition" for Chinese.
        let typingMode: String?
        let nextWordPredictionDefault: Bool?
        let autocorrectDefault: Bool?
    }

    let schemaVersion: Int
    let release: String?
    let defaultLocale: String?
    /// Languages that have no pack yet (German).
    let unavailableLocales: [String]?
    let packs: [String: Pack]
}

/// The files of a pack the keyboard uses, by their key in the manifest's `files` map.
enum LanguagePackFile: String, CaseIterable, Codable, Sendable {
    case unigram
    case bigram
    case trigram
    case pinyin
    /// Neural Key's own words and phrases for the language, merged into the lists at load
    /// (`Lexicon(supplement:)`): what the pack misses or ranks too low.
    case supplement

    /// The name the file is installed under.
    var installedName: String {
        switch self {
        case .unigram: "frequency_dictionary.txt"
        case .bigram: "bigram_frequency_dictionary.txt"
        case .trigram: "trigram_frequency_dictionary.txt"
        case .pinyin: "pinyin_candidates.tsv"
        case .supplement: "word_supplement.txt"
        }
    }

    /// Whether a pack is unusable without this file.
    var isRequired: Bool {
        self == .unigram
    }
}
