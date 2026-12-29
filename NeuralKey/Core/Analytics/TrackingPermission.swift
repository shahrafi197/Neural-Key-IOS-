import AppTrackingTransparency
import UIKit

/// iOS's question whether the app may track the user across other companies' apps and websites,
/// asked once, on Home, after our own sheet that says why (`PermissionSheet`, shown by `AppRouter`).
/// The app works the same whatever the answer.
///
/// It is there for the ads in the app (Meta Audience Network needs it: `AdsSDK` starts after the answer)
/// and for our own ads on Facebook and Instagram (`MetaEvents` starts only after "Allow"). Premium
/// users, who see no ads, aren't asked.
@MainActor
enum TrackingPermission {
    /// Asked since the app started. iOS can leave the question unanswered (when it could not show it):
    /// the ads then go on without it, and the next launch asks again.
    private static var wasAsked = false

    /// The question is still to come: nothing may use its answer yet.
    static var isPending: Bool {
        #if DEBUG
        // UI tests: only the test of this question (`-NKAsksTracking YES`) sees it.
        guard UserDefaults.standard.bool(forKey: "NKAsksTracking") else { return false }
        #endif
        return !wasAsked && ATTrackingManager.trackingAuthorizationStatus == .notDetermined
    }

    /// This user is to be asked now.
    static var isDue: Bool { isPending && !PremiumStatus.isActive }

    /// Asks (when not answered before), then runs `action`.
    static func ask(then action: @escaping @MainActor () -> Void) {
        guard isDue else {
            action()
            return
        }
        Task { @MainActor in
            // iOS shows the question only over an active app; otherwise it stays unanswered.
            await waitUntilActive()
            let status = await ATTrackingManager.requestTrackingAuthorization()
            wasAsked = true
            if status != .notDetermined {
                AppAnalytics.trackingPermission(status == .authorized)
            }
            AdsSDK.startIfAnswered()
            MetaEvents.startIfAllowed()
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
