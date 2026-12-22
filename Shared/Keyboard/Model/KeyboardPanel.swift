import Foundation

/// A panel shown in place of the keys.
enum KeyboardPanel: Equatable {
    /// Improve: rewritten options in the chosen tone.
    case improve
    /// The list of languages Improve can write in.
    case improveLanguages
    /// Translate: the typed text and its translation.
    case translate
    /// The list of languages Translate can translate into.
    case translateLanguages
    /// Clipboard: copied texts, pinned ones first.
    case clipboard
    /// Emoji: every emoji the iPhone has, by category, with search.
    case emoji
    /// The keyboard's languages (holding the globe): pick one, or add more in the app.
    case keyboardLanguages
}
