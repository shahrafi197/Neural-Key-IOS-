import SwiftUI
import UIKit

struct NeuralKeyboardTextField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let configuration: KeyboardConfiguration
    let presenter: InAppKeyboardPresenter?
    var accessibilityIdentifier: String?
    /// Uses the keyboard iOS picks (for example the NeuralKey extension) instead of the in-app one.
    var usesSystemKeyboard = false
    var systemKeyboardAppearance: UIKeyboardAppearance = .dark
    var systemKeyboardAutocapitalization: UITextAutocapitalizationType = .sentences
    var systemKeyboardType: UIKeyboardType = .default
    var systemReturnKeyType: UIReturnKeyType = .default
    /// Opens a place in the app the keyboard links to (Add Tone, Settings).
    var onOpenApp: ((AppDeepLink) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.font = AppTextStyle.input.uiFont
        field.textColor = .white
        field.tintColor = UIColor(AppColor.royal)
        field.semanticContentAttribute = .forceLeftToRight
        field.textAlignment = .left
        setPlaceholder(on: field)
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        field.accessibilityIdentifier = accessibilityIdentifier
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)

        let controller = KeyboardController(configuration: configuration)
        let input = TextFieldKeyboardInput(textField: field) { [weak coordinator = context.coordinator, weak field] in
            guard let field else { return }
            coordinator?.textDidChange(in: field)
        }
        controller.textInput = input
        controller.onInputClick = { UIDevice.current.playInputClick() }
        // The keyboard closes first, so the page it opens is not hidden behind it.
        controller.onOpenApp = { [weak coordinator = context.coordinator, weak field] link in
            field?.resignFirstResponder()
            coordinator?.onOpenApp?(link)
        }
        context.coordinator.onOpenApp = onOpenApp
        context.coordinator.controller = controller
        context.coordinator.input = input
        context.coordinator.presenter = usesSystemKeyboard ? nil : presenter
        if usesSystemKeyboard {
            field.keyboardAppearance = systemKeyboardAppearance
            field.autocapitalizationType = systemKeyboardAutocapitalization
            field.keyboardType = systemKeyboardType
            field.returnKeyType = systemReturnKeyType
        } else {
            let inputView = KeyboardInputView()
            inputView.onAppearanceChange = { [weak coordinator = context.coordinator] in
                coordinator?.systemAppearanceChanged()
            }
            field.inputView = inputView
        }
        field.text = text
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.text = $text
        context.coordinator.controller?.playsHaptics = configuration.playsHaptics
        context.coordinator.onOpenApp = onOpenApp
        context.coordinator.presenter = usesSystemKeyboard ? nil : presenter
        if field.text != text {
            field.text = text
        }
        if field.attributedPlaceholder?.string != placeholder {
            setPlaceholder(on: field)
        }
    }

    private func setPlaceholder(on field: UITextField) {
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: UIColor(AppColor.textPlaceholder),
                .font: AppTextStyle.input.uiFont
            ]
        )
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>
        var controller: KeyboardController?
        var input: TextFieldKeyboardInput?
        weak var presenter: InAppKeyboardPresenter?
        var onOpenApp: ((AppDeepLink) -> Void)?

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func editingChanged(_ field: UITextField) {
            textDidChange(in: field)
        }

        func textDidChange(in field: UITextField) {
            let value = field.text ?? ""
            if text.wrappedValue != value {
                text.wrappedValue = value
            }
            updateAppearance()
            controller?.textDidChange()
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            guard let controller else { return }
            followSystemAppearance(of: field)
            startAppearanceTimer()
            controller.textDidChange()
            presenter?.show(controller)
        }

        // MARK: Light and Dark

        private weak var appearanceScene: UIWindowScene?
        private weak var appearanceScreen: UIScreen?
        private weak var appearanceInputView: UIView?
        private var isWatchingAppearance = false

        /// The in-app keyboard follows the phone's Light/Dark setting, like the system keyboard,
        /// even though the app's own pages are always dark. The screen's traits carry the
        /// phone's setting (the app's dark override only applies to its windows). The window
        /// scene reports the change the moment it happens; coming back to the app (after
        /// Control Center, say) and typing check it again.
        private func followSystemAppearance(of field: UITextField) {
            let scene = field.window?.windowScene
            appearanceScene = scene
            appearanceScreen = scene?.screen ?? UIScreen.main
            appearanceInputView = field.inputView
            updateAppearance()
            guard !isWatchingAppearance else { return }
            isWatchingAppearance = true
            if let observable = scene as? any UITraitChangeObservable {
                observable.registerForTraitChanges(
                    [UITraitUserInterfaceStyle.self], target: self, action: #selector(systemAppearanceChanged)
                )
            }
            NotificationCenter.default.addObserver(
                self, selector: #selector(systemAppearanceChanged),
                name: UIApplication.didBecomeActiveNotification, object: nil
            )
        }

        @objc func systemAppearanceChanged() {
            updateAppearance()
        }

        /// A light check twice a second while the keyboard is open, for when no trait change
        /// reaches the app (its pages force Dark).
        private var appearanceTimer: Timer?

        private func startAppearanceTimer() {
            appearanceTimer?.invalidate()
            appearanceTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateAppearance() }
            }
        }

        private func stopAppearanceTimer() {
            appearanceTimer?.invalidate()
            appearanceTimer = nil
        }

        /// The phone's setting: the window scene's traits (a window's dark override doesn't
        /// reach its scene), or the screen's before the field is in a window.
        private func updateAppearance() {
            let sceneStyle = appearanceScene?.traitCollection.userInterfaceStyle ?? .unspecified
            let screenStyle = appearanceScreen?.traitCollection.userInterfaceStyle ?? .unspecified
            // The screen follows the phone's Light/Dark setting; the scene follows the app's
            // pages, which are always dark (preferredColorScheme), so it is only a fallback.
            let style = screenStyle != .unspecified ? screenStyle : sceneStyle
#if DEBUG
            // Which source follows the phone's setting: logged whenever any of them changes.
            let inputStyle = appearanceInputView?.traitCollection.userInterfaceStyle ?? .unspecified
            let sources = "scene \(sceneStyle.rawValue), screen \(screenStyle.rawValue), keyboard window \(inputStyle.rawValue)"
            if sources != lastAppearanceSources {
                lastAppearanceSources = sources
                NSLog("Keyboard appearance sources: %@ (1 light, 2 dark)", sources)
            }
#endif
            guard style != .unspecified else { return }
            // Settings › Keyboard Appearance: System follows the phone, Dark or Light wins over it.
            let isDark = KeyboardSharedState.keyboardAppearance.isDark(systemIsDark: style == .dark)
            if controller?.isDarkAppearance != isDark {
                controller?.isDarkAppearance = isDark
            }
        }

#if DEBUG
        private var lastAppearanceSources = ""
#endif

        func textFieldDidEndEditing(_ field: UITextField) {
            stopAppearanceTimer()
            guard let controller else { return }
            presenter?.hide(controller)
        }

        func textFieldDidChangeSelection(_ field: UITextField) {
            controller?.textDidChange()
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}

@MainActor
final class TextFieldKeyboardInput: KeyboardTextInput {
    private weak var textField: UITextField?
    private let onChange: () -> Void

    init(textField: UITextField, onChange: @escaping () -> Void) {
        self.textField = textField
        self.onChange = onChange
    }

    var textBeforeCursor: String {
        guard let field = textField else { return "" }
        guard let selection = field.selectedTextRange,
              let range = field.textRange(from: field.beginningOfDocument, to: selection.start) else {
            return field.text ?? ""
        }
        return field.text(in: range) ?? ""
    }

    var textAfterCursor: String {
        guard let field = textField else { return "" }
        guard let selection = field.selectedTextRange,
              let range = field.textRange(from: selection.end, to: field.endOfDocument) else {
            return ""
        }
        return field.text(in: range) ?? ""
    }

    var hasText: Bool {
        textField?.hasText ?? false
    }

    func replace(charactersBefore before: Int, charactersAfter after: Int, with text: String) {
        guard let field = textField else { return }
        // The text after the cursor runs to the end of the field, so start deleting from there.
        if after > 0 {
            let end = field.endOfDocument
            field.selectedTextRange = field.textRange(from: end, to: end)
        }
        (0..<(before + after)).forEach { _ in field.deleteBackward() }
        field.insertText(text)
        onChange()
    }

    func insertText(_ text: String) {
        textField?.insertText(text)
        onChange()
    }

    func moveCursor(by offset: Int) {
        guard let field = textField, let selection = field.selectedTextRange else { return }
        let from = offset < 0 ? selection.start : selection.end
        let target = field.position(from: from, offset: offset)
            ?? (offset < 0 ? field.beginningOfDocument : field.endOfDocument)
        field.selectedTextRange = field.textRange(from: target, to: target)
        onChange()
    }

    func deleteBackward() {
        textField?.deleteBackward()
        onChange()
    }

    func performReturn() {
        guard let field = textField else { return }
        if field.delegate?.textFieldShouldReturn?(field) ?? true {
            field.resignFirstResponder()
        }
    }
}
