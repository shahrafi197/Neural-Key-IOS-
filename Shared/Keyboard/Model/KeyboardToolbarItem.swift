import SwiftUI

/// The buttons of the toolbar above the keys (Figma › Keyboard/Default › Main Action Bar).
///
/// The toolbar view only draws these; what a tap does is decided in
/// `KeyboardController.perform(_:)`, so a button can change behaviour without touching the view.
enum KeyboardToolbarItem: String, CaseIterable, Identifiable {
    case improve
    case translate
    /// The keyboard's languages: a tap moves to the next one, a hold lists them.
    case language
    case clipboard
    case settings

    /// The buttons at the leading edge, in order; the rest sit at the trailing edge.
    static let leading: [KeyboardToolbarItem] = [.improve, .translate, .language, .clipboard]
    static let trailing: [KeyboardToolbarItem] = [.settings]

    var id: String { rawValue }

    var icon: KeyboardIcon {
        switch self {
        case .improve: .improve
        case .translate: .translate
        case .language: .globe
        case .clipboard: .clipboard
        case .settings: .settings
        }
    }

    /// The icon's size in the design, in points.
    var iconSize: CGSize {
        switch self {
        case .improve: CGSize(width: 16, height: 16)
        case .translate: CGSize(width: 16.8, height: 17.7)
        case .language: CGSize(width: 21, height: 21)
        case .clipboard: CGSize(width: 13.5, height: 18.1)
        case .settings: CGSize(width: 20, height: 20)
        }
    }

    /// The AI features are blue; the others are glass.
    var isAccent: Bool {
        switch self {
        case .improve, .translate: true
        case .language, .clipboard, .settings: false
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .improve: "Improve"
        case .translate: "Translate"
        case .language: "Language"
        case .clipboard: "Clipboard"
        case .settings: "Settings"
        }
    }

    var accessibilityIdentifier: String {
        "keyboard.toolbar.\(rawValue)"
    }
}
