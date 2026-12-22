import Foundation

/// One Improve request for the training data set: what the user typed, how the AI was asked,
/// what it answered, and which option the user picked (nil when they left without picking).
///
/// The field names match the Android app's records, so both platforms' data reads the same.
struct ImproveTrainingRecord: Codable, Equatable, Sendable {
    /// The document id: the time in milliseconds since 1970, like the Android app's records.
    let id: String
    let timestamp: Date
    let tone: String
    let language: String
    let modelName: String
    let originalPrompt: String
    let prompt: String
    let rawResponse: String
    let structuredResponse: [String]
    var selectedResponse: String?
    let promptTokenCount: Int?
    let candidatesTokenCount: Int?
    let totalTokenCount: Int?
    let platform: String
    /// True for records from debug builds (development and CI tests), so they can be filtered out.
    let isDebugBuild: Bool

    init(
        timestamp: Date = Date(),
        tone: String,
        language: String,
        originalPrompt: String,
        options: [String],
        request: RewriteResult.Request,
        selectedResponse: String? = nil
    ) {
        id = Self.documentID(for: timestamp)
        self.timestamp = timestamp
        self.tone = tone
        self.language = language
        modelName = request.model
        self.originalPrompt = originalPrompt
        prompt = request.prompt
        rawResponse = request.rawResponse
        structuredResponse = options
        self.selectedResponse = selectedResponse
        promptTokenCount = request.usage?.promptTokenCount
        candidatesTokenCount = request.usage?.candidatesTokenCount
        totalTokenCount = request.usage?.totalTokenCount
        platform = "ios"
        #if DEBUG
        isDebugBuild = true
        #else
        isDebugBuild = false
        #endif
    }

    /// "1788516213682": milliseconds since 1970, like Android's document ids.
    private static func documentID(for date: Date) -> String {
        String(Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }
}

extension ImproveTrainingRecord {
    /// The record as Firestore REST `fields`.
    var firestoreFields: [String: Any] {
        var usage: [String: Any] = [:]
        if let promptTokenCount { usage["promptTokenCount"] = Firestore.integer(promptTokenCount) }
        if let candidatesTokenCount { usage["candidatesTokenCount"] = Firestore.integer(candidatesTokenCount) }
        if let totalTokenCount { usage["totalTokenCount"] = Firestore.integer(totalTokenCount) }

        var fields: [String: Any] = [
            "timestamp": Firestore.timestamp(timestamp),
            "tone": Firestore.string(tone),
            "language": Firestore.string(language),
            "modelName": Firestore.string(modelName),
            "originalPrompt": Firestore.string(originalPrompt),
            "prompt": Firestore.string(prompt),
            "rawResponse": Firestore.string(rawResponse),
            "structuredResponse": Firestore.array(structuredResponse.map(Firestore.string)),
            "usage": Firestore.map(usage),
            "platform": Firestore.string(platform),
            "isDebugBuild": Firestore.boolean(isDebugBuild)
        ]
        if let selectedResponse {
            fields["selectedResponse"] = Firestore.string(selectedResponse)
        }
        return fields
    }

    /// Firestore REST value wrappers.
    private enum Firestore {
        static func string(_ value: String) -> [String: Any] { ["stringValue": value] }
        static func integer(_ value: Int) -> [String: Any] { ["integerValue": String(value)] }
        static func boolean(_ value: Bool) -> [String: Any] { ["booleanValue": value] }
        static func array(_ values: [[String: Any]]) -> [String: Any] { ["arrayValue": ["values": values]] }
        static func map(_ fields: [String: Any]) -> [String: Any] { ["mapValue": ["fields": fields]] }

        static func timestamp(_ date: Date) -> [String: Any] {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return ["timestampValue": formatter.string(from: date)]
        }
    }
}
