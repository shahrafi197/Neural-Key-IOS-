import Foundation

/// One copied text in the clipboard history.
struct ClipboardItem: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var text: String
    /// When it was last copied; unpinned items are removed `ClipboardHistory.lifetime` later.
    var copiedAt: Date
    /// Pinned items stay until the user deletes them.
    var isPinned: Bool

    init(id: UUID = UUID(), text: String, copiedAt: Date, isPinned: Bool = false) {
        self.id = id
        self.text = text
        self.copiedAt = copiedAt
        self.isPinned = isPinned
    }
}

#if DEBUG
extension ClipboardItem {
    /// Texts of different lengths (one longer than a card shows), newest first, for screenshots.
    static func samples(now: Date = Date()) -> [ClipboardItem] {
        [
            "Meeting moved to 4 PM tomorrow, same room.",
            "Hey! Just landed and heading to the hotel now. The flight was delayed by almost two hours because of the weather, so dinner might need to move a bit later tonight. I'll call you once I've checked in and dropped my bags.",
            "482913",
            "https://neuralkey.app/invite/A7F2",
            "Please send the final invoice by Friday so we can close the month on time.",
            "Thanks a lot!"
        ]
        .enumerated()
        .map { ClipboardItem(text: $1, copiedAt: now.addingTimeInterval(Double(-60 * ($0 + 1)))) }
    }
}
#endif

/// Where the history is kept. The keyboard only talks to this protocol, so the storage can be
/// swapped (or faked in tests) without touching the panel.
protocol ClipboardStorage: Sendable {
    func load() -> [ClipboardItem]
    func save(_ items: [ClipboardItem])
}

/// The history as JSON in the App Group's UserDefaults, so the app and the keyboard extension
/// share it. A few dozen short texts: no database needed.
struct SharedDefaultsClipboardStorage: ClipboardStorage {
    private static let key = "NKClipboardItems"

    private var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    func load() -> [ClipboardItem] {
        guard let data = defaults?.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([ClipboardItem].self, from: data)) ?? []
    }

    func save(_ items: [ClipboardItem]) {
        defaults?.set(try? JSONEncoder().encode(items), forKey: Self.key)
    }
}
