import Foundation

/// The emoji panel's categories, in the order of the Android app's panel.
enum EmojiCategory: String, CaseIterable, Identifiable {
    case recent
    case smileys
    case people
    case animals
    case food
    case travel
    case activity
    case objects
    case symbols
    case flags

    var id: String { rawValue }

    /// The title above its emoji.
    var title: String {
        switch self {
        case .recent: String(localized: "Recent")
        case .smileys: String(localized: "Smileys & Emotions")
        case .people: String(localized: "People")
        case .animals: String(localized: "Animals & Nature")
        case .food: String(localized: "Food & Drink")
        case .travel: String(localized: "Travel & Places")
        case .activity: String(localized: "Activities & Events")
        case .objects: String(localized: "Objects")
        case .symbols: String(localized: "Symbols")
        case .flags: String(localized: "Flags")
        }
    }

    /// The tab's SF Symbol, like the iPhone's emoji keyboard.
    var symbol: String {
        switch self {
        case .recent: "clock"
        case .smileys: "face.smiling"
        case .people: "figure.arms.open"
        case .animals: "teddybear"
        case .food: "takeoutbag.and.cup.and.straw"
        case .travel: "car"
        case .activity: "basketball"
        case .objects: "lightbulb"
        case .symbols: "heart"
        case .flags: "flag"
        }
    }
}

/// A category and its emoji.
struct EmojiSectionContent: Identifiable {
    let category: EmojiCategory
    let emojis: [Emoji]

    var id: EmojiCategory { category }
}

struct Emoji: Hashable, Identifiable {
    let value: String
    /// Unicode's name ("grinning face"), for search.
    let name: String
    /// More words search finds it by ("hi bye wave" for 👋).
    var keywords: String = ""
    /// Its long-press variants: other forms (woman, man…) and skin tones, light to dark;
    /// empty when it has none.
    let tones: [String]

    var id: String { value }
}

/// Every emoji the iPhone has, from `Emoji.txt` (made from Unicode's emoji-test.txt by
/// scripts/emoji/make_emoji_list.py): one line each, "category, emoji, Emoji version, name,
/// long-press variants, search words", tab-separated. Emoji newer than the phone's iOS are left out, as on the iPhone.
final class EmojiCatalog: @unchecked Sendable {
    static let shared = EmojiCatalog()

    let sections: [EmojiSectionContent]
    private let byValue: [String: Emoji]
    private let bundle: Bundle
    /// Each keyboard language's emoji words (`EmojiKeywords-<language>.txt`), read when first
    /// searched: emoji (without FE0F) to words.
    private var keywordsByLanguage: [String: [String: String]] = [:]

    init(bundle: Bundle = AppResources.emojiLists) {
        let newest = Self.newestSupportedVersion
        var grouped: [EmojiCategory: [Emoji]] = [:]
        var byValue: [String: Emoji] = [:]
        if let url = bundle.url(forResource: "Emoji", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            for line in text.split(whereSeparator: \.isNewline) {
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 4,
                      let category = EmojiCategory(rawValue: String(fields[0])),
                      let version = Double(fields[2]), version <= newest else { continue }
                let tones = fields.count > 4 ? fields[4].split(separator: " ").map(String.init) : []
                let keywords = fields.count > 5 ? String(fields[5]) : ""
                let emoji = Emoji(value: String(fields[1]), name: String(fields[3]), keywords: keywords, tones: tones)
                grouped[category, default: []].append(emoji)
                byValue[emoji.value] = emoji
                for tone in tones { byValue[tone] = emoji }
            }
        }
        sections = EmojiCategory.allCases.filter { $0 != .recent }.map {
            EmojiSectionContent(category: $0, emojis: grouped[$0] ?? [])
        }
        self.byValue = byValue
        self.bundle = bundle
    }

    /// The emoji words of a keyboard language ("de", "ru"…), from
    /// scripts/emoji/make_emoji_keywords.py; empty when it has none.
    private func keywords(for language: String) -> [String: String] {
        if let cached = keywordsByLanguage[language] { return cached }
        var words: [String: String] = [:]
        if let url = bundle.url(forResource: "EmojiKeywords-\(language)", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            for line in text.split(whereSeparator: \.isNewline) {
                let fields = line.split(separator: "\t", maxSplits: 1)
                if fields.count == 2 { words[String(fields[0])] = String(fields[1]) }
            }
        }
        keywordsByLanguage[language] = words
        return words
    }

    /// The emoji (with its skin tones) that `value` is, or one of the tones of.
    func emoji(for value: String) -> Emoji? {
        byValue[value]
    }

    /// Emoji whose words start with every word typed ("red he" finds ❤️): their English name
    /// and words, and the words of the keyboard's `language` ("feliz" finds 😀 in Spanish), as
    /// on the iPhone.
    func search(_ query: String, language: String = "en", limit: Int = 60) -> [Emoji] {
        let words = query.lowercased().split(whereSeparator: { $0 == " " }).map(String.init)
        guard !words.isEmpty else { return [] }
        let local = language == "en" ? [:] : keywords(for: language)
        var exact: [Emoji] = []
        var others: [Emoji] = []
        for section in sections {
            for emoji in section.emojis {
                let localWords = local[emoji.value.replacingOccurrences(of: "\u{FE0F}", with: "")] ?? ""
                let nameWords = (emoji.name + " " + emoji.keywords + " " + localWords).lowercased()
                    .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                // By code points: in Hindi "ख" starts "खुश" though its first letter is "खु".
                guard words.allSatisfy({ word in
                    nameWords.contains { $0.unicodeScalars.starts(with: word.unicodeScalars) }
                }) else { continue }
                if nameWords.contains(where: { $0 == words[0] }) { exact.append(emoji) } else { others.append(emoji) }
                if exact.count >= limit { return exact }
            }
        }
        return Array((exact + others).prefix(limit))
    }

    /// The newest Emoji version this iOS draws (iOS 17.4 has Emoji 15.1, iOS 18.4 Emoji 16.0).
    private static var newestSupportedVersion: Double {
        if #available(iOS 26.4, *) { return 17.0 }
        if #available(iOS 18.4, *) { return 16.0 }
        if #available(iOS 17.4, *) { return 15.1 }
        return 15.0
    }
}

/// Recent emoji and the skin tone picked for each, kept between uses.
enum EmojiRecents {
    static let limit = 30
    private static let recentKey = "keyboard.emoji.recent"
    private static let tonesKey = "keyboard.emoji.tones"

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: recentKey) ?? []
    }

    /// Puts `value` first and keeps the newest `limit`.
    static func record(_ value: String, in recent: [String]) -> [String] {
        let updated = Array(([value] + recent.filter { $0 != value }).prefix(limit))
        UserDefaults.standard.set(updated, forKey: recentKey)
        return updated
    }

    static func tones() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: tonesKey) as? [String: String]) ?? [:]
    }

    static func setTone(_ value: String, for base: String) -> [String: String] {
        var all = tones()
        all[base] = value
        UserDefaults.standard.set(all, forKey: tonesKey)
        return all
    }
}
