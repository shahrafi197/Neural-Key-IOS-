import SwiftUI

struct PremiumFeature: Identifiable {
    let id: String
    let title: LocalizedStringKey
}

struct PremiumContent {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let rewardedAdTitle: LocalizedStringKey
    let rewardedAdSubtitle: LocalizedStringKey
    let features: [PremiumFeature]
    let plans: [PremiumPlanOption]
    let renewalNote: LocalizedStringKey
    let subscribeTitle: LocalizedStringKey
    let restoreTitle: LocalizedStringKey
    let termsTitle: LocalizedStringKey
    let privacyTitle: LocalizedStringKey
}

extension PremiumContent {
    static let standard = PremiumContent(
        title: "Upgrade to Premium",
        subtitle: "Unlock All Features",
        rewardedAdTitle: "Watch Ad to Unlock",
        rewardedAdSubtitle: "to get Premium for 7 days (0/5)",
        features: [
            PremiumFeature(id: "ai-rewrites", title: "Unlimited AI Rewrites"),
            PremiumFeature(id: "translation", title: "Unlimited Translation"),
            PremiumFeature(id: "ad-free", title: "100% Ad Free")
        ],
        plans: [
            PremiumPlanOption(plan: .weekly, title: "Weekly", billingUnit: "/ week"),
            PremiumPlanOption(plan: .monthly, title: "Monthly", billingUnit: "/ month", showsBadge: true),
            PremiumPlanOption(plan: .yearly, title: "Yearly", billingUnit: "/ year")
        ],
        renewalNote: "Auto renewal, Cancel anytime",
        subscribeTitle: "Subscribe Now",
        restoreTitle: "Restore",
        termsTitle: "Terms of Use",
        privacyTitle: "Privacy Policy"
    )
}
