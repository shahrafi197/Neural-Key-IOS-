import Foundation

struct KeyboardConfiguration: Equatable {
    enum KeyboardType: String {
        case text
        case phonePad
    }

    /// What the number pad's bottom-left key is, as on the iPhone: +*# (phone), nothing
    /// (number pad) or "." (decimal pad).
    enum NumberPad: Equatable {
        case phone
        case number
        case decimal
    }

    /// The kind of text field (system keyboard): its letters' bottom row is the iPhone's for it.
    enum Field: Equatable {
        case text
        /// 123, emoji, space, @, ".", return.
        case email
        /// 123, emoji, ".", "/", ".com", return (no space).
        case url
        /// 123, emoji, space, ".", return.
        case search
    }

    enum Placement {
        case inApp
        case systemKeyboard
    }

    enum ReturnKey: String {
        case `return`
        case go
    }

    var type: KeyboardType = .text
    var numberPad: NumberPad = .phone
    var field: Field = .text
    /// The return key is blue (Go, Search, Send, Done…), as the field asks.
    var primaryReturn = false
    /// The letters' language (layout and word suggestions).
    var language: KeyboardLanguage = .english
    var placement: Placement = .inApp
    var showsGlobeKey = false
    var returnKey: ReturnKey = .return
    var showsSuggestions = true
    var showsSystemRow = true
    var autoCapitalizes = true
    var playsHaptics = false
    var previewKeyID: String?
    /// Improve answers with canned options after a short delay (UI tests; no network or key).
    var usesPreviewRewrites = false

    static let standard = KeyboardConfiguration()

    static func systemKeyboard(showsGlobeKey: Bool) -> KeyboardConfiguration {
        var configuration = KeyboardConfiguration()
        configuration.placement = .systemKeyboard
        configuration.showsSystemRow = false
        configuration.showsGlobeKey = showsGlobeKey
        return configuration
    }
}
