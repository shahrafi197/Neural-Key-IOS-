import Foundation

/// What people use in the keyboard, for Analytics. The keyboard can't send Analytics itself, so
/// each use waits in the App Group and the app sends it the next time it opens or goes to the
/// background (`AppAnalytics.sendKeyboardEvents`). Only names and choices, never what is typed.
enum UsageEvents {
    private static let key = "NKPendingUsageEvents"
    private static let nameKey = "_event"
    /// Enough for days of use; past it, uses wait until the app has sent the others.
    private static let maxPending = 500

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    static func record(_ name: String, _ parameters: [String: String] = [:]) {
        guard let defaults else { return }
        var pending = defaults.array(forKey: key) as? [[String: String]] ?? []
        guard pending.count < maxPending else { return }
        var entry = parameters
        entry[nameKey] = name
        pending.append(entry)
        defaults.set(pending, forKey: key)
        #if DEBUG
        NSLog("Usage: %@ %@", name, parameters.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
        #endif
    }

    /// The uses waiting to be sent, oldest first; they are removed.
    static func takeAll() -> [(name: String, parameters: [String: String])] {
        guard let defaults, let pending = defaults.array(forKey: key) as? [[String: String]], !pending.isEmpty else {
            return []
        }
        defaults.removeObject(forKey: key)
        return pending.compactMap { entry in
            var parameters = entry
            guard let name = parameters.removeValue(forKey: nameKey) else { return nil }
            return (name, parameters)
        }
    }

    /// A feature of the keyboard was used (`feature_used`).
    static func feature(_ name: String, in placement: KeyboardConfiguration.Placement) {
        record("feature_used", ["feature": name, "where": placement.analyticsName])
    }
}

extension KeyboardConfiguration.Placement {
    /// Where the keyboard was, in Analytics: the system keyboard, or the one in the app.
    var analyticsName: String {
        switch self {
        case .inApp: "app"
        case .systemKeyboard: "system"
        }
    }
}
