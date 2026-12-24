import SwiftUI

/// What an alert says after buying or restoring Premium.
struct PremiumAlert: Identifiable {
    let id = UUID()
    let title: LocalizedStringKey
    let message: LocalizedStringKey
}

extension PremiumAlert {
    static var nothingToRestore: PremiumAlert {
        PremiumAlert(
            title: "Nothing to restore",
            message: "No active subscription was found for this Apple Account."
        )
    }

    /// The alert for a purchase that didn't go through; none when it did, or when the user cancelled it.
    init?(_ result: PremiumStore.PurchaseResult) {
        switch result {
        case .purchased, .cancelled:
            return nil
        case .pending:
            self.init(
                title: "Purchase pending",
                message: "Premium starts as soon as the purchase is approved."
            )
        case .plansNotLoaded(.noAnswer):
            self.init(
                title: "Prices not loaded",
                message: "The App Store didn't answer, so nothing was bought. Check your internet connection and try again."
            )
        case .plansNotLoaded(.notOffered):
            self.init(
                title: "Plan not available",
                message: "The App Store isn't offering this plan right now, so nothing was bought. Please try again later."
            )
        case .failed(let message):
            self.init(title: "Purchase failed", message: LocalizedStringKey(message))
        }
    }
}
