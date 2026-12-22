import Foundation

/// Counts new users at each setup step in Firestore, next to the Analytics events
/// (`SetupFunnel`): each step a new user reaches for the first time adds 1 to it, in two
/// documents of the `user_funnel_ios` collection:
///
///     user_funnel_ios / totals        setup_01_splash: 1520, setup_02_language_screen: 1490 …
///     user_funnel_ios / 2026-12-18    the same counts for one day (UTC)
///
/// So the console shows at a glance how many new users passed the splash, finished the setup
/// steps and reached Home. Only counts are sent, nothing about the user.
///
/// Firestore's REST API, like the training data (no extra SDK). Counts not sent yet (offline,
/// the rules not allowing it yet) wait on the phone and go with the next one.
actor FunnelCounter {
    static let shared = FunnelCounter()

    #if DEBUG
    /// Debug builds and UI tests count apart, never in the real numbers.
    static let collection = "user_funnel_ios_test"
    #else
    static let collection = "user_funnel_ios"
    #endif

    private static let pendingKey = "NKFunnelPending"
    private var isSending = false

    /// Adds 1 to `field` (a `SetupFunnel` event name) in the totals and today's document.
    func count(_ field: String) async {
        var pending = UserDefaults.standard.array(forKey: Self.pendingKey) as? [[String: String]] ?? []
        pending.append(["field": field, "day": Self.day(Date())])
        UserDefaults.standard.set(Array(pending.suffix(50)), forKey: Self.pendingKey)
        await send()
    }

    private func send() async {
        guard !isSending, let project = FirebaseProject.current else { return }
        isSending = true
        defer { isSending = false }
        while let next = (UserDefaults.standard.array(forKey: Self.pendingKey) as? [[String: String]])?.first,
              let field = next["field"], let day = next["day"] {
            switch await commit(field: field, day: day, project: project) {
            case .saved:
                NSLog("Funnel: counted %@ in %@ (totals, %@)", field, Self.collection, day)
            case .refused:
                break
            case .retryLater:
                return
            }
            var pending = UserDefaults.standard.array(forKey: Self.pendingKey) as? [[String: String]] ?? []
            if !pending.isEmpty { pending.removeFirst() }
            UserDefaults.standard.set(pending, forKey: Self.pendingKey)
        }
    }

    private enum Result { case saved, refused, retryLater }

    /// Both increments in one commit: the documents are created on the first count.
    private func commit(field: String, day: String, project: FirebaseProject) async -> Result {
        let base = "projects/\(project.projectID)/databases/(default)/documents"
        guard let url = URL(string: "https://firestore.googleapis.com/v1/\(base):commit") else { return .refused }
        let writes = ["totals", day].map { document -> [String: Any] in
            ["transform": [
                "document": "\(base)/\(Self.collection)/\(document)",
                "fieldTransforms": [["fieldPath": field, "increment": ["integerValue": "1"]]],
            ]]
        }
        guard let body = try? JSONSerialization.data(withJSONObject: ["writes": writes]) else { return .refused }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(project.apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue(project.bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200..<300:
                return .saved
            case 400, 404:
                NSLog("Funnel: Firestore refused %@ (%d): %@", field, status, String(decoding: data.prefix(300), as: UTF8.self))
                return .refused
            default:
                // 401/403: the security rules don't allow the collection (yet); kept for later.
                NSLog("Funnel: will retry %@ (HTTP %d): %@", field, status, String(decoding: data.prefix(300), as: UTF8.self))
                return .retryLater
            }
        } catch {
            NSLog("Funnel: will retry %@ (%@)", field, error.localizedDescription)
            return .retryLater
        }
    }

    private static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
