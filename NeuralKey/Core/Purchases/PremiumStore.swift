import FirebaseAnalytics
import Foundation
import Observation
import StoreKit
import UIKit

/// Everything about buying Premium, in one place (StoreKit 2):
///
/// - Loads the weekly, monthly and yearly subscriptions from the App Store (`PremiumPlan.productID`),
///   so the Premium screen shows their real, local prices.
/// - Buys a plan, restores purchases, and opens Apple's Manage Subscriptions sheet.
/// - Listens for renewals, cancellations, refunds and purchases made elsewhere (another device,
///   Ask to Buy, an offer code), and checks the user's subscriptions at every launch.
/// - Saves the result in `PremiumStatus` (App Group), so the keyboard knows too; the keyboard
///   also checks StoreKit itself once a day (`PremiumStatus.checkIfDue`).
///
/// With Premium: no ads (`adsEnabled` in each ad manager), and rewrites and translations are
/// unlimited (`RewriteBalance.isUnlimited`).
///
/// To go live, create the three auto-renewable subscriptions in App Store Connect, in one
/// subscription group, with the product IDs in `PremiumPlan.productID`.
@MainActor
@Observable
final class PremiumStore {
    static let shared = PremiumStore()

    enum PurchaseResult: Equatable {
        case purchased
        /// Waiting for approval (Ask to Buy) or extra steps; it arrives later through `Transaction.updates`.
        case pending
        case cancelled
        /// The App Store's plans aren't there, so there is nothing to buy: Apple's payment sheet was not opened.
        case plansNotLoaded(ProductsProblem)
        case failed(String)
    }

    /// Why plans are missing after a request to the App Store.
    enum ProductsProblem: Equatable {
        /// An error, or no answer within `productsTimeout` (no internet, for example).
        case noAnswer
        /// The App Store answered without the plan: it isn't for sale to this Apple Account (App Store
        /// Connect: agreements, availability by country, price).
        case notOffered
    }

    /// The subscriptions as the App Store sells them (prices in the user's currency).
    private(set) var products: [PremiumPlan: Product] = [:]
    private(set) var isPremium = PremiumStatus.isActive
    private(set) var activePlan: PremiumPlan?
    /// When the current period ends (it renews then unless cancelled).
    private(set) var expiresAt: Date?
    /// The subscription won't renew (cancelled, or the plan is being changed).
    private(set) var willRenew = true
    private(set) var isPurchasing = false
    private(set) var isRestoring = false

    /// Why the last request didn't bring every plan (nil while a request runs, or with all plans there).
    private(set) var productsProblem: ProductsProblem?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var storefrontTask: Task<Void, Never>?
    /// The App Store request that is running; everyone who needs the products waits for this one.
    @ObservationIgnored private var runningRequest: Int?
    @ObservationIgnored private var lastRequest = 0
    /// Answers to requests before this one have another country's prices.
    @ObservationIgnored private var firstValidRequest = 1
    /// The country of the user's App Store account ("PAK"), which decides the currency.
    @ObservationIgnored private var storefront = "unknown"
    /// The same as `productsProblem`, in detail, for Analytics (`purchase_fail`).
    @ObservationIgnored private var productsDetail = "not asked yet"

    /// How long a request may take: StoreKit sometimes never answers. The next one asks again.
    private static let productsTimeout: Duration = .seconds(20)

    private init() {}

    /// Starts listening for transactions and checks the user's subscriptions; call once at launch.
    func start() {
        guard updatesTask == nil else { return }
        #if DEBUG
        if let forced = LaunchOverrides.premium {
            // UI tests: Premium on or off without the App Store.
            apply(plan: forced ? .monthly : nil, expiresAt: nil, willRenew: true)
            updatesTask = Task {}
            return
        }
        #endif
        updatesTask = Task.detached(priority: .background) { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        storefrontTask = Task {
            let current = await Storefront.current
            storefront = current?.countryCode ?? storefront
            for await update in Storefront.updates {
                storefrontChanged(to: update.countryCode)
            }
        }
        // Side by side: slow entitlements must not hold up the prices.
        loadProducts()
        Task { await refreshEntitlements() }
    }

    /// The App Store's product for a plan, once loaded.
    func product(for plan: PremiumPlan) -> Product? {
        products[plan]
    }

    /// How much less a plan costs per week than the weekly plan, in percent; nil for the weekly
    /// plan, when it isn't less, or until both prices are loaded.
    func savings(for plan: PremiumPlan) -> Int? {
        guard plan != .weekly, let product = products[plan], let weekly = products[.weekly], weekly.price > 0 else { return nil }
        let perWeek = NSDecimalNumber(decimal: product.price).doubleValue / plan.weeks
        let percent = Int(((1 - perWeek / NSDecimalNumber(decimal: weekly.price).doubleValue) * 100).rounded(.down))
        return percent > 0 ? percent : nil
    }

    /// Asks the App Store for the plans, unless a request is already running.
    func loadProducts() {
        #if DEBUG
        if LaunchOverrides.premium != nil { return }
        #endif
        guard runningRequest == nil else { return }
        lastRequest += 1
        let request = lastRequest
        runningRequest = request
        productsProblem = nil
        Task {
            do {
                receive(try await Product.products(for: PremiumPlan.allCases.map(\.productID)), request: request)
            } catch {
                end(request, problem: .noAnswer, detail: "error: \(error)")
            }
        }
        Task {
            try? await Task.sleep(for: Self.productsTimeout)
            end(request, problem: .noAnswer, detail: "no answer")
        }
    }

    /// Back in the app: asks again for plans that are still missing.
    func loadMissingProducts() {
        if products.count < PremiumPlan.allCases.count { loadProducts() }
    }

    private func receive(_ loaded: [Product], request: Int) {
        // An answer after the timeout still counts, one with another country's prices doesn't.
        guard request >= firstValidRequest else { return }
        for product in loaded {
            if let plan = PremiumPlan(productID: product.id) {
                products[plan] = product
            }
        }
        let count = PremiumPlan.allCases.count
        end(request, problem: products.count < count ? .notOffered : nil, detail: "\(loaded.count) of \(count) plans")
    }

    private func end(_ request: Int, problem: ProductsProblem?, detail: String) {
        guard runningRequest == request else { return }
        runningRequest = nil
        productsProblem = problem
        productsDetail = "App Store \(storefront): \(detail)"
        NSLog("Premium: %@", productsDetail)
    }

    /// Another country's App Store (a different Apple Account, or a new region): its own prices and currency.
    private func storefrontChanged(to country: String) {
        guard country != storefront else { return }
        storefront = country
        products = [:]
        firstValidRequest = lastRequest + 1
        runningRequest = nil
        loadProducts()
    }

    /// Waits until the plan's product is there, or the request ends without it.
    private func waitForProduct(_ plan: PremiumPlan) async {
        loadProducts()
        while products[plan] == nil, runningRequest != nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    func purchase(_ plan: PremiumPlan) async -> PurchaseResult {
        guard !isPurchasing else { return .cancelled }
        AppAnalytics.purchaseStart(plan)
        let result = await buy(plan)
        switch result {
        case .purchased: break // Sent with the transaction (`buy`).
        case .pending: AppAnalytics.purchasePending(plan)
        case .cancelled: AppAnalytics.purchaseCancel(plan)
        case .plansNotLoaded: AppAnalytics.purchaseFail(plan, reason: productsDetail)
        case .failed(let message): AppAnalytics.purchaseFail(plan, reason: message)
        }
        return result
    }

    private func buy(_ plan: PremiumPlan) async -> PurchaseResult {
        isPurchasing = true
        defer { isPurchasing = false }
        // First the plan with Apple's own price; without it there is nothing to buy.
        if products[plan] == nil {
            await waitForProduct(plan)
        }
        guard let product = products[plan] else {
            return .plansNotLoaded(productsProblem ?? .noAnswer)
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    NSLog("Premium: purchase could not be verified")
                    return .failed(String(localized: "The App Store could not verify this purchase."))
                }
                await transaction.finish()
                // Firebase's revenue (in_app_purchase), and which plan, and whether it was the free trial.
                Analytics.logTransaction(transaction)
                AppAnalytics.purchaseSuccess(
                    plan,
                    price: transaction.price ?? product.price,
                    currency: transaction.currency?.identifier ?? product.priceFormatStyle.currencyCode,
                    isTrial: Self.isFreeTrial(transaction)
                )
                await refreshEntitlements()
                NSLog("Premium: bought %@", product.id)
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            NSLog("Premium: purchase failed (%@)", error.localizedDescription)
            return .failed(error.localizedDescription)
        }
    }

    /// Asks the App Store for the user's purchases (after signing in on a new phone, for
    /// example); returns whether Premium is now active.
    @discardableResult
    func restore() async -> Bool {
        #if DEBUG
        if LaunchOverrides.premium != nil { return isPremium }
        #endif
        guard !isRestoring else { return isPremium }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            NSLog("Premium: restore failed (%@)", error.localizedDescription)
        }
        await refreshEntitlements()
        AppAnalytics.restore(found: isPremium)
        return isPremium
    }

    private static func isFreeTrial(_ transaction: Transaction) -> Bool {
        if #available(iOS 17.2, *) {
            return transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial
        }
        return transaction.offerType == .introductory
    }

    /// Re-checks which subscription is active (launch, back to the foreground, after a purchase).
    func refreshEntitlements() async {
        #if DEBUG
        if LaunchOverrides.premium != nil { return }
        #endif
        var best: (plan: PremiumPlan, transaction: Transaction)?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement,
                  transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil,
                  let plan = PremiumPlan(productID: transaction.productID) else { continue }
            let ends = transaction.expirationDate ?? .distantFuture
            if best.map({ ends > ($0.transaction.expirationDate ?? .distantFuture) }) ?? true {
                best = (plan, transaction)
            }
        }
        var renews = true
        if let transaction = best?.transaction,
           let status = await transaction.subscriptionStatus,
           case .verified(let info) = status.renewalInfo {
            renews = info.willAutoRenew
        }
        apply(plan: best?.plan, expiresAt: best?.transaction.expirationDate, willRenew: renews)
    }

    /// Apple's sheet to change or cancel the subscription.
    func showManageSubscriptions() async {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        do {
            try await AppStore.showManageSubscriptions(in: scene)
        } catch {
            NSLog("Premium: manage subscriptions failed (%@)", error.localizedDescription)
        }
        await refreshEntitlements()
    }

    private func apply(plan: PremiumPlan?, expiresAt: Date?, willRenew: Bool) {
        let isActive = plan != nil
        if isActive != isPremium || plan != activePlan {
            NSLog("Premium: %@", plan.map { "active (\($0.rawValue))" } ?? "not active")
        }
        isPremium = isActive
        activePlan = plan
        self.expiresAt = expiresAt
        self.willRenew = willRenew
        PremiumStatus.update(isActive: isActive, productID: plan?.productID, expiresAt: expiresAt)
        if isActive {
            // An ad on screen comes down at once.
            NativeAdManager.shared.hide()
        }
        NotificationCenter.default.post(name: RewriteBalance.didChange, object: nil)
    }
}
