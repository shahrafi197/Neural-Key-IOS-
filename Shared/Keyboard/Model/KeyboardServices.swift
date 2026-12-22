import Foundation

/// The AI services the keyboard talks to, kept behind protocols so the keyboard does not
/// depend on any one of them. Swap an implementation here and the panels keep working unchanged.
struct KeyboardServices {
    var rewriter: any TextRewriter
    /// Where Improve answers are saved for training (Firestore, or nowhere).
    var trainingLogger: any TrainingDataLogger
    var translator: any TextTranslator
    /// Where the clipboard history is kept, and what reports newly copied text (nil: only the
    /// keyboard's own copy buttons add to it).
    var clipboardStorage: any ClipboardStorage
    var makeClipboardSource: @MainActor () -> (any ClipboardSource)?

    /// Gemini for Improve and Translate.
    static func live(placement: KeyboardConfiguration.Placement) -> KeyboardServices {
        KeyboardServices(
            rewriter: GeminiTextRewriter(),
            trainingLogger: FirestoreTrainingDataLogger(),
            translator: GeminiTextTranslator(),
            clipboardStorage: SharedDefaultsClipboardStorage(),
            makeClipboardSource: { SystemPasteboardSource() }
        )
    }

    /// Canned answers after a short delay: no network, API key or pasteboard (UI
    /// tests and demos).
    static var preview: KeyboardServices { KeyboardServices(
        rewriter: PreviewTextRewriter(),
        trainingLogger: DisabledTrainingDataLogger(),
        translator: PreviewTextTranslator(),
        // The history is saved as usual, but the system pasteboard isn't read (no paste prompts).
        clipboardStorage: SharedDefaultsClipboardStorage(),
        makeClipboardSource: { nil }
    ) }

    static func make(for configuration: KeyboardConfiguration) -> KeyboardServices {
        configuration.usesPreviewRewrites ? .preview : .live(placement: configuration.placement)
    }
}
