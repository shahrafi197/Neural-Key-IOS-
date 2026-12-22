import SwiftUI

struct SplashView: View {
    let onFinish: @MainActor () -> Void

    @State private var progress: Double = 0
    /// Which loading message shows (`SplashProgressView.messages`), moving on with the wait.
    @State private var messageIndex = 0
    /// A new user's guide video is downloading: the download messages show; otherwise (a
    /// returning user, or the video already here) the usual one.
    @State private var isDownloading = false
    /// The loading ran to the end: it doesn't run again when the splash shows again under a
    /// full-screen ad that closes (the interstitial after the splash), which would restart it.
    @State private var didFinish = false

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                brand
                    .padding(.top, proxy.size.height * Layout.logoTopRatio)
                Spacer(minLength: AppSpacing.s24)
                SplashProgressView(progress: progress, messageIndex: isDownloading ? messageIndex : nil)
                    .padding(.horizontal, AppSpacing.s32)
                    .padding(.bottom, AppSpacing.s32)
            }
            .frame(maxWidth: .infinity)
        }
        .background { SplashBackground() }
        .ignoresSafeArea()
        .task {
            #if DEBUG
            if let frozenProgress = LaunchOverrides.frozenSplashProgress {
                progress = frozenProgress
                return
            }
            #endif
            await runLoading()
        }
    }

    private var brand: some View {
        VStack(spacing: 0) {
            AppLogo(size: AppSize.splashLogo, cornerRadius: AppRadius.splashLogo)
            Text(verbatim: AppConfiguration.displayName)
                .textStyle(.splashTitle)
                .foregroundStyle(AppColor.textPrimary)
                .padding(.top, AppSpacing.s24)
            Text("MAKE EVERY REPLY BETTER")
                .textStyle(.splashTagline)
                .foregroundStyle(AppColor.tagline)
                .padding(.top, AppSpacing.s6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.splashBrand)
    }

    /// The bar against the time passed (0…1): the first half goes quickly, then it slows down
    /// gradually, so it feels nearly done while the video finishes loading.
    static func shownProgress(_ time: Double) -> Double {
        let t = min(max(time, 0), 1)
        let fastPart = 0.2
        if t < fastPart {
            return 0.5 * t / fastPart
        }
        let rest = (t - fastPart) / (1 - fastPart)
        return 0.5 + 0.5 * (1 - (1 - rest) * (1 - rest))
    }

    private func runLoading() async {
        guard !didFinish else { return }
        AdDebugLog.note("Splash", "started")
        let steps = AppConfiguration.Splash.progressSteps
        let minimum = AppConfiguration.Splash.loadingDuration
        let interval = minimum / Double(steps)
        let videos = GuideVideoPlayer.shared
        let target = AppConfiguration.Splash.videoBufferTarget
        // A new user's onboarding video loading: the bar runs over the longest wait and jumps
        // to the end as soon as the video is ready (never less than the usual splash).
        var waitsForVideo = !videos.isOnboardingPreloaded(target: target)
        isDownloading = waitsForVideo
        let start = Date()
        while true {
            try? await Task.sleep(for: .seconds(interval))
            guard !Task.isCancelled else { return }
            let elapsed = Date().timeIntervalSince(start)
            // A new message every few seconds of a long wait, so the user sees it moving along.
            let index = min(Int(elapsed / SplashProgressView.messageInterval), SplashProgressView.messages.count - 1)
            if index != messageIndex {
                withAnimation(.easeInOut(duration: 0.3)) { messageIndex = index }
            }
            // The preload may start a moment after the splash.
            if !waitsForVideo, elapsed < 0.5, !videos.isOnboardingPreloaded(target: target) {
                waitsForVideo = true
                withAnimation(.easeInOut(duration: 0.3)) { isDownloading = true }
            }
            let expected = waitsForVideo ? AppConfiguration.Splash.videoWaitLimit : minimum
            let isDone = elapsed >= minimum && (videos.isOnboardingPreloaded(target: target) || elapsed >= expected)
            if isDone {
                if waitsForVideo {
                    let ready = videos.isOnboardingPreloaded(target: target)
                    AdDebugLog.note("Splash", "video wait ended after \(String(format: "%.1f", elapsed)) s, ready=\(ready ? 1 : 0)")
                }
                withAnimation(.linear(duration: 0.25)) { progress = 1 }
                try? await Task.sleep(for: .milliseconds(250))
                break
            }
            // Whole percents (the label counts 1, 2, 3 …), held under 100 until done.
            let shown = (min(Self.shownProgress(elapsed / expected), 0.99) * Double(steps)).rounded(.down) / Double(steps)
            if shown != progress {
                withAnimation(.linear(duration: interval)) { progress = shown }
            }
        }
        try? await Task.sleep(for: .seconds(AppConfiguration.Splash.completionDelay))
        guard !Task.isCancelled, !didFinish else { return }
        didFinish = true
        AdDebugLog.note("Splash", "finished")
        onFinish()
    }
}

private extension SplashView {
    enum Layout {
        static let logoTopRatio: CGFloat = 307.5 / 844
    }
}

private struct SplashProgressView: View {
    let progress: Double
    /// The download message to show; nil while nothing downloads.
    let messageIndex: Int?

    /// The loading messages, in order (the last stays).
    static let messages: [LocalizedStringKey] = [
        "Downloading resources",
        "This will only take a moment",
        "Getting your guide ready",
        "Almost done",
    ]
    static let messageInterval: TimeInterval = 4

    private var message: LocalizedStringKey {
        guard let messageIndex else { return "Initializing Neural Network" }
        return Self.messages[min(max(messageIndex, 0), Self.messages.count - 1)]
    }

    var body: some View {
        VStack(spacing: Layout.labelToBar) {
            HStack {
                Text(message)
                    .textStyle(.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .id(messageIndex ?? -1)
                    .transition(.opacity)
                Spacer(minLength: AppSpacing.s12)
                Text(progress, format: .percent.precision(.fractionLength(0)))
                    .textStyle(.captionEmphasized)
                    .foregroundStyle(AppColor.primary)
                    .monospacedDigit()
                    // Plain counting (1, 2, 3 …), no rolling digits.
                    .contentTransition(.identity)
            }
            GeometryReader { proxy in
                Capsule()
                    .fill(AppColor.progressTrack)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(AppColor.primaryBright)
                            .frame(width: proxy.size.width * min(max(progress, 0), 1))
                    }
            }
            .frame(height: AppSize.progressBarHeight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(message))
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }

    private enum Layout {
        static let labelToBar: CGFloat = 9.scaled
    }
}

/// The splash's dark background with its blue glow (also behind the guide video's loading).
struct SplashBackground: View {
    var body: some View {
        GeometryReader { proxy in
            RadialGradient(
                stops: AppGradient.smoothFalloff(
                    AppColor.primary,
                    peakOpacity: Layout.glowOpacity,
                    endLocation: Layout.glowFadeEnd
                ),
                center: Layout.glowCenter,
                startRadius: 0,
                endRadius: proxy.size.width * Layout.glowRadiusRatio
            )
        }
        .background(AppColor.splashBackground)
        .dithered()
        .ignoresSafeArea()
    }

    private enum Layout {
        static let glowCenter = UnitPoint(x: 0.5, y: 362.92 / 844)
        static let glowRadiusRatio: CGFloat = 300 / 390
        static let glowOpacity: Double = 0.26
        static let glowFadeEnd: CGFloat = 0.72
    }
}

#Preview {
    SplashView {}
}
