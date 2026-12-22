import Foundation
import StoreKit

/// Whether the user has Premium (an active weekly, monthly or yearly subscription), kept in the
/// App Group so the keyboard knows it too. The app's `PremiumStore` writes it from StoreKit each
/// time the subscription is bought, renewed, restored, refunded or ends; the keyboard only reads it.
///
/// With Premium there are no ads, and rewrites and translations are unlimited (see
/// `RewriteBalance.isUnlimited`).
enum PremiumStatus {
    /// Posted (in this process) whenever Premium starts or ends.
    static let didChange = Notification.Name("NKPremiumDidChange")

    private static let activeKey = "NKPremiumActive"
    private static let productKey = "NKPremiumProduct"
    private static let expiresKey = "NKPremiumExpires"

    private static let lastCheckKey = "NKPremiumLastCheck"

    /// The Premium subscriptions in App Store Connect (group "Neural Key Subs Group"), as made
    /// there: a product ID can never change.
    static let weeklyProductID = "com.neuralkey.premium.weekly"
    static let monthlyProductID = "com.neuralkey.aikeyboard.premium.monthly"
    static let yearlyProductID = "com.neuralkey.aikeyboard.premium.yearly"
    static let productIDs: Set<String> = [weeklyProductID, monthlyProductID, yearlyProductID]

    /// How often the keyboard asks StoreKit itself (`checkIfDue`).
    static let checkInterval: TimeInterval = 24 * 60 * 60
    /// After the saved period has ended, how often the keyboard looks for the renewal.
    static let expiredRetryInterval: TimeInterval = 60 * 60

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: KeyboardSharedState.appGroupIdentifier)
    }

    static var isActive: Bool {
        guard let defaults, defaults.bool(forKey: activeKey) else { return false }
        // The period is over (not renewed, or renewed but not seen yet: `checkIfDue` looks).
        if let expires = defaults.object(forKey: expiresKey) as? Date, expires < Date() {
            return false
        }
        return true
    }

    /// The App Store product of the active subscription.
    static var productID: String? {
        isActive ? defaults?.string(forKey: productKey) : nil
    }

    /// When the current period ends (it renews then unless cancelled).
    static var expiresAt: Date? {
        defaults?.object(forKey: expiresKey) as? Date
    }

    /// The keyboard's own check, once a day (and every hour once the saved period has ended): asks
    /// StoreKit for the user's active subscription, so a renewal, an upgrade or the end of
    /// Premium shows in the keyboard even when the app isn't opened.
    ///
    /// No subscription found while the saved period is still running changes nothing (StoreKit
    /// may not answer inside a keyboard); the app's own check (every launch) has the last word.
    static func checkIfDue() async {
        guard let defaults else { return }
        let lastCheck = defaults.object(forKey: lastCheckKey) as? Date ?? .distantPast
        let sinceLastCheck = Date().timeIntervalSince(lastCheck)
        let periodEnded = defaults.bool(forKey: activeKey) && (expiresAt.map { $0 < Date() } ?? false)
        guard sinceLastCheck >= checkInterval || (periodEnded && sinceLastCheck >= expiredRetryInterval) else { return }
        defaults.set(Date(), forKey: lastCheckKey)

        var latest: Transaction?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil,
                  productIDs.contains(transaction.productID) else { continue }
            let ends = transaction.expirationDate ?? .distantFuture
            if latest.map({ ends > ($0.expirationDate ?? .distantFuture) }) ?? true {
                latest = transaction
            }
        }
        if let latest {
            update(isActive: true, productID: latest.productID, expiresAt: latest.expirationDate)
        } else if periodEnded {
            update(isActive: false, productID: nil, expiresAt: nil)
        }
        NSLog(
            "Premium check (keyboard): %@, until %@",
            latest?.productID ?? (isActive ? "saved subscription" : "none"),
            expiresAt.map { "\($0)" } ?? "-"
        )
    }

    /// Saves what StoreKit says (the app only).
    static func update(isActive: Bool, productID: String?, expiresAt: Date?) {
        guard let defaults else { return }
        let changed = defaults.bool(forKey: activeKey) != isActive
        defaults.set(isActive, forKey: activeKey)
        defaults.set(productID, forKey: productKey)
        defaults.set(expiresAt, forKey: expiresKey)
        if changed {
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }
}
