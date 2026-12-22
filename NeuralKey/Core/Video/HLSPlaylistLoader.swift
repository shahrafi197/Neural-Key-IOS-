import AVFoundation
import Foundation

/// Lets AVPlayer stream HLS from Firebase Storage's download links.
///
/// A Firebase link names the whole file in one encoded piece
/// (`…/o/videos%2F…%2Fen%2Fmaster.m3u8?alt=media`), so the playlists' relative paths
/// (`720p/index.m3u8`, `seg00.ts`, `subtitles/index.m3u8`) would point at the wrong place. The
/// playlists go through this loader instead (a custom scheme): it downloads each one and writes
/// every path in it as a full Firebase link. Segments and subtitle files then stream straight
/// from Firebase; only the small playlists pass through here.
///
/// The master playlist keeps only its 720p quality, so the videos always play sharp (a slow
/// connection waits for it rather than dropping to 480p or 360p) yet load quickly enough.
///
/// Other links (a CDN, Cloud Storage's own links) play as they are, without this loader.
final class HLSPlaylistLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    static let scheme = "nkhls"
    private static let firebaseHost = "firebasestorage.googleapis.com"

    let queue = DispatchQueue(label: "com.neuralkey.hls-playlists")
    private let session: URLSession
    private var tasks: [ObjectIdentifier: URLSessionDataTask] = [:]

    override init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
        super.init()
    }

    deinit {
        session.invalidateAndCancel()
    }

    /// The link to give AVPlayer: Firebase links through this loader, others unchanged.
    static func assetURL(for url: URL) -> URL {
        guard url.host == firebaseHost, url.path(percentEncoded: true).contains("/o/"),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.scheme = scheme
        return parts.url ?? url
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard let url = loadingRequest.request.url, url.scheme == Self.scheme,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        parts.scheme = "https"
        guard let httpsURL = parts.url else { return false }
        let key = ObjectIdentifier(loadingRequest)
        let task = session.dataTask(with: httpsURL) { [weak self] data, response, error in
            guard let self else { return }
            self.queue.async {
                self.tasks[key] = nil
                guard !loadingRequest.isCancelled, !loadingRequest.isFinished else { return }
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if let error {
                    loadingRequest.finishLoading(with: error)
                } else if status != 200 {
                    loadingRequest.finishLoading(with: GuideVideoError.http(status))
                } else if let data, let text = String(data: data, encoding: .utf8),
                          let rewritten = Self.rewrite(playlist: Self.lockedVariantOnly(text), at: httpsURL).data(using: .utf8) {
                    loadingRequest.contentInformationRequest?.contentType = "public.m3u-playlist"
                    loadingRequest.contentInformationRequest?.contentLength = Int64(rewritten.count)
                    loadingRequest.contentInformationRequest?.isByteRangeAccessSupported = false
                    loadingRequest.dataRequest?.respond(with: rewritten)
                    loadingRequest.finishLoading()
                } else {
                    loadingRequest.finishLoading(with: GuideVideoError.badPlaylist)
                }
            }
        }
        tasks[key] = task
        task.resume()
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        tasks.removeValue(forKey: ObjectIdentifier(loadingRequest))?.cancel()
    }

    // MARK: Playlists

    /// The quality the videos are locked to (the short side of the picture).
    static let lockedResolution = 720

    /// A master playlist with only one variant: the highest up to 720p (the lowest if all are
    /// above it); subtitles and other lines stay. Any other playlist is unchanged.
    static func lockedVariantOnly(_ playlist: String) -> String {
        let lines = playlist.components(separatedBy: "\n")
        let variants = lines.indices.filter { lines[$0].hasPrefix("#EXT-X-STREAM-INF") }
        guard variants.count > 1 else { return playlist }
        func attribute(_ name: String, in line: String) -> String? {
            guard let range = line.range(of: name + "=") else { return nil }
            return String(line[range.upperBound...].prefix { $0 != "," })
        }
        func rank(_ index: Int) -> (Int, Int) {
            let line = lines[index]
            let size = attribute("RESOLUTION", in: line)?.split(separator: "x").compactMap { Int($0) } ?? []
            let shortSide = size.min() ?? 0
            return (shortSide, Int(attribute("BANDWIDTH", in: line) ?? "") ?? 0)
        }
        let allowed = variants.filter { rank($0).0 <= lockedResolution }
        guard let best = allowed.max(by: { rank($0) < rank($1) }) ?? variants.min(by: { rank($0) < rank($1) })
        else { return playlist }
        var dropped = Set<Int>()
        for index in variants where index != best {
            dropped.insert(index)
            // The variant's playlist path: the next line that is not a tag.
            if let path = lines[(index + 1)...].firstIndex(where: { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                dropped.insert(path)
            }
        }
        NSLog("GuideVideo: master playlist locked to %@", attribute("RESOLUTION", in: lines[best]) ?? "?")
        return lines.indices.filter { !dropped.contains($0) }.map { lines[$0] }.joined(separator: "\n")
    }

    /// The playlist with every path in it (lines and URI="…" attributes) as a full Firebase
    /// link: playlists through this loader, everything else straight from Firebase.
    static func rewrite(playlist: String, at url: URL) -> String {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let range = parts.percentEncodedPath.range(of: "/o/") else { return playlist }
        let prefix = String(parts.percentEncodedPath[..<range.upperBound])
        let object = String(parts.percentEncodedPath[range.upperBound...]).removingPercentEncoding ?? ""
        let folder = object.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
        let query = parts.percentEncodedQuery

        func link(for path: String) -> String {
            if path.contains("://") { return path }
            let target = resolve(path, in: folder)
            var link = URLComponents()
            link.scheme = target.hasSuffix(".m3u8") ? scheme : "https"
            link.host = parts.host
            link.percentEncodedPath = prefix + encode(target)
            link.percentEncodedQuery = query
            return link.string ?? path
        }

        return playlist.components(separatedBy: "\n").map { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return line }
            if !trimmed.hasPrefix("#") { return link(for: trimmed) }
            guard let start = trimmed.range(of: "URI=\""),
                  let end = trimmed[start.upperBound...].firstIndex(of: "\"") else { return line }
            let path = String(trimmed[start.upperBound..<end])
            return trimmed.replacingCharacters(in: start.upperBound..<end, with: link(for: path))
        }.joined(separator: "\n")
    }

    /// A relative path from a folder ("../", "./" and a leading "/" handled).
    static func resolve(_ path: String, in folder: String) -> String {
        var components = path.hasPrefix("/") ? [] : folder.split(separator: "/").map(String.init)
        for piece in path.split(separator: "/") {
            switch piece {
            case ".": continue
            case "..": if !components.isEmpty { components.removeLast() }
            default: components.append(String(piece))
            }
        }
        return components.joined(separator: "/")
    }

    /// A storage object's name as one path piece (every "/" encoded too).
    static func encode(_ object: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return object.addingPercentEncoding(withAllowedCharacters: allowed) ?? object
    }
}

/// Why a guide video could not play. An NSError domain of its own, so it is still recognised
/// after AVFoundation passes it on (as the underlying error of its own).
enum GuideVideoError: CustomNSError, Sendable {
    case http(Int)
    case badPlaylist
    case noLink
    case timeout

    static let domain = "NKGuideVideo"
    static var errorDomain: String { domain }

    var errorCode: Int {
        switch self {
        case .http(let status): status
        case .badPlaylist: 1
        case .noLink: 2
        case .timeout: 3
        }
    }
}
