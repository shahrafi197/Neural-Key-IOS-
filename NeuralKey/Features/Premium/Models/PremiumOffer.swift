import StoreKit

/// What Home's Get More sheet offers: the monthly plan, every number from the App Store in the
/// user's currency.
struct PremiumOffer: Equatable {
    struct Saving: Equatable {
        /// What a month costs on the weekly plan (the crossed-out price).
        let weeklyPlanPrice: String
        let percent: Int
    }

    static let plan = PremiumPlan.monthly

    /// "$5.99"
    let price: String
    /// "$5.99/month"
    let pricePerMonth: String
    /// Compared with the weekly plan; none when the monthly plan isn't cheaper.
    let saving: Saving?
    /// The free trial ("7 days"), while this Apple Account can still use it.
    let trial: String?
    /// What is paid today: "$0" with the trial, else the price.
    let today: String

    /// The offer, or nil until the App Store's price has loaded.
    @MainActor
    static func load(from store: PremiumStore) async -> PremiumOffer? {
        guard let product = store.product(for: plan), let subscription = product.subscription else { return nil }
        let introductoryOffer = await subscription.isEligibleForIntroOffer ? subscription.introductoryOffer : nil
        let trial = introductoryOffer.flatMap { $0.paymentMode == .freeTrial ? $0.period.lengthText : nil }

        var saving: Saving?
        if let percent = store.savings(for: plan), let weekly = store.product(for: .weekly) {
            let month = weekly.price * Decimal(plan.weeks)
            saving = Saving(weeklyPlanPrice: month.formatted(product.priceFormatStyle), percent: percent)
        }

        return PremiumOffer(
            price: product.displayPrice,
            pricePerMonth: "\(product.displayPrice)/\(subscription.subscriptionPeriod.unitName)",
            saving: saving,
            trial: trial,
            today: trial == nil
                ? product.displayPrice
                : Decimal.zero.formatted(product.priceFormatStyle.precision(.fractionLength(0)))
        )
    }
}
