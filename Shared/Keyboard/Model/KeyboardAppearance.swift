import SwiftUI

/// The keyboard's look, picked in the app (Settings › Keyboard Appearance). System follows the
/// phone's Light/Dark setting; Dark and Light keep the keyboard that way whatever the phone uses.
enum KeyboardAppearance: String, CaseIterable, Identifiable {
    case system
    case dark
    case light

    static let defaultAppearance: KeyboardAppearance = .system

    var id: String { rawValue }

    /// Whether the keyboard is dark, given what the phone (or the field) asks for.
    func isDark(systemIsDark: Bool) -> Bool {
        switch self {
        case .system: systemIsDark
        case .dark: true
        case .light: false
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .dark: "Dark"
        case .light: "Light"
        }
    }
}
