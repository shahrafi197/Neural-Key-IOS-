import Foundation

/// Remote Config is fetched once a day. For changes that can't wait (more rewrites, a new AI
/// key), `urgentUpdateRemoteConfigVersionIOS` in the Firebase Realtime Database is raised:
/// the app and the keyboard read it each time they open, and when it is above the version saved
/// in preferences they fetch Remote Config at once and save the new version.
///
/// The keyboard has no Firebase SDK, so it uses the same REST calls the SDK makes, with the
/// Firebase options the app saves in the App Group at launch (never in the repo).
enum UrgentRemoteConfig {
    /// The Realtime Database value (at the database root).
    static let databaseKey = "urgentUpdateRemoteConfigVersionIOS"
    private static let savedVersionKey = "NKUrgentRemoteConfigVersion"
    private static let optionsKey = "NKFirebaseClientOptions"

    /// What the REST calls need, from the app's GoogleService-Info.plist.
    struct ClientOptions: Codable, Equatable, Sendable {
        var apiKey: String
        var appID: String
        var projectID: String
        var projectNumber: String
        var bundleID: String
        var databaseURL: String
    }

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    /// The version whose values are saved (0 before the first urgent fetch).
    static var savedVersion: Int {
        get { defaults?.integer(forKey: savedVersionKey) ?? 0 }
        set { defaults?.set(newValue, forKey: savedVersionKey) }
    }

    static var clientOptions: ClientOptions? {
        get {
            guard let data = defaults?.data(forKey: optionsKey) else { return nil }
            return try? JSONDecoder().decode(ClientOptions.self, from: data)
        }
        set {
            defaults?.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: optionsKey)
        }
    }

    /// The urgent version in the Realtime Database, or nil when it can't be read (offline).
    static func remoteVersion(databaseURL: String) async -> Int? {
        guard let url = URL(string: "\(databaseURL)/\(databaseKey).json") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: CharacterSet(charactersIn: "\" \n")) else {
            return nil
        }
        return Int(text)
    }

    /// For the keyboard: fetches Remote Config through REST when the urgent version went up, or
    /// once a day (the saved values are a day old: the app wasn't opened), and saves the values
    /// and the version. Returns true when new values were saved.
    @discardableResult
    static func refreshIfNeeded() async -> Bool {
        guard let options = clientOptions else { return false }
        let version = await remoteVersion(databaseURL: options.databaseURL)
        let isUrgent = (version ?? 0) > savedVersion
        let isDayOld = RemoteSettings.fetchedAt.map { Date().timeIntervalSince($0) > 24 * 60 * 60 } ?? true
        guard isUrgent || isDayOld else { return false }
        do {
            let entries = try await RemoteConfigREST.fetch(options: options)
            RemoteSettings.save(RemoteSettings.merged(entries))
            if let version, version > savedVersion {
                savedVersion = version
            }
            NSLog("Remote Config: fetched in the keyboard (%@)", isUrgent ? "urgent version \(version ?? 0)" : "daily")
            return true
        } catch {
            NSLog("Remote Config: urgent fetch failed (%@)", error.localizedDescription)
            return false
        }
    }
}

extension RemoteSettings {
    /// The values to save from Remote Config's parameters: only the iOS JSON in
    /// `remote_config_ios` (the top-level parameters are Android's); a key missing from it keeps
    /// the app's default. Logs the names (never the values) of keys missing from the JSON and of
    /// JSON keys the app doesn't use.
    static func merged(_ entries: [String: String]) -> [String: String] {
        let iOS = iOSValues(fromJSON: entries[iOSParametersKey] ?? "")
        let known = Set(Key.allCases.map(\.rawValue))
        let missing = Key.allCases.map(\.rawValue).filter { iOS[$0] == nil }
        let unused = iOS.keys.filter { !known.contains($0) }.sorted()
        NSLog(
            "Remote Config: %d of %d keys from %@; missing (defaults used): %@; not used by the app: %@",
            known.count - missing.count, known.count, iOSParametersKey,
            missing.isEmpty ? "none" : missing.joined(separator: ", "),
            unused.isEmpty ? "none" : unused.joined(separator: ", ")
        )
        return Dictionary(uniqueKeysWithValues: Key.allCases.map { key in
            (key.rawValue, iOS[key.rawValue] ?? key.defaultValue)
        })
    }
}

/// Remote Config's client REST API (what the Firebase SDK calls): register an installation,
/// then fetch the parameters with its token.
enum RemoteConfigREST {
    enum FetchError: LocalizedError {
        case http(Int)
        case unreadable

        var errorDescription: String? {
            switch self {
            case .http(let code): "HTTP \(code)"
            case .unreadable: "unreadable answer"
            }
        }
    }

    static func fetch(options: UrgentRemoteConfig.ClientOptions) async throws -> [String: String] {
        let installation = try await post(
            "https://firebaseinstallations.googleapis.com/v1/projects/\(options.projectID)/installations",
            body: ["fid": newFID(), "appId": options.appID, "authVersion": "FIS_v2", "sdkVersion": "i:11.0.0"],
            options: options
        )
        guard let fid = installation["fid"] as? String,
              let token = (installation["authToken"] as? [String: Any])?["token"] as? String else {
            throw FetchError.unreadable
        }
        let info = Bundle.main.infoDictionary ?? [:]
        let answer = try await post(
            "https://firebaseremoteconfig.googleapis.com/v1/projects/\(options.projectNumber)/namespaces/firebase:fetch",
            body: [
                "appInstanceId": fid,
                "appInstanceIdToken": token,
                "appId": options.appID,
                "languageCode": Locale.current.identifier,
                "timeZone": TimeZone.current.identifier,
                "appVersion": info["CFBundleShortVersionString"] as? String ?? "",
                "appBuild": info["CFBundleVersion"] as? String ?? "",
                "packageName": options.bundleID,
                "sdkVersion": "11.0.0"
            ],
            options: options,
            installationToken: token
        )
        guard let entries = answer["entries"] as? [String: String] else {
            throw FetchError.unreadable
        }
        return entries
    }

    private static func post(
        _ address: String,
        body: [String: String],
        options: UrgentRemoteConfig.ClientOptions,
        installationToken: String? = nil
    ) async throws -> [String: Any] {
        guard let url = URL(string: address) else { throw FetchError.unreadable }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(options.apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue(options.bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        if let installationToken {
            request.setValue(installationToken, forHTTPHeaderField: "X-Goog-Firebase-Installations-Auth")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw FetchError.http(status) }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw FetchError.unreadable
        }
        return object
    }

    /// A Firebase installation ID: 17 random bytes, the first 4 bits 0111, base64url, 22 chars.
    private static func newFID() -> String {
        var bytes = (0..<17).map { _ in UInt8.random(in: 0...255) }
        bytes[0] = 0x70 | (bytes[0] & 0x0F)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .prefix(22)
            .description
    }
}
