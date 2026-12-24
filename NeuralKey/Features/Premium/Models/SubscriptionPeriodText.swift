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

    /// The period in days; nil when it is counted in months or years.
    var days: Int? {
        switch unit {
        case .day: value
        case .week: value * 7
        default: nil
        }
    }

    /// How long the period lasts, weeks counted in days: "7 days", "1 month".
    var lengthText: String {
        if let days { return String(localized: "\(days) days") }
        return "\(value) \(unitName)\(value == 1 ? "" : "s")"
    }
}
