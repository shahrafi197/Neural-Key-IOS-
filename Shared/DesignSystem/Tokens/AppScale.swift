import SwiftUI
import UIKit

enum AppScale {
    enum Reference {
        case standard
        case compact
        case narrow
        case keyboard
        case large

        var width: CGFloat {
            switch self {
            case .standard: 390
            case .compact: 375
            case .narrow: 360
            case .keyboard: 402
            case .large: 440
            }
        }
    }

    static let designStatusBarHeight: CGFloat = 47

    /// The width sizes are scaled to: the phone's, or `foldableWidth` on iPhone Duo.
    static let screenWidth: CGFloat = isFoldable ? foldableWidth : min(screenSize.width, screenSize.height)

    /// iPhone Duo (466 x 678 pt closed, 951 x 669 pt open): both its screens are nearly square,
    /// while every other iPhone is at least 1.77 times as tall as it is wide.
    static let isFoldable: Bool = max(screenSize.width, screenSize.height) < 1.6 * min(screenSize.width, screenSize.height)

    /// One size for both of iPhone Duo's screens, so opening or closing it with the app running
    /// changes only the room around things. Its screens are wide but short: sizes scaled to
    /// their width would not fit their height.
    private static let foldableWidth: CGFloat = 390

    private static let screenSize: CGSize = MainActor.assumeIsolated { UIScreen.main.bounds.size }

    /// Pages are never wider than this (see `pageColumn`); every other iPhone is narrower.
    static let pageWidth: CGFloat = 560

    static let factor = scaleFactor(for: .standard)
    static let compactFactor = scaleFactor(for: .compact)
    static let narrowFactor = scaleFactor(for: .narrow)
    static let keyboardFactor = scaleFactor(for: .keyboard)
    static let largeFactor = scaleFactor(for: .large)

    static func scaleFactor(for reference: Reference) -> CGFloat {
        screenWidth / reference.width
    }

    static func safeAreaAlignedTop(_ designTop: CGFloat, safeAreaTop: CGFloat, reference: Reference = .standard) -> CGFloat {
        max(designTop * scaleFactor(for: reference) - safeAreaTop, 0)
    }
}

extension BinaryInteger {
    var scaled: CGFloat { CGFloat(self) * AppScale.factor }
    var compactScaled: CGFloat { CGFloat(self) * AppScale.compactFactor }
    var narrowScaled: CGFloat { CGFloat(self) * AppScale.narrowFactor }
    var keyboardScaled: CGFloat { CGFloat(self) * AppScale.keyboardFactor }
    var largeScaled: CGFloat { CGFloat(self) * AppScale.largeFactor }
}

extension BinaryFloatingPoint {
    var scaled: CGFloat { CGFloat(self) * AppScale.factor }
    var compactScaled: CGFloat { CGFloat(self) * AppScale.compactFactor }
    var narrowScaled: CGFloat { CGFloat(self) * AppScale.narrowFactor }
    var keyboardScaled: CGFloat { CGFloat(self) * AppScale.keyboardFactor }
    var largeScaled: CGFloat { CGFloat(self) * AppScale.largeFactor }
}

extension View {
    /// On a screen much wider than a phone (iPhone Duo open) a page's content stays a column in
    /// the middle, instead of buttons and cards stretched from edge to edge.
    func pageColumn() -> some View {
        frame(maxWidth: AppScale.pageWidth)
            .frame(maxWidth: .infinity)
    }

    /// iPhone Duo keeps its clock beside the page, so a page can start at the very top of the
    /// screen. This keeps a page's first line off that edge; other iPhones are left as they are.
    func topEdgeRoom() -> some View {
        modifier(TopEdgeRoom())
    }
}

private struct TopEdgeRoom: ViewModifier {
    @State private var safeAreaTop: CGFloat?

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.top, AppScale.isFoldable && (safeAreaTop ?? 1) < 1 ? 12 : 0)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { safeAreaTop = $0 }
    }
}
