import Foundation

/// Tells when Full Access was switched on or off in Settings.
///
/// The keyboard can report Full Access only when it opens, and only when it has it (without
/// Full Access it can't write to the shared container). But iOS ends the app whenever Full Access
/// is switched on or off for its keyboard, so the app tells from that: when it sends the user to
/// Settings (onboarding or Home), it notes what it showed; if it then starts from scratch rather
/// than coming back to the front, Full Access was switched the other way.
enum FullAccessTrip {
    private static let dateKey = "NKSettingsTripDate"
    private static let shownKey = "NKSettingsTripShownFullAccess"
    /// A restart long after the trip is something else (the user, or iOS freeing memory).
    private static let maxDuration: TimeInterval = 30 * 60
    /// This launch is iOS restarting the app after the user switched Full Access in Settings: the
    /// app goes straight back to where the user was (no splash, no ad), as if it had stayed open.
    private(set) static var didRestartFromSettings = false

    /// The app is about to open Settings.
    static func begin(defaults: UserDefaults = .standard) {
        defaults.set(Date(), forKey: dateKey)
        defaults.set(KeyboardSetupStatus.current == .fullAccess, forKey: shownKey)
    }

    /// At launch: a trip still open means iOS restarted the app from Settings.
    static func resolveAtLaunch(defaults: UserDefaults = .standard) {
        guard let date = defaults.object(forKey: dateKey) as? Date else { return }
        let shownFullAccess = defaults.bool(forKey: shownKey)
        end(defaults: defaults)
        guard Date().timeIntervalSince(date) < maxDuration else { return }
        didRestartFromSettings = true
        guard KeyboardSetupStatus.isKeyboardAdded else { return }
        KeyboardSharedState.setFullAccess(!shownFullAccess)
        AppAnalytics.fullAccessChanged(!shownFullAccess)
    }

    /// The app came back to the front without a restart: Full Access is as it was.
    static func end(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: dateKey)
        defaults.removeObject(forKey: shownKey)
    }
}
