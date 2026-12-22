import Foundation

/// Produces alternative versions of a piece of text.
protocol TextRewriter: Sendable {
    func rewrites(of text: String, tone: RewriteTone, language: RewriteLanguage) async throws -> RewriteResult
}

/// The options, and how the AI was asked (nil for the demo rewriter, which asks no AI). The
/// request details are saved to the training data set once the user is done with the options.
struct RewriteResult: Sendable {
    struct Request: Sendable {
        let prompt: String
        let rawResponse: String
        let model: String
        let usage: GeminiClient.TokenUsage?
    }

    let options: [String]
    var request: Request? = nil
}

/// Asks Gemini for `AIConfiguration.Rewrite.optionCount` rewrites in one request.
struct GeminiTextRewriter: TextRewriter {
    enum RewriteError: LocalizedError {
        case unreadableAnswer

        var errorDescription: String? {
            "The AI's answer could not be read. Please try again."
        }
    }

    var client = GeminiClient()

    func rewrites(of text: String, tone: RewriteTone, language: RewriteLanguage) async throws -> RewriteResult {
        let input = String(text.prefix(AIConfiguration.Rewrite.maxInputLength))
        let systemInstruction = RewritePrompt.systemInstruction(tone: tone, language: language)
        let reply = try await client.reply(
            systemInstruction: systemInstruction,
            userText: input,
            responseSchema: RewritePrompt.responseSchema
        )
        #if DEBUG
        let usage = reply.usage
        NSLog(
            "Gemini usage: tone=%@ model=%@ prompt=%d output=%d thoughts=%d total=%d",
            tone.trainingName, reply.model, usage?.promptTokenCount ?? -1, usage?.candidatesTokenCount ?? -1,
            usage?.thoughtsTokenCount ?? 0, usage?.totalTokenCount ?? -1
        )
        #endif
        guard let options = RewritePrompt.options(fromReply: reply.text), !options.isEmpty else {
            throw RewriteError.unreadableAnswer
        }
        return RewriteResult(
            options: Array(options.prefix(AIConfiguration.Rewrite.optionCount)),
            request: .init(
                prompt: "\(systemInstruction)\n\nText: \(input)",
                rawResponse: reply.text,
                model: reply.model,
                usage: reply.usage
            )
        )
    }
}

/// Builds the request to the AI and reads its reply.
enum RewritePrompt {
    /// Quality first, balanced (chosen with the debug prompt lab on real messages): clearly
    /// better, polished and warm writing that still reads as the writer's own, every detail
    /// kept, and none of the obvious machine-written habits (Wikipedia's "Signs of AI writing").
    static func systemInstruction(tone: RewriteTone, language: RewriteLanguage) -> String {
        let count = AIConfiguration.Rewrite.optionCount
        let languageRule = language.promptName.map { "Write in \($0), translating if needed." }
            ?? "Write in the message's own language and script."
        return """
        Rewrite the user's message, typed on a phone keyboard and about to be sent. Never reply to it or answer its questions.
        Task: \(tone.instruction)
        \(languageRule)
        Give \(count) clearly different options the user would be glad to send, each only the new text.
        Each option should read noticeably better than the original: polished, warm and well put, like a message from someone who writes well, yet natural and believable as the writer's own, with contractions where they fit. Match the task's tone; a short friendly touch such as "Thanks!" only in casual or friendly messages. Keep roughly the original's length and formality unless the task changes them.
        Keep the exact meaning and every detail (names, numbers, dates, links, who is sick or late). Don't invent anything, and don't add openers such as "I hope you're doing well".
        Avoid the obvious AI tells: no em dashes or hashtags, emojis only if the original has them or the task asks, and never delve, seamless, leverage, elevate, foster, testament, crucial, "rest assured" or "please be advised".
        """
    }

    /// The reply must be `{"options": ["…", "…", "…"]}`.
    static let responseSchema: [String: Any] = [
        "type": "OBJECT",
        "properties": [
            "options": [
                "type": "ARRAY",
                "items": ["type": "STRING"]
            ]
        ],
        "required": ["options"]
    ]

    static func options(fromReply reply: String) -> [String]? {
        guard let data = reply.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let options = object["options"] as? [String] else { return nil }
        let cleaned = options
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return cleaned.isEmpty ? nil : cleaned
    }
}

/// Dummy answers after a short delay, for UI tests, demos and previews (no network, no key).
/// They are the sample options of the keyboard design, so screenshots can be compared with it.
struct PreviewTextRewriter: TextRewriter {
    static let sampleOptions = ["Hello, how are you?", "Hi, how's it going?", "Hey, how have you been?"]
    /// Rephrase gets its own samples, so switching tones visibly loads new options.
    static let rephraseOptions = ["How are you doing today?", "How's everything going?", "How have things been?"]

    var delay: Duration = .seconds(2)

    func rewrites(of text: String, tone: RewriteTone, language: RewriteLanguage) async throws -> RewriteResult {
        try await Task.sleep(for: delay)
        let options: [String]
        switch tone {
        case .improve:
            options = Self.sampleOptions
        case .rephrase:
            options = Self.rephraseOptions
        case .tone(let aiTone):
            options = Self.sampleOptions.map { "\($0) (\(aiTone.rawValue))" }
        }
        return RewriteResult(options: Array(options.prefix(AIConfiguration.Rewrite.optionCount)))
    }
}
