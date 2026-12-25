import SafariServices
import SwiftUI
import UIKit

/// A web page opened inside the app (Privacy Policy, Terms of Use).
struct WebPage: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Safari inside the app, so the user comes back with Done.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = .systemBlue
        controller.dismissButtonStyle = .done
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// The share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension View {
    /// Shows `page` in Safari inside the app while it is set.
    func webPageSheet(_ page: Binding<WebPage?>) -> some View {
        sheet(item: page) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
    }
}

/// The app's legal and support links, from Remote Config.
enum AppLinks {
    static var privacyPolicy: WebPage? { RemoteSettings.current.privacyPolicyURL.map(WebPage.init) }
    static var termsOfUse: WebPage? { RemoteSettings.current.termsURL.map(WebPage.init) }

    /// The App Store page with Apple's rating and review form open, for Rate Us. A button has to
    /// use this link: iOS may ignore `requestReview`, and always does in TestFlight builds.
    static let writeReview = URL(string: "https://apps.apple.com/app/id6839286370?action=write-review")

    /// A new email to support, with the app version and iOS version filled in.
    static var supportEmail: URL? {
        let settings = RemoteSettings.current
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = settings.supportEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "Neural Key iOS Support"),
            URLQueryItem(name: "body", value: "\n\n—\nApp \(version), iOS \(UIDevice.current.systemVersion)")
        ]
        return parts.url
    }

    /// What Share App sends.
    static var shareItems: [Any] {
        var items: [Any] = ["Neural Key AI Keyboard: smart typing with AI rewrites and translation."]
        if let url = RemoteSettings.current.appStoreURL { items.append(url) }
        return items
    }
}
