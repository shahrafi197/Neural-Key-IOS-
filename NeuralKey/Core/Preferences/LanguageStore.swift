import Foundation
import Observation

@MainActor
@Observable
final class LanguageStore {
    private static let storageKey = "NKSelectedLanguage"

    private(set) var selectedLanguage: AppLanguage

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Not chosen yet: the phone's language (the splash and the language list show in it),
        // else English. The phone's region only adds its keyboard (see `KeyboardLanguageSetup`).
        selectedLanguage = defaults.string(forKey: Self.storageKey)
            .flatMap(AppLanguage.init(rawValue:))
            ?? AppLanguage.devicePreferred
            ?? .defaultLanguage
    }

    func select(_ language: AppLanguage) {
        selectedLanguage = language
        defaults.set(language.rawValue, forKey: Self.storageKey)
        // The keyboard types in the chosen language too, first, with English next on the globe;
        // its word suggestions download in the background.
        KeyboardLanguageSetup.add(appLanguage: language)
        LanguagePackSync.start()
    }
}
