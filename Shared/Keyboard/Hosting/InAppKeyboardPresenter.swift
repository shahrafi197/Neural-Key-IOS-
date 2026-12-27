import Observation
import SwiftUI

@MainActor
@Observable
final class InAppKeyboardPresenter {
    private(set) var controller: KeyboardController?
    /// The page's width, which the keys fill. It changes when iPhone Duo is opened or closed.
    @ObservationIgnored private var width: CGFloat?

    var isVisible: Bool {
        controller != nil
    }

    func show(_ controller: KeyboardController) {
        if let width {
            controller.keyboardWidth = width
        }
        self.controller = controller
    }

    func setWidth(_ width: CGFloat) {
        guard width > 0 else { return }
        self.width = width
        if let controller, abs(controller.keyboardWidth - width) > 0.5 {
            controller.keyboardWidth = width
        }
    }

    func hide(_ controller: KeyboardController) {
        if self.controller === controller {
            self.controller = nil
        }
    }
}

private struct InAppKeyboardHost: ViewModifier {
    let presenter: InAppKeyboardPresenter

    func body(content: Content) -> some View {
        content
            .overlay {
                // The reader is always as wide as the screen, also while the keys still have the
                // width of the screen the phone was just folded from.
                GeometryReader { proxy in
                    ZStack(alignment: .bottom) {
                        if let controller = presenter.controller {
                            KeyboardView(controller: controller)
                                .transition(.move(edge: .bottom))
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                    .onChange(of: proxy.size.width, initial: true) { _, width in presenter.setWidth(width) }
                }
                // Edge to edge, as the iPhone's keyboard: also under iPhone Duo's clock column.
                .ignoresSafeArea(edges: [.bottom, .horizontal])
            }
            .animation(.spring(response: 0.38, dampingFraction: 1), value: presenter.isVisible)
            .environment(presenter)
    }
}

extension View {
    func inAppKeyboardHost(_ presenter: InAppKeyboardPresenter) -> some View {
        modifier(InAppKeyboardHost(presenter: presenter))
    }
}
