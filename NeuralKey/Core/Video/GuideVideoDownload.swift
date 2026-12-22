import CryptoKit
import Foundation

/// Downloads a guide video that is one MP4 file (not HLS) whole, to Caches, so it plays from
/// the phone with no waiting once it is there. One download per link: the splash starts it,
/// the video screen shows how far it has come (`fraction`), and a file kept from an earlier
/// launch is used at once.
///
/// - A dropped connection carries on where it stopped (up to `maxAttempts` tries).
/// - `lastProgressAt` tells a slow download (still bringing bytes in) from a dead one.
/// - The file is deleted once the video has been shown (`remove`).
@MainActor
final class GuideVideoDownload {
    enum State: Equatable {
        case downloading
        case done
        case failed(String)
    }

    let remoteURL: URL
    let localURL: URL
    private(set) var state: State = .downloading
    /// When bytes last came in (or the download started).
    private(set) var lastProgressAt = Date()
    private(set) var startedAt = Date()
    private(set) var finishedAt: Date?
    private(set) var error: Error?

    private var task: URLSessionDownloadTask?
    private var attempts = 0
    private var lastReceived: Int64 = 0
    private var completions: [@MainActor (GuideVideoDownload) -> Void] = []
    private static let maxAttempts = 4
    private static var downloads: [URL: GuideVideoDownload] = [:]

    /// The session's own queue for the completion handlers (the file is moved there, before
    /// URLSession deletes it).
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// MP4 (or MOV, M4V) links download whole; others (HLS playlists) stream.
    nonisolated static func isFile(_ url: URL) -> Bool {
        ["mp4", "m4v", "mov"].contains(url.pathExtension.lowercased())
    }

    /// The download of this link (started, or joined when it is already going).
    static func start(_ url: URL, completion: @escaping @MainActor (GuideVideoDownload) -> Void) -> GuideVideoDownload {
        let download: GuideVideoDownload
        if let existing = downloads[url], !existing.isFailed {
            download = existing
        } else {
            download = GuideVideoDownload(url: url)
            downloads[url] = download
            download.begin()
        }
        if download.state == .downloading {
            download.completions.append(completion)
        } else {
            completion(download)
        }
        return download
    }

    /// The downloaded file is no longer needed (the video was shown).
    static func remove(_ url: URL) {
        let download = downloads.removeValue(forKey: url)
        download?.task?.cancel()
        try? FileManager.default.removeItem(at: localURL(for: url))
    }

    /// Stops a download nobody waits for any more (the user's language changed to another link).
    static func cancel(_ url: URL) {
        guard let download = downloads[url], download.state == .downloading else { return }
        download.task?.cancel()
        downloads.removeValue(forKey: url)
    }

    private init(url: URL) {
        remoteURL = url
        localURL = Self.localURL(for: url)
    }

    /// Caches/GuideVideos/<hash of the link>.mp4 (a new `video_version` is a new file).
    nonisolated static func localURL(for url: URL) -> URL {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GuideVideos", isDirectory: true)
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent("\(hash).\(url.pathExtension.lowercased())")
    }

    var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    /// 0…1 of the file downloaded.
    var fraction: Double {
        switch state {
        case .done: return 1
        case .failed: return 0
        case .downloading:
            guard let task else { return 0 }
            let expected = task.countOfBytesExpectedToReceive
            if totalBytes == 0, expected > 0 {
                totalBytes = expected
            }
            // A download that carried on may count from where it stopped or from 0.
            let offset = expected > 0 && expected < totalBytes ? totalBytes - expected : 0
            let received = task.countOfBytesReceived + offset
            let total = totalBytes
            if received != lastReceived {
                lastReceived = received
                lastProgressAt = Date()
            }
            return total > 0 ? min(Double(received) / Double(total), 0.999) : 0
        }
    }

    /// The whole file's size, from the first response.
    private var totalBytes: Int64 = 0

    private func begin() {
        if FileManager.default.fileExists(atPath: localURL.path) {
            // Downloaded in an earlier launch and not shown yet.
            AdDebugLog.note("GuideVideo", "MP4 already on the phone \(remoteURL.lastPathComponent.removingPercentEncoding ?? "")")
            finish(.done)
            return
        }
        startedAt = Date()
        resume(with: nil)
    }

    private func resume(with resumeData: Data?) {
        attempts += 1
        lastProgressAt = Date()
        let destination = localURL
        let handler: @Sendable (URL?, URLResponse?, Error?) -> Void = { [weak self] temporary, response, error in
            // Moved here: the temporary file is gone once this returns.
            var moveError: Error?
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            var bytes: Int64 = 0
            if let temporary, error == nil, (200..<300).contains(status) {
                do {
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    bytes = (try? FileManager.default.attributesOfItem(atPath: destination.path)[.size] as? Int64) ?? 0
                } catch {
                    moveError = error
                }
            }
            let resume = (error as NSError?)?.userInfo[NSURLSessionDownloadTaskResumeData] as? Data
            Task { @MainActor in
                self?.completed(status: status, error: error ?? moveError, resumeData: resume, bytes: bytes)
            }
        }
        if let resumeData {
            task = Self.session.downloadTask(withResumeData: resumeData, completionHandler: handler)
        } else {
            var request = URLRequest(url: remoteURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            task = Self.session.downloadTask(with: request, completionHandler: handler)
        }
        task?.priority = URLSessionTask.highPriority
        task?.resume()
    }

    private func completed(status: Int, error: Error?, resumeData: Data?, bytes: Int64) {
        guard state == .downloading else { return }
        if let error {
            if (error as NSError).code == NSURLErrorCancelled, resumeData == nil {
                return
            }
            if attempts < Self.maxAttempts {
                #if DEBUG
                NSLog("GuideVideo: MP4 download dropped (%@), trying again %@", (error as NSError).domain, resumeData == nil ? "from the start" : "where it stopped")
                #endif
                resume(with: resumeData)
                return
            }
            self.error = error
            finish(.failed(GuideVideoPlayer.category(of: error)))
            return
        }
        guard (200..<300).contains(status) else {
            self.error = GuideVideoError.http(status)
            finish(.failed(status == 403 || status == 404 ? "http_\(status)" : "http_other"))
            return
        }
        let seconds = Date().timeIntervalSince(startedAt)
        // The file's name (not its link) and how long it took.
        let name = remoteURL.lastPathComponent.removingPercentEncoding ?? remoteURL.lastPathComponent
        AdDebugLog.note("GuideVideo", String(format: "MP4 downloaded %@ %.1f MB in %.1f s (%.1f Mbps)", name, Double(bytes) / 1_000_000, seconds,
                                             seconds > 0 ? Double(bytes) * 8 / 1_000_000 / seconds : 0))
        finish(.done)
    }

    private func finish(_ state: State) {
        self.state = state
        finishedAt = Date()
        if case .failed = state {
            Self.downloads.removeValue(forKey: remoteURL)
        }
        let waiting = completions
        completions = []
        waiting.forEach { $0(self) }
    }
}
