import StoreKitTest
import XCTest

/// Buys Premium on the Premium screen with StoreKit's local test store (Premium.storekit: the three
/// subscriptions with the product IDs, prices and free trials of App Store Connect). This checks the
/// app's side of a purchase. Whether App Store Connect offers the products is checked with a
/// sandbox Apple Account on a TestFlight build.
final class PremiumPurchaseTests: XCTestCase {
    private enum Plan: String {
        case weekly, monthly, yearly

        var productID: String {
            switch self {
            case .weekly: "com.neuralkey.premium.weekly"
            case .monthly: "com.neuralkey.aikeyboard.premium.monthly"
            case .yearly: "com.neuralkey.aikeyboard.premium.yearly"
            }
        }

        /// The price in Premium.storekit; the app has no prices of its own.
        var price: String {
            switch self {
            case .weekly: "$2.99"
            case .monthly: "$5.99"
            case .yearly: "$19.99"
            }
        }
    }

    private static let timeout: TimeInterval = 20

    private var session: SKTestSession!

    override func setUpWithError() throws {
        continueAfterFailure = false
        session = try SKTestSession(configurationFileNamed: "Premium")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
    }

    override func tearDown() {
        session?.clearTransactions()
        session = nil
    }

    @MainActor
    func testWeekly() throws { try buyThenExpire(.weekly) }

    @MainActor
    func testMonthly() throws { try buyThenExpire(.monthly) }

    @MainActor
    func testYearly() throws { try buyThenExpire(.yearly) }

    /// Ask to Buy, tapped without waiting for the prices: the app says the purchase is pending, and Premium stays off until it is approved.
    @MainActor
    func testAskToBuyIsPending() {
        session.askToBuyEnabled = true
        let app = launchHome()
        openPremium(in: app)
        app.buttons["premium.plan.monthly"].tap()
        app.buttons["premium.subscribe"].tap()
        XCTAssertTrue(app.alerts["Purchase pending"].waitForExistence(timeout: Self.timeout), "No pending message")
    }

    /// The App Store has no plans (PremiumEmpty.storekit): the screen shows no price and says why, and
    /// Subscribe says the plan isn't available instead of starting a purchase.
    @MainActor
    func testSaysWhenTheAppStoreHasNoPlans() throws {
        session = try SKTestSession(configurationFileNamed: "PremiumEmpty")
        let app = launchHome()
        openPremium(in: app)
        XCTAssertTrue(
            wait(
                for: app.staticTexts["premium.disclaimer"],
                matching: NSPredicate(format: "label BEGINSWITH %@", "The App Store isn't offering this plan right now.")
            ),
            "The screen doesn't say why there are no prices"
        )
        for plan in ["weekly", "monthly", "yearly"] {
            XCTAssertFalse(app.buttons["premium.plan.\(plan)"].label.contains("$"), "A price without the App Store on \(plan)")
        }
        app.buttons["premium.subscribe"].tap()
        XCTAssertTrue(app.alerts["Plan not available"].waitForExistence(timeout: Self.timeout), "No message about the missing plan")
    }

    /// Buys the plan, checks Premium is on and names a renewal date, then ends the subscription and
    /// checks the plans are for sale again.
    @MainActor
    private func buyThenExpire(_ plan: Plan) throws {
        let app = launchHome()
        openPremium(in: app)
        let card = app.buttons["premium.plan.\(plan.rawValue)"]
        XCTAssertTrue(
            wait(for: card, matching: NSPredicate(format: "label CONTAINS %@", plan.price)),
            "No App Store price on the \(plan.rawValue) plan: \(card.label)"
        )
        card.tap()
        app.buttons["premium.subscribe"].tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["premium.title"].waitForNonExistence(timeout: Self.timeout),
            "The \(plan.rawValue) purchase did not finish: \(app.alerts.firstMatch.debugDescription)"
        )
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [plan.productID])

        openPremium(in: app)
        XCTAssertTrue(waitForSubscribeLabel("Manage Subscription", in: app), "Premium is not on after \(plan.rawValue)")
        XCTAssertTrue(
            app.staticTexts["premium.disclaimer"].label.hasPrefix("You have Premium. It renews on"),
            "No renewal date after \(plan.rawValue)"
        )
        app.terminate()

        try session.expireSubscription(productIdentifier: plan.productID)
        let relaunched = launchHome()
        openPremium(in: relaunched)
        XCTAssertTrue(waitForSubscribeLabel("Subscribe Now", in: relaunched), "Premium stays on after \(plan.rawValue) ended")
    }

    @MainActor
    private func launchHome() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-NKInitialRoute", "home", "-NKSelectedLanguage", "english",
            "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES", "-NKFreezeHomeHeadline", "YES",
        ]
        app.launch()
        return app
    }

    @MainActor
    private func openPremium(in app: XCUIApplication) {
        let button = app.buttons["home.premiumButton"]
        XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "Premium button is missing")
        button.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["premium.title"].waitForExistence(timeout: Self.timeout),
            "Premium did not open"
        )
    }

    @MainActor
    private func waitForSubscribeLabel(_ label: String, in app: XCUIApplication) -> Bool {
        wait(for: app.buttons["premium.subscribe"], matching: NSPredicate(format: "label == %@", label))
    }

    @MainActor
    private func wait(for element: XCUIElement, matching predicate: NSPredicate) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: Self.timeout) == .completed
    }
}
