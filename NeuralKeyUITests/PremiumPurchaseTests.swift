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
        let app = launchHome()
        openOffer(in: app)
        XCTAssertTrue(app.staticTexts["Start with 7 days free."].waitForExistence(timeout: Self.timeout), "The trial is missing")
        XCTAssertEqual(app.staticTexts["offer.price"].label, "$0 today")
        XCTAssertEqual(app.staticTexts["offer.terms"].label, "Then \(Plan.monthly.price)/month. Cancel anytime.")
        XCTAssertEqual(app.buttons["offer.subscribe"].label, "Start 7-day free trial")
        XCTAssertTrue(app.buttons["offer.watchAd"].label.contains("Watch an ad for 100 rewrites"), app.buttons["offer.watchAd"].label)
        capture("200-get-more-offer")

        app.buttons["offer.subscribe"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["home.rewrites.unlimited"].waitForExistence(timeout: Self.timeout),
            "Premium is not on after the purchase: \(app.alerts.firstMatch.debugDescription)"
        )
        XCTAssertTrue(app.buttons["offer.subscribe"].waitForNonExistence(timeout: Self.timeout), "The sheet stays open after the purchase")
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Plan.monthly.productID])
        XCTAssertFalse(app.buttons["home.getMore"].exists, "Premium still has Get More")
        capture("201-get-more-after-purchase")
        app.terminate()

        try session.expireSubscription(productIdentifier: Plan.monthly.productID)
        let relaunched = launchHome()
        openOffer(in: relaunched)
        let price = relaunched.staticTexts["offer.price"]
        XCTAssertTrue(price.waitForExistence(timeout: Self.timeout), "The price is missing")
        XCTAssertEqual(price.label, "\(Plan.monthly.price)/month", "The used-up trial is offered again")
        XCTAssertEqual(relaunched.buttons["offer.subscribe"].label, "Subscribe Now")
        capture("202-get-more-offer-without-trial")
    }

    /// Every tap on Get More opens the offer, however it was closed before.
    @MainActor
    func testGetMoreOpensEveryTime() {
        let app = launchHome()
        let subscribe = app.buttons["offer.subscribe"]
        for round in 1...5 {
            openOffer(in: app)
            switch round {
            case 1, 4:
                app.buttons["offer.close"].tap()
            case 2, 5:
                // The dimmed Home over the sheet.
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
            default:
                let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32))
                top.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
            }
            XCTAssertTrue(subscribe.waitForNonExistence(timeout: Self.timeout), "Round \(round): the sheet doesn't close")
        }
    }

    /// The other buttons: Terms and Privacy open their pages, Restore says what it found, and the
    /// ad button asks for the rewarded ad (ads are off here, so Home says none is available).
    @MainActor
    func testGetMoreOfferButtons() {
        let app = launchHome()
        openOffer(in: app)
        for link in ["Terms of Use", "Privacy Policy"] {
            app.buttons[link].tap()
            let done = app.buttons.matching(NSPredicate(format: "label IN {'Done', 'Close'} AND identifier != 'offer.close'")).firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: Self.timeout), "\(link) doesn't open")
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: Self.timeout), "\(link) doesn't close")
        }
        app.buttons["Restore"].tap()
        let alert = app.alerts["Nothing to restore"]
        XCTAssertTrue(alert.waitForExistence(timeout: Self.timeout), "Restore says nothing")
        alert.buttons.firstMatch.tap()
        app.buttons["offer.watchAd"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["home.toast"].waitForExistence(timeout: Self.timeout), "The ad wasn't asked for")
        XCTAssertFalse(app.buttons["offer.subscribe"].exists, "The sheet stays open over the ad")
    }

    /// Without prices from the App Store the sheet still opens, says so, and has the ad.
    @MainActor
    func testGetMoreWithoutPlans() throws {
        session = try SKTestSession(configurationFileNamed: "PremiumEmpty")
        let app = launchHome()
        openOffer(in: app)
        XCTAssertFalse(app.staticTexts["offer.price"].exists, "A price that isn't the App Store's")
        XCTAssertTrue(app.staticTexts["offer.terms"].exists, "Nothing says why there is no price")
        capture("203-get-more-offer-without-plans")
        app.buttons["offer.subscribe"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: Self.timeout), "Subscribe Now says nothing")
        app.alerts.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["offer.watchAd"].isEnabled, "The ad can't be watched instead")
    }

    /// Screenshots of the offer in every other language.
    @MainActor
    func testGetMoreOfferLanguages() {
        for language in ["german", "french", "spanish", "portuguese", "arabic", "russian", "chinese", "hindi", "urdu"] {
            let app = launchHome(language: language)
            openOffer(in: app)
            XCTAssertTrue(app.staticTexts["offer.price"].waitForExistence(timeout: Self.timeout), "\(language): the price is missing")
            XCTAssertFalse(app.staticTexts["offer.terms"].label.contains("month"), "\(language): \(app.staticTexts["offer.terms"].label)")
            capture("204-get-more-offer-\(language)")
            app.terminate()
        }
    }

    /// A film of the sheet opening and the light sweeping over its button (on CI).
    @MainActor
    func testGetMoreOfferShine() {
        let app = launchHome(extraArguments: ["-NKShowShine", "YES"])
        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Self.timeout), "Get More is missing")
        film("205-get-more-offer-shine", command: "film")
        getMore.tap()
        XCTAssertTrue(app.buttons["offer.subscribe"].waitForExistence(timeout: Self.timeout), "The offer did not open")
        Thread.sleep(forTimeInterval: 10)
        film("205-get-more-offer-shine", command: "film-end")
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

    /// Taps Get More, and waits for the sheet to finish sliding up.
    @MainActor
    private func openOffer(in app: XCUIApplication) {
        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Self.timeout), "Get More is missing")
        getMore.tap()
        XCTAssertTrue(app.buttons["offer.subscribe"].waitForExistence(timeout: Self.timeout), "The offer did not open")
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

    /// Asks scripts/ci/run_simulator_capture.sh to start or end a film, and waits until it has.
    @MainActor
    private func film(_ name: String, command: String) {
        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty else { return }
        let request = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(".requests/\(name).request")
        guard (try? Data(command.utf8).write(to: request, options: .atomic)) != nil else { return }
        let deadline = Date().addingTimeInterval(Self.timeout)
        while FileManager.default.fileExists(atPath: request.path), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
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
