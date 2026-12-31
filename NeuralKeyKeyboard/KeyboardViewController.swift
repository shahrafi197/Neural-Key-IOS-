import SwiftUI
import UIKit

/// The Neural Key keyboard: it lives in the NeuralKeyKeyboardKit framework (one copy in the
/// app), and the extension's Info.plist names it by this Objective-C name
/// (`NSExtensionPrincipalClass`). It types in every language the user turned on in the app; the
/// globe button in its toolbar moves between them.
@objc(NeuralKeyKeyboardViewController)
final class KeyboardViewController: UIInputViewController {
    private var keyboardController: KeyboardController?
    private var documentInput: DocumentProxyKeyboardInput?
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        // First of all: was the keyboard closed while it was on screen last time?
        _ = KeyboardStopMonitor.shared
        // The panels use the app's brand font (Space Grotesk), which ships in this bundle too.
        FontRegistrar.registerBundledFonts()

        var configuration = KeyboardConfiguration.systemKeyboard(showsGlobeKey: needsInputModeSwitchKey)
        // The language the user last typed in (from the languages they turned on in the app).
        configuration.language = KeyboardLanguages.active
        let controller = KeyboardController(configuration: configuration)
        let input = DocumentProxyKeyboardInput(viewController: self)
        controller.textInput = input
        controller.onNextKeyboard = { [weak self] in self?.advanceToNextInputMode() }
        controller.onOpenApp = { [weak self] link in self?.openContainingApp(link.url) }
        controller.onOpenURL = { [weak self] url in self?.openContainingApp(url) }
        keyboardController = controller
        documentInput = input

        // Bottom-aligned, so if iOS gives the keyboard more height the extra space stays above
        // the keys and the bottom row sits on iOS's globe strip, like the native keyboard.
        let hosting = UIHostingController(
            rootView: KeyboardView(controller: controller)
                .frame(maxHeight: .infinity, alignment: .bottom)
        )
        hosting.safeAreaRegions = []
        hosting.view.backgroundColor = .clear
        // Several fingers at once, as on the iPhone keyboard: a key pressed while another is
        // still down is not lost (a UIView takes only its first touch unless this is on).
        hosting.view.isMultipleTouchEnabled = true
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)

        controller.onHeightChange = { [weak self] in
            self?.updateGeometry()
        }
        controller.isLandscape = traitCollection.verticalSizeClass == .compact
        let height = view.heightAnchor.constraint(equalToConstant: controller.height)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        heightConstraint = height

        KeyboardSharedState.recordFullAccess(hasFullAccess)
        updateAppearance()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            // The phone switched Light/Dark while the keyboard is open: follow it at once. The
            // field's keyboardAppearance still says what it was when the keyboard opened, so
            // it is ignored until the keyboard opens again.
            self.followsSystemAppearance = true
            self.updateAppearance()
        }
    }

    /// Landscape (compact height) or portrait, and the width iOS gives the keyboard: the keys
    /// follow both, and the keyboard takes the native height for that orientation.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        updateGeometry()
    }

    private func updateGeometry() {
        guard let controller = keyboardController else { return }
        let landscape = traitCollection.verticalSizeClass == .compact
        if controller.isLandscape != landscape {
            controller.isLandscape = landscape
        }
        let width = view.bounds.width
        if width > 0, abs(controller.keyboardWidth - width) > 0.5 {
            controller.keyboardWidth = width
        }
        if let heightConstraint, abs(heightConstraint.constant - controller.height) > 0.5 {
            heightConstraint.constant = controller.height
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        KeyboardSharedState.recordFullAccess(hasFullAccess)
        keyboardController?.hasNetworkAccess = hasFullAccess
        keyboardController?.playsHaptics = KeyboardSharedState.hapticFeedback
        keyboardController?.refreshBanner()
        // Languages turned on or off in the app meanwhile.
        keyboardController?.refreshLanguages()
        updateReturnKey()
        // Premium: StoreKit itself, once a day (a renewal or the end of Premium shows here even
        // when the app isn't opened).
        Task { [weak self] in
            await PremiumStatus.checkIfDue()
            self?.keyboardController?.refreshBanner()
        }
        // An urgent Remote Config change (more rewrites, a new AI key): fetch it now; and once a
        // day when the app isn't opened.
        if hasFullAccess {
            Task { [weak self] in
                if await UrgentRemoteConfig.refreshIfNeeded() {
                    self?.keyboardController?.refreshBanner()
                }
            }
        }
        // iOS lets a keyboard read the pasteboard only with Full Access, and only the latest
        // copy: pick it up each time the keyboard appears so its 30 minutes start early.
        if hasFullAccess {
            keyboardController?.clipboard.refresh()
        }
        followsSystemAppearance = false
        updateAppearance()
        prepareDictionaries()
        keyboardController?.textDidChange()
        if let keyboardController {
            KeyboardStopMonitor.shared.keyboardAppeared(keyboardController, hasNetwork: hasFullAccess)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        KeyboardStopMonitor.shared.keyboardDisappeared(keyboardController)
        PredictionService.shared.saveNow()
        // The user left with Improve's options on screen: save them as not picked.
        keyboardController?.improve.saveTrainingData()
    }

    /// Opens the Neural Key app at `url` (Add Tone, Settings), or a web / App Store link.
    ///
    /// `UIApplication.open` is unavailable in app extensions, so the keyboard finds the
    /// application object in its responder chain and sends it the same message by name.
    private func openContainingApp(_ url: URL) {
        typealias OpenURL = @convention(c) (NSObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?) -> Void
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current is UIApplication, current.responds(to: selector) {
                let open = unsafeBitCast(current.method(for: selector), to: OpenURL.self)
                open(current, selector, url as NSURL, NSDictionary(), nil)
                return
            }
            responder = current.next
        }
    }

    /// Loads the language pack of the language being typed in (or a newer one the app installed
    /// since the keyboard last appeared). Packs come only from the app. For English, until its
    /// pack is installed, the keyboard may fetch the first English lists itself with Full Access.
    private func prepareDictionaries() {
        let service = PredictionService.shared
        guard let language = keyboardController?.configuration.language else { return }
        guard language.predictsWords else { return }
        service.prepare(for: language)
        guard language == .english, !service.hasDictionaries,
              !PredictionStorage.shared.hasDownloadedDictionaries, hasFullAccess else { return }
        Task {
            if await DictionaryDownloader.shared.refreshIfNeeded() {
                service.prepare(for: language)
            }
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // iOS holds back touch-down near the screen edges while it checks for system gestures,
        // so keys there would only react on release and never show their bubble. Keys must
        // react on touch-down, like the native keyboard.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateAppearance()
        updateReturnKey()
        keyboardController?.textDidChange()
        #if DEBUG
        closeForTest()
        #endif
    }

    #if DEBUG
    /// For UI tests: typing "zzclose" closes the keyboard the way iOS does, "zzcrash" crashes it.
    private func closeForTest() {
        guard let text = textDocumentProxy.documentContextBeforeInput else { return }
        let last = KeyboardStopLog.lastStop
        // The note is saved a moment after it is written. Once each: the text is still there after.
        if text.hasSuffix("zzclose"), last == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { kill(getpid(), SIGKILL) }
        } else if text.hasSuffix("zzcrash"), last != "crash" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { fatalError("Crash for a test") }
        }
    }
    #endif

    /// Like the native keyboard: a web address, web search or e-mail field gets "." next to
    /// space and a blue Go key.
    private func updateReturnKey() {
        // The field's keys, like the iPhone keyboard: @ and "." for e-mail, "." "/" ".com" for web
        // addresses, "." for searches; a blue return key when the field asks for Go, Search, Send…
        let keyboardType = textDocumentProxy.keyboardType ?? .default
        let field: KeyboardConfiguration.Field
        switch keyboardType {
        case .emailAddress: field = .email
        case .URL: field = .url
        case .webSearch: field = .search
        default: field = .text
        }
        let returnType = textDocumentProxy.returnKeyType ?? .default
        let primaryReturn = returnType != .default && returnType != .next
        if keyboardController?.fieldReturnKey != nil {
            keyboardController?.fieldReturnKey = nil
        }
        if let controller = keyboardController,
           controller.configuration.field != field || controller.configuration.primaryReturn != primaryReturn
            || (keyboardType == .numbersAndPunctuation) != controller.startsOnNumbers {
            controller.setField(field, primaryReturn: primaryReturn, startsOnNumbers: keyboardType == .numbersAndPunctuation)
        }
        // Number and decimal fields: the iPhone's number pad (iOS itself shows its own keyboard
        // for phone-number fields).
        let pad: KeyboardConfiguration.NumberPad?
        switch textDocumentProxy.keyboardType ?? .default {
        case .numberPad, .asciiCapableNumberPad: pad = .number
        case .decimalPad: pad = .decimal
        case .phonePad, .namePhonePad: pad = .phone
        default: pad = nil
        }
        if keyboardController?.configuration.type != (pad == nil ? .text : .phonePad)
            || (pad != nil && keyboardController?.configuration.numberPad != pad) {
            keyboardController?.setFieldPad(pad)
            updateGeometry()
        }
    }

    /// True after the phone switched Light/Dark while the keyboard was open.
    private var followsSystemAppearance = false

    /// Follows the host field's keyboard appearance, like the system keyboard does, and the
    /// phone's Light/Dark setting the moment it changes.
    private func updateAppearance() {
        let isDark: Bool
        switch followsSystemAppearance ? .default : (textDocumentProxy.keyboardAppearance ?? .default) {
        case .dark:
            isDark = true
        case .light:
            isDark = false
        default:
            isDark = traitCollection.userInterfaceStyle == .dark
        }
        // Always the app's look, not Settings › Keyboard Appearance: iOS colours the strips
        // around the keyboard (globe and mic, the band above) in the app's look, and a keyboard
        // can't change them, so any other look would leave them mismatched (the user's choice).
        if keyboardController?.isDarkAppearance != isDark {
            keyboardController?.isDarkAppearance = isDark
            NSLog(
                "Keyboard appearance: field %ld, trait %ld, follows system %@ -> %@",
                (textDocumentProxy.keyboardAppearance ?? .default).rawValue,
                traitCollection.userInterfaceStyle.rawValue,
                followsSystemAppearance ? "yes" : "no",
                isDark ? "dark" : "light"
            )
        }
        let allowsCapitals = (textDocumentProxy.autocapitalizationType ?? .sentences) != UITextAutocapitalizationType.none
        if keyboardController?.hostAllowsAutoCapitalization != allowsCapitals {
            keyboardController?.hostAllowsAutoCapitalization = allowsCapitals
        }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        keyboardController?.textDidChange()
    }
}

@MainActor
final class DocumentProxyKeyboardInput: KeyboardTextInput {
    private weak var viewController: UIInputViewController?

    init(viewController: UIInputViewController) {
        self.viewController = viewController
    }

    private var proxy: UITextDocumentProxy? {
        viewController?.textDocumentProxy
    }

    var textBeforeCursor: String {
        proxy?.documentContextBeforeInput ?? ""
    }

    var textAfterCursor: String {
        proxy?.documentContextAfterInput ?? ""
    }

    var hasText: Bool {
        proxy?.hasText ?? false
    }

    func replace(charactersBefore before: Int, charactersAfter after: Int, with text: String) {
        guard let proxy else { return }
        if after > 0 {
            proxy.adjustTextPosition(byCharacterOffset: after)
        }
        (0..<(before + after)).forEach { _ in proxy.deleteBackward() }
        proxy.insertText(text)
    }

    func insertText(_ text: String) {
        proxy?.insertText(text)
    }

    func moveCursor(by offset: Int) {
        proxy?.adjustTextPosition(byCharacterOffset: offset)
    }

    func deleteBackward() {
        proxy?.deleteBackward()
    }

    func performReturn() {
        proxy?.insertText("\n")
    }
}
