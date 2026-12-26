import AVFoundation
import SwiftUI
import UIKit

/// A guide video full screen: plays at once (the preloaded player when there is one), with no
/// Skip; pauses in the background and goes on when the app is back. At the end it stays on its
/// last picture with a close (X) button. When the video can't play (offline, missing, too
/// slow), it closes by itself and the app goes on; if it stops partway (the network drops),
/// the X shows so the user is never held.
struct GuideVideoView: View {
    let video: GuideVideo
    let language: AppLanguage
    let onFinish: @MainActor (GuideVideoPlayer.Outcome) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var session: GuideVideoPlayer.Session?
    @State private var isPlaying = false
    @State private var isFinished = false
    @State private var playStartedAt: Date?
    @State private var playedBeforePause: TimeInterval = 0
    /// Played to the end: the X shows.
    @State private var isEnded = false
    /// Stopped partway for a while (no picture moving): the X shows.
    @State private var isStuck = false
    /// How much of the start has loaded (0…1), for the loading screen.
    @State private var loadProgress: Double = 0
    /// The loading screen shows only when the video isn't ready at once (no flash when it was
    /// preloaded).
    @State private var showsLoader = false

    private let service = GuideVideoPlayer.shared

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let session {
                GeometryReader { proxy in
                    GuideVideoLayer(player: session.player, viewport: proxy.size)
                }
                .ignoresSafeArea()
                .opacity(isPlaying ? 1 : 0)
                .animation(.easeIn(duration: 0.35), value: isPlaying)
                .accessibilityIdentifier("guide.video")
                .accessibilityValue(Text(verbatim: "\(video.rawValue) \(session.language)"))
                .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification, object: session.item)) { _ in
                    ended()
                }
                .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.failedToPlayToEndTimeNotification, object: session.item)) { notification in
                    let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                    finish(.failed(GuideVideoPlayer.category(of: error)))
                }
            }

            if BuildChannel.showsTestInfo, let session {
                GuideVideoQualityLabel(item: session.item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 12)
                    .padding(.bottom, 8)
                    .allowsHitTesting(false)
            }

            if !isPlaying {
                // There (for tests and VoiceOver) from the start; seen only once it shows.
                ZStack {
                    Color.black.opacity(0.001)
                    GuideVideoLoader(video: video, progress: loadProgress)
                        .opacity(showsLoader ? 1 : 0)
                }
                .ignoresSafeArea()
                .transition(.opacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Preparing your guide"))
                .accessibilityValue(Text((loadProgress * 100).rounded(.down) / 100, format: .percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("guide.loading")
            }

            if isEnded || isStuck {
                Button {
                    finish(isEnded ? .completed : .failed("stalled"))
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.45), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.trailing, 12)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("guide.close")
            }
        }
        .animation(.easeOut(duration: 0.25), value: isEnded || isStuck)
        .animation(.easeInOut(duration: 0.3), value: showsLoader)
        .animation(.easeOut(duration: 0.3), value: isPlaying)
        .task { await start() }
        .onChange(of: scenePhase) { _, phase in
            guard let session, isPlaying, !isFinished, !isEnded else { return }
            if phase == .active {
                playStartedAt = Date()
                session.player.play()
            } else if session.player.rate > 0 || session.isSimulated {
                session.player.pause()
                if let started = playStartedAt {
                    playedBeforePause += Date().timeIntervalSince(started)
                }
                playStartedAt = nil
            }
        }
        .onDisappear {
            // Taken away by something else (never left playing in the background).
            if !isFinished {
                finish(isEnded ? .completed : .skipped, notify: false)
            }
        }
    }

    /// Waits for the video to be ready (up to Remote Config's timeout, three times that while it
    /// is still downloading on a slow connection), falls back to English once when the user's
    /// language has no video, then plays.
    private func start() async {
        var current = service.session(for: video, language: language)
        session = current
        let timeout = TimeInterval(RemoteSettings.current.videoPreloadTimeoutSeconds)
        var deadline = Date().addingTimeInterval(timeout)
        let loaderDelay = Date().addingTimeInterval(0.3)
        // The calculator video stands in for an ad: on a slow connection the ad shows instead.
        let giveUp = video == .calculator ? Date().addingTimeInterval(Self.calculatorWaitLimit) : .distantFuture
        while !isFinished {
            if !showsLoader, Date() > loaderDelay {
                showsLoader = true
            }
            guard let candidate = current else {
                finish(.failed("no_link"))
                return
            }
            switch candidate.state {
            case .ready:
                #if DEBUG
                // UI tests (`-NKGuideVideoSlowLoad YES`): a slow MP4 download, over 6 s.
                let simulated = Date().timeIntervalSince(loaderDelay)
                if candidate.isFile, UserDefaults.standard.bool(forKey: "NKGuideVideoSlowLoad"), simulated < 6 {
                    setProgress(simulated / 6 * 0.99)
                    try? await Task.sleep(for: .milliseconds(50))
                    continue
                }
                #endif
                // The first seconds loaded ahead (as the splash waits for), so it plays smoothly;
                // on a slow connection it waits for them as long as it is still downloading.
                let duration = candidate.durationSeconds
                let target = AppConfiguration.Splash.videoBufferTarget
                let needed = duration > 0 ? max(min(target, duration - 0.5), 0.5) : target
                var buffered = candidate.bufferedSeconds
                #if DEBUG
                // UI tests (`-NKGuideVideoSlowLoad YES`): a slow connection, the start loading over 6 s.
                if UserDefaults.standard.bool(forKey: "NKGuideVideoSlowLoad"), !candidate.isFile {
                    buffered = min(buffered, needed * Date().timeIntervalSince(loaderDelay) / 6)
                }
                #endif
                setProgress(0.1 + 0.9 * min(buffered / needed, 1))
                if buffered >= needed || Date() > deadline.addingTimeInterval(timeout * 2) {
                    setProgress(1)
                    play(candidate)
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            case .failed(let category):
                if let fallback = service.fallback(from: candidate) {
                    current = fallback
                    session = fallback
                    deadline = Date().addingTimeInterval(timeout)
                } else {
                    finish(.failed(category))
                    return
                }
            case .loading where candidate.isFile:
                // The MP4 downloading whole: the bar shows how much is on the phone (where the
                // splash's download has got to), and it waits as long as bytes keep coming in.
                var fraction = candidate.downloadFraction
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "NKGuideVideoSlowLoad") {
                    fraction = min(fraction, Date().timeIntervalSince(loaderDelay) / 6)
                }
                #endif
                setProgress(fraction * 0.99)
                if !candidate.isDownloading(within: timeout) || Date() > giveUp {
                    NSLog("GuideVideo: MP4 download stopped at %d%%", Int(fraction * 100))
                    candidate.fail(GuideVideoError.timeout)
                    finish(.failed("timeout"))
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            case .loading:
                // A slow connection that is still bringing the video in gets longer.
                let downloading = !candidate.item.loadedTimeRanges.isEmpty || candidate.item.status == .readyToPlay
                let limit = downloading ? deadline.addingTimeInterval(timeout * 2) : deadline
                if Date() > limit {
                    #if DEBUG
                    let events = candidate.item.errorLog()?.events ?? []
                    for event in events {
                        NSLog("GuideVideo: error log %@ %d %@", event.errorDomain, event.errorStatusCode, event.errorComment ?? "-")
                    }
                    NSLog("GuideVideo: timed out, status=%d buffered=%d likelyToKeepUp=%d", candidate.item.status.rawValue,
                          candidate.item.loadedTimeRanges.count, candidate.item.isPlaybackLikelyToKeepUp ? 1 : 0)
                    #endif
                    candidate.fail(GuideVideoError.timeout)
                    finish(.failed("timeout"))
                    return
                }
                // Before the first data: the bar creeps up to 10%.
                setProgress(min(0.1, Date().timeIntervalSince(loaderDelay) / timeout * 0.1 + 0.02))
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// Moves the loading bar forward (never back), gliding between updates. Before the loader
    /// is seen it jumps straight to where the download is (no run up from 0).
    private func setProgress(_ value: Double) {
        let shown = min(max(value, 0), 1)
        guard shown > loadProgress else { return }
        if showsLoader {
            withAnimation(.linear(duration: 0.2)) { loadProgress = shown }
        } else {
            loadProgress = shown
        }
    }

    private func play(_ session: GuideVideoPlayer.Session) {
        // The voiceover plays even with the ring switch off, like other video in apps.
        GuideVideoPlayer.activateAudio()
        session.player.isMuted = false
        AppAnalytics.videoStarted(video, language: session.language, loadingDuration: session.loadingDuration)
        if scenePhase == .active {
            playStartedAt = Date()
            session.player.play()
        }
        isPlaying = true
        if session.isSimulated {
            // Debug tests: the video's length passes (only while the app is open), then it ends.
            Task { @MainActor in
                #if DEBUG
                let speed = UserDefaults.standard.bool(forKey: "NKGuideVideoFastClock") ? 4.0 : 1.0
                #else
                let speed = 1.0
                #endif
                while !isFinished, !isEnded {
                    try? await Task.sleep(for: .milliseconds(250))
                    if playedSeconds * speed >= session.simulatedDuration {
                        ended()
                    }
                }
            }
        } else {
            watchForStall(session)
        }
    }

    /// Seconds played so far (not counting time in the background).
    private var playedSeconds: TimeInterval {
        playedBeforePause + (playStartedAt.map { Date().timeIntervalSince($0) } ?? 0)
    }

    /// The end: the last picture stays, with the X.
    private func ended() {
        guard !isEnded, !isFinished else { return }
        playedBeforePause = playedSeconds
        playStartedAt = nil
        isEnded = true
    }

    /// The X also shows when the picture hasn't moved for a while with the app open (the
    /// network dropped partway), so the user can always go on.
    private func watchForStall(_ session: GuideVideoPlayer.Session) {
        Task { @MainActor in
            var lastTime = session.player.currentTime().seconds
            var stillFor: TimeInterval = 0
            while !isFinished, !isEnded, !isStuck {
                try? await Task.sleep(for: .seconds(1))
                guard scenePhase == .active else { continue }
                let time = session.player.currentTime().seconds
                stillFor = time > lastTime ? 0 : stillFor + 1
                lastTime = time
                if stillFor >= Self.stallLimit {
                    isStuck = true
                }
            }
        }
    }

    private static let stallLimit: TimeInterval = 10
    private static let calculatorWaitLimit: TimeInterval = 30

    private func finish(_ outcome: GuideVideoPlayer.Outcome, notify: Bool = true) {
        guard !isFinished else { return }
        isFinished = true
        let played = playedSeconds
        if let session {
            service.finish(session, outcome: outcome, playedSeconds: played)
        } else if case .failed(let category) = outcome {
            AppAnalytics.videoFailed(video, language: video.language(for: language), category: category)
        }
        if notify {
            onFinish(outcome)
        }
    }
}

/// The player's picture: fills a phone screen (the video is portrait, about the same shape, so
/// only a sliver is cut), and fits other shapes (iPad, landscape) so nothing is cut off.
private struct GuideVideoLayer: UIViewRepresentable {
    let player: AVPlayer
    let viewport: CGSize

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        let ratio = viewport.height / max(viewport.width, 1)
        view.playerLayer.videoGravity = (1.9...2.35).contains(ratio) ? .resizeAspectFill : .resizeAspect
    }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// Testers only (debug and TestFlight builds, never the App Store): the quality playing now,
/// such as "720p · 2.8 Mbps", in small text at the bottom.
private struct GuideVideoQualityLabel: View {
    let item: AVPlayerItem
    @State private var text = "…"

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(.black.opacity(0.5), in: Capsule())
            .accessibilityIdentifier("guide.quality")
            .task {
                while !Task.isCancelled {
                    text = Self.describe(item)
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private static func describe(_ item: AVPlayerItem) -> String {
        let size = item.presentationSize
        let lines = Int(min(size.width, size.height).rounded())
        let resolution = lines > 0 ? "\(lines)p" : "loading"
        guard let bitrate = item.accessLog()?.events.last?.indicatedBitrate, bitrate > 0 else { return resolution }
        return resolution + String(format: " · %.1f Mbps", bitrate / 1_000_000)
    }
}

/// The guide video's loading screen, in the splash's look: the app icon, a title, what the
/// video is about, and a small bar with the share of the start that has loaded.
private struct GuideVideoLoader: View {
    let video: GuideVideo
    let progress: Double

    var body: some View {
        VStack(spacing: 0) {
            AppLogo(size: Layout.logo, cornerRadius: Layout.logoRadius)
                .shadow(color: AppColor.primary.opacity(0.35), radius: 20, y: 10)
            Text("Preparing your guide")
                .textStyle(.rewardTitle)
                .foregroundStyle(AppColor.textPrimary)
                .padding(.top, AppSpacing.s24)
            Text(subtitle)
                .textStyle(.rewardBody)
                .foregroundStyle(AppColor.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.top, AppSpacing.s8)
                .padding(.horizontal, AppSpacing.s32)
            Capsule()
                .fill(AppColor.progressTrack)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(LinearGradient(colors: [AppColor.primary, AppColor.highlight], startPoint: .leading, endPoint: .trailing))
                            .frame(width: proxy.size.width * min(max(progress, 0), 1))
                            // Fills from the reading side (right to left in Arabic and Urdu).
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .clipShape(Capsule())
                .frame(width: Layout.barWidth, height: AppSize.progressBarHeight)
                .padding(.top, AppSpacing.s24)
            // Whole percents counted down (never 100% before it is done).
            Text((progress * 100).rounded(.down) / 100, format: .percent.precision(.fractionLength(0)))
                .textStyle(.captionEmphasized)
                .foregroundStyle(AppColor.highlight)
                .monospacedDigit()
                .contentTransition(.identity)
                .padding(.top, AppSpacing.s10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { SplashBackground() }
    }

    private var subtitle: LocalizedStringKey {
        switch video {
        case .onboarding: "A short video on how to set up Neural Key"
        case .afterSetup: "A short video on how to use Neural Key"
        case .calculator: "A short video on the calculator in Neural Key"
        }
    }

    private enum Layout {
        static let logo: CGFloat = 84.scaled
        static let logoRadius: CGFloat = 19.scaled
        static let barWidth: CGFloat = 170.scaled
    }
}
