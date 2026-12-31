import Foundation

/// A log in Firestore of each time the keyboard was closed while it was on screen, when the
/// iPhone's own keyboard takes its place: how much memory it used, how hot the iPhone was, the
/// language and what it was doing. Never anything typed, and nothing that says who the user is.
///
///     keyboard_logs_ios / <milliseconds id>          (keyboard_logs_ios_test for debug builds)
///
/// iOS closes a keyboard without telling it, so the keyboard keeps a note of how it is doing while
/// it is on screen (`KeyboardStopMonitor`). If the note still says "on screen" when it starts
/// again, it was closed in between. The logs wait in the keyboard's own storage until it has a
/// network connection, which iOS gives a keyboard only with Full Access.
enum KeyboardStopLog {
    #if DEBUG
    static let collection = "keyboard_logs_ios_test"
    #else
    static let collection = "keyboard_logs_ios"
    #endif

    /// How the keyboard is doing now.
    struct Note: Codable, Equatable, Sendable {
        var startedAt: Date
        var seenAt: Date
        var isOnScreen: Bool
        var language: String
        /// "typing", "loading words", or the open panel ("emoji").
        var activity: String
        var memoryMB: Int
        var peakMemoryMB: Int
        /// The least that was left before iOS's limit (nil: iOS didn't say).
        var memoryLeftMB: Int?
        var memoryWarnings: Int
        /// The iPhone's heat: "normal", "warm", "hot" or "too hot".
        var heat: String
        var version: String
    }

    struct Stop: Codable, Equatable, Sendable {
        let id: String
        /// When the keyboard started again.
        let foundAt: Date
        /// "memory" (it was near iOS's limit), "crash", or "closed by iOS" for the rest.
        let reason: String
        /// The signal of a crash (5: a Swift error).
        let signal: Int?
        let note: Note
    }

    /// Less than this left, and the likely reason is memory.
    private static let lowMemoryMB = 12
    /// A day's logs at most: a keyboard that closes every minute says nothing new.
    private static let maxPerDay = 20
    private static let maxWaiting = 50
    private static let noteKey = "NKKeyboardNote"
    private static let waitingKey = "NKKeyboardStops"
    private static let lastStopKey = "NKKeyboardLastStop"
    private static let dayKey = "NKKeyboardStopDay"

    /// The keyboard's own storage: it can write there without Full Access too.
    private static var defaults: UserDefaults { .standard }

    static func save(_ note: Note) {
        defaults.set(try? JSONEncoder().encode(note), forKey: noteKey)
    }

    /// The reason of the last stop found (UI tests).
    static var lastStop: String? { defaults.string(forKey: lastStopKey) }

    /// At the start of the process: if the last one was closed on screen, adds that to the logs.
    /// - Parameter signal: the crash the last one left behind, if it crashed.
    static func findLastStop(signal: Int?, version: String, now: Date = Date()) {
        guard let data = defaults.data(forKey: noteKey), let note = try? JSONDecoder().decode(Note.self, from: data) else { return }
        defaults.removeObject(forKey: noteKey)
        guard let reason = reason(for: note, signal: signal, version: version) else { return }
        defaults.set(reason, forKey: lastStopKey)
        NSLog("Keyboard log: it was closed on screen (%@), %@, %@, %d MB", reason, note.language, note.activity, note.memoryMB)
        guard countToday(now) <= maxPerDay else { return }
        let id = String(Int(now.timeIntervalSince1970 * 1000))
        waiting = (waiting + [Stop(id: id, foundAt: now, reason: reason, signal: signal, note: note)]).suffix(maxWaiting)
    }

    /// Why the keyboard with this note stopped; nil when nothing went wrong.
    static func reason(for note: Note, signal: Int?, version: String) -> String? {
        if signal != nil { return "crash" }
        // Installing an update closes the keyboard too.
        guard note.isOnScreen, note.version == version else { return nil }
        let isLow = note.memoryLeftMB.map { $0 < lowMemoryMB } ?? false
        return isLow || note.memoryWarnings > 0 ? "memory" : "closed by iOS"
    }

    private static func countToday(_ now: Date) -> Int {
        let today = Int(now.timeIntervalSince1970 / 86_400)
        let saved = defaults.array(forKey: dayKey) as? [Int] ?? []
        let count = saved.count == 2 && saved[0] == today ? saved[1] + 1 : 1
        defaults.set([today, count], forKey: dayKey)
        return count
    }

    private(set) static var waiting: [Stop] {
        get { defaults.data(forKey: waitingKey).flatMap { try? JSONDecoder().decode([Stop].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: waitingKey) }
    }

    /// Sends the logs that wait. Call it only with Full Access.
    /// - Parameter device: the iPhone's model and iOS version ("iPhone17,1", "26.2").
    @MainActor
    static func send(device: (model: String, system: String)) async {
        guard !isSending, !waiting.isEmpty, let project = FirebaseProject.current else { return }
        isSending = true
        defer { isSending = false }
        while let stop = waiting.first {
            let result = await FirestoreDocuments.create(
                id: stop.id, in: collection, fields: fields(of: stop, device: device), project: project, label: "Keyboard log"
            )
            if result == .retryLater { return }
            waiting.removeAll { $0.id == stop.id }
        }
    }

    @MainActor private static var isSending = false

    static func fields(of stop: Stop, device: (model: String, system: String)) -> [String: Any] {
        typealias Value = FirestoreDocuments.Value
        let note = stop.note
        var fields: [String: Any] = [
            "reason": Value.string(stop.reason),
            "closedAt": Value.timestamp(note.seenAt),
            "foundAt": Value.timestamp(stop.foundAt),
            "secondsOpen": Value.integer(Int(note.seenAt.timeIntervalSince(note.startedAt))),
            "language": Value.string(note.language),
            "activity": Value.string(note.activity),
            "memoryMB": Value.integer(note.memoryMB),
            "peakMemoryMB": Value.integer(note.peakMemoryMB),
            "memoryWarnings": Value.integer(note.memoryWarnings),
            "heat": Value.string(note.heat),
            "appVersion": Value.string(note.version),
            "iPhone": Value.string(device.model),
            "iOS": Value.string(device.system)
        ]
        if let left = note.memoryLeftMB { fields["memoryLeftMB"] = Value.integer(left) }
        if let signal = stop.signal { fields["crashSignal"] = Value.integer(signal) }
        return fields
    }
}
