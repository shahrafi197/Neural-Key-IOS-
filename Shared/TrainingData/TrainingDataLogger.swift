import Foundation

/// Saves Improve requests to the training data set. The Improve panel only talks to this
/// protocol, so where the data goes (Firestore, nowhere in tests) can change without touching it.
protocol TrainingDataLogger: Sendable {
    func log(_ record: ImproveTrainingRecord)
}

/// Saves nothing (demo services, UI tests).
struct DisabledTrainingDataLogger: TrainingDataLogger {
    func log(_ record: ImproveTrainingRecord) {}
}

/// Writes each record to Firestore the way the Android app does, one top-level collection with
/// one document per Improve request:
///
///     <db_collection> / <milliseconds id>
///
/// The collection is named by Remote Config (`db_collection` in `remote_config_ios`,
/// "training_data_set_ios"; Android's is "training_data_set_sept").
///
/// It uses Firestore's REST API instead of the Firebase SDK, because the keyboard extension has
/// no Firebase SDK. Records wait in the App Group until they are sent, so nothing is lost when
/// the phone is offline: the next record sends them too.
struct FirestoreTrainingDataLogger: TrainingDataLogger {
    func log(_ record: ImproveTrainingRecord) {
        Task {
            await TrainingDataUploader.shared.enqueue(record)
        }
    }
}

/// Sends the queued records one at a time (an actor, so two sends never overlap).
actor TrainingDataUploader {
    static let shared = TrainingDataUploader()

    private static let queueKey = "NKTrainingDataQueue"
    /// Older records are dropped beyond this, so a long offline spell can't grow the queue forever.
    private static let maxQueued = 100

    private let defaults = UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    private var isSending = false

    func enqueue(_ record: ImproveTrainingRecord) async {
        var queue = load()
        queue.append(record)
        save(Array(queue.suffix(Self.maxQueued)))
        await sendQueued()
    }

    private func sendQueued() async {
        guard !isSending, let project = FirebaseProject.current else { return }
        isSending = true
        defer { isSending = false }
        let records = RemoteSettings.current.dbCollection
        // Records added while sending are picked up by the same loop.
        while let record = load().first {
            let result = await create(id: record.id, in: records, fields: record.firestoreFields, project: project)
            switch result {
            case .saved:
                NSLog("Training data: saved %@ to %@", record.id, records)
            case .refused:
                break
            case .retryLater:
                return
            }
            save(load().filter { $0.id != record.id })
        }
    }

    private enum CreateResult {
        /// Firestore has the document (also when it was already there).
        case saved
        /// A bad request that won't work on retry either: the record is dropped.
        case refused
        /// Offline, a server error, or the security rules: kept for the next try.
        case retryLater
    }

    private func create(id: String, in collectionPath: String, fields: [String: Any], project: FirebaseProject) async -> CreateResult {
        var components = URLComponents(string: "https://firestore.googleapis.com/v1/projects/\(project.projectID)/databases/(default)/documents/\(collectionPath)")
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
                return .saved
            case 401, 403:
                // The security rules don't allow this path (yet): keep it until they do.
                NSLog("Training data: Firestore rules refused %@/%@ (%d), will retry: %@", collectionPath, id, status, reason)
                return .retryLater
            case 400, 404:
                NSLog("Training data: Firestore refused %@/%@ (%d): %@", collectionPath, id, status, reason)
                return .refused
            default:
                NSLog("Training data: will retry %@/%@ (HTTP %d)", collectionPath, id, status)
                return .retryLater
            }
        } catch {
            NSLog("Training data: will retry %@/%@ (%@)", collectionPath, id, error.localizedDescription)
            return .retryLater
        }
    }

    private func load() -> [ImproveTrainingRecord] {
        guard let data = defaults?.data(forKey: Self.queueKey) else { return [] }
        return (try? JSONDecoder().decode([ImproveTrainingRecord].self, from: data)) ?? []
    }

    private func save(_ queue: [ImproveTrainingRecord]) {
        defaults?.set(try? JSONEncoder().encode(queue), forKey: Self.queueKey)
    }
}

/// The Firebase project from GoogleService-Info.plist. The keyboard extension reads the file
/// from the app that contains it.
struct FirebaseProject: Sendable {
    let projectID: String
    let apiKey: String
    let bundleID: String

    static let current: FirebaseProject? = {
        let appBundle = Bundle.main.bundleURL.pathExtension == "appex"
            ? Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            : Bundle.main.bundleURL
        let url = appBundle.appendingPathComponent("GoogleService-Info.plist")
        guard let plist = NSDictionary(contentsOf: url),
              let projectID = plist["PROJECT_ID"] as? String,
              let apiKey = plist["API_KEY"] as? String,
              let bundleID = plist["BUNDLE_ID"] as? String else {
            NSLog("Training data: GoogleService-Info.plist not found")
            return nil
        }
        return FirebaseProject(projectID: projectID, apiKey: apiKey, bundleID: bundleID)
    }()
}
