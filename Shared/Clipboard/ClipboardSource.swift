import UIKit

/// Tells the clipboard history about text the user copied elsewhere.
@MainActor
protocol ClipboardSource: AnyObject {
    /// Text copied since the last call, or nil when nothing new was copied.
    func newlyCopiedText() -> String?
    /// The keyboard itself just copied: don't report it again as new.
    func noteOwnCopy()
}

/// The system pasteboard. It checks the change count first (which needs no access), and reads
/// the text only when something new was copied, so it reads as rarely as possible.
@MainActor
final class SystemPasteboardSource: ClipboardSource {
    private var lastChangeCount: Int?

    func newlyCopiedText() -> String? {
        let pasteboard = UIPasteboard.general
        let changeCount = pasteboard.changeCount
        defer { lastChangeCount = changeCount }
        guard changeCount != lastChangeCount, pasteboard.hasStrings else { return nil }
        return pasteboard.string
    }

    func noteOwnCopy() {
        lastChangeCount = UIPasteboard.general.changeCount
    }
}
