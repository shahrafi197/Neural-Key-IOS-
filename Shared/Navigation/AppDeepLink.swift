import Foundation

/// Places in the Neural Key app that the keyboard can open, as `neuralkey://` links.
///
/// The keyboard only builds the link; the app decides what to show for it (AppRootView's
/// `onOpenURL`). Add a case here and handle it in `AppRouter.open(_:)` to add a destination.
enum AppDeepLink: String, CaseIterable {
    /// Settings › AI Tone Adjustment, where the user picks the tones Improve offers.
    case tones
    /// The Settings drawer.
    case settings
    /// Home's Get More: the rewarded ad that adds rewrites (from "No rewrites left").
    case rewrites
    /// Home › Keyboards, where the keyboard's languages are turned on (from the keyboard's
    /// language list).
    case keyboards

    static let scheme = "neuralkey"

    var url: URL {
        URL(string: "\(Self.scheme)://\(rawValue)")!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, let host = url.host(), let link = AppDeepLink(rawValue: host) else { return nil }
        self = link
    }
}
