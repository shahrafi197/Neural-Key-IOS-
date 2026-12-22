import CryptoKit
import Foundation

/// Where packs come from: Firebase Storage in the app (`FirebaseLanguagePackSource`), plain
/// HTTPS in the CI check. Paths are bucket paths from the manifest.
protocol LanguagePackSource: Sendable {
    /// The manifest's bytes.
    func manifestData() async throws -> Data
    /// Saves the object at `storagePath` to `file`.
    func download(storagePath: String, to file: URL) async throws
}

/// Downloads, checks and installs the language packs the user needs, in the app (keyboards
/// only read what is installed).
///
/// For each language asked for:
/// - an installed pack of the manifest's version is reused (no download, works offline);
/// - otherwise the ZIP is downloaded to a temporary file, its size and SHA-256 are checked
///   against the manifest, only the word-list files the manifest names are unpacked, each is
///   checked to be a real word list, and only then does it replace the installed version.
/// Any failure leaves the installed pack as it was, so typing never loses its suggestions.
actor LanguagePackInstaller {
    enum InstallError: Error, Equatable {
        case notInManifest(String)
        case sizeMismatch(expected: Int, actual: Int)
        case checksumMismatch
        case invalidWordList(LanguagePackFile, validLines: Int)
    }

    enum Outcome: Equatable, Sendable {
        /// The installed version is current.
        case upToDate(version: String)
        case installed(version: String)
        case unavailable
        case failed(String)
    }

    static let shared = LanguagePackInstaller(store: .shared)

    /// A pack file larger than this once unpacked is refused (the largest is about 5 MB).
    static let maxFileBytes = 60 * 1024 * 1024

    private let store: LanguagePackStore
    private var runningLocales: Set<String> = []

    init(store: LanguagePackStore) {
        self.store = store
    }

    /// Makes sure each of `locales` is installed and current. Returns what happened to each.
    @discardableResult
    /// `force`: these packs download even when the same version is installed (their version
    /// in Remote Config's `prediction_versions` went up).
    func installPacks(_ locales: [String], from source: LanguagePackSource, force: Set<String> = []) async -> [String: Outcome] {
        let wanted = locales.filter { !runningLocales.contains($0) }
        guard !wanted.isEmpty else { return [:] }
        runningLocales.formUnion(wanted)
        defer { runningLocales.subtract(wanted) }
        store.removeStagingFolders()

        let manifest: LanguagePackManifest
        do {
            manifest = try JSONDecoder().decode(LanguagePackManifest.self, from: try await source.manifestData())
        } catch {
            print("[LanguagePacks] Manifest unavailable: \(error)")
            return Dictionary(uniqueKeysWithValues: wanted.map { ($0, .failed("manifest: \(error)")) })
        }

        var outcomes: [String: Outcome] = [:]
        for locale in wanted {
            guard let pack = manifest.packs[locale] else {
                outcomes[locale] = .unavailable
                continue
            }
            if !force.contains(locale), let installed = store.installedVersion(of: locale), installed.version == pack.version {
                outcomes[locale] = .upToDate(version: pack.version)
                continue
            }
            do {
                try await install(pack, from: source)
                outcomes[locale] = .installed(version: pack.version)
                print("[LanguagePacks] Installed \(locale) \(pack.version)")
            } catch {
                outcomes[locale] = .failed("\(error)")
                print("[LanguagePacks] Installing \(locale) failed: \(error)")
            }
        }
        return outcomes
    }

    private func install(_ pack: LanguagePackManifest.Pack, from source: LanguagePackSource) async throws {
        let fileManager = FileManager.default
        let zipFile = fileManager.temporaryDirectory.appendingPathComponent("language-pack-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipFile) }
        try await source.download(storagePath: pack.storagePath, to: zipFile)

        let data = try Data(contentsOf: zipFile)
        guard data.count == pack.sizeBytes else {
            throw InstallError.sizeMismatch(expected: pack.sizeBytes, actual: data.count)
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == pack.sha256.lowercased() else { throw InstallError.checksumMismatch }

        let staging = try store.makeStagingFolder()
        do {
            let zip = try ZipReader(data: data)
            var installedFiles: [LanguagePackFile] = []
            for file in LanguagePackFile.allCases {
                guard let path = pack.files[file.rawValue] else { continue }
                let contents = try zip.contents(of: path, maxBytes: Self.maxFileBytes)
                let validLines = Self.validLines(in: contents, file: file)
                let expected = pack.counts?[file.rawValue] ?? 0
                // A real list: at least 100 entries and most of what the manifest counts.
                guard validLines >= max(100, expected / 2) else {
                    throw InstallError.invalidWordList(file, validLines: validLines)
                }
                try contents.write(to: staging.appendingPathComponent(file.installedName), options: .atomic)
                installedFiles.append(file)
            }
            guard installedFiles.contains(.unigram) || installedFiles.contains(.pinyin) else {
                throw InstallError.invalidWordList(.unigram, validLines: 0)
            }
            try store.install(
                stagingFolder: staging,
                as: .init(locale: pack.locale, version: pack.version, sha256: digest, files: installedFiles, installedAt: Date())
            )
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    private static func validLines(in data: Data, file: LanguagePackFile) -> Int {
        let text = String(decoding: data, as: UTF8.self)
        switch file {
        case .unigram:
            return FrequencyListParser.words(in: text).count
        case .bigram, .trigram:
            return FrequencyListParser.phrases(in: text).count
        case .pinyin:
            return text.split(whereSeparator: \.isNewline).filter { $0.contains("\t") }.count
        case .supplement:
            let supplement = FrequencyListParser.supplement(in: text)
            return supplement.words.count + supplement.bigrams.count + supplement.trigrams.count
        }
    }
}

/// Downloads packs over HTTPS from the bucket's public Firebase Storage endpoint (CI check).
struct HTTPLanguagePackSource: LanguagePackSource {
    let bucket: String
    let manifestPath: String
    var session: URLSession = .shared

    private func url(for path: String) -> URL {
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? path
        return URL(string: "https://firebasestorage.googleapis.com/v0/b/\(bucket)/o/\(encoded)?alt=media")!
    }

    func manifestData() async throws -> Data {
        let (data, response) = try await session.data(from: url(for: manifestPath))
        try Self.check(response)
        return data
    }

    func download(storagePath: String, to file: URL) async throws {
        let (downloaded, response) = try await session.download(from: url(for: storagePath))
        try Self.check(response)
        try FileManager.default.moveItem(at: downloaded, to: file)
    }

    private static func check(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw URLError(.badServerResponse) }
    }
}

/// The packs' place in Firebase Storage (the app's own Firebase project's bucket).
enum LanguagePackLocation {
    static let bucket = "find-my-phone-46f77.firebasestorage.app"
    static let manifestPath = "neural-key-language-packs/manifest.json"
}
