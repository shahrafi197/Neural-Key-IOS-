import Foundation

enum KeyboardSharedState {
    static let appGroupIdentifier = "group.com.neuralkey.aikeyboard"
    static let extensionBundleIdentifier = "com.neuralkey.app.ai.keyboard.keyboard"

    private static let fullAccessKey = "NKKeyboardHasFullAccess"

    private static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupIdentifier)
    }

    static var reportedFullAccess: Bool {
        sharedDefaults?.bool(forKey: fullAccessKey) ?? false
    }

    private static let selectedTonesKey = "NKSelectedTones"

    /// The AI tones picked in the app (Settings › AI Tone Adjustment), in the shared container
    /// so the keyboard can offer them in Improve.
    static var selectedTones: Set<AITone> {
        get {
            sharedDefaults?.stringArray(forKey: selectedTonesKey)
                .map { Set($0.compactMap(AITone.init(rawValue:))) } ?? AITone.defaultSelection
        }
        set {
            sharedDefaults?.set(newValue.map(\.rawValue).sorted(), forKey: selectedTonesKey)
        }
    }

    private static let toneUsageKey = "NKToneUsage"

    /// The frequency the default tones start with on a new install. A tone the user adds later
    /// starts at 0 and moves ahead of them once it has been used more than this.
    static let defaultToneFrequency = 3

    /// Each Improve chip's frequency, keyed by `RewriteTone.id`: the starting value, plus 1 per use.
    /// Improve lists the user's tones highest first, like the Android keyboard.
    static var toneUsage: [String: Int] {
        get { (sharedDefaults?.dictionary(forKey: toneUsageKey) as? [String: Int]) ?? initialToneUsage }
        set { sharedDefaults?.set(newValue, forKey: toneUsageKey) }
    }

    /// A new install: the default tones (`AITone.defaultSelection`) a little ahead of the rest.
    static var initialToneUsage: [String: Int] {
        Dictionary(uniqueKeysWithValues: AITone.defaultSelection.map { ($0.rawValue, defaultToneFrequency) })
    }

    /// Saves the starting frequencies on the first launch (the app calls it at start).
    static func seedToneUsageIfNeeded() {
        guard sharedDefaults?.object(forKey: toneUsageKey) == nil else { return }
        toneUsage = initialToneUsage
    }

    static func resetToneUsage() {
        sharedDefaults?.removeObject(forKey: toneUsageKey)
        seedToneUsageIfNeeded()
    }

    /// Gives `tone`, new in an update, the frequency of the user's fourth tone, so it starts around
    /// sixth in Improve's chips (after Improve, Rephrase and the tones used most); from there it
    /// moves with use like the rest.
    static func startToneAroundSixth(_ tone: AITone) {
        var usage = toneUsage
        let others = selectedTones.subtracting([tone, .translate])
            .map { usage[$0.rawValue, default: 0] }
            .sorted(by: >)
        usage[tone.rawValue] = others.dropFirst(3).first ?? others.last ?? defaultToneFrequency
        toneUsage = usage
    }

    static func recordToneUse(_ toneID: String) {
        var usage = toneUsage
        usage[toneID, default: 0] += 1
        toneUsage = usage
    }

    private static let appearanceKey = "NKKeyboardAppearance"

    /// The look picked in the app, in the shared container so the NeuralKey keyboard follows it.
    static var keyboardAppearance: KeyboardAppearance {
        get {
            sharedDefaults?.string(forKey: appearanceKey)
                .flatMap(KeyboardAppearance.init(rawValue:)) ?? .defaultAppearance
        }
        set { sharedDefaults?.set(newValue.rawValue, forKey: appearanceKey) }
    }

    private static let hapticFeedbackKey = "NKHapticFeedback"

    /// Haptic Feedback from the app's Settings, on unless the user turned it off: a light tap on
    /// every key press, in the app's test field and in the NeuralKey keyboard (where iOS plays it
    /// only with Full Access).
    static var hapticFeedback: Bool {
        get { sharedDefaults?.object(forKey: hapticFeedbackKey) as? Bool ?? true }
        set { sharedDefaults?.set(newValue, forKey: hapticFeedbackKey) }
    }

    static func resetHapticFeedback() {
        sharedDefaults?.removeObject(forKey: hapticFeedbackKey)
    }

    /// The app's own finding (see `FullAccessTrip`): it can write either value; the keyboard can
    /// only report Full Access when it has it.
    static func setFullAccess(_ hasFullAccess: Bool) {
        sharedDefaults?.set(hasFullAccess, forKey: fullAccessKey)
    }

    static func recordFullAccess(_ hasFullAccess: Bool) {
        guard hasFullAccess else { return }
        sharedDefaults?.set(true, forKey: fullAccessKey)
    }
}
