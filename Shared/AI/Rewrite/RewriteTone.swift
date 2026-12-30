import SwiftUI

/// One chip in the Improve panel: how the text should be rewritten.
///
/// Improve and Rephrase are always offered first; after them come the AI tones the user picked
/// in the app (Settings › AI Tone Adjustment).
enum RewriteTone: Hashable, Identifiable, Sendable {
    case improve
    case rephrase
    case tone(AITone)

    var id: String {
        switch self {
        case .improve: "improve"
        case .rephrase: "rephrase"
        case .tone(let tone): tone.rawValue
        }
    }

    /// The chip's name in the language the keyboard types in. The AI never gets this name: it
    /// gets `instruction`, and the training data `trainingName`, both always in English.
    func title(in language: KeyboardLanguage) -> String {
        KeyboardStrings.string(trainingName, in: language)
    }

    /// The chips to show, in order: Improve and Rephrase, then the user's tones, highest frequency
    /// first (`KeyboardSharedState.toneUsage`: the defaults start at 3, every use adds 1; ties keep
    /// the order of `AITone`). The Add Tone chip follows them in the panel.
    static func available(selectedTones: Set<AITone>, usage: [String: Int] = [:]) -> [RewriteTone] {
        // Translate has its own feature on the keyboard, so it isn't a rewrite style here.
        let tones = AITone.allCases
            .filter { selectedTones.contains($0) && $0 != .translate }
            .enumerated()
            .sorted { lhs, rhs in
                let left = usage[lhs.element.rawValue, default: 0]
                let right = usage[rhs.element.rawValue, default: 0]
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .map { RewriteTone.tone($0.element) }
        return [.improve, .rephrase] + tones
    }

    /// The tone's English name in the training data ("Improve", "Fix Grammar"), whatever the
    /// app's language. Also the key of its translations (`KeyboardStrings`).
    var trainingName: String {
        switch self {
        case .improve: "Improve"
        case .rephrase: "Rephrase"
        case .tone(let tone):
            // "fixGrammar" -> "Fix Grammar"
            tone.rawValue.reduce(into: "") { name, character in
                if character.isUppercase { name += " " }
                name += name.isEmpty ? character.uppercased() : String(character)
            }
        }
    }

    /// What the AI is asked to do for this tone.
    var instruction: String {
        switch self {
        case .improve:
            return "Fix grammar, spelling and punctuation, and make it clearer and more natural, keeping the meaning."
        case .rephrase:
            return "Rephrase the text with different wording and sentence structure, keeping the same meaning and a similar length."
        case .tone(let tone):
            return Self.instructions[tone] ?? "Rewrite the text in a \(tone.rawValue) tone."
        }
    }

    private static let instructions: [AITone: String] = [
        .celebrate: "Turn the text into a warm, joyful celebration message for the occasion it is about (a birthday, New Year, wedding, Eid, graduation, new job or any other good news), with heartfelt wishes and one or two fitting emojis. It may be a little longer than the original. If the text names no occasion, keep the wishes general and don't guess one.",
        .humanize: "Make it sound like a real person typed it: relaxed, simple wording and contractions, with normal capitalization; nothing stiff or overly polished.",
        .translate: "Rewrite the text faithfully, changing only what is needed for the target language.",
        .fixGrammar: "Fix only grammar, spelling and punctuation mistakes. Keep the wording otherwise unchanged.",
        .shorten: "Make the text shorter and more concise while keeping its key meaning.",
        .expand: "Expand the text with a little more detail and context, without inventing facts.",
        .simplify: "Simplify the text: short sentences and everyday words that anyone can understand.",
        .bullets: "Turn the text into a short bulleted list (use \"• \" bullets on separate lines).",
        .emojify: "Keep the text and add fitting emojis to make it expressive.",
        .professional: "Make the text professional and clear for work, without corporate buzzwords.",
        .email: "Rewrite the text as a short email body, direct and to the point.",
        .formal: "Make the text formal and respectful.",
        .diplomatic: "Make the text diplomatic and tactful, softening anything that could offend.",
        .persuasive: "Make the text persuasive and convincing.",
        .assertive: "Make the text assertive and direct, confident without being rude.",
        .urgent: "Make the text convey urgency clearly and politely.",
        .casual: "Make the text casual and relaxed, like chatting with a friend.",
        .funny: "Make the text funny and light-hearted while keeping the message.",
        .friendly: "Make the text warm and friendly.",
        .witty: "Make the text witty and clever.",
        .sarcastic: "Make the text playfully sarcastic, never mean.",
        .genZ: "Rewrite the text in Gen Z style, with current casual slang.",
        .empathetic: "Make the text empathetic and caring, showing understanding.",
        .polite: "Make the text polite and courteous.",
        .poetic: "Make the text poetic and lyrical.",
        .excited: "Make the text excited and enthusiastic.",
        .confident: "Make the text confident and self-assured.",
        .romantic: "Make the text romantic and affectionate.",
        .dramatic: "Make the text dramatic and expressive.",
        .flirty: "Make the text playful and flirty, keeping it tasteful.",
        .apologetic: "Make the text apologetic and sincere.",
        .storyteller: "Retell the text as a short, engaging little story.",
        .oldEnglish: "Rewrite the text in an old-fashioned, Shakespearean English style.",
        .robot: "Rewrite the text as a robot would say it: precise, mechanical and playful."
    ]
}
