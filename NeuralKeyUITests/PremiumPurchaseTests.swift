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

    /// Home's Get More: the monthly offer with its free trial, bought from the sheet. Once that has
    /// ended, the offer comes back without the trial, which can be used only once.
    @MainActor
    func testGetMoreOffer() throws {
        let app = launchHome(extraArguments: ["-NKStartRewrites", "12"])
        openOffer(in: app)
        XCTAssertEqual(app.staticTexts["offer.price"].label, Plan.monthly.price)
        XCTAssertEqual(app.staticTexts["offer.oldPrice"].label, "Instead of $12.96")
        XCTAssertEqual(app.staticTexts["offer.today"].label, "$0")
        XCTAssertTrue(app.staticTexts["7 days free, then $5.99"].exists, "The ticket doesn't say what follows the trial")
        XCTAssertTrue(app.staticTexts["You have 12 left. Premium has no limit."].exists, "The rewrites left are missing")
        capture("200-get-more-offer")

        app.buttons["offer.continue"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["home.rewrites.unlimited"].waitForExistence(timeout: Self.timeout),
            "Premium is not on after Continue: \(app.alerts.firstMatch.debugDescription)"
        )
        XCTAssertTrue(app.buttons["offer.continue"].waitForNonExistence(timeout: Self.timeout), "The sheet stays open after the purchase")
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Plan.monthly.productID])
        capture("201-get-more-after-purchase")
        app.terminate()

        try session.expireSubscription(productIdentifier: Plan.monthly.productID)
        let relaunched = launchHome()
        openOffer(in: relaunched)
        XCTAssertEqual(relaunched.staticTexts["offer.today"].label, Plan.monthly.price, "The used-up trial is offered again")
        capture("202-get-more-offer-without-trial")
    }

    /// The offer closes with its button, and its second button asks for the rewarded ad (ads are
    /// off here, so Home says none is available).
    @MainActor
    func testGetMoreOfferCloseAndAd() {
        let app = launchHome()
        openOffer(in: app)
        app.buttons["offer.close"].tap()
        XCTAssertTrue(app.buttons["offer.continue"].waitForNonExistence(timeout: Self.timeout), "Close leaves the sheet open")
        openOffer(in: app)
        app.buttons["offer.watchAd"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.toast"].waitForExistence(timeout: Self.timeout), "The ad wasn't asked for")
        XCTAssertFalse(app.buttons["offer.continue"].exists, "The sheet stays open over the ad")
    }

    /// Without prices from the App Store there is no offer: Get More goes to the ad at once.
    @MainActor
    func testGetMoreWithoutPlansAsksForTheAd() throws {
        session = try SKTestSession(configurationFileNamed: "PremiumEmpty")
        let app = launchHome()
        app.buttons["home.getMore"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.toast"].waitForExistence(timeout: Self.timeout), "The ad wasn't asked for")
        XCTAssertFalse(app.buttons["offer.continue"].exists, "An offer without the App Store's price")
    }

    /// Screenshots of the offer in languages with long words, or written from right to left.
    @MainActor
    func testGetMoreOfferLanguages() {
        for language in ["german", "russian", "arabic", "hindi"] {
            let app = launchHome(language: language)
            openOffer(in: app)
            capture("203-get-more-offer-\(language)")
            app.terminate()
        }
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
    private func launchHome(language: String = "english", extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-NKInitialRoute", "home", "-NKSelectedLanguage", language,
            "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES", "-NKFreezeHomeHeadline", "YES",
        ] + extraArguments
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

    /// Get More, once the App Store's prices are in (before that it goes to the ad instead).
    @MainActor
    private func openOffer(in app: XCUIApplication) {
        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Self.timeout), "Get More is missing")
        Thread.sleep(forTimeInterval: 3)
        getMore.tap()
        XCTAssertTrue(app.buttons["offer.continue"].waitForExistence(timeout: Self.timeout), "The offer did not open")
        // The sheet finishes sliding up.
        Thread.sleep(forTimeInterval: 1)
    }

    /// Keeps a screenshot in the test results and, on CI, in NK_CAPTURE_DIR.
    @MainActor
    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty else { return }
        let url = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: url.appendingPathComponent("\(name).png"))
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
