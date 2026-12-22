import Foundation
import GoogleMobileAds
import Observation

/// What AdMob answered, for debug builds only: each request (ad type and unit), and each
/// response, either the ad network that filled it or the error AdMob gave (its domain, code
/// and message). Release builds log nothing.
///
/// Debug builds print each line to the console ("AdMob: …") and keep the last ones in
/// `AdDebugLog.shared.lines`. A hidden `ads.debugLog` element shows them to UI tests on CI.
@MainActor
@Observable
final class AdDebugLog {
    static let shared = AdDebugLog()

    /// The most recent lines, oldest first.
    private(set) var lines: [String] = []

    private static let maxLines = 150

    private init() {}

    /// A request went out.
    static func loading(_ kind: String, unit: String) {
        #if DEBUG
        shared.add("\(kind): loading \(unit)")
        #endif
    }

    /// An ad arrived: the network that filled it and AdMob's response id.
    static func loaded(_ kind: String, responseInfo: ResponseInfo?) {
        #if DEBUG
        let network = responseInfo?.loadedAdNetworkResponseInfo?.adNetworkClassName ?? "unknown network"
        let id = responseInfo?.responseIdentifier ?? "no response id"
        shared.add("\(kind): loaded (\(network), \(id))")
        #endif
    }

    /// No ad: AdMob's error, as it gave it.
    static func failed(_ kind: String, error: Error?) {
        #if DEBUG
        guard let error = error as NSError? else {
            shared.add("\(kind): failed (no ad, no error)")
            return
        }
        shared.add("\(kind): failed \(error.domain) \(error.code): \(error.localizedDescription)")
        #endif
    }

    /// Anything else worth knowing (shown, could not show, reward earned).
    static func note(_ kind: String, _ text: String) {
        #if DEBUG
        shared.add("\(kind): \(text)")
        #endif
    }

    #if DEBUG
    private func add(_ line: String) {
        NSLog("AdMob: %@", line)
        lines.append(line)
        if lines.count > Self.maxLines {
            lines.removeFirst(lines.count - Self.maxLines)
        }
    }
    #endif
}
