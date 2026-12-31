import Foundation

extension Notification.Name {
    /// Posted on the main thread when newly loaded word lists can give better suggestions.
    static let predictionDictionariesDidLoad = Notification.Name("NKPredictionDictionariesDidLoad")
}

/// The one place the keyboard asks for suggestions and reports finished words.
///
/// Each process (the app with its in-app keyboard, and the keyboard extension) has one shared
/// service, for one language at a time. It:
/// - loads that language's installed pack off the main thread (only that language is held in
///   memory), and loads again after the app installs a newer one (`prepare(language:packLocale:)`).
///   One pack loads at a time, and only the language the keyboard stays on: tapping the globe
///   through several languages loads the last one only;
///   English falls back to the first English lists until its pack is installed;
/// - answers suggestion requests at once from memory;
/// - saves learned words shortly after they change, and on demand (`saveNow()`).
@MainActor
final class PredictionService {
    static let shared = PredictionService()

    private let storage: PredictionStorage
    private let packs: LanguagePackStore
    private var engine: TextPredictionEngine
    /// The language code suggestions are for ("en", "ur"…).
    private(set) var language: String
    private var packLocale: String?
    private var loadedSignature: String?
    /// The pack to load next, once the one loading (if any) is done.
    private var pendingLoad: PackLoad?
    private var isLoading = false
    private var saveTask: Task<Void, Never>?

    init(storage: PredictionStorage = .shared, language: String = "en") {
        self.storage = storage
        packs = LanguagePackStore(storage: storage)
        self.language = language
        packLocale = language == "en" ? "en-GB" : nil
        engine = Self.makeEngine(storage: storage, language: language)
    }

    private static func makeEngine(storage: PredictionStorage, language: String) -> TextPredictionEngine {
        let userDictionary = storage.userDictionaryFile(language: language).map(UserDictionary.load(from:)) ?? UserDictionary()
        return TextPredictionEngine(userDictionary: userDictionary, language: language)
    }

    /// Whether the downloaded word lists are loaded (suggestions are limited until they are).
    var hasDictionaries: Bool {
        engine.lexicon != nil
    }

    /// Switches to `language` (dropping the previous language's words from memory and its
    /// suggestions) and loads its installed pack in the background if it is new or changed
    /// since the last load. Call it whenever the keyboard appears; it does nothing when nothing
    /// changed. Without a pack the keyboard still types, with only what it learned.
    ///
    /// - Parameters:
    ///   - language: the language code ("en", "ur"…).
    ///   - packLocale: its language pack ("en-GB", "ur-PK"…), nil when it has none.
    func prepare(language: String = "en", packLocale: String? = "en-GB") {
        if language != self.language {
            saveNow()
            self.language = language
            engine = Self.makeEngine(storage: storage, language: language)
            loadedSignature = nil
            pendingLoad = nil
        }
        self.packLocale = packLocale

        let files: (signature: String, words: URL, bigrams: URL?, trigrams: URL?, supplement: URL?)
        if let packLocale, let pack = packs.installedPack(for: packLocale), let words = pack.file(.unigram) {
            files = ("pack|" + pack.signature, words, pack.file(.bigram), pack.file(.trigram), pack.file(.supplement))
        } else if language == "en", let signature = storage.dictionarySignature(), let words = storage.existingFile(for: .words) {
            files = ("legacy|" + signature, words, storage.existingFile(for: .bigrams), nil, nil)
        } else {
            return
        }
        guard files.signature != loadedSignature, files.signature != loadingSignature else { return }
        pendingLoad = PackLoad(
            signature: files.signature,
            language: language,
            words: files.words,
            bigrams: files.bigrams ?? files.words.deletingLastPathComponent().appendingPathComponent("none"),
            trigrams: files.trigrams,
            supplement: files.supplement
        )
        loadNextPack()
    }

    /// Whether word lists are being loaded, or about to be: when the keyboard needs most memory.
    var isLoadingDictionaries: Bool {
        isLoading || pendingLoad != nil
    }

    /// For UI tests: the language, the pack loaded, loading and waiting, and the last load.
    var debugStatus: String {
        "\(language) loaded=\(loadedSignature ?? "-") loading=\(loadingSignature ?? "-") pending=\(pendingLoad?.signature ?? "-") last=\(lastLoadNote)"
    }
    private var lastLoadNote = "-"

    private struct PackLoad: Sendable {
        let signature: String
        let language: String
        let words: URL
        let bigrams: URL
        let trigrams: URL?
        /// Neural Key's own words, which come in the pack (from Firebase) like the lists.
        let supplement: URL?
    }

    /// The signature of the pack loading now.
    private var loadingSignature: String?

    /// Loads the pending pack, unless one is loading (it is loaded when that one is done).
    private func loadNextPack() {
        guard !isLoading, let load = pendingLoad else { return }
        isLoading = true
        Task { [weak self] in
            // A moment first: while the globe is tapped through languages, they are skipped.
            try? await Task.sleep(for: .milliseconds(350))
            guard let self else { return }
            guard self.pendingLoad?.signature == load.signature else {
                self.isLoading = false
                self.loadNextPack()
                return
            }
            self.pendingLoad = nil
            self.loadingSignature = load.signature
            let started = Date()
            let lexicon = await Task.detached(priority: .userInitiated) {
                try? Lexicon.load(
                    wordsFile: load.words,
                    bigramsFile: load.bigrams,
                    trigramsFile: load.trigrams,
                    supplementFile: load.supplement,
                    language: load.language
                )
            }.value
            self.isLoading = false
            self.loadingSignature = nil
            let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
            self.lastLoadNote = "\(load.language):\(lexicon == nil ? "failed" : "ok"):\(milliseconds)ms"
            if let lexicon, self.language == load.language, self.pendingLoad == nil {
                self.engine.lexicon = lexicon
                self.loadedSignature = load.signature
                print("[TextPrediction] Loaded \(load.language) (\(load.signature)): \(lexicon.wordCount) words in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
                NotificationCenter.default.post(name: .predictionDictionariesDidLoad, object: self)
            }
            self.loadNextPack()
        }
    }

    func predictions(for context: TextContext, limit: Int) -> [Prediction] {
        engine.predictions(for: context, limit: limit)
    }

    /// Reports a finished word so the keyboard learns from it.
    func learn(_ word: String, context: TextContext, source: LearningSource) {
        let before = engine.userDictionary
        engine.learn(word, context: context, source: source)
        if engine.userDictionary != before {
            scheduleSave()
        }
    }

    /// Writes learned words now, e.g. when the keyboard is dismissed.
    func saveNow() {
        guard saveTask != nil else { return }
        saveTask?.cancel()
        saveTask = nil
        write(engine.userDictionary)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TextPredictionConfiguration.Learning.saveDelay))
            guard !Task.isCancelled, let self else { return }
            self.saveTask = nil
            self.write(self.engine.userDictionary)
        }
    }

    private func write(_ dictionary: UserDictionary) {
        guard let file = storage.userDictionaryFile(language: language) else { return }
        Task.detached(priority: .utility) {
            do {
                try dictionary.save(to: file)
            } catch {
                print("[TextPrediction] Saving learned words failed: \(error)")
            }
        }
    }
}
