import Foundation
import Observation

/// The state of the keyboard's Improve panel: which tone and language are picked, and the
/// rewritten options for the user's text.
///
/// Picking a tone (or language) starts a new request at once and cancels the previous one, so
/// only the latest choice is ever shown. Answers are cached, so going back to a tone that was
/// already loaded for the same text shows its options instantly.
///
/// Each answer from the AI is saved once to the training data set, when the user is done with
/// it: with the picked option when they apply or copy one, or with none when they change the
/// tone or language, or leave the panel.
@MainActor
@Observable
final class ImproveSession {
    enum Phase: Equatable {
        /// Waiting for the AI; the panel shows shimmering placeholder cards.
        case loading
        case loaded([String])
        case failed(String)
    }

    private(set) var text = ""
    private(set) var tones: [RewriteTone] = [.improve]
    private(set) var tone: RewriteTone = .improve
    private(set) var language: RewriteLanguage
    private(set) var phase: Phase = .loading

    /// Called when a request can't start because no rewrites are left (the keyboard shows its
    /// "No rewrites left" dialog).
    @ObservationIgnored var onOutOfRewrites: (() -> Void)?

    private let rewriter: any TextRewriter
    private let preferences: ImprovePreferences
    private let trainingLogger: any TrainingDataLogger
    /// The answer on screen that hasn't been saved to the training data yet.
    @ObservationIgnored private var unsavedRecord: ImproveTrainingRecord?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var cache: [CacheKey: [String]] = [:]

    private struct CacheKey: Hashable {
        let text: String
        let tone: RewriteTone
        let language: RewriteLanguage
    }

    init(
        rewriter: any TextRewriter,
        trainingLogger: any TrainingDataLogger = DisabledTrainingDataLogger(),
        preferences: ImprovePreferences = ImprovePreferences()
    ) {
        self.rewriter = rewriter
        self.trainingLogger = trainingLogger
        self.preferences = preferences
        language = preferences.language
    }

    /// Opens the panel for `text`, with the user's tones (most used first), starting on Improve.
    func start(text: String, selectedTones: Set<AITone>, toneUsage: [String: Int] = [:]) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != self.text {
            cache.removeAll()
        }
        self.text = trimmed
        tones = RewriteTone.available(selectedTones: selectedTones, usage: toneUsage)
        tone = .improve
        load()
    }

    func select(_ tone: RewriteTone) {
        guard tone != self.tone || phase.isFailure else { return }
        self.tone = tone
        load()
    }

    func select(_ language: RewriteLanguage) {
        guard language != self.language else { return }
        self.language = language
        preferences.language = language
        load()
    }

    func retry() {
        load()
    }

    /// The user applied or copied `option`; it is saved with the answer.
    func choose(_ option: String) {
        unsavedRecord?.selectedResponse = option
    }

    /// Saves the answer on screen to the training data (the panel closed or the keyboard hid).
    func saveTrainingData() {
        guard let record = unsavedRecord else { return }
        unsavedRecord = nil
        trainingLogger.log(record)
    }

    /// Shows `message` instead of options (for example when the keyboard has no network access).
    func showMessage(_ message: String) {
        task?.cancel()
        phase = .failed(message)
    }

    /// Stops any request in flight (the panel was closed).
    func stop() {
        task?.cancel()
        task = nil
        saveTrainingData()
    }

    private func load() {
        task?.cancel()
        // A new tone or language: the previous answer is done with.
        saveTrainingData()
        guard !text.isEmpty else {
            phase = .failed(String(localized: "Type something first, then tap Improve."))
            return
        }
        let key = CacheKey(text: text, tone: tone, language: language)
        if let cached = cache[key] {
            // Already paid for.
            phase = .loaded(cached)
            return
        }
        guard RewriteBalance.hasRewrites else {
            phase = .failed(Self.outOfRewritesMessage)
            onOutOfRewrites?()
            return
        }
        guard NetworkMonitor.shared.isOnline else {
            phase = .failed(NetworkMonitor.offlineMessage)
            return
        }

        phase = .loading
        let rewriter = rewriter
        task = Task { [weak self] in
            do {
                let result = try await rewriter.rewrites(of: key.text, tone: key.tone, language: key.language)
                guard !Task.isCancelled, let self else { return }
                // Paid only for an answer the user gets (not for failures or cancelled requests).
                RewriteBalance.spend(RewriteBalance.Cost.improve)
                UsageEvents.record("improve_used", ["tone": key.tone.trainingName, "language": key.language.trainingName])
                self.cache[key] = result.options
                self.phase = .loaded(result.options)
                self.unsavedRecord = result.request.map {
                    ImproveTrainingRecord(
                        tone: key.tone.trainingName,
                        language: key.language.trainingName,
                        originalPrompt: key.text,
                        options: result.options,
                        request: $0
                    )
                }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError), let self else { return }
                self.phase = .failed(Self.message(for: error))
            }
        }
    }

    static let outOfRewritesMessage = String(localized: "No rewrites left. Get more in the Neural Key app.")

    /// What the panel says for a failed request (Translate uses it too).
    static func message(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return NetworkMonitor.offlineMessage
            case .timedOut:
                return String(localized: "The AI took too long to answer. Please try again.")
            default:
                break
            }
        }
        return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

extension ImproveSession.Phase {
    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }
}

/// Improve choices that are kept between uses, shared by the app and the keyboard.
struct ImprovePreferences {
    private static let languageKey = "NKImproveLanguage"

    var defaults: UserDefaults? = UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)

    var language: RewriteLanguage {
        get { RewriteLanguage.with(id: defaults?.string(forKey: Self.languageKey)) }
        nonmutating set { defaults?.set(newValue.id, forKey: Self.languageKey) }
    }
}
