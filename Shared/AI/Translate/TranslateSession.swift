import Foundation
import Observation

/// The state of the keyboard's Translate panel (Figma › Keyboard/Default, "Translate"): the
/// original text, its translation and the language to translate into.
@MainActor
@Observable
final class TranslateSession {
    enum Phase: Equatable {
        case loading
        case translated(String)
        case failed(String)
    }

    private(set) var original = ""
    private(set) var language: RewriteLanguage
    private(set) var phase: Phase = .loading

    /// Called when a request can't start because no rewrites are left (the keyboard shows its
    /// "No rewrites left" dialog).
    @ObservationIgnored var onOutOfRewrites: (() -> Void)?

    private let translator: any TextTranslator
    private let preferences: TranslatePreferences
    @ObservationIgnored private var task: Task<Void, Never>?

    init(translator: any TextTranslator, preferences: TranslatePreferences = TranslatePreferences()) {
        self.translator = translator
        self.preferences = preferences
        language = preferences.language
    }

    /// The translation, once there is one.
    var translation: String? {
        if case .translated(let text) = phase { return text }
        return nil
    }

    func start(text: String) {
        original = text.trimmingCharacters(in: .whitespacesAndNewlines)
        load()
    }

    func select(_ language: RewriteLanguage) {
        guard language != self.language else { return }
        self.language = language
        preferences.language = language
        load()
    }

    /// Puts the translation in the Original box and translates it again (the ⇄ button).
    func swap() {
        guard let translation else { return }
        original = translation
        load()
    }

    func retry() {
        load()
    }

    func showMessage(_ message: String) {
        task?.cancel()
        phase = .failed(message)
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func load() {
        task?.cancel()
        guard !original.isEmpty else {
            phase = .failed(String(localized: "Type something first, then tap Translate."))
            return
        }
        guard RewriteBalance.hasRewrites else {
            phase = .failed(ImproveSession.outOfRewritesMessage)
            onOutOfRewrites?()
            return
        }
        guard NetworkMonitor.shared.isOnline else {
            phase = .failed(NetworkMonitor.offlineMessage)
            return
        }
        phase = .loading
        let translator = translator
        let text = original
        let language = language
        task = Task { [weak self] in
            do {
                let result = try await translator.translate(text, to: language)
                guard !Task.isCancelled, let self else { return }
                // Paid only for a translation the user gets.
                RewriteBalance.spend(RewriteBalance.Cost.translate)
                UsageEvents.record("translate_used", ["language": language.trainingName])
                self.phase = .translated(result)
            } catch {
                guard !Task.isCancelled, !(error is CancellationError), let self else { return }
                self.phase = .failed(ImproveSession.message(for: error))
            }
        }
    }
}

/// The Translate language, kept between uses and shared by the app and the keyboard.
struct TranslatePreferences {
    private static let languageKey = "NKTranslateLanguage"

    var defaults: UserDefaults? = UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)

    /// English (US) until the user picks another; "Detect" makes no sense as a target.
    var language: RewriteLanguage {
        get {
            let saved = RewriteLanguage.with(id: defaults?.string(forKey: Self.languageKey))
            return saved.isDetect ? .englishUS : saved
        }
        nonmutating set { defaults?.set(newValue.id, forKey: Self.languageKey) }
    }
}
