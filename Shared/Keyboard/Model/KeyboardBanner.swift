import Foundation

/// The notice chip in the system keyboard's toolbar (`KeyboardNoticeChip`), from Remote Config.
/// One shows at a time, in this order:
/// 1. a forced update (`is_force_update` and `latest_version_code` above this build);
/// 2. "N rewrites left" with Refill, when fewer than `minimum_rewrite` are left (the count follows
///    the balance live as Improve and Translate spend it);
/// 3. an ordinary update ("Update"), once the rewrites are above the minimum again.
enum KeyboardBanner: Equatable {
    case update
    case lowRewrites(Int)

    static var current: KeyboardBanner? {
        resolve(settings: RemoteSettings.current, build: AppVersion.code,
                balance: RewriteBalance.current, isUnlimited: RewriteBalance.isUnlimited)
    }

    static func resolve(settings: RemoteSettings, build: Int, balance: Int, isUnlimited: Bool) -> KeyboardBanner? {
        let hasUpdate = settings.latestVersionCode > build
        if hasUpdate, settings.isForceUpdate {
            return .update
        }
        if !isUnlimited, balance < settings.minimumRewrite {
            return .lowRewrites(balance)
        }
        return hasUpdate ? .update : nil
    }

    /// One line for the logs: what the keyboard read and what it shows (no keys or ids).
    static var diagnostics: String {
        let settings = RemoteSettings.current
        let fetched = RemoteSettings.fetchedAt.map { ISO8601DateFormatter().string(from: $0) } ?? "never"
        let shown: String = switch current {
        case .update: "update"
        case .lowRewrites(let left): "rewrites left \(left)"
        case nil: "none"
        }
        return "build \(AppVersion.code), latest_version_code \(settings.latestVersionCode), "
            + "is_force_update \(settings.isForceUpdate), minimum_rewrite \(settings.minimumRewrite), "
            + "is_free_mode \(settings.isFreeMode), balance \(RewriteBalance.current), "
            + "Remote Config saved \(fetched) -> chip: \(shown)"
    }
}

/// This build of the app (the keyboard ships with the same numbers).
enum AppVersion {
    /// CFBundleVersion, compared with Remote Config's `latest_version_code`.
    static var code: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    static var name: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
