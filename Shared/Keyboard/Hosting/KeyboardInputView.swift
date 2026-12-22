import UIKit

final class KeyboardInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
    /// Called when the Light/Dark setting may have changed (this view lives in the keyboard's
    /// window, which follows the phone's setting).
    var onAppearanceChange: (() -> Void)?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: AppScale.screenWidth, height: 0), inputViewStyle: .default)
        allowsSelfSizing = true
        backgroundColor = .clear
        isUserInteractionEnabled = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: KeyboardInputView, _: UITraitCollection) in
            view.onAppearanceChange?()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: 0)
    }
}
