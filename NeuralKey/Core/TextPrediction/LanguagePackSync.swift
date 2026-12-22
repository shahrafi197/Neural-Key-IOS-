import FirebaseStorage
import UIKit

/// Keeps the language packs the user needs installed, in the background: those of the
/// keyboard's languages (English always, their region's and the app language they chose, and
/// any they turned on in Home › Keyboards). Nothing else is downloaded, and a pack already
/// installed is never downloaded again (see `LanguagePackInstaller`); the keyboard reads what is
/// installed.
///
/// Runs at launch, when the app comes back to the front, and when a language is turned on.
///
/// Remote Config's `prediction_versions` (in `remote_config_ios`): a version for each language
/// ({"en": 2, "ar": 1, "ur": 3 …}). A language whose version is above the one saved on the phone
/// downloads its pack again (even at the same pack version), then that version is saved. The
/// first time a language is seen (nothing saved yet) its version is only saved.
@MainActor
enum LanguagePackSync {
    private static var lastRun: (locales: [String], date: Date)?
    /// How often an unchanged set of packs is checked against the manifest for a newer version.
    private static let recheckInterval: TimeInterval = 6 * 60 * 60
    private static let savedVersionsKey = "NKSavedPredictionVersions"

    /// The version Remote Config gives a pack: by its locale ("en-GB") or its language ("en").
    static func remoteVersion(of locale: String, in versions: [String: Int]) -> Int {
        versions[locale] ?? versions[languageCode(of: locale)] ?? 0
    }

    /// "en-GB" → "en", "zh-Hans" → "zh".
    static func languageCode(of locale: String) -> String {
        String(locale.split(separator: "-").first ?? Substring(locale)).lowercased()
    }

    private static var savedVersions: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: savedVersionsKey) as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: savedVersionsKey) }
    }

    /// The packs whose Remote Config version is above the saved one; a language seen for the
    /// first time only has its version saved.
    static func raisedLocales(_ locales: [String]) -> [String: Int] {
        let versions = RemoteSettings.current.predictionVersions
        var saved = savedVersions
        var raised: [String: Int] = [:]
        for locale in locales {
            let remote = remoteVersion(of: locale, in: versions)
            if let current = saved[locale] {
                if remote > current { raised[locale] = remote }
            } else {
                saved[locale] = remote
            }
        }
        savedVersions = saved
        return raised
    }

    /// After a Remote Config fetch: downloads again the packs whose version went up.
    static func startIfVersionsRaised() {
        if !raisedLocales(wantedLocales()).isEmpty {
            start()
        }
    }

    static func start() {
        let locales = wantedLocales()
        let raised = raisedLocales(locales)
        if raised.isEmpty, let lastRun, lastRun.locales == locales, Date().timeIntervalSince(lastRun.date) < recheckInterval {
            return
        }
        lastRun = (locales, Date())
        if !raised.isEmpty {
            let list = raised.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
            print("[LanguagePacks] new prediction_versions, downloading again: \(list)")
            AdDebugLog.note("LanguagePacks", "new prediction_versions, downloading again: \(list)")
        }

        let application = UIApplication.shared
        var backgroundTask = UIBackgroundTaskIdentifier.invalid
        backgroundTask = application.beginBackgroundTask(withName: "DownloadLanguagePacks") {
            application.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
        // `-NKLanguagePacksOffline YES` (UI tests): as if there were no network.
        let source: LanguagePackSource = UserDefaults.standard.bool(forKey: "NKLanguagePacksOffline")
            ? OfflineLanguagePackSource() : FirebaseLanguagePackSource()
        Task {
            let outcomes = await LanguagePackInstaller.shared.installPacks(locales, from: source, force: Set(raised.keys))
            print("[LanguagePacks] \(outcomes.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))")
            let failed = outcomes.values.contains(where: { if case .failed = $0 { true } else { false } })
            if failed {
                lastRun = nil  // try again next time the app comes to the front
            }
            // Each pack downloaded again: its new version is saved (otherwise tried again next time).
            var saved = savedVersions
            var done: [String] = []
            for (locale, version) in raised {
                switch outcomes[locale] {
                case .installed?, .unavailable?:
                    saved[locale] = version
                    done.append("\(locale) \(version)")
                default:
                    break
                }
            }
            if !done.isEmpty {
                savedVersions = saved
                print("[LanguagePacks] prediction_versions saved: \(done.sorted().joined(separator: ", "))")
                AdDebugLog.note("LanguagePacks", "prediction_versions saved: \(done.sorted().joined(separator: ", "))")
            }
            // The in-app keyboard is English: pick up its pack.
            PredictionService.shared.prepare()
            if backgroundTask != .invalid {
                application.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
        }
    }

    /// The keyboard's languages as pack locales (each once, in the globe's order).
    static func wantedLocales() -> [String] {
        var seen = Set<String>()
        return KeyboardLanguages.enabled.compactMap(\.packLocale).filter { seen.insert($0).inserted }
    }
}

/// No network: every request fails, so only installed packs are used.
struct OfflineLanguagePackSource: LanguagePackSource {
    func manifestData() async throws -> Data {
        throw URLError(.notConnectedToInternet)
    }

    func download(storagePath: String, to file: URL) async throws {
        throw URLError(.notConnectedToInternet)
    }
}

/// The packs in Firebase Storage, through the Firebase SDK (the app's own project and bucket).
struct FirebaseLanguagePackSource: LanguagePackSource {
    private var storage: Storage {
        Storage.storage(url: "gs://\(LanguagePackLocation.bucket)")
    }

    func manifestData() async throws -> Data {
        let reference = storage.reference(withPath: LanguagePackLocation.manifestPath)
        return try await withCheckedThrowingContinuation { continuation in
            reference.getData(maxSize: 1 * 1024 * 1024) { data, error in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? URLError(.unknown))
                }
            }
        }
    }

    func download(storagePath: String, to file: URL) async throws {
        let reference = storage.reference(withPath: storagePath)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.write(toFile: file) { _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }
}
