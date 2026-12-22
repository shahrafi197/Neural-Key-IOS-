import FirebaseCrashlytics
import Foundation

/// Crash reports of the app in Firebase Crashlytics. A crash is saved on the phone and sent the
/// next time the app opens. The keyboard extension has no Firebase SDK, so its crashes are not
/// here (Xcode › Organizer has them).
@MainActor
enum CrashReporting {
    /// Right after `FirebaseApp.configure()`.
    static func start() {
        #if DEBUG
        // Debug builds report nothing, except the test of this (`-NKCrashReports YES`).
        let isOn = UserDefaults.standard.bool(forKey: "NKCrashReports")
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(isOn)
        guard isOn else { return }
        AdDebugLog.note("Crashlytics", "crashed last time: \(Crashlytics.crashlytics().didCrashDuringPreviousExecution() ? "yes" : "no")")
        if UserDefaults.standard.bool(forKey: "NKTestCrash") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(5))
                fatalError("Neural Key test crash")
            }
        }
        #else
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)
        #endif
    }
}
