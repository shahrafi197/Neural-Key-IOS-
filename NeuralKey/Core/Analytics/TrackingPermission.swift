import AppTrackingTransparency
import UIKit

/// iOS's question whether the app may track the user across other companies' apps and websites,
/// asked once: on the first screen after the splash (a new user's language screen, or Home for
/// someone who already set up an earlier version). The app works the same whatever the answer.
@MainActor
enum TrackingPermission {
    private static var shouldAsk: Bool {
        #if DEBUG
        // UI tests: only the test of this question (`-NKAsksTracking YES`) sees it.
        guard UserDefaults.standard.bool(forKey: "NKAsksTracking") else { return false }
        #endif
        return ATTrackingManager.trackingAuthorizationStatus == .notDetermined
    }

    /// Asks (when not answered before), then runs `action`.
    static func ask(then action: @escaping @MainActor () -> Void = {}) {
        guard shouldAsk else {
            action()
            return
        }
        Task { @MainActor in
            // iOS shows the question only over an active app; otherwise it stays unanswered, and
            // the next screen or launch that asks tries again.
            await waitUntilActive()
            let status = await ATTrackingManager.requestTrackingAuthorization()
            if status != .notDetermined {
                AppAnalytics.trackingPermission(status == .authorized)
            }
            MetaEvents.startIfAnswered()
            // The question leaves the app inactive for a moment: what follows needs it active.
            await waitUntilActive()
            try? await Task.sleep(for: .milliseconds(300))
            action()
        }
    }

    private static func waitUntilActive() async {
        for _ in 0..<30 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
