import UIKit

/// Keeps `KeyboardStopLog`'s note while the keyboard is on screen, and at the start of the process
/// finds out whether the last one was closed.
@MainActor
final class KeyboardStopMonitor {
    static let shared = KeyboardStopMonitor()

    /// How often the note is brought up to date.
    private static let interval: TimeInterval = 2
    /// Memory changes smaller than this aren't worth writing.
    private static let memoryStepMB = 2

    private var note: KeyboardStopLog.Note
    private weak var controller: KeyboardController?
    private var timer: Timer?

    private init() {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?"))"
        note = KeyboardStopLog.Note(
            startedAt: Date(), seenAt: Date(), isOnScreen: false, language: "", activity: "typing",
            memoryMB: 0, peakMemoryMB: 0, memoryLeftMB: nil, memoryWarnings: 0, heat: "normal", version: version
        )
        KeyboardStopLog.findLastStop(signal: CrashMark.takeLast(), version: version)
        CrashMark.install()
        // The app being typed in goes to the background, or the iPhone is locked: a keyboard
        // closed after that is no loss to anyone.
        let center = NotificationCenter.default
        center.addObserver(forName: .NSExtensionHostWillResignActive, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardStopMonitor.shared.pause() }
        }
        center.addObserver(forName: .NSExtensionHostDidBecomeActive, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardStopMonitor.shared.resume() }
        }
        center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { KeyboardStopMonitor.shared.memoryWarning() }
        }
    }

    func keyboardAppeared(_ controller: KeyboardController, hasNetwork: Bool) {
        self.controller = controller
        resume()
        guard hasNetwork, !KeyboardStopLog.waiting.isEmpty else { return }
        Task {
            // The keyboard comes first.
            try? await Task.sleep(for: .seconds(3))
            await KeyboardStopLog.send(device: (Self.model, UIDevice.current.systemVersion))
        }
    }

    /// Ignored for a keyboard that another one has already replaced.
    func keyboardDisappeared(_ controller: KeyboardController?) {
        guard controller == nil || controller === self.controller else { return }
        pause()
        self.controller = nil
    }

    private func pause() {
        timer?.invalidate()
        timer = nil
        guard note.isOnScreen else { return }
        note.isOnScreen = false
        KeyboardStopLog.save(note)
    }

    private func resume() {
        guard controller != nil else { return }
        note.isOnScreen = true
        update(always: true)
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { _ in
            MainActor.assumeIsolated {
                #if DEBUG
                KeyboardStopMonitor.shared.closeForTest()
                #endif
                KeyboardStopMonitor.shared.update(always: false)
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func memoryWarning() {
        note.memoryWarnings += 1
        NSLog("Keyboard log: memory warning at %d MB", ProcessMemory.used)
        update(always: true)
    }

    private func update(always: Bool) {
        var new = note
        new.language = controller?.configuration.language.rawValue ?? note.language
        new.activity = controller?.activity ?? note.activity
        new.memoryMB = ProcessMemory.used
        new.peakMemoryMB = ProcessMemory.peak
        let left = ProcessMemory.left
        new.memoryLeftMB = left > 0 ? left : nil
        new.heat = switch ProcessInfo.processInfo.thermalState {
        case .nominal: "normal"
        case .fair: "warm"
        case .serious: "hot"
        case .critical: "too hot"
        @unknown default: "unknown"
        }
        let hasNews = new.language != note.language || new.activity != note.activity || new.heat != note.heat
            || abs(new.memoryMB - note.memoryMB) >= Self.memoryStepMB
            || new.peakMemoryMB - note.peakMemoryMB >= Self.memoryStepMB
            || Date().timeIntervalSince(note.seenAt) >= 20
        guard always || hasNews else { return }
        new.seenAt = Date()
        note = new
        KeyboardStopLog.save(new)
    }

    #if DEBUG
    /// For UI tests: with "zzclose" typed the keyboard closes the way iOS closes it, with "zzcrash" it
    /// crashes. Once each, as the text is still there when it starts again.
    private func closeForTest() {
        guard let text = controller?.textInput?.textBeforeCursor else { return }
        let last = KeyboardStopLog.lastStop
        if text.hasSuffix("zzclose"), last == nil {
            NSLog("Keyboard log: closing for a test")
            kill(getpid(), SIGKILL)
        } else if text.hasSuffix("zzcrash"), last != "crash" {
            fatalError("Crash for a test")
        }
    }
    #endif

    /// "iPhone17,1".
    private static let model: String = {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}

/// Tells a crash from a keyboard closed by iOS: a crash writes its signal to a small file, which
/// the next process finds. iOS's own way of closing a process can't be noticed by it.
private enum CrashMark {
    private static let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("keyboard-crash")
    private static let signals = [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE]
    /// Ready before a crash: while one is handled no memory may be asked for.
    nonisolated(unsafe) private static var path: UnsafeMutablePointer<CChar>?

    static func install() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        path = strdup(url.path)
        for number in signals {
            signal(number) { number in
                if let path = CrashMark.path {
                    let file = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
                    if file >= 0 {
                        var byte = UInt8(truncatingIfNeeded: number)
                        write(file, &byte, 1)
                        close(file)
                    }
                }
                // Then the crash goes on as it would have, with iOS's own report.
                signal(number, SIG_DFL)
                raise(number)
            }
        }
    }

    static func takeLast() -> Int? {
        guard let byte = try? Data(contentsOf: url).first else { return nil }
        try? FileManager.default.removeItem(at: url)
        return Int(byte)
    }
}
