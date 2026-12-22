import Foundation

/// Every tunable value of the AI features (Improve, Translate).
enum AIConfiguration {
    enum Gemini {
        /// The model, from Remote Config (`ai_model_name`).
        static var model: String {
            RemoteSettings.current.aiModelName
        }

        /// The main model, then the fallbacks (`ai_fallback_models`), without repeats.
        static var models: [String] {
            let settings = RemoteSettings.current
            var seen = Set<String>()
            return ([settings.aiModelName] + settings.aiFallbackModels).filter { seen.insert($0).inserted }
        }

        static func endpoint(model: String) -> URL {
            URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!
        }

        static let requestTimeout: TimeInterval = 30
        /// Higher gives more varied options; 0.9 keeps the three options clearly different.
        static let temperature = 0.9

        /// The API key: from Remote Config (`ai_api_key`, saved by the app at launch), or else
        /// from the `GEMINI_API_KEY` build setting (the `NKGeminiAPIKey` Info.plist entry, see
        /// Config/Base.xcconfig), which local builds and the live CI tests use. No key is ever
        /// committed, because Google disables keys that show up in public repositories.
        /// Where the key comes from and what it looks like, for logs: its first 4 characters
        /// and its length, never the whole key.
        /// Debug builds add the last 4 characters, to tell two keys of the same kind apart.
        static var apiKeySummary: String {
            func summary(_ key: String) -> String {
                #if DEBUG
                return "\(key.prefix(4))…\(key.suffix(4)) (\(key.count) chars)"
                #else
                return "\(key.prefix(4))… (\(key.count) chars)"
                #endif
            }
            if let key = RemoteSettings.current.aiAPIKey {
                return "Remote Config key \(summary(key))"
            }
            if let key = buildSettingAPIKey {
                return "build setting key \(summary(key))"
            }
            return "no key"
        }

        static var apiKey: String? {
            RemoteSettings.current.aiAPIKey ?? buildSettingAPIKey
        }

        private static var buildSettingAPIKey: String? {
            let value = (Bundle.main.object(forInfoDictionaryKey: "NKGeminiAPIKey") as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let value, !value.isEmpty, !value.hasPrefix("$(") else { return nil }
            return value
        }
    }

    enum Rewrite {
        /// How many alternatives Improve shows.
        static let optionCount = 3
        /// Longer text is cut to this many characters before it is sent.
        static let maxInputLength = 2_000
    }
}
