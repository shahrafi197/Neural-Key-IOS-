import Foundation

/// The installed language packs, in the App Group container the app and the keyboards share.
///
///     <root>/TextPrediction/Packs/installed.json            locale → installed version
///     <root>/TextPrediction/Packs/en-GB/2026.12.11.1/frequency_dictionary.txt
///     <root>/TextPrediction/Packs/en-GB/2026.12.11.1/bigram_frequency_dictionary.txt
///     <root>/TextPrediction/Packs/en-GB/2026.12.11.1/trigram_frequency_dictionary.txt
///
/// The app writes (see `LanguagePackInstaller`); the keyboards only read. A version folder is
/// complete before `installed.json` names it, so a keyboard never reads a half-installed pack.
struct LanguagePackStore: Sendable {
    struct InstalledPack: Codable, Equatable, Sendable {
        let locale: String
        let version: String
        let sha256: String
        let files: [LanguagePackFile]
        let installedAt: Date
    }

    /// An installed pack's files, ready to load.
    struct Pack: Equatable, Sendable {
        let locale: String
        let version: String
        let folder: URL
        /// When it was installed: a pack downloaded again at the same version (a raised
        /// `prediction_data_version`) still changes the signature.
        var installedAt: Date? = nil

        func file(_ file: LanguagePackFile) -> URL? {
            let url = folder.appendingPathComponent(file.installedName)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }

        /// Changes when another version (or the same one again) is installed, so a running
        /// keyboard knows to reload.
        var signature: String {
            "\(locale)|\(version)" + (installedAt.map { "|\(Int($0.timeIntervalSince1970))" } ?? "")
        }
    }

    static let folderName = "Packs"
    private static let indexFileName = "installed.json"

    /// Searched in order, like `PredictionStorage.roots` (the App Group first).
    let roots: [URL]

    init(roots: [URL]) {
        self.roots = roots.map { $0.appendingPathComponent(Self.folderName, isDirectory: true) }
    }

    init(storage: PredictionStorage) {
        self.init(roots: storage.roots)
    }

    static let shared = LanguagePackStore(storage: .shared)

    /// The installed pack for `locale`, if its files are on disk.
    func installedPack(for locale: String) -> Pack? {
        for root in roots {
            guard let installed = Self.readIndex(in: root)[locale] else { continue }
            let pack = Pack(locale: locale, version: installed.version, folder: Self.folder(for: installed, in: root),
                            installedAt: installed.installedAt)
            if pack.file(.unigram) != nil || pack.file(.pinyin) != nil {
                return pack
            }
        }
        return nil
    }

    func installedVersion(of locale: String) -> InstalledPack? {
        guard let root = writableRoot else { return nil }
        let installed = Self.readIndex(in: root)[locale]
        guard let installed, installedPack(for: locale)?.version == installed.version else { return nil }
        return installed
    }

    /// The first root that can be written, created if needed.
    var writableRoot: URL? {
        roots.first { root in
            guard (try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)) != nil else {
                return false
            }
            return FileManager.default.isWritableFile(atPath: root.path)
        }
    }

    // MARK: - Writing (the app)

    /// A new, empty folder inside the packs folder to unpack into before installing.
    func makeStagingFolder() throws -> URL {
        guard let root = writableRoot else { throw CocoaError(.fileWriteNoPermission) }
        let folder = root.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Moves a verified staging folder into place, records it, then removes older versions of
    /// that language. Until this returns, the previous version stays the one in use.
    func install(stagingFolder: URL, as installed: InstalledPack) throws {
        guard let root = writableRoot else { throw CocoaError(.fileWriteNoPermission) }
        let fileManager = FileManager.default
        let destination = Self.folder(for: installed, in: root)
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.moveItem(at: stagingFolder, to: destination)

        var index = Self.readIndex(in: root)
        index[installed.locale] = installed
        try Self.writeIndex(index, in: root)

        let languageFolder = destination.deletingLastPathComponent()
        for old in (try? fileManager.contentsOfDirectory(at: languageFolder, includingPropertiesForKeys: nil)) ?? []
        where old.lastPathComponent != destination.lastPathComponent {
            try? fileManager.removeItem(at: old)
        }
    }

    /// Clears folders left by an install that was interrupted.
    func removeStagingFolders() {
        guard let root = writableRoot else { return }
        let fileManager = FileManager.default
        for item in (try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where item.lastPathComponent.hasPrefix(".staging-") {
            try? fileManager.removeItem(at: item)
        }
    }

    // MARK: - Index

    private static func folder(for installed: InstalledPack, in root: URL) -> URL {
        root.appendingPathComponent(safeComponent(installed.locale), isDirectory: true)
            .appendingPathComponent(safeComponent(installed.version), isDirectory: true)
    }

    /// Letters, digits, "-" and "." only, so a manifest value can't name a folder elsewhere.
    private static func safeComponent(_ value: String) -> String {
        let allowed = value.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "." }
        let cleaned = String(String.UnicodeScalarView(allowed)).replacingOccurrences(of: "..", with: ".")
        return cleaned.isEmpty ? "_" : cleaned
    }

    private static func readIndex(in root: URL) -> [String: InstalledPack] {
        let file = root.appendingPathComponent(indexFileName)
        guard let data = try? Data(contentsOf: file),
              let index = try? JSONDecoder().decode([String: InstalledPack].self, from: data) else { return [:] }
        return index
    }

    private static func writeIndex(_ index: [String: InstalledPack], in root: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(index).write(to: root.appendingPathComponent(indexFileName), options: .atomic)
    }
}
