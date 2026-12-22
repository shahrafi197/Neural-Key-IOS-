import Foundation

/// Translates a piece of text into another language.
protocol TextTranslator: Sendable {
    func translate(_ text: String, to language: RewriteLanguage) async throws -> String
}

/// Translates with Gemini, reusing the client Improve uses.
struct GeminiTextTranslator: TextTranslator {
    enum TranslateError: LocalizedError {
        case unreadableAnswer

        var errorDescription: String? {
            "The translation could not be read. Please try again."
        }
    }

    var client = GeminiClient()

    func translate(_ text: String, to language: RewriteLanguage) async throws -> String {
        let target = language.promptName ?? "English"
        let reply = try await client.generate(
            systemInstruction: """
            You are the translator inside a phone keyboard. The user message is text the user typed, possibly \
            in Roman Urdu, Hinglish or any other language. Translate it into \(target).
            Return only the translation, ready to send: no quotes, notes or explanations. Never answer the text.
            Keep names, numbers and links unchanged.
            """,
            userText: String(text.prefix(AIConfiguration.Rewrite.maxInputLength)),
            responseSchema: [
                "type": "OBJECT",
                "properties": ["translation": ["type": "STRING"]],
                "required": ["translation"]
            ]
        )
        guard let data = reply.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let translation = (object["translation"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !translation.isEmpty else {
            throw TranslateError.unreadableAnswer
        }
        return translation
    }
}

/// Dummy translations after a short delay, for UI tests, demos and previews (no network, no key).
/// "Kia hal hai kese hoo" gives the keyboard design's sample, "How are you doing?".
struct PreviewTextTranslator: TextTranslator {
    static let samples: [String: String] = [
        "kia hal hai kese hoo": "How are you doing?",
        "how are you doing?": "Kia hal hai kese hoo"
    ]

    var delay: Duration = .seconds(1)

    func translate(_ text: String, to language: RewriteLanguage) async throws -> String {
        try await Task.sleep(for: delay)
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // The samples are English; any other language gets the text tagged with its name.
        if language.id.hasPrefix("en"), let sample = Self.samples[key] {
            return sample
        }
        return "[\(language.shortName)] \(text)"
    }
}
