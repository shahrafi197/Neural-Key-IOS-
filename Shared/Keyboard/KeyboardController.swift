import Observation
import UIKit

@MainActor
@Observable
final class KeyboardController {
    private(set) var configuration: KeyboardConfiguration

    private(set) var layer: KeyboardLayer
    private(set) var shift: ShiftState = .off
    private(set) var suggestions: [KeyboardSuggestion] = []
    /// The panel shown in place of the keys, if any.
    private(set) var panel: KeyboardPanel? {
        didSet {
            // The emoji panel is taller than the keys: the keyboard extension resizes its view.
            if (oldValue == .emoji) != (panel == .emoji) {
                onHeightChange?()
            }
        }
    }
    /// True when the row above the keys shows the toolbar (Improve, Translate, …) rather than
    /// suggestions: while nothing is typed, or after the user closes the suggestions.
    private(set) var showsToolbar = true
    /// Improve's tone, language and rewritten options.
    let improve: ImproveSession
    /// Translate's text, language and translation.
    let translate: TranslateSession
    /// The languages the user turned on in the app, in order (the app language first, then
    /// English); the globe button moves between them.
    private(set) var languages: [KeyboardLanguage]
    /// The language just switched to, shown on the space bar for a moment.
    private(set) var announcedLanguage: KeyboardLanguage?
    /// The "tap the globe to switch" tip is showing under the toolbar.
    private(set) var showsLanguageTip = false
    /// Copied texts for the Clipboard panel.
    let clipboard: ClipboardHistory
    /// The Clipboard's "Clear all texts?" dialog is open (drawn over the whole keyboard).
    private(set) var isConfirmingClipboardClear = false
    /// Improve or Translate needed a rewrite and none are left: the "No rewrites left" dialog.
    private(set) var isOutOfRewrites = false
    /// The update / rewrites-left chip in the system keyboard's toolbar (never in the app,
    /// which shows these on Home).
    private(set) var banner: KeyboardBanner?
    /// Opens a web or App Store link (the chip's Update).
    @ObservationIgnored var onOpenURL: ((URL) -> Void)?
    /// A keyboard extension may only use the network with Full Access.
    @ObservationIgnored var hasNetworkAccess = true
    /// Light keeps the designed look; the extension switches to dark to match the host app.
    var isDarkAppearance = false

    #if DEBUG
    /// For UI tests: what the word suggestions have loaded, and which start of this process
    /// this is (counted in its own defaults).
    var predictionStatus: String {
        _ = suggestions
        return "\(prediction.debugStatus) start=\(Self.processStart) memory=\(ProcessMemory.used)/\(ProcessMemory.peak)MB stop=\(KeyboardStopLog.lastStop ?? "-")"
    }

    private static let processStart: Int = {
        let count = UserDefaults.standard.integer(forKey: "NKDebugProcessStarts") + 1
        UserDefaults.standard.set(count, forKey: "NKDebugProcessStarts")
        return count
    }()
    #endif
    /// What the keyboard is doing, for the log of the times iOS closed it (`KeyboardStopLog`).
    var activity: String {
        if configuration.language.predictsWords, prediction.isLoadingDictionaries { return "loading words" }
        if let panel { return String(describing: panel) }
        return "typing"
    }

    /// The phone is in landscape (system keyboard): shorter keys, like the native keyboard.
    var isLandscape = false
    /// The width the keys have (the system keyboard's view; in landscape iOS gives the keyboard
    /// the space between its globe and mic columns). Keys widen to fill it, gaps keep their size.
    var keyboardWidth: CGFloat = KeyboardLayout.designWidth.keyboardScaled

    var vertical: KeyboardMetrics.Vertical {
        KeyboardMetrics.vertical(for: configuration, landscape: isLandscape)
    }

    /// The number pad has no toolbar or suggestions above it: the keyboard is only as tall as
    /// its keys (with the same small margin as a keyboard without suggestions). The emoji panel
    /// is taller, for its big emoji under their titles.
    var height: CGFloat {
        let full = KeyboardMetrics.height(for: configuration, landscape: isLandscape)
        if panel == .emoji, !isLandscape {
            return full + EmojiLayout.extraHeight
        }
        guard layer == .numberPad, configuration.showsSuggestions else { return full }
        return full - vertical.suggestionBarHeight + KeyboardMetrics.compactTopInset
    }

    /// The keyboard's height changed (the number pad opened or closed): the keyboard extension
    /// resizes its view.
    @ObservationIgnored var onHeightChange: (() -> Void)?
    /// False when the host field asks for no autocapitalization (UITextAutocapitalizationType.none).
    @ObservationIgnored var hostAllowsAutoCapitalization = true {
        didSet {
            if !hostAllowsAutoCapitalization, shift == .on {
                shift = .off
            }
        }
    }

    @ObservationIgnored weak var textInput: (any KeyboardTextInput)?
    @ObservationIgnored var onInputClick: (() -> Void)?
    @ObservationIgnored var onNextKeyboard: (() -> Void)?
    /// Opens a place in the Neural Key app (Add Tone, Settings). The in-app keyboard opens the link
    /// with SwiftUI's openURL; the keyboard extension asks the host app to open it.
    @ObservationIgnored var onOpenApp: ((AppDeepLink) -> Void)?
    @ObservationIgnored var playsHaptics: Bool

    @ObservationIgnored private var lastShiftTap: Date?
    @ObservationIgnored private var lastSpaceInsert: Date?
    @ObservationIgnored private var backspaceTask: Task<Void, Never>?
    @ObservationIgnored private var dictionaryObserver: NSObjectProtocol?
    @ObservationIgnored private var balanceObserver: NSObjectProtocol?
    @ObservationIgnored private var suggestionsDismissed = false
    /// The character key held down now, and keys already typed because the next key went down
    /// before they were released (see `keyDown`).
    @ObservationIgnored private var heldKey: KeyboardKey?
    /// The finger is sliding on the space bar: it moves the cursor instead of typing a space.
    private(set) var isMovingCursor = false
    @ObservationIgnored private var spaceDownAt: Date?
    /// Where along the space bar cursor moving began, and how many characters it has moved.
    @ObservationIgnored private var cursorAnchorX: CGFloat = 0
    @ObservationIgnored private var cursorSteps = 0
    /// The key whose bubble shows: only the latest key pressed, as on the iPhone.
    private(set) var bubbleKeyID: String?
    @ObservationIgnored private var typedOnRollover: Set<String> = []
    @ObservationIgnored private var suggestionsPending = false
    /// What Improve or Translate was opened on, so the result replaces exactly that text.
    @ObservationIgnored private var panelSource: (before: String, after: String)?
    private let prediction: PredictionService
    private let haptics = UIImpactFeedbackGenerator(style: .light)
    private let selectionHaptics = UISelectionFeedbackGenerator()

    init(
        configuration: KeyboardConfiguration,
        services: KeyboardServices? = nil,
        prediction: PredictionService = .shared
    ) {
        self.configuration = configuration
        self.prediction = prediction
        playsHaptics = configuration.playsHaptics
        layer = configuration.type == .phonePad ? .phoneDigits : .letters
        let services = services ?? KeyboardServices.make(for: configuration)
        improve = ImproveSession(rewriter: services.rewriter, trainingLogger: services.trainingLogger)
        translate = TranslateSession(translator: services.translator)
        languages = KeyboardLanguages.enabled
        clipboard = ClipboardHistory(storage: services.clipboardStorage, source: services.makeClipboardSource())
        improve.onOutOfRewrites = { [weak self] in self?.showOutOfRewrites() }
        translate.onOutOfRewrites = { [weak self] in self?.showOutOfRewrites() }
        refreshBanner()
        balanceObserver = NotificationCenter.default.addObserver(
            forName: RewriteBalance.didChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshBanner() }
        }
        guard configuration.showsSuggestions, configuration.language.predictsWords else { return }
        prediction.prepare(for: configuration.language)
        dictionaryObserver = NotificationCenter.default.addObserver(
            forName: .predictionDictionariesDidLoad,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateSuggestions()
            }
        }
    }

    deinit {
        if let dictionaryObserver {
            NotificationCenter.default.removeObserver(dictionaryObserver)
        }
    }

    /// The kind of field the system keyboard types into: number and decimal fields get the
    /// iPhone's number pad (nil: letters).
    func setFieldPad(_ pad: KeyboardConfiguration.NumberPad?) {
        let type: KeyboardConfiguration.KeyboardType = pad == nil ? .text : .phonePad
        let numberPad = pad ?? .phone
        guard configuration.type != type || configuration.numberPad != numberPad else { return }
        configuration.type = type
        configuration.numberPad = numberPad
        let oldHeight = height
        layer = type == .phonePad ? .phoneDigits : .letters
        if height != oldHeight {
            onHeightChange?()
        }
    }

    /// The kind of field the system keyboard types into: its bottom row, a blue return key, and
    /// the 123 keys first for numbers-and-punctuation fields (as the iPhone does).
    func setField(_ field: KeyboardConfiguration.Field, primaryReturn: Bool, startsOnNumbers: Bool) {
        let changed = configuration.field != field || fieldStartsOnNumbers != startsOnNumbers
        configuration.field = field
        configuration.primaryReturn = primaryReturn
        if changed, configuration.type == .text {
            fieldStartsOnNumbers = startsOnNumbers
            let oldHeight = height
            layer = startsOnNumbers ? .numbers : .letters
            if height != oldHeight {
                onHeightChange?()
            }
        }
    }

    @ObservationIgnored private var fieldStartsOnNumbers = false
    var startsOnNumbers: Bool { fieldStartsOnNumbers }

    /// The return key the text field asks for (system keyboard): web addresses, searches and
    /// e-mail get the native "." key and a blue Go key; nil keeps the configuration's.
    var fieldReturnKey: KeyboardConfiguration.ReturnKey?

    var rows: [KeyboardRow] {
        var configuration = configuration
        if let fieldReturnKey {
            configuration.returnKey = fieldReturnKey
        }
        if emojiSearch != nil {
            // Searching types on the keyboard's own letters (its language's emoji words and
            // English both find emoji); return goes back to the emoji.
            configuration.returnKey = .return
        }
        return KeyboardLayout.rows(for: layer, configuration: configuration)
    }

    var isUppercase: Bool {
        shift != .off
    }

    /// Shift follows the text at once (the next key needs it); the word suggestions follow on
    /// the next turn of the run loop, once, however many keys came in meanwhile, so a key types
    /// and lets go without waiting for them.
    func textDidChange() {
        updateAutoCapitalization()
        guard !suggestionsPending else { return }
        suggestionsPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.suggestionsPending = false
            self.updateSuggestions()
        }
    }

    /// Fast typing, as on the iPhone: when a key goes down while another letter is still held,
    /// the held one types now, so letters come out in the order they were pressed.
    func keyDown(_ key: KeyboardKey) {
        feedback()
        if let held = heldKey, held.id != key.id, Self.typesOnRollover(held) {
            typedOnRollover.insert(held.id)
            perform(held.action)
        }
        heldKey = Self.typesOnRollover(key) ? key : nil
        bubbleKeyID = key.id
        if key.action == .backspace {
            beginBackspace()
        }
        if key.action == .space {
            spaceDownAt = Date()
            isMovingCursor = false
        }
    }

    /// The finger on the space bar moved `dx` points from where it went down. Held for a moment
    /// and slid (or slid a little way at once), the space bar moves the cursor like a trackpad,
    /// one character for every few points.
    func spaceMoved(dx: CGFloat) {
        guard let spaceDownAt else { return }
        if !isMovingCursor {
            let held = Date().timeIntervalSince(spaceDownAt) >= Timing.cursorHoldDelay
            guard abs(dx) >= (held ? Timing.cursorStartAfterHold : Timing.cursorStartDistance) else { return }
            isMovingCursor = true
            UsageEvents.feature("cursor_slide", in: configuration.placement)
            cursorAnchorX = dx
            cursorSteps = 0
            // Sliding never types the space, even when the next key goes down first.
            if heldKey?.action == .space {
                heldKey = nil
            }
            bubbleKeyID = nil
        }
        let steps = Int(((dx - cursorAnchorX) / Timing.cursorStepWidth).rounded(.towardZero))
        let delta = steps - cursorSteps
        guard delta != 0 else { return }
        cursorSteps = steps
        textInput?.moveCursor(by: delta)
        if playsHaptics {
            selectionHaptics.selectionChanged()
        }
    }

    func keyUp(_ key: KeyboardKey) {
        if heldKey?.id == key.id {
            heldKey = nil
        }
        if key.action == .space {
            spaceDownAt = nil
            if isMovingCursor {
                isMovingCursor = false
                lastSpaceInsert = nil
                textDidChange()
                return
            }
        }
        if typedOnRollover.remove(key.id) != nil {
            return
        }
        if key.action == .backspace {
            endBackspace()
        } else {
            perform(key.action)
        }
    }

    /// iOS cancelled the touch on the key: it goes up without typing.
    func keyCancel(_ key: KeyboardKey) {
        if heldKey?.id == key.id {
            heldKey = nil
        }
        if key.action == .space {
            spaceDownAt = nil
            isMovingCursor = false
        }
        typedOnRollover.remove(key.id)
        if key.action == .backspace {
            endBackspace()
        }
    }

    /// A long press showed the key's accents: one of those is typed instead. False when the key
    /// was already typed because the next key went down first.
    func keyUpWithAlternate(_ key: KeyboardKey) -> Bool {
        if heldKey?.id == key.id {
            heldKey = nil
        }
        return typedOnRollover.remove(key.id) == nil
    }

    private static func typesOnRollover(_ key: KeyboardKey) -> Bool {
        switch key.action {
        case .character, .space: true
        default: false
        }
    }

    func insertAlternate(_ value: String) {
        insertCharacter(value, appliesShift: false)
    }

    func select(_ suggestion: KeyboardSuggestion) {
        guard let textInput else { return }
        feedback()
        let context = TextContext(textBeforeCursor: textInput.textBeforeCursor)
        context.currentWord.forEach { _ in textInput.deleteBackward() }
        textInput.insertText(suggestion.text + " ")
        learn(suggestion.text, in: context, source: suggestion.kind == .verbatim ? .keptTypedWord : .selectedSuggestion)
        textDidChange()
    }

    func perform(_ action: KeyboardAction) {
        if emojiSearch != nil, performInEmojiSearch(action) {
            return
        }
        switch action {
        case .character(let value):
            insertCharacter(value)
        case .backspace:
            textInput?.deleteBackward()
            textDidChange()
        case .space:
            insertSpace()
        case .shift:
            toggleShift()
        case .layer(let target):
            if target == .numberPad, layer != .numberPad {
                UsageEvents.feature("number_pad", in: configuration.placement)
            }
            let oldHeight = height
            layer = target
            if height != oldHeight {
                onHeightChange?()
            }
            if target == .letters {
                updateAutoCapitalization()
            }
            updateSuggestions()
        case .returnKey:
            learnTypedWord()
            textInput?.performReturn()
            textDidChange()
        case .nextKeyboard:
            onNextKeyboard?()
        case .emoji:
            openEmoji()
        case .dictation:
            break
        }
    }

    /// `appliesShift` is false for a held key's character: it is typed as its bubble showed it
    /// (with shift on, Urdu's ت would turn into ٹ).
    private func insertCharacter(_ value: String, appliesShift: Bool = true) {
        guard let textInput else { return }
        var text = appliesShift && layer == .letters && isUppercase ? configuration.language.shifted(value) : value
        // The number pad's = works out the sum before it, and a space follows the result:
        // "12+56" and = give "12+56=68 ".
        if value == "=", layer == .numberPad, let result = NumberPadCalculator.result(of: textInput.textBeforeCursor) {
            text = "=" + result + " "
            UsageEvents.feature("calculator", in: configuration.placement)
        }
        if Self.wordEndingPunctuation.contains(value) {
            learnTypedWord()
        }
        textInput.insertText(text)
        // Typing again after Close (for example after pasting from the clipboard): the
        // suggestions come back.
        suggestionsDismissed = false
        if shift == .on {
            shift = .off
        }
        if value == "'" && (layer == .numbers || layer == .symbols) {
            layer = .letters
        }
        lastSpaceInsert = nil
        textDidChange()
    }

    private func insertSpace() {
        guard let textInput else { return }
        learnTypedWord()
        let before = textInput.textBeforeCursor
        // Two quick spaces type a period, but not on the number pad (its space is for numbers).
        if layer != .numberPad, let lastSpaceInsert,
           Date().timeIntervalSince(lastSpaceInsert) < Timing.doubleSpaceInterval,
           before.hasSuffix(" "),
           before.dropLast().last.map({ $0.isLetter || $0.isNumber }) == true {
            textInput.deleteBackward()
            textInput.insertText(". ")
            self.lastSpaceInsert = nil
        } else {
            textInput.insertText(" ")
            lastSpaceInsert = Date()
        }
        if layer == .numbers || layer == .symbols {
            layer = .letters
        }
        textDidChange()
    }

    private func toggleShift() {
        let now = Date()
        defer { lastShiftTap = now }
        if shift == .capsLock {
            shift = .off
            return
        }
        if let lastShiftTap, now.timeIntervalSince(lastShiftTap) < Timing.doubleTapInterval {
            shift = .capsLock
            return
        }
        shift = shift == .off ? .on : .off
    }

    private func updateAutoCapitalization() {
        guard configuration.autoCapitalizes, configuration.language.capitalizesSentences, hostAllowsAutoCapitalization, layer == .letters, shift != .capsLock,
              let textInput else { return }
        shift = Self.startsSentence(textInput.textBeforeCursor) ? .on : .off
    }

    // MARK: - Toolbar

    /// Runs a toolbar button. The toolbar only draws the buttons; what each one does lives here.
    func perform(_ item: KeyboardToolbarItem) {
        switch item {
        case .improve:
            openImprove()
        case .translate:
            openTranslate()
        case .language:
            switchToNextLanguage()
        case .clipboard:
            openClipboard()
        case .settings:
            feedback()
            onOpenApp?(.settings)
        }
    }

    /// Hides the suggestions and shows the toolbar until the next letter is typed (or the text
    /// is cleared): Close is how the toolbar (Clipboard, Translate …) is reached mid-message.
    func dismissSuggestions() {
        feedback()
        suggestionsDismissed = true
        showsToolbar = true
    }

    /// Closes any panel and goes back to the keys.
    func closePanel() {
        emojiSearch = nil
        isConfirmingClipboardClear = false
        isOutOfRewrites = false
        improve.stop()
        translate.stop()
        panelSource = nil
        panel = nil
    }

    /// Remembers the whole text around the cursor, which Improve and Translate work on.
    private func capturePanelSource() -> String? {
        guard let textInput else { return nil }
        let before = textInput.textBeforeCursor
        let after = textInput.textAfterCursor
        panelSource = (before, after)
        return before + after
    }

    /// Puts `text` in place of the text the panel was opened on, and returns to the keys.
    private func replacePanelSource(with text: String) {
        guard let textInput, let source = panelSource else { return }
        feedback()
        textInput.replace(charactersBefore: source.before.count, charactersAfter: source.after.count, with: text)
        closePanel()
        textDidChange()
    }

    private func copy(_ text: String) {
        feedback()
        UIPasteboard.general.string = text
        clipboard.addOwnCopy(text)
    }

    private static let fullAccessMessage = String(localized: "Allow Full Access for Neural Key in Settings to use AI features.")

    // MARK: - Emoji

    /// What is typed in "Search Emoji" while searching (the keys type into it, not into the
    /// text field); nil when not searching.
    private(set) var emojiSearch: String?
    /// Recently used emoji, newest first.
    private(set) var recentEmojis: [String] = EmojiRecents.load()
    /// The skin tone last picked for each emoji that has them.
    private(set) var emojiTones: [String: String] = EmojiRecents.tones()

    func openEmoji() {
        feedback()
        emojiSearch = nil
        panel = .emoji
        UsageEvents.feature("emoji", in: configuration.placement)
    }

    /// The emoji as last used: with the skin tone picked for it before.
    func preferredTone(of emoji: Emoji) -> String {
        emojiTones[emoji.value] ?? emoji.value
    }

    /// Types an emoji at the cursor and keeps it in Recent.
    func insertEmoji(_ value: String) {
        guard let textInput else { return }
        feedback()
        textInput.insertText(value)
        recentEmojis = EmojiRecents.record(value, in: recentEmojis)
        lastSpaceInsert = nil
        textDidChange()
    }

    /// A skin tone picked from an emoji's long-press bar: typed, and used for it from now on.
    func insertEmoji(_ value: String, toneOf emoji: Emoji) {
        emojiTones = EmojiRecents.setTone(value, for: emoji.value)
        insertEmoji(value)
    }

    /// "Search Emoji": the letter keys come back and type into the search.
    func startEmojiSearch() {
        feedback()
        emojiSearch = ""
        layer = .letters
        shift = .off
        panel = nil
    }

    /// Back from the search to the emoji panel.
    func endEmojiSearch() {
        feedback()
        emojiSearch = nil
        panel = .emoji
        textDidChange()
    }

    /// The keys while searching emoji: letters, space and delete edit the search; return or
    /// the emoji key go back to the emoji panel. Returns false for keys that work as usual.
    private func performInEmojiSearch(_ action: KeyboardAction) -> Bool {
        guard var query = emojiSearch else { return false }
        switch action {
        case .character(let value):
            query += value.lowercased()
            if shift == .on { shift = .off }
        case .space:
            if !query.isEmpty, !query.hasSuffix(" ") { query += " " }
        case .backspace:
            if !query.isEmpty { query.removeLast() }
        case .returnKey, .emoji:
            endEmojiSearch()
            return true
        case .nextKeyboard:
            emojiSearch = nil
            return false
        case .shift, .layer, .dictation:
            return false
        }
        emojiSearch = query
        return true
    }

    // MARK: - Clipboard

    func openClipboard() {
        feedback()
        clipboard.refresh()
        panel = .clipboard
        UsageEvents.feature("clipboard", in: configuration.placement)
    }

    /// Types a saved text at the cursor and goes back to the keys.
    func pasteClip(_ item: ClipboardItem) {
        guard let textInput else { return }
        feedback()
        textInput.insertText(item.text)
        UsageEvents.feature("clipboard_paste", in: configuration.placement)
        closePanel()
        textDidChange()
    }

    /// The tick felt when a card's Pin / Delete menu opens.
    func clipboardMenuFeedback() {
        feedback()
    }

    func toggleClipPin(_ item: ClipboardItem) {
        feedback()
        clipboard.togglePin(item.id)
    }

    func deleteClip(_ item: ClipboardItem) {
        feedback()
        clipboard.delete(item.id)
    }

    func askToClearClipboard() {
        feedback()
        isConfirmingClipboardClear = true
    }

    func cancelClearClipboard() {
        feedback()
        isConfirmingClipboardClear = false
    }

    func clearClipboard() {
        feedback()
        isConfirmingClipboardClear = false
        clipboard.clearUnpinned()
    }

    /// The pin selection's Done: the ticked texts are pinned, the others unpinned.
    func pinClips(_ ids: Set<ClipboardItem.ID>) {
        feedback()
        clipboard.setPinned(ids)
    }

    // MARK: - Improve

    /// Opens Improve on everything in the text field around the cursor.
    func openImprove() {
        guard let text = capturePanelSource() else { return }
        feedback()
        panel = .improve
        if hasNetworkAccess {
            improve.start(text: text, selectedTones: KeyboardSharedState.selectedTones, toneUsage: KeyboardSharedState.toneUsage)
        } else {
            improve.showMessage(Self.fullAccessMessage)
        }
    }

    /// Picks a tone and counts the use, so the user's favourite tones move to the front next time.
    func selectTone(_ tone: RewriteTone) {
        feedback()
        KeyboardSharedState.recordToneUse(tone.id)
        improve.select(tone)
    }

    /// The Add chip: opens the app's AI Tones screen, where tones are added to the keyboard.
    func openAddTone() {
        feedback()
        onOpenApp?(.tones)
    }

    func applyRewrite(_ option: String) {
        improve.choose(option)
        replacePanelSource(with: option)
    }

    func copyRewrite(_ option: String) {
        improve.choose(option)
        copy(option)
    }

    // MARK: - Rewrites

    /// Re-reads Remote Config and the balance (the keyboard appeared, or rewrites were used).
    func refreshBanner() {
        let banner = configuration.placement == .systemKeyboard ? KeyboardBanner.current : nil
        if configuration.placement == .systemKeyboard {
            NSLog("Keyboard notice: %@", KeyboardBanner.diagnostics)
        }
        guard banner != self.banner else { return }
        self.banner = banner
    }

    /// The chip: Update opens the App Store; Refill opens the app's rewarded ad.
    func performBannerAction() {
        feedback()
        switch banner {
        case .update:
            // Straight to the App Store, not through the app.
            if let url = RemoteSettings.current.appStoreOpenURL {
                onOpenURL?(url)
            }
        case .lowRewrites:
            closePanel()
            onOpenApp?(.rewrites)
        case nil:
            break
        }
    }

    private func showOutOfRewrites() {
        UsageEvents.record("rewrite_limit_reached", ["feature": panel == .translate ? "translate" : "improve", "where": configuration.placement.analyticsName])
        isOutOfRewrites = true
    }

    /// "Not Now" on the "No rewrites left" dialog: back to the keys.
    func dismissOutOfRewrites() {
        feedback()
        closePanel()
    }

    /// "Get More" on the dialog: the app's Home, which shows the rewarded ad.
    func getMoreRewrites() {
        feedback()
        closePanel()
        onOpenApp?(.rewrites)
    }

    // MARK: - Translate

    /// Opens Translate on everything in the text field around the cursor.
    func openTranslate() {
        guard let text = capturePanelSource() else { return }
        feedback()
        panel = .translate
        if hasNetworkAccess {
            translate.start(text: text)
        } else {
            translate.showMessage(Self.fullAccessMessage)
        }
    }

    func swapTranslation() {
        feedback()
        translate.swap()
    }

    func applyTranslation() {
        guard let translation = translate.translation else { return }
        replacePanelSource(with: translation)
    }

    func copyTranslation() {
        guard let translation = translate.translation else { return }
        copy(translation)
    }

    // MARK: - Language lists (Improve and Translate)

    /// The language currently picked in the open panel.
    var panelLanguage: RewriteLanguage {
        switch panel {
        case .translate, .translateLanguages: translate.language
        default: improve.language
        }
    }

    /// The languages the open panel offers; Translate needs a target, so it has no "Detect".
    var panelLanguages: [RewriteLanguage] {
        switch panel {
        case .translate, .translateLanguages: RewriteLanguage.all.filter { !$0.isDetect }
        default: RewriteLanguage.all
        }
    }

    func showLanguages() {
        feedback()
        switch panel {
        case .translate: panel = .translateLanguages
        case .improve: panel = .improveLanguages
        default: break
        }
    }

    func hideLanguages() {
        feedback()
        switch panel {
        case .translateLanguages: panel = .translate
        case .improveLanguages: panel = .improve
        default: break
        }
    }

    func selectLanguage(_ language: RewriteLanguage) {
        feedback()
        switch panel {
        case .translateLanguages:
            translate.select(language)
            panel = .translate
        case .improveLanguages:
            improve.select(language)
            panel = .improve
        default:
            break
        }
    }

    // MARK: - Languages

    @ObservationIgnored private var announcementTask: Task<Void, Never>?

    /// The globe button: the next language the user turned on (English → اردو → English…).
    func switchToNextLanguage() {
        feedback()
        dismissLanguageTip()
        selectKeyboardLanguage(KeyboardLanguages.next(after: configuration.language))
    }

    /// Types in `language` from now on: its letters, its word suggestions (only its words are
    /// loaded), and its name on the space bar for a moment.
    func selectKeyboardLanguage(_ language: KeyboardLanguage) {
        closePanel()
        if language != configuration.language {
            configuration.language = language
            KeyboardLanguages.active = language
            layer = configuration.type == .phonePad ? .phoneDigits : .letters
            suggestions = []
            if !language.capitalizesSentences, shift == .on {
                shift = .off
            }
            if configuration.showsSuggestions, language.predictsWords {
                prediction.prepare(for: language)
            }
            updateAutoCapitalization()
            updateSuggestions()
        }
        announcedLanguage = language
        announcementTask?.cancel()
        announcementTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.announcedLanguage = nil
        }
    }

    /// Holding the globe: the list of the keyboard's languages.
    func openKeyboardLanguages() {
        feedback()
        dismissLanguageTip()
        closePanel()
        languages = KeyboardLanguages.enabled
        panel = .keyboardLanguages
    }

    /// "Add languages" in the list: the app's Keyboards screen.
    func addKeyboardLanguages() {
        feedback()
        closePanel()
        onOpenApp?(.keyboards)
    }

    /// Picks up languages turned on or off in the app since the keyboard last appeared.
    func refreshLanguages() {
        languages = KeyboardLanguages.enabled
        let active = KeyboardLanguages.active
        if active != configuration.language {
            selectKeyboardLanguage(active)
            announcedLanguage = nil
        }
        // The first few times there is more than one language, show where the switch is.
        if configuration.placement == .systemKeyboard, languages.count > 1,
           KeyboardLanguages.tipShownCount < KeyboardLanguages.tipShowCount {
            KeyboardLanguages.tipShownCount += 1
            showsLanguageTip = true
        }
    }

    /// Hides the "tap the globe to switch" tip.
    func dismissLanguageTip() {
        showsLanguageTip = false
    }

    private func updateSuggestions() {
        let isEmpty = (textInput?.textBeforeCursor.isEmpty ?? true) && (textInput?.textAfterCursor.isEmpty ?? true)
        if isEmpty {
            suggestionsDismissed = false
        }
        if configuration.showsSuggestions, configuration.language.predictsWords, let textInput {
            suggestions = SuggestionProvider.suggestions(forTextBeforeCursor: textInput.textBeforeCursor, service: prediction)
        } else {
            suggestions = []
        }
        // On 123 and #+= the toolbar stays until there is something to suggest, rather than
        // three empty suggestions.
        let onSymbols = layer == .numbers || layer == .symbols
        showsToolbar = isEmpty || suggestionsDismissed || (onSymbols && suggestions.isEmpty)
    }

    /// Teaches the keyboard the word just finished by a space, return or punctuation.
    private func learnTypedWord() {
        guard let textInput else { return }
        let context = TextContext(textBeforeCursor: textInput.textBeforeCursor)
        guard !context.currentWord.isEmpty else { return }
        learn(context.currentWord, in: context, source: .typed)
    }

    private func learn(_ word: String, in context: TextContext, source: LearningSource) {
        guard configuration.showsSuggestions, configuration.language.predictsWords else { return }
        prediction.learn(word, context: context, source: source)
    }

    private func beginBackspace() {
        perform(.backspace)
        backspaceTask?.cancel()
        backspaceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Timing.repeatDelay))
            var repeats = 0
            while !Task.isCancelled {
                guard let self else { return }
                // Each repeated delete ticks lightly, as on the iPhone.
                if self.playsHaptics {
                    self.haptics.impactOccurred(intensity: 0.6)
                }
                if repeats < Timing.characterRepeatsBeforeWords {
                    self.perform(.backspace)
                    try? await Task.sleep(for: .seconds(Timing.characterRepeatInterval))
                } else {
                    self.deleteWord()
                    try? await Task.sleep(for: .seconds(Timing.wordRepeatInterval))
                }
                repeats += 1
            }
        }
    }

    private func endBackspace() {
        backspaceTask?.cancel()
        backspaceTask = nil
    }

    private func deleteWord() {
        if emojiSearch != nil {
            emojiSearch = ""
            return
        }
        guard let textInput, textInput.hasText else { return }
        let before = textInput.textBeforeCursor
        let trailingSpaces = before.reversed().prefix { $0 == " " }.count
        let word = SuggestionProvider.currentWord(in: String(before.dropLast(trailingSpaces)))
        let count = max(trailingSpaces + max(word.count, 1), 1)
        (0..<count).forEach { _ in textInput.deleteBackward() }
        textDidChange()
    }

    /// The key click and haptic, for taps in panels that don't type anything.
    func tapFeedback() {
        feedback()
    }

    private func feedback() {
        onInputClick?()
        if playsHaptics {
            haptics.impactOccurred()
            // Ready for the next key, so its tap comes without delay.
            haptics.prepare()
        }
    }

    /// Punctuation that ends the word before it, so that word is learned.
    private static let wordEndingPunctuation: Set<String> = [".", ",", "!", "?", ";", ":"]

    static func startsSentence(_ text: String) -> Bool {
        let trimmed = text.replacingOccurrences(of: " ", with: "")
        guard let last = trimmed.last else { return true }
        guard text.last == " " || text.last == "\n" || text.isEmpty else { return false }
        return [".", "!", "?", "\n"].contains(last)
    }

    private enum Timing {
        static let doubleTapInterval: TimeInterval = 0.35
        /// Space bar as a trackpad: held this long, a small slide starts moving the cursor;
        /// without the hold it takes a longer slide (so a quick tap that slips still types a space).
        static let cursorHoldDelay: TimeInterval = 0.3
        static let cursorStartAfterHold: CGFloat = 4
        static let cursorStartDistance: CGFloat = 14
        /// Points of slide per character the cursor moves.
        static let cursorStepWidth: CGFloat = 9
        static let doubleSpaceInterval: TimeInterval = 0.4
        static let repeatDelay: TimeInterval = 0.45
        static let characterRepeatInterval: TimeInterval = 0.09
        static let characterRepeatsBeforeWords = 18
        static let wordRepeatInterval: TimeInterval = 0.25
    }
}
