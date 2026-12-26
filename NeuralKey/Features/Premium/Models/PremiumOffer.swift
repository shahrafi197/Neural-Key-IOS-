import StoreKit

/// What Home's Get More sheet offers: the monthly plan, with the App Store's price in the user's
/// currency.
struct PremiumOffer: Equatable {
    struct Trial: Equatable {
        let period: Product.SubscriptionPeriod
        /// What is paid today: "$0".
        let price: String
    }

    static let plan = PremiumPlan.monthly

    /// "$5.99"
    let price: String
    /// How often the price is paid.
    let period: Product.SubscriptionPeriod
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
                period: introductoryOffer.period,
                price: Decimal.zero.formatted(product.priceFormatStyle.precision(.fractionLength(0)))
            )
        }
        return PremiumOffer(price: product.displayPrice, period: subscription.subscriptionPeriod, trial: trial)
    }

    /// "$5.99/month"
    func priceText(locale: Locale) -> String {
        "\(price)/\(period.unitName(locale: locale))"
    }
}
