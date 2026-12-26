import StoreKit

extension Product.SubscriptionPeriod {
    /// One of the period's units: "month" in "$5.99/month".
    func unitName(locale: Locale) -> String {
        let name = switch unit {
        case .day: "day"
        case .week: "week"
        case .month: "month"
        case .year: "year"
        @unknown default: "period"
        }
        return AppLocalization.string(name, locale: locale)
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
    func lengthText(locale: Locale) -> String {
        if let days { return String(format: AppLocalization.string("%lld days", locale: locale), days) }
        return "\(value) \(unitName(locale: locale))\(value == 1 ? "" : "s")"
    }
}
