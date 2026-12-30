import StoreKit

/// Tells iOS, on the app's first launch, that the app was opened. If an ad on Facebook, Instagram or
/// another network brought the install, Apple then reports it to that network by itself: a count for
/// the campaign, a day or more later, with nothing about the user or the device. The app sends
/// nothing to the network for this, so it doesn't wait for iOS's tracking question (`TrackingPermission`).
///
/// Google Analytics does the same with Apple's older call. This one also reaches AdAttributionKit,
/// Apple's newer system, and doesn't depend on Google's library.
enum AdInstallReport {
    private static let doneKey = "adInstallReported"

    static func sendIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return }
        Task { @MainActor in
            do {
                try await SKAdNetwork.updatePostbackConversionValue(0)
                UserDefaults.standard.set(true, forKey: doneKey)
                AdDebugLog.note("Install report", "registered with Apple")
            } catch {
                // Tried again at the next launch.
                AdDebugLog.note("Install report", "failed: \(error.localizedDescription)")
            }
        }
    }
}
