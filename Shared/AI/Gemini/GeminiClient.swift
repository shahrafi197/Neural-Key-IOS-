import Foundation

/// Calls Google's Gemini `generateContent` API and returns the model's text.
///
/// Only the parts NeuralKey uses are modelled: a system instruction, one user message (text or
/// audio) and a JSON response schema, so the model answers with JSON that matches the schema.
struct GeminiClient: Sendable {
    enum GeminiError: LocalizedError {
        case missingAPIKey
        case badStatus(Int, message: String?)
        case emptyResponse
        case blocked(reason: String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "The AI is not configured (no Gemini API key)."
            case .badStatus(let status, let message):
                return message ?? "The AI service returned an error (\(status))."
            case .emptyResponse:
                return "The AI returned no answer."
            case .blocked(let reason):
                return "The AI could not answer this text (\(reason))."
            }
        }
    }

    /// Fixed values for tests; nil reads the current Remote Config values on every request, so a
    /// key or model changed in Firebase is used without restarting the keyboard.
    var apiKey: String? = nil
    var model: String? = nil
    var session: URLSession = .shared

    /// The model's answer, with which model gave it and how many tokens it used.
    struct Reply: Sendable {
        let text: String
        let model: String
        let usage: TokenUsage?
    }

    /// Gemini's `usageMetadata`.
    struct TokenUsage: Decodable, Sendable {
        let promptTokenCount: Int?
        let candidatesTokenCount: Int?
        /// Tokens the model spent thinking (billed like output); nil when it didn't think.
        var thoughtsTokenCount: Int? = nil
        let totalTokenCount: Int?
    }

    /// One piece of the user message: text, or a file (inline data with its MIME type).
    enum Part: Sendable {
        case text(String)
        case inlineData(mimeType: String, data: Data)

        fileprivate var json: [String: Any] {
            switch self {
            case .text(let text):
                return ["text": text]
            case .inlineData(let mimeType, let data):
                return ["inlineData": ["mimeType": mimeType, "data": data.base64EncodedString()]]
            }
        }
    }

    /// Sends `userText` with `systemInstruction` and returns the model's reply, which follows
    /// `responseSchema` (an OpenAPI-style schema, see the Gemini docs on structured output).
    func generate(systemInstruction: String, userText: String, responseSchema: [String: Any]) async throws -> String {
        try await generate(systemInstruction: systemInstruction, parts: [.text(userText)], responseSchema: responseSchema)
    }

    /// Like `generate`, with the model that answered and the tokens used.
    func reply(systemInstruction: String, userText: String, responseSchema: [String: Any]) async throws -> Reply {
        try await reply(systemInstruction: systemInstruction, parts: [.text(userText)], responseSchema: responseSchema)
    }

    func generate(systemInstruction: String, parts: [Part], responseSchema: [String: Any]) async throws -> String {
        try await reply(systemInstruction: systemInstruction, parts: parts, responseSchema: responseSchema).text
    }

    /// Tries the main model, then each fallback model (Remote Config `ai_fallback_models`) when
    /// a model is busy, overloaded, unavailable or times out. Other errors (a bad key, blocked
    /// text) end the attempt at once, since another model would fail the same way.
    func reply(systemInstruction: String, parts: [Part], responseSchema: [String: Any]) async throws -> Reply {
        guard let apiKey = apiKey ?? AIConfiguration.Gemini.apiKey else { throw GeminiError.missingAPIKey }
        let models = model.map { [$0] } ?? AIConfiguration.Gemini.models

        var lastError: Error = GeminiError.emptyResponse
        for model in models {
            do {
                return try await send(Self.body(systemInstruction: systemInstruction, parts: parts, responseSchema: responseSchema, model: model), to: model, apiKey: apiKey)
            } catch let error where Self.shouldTryNextModel(after: error) {
                lastError = error
                continue
            }
        }
        throw lastError
    }

    /// The request for one model. Rewrites and translations need no reasoning, so thinking
    /// (billed like output) is kept at its lowest for each model family.
    private static func body(systemInstruction: String, parts: [Part], responseSchema: [String: Any], model: String) throws -> Data {
        var config: [String: Any] = [
            "temperature": AIConfiguration.Gemini.temperature,
            "responseMimeType": "application/json",
            "responseSchema": responseSchema
        ]
        if let thinking = thinkingConfig(for: model) {
            config["thinkingConfig"] = thinking
        }
        return try JSONSerialization.data(withJSONObject: [
            "systemInstruction": ["parts": [["text": systemInstruction]]],
            "contents": [["role": "user", "parts": parts.map(\.json)]],
            "generationConfig": config
        ])
    }

    /// Gemini 2.5 Flash and Flash-Lite: no thinking. Gemini 3 Flash and Flash-Lite: the minimal
    /// level. Other models keep their own default (some can't turn thinking down).
    static func thinkingConfig(for model: String) -> [String: Any]? {
        guard model.contains("flash") else { return nil }
        if model.hasPrefix("gemini-2.5") { return ["thinkingBudget": 0] }
        if model.hasPrefix("gemini-3") { return ["thinkingLevel": "minimal"] }
        return nil
    }

    private func send(_ body: Data, to model: String, apiKey: String) async throws -> Reply {
        var request = URLRequest(url: AIConfiguration.Gemini.endpoint(model: model), timeoutInterval: AIConfiguration.Gemini.requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The key goes in a header, never in the URL, so it doesn't end up in logs.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        // A key restricted to iOS apps only accepts calls that name the app's bundle id.
        if let bundleID = FirebaseProject.current?.bundleID ?? Bundle.main.bundleIdentifier {
            request.setValue(bundleID, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            NSLog("Gemini: %@ answered HTTP %d using the %@", model, status, AIConfiguration.Gemini.apiKeySummary)
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error.message
            throw GeminiError.badStatus(status, message: message)
        }

        let decoded = try JSONDecoder().decode(GenerateResponse.self, from: data)
        if let reason = decoded.promptFeedback?.blockReason {
            throw GeminiError.blocked(reason: reason)
        }
        let text = decoded.candidates?.first?.content?.parts?.compactMap(\.text).joined() ?? ""
        guard !text.isEmpty else { throw GeminiError.emptyResponse }
        return Reply(text: text, model: model, usage: decoded.usageMetadata)
    }

    /// Busy (429), overloaded or down (5xx), unknown model (404), empty answer, or a timeout.
    private static func shouldTryNextModel(after error: Error) -> Bool {
        switch error {
        case GeminiError.badStatus(let status, _):
            return status == 404 || status == 408 || status == 429 || status >= 500
        case GeminiError.emptyResponse:
            return true
        case let error as URLError:
            return error.code == .timedOut || error.code == .networkConnectionLost
        default:
            return false
        }
    }

    private struct GenerateResponse: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable {
                    let text: String?
                }

                let parts: [Part]?
            }

            let content: Content?
        }

        struct PromptFeedback: Decodable {
            let blockReason: String?
        }

        let candidates: [Candidate]?
        let promptFeedback: PromptFeedback?
        let usageMetadata: TokenUsage?
    }

    private struct ErrorResponse: Decodable {
        struct Body: Decodable {
            let message: String?
        }

        let error: Body
    }
}
