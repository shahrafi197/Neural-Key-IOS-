import Foundation

/// The names the keyboard shows in the language it types in: Improve, the AI tones and what goes
/// with them. Moving the globe to Urdu shows them in Urdu, in every app.
///
/// `Text("Fix Grammar")` can't do that. It follows the app's language, and in other apps it finds
/// no translations at all: the keyboard is its own process, and `Localizable.xcstrings` is only in
/// the Neural Key app. The keyboard is inside the app, though, so it reads the app's translations
/// from there.
enum KeyboardStrings {
    /// `key` in `language`, or `key` itself (English) when there is no translation.
    static func string(_ key: String, in language: KeyboardLanguage) -> String {
        guard language != .english, let bundle = translations[language] else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// "Option 1".
    static func option(_ number: Int, in language: KeyboardLanguage) -> String {
        String(format: string("Option %lld", in: language), number)
    }

    private static let translations: [KeyboardLanguage: Bundle] = {
        let main = Bundle.main.bundleURL
        // NeuralKey.app/PlugIns/NeuralKeyKeyboard.appex
        let app = main.pathExtension == "appex" ? main.deletingLastPathComponent().deletingLastPathComponent() : main
        return Dictionary(uniqueKeysWithValues: KeyboardLanguage.allCases.compactMap { language in
            let folder = language == .portuguese ? "pt-BR" : language.rawValue
            return Bundle(url: app.appendingPathComponent("\(folder).lproj")).map { (language, $0) }
        })
    }()
}
