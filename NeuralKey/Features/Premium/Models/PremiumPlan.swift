import SwiftUI

enum PremiumPlan: String, CaseIterable, Identifiable {
    case weekly
    case monthly
    case yearly

    static let defaultSelection: PremiumPlan = .monthly

    var id: String { rawValue }

    /// The auto-renewable subscription in App Store Connect (all three in one subscription group).
    var productID: String {
        switch self {
        case .weekly: PremiumStatus.weeklyProductID
        case .monthly: PremiumStatus.monthlyProductID
        case .yearly: PremiumStatus.yearlyProductID
        }
    }

    /// How many weeks one period of this plan lasts, to compare prices per week.
    var weeks: Double {
        switch self {
        case .weekly: 1
        case .monthly: 52.0 / 12
        case .yearly: 52
        }
    }

    init?(productID: String) {
        guard let plan = Self.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = plan
    }
}

struct PremiumPlanOption: Identifiable {
    let plan: PremiumPlan
    let title: LocalizedStringKey
    /// The App Store's price in the user's currency; none until it is loaded.
    var price: String?
    let billingUnit: LocalizedStringKey
    /// How much less it costs per week than the weekly plan, in percent (none on the weekly plan).
    var savings: Int?
    /// Shows the savings above the card.
    var showsBadge = false

    var id: PremiumPlan { plan }
}
