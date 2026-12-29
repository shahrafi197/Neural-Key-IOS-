import SwiftUI

/// A band of light that sweeps across a button every few seconds, to draw the eye to it.
private struct ShineEffect<S: Shape>: ViewModifier {
    let shape: S
    let isOn: Bool
    let strength: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAcross = false

    func body(content: Content) -> some View {
        content.overlay {
            if isOn, !reduceMotion {
                GeometryReader { proxy in
                    // The light moves inside the gradient: a moving view would stretch the button's
                    // frame for VoiceOver.
                    LinearGradient(
                        colors: [.clear, .white.opacity(strength), .clear],
                        startPoint: edge(-0.5, in: proxy.size),
                        endPoint: edge(0.5, in: proxy.size)
                    )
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

    /// The band's edge (-0.5 is where it starts, 0.5 where it ends), leaning 20 degrees; the band starts
    /// left of the view and ends right of it.
    private func edge(_ side: CGFloat, in size: CGSize) -> UnitPoint {
        let band = size.width * 0.35
        let center = isAcross ? size.width + band : -band
        let lean = tan(20 * CGFloat.pi / 180)
        return UnitPoint(
            x: (center + side * band) / max(size.width, 1),
            y: 0.5 + side * band * lean / max(size.height, 1)
        )
    }
}

extension View {
    /// Light sweeping across the view again and again, inside `shape` (not with Reduce Motion).
    func shine(in shape: some Shape, isOn: Bool = true, strength: Double = 0.65) -> some View {
        modifier(ShineEffect(shape: shape, isOn: isOn, strength: strength))
    }
}
