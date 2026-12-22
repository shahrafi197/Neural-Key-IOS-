import Foundation
import Observation

/// The clipboard history behind the Clipboard panel: copied texts, newest first, that disappear
/// 30 minutes after they were copied unless pinned.
///
/// All the rules live here (expiry, duplicates, pinning, the size limit); the panel only shows
/// `visibleItems` and calls the actions. Storage and the system pasteboard come in through
/// protocols, so each can be replaced or faked.
@MainActor
@Observable
final class ClipboardHistory {
    /// How long an unpinned text stays.
    static let lifetime: TimeInterval = 30 * 60
    /// The most unpinned texts kept; older ones drop off.
    static let maxUnpinned = 40
    /// Longer copies are cut to this many characters.
    static let maxLength = 5_000

    private(set) var items: [ClipboardItem]

    private let storage: any ClipboardStorage
    private let source: (any ClipboardSource)?
    private let now: () -> Date

    init(storage: any ClipboardStorage, source: (any ClipboardSource)?, now: @escaping () -> Date = Date.init) {
        self.storage = storage
        self.source = source
        self.now = now
        items = storage.load()
        removeExpired()
    }

    /// Pinned first, then newest first.
    var visibleItems: [ClipboardItem] {
        items.filter(\.isPinned) + items.filter { !$0.isPinned }
    }

    var hasUnpinnedItems: Bool {
        items.contains { !$0.isPinned }
    }

    /// Picks up anything newly copied and drops expired texts. Called when the keyboard appears
    /// and when the panel opens.
    func refresh() {
        if let text = source?.newlyCopiedText() {
            add(text)
        }
        removeExpired()
    }

    /// Adds a copied text at the top. Copying a text that is already there moves it up (and
    /// keeps its pin) instead of adding it twice.
    func add(_ text: String) {
        let text = String(text.prefix(Self.maxLength))
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var item = ClipboardItem(text: text, copiedAt: now())
        if let index = items.firstIndex(where: { $0.text == text }) {
            item = items.remove(at: index)
            item.copiedAt = now()
        }
        items.insert(item, at: 0)
        trimToLimit()
        save()
    }

    /// Text the keyboard copied itself (the copy buttons of Improve and Translate).
    func addOwnCopy(_ text: String) {
        source?.noteOwnCopy()
        add(text)
    }

    func togglePin(_ id: ClipboardItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isPinned.toggle()
        // Unpinning starts the 30 minutes again, so the text doesn't vanish at once.
        if !items[index].isPinned {
            items[index].copiedAt = now()
        }
        save()
    }

    /// Pins exactly the texts in `ids` and unpins the others (the panel's pin selection).
    func setPinned(_ ids: Set<ClipboardItem.ID>) {
        for index in items.indices {
            let pinned = ids.contains(items[index].id)
            guard pinned != items[index].isPinned else { continue }
            items[index].isPinned = pinned
            if !pinned {
                items[index].copiedAt = now()
            }
        }
        save()
    }

    func delete(_ id: ClipboardItem.ID) {
        items.removeAll { $0.id == id }
        save()
    }

    /// Clears everything except pinned texts.
    func clearUnpinned() {
        items.removeAll { !$0.isPinned }
        save()
    }

    private func removeExpired() {
        let cutoff = now().addingTimeInterval(-Self.lifetime)
        let kept = items.filter { $0.isPinned || $0.copiedAt > cutoff }
        guard kept.count != items.count else { return }
        items = kept
        save()
    }

    private func trimToLimit() {
        var unpinned = 0
        items.removeAll { item in
            guard !item.isPinned else { return false }
            unpinned += 1
            return unpinned > Self.maxUnpinned
        }
    }

    private func save() {
        storage.save(items)
    }
}
