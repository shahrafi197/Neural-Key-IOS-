import Foundation

enum KeyboardSetupState: Equatable {
    case notAdded
    case added
    case fullAccess
}

enum KeyboardSetupStatus {
    private static let enabledKeyboardsKey = "AppleKeyboards"

    static var current: KeyboardSetupState {
        guard isKeyboardAdded else {
            return .notAdded
        }
        return KeyboardSharedState.reportedFullAccess ? .fullAccess : .added
    }

    /// NeuralKey is among the keyboards added in Settings.
    static var isKeyboardAdded: Bool {
        let enabledKeyboards = UserDefaults.standard.stringArray(forKey: enabledKeyboardsKey) ?? []
        return enabledKeyboards.contains(KeyboardSharedState.extensionBundleIdentifier)
    }
}
