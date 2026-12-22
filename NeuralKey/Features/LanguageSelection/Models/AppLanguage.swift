import SwiftUI

/// The app's languages, in the order the language list shows them: the most used first.
enum AppLanguage: String, CaseIterable, Identifiable {
    case english
    case german
    case french
    case spanish
    case portuguese
    case arabic
    case russian
    case chinese
    case hindi
    case urdu

    static let defaultLanguage: AppLanguage = .english

    var id: String { rawValue }

    /// The localization the app's text is shown in (a language in Localizable.xcstrings).
    var localizationCode: String {
        switch self {
        case .english: "en"
        case .german: "de"
        case .french: "fr"
        case .spanish: "es"
        case .portuguese: "pt-BR"
        case .russian: "ru"
        case .arabic: "ar"
        case .chinese: "zh-Hans"
        case .hindi: "hi"
        case .urdu: "ur"
        }
    }

    var locale: Locale {
        Locale(identifier: localizationCode)
    }

    var name: LocalizedStringKey {
        switch self {
        case .english: "English"
        case .german: "German"
        case .french: "French"
        case .spanish: "Spanish"
        case .portuguese: "Portuguese"
        case .russian: "Russian"
        case .arabic: "Arabic"
        case .chinese: "Chinese"
        case .hindi: "Hindi"
        case .urdu: "Urdu"
        }
    }

    var selectionHint: LocalizedStringKey {
        switch self {
        case .english: "Select English"
        case .german: "Select German"
        case .french: "Select French"
        case .spanish: "Select Spanish"
        case .portuguese: "Select Portuguese"
        case .russian: "Select Russian"
        case .arabic: "Select Arabic"
        case .chinese: "Select Chinese"
        case .hindi: "Select Hindi"
        case .urdu: "Select Urdu"
        }
    }

    var flag: AppImage {
        switch self {
        case .english: .flagEnglish
        case .german: .flagGerman
        case .french: .flagFrench
        case .spanish: .flagSpanish
        case .portuguese: .flagPortuguese
        case .russian: .flagRussian
        case .arabic: .flagArabic
        case .chinese: .flagChinese
        case .hindi: .flagHindi
        case .urdu: .flagUrdu
        }
    }

    /// The language people in a country most likely want (the phone's Region setting:
    /// Settings › General › Language & Region); nil where English is the best guess.
    static func forRegion(_ regionCode: String?) -> AppLanguage? {
        guard let regionCode = regionCode?.uppercased() else { return nil }
        return regionLanguages.first { $0.value.contains(regionCode) }?.key
    }

    /// The language list: the selected language first, then English, then the phone region's
    /// language (Urdu in Pakistan…), then the usual order.
    static func ordered(selected: AppLanguage, region regionCode: String?) -> [AppLanguage] {
        var first: [AppLanguage] = []
        for language in [selected, .english, forRegion(regionCode)].compactMap({ $0 }) where !first.contains(language) {
            first.append(language)
        }
        return first + allCases.filter { !first.contains($0) }
    }

    /// The phone's language (Settings › General › Language & Region › Preferred Languages):
    /// the first one the app is translated into, or nil. A phone in Saudi Arabia set to Hindi
    /// gives Hindi; a phone in Pakistan set to English gives English.
    static var devicePreferred: AppLanguage? {
        Locale.preferredLanguages.lazy.compactMap(AppLanguage.init(languageIdentifier:)).first
    }

    /// The app language for a language identifier such as "hi-SA", "pt-BR" or "zh-Hans-CN".
    init?(languageIdentifier: String) {
        guard let code = Locale.Language(identifier: languageIdentifier).languageCode?.identifier,
              let match = Self.allCases.first(where: { Locale.Language(identifier: $0.localizationCode).languageCode?.identifier == code })
        else { return nil }
        self = match
    }

    /// The phone's region (or `-NKRegion PK` in UI tests).
    static var deviceRegion: String? {
        #if DEBUG
        if let region = LaunchOverrides.region { return region }
        #endif
        return Locale.current.region?.identifier
    }

    private static let regionLanguages: [AppLanguage: Set<String>] = [
        .urdu: ["PK"],
        .hindi: ["IN"],
        .german: ["DE", "AT", "LI"],
        .french: ["FR", "BE", "MC", "LU", "SN", "CI", "CM", "ML", "BF", "NE", "TG", "BJ", "GA", "CG", "CD", "MG", "HT"],
        .spanish: ["ES", "MX", "AR", "CO", "CL", "PE", "VE", "EC", "GT", "CU", "BO", "DO", "HN", "PY", "SV", "NI", "CR", "PA", "UY", "PR", "GQ"],
        .portuguese: ["BR", "PT", "AO", "MZ", "CV", "GW", "ST", "TL"],
        .russian: ["RU", "BY", "KZ", "KG"],
        .chinese: ["CN", "TW", "HK", "MO", "SG"],
        .arabic: ["SA", "AE", "EG", "IQ", "JO", "KW", "LB", "LY", "MA", "DZ", "TN", "OM", "QA", "BH", "YE", "SY", "SD", "PS", "MR"]
    ]
}
