import Foundation

/// When Apple's rating dialog is due: once, after the first rewrite the user puts in their text or
/// copies. Kept in the App Group: rewrites mostly happen in the keyboard, where iOS can't show the
/// dialog, so the app asks the next time Home is on screen (`FirstRewriteReview`).
///
/// iOS decides whether the dialog really shows: never in TestFlight builds, and at most three
/// times a year for each person. The app isn't told.
enum ReviewPrompt {
    /// Posted (in this process) when the dialog becomes due.
    static let didBecomeDue = Notification.Name("NKReviewPromptDidBecomeDue")

    private static let tookRewriteKey = "NKReviewTookRewrite"
    private static let askedKey = "NKReviewAsked"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    static var isDue: Bool {
        guard let defaults else { return false }
        return defaults.bool(forKey: tookRewriteKey) && !defaults.bool(forKey: askedKey)
    }

    /// The user put a rewrite in their text, or copied it.
    static func rewriteTaken() {
        guard let defaults, !defaults.bool(forKey: tookRewriteKey) else { return }
        defaults.set(true, forKey: tookRewriteKey)
        NotificationCenter.default.post(name: didBecomeDue, object: nil)
    }

    /// The app asked iOS for the dialog: not again.
    static func markAsked() {
        defaults?.set(true, forKey: askedKey)
    }

    #if DEBUG
    static func reset() {
        defaults?.removeObject(forKey: tookRewriteKey)
        defaults?.removeObject(forKey: askedKey)
    }
    #endif
}
