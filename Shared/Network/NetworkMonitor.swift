import Foundation
import Network

/// Whether the phone is online, so Improve and Translate can say "No internet connection" at
/// once instead of waiting for the request to fail.
final class NetworkMonitor: @unchecked Sendable {
    static let shared = NetworkMonitor()

    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    /// Online until the first update says otherwise.
    private var online = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            lock.lock()
            online = path.status == .satisfied
            lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "NeuralKey.NetworkMonitor"))
    }

    var isOnline: Bool {
        lock.lock()
        defer { lock.unlock() }
        return online
    }

    static let offlineMessage = String(localized: "No internet connection. Check your connection and try again.")
}
