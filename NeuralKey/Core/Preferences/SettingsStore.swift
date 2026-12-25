import Foundation
import Observation

@MainActor
@Observable
final class SettingsStore {
    private enum Key {
        static let hapticFeedback = "NKHapticFeedback"
        static let keyboardAppearance = "NKKeyboardAppearance"
        static let selectedTones = "NKSelectedTones"

        static let celebrateIntroduced = "NKCelebrateIntroduced"

        static let all = [hapticFeedback, keyboardAppearance, selectedTones, celebrateIntroduced]
    }

    private(set) var isHapticFeedbackEnabled: Bool
    private(set) var keyboardAppearance: KeyboardAppearance
    private(set) var selectedTones: Set<AITone>

    private let defaults: UserDefaults
    #if DEBUG
    private static var didResetForLaunch = false
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        // Once per launch: SwiftUI may create more than one store (an @State initial value is
        // evaluated every time its view is re-created), and a later one must not wipe what the
        // user saved in the meantime.
        if LaunchOverrides.shouldResetPreferences, !Self.didResetForLaunch {
            Self.didResetForLaunch = true
            Key.all.forEach(defaults.removeObject(forKey:))
            KeyboardSharedState.resetToneUsage()
            KeyboardSharedState.resetHapticFeedback()
            RewriteBalance.reset()
            SharedDefaultsClipboardStorage().save(LaunchOverrides.seedsSampleClipboard ? ClipboardItem.samples() : [])
            RewriteBalance.applyLaunchOverride()
        }
        #endif
        // In the shared container, so the NeuralKey keyboard follows it; on until turned off.
        isHapticFeedbackEnabled = KeyboardSharedState.hapticFeedback
        let appearance = defaults.string(forKey: Key.keyboardAppearance)
            .flatMap(KeyboardAppearance.init(rawValue:)) ?? .defaultAppearance
        keyboardAppearance = appearance
        KeyboardSharedState.keyboardAppearance = appearance
        selectedTones = defaults.stringArray(forKey: Key.selectedTones)
            .map { Set($0.compactMap(AITone.init(rawValue:))) } ?? AITone.defaultSelection
        KeyboardSharedState.selectedTones = selectedTones
        // First launch: the default tones start with a higher frequency.
        KeyboardSharedState.seedToneUsageIfNeeded()
        introduceCelebrateIfNeeded()
    }

    /// Celebrate came in an update: once, it is turned on for people who had already picked their
    /// tones, and starts at the front of Improve's chips. Turning it off later is kept.
    private func introduceCelebrateIfNeeded() {
        guard !defaults.bool(forKey: Key.celebrateIntroduced) else { return }
        defaults.set(true, forKey: Key.celebrateIntroduced)
        if !selectedTones.contains(.celebrate) {
            setSelectedTones(selectedTones.union([.celebrate]))
        }
        KeyboardSharedState.startToneAtFront(.celebrate)
    }

    var primaryTone: AITone? {
        let professional = AIToneCategory.professional.tones.first(where: selectedTones.contains)
        return professional ?? AITone.allCases.first(where: selectedTones.contains)
    }

    func setHapticFeedback(_ isEnabled: Bool) {
        isHapticFeedbackEnabled = isEnabled
        KeyboardSharedState.hapticFeedback = isEnabled
    }

    func setKeyboardAppearance(_ appearance: KeyboardAppearance) {
        keyboardAppearance = appearance
        defaults.set(appearance.rawValue, forKey: Key.keyboardAppearance)
        KeyboardSharedState.keyboardAppearance = appearance
    }

    func setSelectedTones(_ tones: Set<AITone>) {
        selectedTones = tones
        defaults.set(tones.map(\.rawValue).sorted(), forKey: Key.selectedTones)
        KeyboardSharedState.selectedTones = tones
    }
}
