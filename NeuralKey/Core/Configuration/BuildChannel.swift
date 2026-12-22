import Foundation

/// Where this build runs: test information (such as the guide video's quality) shows only to
/// testers, in debug and TestFlight builds, never in the App Store build.
enum BuildChannel {
    static let showsTestInfo: Bool = {
        #if DEBUG
        return true
        #else
        // TestFlight builds carry a sandbox receipt; App Store builds a normal one.
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()
}
