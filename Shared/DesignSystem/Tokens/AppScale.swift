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

    static let screenWidth: CGFloat = MainActor.assumeIsolated {
        let bounds = UIScreen.main.bounds
        return min(bounds.width, bounds.height)
    }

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
