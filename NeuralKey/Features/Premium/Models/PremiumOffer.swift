import StoreKit

/// What Home's Get More sheet offers: the monthly plan, with the App Store's price in the user's
/// currency.
struct PremiumOffer: Equatable {
    struct Trial: Equatable {
        /// "7 days"
        let length: String
        /// Nil for a trial counted in months or years.
        let days: Int?
        /// What is paid today: "$0".
        let price: String
    }

    static let plan = PremiumPlan.monthly

    /// "$5.99/month"
    let price: String
    /// The free trial, while this Apple Account can still use it.
    let trial: Trial?

    /// The offer, or nil until the App Store's price has loaded.
    @MainActor
    static func load(from store: PremiumStore) async -> PremiumOffer? {
        guard let product = store.product(for: plan), let subscription = product.subscription else { return nil }
        var trial: Trial?
        if let introductoryOffer = subscription.introductoryOffer,
           introductoryOffer.paymentMode == .freeTrial,
           await subscription.isEligibleForIntroOffer {
            trial = Trial(
                length: introductoryOffer.period.lengthText,
                days: introductoryOffer.period.days,
                price: Decimal.zero.formatted(product.priceFormatStyle.precision(.fractionLength(0)))
            )
        }
        return PremiumOffer(
            price: "\(product.displayPrice)/\(subscription.subscriptionPeriod.unitName)",
            trial: trial
        )
    }
}
