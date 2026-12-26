import AVFoundation
import Foundation
import Observation

/// Prepares and plays the guide videos with one AVPlayer per video, from the preload (during
/// the splash, or before Home's video) to the screen, so nothing downloads twice.
///
/// - Preloading loads the playlists and the first few seconds only (`preloadBuffer`), muted and
///   paused; only the video the user is due to see, in their language.
/// - A new language (picked on the language screen) drops the old preparation and starts again.
/// - A missing video (HTTP 403 or 404, or a bad playlist) falls back once to English.
/// - An MP4 link (not a playlist) downloads whole first (`GuideVideoDownload`) and plays from
///   the phone; one link for every language is loaded once, whatever language is picked.
/// - Released as soon as it is finished, skipped or failed.
@MainActor
@Observable
final class GuideVideoPlayer {
    static let shared = GuideVideoPlayer()

    /// One video in one language: its player, and how far it has loaded.
    @MainActor
    @Observable
    final class Session {
        enum State: Equatable {
            case loading
            case ready
            case failed(String)
        }

        let video: GuideVideo
        let language: String
        /// The link it loads (with `video_version`).
        let remoteURL: URL
        /// An MP4 that downloads whole before it plays (else HLS, streamed).
        let isFile: Bool
        /// The MP4's download (nil for HLS).
        @ObservationIgnored private(set) var download: GuideVideoDownload?
        let player: AVPlayer
        /// The player's item (an MP4's is made again once its file is on the phone).
        private(set) var item: AVPlayerItem
        private(set) var state: State = .loading
        let createdAt = Date()
        @ObservationIgnored fileprivate(set) var readyAt: Date?
        @ObservationIgnored fileprivate var error: Error?
        /// The language whose video was missing, when this is the English one instead.
        @ObservationIgnored fileprivate(set) var fallbackFrom: String?
        private let loader: HLSPlaylistLoader
        /// Debug tests only: no playback (see init); the video's length in seconds.
        let isSimulated: Bool
        @ObservationIgnored private(set) var simulatedDuration: Double = 0
        /// The downloaded MP4's length, read from the file.
        @ObservationIgnored private var fileDuration: Double = 0
        @ObservationIgnored private var statusObservation: NSKeyValueObservation?

        fileprivate init(video: GuideVideo, language: String, url: URL, preloads: Bool) {
            self.video = video
            self.language = language
            remoteURL = url
            isFile = GuideVideoDownload.isFile(url)
            loader = HLSPlaylistLoader()
            let asset: AVURLAsset
            let playerItem: AVPlayerItem
            if isFile {
                // The downloaded file; the item joins the player once it is there.
                asset = AVURLAsset(url: GuideVideoDownload.localURL(for: url))
                playerItem = AVPlayerItem(asset: asset, automaticallyLoadedAssetKeys: [])
            } else {
                asset = AVURLAsset(url: HLSPlaylistLoader.assetURL(for: url))
                asset.resourceLoader.setDelegate(loader, queue: loader.queue)
                playerItem = AVPlayerItem(asset: asset)
            }
            item = playerItem
            // A preload fetches the first seconds only; playing lets AVPlayer decide.
            playerItem.preferredForwardBufferDuration = preloads ? GuideVideoPlayer.preloadBuffer : 0
            // Starts on the playlist's first quality (720p, the only one kept) instead of working up to it.
            playerItem.startsOnFirstEligibleVariant = true
            #if DEBUG
            isSimulated = UserDefaults.standard.bool(forKey: "NKGuideVideoNoPlayback")
            #else
            isSimulated = false
            #endif
            if isSimulated {
                // Tests on a build Mac, whose simulator has no working sound (any video with
                // sound freezes there): the same playlists load (through the same loader), the
                // picture stays black and the video's length passes on a clock.
                player = AVPlayer()
                if isFile {
                    startDownload { [weak self] in
                        do {
                            let (playable, duration) = try await asset.load(.isPlayable, .duration)
                            guard let self else { return }
                            self.simulatedDuration = duration.seconds
                            playable ? self.statusChanged(.readyToPlay, error: nil) : self.fail(GuideVideoError.badPlaylist)
                        } catch {
                            self?.fail(error)
                        }
                    }
                    return
                }
                Task { @MainActor [weak self] in
                    do {
                        let (playable, duration) = try await asset.load(.isPlayable, .duration)
                        guard let self else { return }
                        self.simulatedDuration = duration.seconds
                        if playable {
                            self.statusChanged(.readyToPlay, error: nil)
                        } else {
                            self.fail(GuideVideoError.badPlaylist)
                        }
                    } catch {
                        self?.fail(error)
                    }
                }
                return
            }
            player = isFile ? AVPlayer() : AVPlayer(playerItem: playerItem)
            player.isMuted = true
            player.automaticallyWaitsToMinimizeStalling = true
            player.preventsDisplaySleepDuringVideoPlayback = true
            observeStatus(of: playerItem)
            #if DEBUG
            errorLogObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.newErrorLogEntryNotification, object: playerItem, queue: nil
            ) { notification in
                guard let event = (notification.object as? AVPlayerItem)?.errorLog()?.events.last else { return }
                NSLog("GuideVideo: error log %@ %d %@", event.errorDomain, event.errorStatusCode, event.errorComment ?? "-")
            }
            #endif
            if isFile {
                startDownload { [weak self] in
                    guard let self else { return }
                    // A fresh asset now that the file exists (one made before it opens nothing).
                    let fileAsset = AVURLAsset(url: GuideVideoDownload.localURL(for: self.remoteURL))
                    let fileItem = AVPlayerItem(asset: fileAsset)
                    self.item = fileItem
                    self.observeStatus(of: fileItem)
                    self.player.replaceCurrentItem(with: fileItem)
                    #if DEBUG
                    NSLog("GuideVideo: playing the downloaded MP4 from the phone")
                    #endif
                    // The whole file is here: ready as soon as it reads as playable (not only
                    // when the item's status says so).
                    do {
                        let (playable, duration) = try await fileAsset.load(.isPlayable, .duration)
                        self.fileDuration = duration.seconds
                        playable ? self.statusChanged(.readyToPlay, error: nil) : self.fail(GuideVideoError.badPlaylist)
                    } catch {
                        self.fail(error)
                    }
                }
            }
        }

        private func observeStatus(of item: AVPlayerItem) {
            statusObservation?.invalidate()
            statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                let status = item.status
                let error = item.error
                #if DEBUG
                let nsError = error as NSError?
                NSLog("GuideVideo: item status=%d error=%@ %d", status.rawValue, nsError?.domain ?? "-", nsError?.code ?? 0)
                #endif
                Task { @MainActor in self?.statusChanged(status, error: error) }
            }
        }

        /// Downloads the MP4 (or joins its download), then `downloaded` (fails with it).
        private func startDownload(_ downloaded: @escaping @MainActor () async -> Void) {
            download = GuideVideoDownload.start(remoteURL) { [weak self] download in
                guard let self, self.state == .loading else { return }
                if case .failed = download.state {
                    self.fail(download.error ?? GuideVideoError.http(0))
                } else {
                    Task { @MainActor in await downloaded() }
                }
            }
        }

        /// 0…1 of the MP4 downloaded (1 for HLS once it is ready).
        var downloadFraction: Double {
            if let download { return download.fraction }
            return state == .ready ? 1 : 0
        }

        /// Still coming: the MP4's last bytes arrived within `seconds`, or it is all there and
        /// the player is opening it.
        func isDownloading(within seconds: TimeInterval) -> Bool {
            guard let download else { return false }
            switch download.state {
            case .done:
                // All there: the player gets `seconds` to open it.
                return Date().timeIntervalSince(download.finishedAt ?? Date()) < seconds
            case .failed: return false
            case .downloading:
                _ = download.fraction
                return Date().timeIntervalSince(download.lastProgressAt) < seconds
            }
        }

        #if DEBUG
        @ObservationIgnored private var errorLogObserver: NSObjectProtocol?
        #endif

        private func statusChanged(_ status: AVPlayerItem.Status, error: Error?) {
            guard state == .loading else { return }

            switch status {
            case .readyToPlay:
                readyAt = Date()
                state = .ready
                // (Preroll throws unless the player itself is ready: an MP4 can be marked ready
                // from its file first.)
                if !isSimulated, player.rate == 0, player.status == .readyToPlay, item.status == .readyToPlay {
                    // Fill the first seconds while it waits to be shown.
                    player.preroll(atRate: 1)
                }
            case .failed:
                fail(error)
            default:
                break
            }
        }

        func fail(_ error: Error?) {
            guard !isFailed else { return }
            self.error = error
            state = .failed(GuideVideoPlayer.category(of: error))
        }

        var isFailed: Bool {
            if case .failed = state { return true }
            return false
        }

        /// Seconds of video downloaded ahead from the start (the whole length in the debug test
        /// mode, once ready).
        var bufferedSeconds: Double {
            if isSimulated { return state == .ready ? simulatedDuration : 0 }
            // The whole MP4 is on the phone: all of it.
            if isFile { return state == .ready ? .infinity : 0 }
            return item.loadedTimeRanges
                .map(\.timeRangeValue)
                .filter { $0.start.seconds <= 0.5 }
                .map { $0.end.seconds }
                .max() ?? 0
        }

        /// The video's length in seconds (0 until known).
        var durationSeconds: Double {
            if isSimulated { return simulatedDuration }
            if isFile, fileDuration > 0, fileDuration.isFinite { return fileDuration }
            let seconds = item.duration.seconds
            return seconds.isFinite ? seconds : 0
        }

        /// Seconds from creating the player to ready (or to now).
        var loadingDuration: Double {
            (readyAt ?? Date()).timeIntervalSince(createdAt)
        }

        fileprivate func tearDown() {
            #if DEBUG
            if let errorLogObserver { NotificationCenter.default.removeObserver(errorLogObserver) }
            #endif
            #if DEBUG
            NSLog("GuideVideo: released %@ %@", video.rawValue, language)
            #endif
            statusObservation?.invalidate()
            statusObservation = nil
            if isFile, download?.state == .downloading {
                // Not wanted any more (another language's link).
                GuideVideoDownload.cancel(remoteURL)
            }
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
    }

    enum Outcome {
        case completed
        case skipped
        case failed(String)
    }

    /// Seconds a preload buffers ahead (five two-second segments, in the top quality).
    static let preloadBuffer: TimeInterval = 10

    /// Each video's player (the onboarding one and Home's can load at the same time).
    @ObservationIgnored private var sessions: [GuideVideo: Session] = [:]
    @ObservationIgnored private var didPreloadAtLaunch = false

    private init() {}

    /// The splash's preload of the onboarding video: once per launch (SwiftUI may make the
    /// router, which asks for it, more than once).
    func preloadAtLaunch(language: AppLanguage) {
        guard !didPreloadAtLaunch else { return }
        didPreloadAtLaunch = true
        // Not while SwiftUI is building the views: right after.
        Task { @MainActor in self.preload(.onboarding, language: language) }
    }

    /// Starts loading a video the user is due to see, in their language (once; again only
    /// when the language changes). Nothing when preloading is off in Remote Config.
    func preload(_ video: GuideVideo, language appLanguage: AppLanguage) {
        guard video.isDue, RemoteSettings.current.videoPreloadEnabled else { return }
        // One download at a time: Home's video waits for the onboarding MP4 to finish (it
        // starts by itself then).
        if video == .afterSetup, let onboarding = sessions[.onboarding], onboarding.isFile,
           onboarding.download?.state == .downloading {
            return
        }
        let language = video.language(for: appLanguage)
        // Already loading, loaded, failed or fallen back to English for this language: kept
        // (a failed one is not tried again and again).
        // Kept when it loads the same link (Remote Config may have brought a new one since: a
        // first launch starts on the built-in link before the values arrive).
        if let session = sessions[video], session.fallbackFrom == language || session.remoteURL == video.url(language: language) {
            return
        }
        _ = start(video, language: language, preloads: true)
    }

    /// The calculator video downloads in the background once the rewrites run low, so Get More
    /// can show it at once. Safe to call often: it loads once.
    func preloadCalculatorIfRunningLow() {
        guard RewriteBalance.isRunningLow else { return }
        preload(.calculator, language: LanguageStore().selectedLanguage)
    }

    /// The splash's wait (a new user's first launch): true once the onboarding video has
    /// loaded enough to play smoothly from the start (`target` seconds, or all of it), or
    /// can't load; also true when nothing is loading.
    func isOnboardingPreloaded(target: Double) -> Bool {
        guard let session = sessions[.onboarding] else { return true }
        switch session.state {
        case .failed:
            return true
        case .loading:
            return false
        case .ready:
            let duration = session.durationSeconds
            let needed = duration > 0 ? min(target, duration - 0.5) : target
            return session.bufferedSeconds >= needed
        }
    }

    /// The player for the screen: the preloaded one when it fits, else a new one.
    func session(for video: GuideVideo, language appLanguage: AppLanguage) -> Session? {
        let language = video.language(for: appLanguage)
        if let session = sessions[video], session.fallbackFrom == language
            || session.remoteURL == video.url(language: language), !session.isFailed {
            session.item.preferredForwardBufferDuration = 0
            #if DEBUG
            NSLog("GuideVideo: the screen plays the preloaded %@ %@", video.rawValue, session.language)
            #endif
            return session
        }
        return start(video, language: language, preloads: false)
    }

    /// After a failure: the English video, when the user's one is missing (once).
    func fallback(from failed: Session) -> Session? {
        let fallback = failed.video.fallbackLanguage
        guard failed.language != fallback, case .failed(let category) = failed.state,
              ["http_403", "http_404", "bad_playlist", "media"].contains(category) else { return nil }
        AppAnalytics.videoFallbackUsed(failed.video, from: failed.language, to: fallback)
        let session = start(failed.video, language: fallback, preloads: false)
        session?.fallbackFrom = failed.language
        return session
    }

    /// Drops a preparation that is no longer wanted (not shown on screen).
    func cancel(_ video: GuideVideo) {
        release(video)
    }

    /// The video is over: counted, marked shown and released.
    func finish(_ session: Session, outcome: Outcome, playedSeconds: Double) {
        switch outcome {
        case .completed:
            AppAnalytics.videoCompleted(session.video, language: session.language, playbackDuration: playedSeconds)
        case .skipped:
            AppAnalytics.videoSkipped(session.video, language: session.language, playbackDuration: playedSeconds)
        case .failed(let category):
            AppAnalytics.videoFailed(session.video, language: session.language, category: category)
        }
        if sessions[session.video] === session {
            release(session.video)
        } else {
            session.tearDown()
        }
        if session.isFile {
            // Shown once: the downloaded file is no longer needed.
            GuideVideoDownload.remove(session.remoteURL)
        }
        Self.deactivateAudio()
    }

    private func start(_ video: GuideVideo, language: String, preloads: Bool) -> Session? {
        release(video)
        guard let url = video.url(language: language) else {
            AppAnalytics.videoFailed(video, language: language, category: "no_link")
            return nil
        }
        let session = Session(video: video, language: language, url: url, preloads: preloads)
        sessions[video] = session
        if video == .onboarding, session.isFile {
            // Downloaded: Home's video starts downloading right after.
            _ = GuideVideoDownload.start(url) { [weak self] download in
                guard download.state == .done else { return }
                self?.preload(.afterSetup, language: LanguageStore().selectedLanguage)
            }
        }
        if preloads {
            AppAnalytics.videoPreloadStarted(video, language: language)
            watchPreload(session)
        }
        return session
    }

    /// Counts how long the preload took (or that it failed), without holding it.
    private func watchPreload(_ session: Session) {
        Task { @MainActor [weak session] in
            let deadline = Date().addingTimeInterval(TimeInterval(RemoteSettings.current.videoPreloadTimeoutSeconds) * 3)
            while let session, session.state == .loading, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard let session else { return }
            if session.state == .ready {
                AppAnalytics.videoPreloadReady(session.video, language: session.language, loadingDuration: session.loadingDuration)
            }
        }
    }

    private func release(_ video: GuideVideo) {
        sessions.removeValue(forKey: video)?.tearDown()
    }

    // MARK: Sound

    /// Audio session changes can take a moment (the audio hardware answers): never on the main thread.
    private static let audioQueue = DispatchQueue(label: "com.neuralkey.guide-video-audio")

    /// The voiceover plays even with the ring switch off, like other video in apps.
    static func activateAudio() {
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
        }
    }

    /// Other apps' sound (music) comes back.
    static func deactivateAudio() {
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// A short, URL-free name for what went wrong (Analytics).
    nonisolated static func category(of error: Error?) -> String {
        guard let error = error as NSError? else { return "unknown" }
        if error.domain == GuideVideoError.domain {
            return switch error.code {
            case 403, 404: "http_\(error.code)"
            case 1: "bad_playlist"
            case 2: "no_link"
            case 3: "timeout"
            default: "http_other"
            }
        }
        // AVFoundation wraps the loader's error: look underneath.
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? Error {
            let inner = category(of: underlying)
            if inner != "unknown", inner != "media" { return inner }
        }
        if error.domain == NSURLErrorDomain {
            switch error.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
                return "offline"
            case NSURLErrorTimedOut:
                return "timeout"
            case NSURLErrorFileDoesNotExist, NSURLErrorResourceUnavailable:
                return "http_404"
            case NSURLErrorNoPermissionsToReadFile, NSURLErrorUserAuthenticationRequired:
                return "http_403"
            default:
                return "network"
            }
        }
        if error.domain == "CoreMediaErrorDomain", error.code == -12938 { return "http_404" }
        if error.domain == "CoreMediaErrorDomain", error.code == -12660 { return "http_403" }
        return "media"
    }
}
