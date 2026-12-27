import StoreKitTest
import XCTest

/// iPhone Duo, Apple's foldable: every page and keyboard panel closed (outer screen) and open
/// (inner screen, on its side and upright), and the keyboard while the phone is opened and closed.
/// Needs Xcode 27.3 (its UI tests can move the hinge) and an iPhone Duo simulator; skipped on
/// phones without a hinge.
final class FoldableTests: XCTestCase {

    enum Pose: String, CaseIterable {
        case closed
        case open
        case openUpright = "open-upright"

        /// Radians: 0 is closed, a straight line is fully open.
        var angle: Double { self == .closed ? 0 : .pi }

        var orientation: UIDeviceOrientation { self == .openUpright ? .landscapeLeft : .portrait }
    }

    private static let timeout: TimeInterval = 20

    /// The plans Premium and Get More show.
    private var store: SKTestSession?

    override func setUpWithError() throws {
        continueAfterFailure = true
        try XCTSkipIf(hinge == nil, "This phone has no hinge")
        store = try? SKTestSession(configurationFileNamed: "Premium")
        store?.resetToDefaultState()
        store?.clearTransactions()
    }

    override func tearDown() {
        store = nil
    }

    @MainActor func test01PagesClosed() throws { try pages(.closed) }
    @MainActor func test02PagesOpen() throws { try pages(.open) }
    @MainActor func test03PagesOpenUpright() throws { try pages(.openUpright) }

    @MainActor func test04KeyboardClosed() throws { try keyboard(.closed) }
    @MainActor func test05KeyboardOpen() throws { try keyboard(.open) }
    @MainActor func test06KeyboardOpenUpright() throws { try keyboard(.openUpright) }

    /// Opened and closed with the app running: Home, then the keyboard with text typed.
    @MainActor
    func test07FoldWhileOpen() throws {
        pose(.closed)
        let app = launch()
        for (index, next) in [Pose.closed, .open, .openUpright, .closed].enumerated() {
            pose(next)
            shot("70-home-\(index)-\(next.rawValue)", app)
        }
        openKeyboard(app)
        type("hello", app)
        for (index, next) in [Pose.closed, .open, .openUpright, .closed].enumerated() {
            pose(next)
            shot("71-keyboard-\(index)-\(next.rawValue)", app)
            let q = key("key.q", app)
            XCTAssertTrue(q.exists, "\(next.rawValue): the keyboard went away")
            if q.exists { checkKeys(next, app) }
        }
        XCTAssertEqual(app.textFields["home.testField"].value as? String, "Hello", "Folding changed the text")
        app.terminate()

        // Started on the inner screen, then closed.
        pose(.open)
        let second = launch()
        shot("72-home-0-open", second)
        pose(.closed)
        shot("72-home-1-closed", second)
        openKeyboard(second)
        shot("72-keyboard-2-closed", second)
        checkKeys(.closed, second)
    }

    /// The real keyboard (the extension) in every pose, beside the iPhone's own.
    @MainActor
    func test08SystemKeyboard() throws {
        for next in Pose.allCases {
            pose(next)
            let app = launch(["-NKUseSystemKeyboard", "YES", "-NKSystemKeyboardAppearance", "light"])
            let field = app.textFields["home.testField"]
            guard field.waitForExistence(timeout: Self.timeout) else { XCTFail("No test field"); continue }
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            let intro = app.descendants(matching: .any)["UIContinuousPathIntroductionView"].buttons["Continue"]
            if intro.exists { intro.tap() }
            shot("80-system-\(next.rawValue)-first", app)
            // Neural Key may show at once; it is not one of the app's own keyboards.
            if app.keyboards.firstMatch.exists { print("Fold \(next.rawValue) keyboard: \(app.keyboards.firstMatch.frame) keys \(app.keyboards.keys.allElementsBoundByIndex.prefix(40).map { "\($0.label) \($0.frame)" })") }
            for _ in 0..<3 where !key("key.q", app).exists {
                let globe = app.buttons.matching(NSPredicate(format: "label ==[c] 'Next keyboard'")).firstMatch
                guard globe.waitForExistence(timeout: 5) else { break }
                globe.tap()
                Thread.sleep(forTimeInterval: 2)
            }
            // The first start of the keyboard takes over ten seconds on a busy Mac.
            guard key("key.q", app).waitForExistence(timeout: 30) else {
                print("Fold \(next.rawValue): Neural Key did not show\n\(app.debugDescription)")
                XCTFail("\(next.rawValue): Neural Key did not show as the system keyboard")
                app.terminate()
                continue
            }
            shot("81-system-\(next.rawValue)-neuralkey", app)
            checkKeys(next, app, system: true)
            for (name, id) in [("emoji", "key.emoji"), ("numbers", "key.layer.123")] {
                key(id, app).tap()
                shot("82-system-\(next.rawValue)-\(name)", app)
                for back in ["keyboard.emoji.abc", "keyboard.key.layer.ABC"] where app.descendants(matching: .any)[back].exists {
                    app.descendants(matching: .any)[back].tap()
                }
                _ = key("key.q", app).waitForExistence(timeout: 5)
            }
            app.terminate()
        }
    }

    /// Premium on the outer screen, its shortest, with the App Store's prices in.
    @MainActor
    func test09PremiumClosed() throws {
        pose(.closed)
        let app = launch()
        any("home.premiumButton", app).tap()
        XCTAssertTrue(any("premium.title", app).waitForExistence(timeout: Self.timeout), "Premium did not open")
        shot("90-premium-closed", app)
        checkInside(["premium.close", "premium.title", "premium.subscribe"], "Premium closed", app)
    }

    // MARK: Pages

    @MainActor
    private func pages(_ pose: Pose) throws {
        self.pose(pose)
        let name = pose.rawValue

        var app = launch(["-NKSplashFrozenProgress", "0.88"], route: nil)
        XCTAssertTrue(any("splash.brand", app).waitForExistence(timeout: Self.timeout))
        shot("01-splash-\(name)", app)
        checkInside(["splash.brand"], "Splash \(name)", app)
        app.terminate()

        app = launch(route: "language")
        XCTAssertTrue(any("language.title", app).waitForExistence(timeout: Self.timeout))
        shot("02-language-\(name)", app)
        checkInside(["language.title", "language.done"], "Language \(name)", app)
        app.terminate()

        app = launch(["-NKSkipKeyboardSetup", "YES"], route: "onboarding")
        let action = any("onboarding.primaryAction", app)
        for page in 1...3 {
            guard any("onboarding.pageIndicator", app).waitForExistence(timeout: Self.timeout) else { break }
            shot("03-onboarding-\(page)-\(name)", app)
            checkInside(["onboarding.pageIndicator", "onboarding.primaryAction"], "Onboarding \(page) \(name)", app)
            action.tap()
        }
        app.terminate()

        app = launch()
        shot("04-home-\(name)", app)
        checkInside(["home.title", "home.menuButton", "home.premiumButton", "home.testField"], "Home \(name)", app)
        any("home.premiumButton", app).tap()
        XCTAssertTrue(any("premium.title", app).waitForExistence(timeout: Self.timeout), "Premium \(name) did not open")
        shot("05-premium-\(name)", app)
        checkInside(["premium.close", "premium.title", "premium.subscribe"], "Premium \(name)", app)
        any("premium.close", app).tap()
        Thread.sleep(forTimeInterval: 1.5)

        reach("home.getMore", app)
        shot("06-home-bottom-\(name)", app)
        any("home.getMore", app).tap()
        if any("offer.subscribe", app).waitForExistence(timeout: Self.timeout) {
            shot("07-get-more-\(name)", app)
            checkInside(["offer.close", "offer.subscribe", "offer.watchAd"], "Get More \(name)", app)
            any("offer.close", app).tap()
            Thread.sleep(forTimeInterval: 1.5)
        } else {
            XCTFail("Get More \(name) did not open")
        }
        reach("home.keyboards", app)
        any("home.keyboards", app).tap()
        if any("keyboards.title", app).waitForExistence(timeout: Self.timeout) {
            shot("08-keyboards-\(name)", app)
            checkInside(["keyboards.title", "keyboards.done"], "Keyboards \(name)", app)
        } else {
            XCTFail("Keyboards \(name) did not open")
        }
        app.terminate()

        app = launch()
        any("home.menuButton", app).tap()
        XCTAssertTrue(any("settings.title", app).waitForExistence(timeout: Self.timeout), "Settings \(name) did not open")
        shot("09-settings-\(name)", app)
        checkInside(["settings.title", "settings.toneAdjustment"], "Settings \(name)", app)
        any("settings.toneAdjustment", app).tap()
        XCTAssertTrue(any("tones.title", app).waitForExistence(timeout: Self.timeout), "AI Tones \(name) did not open")
        shot("10-tones-\(name)", app)
        checkInside(["tones.back", "tones.title", "tones.update"], "AI Tones \(name)", app)
        app.terminate()

        app = launch(["-NKLatestVersionCode", "9999"], updates: true)
        XCTAssertTrue(any("update.dialog", app).waitForExistence(timeout: Self.timeout), "Update dialog \(name) did not show")
        shot("11-update-\(name)", app)
        checkInside(["update.now", "update.later"], "Update dialog \(name)", app)
        app.terminate()
    }

    // MARK: Keyboard

    @MainActor
    private func keyboard(_ pose: Pose) throws {
        self.pose(pose)
        let name = pose.rawValue
        let app = launch(["-NKPreviewRewrites", "YES", "-NKSampleClipboard", "YES"])
        openKeyboard(app)
        shot("20-keys-\(name)", app)
        checkKeys(pose, app)

        type("hello", app)
        shot("21-typing-\(name)", app)
        XCTAssertEqual(app.textFields["home.testField"].value as? String, "Hello", "\(name): the keys typed something else")
        app.buttons["keyboard.suggestions.close"].tap()

        any("keyboard.toolbar.improve", app).tap()
        _ = any("keyboard.improve.option.1", app).waitForExistence(timeout: Self.timeout)
        shot("22-improve-\(name)", app)
        checkInside(["keyboard.improve"], "Improve \(name)", app)
        back("keyboard.improve.back", app)

        any("keyboard.toolbar.translate", app).tap()
        _ = any("keyboard.translate.result", app).waitForExistence(timeout: Self.timeout)
        shot("23-translate-\(name)", app)
        checkInside(["keyboard.translate.replace"], "Translate \(name)", app)
        back("keyboard.translate.back", app)

        any("keyboard.toolbar.clipboard", app).tap()
        _ = any("keyboard.clipboard.item", app).waitForExistence(timeout: Self.timeout)
        shot("24-clipboard-\(name)", app)
        back("keyboard.clipboard.back", app)

        key("key.emoji", app).tap()
        _ = any("keyboard.emoji", app).waitForExistence(timeout: Self.timeout)
        shot("25-emoji-\(name)", app)
        checkInside(["keyboard.emoji.abc", "keyboard.emoji.delete"], "Emoji \(name)", app)
        back("keyboard.emoji.back", app)

        key("key.layer.123", app).tap()
        shot("26-numbers-\(name)", app)
        key("key.layer.numpad", app).tap()
        shot("27-number-pad-\(name)", app)
        checkInside(["keyboard.key.pad.op0", "keyboard.key.delete"], "Number pad \(name)", app)
        app.terminate()

        for language in ["ur", "ar", "hi", "ru"] {
            let other = launch(["-NKKeyboardLanguage", language])
            openKeyboard(other)
            shot("28-keys-\(language)-\(name)", other)
            checkInside(["keyboard.key.space", "keyboard.key.delete", "keyboard.key.return"], "\(language) keys \(name)", other)
            other.terminate()
        }
    }

    // MARK: Checks

    /// Every named part is on the screen, whole.
    @MainActor
    private func checkInside(_ ids: [String], _ place: String, _ app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        for id in ids {
            let part = any(id, app)
            guard part.exists else {
                XCTFail("\(place): \(id) is missing")
                continue
            }
            let frame = part.frame
            let isInside = window.insetBy(dx: -1, dy: -1).contains(frame)
            print("Fold \(place): \(id) \(frame) in \(window.size) \(isInside ? "ok" : "CUT OFF")")
            // Closed, the clock and the camera take the right side (70 pt) of the outer screen.
            if window.width < 500, !id.hasPrefix("keyboard.") {
                XCTAssertLessThanOrEqual(frame.maxX, window.maxX - 69, "\(place): \(id) \(frame) is under the clock")
            }
            XCTAssertTrue(isInside, "\(place): \(id) \(frame) is cut off by \(window)")
        }
    }

    /// The keys reach both edges, keep a finger's size, and leave the text field in view.
    @MainActor
    private func checkKeys(_ pose: Pose, _ app: XCUIApplication, system: Bool = false) {
        checkInside(["keyboard.key.q", "keyboard.key.p", "keyboard.key.space", "keyboard.key.return"], "Keys \(pose.rawValue)", app)
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(window.width > window.height, pose == .open, "\(pose.rawValue): the phone is held another way")
        let q = key("key.q", app).frame
        let p = key("key.p", app).frame
        let space = key("key.space", app).frame
        let field = app.textFields["home.testField"].frame
        print("Fold keys \(pose.rawValue): window \(window) q \(q) p \(p) space \(space) field \(field)")
        XCTAssertLessThan(window.maxY - q.minY, window.height * 0.6, "\(pose.rawValue): the keys fill most of the screen")
        XCTAssertLessThan(field.maxY, q.minY, "\(pose.rawValue): the keyboard covers the text field")
        // On its side iOS itself keeps a system keyboard 75 pt from each edge.
        let sides: CGFloat = system && pose == .open ? 160 : 40
        XCTAssertGreaterThan(p.maxX - q.minX, window.width - sides, "\(pose.rawValue): the keys don't reach the edges")
    }

    // MARK: Phone

    private var hinge: NSObject? {
        let device = XCUIDevice.shared
        guard device.responds(to: NSSelectorFromString("hinge")) else { return nil }
        return device.value(forKey: "hinge") as? NSObject
    }

    @MainActor
    private func pose(_ pose: Pose) {
        hinge?.setValue(pose.angle, forKey: "angle")
        Thread.sleep(forTimeInterval: 3)
        XCUIDevice.shared.orientation = pose.orientation
        Thread.sleep(forTimeInterval: 2)
        print("Fold pose \(pose.rawValue): angle \(String(describing: hinge?.value(forKey: "angle")))")
    }

    @MainActor
    private func launch(_ arguments: [String] = [], route: String? = "home", updates: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-NKFreezeHomeHeadline", "YES", "-NKDisableAds", "YES", "-NKResetPreferences", "YES", "-NKSelectedLanguage", "english"
        ] + (route.map { ["-NKInitialRoute", $0] } ?? []) + (updates ? [] : ["-NKNoUpdatePrompt", "YES"]) + arguments
        app.launch()
        if route == "home" {
            XCTAssertTrue(any("home.title", app).waitForExistence(timeout: Self.timeout), "Home did not appear")
        }
        return app
    }

    @MainActor
    private func openKeyboard(_ app: XCUIApplication) {
        let field = app.textFields["home.testField"]
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("key.space", app).waitForExistence(timeout: Self.timeout), "The keyboard did not open")
    }

    @MainActor
    private func any(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func key(_ id: String, _ app: XCUIApplication) -> XCUIElement { any("keyboard." + id, app) }

    @MainActor
    private func type(_ text: String, _ app: XCUIApplication) {
        for letter in text { key("key.\(letter)", app).tap() }
    }

    @MainActor
    private func back(_ id: String, _ app: XCUIApplication) {
        let button = any(id, app)
        guard button.waitForExistence(timeout: 5) else { XCTFail("\(id) is missing"); return }
        button.tap()
        _ = key("key.space", app).waitForExistence(timeout: 5)
    }

    /// Scrolls until the part can be tapped.
    @MainActor
    private func reach(_ id: String, _ app: XCUIApplication) {
        for _ in 0..<4 where !any(id, app).isHittable { app.swipeUp() }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The whole screen the app is on, and its size in points in the log.
    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 1.5)
        let picture = app.screenshot()
        print("Fold shot \(name): window \(app.windows.firstMatch.frame), picture \(picture.image.size)")
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty else { return }
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? picture.pngRepresentation.write(to: folder.appendingPathComponent("fold-\(name).png"))
    }
}
