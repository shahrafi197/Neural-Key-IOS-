import Foundation

/// Adds documents to Firestore over its REST API: the keyboard extension has no Firebase SDK.
enum FirestoreDocuments {
    enum Result {
        /// Firestore has the document (also when it was already there).
        case saved
        /// A bad request that won't work on retry either.
        case refused
        /// Offline, a server error, or the security rules (which may allow it later).
        case retryLater
    }

    /// Creates `collection/id`. `fields` are REST values (see `Value`), `label` starts the log lines.
    static func create(id: String, in collection: String, fields: [String: Any], project: FirebaseProject, label: String) async -> Result {
        var components = URLComponents(string: "https://firestore.googleapis.com/v1/projects/\(project.projectID)/databases/(default)/documents/\(collection)")
        components?.queryItems = [URLQueryItem(name: "documentId", value: id)]
        guard let url = components?.url,
              let body = try? JSONSerialization.data(withJSONObject: ["fields": fields]) else { return .refused }

        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(project.apiKey, forHTTPHeaderField: "x-goog-api-key")
        // The Firebase key only accepts calls from the app's bundle id.
        request.setValue(project.bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let reason = String(decoding: data.prefix(300), as: UTF8.self)
            switch status {
            case 200..<300, 409:
                NSLog("%@: saved %@ to %@", label, id, collection)
                return .saved
            case 401, 403:
                // The security rules don't allow this path (yet).
                NSLog("%@: Firestore rules refused %@/%@ (%d), will retry: %@", label, collection, id, status, reason)
                return .retryLater
            case 400, 404:
                NSLog("%@: Firestore refused %@/%@ (%d): %@", label, collection, id, status, reason)
                return .refused
            default:
                NSLog("%@: will retry %@/%@ (HTTP %d)", label, collection, id, status)
                return .retryLater
            }
        } catch {
            NSLog("%@: will retry %@/%@ (%@)", label, collection, id, error.localizedDescription)
            return .retryLater
        }
    }

    /// Firestore's REST form of a value.
    enum Value {
        static func string(_ value: String) -> [String: Any] { ["stringValue": value] }
        static func integer(_ value: Int) -> [String: Any] { ["integerValue": String(value)] }
        static func boolean(_ value: Bool) -> [String: Any] { ["booleanValue": value] }
        static func array(_ values: [[String: Any]]) -> [String: Any] { ["arrayValue": ["values": values]] }
        static func map(_ fields: [String: Any]) -> [String: Any] { ["mapValue": ["fields": fields]] }

        static func timestamp(_ date: Date) -> [String: Any] {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return ["timestampValue": formatter.string(from: date)]
        }
    }
}
