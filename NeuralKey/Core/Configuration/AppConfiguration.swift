import Foundation

enum AppConfiguration {
    static let displayName = "Neural Key"

    enum Splash {
        static let loadingDuration: TimeInterval = 2.0
        /// 1% a step, so the label counts 1, 2, 3 … 100.
        static let progressSteps = 100
        static let completionDelay: TimeInterval = 0.3
        /// A new user's first splash waits (up to this) for the onboarding video to load, so
        /// it plays at once, smoothly, in top quality.
        static let videoWaitLimit: TimeInterval = 20
        /// Seconds of the onboarding video loaded ahead before the splash goes on.
        static let videoBufferTarget: TimeInterval = 8
    }

    enum Transition {
        static let duration: TimeInterval = 0.35
    }
}
