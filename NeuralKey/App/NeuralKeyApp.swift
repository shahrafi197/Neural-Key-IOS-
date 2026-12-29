import SwiftUI
import Firebase

@main
struct NeuralKeyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        FirebaseApp.configure()
        CrashReporting.start()
        PushMessaging.shared.start()
        AppAnalytics.start()
        AdInstallReport.sendIfNeeded()
        // Started from scratch: if the app had just sent the user to Settings, Full Access changed.
        FullAccessTrip.resolveAtLaunch()
        NativeAdManager.shared.startSDK()
        RemoteConfigSync.start()
        FontRegistrar.registerBundledFonts()
        AppLocalization.configureLayoutDirection()
        DictionarySync.start()
        KeyboardLanguageSetup.seedIfNeeded(appLanguage: LanguageStore().selectedLanguage)
        LanguagePackSync.start()
        PremiumStore.shared.start()
        #if DEBUG
        PromptLab.runIfAsked()
        #endif
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AppRootView()
        }
        .onChange(of: scenePhase) { _, phase in
            AdDebugLog.note("Scene", "\(phase)")
            // A renewal, cancellation or refund while the app was away.
            if phase == .active {
                // Back from Settings without a restart: Full Access is as it was.
                FullAccessTrip.end()
                Task { await PremiumStore.shared.refreshEntitlements() }
                PremiumStore.shared.loadMissingProducts()
                // Any language pack still missing (a failed download is tried again).
                LanguagePackSync.start()
            }
        }
    }
}
