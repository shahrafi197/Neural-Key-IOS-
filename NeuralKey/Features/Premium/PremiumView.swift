import StoreKit
import SwiftUI

struct PremiumView: View {
    let onClose: @MainActor () -> Void

    @State private var viewModel = PremiumViewModel()
    @State private var alert: PremiumAlert?
    /// The selected plan's free trial applies to this user (not used before).
    @State private var isEligibleForTrial = false
    @Namespace private var selectionNamespace
    @State private var webPage: WebPage?

    private let store = PremiumStore.shared

    private let content = PremiumContent.standard

    var body: some View {
        GeometryReader { proxy in
            let safeAreaTop = proxy.safeAreaInsets.top
            let heightBelowSafeTop = proxy.size.height + proxy.safeAreaInsets.bottom

            ZStack(alignment: .topTrailing) {
                PremiumBackground()

                if heightBelowSafeTop + safeAreaTop >= Layout.minimumScreenHeight {
                    screen(safeAreaTop: safeAreaTop)
                        .frame(height: heightBelowSafeTop, alignment: .top)
                } else {
                    ScrollView {
                        screen(safeAreaTop: safeAreaTop)
                    }
                    .scrollIndicators(.hidden)
                }

                closeButton(safeAreaTop: safeAreaTop)
            }
        }
        .task { store.loadProducts() }
        .webPageSheet($webPage)
        .task(id: viewModel.selectedPlan) {
            isEligibleForTrial = await store.product(for: viewModel.selectedPlan)?.subscription?.isEligibleForIntroOffer ?? false
        }
        .onChange(of: store.products.count) {
            Task {
                isEligibleForTrial = await store.product(for: viewModel.selectedPlan)?.subscription?.isEligibleForIntroOffer ?? false
            }
        }
        .alert(item: $alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
    }

    private func screen(safeAreaTop: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
                .padding(
                    .top,
                    AppScale.safeAreaAlignedTop(Layout.titleDesignTop, safeAreaTop: safeAreaTop, reference: .compact)
                )

            PremiumRewardedAdButton(title: content.rewardedAdTitle, subtitle: content.rewardedAdSubtitle)
                .padding(.top, Layout.subtitleToAdButton)
                // Premium already has everything (and no ads).
                .opacity(store.isPremium ? 0 : 1)
                .disabled(store.isPremium)

            PremiumFeatureGrid(features: content.features)
                .padding(.leading, Layout.featuresLeading)
                .padding(.trailing, Layout.featuresTrailing)
                .padding(.top, Layout.adButtonToFeatures)

            planPicker
                .padding(.horizontal, Layout.plansHorizontal)
                .padding(.top, Layout.featuresToPlans)

            Text(content.renewalNote)
                .textStyle(.premiumFinePrint)
                .foregroundStyle(AppColor.premiumFinePrint)
                .padding(.top, Layout.plansToRenewalNote)

            Spacer(minLength: Layout.minimumMiddleSpacing)

            disclaimer
                .textStyle(.premiumDisclaimer)
                .foregroundStyle(AppColor.premiumTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(AccessibilityID.premiumDisclaimer)

            PrimaryButton(title: store.isPremium ? "Manage Subscription" : content.subscribeTitle, style: .premium) {
                subscribe()
            }
            .overlay {
                if store.isPurchasing || store.isRestoring {
                    ProgressView()
                        .tint(AppColor.textPrimary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: AppRadius.xl).fill(AppGradient.brand))
                        .accessibilityIdentifier(AccessibilityID.premiumBusy)
                }
            }
            .disabled(store.isPurchasing || store.isRestoring)
            .accessibilityIdentifier(AccessibilityID.premiumSubscribe)
            .padding(.horizontal, Layout.subscribeHorizontal)
            .padding(.top, Layout.disclaimerToSubscribe)

            PremiumFooterLinks(
                restoreTitle: content.restoreTitle,
                termsTitle: content.termsTitle,
                privacyTitle: content.privacyTitle,
                onRestore: restore,
                onTerms: { webPage = AppLinks.termsOfUse },
                onPrivacy: { webPage = AppLinks.privacyPolicy }
            )
            .padding(.top, Layout.subscribeToLinks)
            .padding(.bottom, Layout.linksBottom)
        }
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        VStack(spacing: Layout.titleToSubtitle) {
            Text(content.title)
                .textStyle(.premiumTitle)
                .foregroundStyle(AppColor.textPrimary)
                .overlay(alignment: .topTrailing) {
                    Image(AppImage.premiumSparkles)
                        .resizable()
                        .frame(width: Layout.sparklesSize.width, height: Layout.sparklesSize.height)
                        .alignmentGuide(.trailing) { $0[.leading] - Layout.sparklesGap }
                        .alignmentGuide(.top) { _ in Layout.sparklesRise }
                        .accessibilityHidden(true)
                }
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.premiumTitle)

            Text(content.subtitle)
                .textStyle(.premiumSubtitle)
                .foregroundStyle(AppColor.textPrimary)
        }
    }

    private var planPicker: some View {
        HStack(spacing: Layout.planSpacing) {
            ForEach(planOptions) { option in
                PremiumPlanCard(
                    option: option,
                    isSelected: viewModel.selectedPlan == option.plan,
                    selectionNamespace: selectionNamespace
                ) {
                    withAnimation(AppAnimation.selection) {
                        viewModel.select(option.plan)
                    }
                }
            }
        }
    }

    /// The plans with the App Store's prices, once loaded, and the savings worked out from them.
    private var planOptions: [PremiumPlanOption] {
        let weekly = store.product(for: .weekly).map { NSDecimalNumber(decimal: $0.price).doubleValue }
        return content.plans.map { option in
            var option = option
            if let product = store.product(for: option.plan) {
                option.price = product.displayPrice
                if option.plan != .weekly, let weekly, weekly > 0 {
                    let perWeek = NSDecimalNumber(decimal: product.price).doubleValue / option.plan.weeks
                    let percent = Int(((1 - perWeek / weekly) * 100).rounded(.down))
                    option.savings = percent > 0 ? percent : nil
                }
            }
            return option
        }
    }

    /// The selected plan's terms, from the App Store (or why they aren't there).
    private var disclaimer: Text {
        if store.isPremium {
            return Text(activeSubscriptionText)
        }
        guard let product = store.product(for: viewModel.selectedPlan),
              let subscription = product.subscription else {
            // No price or trial without the App Store's answer (always two lines, so the layout stays still).
            return switch store.productsProblem {
            case nil: Text("Loading prices from the App Store…\nPlease wait a moment.")
            case .noAnswer: Text("Prices couldn't be loaded from the App Store.\nTap Subscribe Now to try again.")
            case .notOffered: Text("The App Store isn't offering this plan right now.\nTap Subscribe Now to try again.")
            }
        }
        let price = "\(product.displayPrice)/\(Self.unitName(subscription.subscriptionPeriod.unit))"
        if isEligibleForTrial,
           let offer = subscription.introductoryOffer,
           offer.paymentMode == .freeTrial {
            let trial = Self.periodText(offer.period)
            return Text("Free premium for \(trial)! After that, \(price).\nCancel anytime before the trial ends to avoid charges.")
        }
        return Text("\(price), renews automatically.\nCancel anytime in Settings.")
    }

    private var activeSubscriptionText: String {
        guard let date = store.expiresAt else { return String(localized: "You have Premium.") }
        let day = date.formatted(date: .abbreviated, time: .omitted)
        return store.willRenew
            ? String(localized: "You have Premium. It renews on \(day).")
            : String(localized: "You have Premium until \(day).")
    }

    private static func unitName(_ unit: Product.SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: String(localized: "day")
        case .week: String(localized: "week")
        case .month: String(localized: "month")
        case .year: String(localized: "year")
        @unknown default: String(localized: "period")
        }
    }

    private static func periodText(_ period: Product.SubscriptionPeriod) -> String {
        let days = switch period.unit {
        case .day: period.value
        case .week: period.value * 7
        case .month: period.value * 30
        case .year: period.value * 365
        @unknown default: period.value
        }
        return period.unit == .day || period.unit == .week
            ? String(localized: "\(days) days")
            : "\(period.value) \(unitName(period.unit))\(period.value == 1 ? "" : "s")"
    }

    private func subscribe() {
        if store.isPremium {
            Task { await store.showManageSubscriptions() }
            return
        }
        let plan = viewModel.selectedPlan
        Task {
            switch await store.purchase(plan) {
            case .purchased:
                onClose()
            case .pending:
                alert = PremiumAlert(
                    title: "Purchase pending",
                    message: "Premium starts as soon as the purchase is approved."
                )
            case .cancelled:
                break
            case .plansNotLoaded(.noAnswer):
                alert = PremiumAlert(
                    title: "Prices not loaded",
                    message: "The App Store didn't answer, so nothing was bought. Check your internet connection and try again."
                )
            case .plansNotLoaded(.notOffered):
                alert = PremiumAlert(
                    title: "Plan not available",
                    message: "The App Store isn't offering this plan right now, so nothing was bought. Please try again later."
                )
            case .failed(let message):
                alert = PremiumAlert(title: "Purchase failed", message: LocalizedStringKey(message))
            }
        }
    }

    private func restore() {
        Task {
            if await store.restore() {
                alert = PremiumAlert(title: "Premium restored", message: "Your subscription is active again.")
            } else {
                alert = PremiumAlert(
                    title: "Nothing to restore",
                    message: "No active subscription was found for this Apple Account."
                )
            }
        }
    }

    private func closeButton(safeAreaTop: CGFloat) -> some View {
        let top = max(
            AppScale.safeAreaAlignedTop(Layout.closeDesignTop, safeAreaTop: safeAreaTop, reference: .compact),
            Layout.closeMinimumTop
        )
        return Button {
            AppAnalytics.paywallClose(plan: viewModel.selectedPlan)
            onClose()
        } label: {
            Image(.close)
                .resizable()
                .frame(width: Layout.closeIconSize, height: Layout.closeIconSize)
                .foregroundStyle(AppColor.textPrimary)
                .frame(width: Layout.closeSize, height: Layout.closeSize)
                .background(RoundedRectangle(cornerRadius: Layout.closeCornerRadius).fill(AppColor.premiumSurface))
                .padding(Layout.closeHitSlop)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text("Close"))
        .accessibilityIdentifier(AccessibilityID.premiumClose)
        .padding(.top, top - Layout.closeHitSlop)
        .padding(.trailing, Layout.closeTrailing - Layout.closeHitSlop)
    }

    private enum Layout {
        static let minimumScreenHeight: CGFloat = 805.compactScaled

        static let closeDesignTop: CGFloat = 50
        static let closeMinimumTop: CGFloat = 6.compactScaled
        static let closeTrailing: CGFloat = 16.compactScaled
        static let closeSize: CGFloat = 24.compactScaled
        static let closeIconSize: CGFloat = 20.compactScaled
        static let closeCornerRadius: CGFloat = 5.compactScaled
        static let closeHitSlop: CGFloat = 10.compactScaled

        static let titleDesignTop: CGFloat = 258.3
        static let titleToSubtitle: CGFloat = 3.2.compactScaled
        static let sparklesSize = CGSize(width: 21.compactScaled, height: 21.5.compactScaled)
        static let sparklesGap: CGFloat = 1.4.compactScaled
        static let sparklesRise: CGFloat = 1.3.compactScaled

        static let subtitleToAdButton: CGFloat = 16.4.compactScaled
        static let adButtonToFeatures: CGFloat = 20.compactScaled
        static let featuresLeading: CGFloat = 17.compactScaled
        static let featuresTrailing: CGFloat = 13.compactScaled
        static let featuresToPlans: CGFloat = 39.compactScaled
        static let plansHorizontal: CGFloat = 18.compactScaled
        static let planSpacing: CGFloat = 13.5.compactScaled
        static let plansToRenewalNote: CGFloat = 16.8.compactScaled

        static let minimumMiddleSpacing: CGFloat = 16.compactScaled
        static let disclaimerToSubscribe: CGFloat = 18.8.compactScaled
        static let subscribeHorizontal: CGFloat = 16.compactScaled
        static let subscribeToLinks: CGFloat = 20.4.compactScaled
        static let linksBottom: CGFloat = 14.7.compactScaled
    }
}

private struct PremiumAlert: Identifiable {
    let id = UUID()
    let title: LocalizedStringKey
    let message: LocalizedStringKey
}

#Preview {
    PremiumView {}
        .preferredColorScheme(.dark)
}
