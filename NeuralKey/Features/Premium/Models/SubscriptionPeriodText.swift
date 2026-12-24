import StoreKit

extension Product.SubscriptionPeriod {
    /// One of the period's units: "month" in "$5.99/month".
    var unitName: String {
        switch unit {
        case .day: String(localized: "day")
        case .week: String(localized: "week")
        case .month: String(localized: "month")
        case .year: String(localized: "year")
        @unknown default: String(localized: "period")
        }
    }

    /// How long the period lasts, weeks counted in days: "7 days", "1 month".
    var lengthText: String {
        switch unit {
        case .day: String(localized: "\(value) days")
        case .week: String(localized: "\(value * 7) days")
        default: "\(value) \(unitName)\(value == 1 ? "" : "s")"
        }
    }
}
