import StoreKit
import SwiftUI

/// Asks iOS for Apple's rating dialog once, after the user's first rewrite (`ReviewPrompt`): a
/// moment after Home is on screen with nothing over it.
private struct FirstRewriteReview: ViewModifier {
    /// An ad, a dialog or another screen is over Home: the dialog waits for it.
    let isBlocked: Bool

    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDue = false

    private static let delay: Duration = .seconds(1.5)

    private var isReady: Bool {
        isDue && !isBlocked && scenePhase == .active && isAllowed
    }

    private var isAllowed: Bool {
        #if DEBUG
        LaunchOverrides.showsReviewPrompt || !LaunchOverrides.freezesHomeHeadline
        #else
        true
        #endif
    }

    func body(content: Content) -> some View {
        content
            // A rewrite in the keyboard over another app: noticed when this app comes back.
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { isDue = ReviewPrompt.isDue }
            }
            .onReceive(NotificationCenter.default.publisher(for: ReviewPrompt.didBecomeDue)) { _ in
                isDue = ReviewPrompt.isDue
            }
            // Cancelled, and started again later, when something covers Home meanwhile.
            .task(id: isReady) {
                guard isReady, (try? await Task.sleep(for: Self.delay)) != nil else { return }
                ReviewPrompt.markAsked()
                requestReview()
                isDue = false
            }
    }
}

extension View {
    func reviewAfterFirstRewrite(isBlocked: Bool) -> some View {
        modifier(FirstRewriteReview(isBlocked: isBlocked))
    }
}
