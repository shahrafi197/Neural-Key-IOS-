import Observation

@MainActor
@Observable
final class HomeViewModel {
    var testText = ""
    /// The rewrite balance (shared with the keyboard); refreshed when Home shows and after a reward.
    private(set) var rewritesLeft = RewriteBalance.current
    /// Whether NeuralKey is added in Settings and has Full Access; refreshed when the app returns
    /// to the foreground, since both are switched on in the Settings app.
    private(set) var setupState: KeyboardSetupState = KeyboardSetupStatus.current
    /// The keyboard's languages, in the globe's order (Home › Keyboards turns them on and off).
    private(set) var keyboardLanguages: [KeyboardLanguage] = KeyboardLanguages.enabled

    var isKeyboardEnabled: Bool {
        setupState != .notAdded
    }

    var hasFullAccess: Bool {
        setupState == .fullAccess
    }

    func refreshSetupStatus() {
        setupState = KeyboardSetupStatus.current
        keyboardLanguages = KeyboardLanguages.enabled
        refreshRewrites()
    }

    func refreshRewrites() {
        rewritesLeft = RewriteBalance.current
    }
}
