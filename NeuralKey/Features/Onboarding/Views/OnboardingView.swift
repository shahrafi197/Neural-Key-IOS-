import SwiftUI
import UIKit

struct OnboardingView: View {
    let step: OnboardingStep
    let onContinue: @MainActor () -> Void
    var onFinish: @MainActor () -> Void = {}

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var isAwaitingSettings = false

    var body: some View {
        OnboardingScaffold(
            pageIndex: step.pageIndex,
            pageCount: OnboardingStep.allCases.count,
            action: step.primaryAction,
            onAction: performPrimaryAction
        ) {
            page
        } footnote: {
            OnboardingFootnoteView(footnote: step.footnote)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, isAwaitingSettings else { return }
            isAwaitingSettings = false
            SetupFunnel.keyboardStatusChanged()
            advanceForKeyboardSetup()
        }
        .onAppear {
            AppAnalytics.onboardingStep(step)
            // A step already done (the keyboard added, or Full Access on) is passed at once.
            switch (step, KeyboardSetupStatus.current) {
            case (.addKeyboard, .added), (.addKeyboard, .fullAccess), (.allowFullAccess, .fullAccess):
                advanceForKeyboardSetup()
            default:
                break
            }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome:
            WelcomePageView(content: .standard)
        case .addKeyboard:
            SetupPageView(content: .addKeyboard)
        case .allowFullAccess:
            SetupPageView(content: .allowFullAccess)
        }
    }

    private func performPrimaryAction() {
        guard step.opensKeyboardSettings else {
            onContinue()
            return
        }
        SetupFunnel.reach(step == .addKeyboard ? .addKeyboardTap : .fullAccessTap)
        #if DEBUG
        if LaunchOverrides.skipsKeyboardSetup {
            onContinue()
            return
        }
        #endif
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        isAwaitingSettings = true
        SetupFunnel.isOpeningSettings = true
        FullAccessTrip.begin()
        openURL(url)
    }

    private func advanceForKeyboardSetup() {
        switch (step, KeyboardSetupStatus.current) {
        case (.addKeyboard, .fullAccess):
            onFinish()
        case (.addKeyboard, .added):
            onContinue()
        case (.allowFullAccess, .fullAccess):
            onFinish()
        case (.allowFullAccess, .added):
            // Back without a restart: Full Access is still off (switching it on restarts the
            // app, see `FullAccessTrip`), so the step stays until it is on.
            break
        default:
            break
        }
    }
}

#Preview("Welcome") {
    OnboardingView(step: .welcome) {}
}

#Preview("Add Keyboard") {
    OnboardingView(step: .addKeyboard) {}
}

#Preview("Full Access") {
    OnboardingView(step: .allowFullAccess) {}
}
