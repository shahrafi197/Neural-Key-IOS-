import SwiftUI

/// A band of light that sweeps across a button every few seconds, to draw the eye to it.
private struct ShineEffect<S: Shape>: ViewModifier {
    let shape: S
    let isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAcross = false

    func body(content: Content) -> some View {
        content.overlay {
            if isOn, !reduceMotion {
                GeometryReader { proxy in
                    let band = proxy.size.width * 0.35
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.65), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: band, height: proxy.size.height * 2)
                    .rotationEffect(.degrees(20))
                    .position(x: isAcross ? proxy.size.width + band : -band, y: proxy.size.height / 2)
                    .animation(.easeInOut(duration: 1).delay(1.4).repeatForever(autoreverses: false), value: isAcross)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear { isAcross = true }
                .onDisappear { isAcross = false }
            }
        }
    }
}

extension View {
    /// Light sweeping across the view again and again, inside `shape` (not with Reduce Motion).
    func shine(in shape: some Shape, isOn: Bool = true) -> some View {
        modifier(ShineEffect(shape: shape, isOn: isOn))
    }
}
