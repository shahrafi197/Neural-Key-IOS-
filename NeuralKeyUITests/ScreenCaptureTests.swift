import XCTest

final class ScreenCaptureTests: XCTestCase {

    private enum Identifier {
        static let splashBrand = "splash.brand"
        static let languageTitle = "language.title"
        static let languageDone = "language.done"
        static let pageIndicator = "onboarding.pageIndicator"
        static let primaryAction = "onboarding.primaryAction"
        static let homeTitle = "home.title"
        static let premiumButton = "home.premiumButton"
        static let premiumTitle = "premium.title"
        static let premiumClose = "premium.close"
        static let premiumSubscribe = "premium.subscribe"

        static let menuButton = "home.menuButton"
        static let testField = "home.testField"
        static let settingsTitle = "settings.title"
        static let settingsToneAdjustment = "settings.toneAdjustment"
        static let settingsHaptics = "settings.haptics"
        static let settingsLanguage = "settings.language"
        static let tonesTitle = "tones.title"
        static let tonesBack = "tones.back"
        static let tonesUpdate = "tones.update"
        static let appearancePrefix = "settings.appearance."
        static let tonePrefix = "tones.option."
        static let premiumPlanPrefix = "premium.plan."
        static let languageOptionPrefix = "language.option."

        static func premiumPlan(_ plan: String) -> String {
            premiumPlanPrefix + plan
        }

        static func languageOption(_ language: String) -> String {
            languageOptionPrefix + language
        }
    }

    private enum Timing {
        static let launchTimeout: TimeInterval = 15
        static let transitionTimeout: TimeInterval = 10
        static let settle: TimeInterval = 1.5
        static let keyHold: TimeInterval = 0.2
        static let popupHold: TimeInterval = 8
        static let hostTimeout: TimeInterval = 60
        /// Downloading and loading the word lists after launch.
        static let dictionaryTimeout: TimeInterval = 90
    }

    private static let designSplashProgress = "0.88"
    private static let onboardingPages = [
        (capture: "03-onboarding-welcome", indicator: "Page 1 of 3"),
        (capture: "04-onboarding-add-keyboard", indicator: "Page 2 of 3"),
        (capture: "05-onboarding-full-access", indicator: "Page 3 of 3")
    ]
    private static let languages = ["english", "german", "french", "spanish", "portuguese", "arabic", "russian", "chinese", "hindi", "urdu"]
    private static let defaultLanguage = "english"
    private static let persistedLanguage = "arabic"
    private static let firstOnboardingPage = "Page 1 of 3"
    private static let appearances = ["system", "dark", "light"]
    private static let defaultToneCount = 11
    private static let premiumPlans = ["weekly", "monthly", "yearly"]
    private static let defaultPremiumPlan = "monthly"
    private static let frameTolerance: CGFloat = 0.5

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func test01SplashScreen() {
        let app = makeApp()
        app.launchArguments += ["-NKSplashFrozenProgress", Self.designSplashProgress]
        app.launch()

        XCTAssertTrue(
            element(Identifier.splashBrand, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "Splash screen did not appear"
        )
        settle()
        capture("01-splash")
    }

    @MainActor
    func test02LanguageSelection() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "language", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()

        XCTAssertTrue(
            element(Identifier.languageTitle, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "Language selection did not appear"
        )
        assertExclusiveSelection(Self.defaultLanguage, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: app)
        settle()
        capture("02-language")

        for language in Self.languages.reversed() {
            element(Identifier.languageOption(language), in: app).tap()
            assertExclusiveSelection(language, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: app)
        }

        element(Identifier.languageOption(Self.persistedLanguage), in: app).tap()
        assertExclusiveSelection(Self.persistedLanguage, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: app)
        element(Identifier.languageDone, in: app).tap()
        XCTAssertTrue(
            element(Identifier.pageIndicator, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Onboarding did not follow language selection"
        )
        app.terminate()

        let relaunched = makeApp()
        relaunched.launchArguments += ["-NKInitialRoute", "language"]
        relaunched.launch()
        XCTAssertTrue(
            element(Identifier.languageTitle, in: relaunched).waitForExistence(timeout: Timing.launchTimeout),
            "Language selection did not appear after relaunch"
        )
        assertExclusiveSelection(Self.persistedLanguage, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: relaunched)
        element(Identifier.languageOption(Self.defaultLanguage), in: relaunched).tap()
        assertExclusiveSelection(Self.defaultLanguage, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: relaunched)
    }

    @MainActor
    func test03OnboardingToHomeFlow() {
        let app = makeApp()
        app.launchArguments += ["-NKSkipKeyboardSetup", "YES"]
        app.launch()

        let languageDone = element(Identifier.languageDone, in: app)
        XCTAssertTrue(
            languageDone.waitForExistence(timeout: Timing.launchTimeout),
            "Language selection did not follow the splash screen"
        )
        languageDone.tap()

        var indicatorFrame: CGRect?
        var actionFrame: CGRect?

        for page in Self.onboardingPages {
            let indicator = element(Identifier.pageIndicator, label: page.indicator, in: app)
            XCTAssertTrue(
                indicator.waitForExistence(timeout: Timing.transitionTimeout),
                "Onboarding page '\(page.indicator)' did not appear"
            )
            settle()
            capture(page.capture)

            let primaryAction = element(Identifier.primaryAction, in: app)
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.transitionTimeout))

            if let indicatorFrame {
                assertFrame(indicator.frame, equals: indicatorFrame, "Page indicator moved on '\(page.indicator)'")
            }
            // The setup steps share a bottom sheet; the welcome page's button stands alone.
            if let actionFrame {
                assertFrame(primaryAction.frame, equals: actionFrame, "Primary action moved on '\(page.indicator)'")
            }
            indicatorFrame = indicator.frame
            actionFrame = page.indicator == Self.firstOnboardingPage ? nil : primaryAction.frame

            primaryAction.tap()
        }

        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Home screen did not appear"
        )
        settle()
        capture("06-home")
    }

    @MainActor
    func test04PremiumScreen() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()

        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "Home screen did not appear"
        )

        let premiumButton = element(Identifier.premiumButton, in: app)
        XCTAssertTrue(premiumButton.waitForExistence(timeout: Timing.transitionTimeout), "Premium button is missing")
        premiumButton.tap()

        XCTAssertTrue(
            element(Identifier.premiumTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Premium screen did not appear"
        )
        XCTAssertTrue(element(Identifier.premiumSubscribe, in: app).exists, "Subscribe button is missing")
        assertExclusiveSelection(Self.defaultPremiumPlan, among: Self.premiumPlans, prefix: Identifier.premiumPlanPrefix, in: app)
        settle()
        capture("07-premium")
        // The light on the button is somewhere else in each.
        for shot in 1...12 { capture("07-premium-light-\(shot)") }

        for plan in ["weekly", "yearly", "monthly"] {
            element(Identifier.premiumPlan(plan), in: app).tap()
            assertExclusiveSelection(plan, among: Self.premiumPlans, prefix: Identifier.premiumPlanPrefix, in: app)
            if plan == "yearly" {
                settle()
                capture("08-premium-yearly-selected")
            }
        }

        element(Identifier.premiumClose, in: app).tap()

        XCTAssertTrue(
            waitForDisappearance(of: element(Identifier.premiumTitle, in: app)),
            "Premium screen did not close"
        )
        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Home screen did not reappear after closing Premium"
        )
        settle()
        capture("09-home-after-premium")
    }

    @MainActor
    func test05SettingsAndAITones() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKResetPreferences", "YES"]
        app.launch()

        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "Home screen did not appear"
        )
        element(Identifier.menuButton, in: app).tap()

        let settingsTitle = element(Identifier.settingsTitle, in: app)
        XCTAssertTrue(settingsTitle.waitForExistence(timeout: Timing.transitionTimeout), "Settings did not open from the menu")
        assertExclusiveSelection("system", among: Self.appearances, prefix: Identifier.appearancePrefix, in: app)
        settle()
        capture("10-settings")

        for appearance in ["dark", "light", "system"] {
            app.buttons[Identifier.appearancePrefix + appearance].tap()
            assertExclusiveSelection(appearance, among: Self.appearances, prefix: Identifier.appearancePrefix, in: app)
        }

        let haptics = element(Identifier.settingsHaptics, in: app)
        XCTAssertTrue(haptics.waitForExistence(timeout: Timing.transitionTimeout), "Haptic Feedback toggle is missing")
        XCTAssertEqual(haptics.value as? String, "1", "Haptic Feedback should start on")
        haptics.tap()
        XCTAssertEqual(haptics.value as? String, "0", "Haptic Feedback did not turn off")
        haptics.tap()
        XCTAssertEqual(haptics.value as? String, "1", "Haptic Feedback did not turn back on")

        element(Identifier.settingsToneAdjustment, in: app).tap()
        XCTAssertTrue(
            element(Identifier.tonesTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "AI Tones did not open from Settings"
        )
        let update = app.buttons[Identifier.tonesUpdate]
        XCTAssertTrue(update.waitForExistence(timeout: Timing.transitionTimeout), "Update button is missing")
        XCTAssertEqual(selectedCount(prefix: Identifier.tonePrefix, in: app), Self.defaultToneCount)
        XCTAssertFalse(update.isEnabled, "Update should be disabled before any change")
        settle()
        capture("11-ai-tones")

        let translate = app.buttons[Identifier.tonePrefix + "translate"]
        translate.tap()
        XCTAssertTrue(translate.isSelected, "Translate did not become selected")
        XCTAssertTrue(update.isEnabled, "Update should be enabled after a change")
        translate.tap()
        XCTAssertFalse(translate.isSelected, "Translate did not deselect")
        XCTAssertFalse(update.isEnabled, "Update should be disabled when the selection is unchanged")

        let email = app.buttons[Identifier.tonePrefix + "email"]
        email.tap()
        XCTAssertTrue(email.isSelected, "Email did not become selected")
        update.tap()
        XCTAssertTrue(
            waitForDisappearance(of: element(Identifier.tonesTitle, in: app)),
            "Update did not return to Settings"
        )
        XCTAssertTrue(settingsTitle.exists, "Settings is not visible after Update")

        element(Identifier.settingsToneAdjustment, in: app).tap()
        XCTAssertTrue(email.waitForExistence(timeout: Timing.transitionTimeout))
        XCTAssertTrue(email.isSelected, "Saved tone selection was not kept")
        XCTAssertEqual(selectedCount(prefix: Identifier.tonePrefix, in: app), Self.defaultToneCount + 1)
        element(Identifier.tonesBack, in: app).tap()
        XCTAssertTrue(
            waitForDisappearance(of: element(Identifier.tonesTitle, in: app)),
            "Back did not return to Settings"
        )

        app.swipeRight()
        XCTAssertTrue(waitForDisappearance(of: settingsTitle), "Swiping right did not close Settings")
        XCTAssertTrue(element(Identifier.homeTitle, in: app).exists, "Home is not visible after closing Settings")
        settle()
        capture("12-home-after-settings")
    }

    /// Every screen in each language other than English (English is covered, and compared with
    /// the designs, by tests 01–05). Captures are named `l10n-<language>-<screen>`.
    @MainActor
    func test14Localization() {
        for language in Self.languages where language != Self.defaultLanguage {
            let splash = makeApp()
            splash.launchArguments += ["-NKSelectedLanguage", language, "-NKSplashFrozenProgress", Self.designSplashProgress]
            splash.launch()
            XCTAssertTrue(
                element(Identifier.splashBrand, in: splash).waitForExistence(timeout: Timing.launchTimeout),
                "Splash screen did not appear in \(language)"
            )
            settle()
            capture("l10n-\(language)-1-splash")
            splash.terminate()

            let app = makeApp()
            app.launchArguments += [
                "-NKSelectedLanguage", language, "-NKInitialRoute", "language",
                "-NKSkipKeyboardSetup", "YES", "-NKResetPreferences", "YES"
            ]
            app.launch()
            let done = element(Identifier.languageDone, in: app)
            XCTAssertTrue(done.waitForExistence(timeout: Timing.launchTimeout), "Language screen did not appear in \(language)")
            settle()
            capture("l10n-\(language)-2-language")
            done.tap()

            for (index, page) in ["3-welcome", "4-add-keyboard", "5-full-access"].enumerated() {
                let indicator = element(Identifier.pageIndicator, in: app)
                XCTAssertTrue(indicator.waitForExistence(timeout: Timing.transitionTimeout), "Onboarding did not appear in \(language)")
                let primaryAction = element(Identifier.primaryAction, in: app)
                XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.transitionTimeout))
                settle()
                capture("l10n-\(language)-\(page)")
                print("Onboarding page \(index + 1) in \(language): \(indicator.label)")
                primaryAction.tap()
            }

            XCTAssertTrue(
                element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "Home did not appear in \(language)"
            )
            settle()
            capture("l10n-\(language)-6-home")

            element(Identifier.menuButton, in: app).tap()
            XCTAssertTrue(
                element(Identifier.settingsTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "Settings did not open in \(language)"
            )
            settle()
            capture("l10n-\(language)-7-settings")

            element(Identifier.settingsToneAdjustment, in: app).tap()
            XCTAssertTrue(
                element(Identifier.tonesTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "AI Tones did not open in \(language)"
            )
            settle()
            capture("l10n-\(language)-8-ai-tones")
            element(Identifier.tonesBack, in: app).tap()
            XCTAssertTrue(waitForDisappearance(of: element(Identifier.tonesTitle, in: app)), "Back did not close AI Tones")
            app.swipeRight()
            XCTAssertTrue(waitForDisappearance(of: element(Identifier.settingsTitle, in: app)), "Settings did not close")

            element(Identifier.premiumButton, in: app).tap()
            XCTAssertTrue(
                element(Identifier.premiumTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "Premium did not open in \(language)"
            )
            settle()
            capture("l10n-\(language)-9-premium")
            app.terminate()
        }
    }

    /// The Home headline changes phrase every 3 seconds, sliding the next one in.
    @MainActor
    func test15HomeHeadlineRotates() {
        let app = XCUIApplication()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()
        let headline = element(Identifier.homeTitle, in: app)
        XCTAssertTrue(headline.waitForExistence(timeout: Timing.launchTimeout), "Home headline is missing")
        var seen = [headline.label]
        capture("49-home-headline-1")
        let deadline = Date().addingTimeInterval(20)
        while seen.count < 6, Date() < deadline {
            let label = headline.label
            if label != seen.last {
                seen.append(label)
                if seen.count == 2 {
                    capture("50-home-headline-2")
                }
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        print("Home headlines seen: \(seen)")
        // The app can take a few seconds to open, so the first phrase may already have passed.
        XCTAssertTrue(seen.contains("Neural Key AI"), "Neural Key AI should be one of the headlines")
        XCTAssertGreaterThanOrEqual(seen.count, 4, "The headline should change every 3 seconds")
    }

    /// Settings › Change Language opens the language screen; picking a language and tapping
    /// Done returns to Settings with the whole app in that language.
    @MainActor
    func test16ChangeLanguageFromSettings() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home is missing")
        element(Identifier.menuButton, in: app).tap()
        let settingsTitle = element(Identifier.settingsTitle, in: app)
        XCTAssertTrue(settingsTitle.waitForExistence(timeout: Timing.transitionTimeout), "Settings did not open")
        let languageRow = element(Identifier.settingsLanguage, in: app)
        XCTAssertTrue(languageRow.waitForExistence(timeout: Timing.transitionTimeout), "Change Language row is missing")
        settle()
        capture("51-settings-language-row")

        for (language, settingsLabel) in [("hindi", "सेटिंग्स"), ("english", "Settings")] {
            element(Identifier.settingsLanguage, in: app).tap()
            XCTAssertTrue(
                element(Identifier.languageTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "The language screen did not open from Settings"
            )
            element(Identifier.languageOption(language), in: app).tap()
            assertExclusiveSelection(language, among: Self.languages, prefix: Identifier.languageOptionPrefix, in: app)
            if language == "hindi" {
                settle()
                capture("52-settings-language-screen")
            }
            element(Identifier.languageDone, in: app).tap()
            XCTAssertTrue(
                waitForDisappearance(of: element(Identifier.languageTitle, in: app)),
                "Done did not close the language screen"
            )
            XCTAssertEqual(settingsTitle.label, settingsLabel, "Settings should now be in \(language)")
            if language == "hindi" {
                settle()
                capture("53-settings-in-hindi")
            }
        }
    }

    /// The keyboard toolbar and the Improve panel with canned answers (no network): toolbar on an
    /// empty field, the suggestions row while typing, shimmer while loading, three options,
    /// switching tone and language, and putting an option in the field.
    @MainActor
    func test17ImproveFlow() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()

        let toolbarImprove = app.buttons["keyboard.toolbar.improve"]
        XCTAssertTrue(toolbarImprove.waitForExistence(timeout: Timing.transitionTimeout), "The toolbar should show on an empty field")
        for id in ["translate", "clipboard", "settings"] {
            XCTAssertTrue(app.buttons["keyboard.toolbar.\(id)"].exists, "Toolbar button \(id) is missing")
        }
        settle()
        capture("54-keyboard-toolbar")

        type("hello", in: app)
        keyElement("key.space", in: app).tap()
        type("there", in: app)
        let suggestionsImprove = app.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(suggestionsImprove.waitForExistence(timeout: Timing.transitionTimeout), "Typing should show the suggestions row")
        XCTAssertTrue(waitForDisappearance(of: toolbarImprove), "The toolbar should give way to suggestions while typing")
        settle()
        capture("55-keyboard-suggestions-row")

        suggestionsImprove.tap()
        XCTAssertTrue(
            element("keyboard.improve.loading", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Improve should shimmer while the options load"
        )
        capture("56-improve-loading")
        let firstOption = app.buttons["keyboard.improve.option.1"]
        XCTAssertTrue(firstOption.waitForExistence(timeout: Timing.transitionTimeout), "Improve options did not appear")
        XCTAssertTrue(firstOption.label.contains("Hello, how are you?"), "Unexpected option: \(firstOption.label)")
        XCTAssertTrue(app.buttons["keyboard.improve.addTone"].exists, "Improve should end its tones with Add Tone")
        XCTAssertTrue(app.buttons["keyboard.improve.option.3"].exists, "Improve should show three options")
        settle()
        capture("57-improve-options")

        app.buttons["keyboard.improve.tone.rephrase"].tap()
        XCTAssertTrue(
            element("keyboard.improve.loading", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Changing the tone should load new options"
        )
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "How are you doing today?")).firstMatch
                .waitForExistence(timeout: Timing.transitionTimeout),
            "Rephrase options did not appear"
        )

        app.buttons["keyboard.improve.language"].tap()
        let spanish = app.buttons["keyboard.improve.languages.es-ES"]
        XCTAssertTrue(spanish.waitForExistence(timeout: Timing.transitionTimeout), "The language list did not open")
        settle()
        capture("58-improve-languages")
        spanish.tap()
        XCTAssertTrue(app.buttons["keyboard.improve.language"].waitForExistence(timeout: Timing.transitionTimeout))
        XCTAssertEqual(app.buttons["keyboard.improve.language"].label.contains("Spanish"), true, "The language button should show Spanish")
        XCTAssertTrue(app.buttons["keyboard.improve.option.2"].waitForExistence(timeout: Timing.transitionTimeout), "Options did not reload")
        app.buttons["keyboard.improve.language"].tap()
        app.buttons["keyboard.improve.languages.en-US"].tap()

        let second = app.buttons["keyboard.improve.option.2"]
        XCTAssertTrue(second.waitForExistence(timeout: Timing.transitionTimeout))
        second.tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboard.improve", in: app)), "Picking an option should close Improve")
        assertFieldText(field, equals: "How's everything going?")
        settle()
        capture("59-improve-applied")
    }

    /// The Add Tone chip at the end of Improve's tones opens the app's AI Tones screen; a tone
    /// added there shows up in the keyboard's Improve chips.
    @MainActor
    func test20ImproveAddTone() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        type("hello", in: app)
        let suggestionsImprove = app.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(suggestionsImprove.waitForExistence(timeout: Timing.transitionTimeout))
        suggestionsImprove.tap()

        XCTAssertFalse(app.buttons["keyboard.improve.tone.shorten"].exists, "Shorten is not a default tone")
        let addTone = app.buttons["keyboard.improve.addTone"]
        XCTAssertTrue(addTone.waitForExistence(timeout: Timing.transitionTimeout), "The Add Tone chip is missing")
        // Scroll the chips to their end: drag along the chips row (a fixed point on screen, since
        // the chips themselves move away while scrolling).
        let firstChip = app.buttons["keyboard.improve.tone.improve"]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let rowStart = origin.withOffset(CGVector(dx: app.frame.width * 0.85, dy: firstChip.frame.midY))
        let rowEnd = origin.withOffset(CGVector(dx: app.frame.width * 0.1, dy: firstChip.frame.midY))
        for _ in 0..<4 {
            rowStart.press(forDuration: 0.05, thenDragTo: rowEnd)
        }
        settle()
        capture("60-improve-add-tone")
        addTone.tap()

        XCTAssertTrue(
            element(Identifier.tonesTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Add Tone did not open the AI Tones screen"
        )
        settle()
        capture("61-add-tone-opens-tones")
        app.buttons[Identifier.tonePrefix + "shorten"].tap()
        let update = app.buttons[Identifier.tonesUpdate]
        XCTAssertTrue(update.isEnabled, "Update should turn on after adding a tone")
        update.tap()
        // Let the screen close and the saved tones reach disk before the app is stopped.
        XCTAssertTrue(waitForDisappearance(of: element(Identifier.tonesTitle, in: app)), "Update should close the AI Tones screen")
        settle()

        // The keyboard reads the tones when Improve opens: start again without the reset.
        app.terminate()
        let relaunched = makeApp()
        relaunched.launchArguments += ["-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKSelectedLanguage", Self.defaultLanguage]
        relaunched.launch()
        let relaunchedField = relaunched.textFields[Identifier.testField]
        XCTAssertTrue(relaunchedField.waitForExistence(timeout: Timing.launchTimeout))
        relaunchedField.tap()
        type("hello", in: relaunched)
        let relaunchedImprove = relaunched.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(relaunchedImprove.waitForExistence(timeout: Timing.transitionTimeout))
        relaunchedImprove.tap()
        XCTAssertTrue(relaunched.buttons["keyboard.improve.addTone"].waitForExistence(timeout: Timing.transitionTimeout))
        let chips = relaunched.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'keyboard.improve.tone.'"))
        print("Improve chips after adding Shorten: \(chips.allElementsBoundByIndex.map(\.identifier))")
        XCTAssertTrue(
            relaunched.buttons["keyboard.improve.tone.shorten"].waitForExistence(timeout: Timing.transitionTimeout),
            "A tone added in the app should appear in the keyboard"
        )
    }

    /// Translate with dummy data: the design's sample "Kia hal hai kese hoo" becomes
    /// "How are you doing?", the language list, swap, and Replace.
    @MainActor
    func test21TranslateFlow() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("k", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The keyboard did not open")
        settle()
        for (index, word) in ["kia", "hal", "hai", "kese", "hoo"].enumerated() {
            if index > 0 {
                keyElement("key.space", in: app).tap()
            }
            type(word, in: app)
        }
        let close = app.buttons["keyboard.suggestions.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Timing.transitionTimeout), "The suggestions row is missing")
        close.tap()
        let translate = app.buttons["keyboard.toolbar.translate"]
        XCTAssertTrue(translate.waitForExistence(timeout: Timing.transitionTimeout), "Closing suggestions should show the toolbar")
        translate.tap()

        let result = element("keyboard.translate.result", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: Timing.transitionTimeout), "The translation did not appear")
        XCTAssertEqual(result.label, "How are you doing?")
        XCTAssertEqual(element("keyboard.translate.original", in: app).label, "Kia hal hai kese hoo")
        settle()
        capture("64-translate")

        app.buttons["keyboard.translate.language"].tap()
        let spanish = app.buttons["keyboard.translate.languages.es-ES"]
        XCTAssertTrue(spanish.waitForExistence(timeout: Timing.transitionTimeout), "The language list did not open")
        XCTAssertFalse(app.buttons["keyboard.translate.languages.detect"].exists, "Translate needs a target language")
        spanish.tap()
        XCTAssertTrue(
            element("keyboard.translate.result", label: "[Spanish] Kia hal hai kese hoo", in: app)
                .waitForExistence(timeout: Timing.transitionTimeout),
            "Picking Spanish should translate again"
        )
        app.buttons["keyboard.translate.language"].tap()
        app.buttons["keyboard.translate.languages.en-US"].tap()
        XCTAssertTrue(
            element("keyboard.translate.result", label: "How are you doing?", in: app)
                .waitForExistence(timeout: Timing.transitionTimeout)
        )

        app.buttons["keyboard.translate.replace"].tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboard.translate", in: app)), "Replace should close Translate")
        assertFieldText(field, equals: "How are you doing?")
    }

    /// The keyboard's languages (one Neural Key keyboard): the tip bubble under the globe the
    /// first time, a tap moves to the next language (letters and the name on the space bar),
    /// holding the globe lists them, and Add Languages opens the app's Keyboard Languages.
    @MainActor
    func test22KeyboardLanguages() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
            "-NKTestKeyboardLanguages", "en,ur,es", "-NKLanguageTip", "YES",
            "-NKSystemKeyboardAutocapitalization", "none"
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        let globe = app.descendants(matching: .any)["keyboard.toolbar.language"]
        let tip = app.descendants(matching: .any)["keyboard.languageTip"]
        for _ in 0..<2 where !globe.waitForExistence(timeout: 5) {
            if pickFromGlobeMenu(["Neural Key"], exact: true, in: app) {
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
            }
        }
        XCTAssertTrue(globe.waitForExistence(timeout: 10), "The globe button is missing")
        XCTAssertEqual(globe.value as? String, "English")

        // The tip goes by itself after 8 seconds, and a slow Mac needs longer than that to switch to
        // Neural Key above. Open the app again: the keyboard is Neural Key from the start.
        if !tip.exists {
            app.terminate()
            app.launch()
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
        }
        XCTAssertTrue(tip.waitForExistence(timeout: 8), "The first time, a tip should point at the globe")
        capture("210-language-tip")

        // Tap: English → اردو → Español → English, each with its letters.
        for (name, letter, shot) in [("اردو", "ق", "211-language-urdu"), ("Español", "ñ", "212-language-spanish"), ("English", "q", "")] {
            globe.tap()
            Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(globe.value as? String, name, "The globe should move on to \(name)")
            XCTAssertTrue(key(letter, in: app).exists, "\(name) should show its letters (\(letter))")
            if !shot.isEmpty { capture(shot) }
        }
        XCTAssertFalse(tip.exists, "The tip goes once the globe is used")

        // Hold: the list, with the language typed in now ticked; pick Urdu from it.
        globe.press(forDuration: 0.9)
        let list = app.descendants(matching: .any)["keyboard.languages"]
        XCTAssertTrue(list.waitForExistence(timeout: Timing.transitionTimeout), "Holding the globe should list the languages")
        settle()
        capture("213-language-list")
        app.descendants(matching: .any)["keyboard.languages.ur"].tap()
        XCTAssertTrue(waitForDisappearance(of: list), "Picking a language should close the list")
        XCTAssertEqual(globe.value as? String, "اردو")

        // Add Languages: the app's Keyboard Languages sheet, with Home's keyboard out of the way.
        globe.press(forDuration: 0.9)
        XCTAssertTrue(list.waitForExistence(timeout: Timing.transitionTimeout))
        app.descendants(matching: .any)["keyboard.languages.add"].tap()
        XCTAssertTrue(
            element("keyboards.title", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Add Languages should open Keyboard Languages in the app"
        )
        XCTAssertTrue(waitForDisappearance(of: globe), "The keyboard should not cover the sheet")
        settle()
        capture("214-keyboard-languages-screen")
    }

    /// The Clipboard panel: empty at first, then the text copied from Improve; long-press to
    /// pin it, tap to type it, and long-press again to delete it.
    @MainActor
    func test23ClipboardFlow() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()

        let clipboardButton = app.buttons["keyboard.toolbar.clipboard"]
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout), "The clipboard button is missing")
        clipboardButton.tap()
        XCTAssertTrue(element("keyboard.clipboard.empty", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The empty clipboard is missing")
        settle()
        capture("67-clipboard-empty")
        app.buttons["keyboard.clipboard.back"].tap()

        // Copy an Improve option: the keyboard's own copies go into the history.
        for (index, word) in ["hey", "how", "r", "u"].enumerated() {
            if index > 0 {
                keyElement("key.space", in: app).tap()
            }
            type(word, in: app)
        }
        let improve = app.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(improve.waitForExistence(timeout: Timing.transitionTimeout), "The Improve button is missing")
        improve.tap()
        let copy = app.buttons["keyboard.improve.copy.1"]
        XCTAssertTrue(copy.waitForExistence(timeout: Timing.transitionTimeout), "The Improve options did not appear")
        let option = app.buttons["keyboard.improve.option.1"].label
        copy.tap()
        app.buttons["keyboard.improve.back"].tap()
        let typed = fieldText(field)

        let close = app.buttons["keyboard.suggestions.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Timing.transitionTimeout), "The suggestions row is missing")
        close.tap()
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout))
        clipboardButton.tap()
        let item = element("keyboard.clipboard.item", in: app)
        XCTAssertTrue(item.waitForExistence(timeout: Timing.transitionTimeout), "The copied text is not in the clipboard")
        XCTAssertTrue(item.label.contains(option.components(separatedBy: ", ").last ?? option), "Clipboard shows \(item.label), copied \(option)")
        settle()
        capture("68-clipboard")

        // Clear all asks first; Cancel keeps everything.
        app.buttons["keyboard.clipboard.clear"].tap()
        let cancelClear = app.buttons["keyboard.clipboard.clearCancel"]
        XCTAssertTrue(cancelClear.waitForExistence(timeout: Timing.transitionTimeout), "Clear all should ask first")
        settle()
        capture("71-clipboard-clear")
        cancelClear.tap()
        XCTAssertTrue(waitForDisappearance(of: cancelClear), "Cancel should close the dialog")
        XCTAssertTrue(item.exists, "Cancel should keep the texts")

        item.press(forDuration: 0.8)
        let pin = app.buttons["keyboard.clipboard.pin"]
        XCTAssertTrue(pin.waitForExistence(timeout: Timing.transitionTimeout), "Long-press should show Pin and Delete")
        settle()
        capture("69-clipboard-menu")
        pin.tap()
        let pinnedItem = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND value == %@", "keyboard.clipboard.item", "Pinned"))
            .firstMatch
        XCTAssertTrue(pinnedItem.waitForExistence(timeout: Timing.transitionTimeout), "The text was not pinned")

        // The pin button: tick texts, then Done pins them (pinned ones start ticked).
        app.buttons["keyboard.clipboard.pinMode"].tap()
        XCTAssertTrue(element("keyboard.clipboard.pinGuide", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Selecting should show the guide")
        XCTAssertEqual(item.value as? String, "Selected", "A pinned text should start ticked")
        let done = app.buttons["keyboard.clipboard.pinDone"]
        XCTAssertFalse(done.isEnabled, "Done should wait until the ticks change something")
        item.tap()
        XCTAssertEqual(item.value as? String, "Not selected")
        done.tap()
        XCTAssertTrue(waitForDisappearance(of: pinnedItem), "Done should unpin the unticked text")

        app.buttons["keyboard.clipboard.pinMode"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: Timing.transitionTimeout))
        item.tap()
        XCTAssertEqual(item.value as? String, "Selected")
        settle()
        capture("70-clipboard-select")
        done.tap()
        XCTAssertTrue(pinnedItem.waitForExistence(timeout: Timing.transitionTimeout), "Done should pin the ticked text")

        item.tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboard.clipboard", in: app)), "Tapping a text should type it and close the clipboard")
        XCTAssertGreaterThan(fieldText(field).count, typed.count, "Tapping a text should type it")

        if close.waitForExistence(timeout: Timing.transitionTimeout) {
            close.tap()
        }
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout))
        clipboardButton.tap()
        XCTAssertTrue(item.waitForExistence(timeout: Timing.transitionTimeout), "A pinned text should stay")
        item.press(forDuration: 0.8)
        let delete = app.buttons["keyboard.clipboard.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: Timing.transitionTimeout))
        delete.tap()
        XCTAssertTrue(element("keyboard.clipboard.empty", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Delete should remove the text")
    }

    /// The Clipboard with texts of different lengths: a staggered two-column layout, long texts
    /// cut after four lines.
    @MainActor
    func test24ClipboardStaggered() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES",
            "-NKSampleClipboard", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        let clipboardButton = app.buttons["keyboard.toolbar.clipboard"]
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout), "The clipboard button is missing")
        clipboardButton.tap()
        let items = app.descendants(matching: .any).matching(identifier: "keyboard.clipboard.item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: Timing.transitionTimeout), "The sample texts are missing")
        XCTAssertGreaterThanOrEqual(items.count, 4, "The clipboard should show the sample texts")
        settle()
        capture("72-clipboard-staggered")

        // Selection mode on the same layout: one text ticked, the rest unticked.
        app.buttons["keyboard.clipboard.pinMode"].tap()
        XCTAssertTrue(app.buttons["keyboard.clipboard.pinDone"].waitForExistence(timeout: Timing.transitionTimeout))
        let first = items.element(boundBy: 0)
        first.tap()
        XCTAssertEqual(first.value as? String, "Selected")
        XCTAssertEqual(items.element(boundBy: 1).value as? String, "Not selected")
        settle()
        capture("73-clipboard-staggered-select")
        app.buttons["keyboard.clipboard.back"].tap()

        // The card menu on the staggered layout.
        items.element(boundBy: 1).press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["keyboard.clipboard.delete"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("74-clipboard-staggered-menu")
    }

    /// Dark mode: with the phone set to Dark, the keyboard turns dark at once (and back to
    /// light when the setting changes while it is open), on every panel.
    @MainActor
    func test25DarkMode() throws {
        guard setSimulatorAppearance("light") else {
            throw XCTSkip("Switching Light/Dark needs the CI capture helper")
        }
        addTeardownBlock { await MainActor.run { _ = self.setSimulatorAppearance("light") } }
        // Report every check, and still take the dark screenshots, when one fails.
        continueAfterFailure = true

        // Opens light with the phone in Light, then follows the setting while open.
        var app = launchHome()
        let appearance = element("keyboard.appearance", in: app)
        XCTAssertTrue(appearance.waitForExistence(timeout: Timing.transitionTimeout), "The keyboard did not open")
        XCTAssertEqual(appearance.value as? String, "Light", "With the phone in Light, the keyboard should be light")
        XCTAssertTrue(setSimulatorAppearance("dark"))
        XCTAssertTrue(waitForValue("Dark", of: appearance), "The keyboard should turn dark as soon as the phone does")
        XCTAssertTrue(setSimulatorAppearance("light"))
        XCTAssertTrue(waitForValue("Light", of: appearance), "The keyboard should turn light as soon as the phone does")
        app.terminate()

        // Opens dark with the phone in Dark: toolbar, suggestions and Improve.
        XCTAssertTrue(setSimulatorAppearance("dark"))
        app = launchHome()
        XCTAssertTrue(waitForValue("Dark", of: element("keyboard.appearance", in: app)), "With the phone in Dark, the keyboard should be dark")
        XCTAssertTrue(app.buttons["keyboard.toolbar.improve"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("75-dark-keyboard-toolbar")

        type("hello", in: app)
        keyElement("key.space", in: app).tap()
        type("there", in: app)
        let suggestionsImprove = app.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(suggestionsImprove.waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("76-dark-suggestions-row")
        suggestionsImprove.tap()
        XCTAssertTrue(element("keyboard.improve.loading", in: app).waitForExistence(timeout: Timing.transitionTimeout))
        capture("77-dark-improve-loading")
        XCTAssertTrue(app.buttons["keyboard.improve.option.3"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("78-dark-improve-options")
        app.buttons["keyboard.improve.language"].tap()
        XCTAssertTrue(app.buttons["keyboard.improve.languages.es-ES"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("79-dark-improve-languages")
        app.terminate()

        // Translate.
        app = launchHome()
        // The keyboard slides in: a tap before it settles lands on the page and closes it.
        XCTAssertTrue(key("k", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The keyboard did not open")
        settle()
        for (index, word) in ["kia", "hal", "hai", "kese", "hoo"].enumerated() {
            if index > 0 {
                keyElement("key.space", in: app).tap()
            }
            type(word, in: app)
        }
        let close = app.buttons["keyboard.suggestions.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Timing.transitionTimeout))
        close.tap()
        app.buttons["keyboard.toolbar.translate"].tap()
        XCTAssertTrue(element("keyboard.translate.result", in: app).waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("80-dark-translate")
        app.terminate()

        // The keyboard's languages (holding the globe).
        app = launchHome()
        let globe = app.descendants(matching: .any)["keyboard.toolbar.language"]
        XCTAssertTrue(globe.waitForExistence(timeout: Timing.transitionTimeout))
        globe.press(forDuration: 0.9)
        XCTAssertTrue(element("keyboard.languages", in: app).waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("81-dark-keyboard-languages")
        app.terminate()

        // Clipboard: cards, selection and the glass menu.
        app = launchHome(extraArguments: ["-NKSampleClipboard", "YES"])
        // A tap while the keyboard is still sliding in lands on a key instead.
        XCTAssertTrue(key("k", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The keyboard did not open")
        settle()
        let clipboardButton = app.buttons["keyboard.toolbar.clipboard"]
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout), "The clipboard button is missing")
        clipboardButton.tap()
        let items = app.descendants(matching: .any).matching(identifier: "keyboard.clipboard.item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("82-dark-clipboard")
        app.buttons["keyboard.clipboard.pinMode"].tap()
        XCTAssertTrue(app.buttons["keyboard.clipboard.pinDone"].waitForExistence(timeout: Timing.transitionTimeout))
        items.element(boundBy: 0).tap()
        settle()
        capture("83-dark-clipboard-select")
        app.buttons["keyboard.clipboard.back"].tap()
        items.element(boundBy: 1).press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["keyboard.clipboard.delete"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("84-dark-clipboard-menu")
        app.buttons["keyboard.clipboard.delete"].tap()
        app.buttons["keyboard.clipboard.clear"].tap()
        XCTAssertTrue(app.buttons["keyboard.clipboard.clearConfirm"].waitForExistence(timeout: Timing.transitionTimeout))
        settle()
        capture("85-dark-clipboard-clear")
    }

    /// Home's native ad: the shimmer, then Google's test ad; it comes down while the menu is open
    /// and a fresh one shows when the menu closes.
    @MainActor
    func test26HomeNativeAd() {
        continueAfterFailure = true
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKDisableInterstitial", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")

        let loading = app.descendants(matching: .any)["home.nativeAdLoading"]
        let ad = app.descendants(matching: .any)["home.nativeAd"]
        if loading.waitForExistence(timeout: 3) {
            capture("86-home-native-ad-loading")
        }
        XCTAssertTrue(ad.waitForExistence(timeout: 30), "The native ad did not load")
        settle()
        capture("87-home-native-ad")

        element(Identifier.menuButton, in: app).tap()
        // The first tap may only close the AdMob test ad's validator popup.
        if !element(Identifier.settingsTitle, in: app).waitForExistence(timeout: 3) {
            element(Identifier.menuButton, in: app).tap()
        }
        XCTAssertTrue(element(Identifier.settingsTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout), "Settings did not open")
        XCTAssertFalse(ad.exists, "The ad should come down while the menu is open")
        app.swipeRight()
        XCTAssertTrue(
            ad.waitForExistence(timeout: 30) || loading.exists,
            "Home should show a fresh ad (or its shimmer) after the menu closes"
        )
        settle()
        capture("88-home-native-ad-again")
    }

    /// The ads with live Remote Config (its `remote_config_ios` ad units, no test override): prints
    /// what AdMob answered for the native, interstitial and rewarded ads (debug builds keep it in
    /// `ads.debugLog`), and checks the Home native ad shows.
    @MainActor
    func test48LiveAds() {
        continueAfterFailure = true
        let app = makeApp(liveAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        let ad = app.descendants(matching: .any)["home.nativeAd"]
        let loaded = ad.waitForExistence(timeout: 40)
        Thread.sleep(forTimeInterval: 10)  // the interstitial and rewarded ads preload too
        capture("89-live-ads-home")
        let log = app.descendants(matching: .any)["ads.debugLog"]
        let text = log.exists ? (log.value as? String ?? "") : "(no ads.debugLog element)"
        print("[admob]\n" + text.split(separator: "\n").map { "[admob] " + $0 }.joined(separator: "\n"))
        XCTAssertTrue(loaded, "The native ad did not show; AdMob said:\n\(text)")
    }

    /// The menu button shows the interstitial ad (Google's test ad) before the menu; once closed,
    /// the menu opens, and a second tap within the interval opens the menu with no ad.
    @MainActor
    func test27MenuInterstitial() {
        continueAfterFailure = true
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        // Time for the interstitial to preload.
        Thread.sleep(forTimeInterval: 12)

        element(Identifier.menuButton, in: app).tap()
        let settingsTitle = element(Identifier.settingsTitle, in: app)
        XCTAssertFalse(settingsTitle.waitForExistence(timeout: 4), "The interstitial ad should show before the menu")
        capture("89-menu-interstitial")

        // Google's test interstitial: its close button (the name differs between ad formats).
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close' OR identifier CONTAINS[c] 'close'")).firstMatch
        if close.waitForExistence(timeout: 15) {
            close.tap()
        }
        XCTAssertTrue(settingsTitle.waitForExistence(timeout: Timing.transitionTimeout), "The menu should open after the ad is closed")
        settle()
        capture("90-menu-after-interstitial")

        app.swipeRight()
        Thread.sleep(forTimeInterval: 1)
        element(Identifier.menuButton, in: app).tap()
        XCTAssertTrue(settingsTitle.waitForExistence(timeout: Timing.transitionTimeout), "Within the interval the menu should open with no ad")
    }

    /// Get More shows Google's test rewarded ad; watched to the end, it adds the reward and the
    /// congratulations dialog shows the new balance.
    @MainActor
    /// Improve takes 3 rewrites: starting with 3, the first answer works, then the next tone
    /// shows "No rewrites left"; Translate shows it too, and its Get More goes to Home's rewarded ad.
    func test29OutOfRewrites() throws {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKStartRewrites", "3",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        for word in ["hey", "how", "r", "u"] {
            type(word, in: app)
            keyElement("key.space", in: app).tap()
        }
        app.buttons["keyboard.suggestions.improve"].tap()

        let message = element("keyboard.improve.message", in: app)
        let firstOption = app.buttons["keyboard.improve.option.1"]
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline, !firstOption.exists, !message.exists {
            Thread.sleep(forTimeInterval: 0.5)
        }
        if message.exists, message.label.contains("not configured") {
            throw XCTSkip("No Gemini API key in this build: \(message.label)")
        }
        XCTAssertTrue(firstOption.exists, "Improve should answer while 3 rewrites are left")

        let dialog = element("keyboard.rewrites.emptyDialog", in: app)
        app.buttons["keyboard.improve.tone.rephrase"].tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: Timing.transitionTimeout), "No rewrites left should show after Improve took the last 3")
        settle()
        capture("94-no-rewrites-left")
        app.buttons["keyboard.rewrites.notNow"].tap()
        XCTAssertTrue(dialog.waitForNonExistence(timeout: Timing.transitionTimeout), "Not Now should close the dialog")

        let close = app.buttons["keyboard.suggestions.close"]
        if close.waitForExistence(timeout: 3) {
            close.tap()
        }
        let translate = app.buttons["keyboard.toolbar.translate"]
        XCTAssertTrue(translate.waitForExistence(timeout: Timing.transitionTimeout), "The toolbar should show Translate")
        translate.tap()
        XCTAssertTrue(dialog.waitForExistence(timeout: Timing.transitionTimeout), "Translate should also show No rewrites left")
        app.buttons["keyboard.rewrites.getMore"].tap()
        // Ads are off in this test, so Home says no ad is available (it tried the rewarded ad).
        XCTAssertTrue(element("home.toast", in: app).waitForExistence(timeout: 15), "Get More should ask Home for the rewarded ad")
        capture("95-get-more-from-keyboard")
    }

    /// The language screen comes only once: after Done, the next launch goes from the splash
    /// straight to onboarding (the keyboard isn't added on the simulator).
    @MainActor
    func test30LanguageOnlyOnce() {
        let app = makeApp()
        app.launchArguments += ["-NKResetPreferences", "YES"]
        app.launch()
        let languageDone = element(Identifier.languageDone, in: app)
        XCTAssertTrue(languageDone.waitForExistence(timeout: Timing.launchTimeout), "A new install should show the language screen")
        languageDone.tap()
        XCTAssertTrue(element(Identifier.primaryAction, in: app).waitForExistence(timeout: Timing.transitionTimeout), "Onboarding should follow")
        app.terminate()

        let relaunched = makeApp()
        relaunched.launch()
        // Onboarding, or Home when an earlier test already set the keyboard up with Full Access.
        let onboarding = element(Identifier.primaryAction, in: relaunched)
        let home = element(Identifier.homeTitle, in: relaunched)
        let deadline = Date().addingTimeInterval(Timing.launchTimeout)
        while Date() < deadline, !onboarding.exists, !home.exists {
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(onboarding.exists || home.exists, "The next launch should open onboarding (or Home)")
        XCTAssertFalse(element(Identifier.languageDone, in: relaunched).exists, "The language screen should not come again")
        capture("96-second-launch")
    }

    /// Home's Setup has no AI Tones row (AI Tones is in Settings): Enable Keyboard, Allow Full
    /// Access, then Keyboard Languages.
    @MainActor
    func test32HomeTones() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        let keyboards = element("home.keyboards", in: app)
        XCTAssertTrue(keyboards.waitForExistence(timeout: Timing.transitionTimeout), "Setup should have Keyboard Languages")
        XCTAssertFalse(element("home.tones", in: app).exists, "AI Tones should not be on Home")
        if !keyboards.isHittable { app.swipeUp() }
        settle()
        capture("99-home-setup")
    }

    /// Remote Config says there is a newer build: Home shows "New update available"; Later
    /// closes it. Then, with fewer rewrites than `minimum_rewrite` (20), the Neural Key keyboard
    /// shows "You have 5 rewrites left" with Refill, which opens Home's rewarded ad.
    @MainActor
    func test31UpdateAndLowRewrites() {
        continueAfterFailure = true
        let updateApp = makeApp(showsUpdate: true)
        updateApp.launchArguments += [
            "-NKInitialRoute", "home", "-NKLatestVersionCode", "99", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        updateApp.launch()
        let dialog = element("update.dialog", in: updateApp)
        XCTAssertTrue(dialog.waitForExistence(timeout: Timing.launchTimeout), "New update available should show")
        settle()
        capture("97-update-dialog")
        updateApp.buttons["update.later"].tap()
        XCTAssertTrue(dialog.waitForNonExistence(timeout: Timing.transitionTimeout), "Later should close the dialog")
        updateApp.terminate()

        enableNeuralKeyKeyboard()
        enableFullAccess()
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKResetPreferences", "YES",
            "-NKStartRewrites", "5", "-NKSelectedLanguage", Self.defaultLanguage,
            // No update (the live Remote Config may force one): the chip and Refill are about rewrites.
            "-NKLatestVersionCode", "1"
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the Neural Key keyboard")
        let banner = element("keyboard.notice", in: app)
        XCTAssertTrue(banner.waitForExistence(timeout: Timing.transitionTimeout), "The toolbar chip should show (an update or 5 rewrites left)")
        settle()
        let message = banner.label
        // Low rewrites come before an ordinary (not forced) update.
        XCTAssertTrue(message.contains("5"), "The chip should say 5 rewrites left, not: \(message)")
        capture("98-keyboard-rewrites-left")
        banner.tap()
        // Refill comes in through the splash (an interstitial would show there), then Home asks
        // for the rewarded ad.
        XCTAssertTrue(element("splash.brand", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Refill should go through the splash")
        capture("98-refill-splash")
        XCTAssertTrue(element("home.toast", in: app).waitForExistence(timeout: 20), "Refill should ask Home for the rewarded ad")
    }

    /// Refill with ads on (Google's test ads): the splash shows once, then the interstitial, then
    /// Home with the rewarded ad; closing the ads must not bring the splash back. Prints the
    /// app's route, link and ad log.
    @MainActor
    func test49RefillWithAds() {
        continueAfterFailure = true
        // Settings lists Neural Key once the app has been opened.
        let first = makeApp()
        first.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage]
        first.launch()
        _ = element(Identifier.homeTitle, in: first).waitForExistence(timeout: Timing.launchTimeout)
        first.terminate()
        enableNeuralKeyKeyboard()
        enableFullAccess()
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKResetPreferences", "YES",
            "-NKStartRewrites", "5", "-NKSelectedLanguage", Self.defaultLanguage, "-NKLatestVersionCode", "1",
            // The interstitial only: the rewarded ad's video would keep the app too busy to read.
            "-NKDisableRewarded", "YES"
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        Thread.sleep(forTimeInterval: 10)  // the ads preload
        field.tap()
        XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the Neural Key keyboard")
        let chip = element("keyboard.notice", in: app)
        XCTAssertTrue(chip.waitForExistence(timeout: Timing.transitionTimeout), "The Refill chip should show")
        chip.tap()

        let splash = element("splash.brand", in: app)
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close' OR identifier CONTAINS[c] 'close'")).firstMatch
        var splashShows = 0
        var wasOnSplash = false
        var closedInterstitial = false
        let deadline = Date().addingTimeInterval(60)
        // Until the interstitial (after the splash) is closed: count the splashes. Then stop
        // touching the screen (the rewarded ad's video comes next and keeps the app busy).
        while Date() < deadline, !closedInterstitial {
            let onSplash = splash.exists
            if onSplash, !wasOnSplash {
                splashShows += 1
                capture("99-refill-ads-splash-\(splashShows)")
            }
            wasOnSplash = onSplash
            if splashShows > 0, !onSplash, close.exists {
                // The ad slides in first: a tap during the slide does nothing. Tap once it has
                // settled, and again (no rewarded ad in this test) until it's gone.
                Thread.sleep(forTimeInterval: 3)
                capture("99-refill-ads-interstitial")
                let closeBy = Date().addingTimeInterval(15)
                while close.exists, Date() < closeBy {
                    if close.isHittable { close.tap() }
                    Thread.sleep(forTimeInterval: 2)
                }
                closedInterstitial = !close.exists
                wasOnSplash = splash.exists
                break
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(closedInterstitial, "The interstitial should show after the splash")
        // A few seconds after the interstitial closes: the splash must not come back.
        let watchUntil = Date().addingTimeInterval(6)
        while Date() < watchUntil {
            if splash.exists, !wasOnSplash {
                splashShows += 1
                capture("99-refill-ads-splash-\(splashShows)")
            }
            wasOnSplash = splash.exists
            Thread.sleep(forTimeInterval: 0.5)
        }
        capture("99-refill-ads-end")
        let log = app.descendants(matching: .any)["ads.debugLog"]
        let text = log.exists ? (log.value as? String ?? "") : "(no ads.debugLog element)"
        print("[admob]\n" + text.split(separator: "\n").map { "[admob] " + $0 }.joined(separator: "\n"))
        XCTAssertEqual(splashShows, 1, "Refill should show the splash once")
        let afterRefill = text.components(separatedBy: "URL: neuralkey://rewrites").last ?? ""
        XCTAssertEqual(afterRefill.components(separatedBy: "Splash: started").count - 1, 1, "The splash should run once, not again when the ad closes")
        XCTAssertTrue(afterRefill.contains("Route: splash → home"), "Refill should end on Home")
    }

    /// Settings' Privacy Policy and Share App, and Premium's Terms of Use and Privacy Policy,
    /// open (Safari inside the app, the share sheet).
    @MainActor
    func test50LegalLinks() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        element(Identifier.menuButton, in: app).tap()
        XCTAssertTrue(element(Identifier.settingsTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout), "Settings did not open")

        let done = app.buttons["Done"]
        func checkPage(_ id: String, _ name: String) {
            let row = element(id, in: app)
            var swipes = 0
            while !row.isHittable, swipes < 4 { app.swipeUp(); swipes += 1 }
            row.tap()
            XCTAssertTrue(done.waitForExistence(timeout: 15), "\(name) should open in Safari")
            Thread.sleep(forTimeInterval: 4)  // the page loads
            capture("99-legal-\(name)")
            if done.exists { done.tap() }
            XCTAssertTrue(waitForDisappearance(of: done), "\(name): Done should close Safari")
        }
        checkPage("settings.privacy", "settings-privacy")

        element("settings.share", in: app).tap()
        let shareSheet = app.otherElements["ActivityListView"]
        let copy = app.buttons["Copy"]
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline, !shareSheet.exists, !copy.exists { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertTrue(shareSheet.exists || copy.exists, "Share App should open the share sheet")
        capture("99-legal-share")
        app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 1)
        if app.buttons["Close"].exists { app.buttons["Close"].tap() }

        var swipes = 0
        let upgrade = element("settings.upgrade", in: app)
        while !upgrade.isHittable, swipes < 4 { app.swipeDown(); swipes += 1 }
        upgrade.tap()
        XCTAssertTrue(element(Identifier.premiumClose, in: app).waitForExistence(timeout: Timing.transitionTimeout), "Premium did not open")
        checkPage("premium.terms", "premium-terms")
        checkPage("premium.privacy", "premium-privacy")
    }

    /// A forced update comes before low rewrites: with 5 rewrites left and a forced update to
    /// build 99, the keyboard's chip says Update.
    @MainActor
    func test34ForceUpdateFirst() {
        continueAfterFailure = true
        enableNeuralKeyKeyboard()
        enableFullAccess()
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKResetPreferences", "YES",
            "-NKStartRewrites", "5", "-NKForceUpdate", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the Neural Key keyboard")
        let chip = element("keyboard.notice", in: app)
        XCTAssertTrue(chip.waitForExistence(timeout: Timing.transitionTimeout), "The toolbar chip should show")
        settle()
        XCTAssertTrue(chip.label.localizedCaseInsensitiveContains("update"), "A forced update should come first, not: \(chip.label)")
        capture("98-keyboard-force-update-chip")
    }

    /// The phone's own keyboard for every app language (set by SIM_KEYBOARDS on CI), in the app's
    /// test field with the system keyboard, so its layout and word suggestions are the reference
    /// for Neural Key's keyboard in that language: each is captured empty and after a word.
    @MainActor
    func test37NativeLanguageKeyboards() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        var seen: [String] = []
        for (step, menuNames) in Self.menuNames.enumerated() {
            if step > 0, !pickFromGlobeMenu(menuNames, in: app) {
                print("Keyboard menu has none of \(menuNames)")
                continue
            }
            dismissKeyboardIntro(in: app)
            dismissSwitchKeyboardsTip(in: app)
            settle()
            let labels = app.keys.allElementsBoundByIndex.map(\.label).filter { !$0.hasPrefix("Padding") }
            let name = nativeKeyboardName(labels: labels, in: app)
            print("Keyboard \(step) (\(menuNames[0])): \(name) | keys: \(labels.prefix(45).joined(separator: " "))")
            guard !seen.contains(name), name != "neuralkey" else { continue }
            seen.append(name)
            capture("140-native-\(name)")
            if ["urdu", "hindi", "arabic"].contains(name) {
                // Urdu's and Hindi's shift layers have the rest of the letters (ٹ ڈ ڑ ں…).
                let shift = app.buttons["shift"].firstMatch
                if shift.exists {
                    shift.tap()
                    settle()
                    let shifted = app.keys.allElementsBoundByIndex.map(\.label).filter { !$0.hasPrefix("Padding") }
                    print("Keyboard \(name) shifted | keys: \(shifted.prefix(45).joined(separator: " "))")
                    capture("140-native-\(name)-shift")
                    shift.tap()
                }
            }
            if let word = Self.sampleWords[name] {
                typeNative(word, in: app)
                Thread.sleep(forTimeInterval: 1.5)
                print("Keyboard \(name) typed \(word): field '\(field.value as? String ?? "")'")
                capture("141-native-\(name)-typed")
                clearNative(field, in: app)
            }
        }
        print("Native keyboards seen: \(seen.joined(separator: ", "))")
        XCTAssertGreaterThanOrEqual(seen.count, 10, "Expected the 10 language keyboards and Emoji, saw: \(seen)")

        // Neural Key's own keyboard for each language, the same way (empty, then the same word),
        // to compare with the native one: 142-neuralkey-<language>, 143-…-typed.
        for (language, code) in Self.neuralKeyKeyboards {
            let keyboardName = "Neural Key \(language)"
            guard showNeuralKeyLanguage(code, in: app) else {
                XCTFail("\(keyboardName) did not show")
                continue
            }
            settle()
            let letters = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'keyboard.key.'"))
                .allElementsBoundByIndex
                .map { String($0.identifier.dropFirst("keyboard.key.".count)) }
                .filter { $0.count == 1 }
            print("Neural Key \(language): \(letters.joined(separator: " "))")
            for expected in Self.languageKeys[language] ?? [] {
                XCTAssertTrue(key(expected, in: app).exists, "\(keyboardName) has no \(expected) key")
            }
            capture("142-neuralkey-\(language)")
            if let word = Self.sampleWords[language] {
                for character in word {
                    let letter = key(String(character), in: app)
                    if letter.exists { letter.tap() } else { print("No Neural Key key for '\(character)'") }
                }
                Thread.sleep(forTimeInterval: 1)
                XCTAssertEqual((field.value as? String)?.lowercased(), word, "\(keyboardName) typed something else")
                capture("143-neuralkey-\(language)-typed")
                let delete = keyElement("key.delete", in: app)
                for _ in word { delete.tap() }
            }
        }
    }

    /// A new install starts in the phone's language, and the language list shows it first and
    /// selected, then English, then the phone region's language: a phone in Pakistan set to
    /// English gives English, Urdu; one in Saudi Arabia set to Hindi gives Hindi, English, Arabic.
    @MainActor
    func test38RegionLanguageFirst() {
        for (phone, region, expected, shot) in [
            ("en", "PK", ["english", "urdu"], "150-language-region-pakistan"),
            ("hi", "SA", ["hindi", "english", "arabic"], "151-language-hindi-in-saudi-arabia"),
            ("ar", "SA", ["arabic", "english"], "152-language-arabic"),
            ("es", "MX", ["spanish", "english"], ""),
            ("en", "IN", ["english", "hindi"], "")
        ] {
            let app = makeApp()
            // No language chosen yet (an empty -NKSelectedLanguage hides any stored choice).
            app.launchArguments += [
                "-NKInitialRoute", "language", "-NKSelectedLanguage", "", "-NKRegion", region,
                "-AppleLanguages", "(\(phone))", "-AppleLocale", "\(phone)_\(region)"
            ]
            app.launch()
            let options = Self.languages.map { element(Identifier.languageOption($0), in: app) }
            XCTAssertTrue(options[0].waitForExistence(timeout: Timing.launchTimeout), "Language list is missing")
            let order = Self.languages.indices.sorted { options[$0].frame.minY < options[$1].frame.minY }.map { Self.languages[$0] }
            XCTAssertEqual(Array(order.prefix(expected.count)), expected, "Phone in \(phone), region \(region)")
            XCTAssertTrue(options[Self.languages.firstIndex(of: expected[0])!].isSelected, "\(expected[0]) should be selected")
            if !shot.isEmpty { capture(shot) }
            app.terminate()
        }
    }

    /// On a new install the keyboard starts with the phone's language, English next on the globe,
    /// then the region's language: Home › Keyboard Languages shows those turned on, the phone's
    /// language first.
    @MainActor
    func test47NewInstallKeyboards() {
        continueAfterFailure = true
        for (phone, region, expectedOn, shot) in [
            ("en", "PK", ["en", "ur"], "153-new-install-keyboards-pakistan"),
            ("hi", "SA", ["hi", "en", "ar"], "154-new-install-keyboards-hindi-in-saudi-arabia"),
            ("ar", "SA", ["ar", "en"], "155-new-install-keyboards-arabic"),
            ("es", "ES", ["es", "en"], ""),
            ("pt", "BR", ["pt", "en"], ""),
            ("de", "DE", ["de", "en"], ""),
            ("en", "IN", ["en", "hi"], "")
        ] {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKSelectedLanguage", "", "-NKNewInstall", "YES", "-NKRegion", region,
                "-AppleLanguages", "(\(phone))", "-AppleLocale", "\(phone)_\(region)"
            ]
            app.launch()
            let row = element("home.keyboards", in: app)
            XCTAssertTrue(row.waitForExistence(timeout: Timing.launchTimeout), "Home has no Keyboards row")
            if !row.isHittable { app.swipeUp() }
            row.tap()
            XCTAssertTrue(element("keyboards.title", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Keyboards did not open")
            let codes = ["en", "ur", "de", "fr", "es", "pt", "ru", "ar", "hi"]
            let options = codes.map { element("keyboards.option.\($0)", in: app) }
            let order = codes.indices.sorted { options[$0].frame.minY < options[$1].frame.minY }.map { codes[$0] }
            XCTAssertEqual(Array(order.prefix(expectedOn.count)), expectedOn, "Phone in \(phone), region \(region): order")
            let on = codes.filter { code in
                let value = options[codes.firstIndex(of: code)!].value as? String
                return value == "1" || code == "en"
            }
            XCTAssertEqual(Set(on), Set(expectedOn), "Phone in \(phone), region \(region): keyboards turned on")
            if !shot.isEmpty { capture(shot) }
            app.terminate()
        }
    }

    /// A new install on phones set to each language: the language screen (the phone's language
    /// first and selected, English next), the keyboard list (which keyboards are on, in order),
    /// and Home with the keyboard open (which keyboard comes up first).
    /// 200-<case>-1-language, -2-keyboards, -3-keyboard.
    @MainActor
    func test51PhoneLanguages() {
        continueAfterFailure = true
        // (case, phone language, region, language list order, keyboards on in order, a key only the first keyboard has)
        let cases: [(String, String, String, [String], [String], String?)] = [
            ("urdu-pk", "ur", "PK", ["urdu", "english"], ["ur", "en"], "ے"),
            ("hindi-in", "hi", "IN", ["hindi", "english"], ["hi", "en"], "ौ"),
            ("arabic-sa", "ar", "SA", ["arabic", "english"], ["ar", "en"], "ض"),
            ("french-fr", "fr", "FR", ["french", "english"], ["fr", "en"], nil),
            ("spanish-es", "es", "ES", ["spanish", "english"], ["es", "en"], "ñ"),
            ("portuguese-br", "pt-BR", "BR", ["portuguese", "english"], ["pt", "en"], nil),
            ("chinese-cn", "zh-Hans", "CN", ["chinese", "english"], ["en"], "q"),
            ("english-pk", "en", "PK", ["english", "urdu"], ["en", "ur"], "q"),
            ("english-in", "en", "IN", ["english", "hindi"], ["en", "hi"], "q"),
            ("english-us", "en", "US", ["english"], ["en"], "q")
        ]
        for (name, phone, region, languageOrder, keyboardsOn, marker) in cases {
            let locale = "\(phone.replacingOccurrences(of: "-", with: "_").components(separatedBy: "_")[0])_\(region)"
            let phoneArgs = ["-NKRegion", region, "-AppleLanguages", "(\(phone))", "-AppleLocale", locale]

            // 1. The language screen of a new install.
            let app = makeApp()
            app.launchArguments += ["-NKInitialRoute", "language", "-NKSelectedLanguage", "", "-NKNewInstall", "YES"] + phoneArgs
            app.launch()
            let options = Self.languages.map { element(Identifier.languageOption($0), in: app) }
            XCTAssertTrue(options[0].waitForExistence(timeout: Timing.launchTimeout), "\(name): language list is missing")
            let order = Self.languages.indices.sorted { options[$0].frame.minY < options[$1].frame.minY }.map { Self.languages[$0] }
            print("[phone] \(name): language list \(order.prefix(4).joined(separator: ", "))")
            XCTAssertEqual(Array(order.prefix(languageOrder.count)), languageOrder, "\(name): language list order")
            if let first = Self.languages.firstIndex(of: languageOrder[0]) {
                XCTAssertTrue(options[first].isSelected, "\(name): \(languageOrder[0]) should be selected")
            }
            settle()
            capture("200-\(name)-1-language")
            app.terminate()

            // 2. Keyboard Languages, and 3. the keyboard on Home, right after the install.
            let home = makeApp()
            home.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", "", "-NKNewInstall", "YES", "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES"] + phoneArgs
            home.launch()
            let row = element("home.keyboards", in: home)
            XCTAssertTrue(row.waitForExistence(timeout: Timing.launchTimeout), "\(name): Home has no Keyboards row")
            if !row.isHittable { home.swipeUp() }
            row.tap()
            XCTAssertTrue(element("keyboards.title", in: home).waitForExistence(timeout: Timing.transitionTimeout), "\(name): Keyboards did not open")
            let codes = ["en", "ur", "de", "fr", "es", "pt", "ru", "ar", "hi"]
            let rows = codes.map { element("keyboards.option.\($0)", in: home) }
            let rowOrder = codes.indices.sorted { rows[$0].frame.minY < rows[$1].frame.minY }.map { codes[$0] }
            let on = rowOrder.filter { code in code == "en" || (rows[codes.firstIndex(of: code)!].value as? String) == "1" }
            print("[phone] \(name): keyboards on \(on.joined(separator: ", "))")
            XCTAssertEqual(on, keyboardsOn, "\(name): keyboards turned on, in order")
            settle()
            capture("200-\(name)-2-keyboards")

            home.terminate()
            let typing = makeApp()
            typing.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", "", "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES"] + phoneArgs
            typing.launch()
            let field = typing.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "\(name): test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            if let marker {
                XCTAssertTrue(key(marker, in: typing).waitForExistence(timeout: 5), "\(name): the first keyboard should be \(keyboardsOn[0])")
            }
            settle()
            capture("200-\(name)-3-keyboard")
            typing.terminate()
        }
    }

    /// Taps in the empty space around the keys reach the nearest key, on the iPhone's keyboard and
    /// on ours: left of Q, in the gap between Q and W (each half), between two rows, and under the
    /// last row. Then the bubble over a pressed key, iPhone vs ours: 170-touch-<keyboard>-bubble.
    /// Adding the keyboard and allowing Full Access in one visit to Settings goes straight to
    /// Home (no Full Access step), which shows Full Access on; turning it off from Home shows it off.
    @MainActor
    func test53FullAccessInOneTrip() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "onboarding", "-NKResetPreferences", "YES"]
        app.launch()
        let primaryAction = element(Identifier.primaryAction, in: app)
        XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Onboarding did not appear")
        primaryAction.tap()
        XCTAssertTrue(
            element(Identifier.pageIndicator, label: "Page 2 of 3", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Add Keyboard step did not appear"
        )

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(openSettings(from: app, settings: settings), "Open Settings did not open the Settings app")
        openKeyboardSettings(in: settings)
        let keyboardSwitch = settings.switches["Neural Key"]
        XCTAssertTrue(keyboardSwitch.waitForExistence(timeout: Timing.transitionTimeout), "NeuralKey keyboard switch is missing")
        turnOn(keyboardSwitch)
        XCTAssertTrue(waitUntilOn(keyboardSwitch), "NeuralKey keyboard did not turn on")
        let fullAccessSwitch = settings.switches["Allow Full Access"]
        XCTAssertTrue(fullAccessSwitch.waitForExistence(timeout: Timing.transitionTimeout), "Allow Full Access switch is missing")
        turnOn(fullAccessSwitch)
        let allow = settings.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: Timing.transitionTimeout) {
            allow.tap()
        }
        XCTAssertTrue(waitUntilOn(fullAccessSwitch), "Full Access did not turn on")
        settle()
        capture("180-one-trip-settings")

        relaunch(app)
        XCTAssertFalse(
            element(Identifier.splashBrand, in: app).waitForExistence(timeout: 2),
            "Back from Settings the app should not show the splash again"
        )
        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "After adding the keyboard and Full Access in one go, the app should go to Home"
        )
        XCTAssertTrue(app.staticTexts["Full Access Allowed ✓"].waitForExistence(timeout: 3), "Home should show Full Access as allowed")
        settle()
        capture("181-one-trip-home")

        // Home › Allow Full Access › off.
        let row = element("home.allowFullAccess", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: Timing.transitionTimeout), "Home's Full Access row is missing")
        row.tap()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: Timing.launchTimeout), "Home did not open Settings")
        openKeyboardSettings(in: settings)
        XCTAssertTrue(fullAccessSwitch.waitForExistence(timeout: Timing.transitionTimeout), "Allow Full Access switch is missing")
        if switchIsOn(fullAccessSwitch) == true {
            fullAccessSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: fullAccessSwitch)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: Timing.transitionTimeout), .completed, "Full Access did not turn off")
        relaunch(app)
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not come back")
        XCTAssertTrue(app.staticTexts["Full Access Not Allowed"].waitForExistence(timeout: 3), "Home should show Full Access as off")
        settle()
        capture("182-home-full-access-off")
    }

    /// The first time Home opens (after setup), iOS asks about notifications, then an ad shows.
    @MainActor
    func test54NotificationPromptThenAd() throws {
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "onboarding", "-NKResetPreferences", "YES",
            "-NKSkipKeyboardSetup", "YES", "-NKAsksNotifications", "YES"
        ]
        app.launch()
        let primaryAction = element(Identifier.primaryAction, in: app)
        for page in 1...3 {
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Onboarding page \(page) did not appear")
            settle()
            primaryAction.tap()
        }
        let home = element(Identifier.homeTitle, in: app)
        if !home.waitForExistence(timeout: Timing.launchTimeout) {
            capture("183-no-home")
            print("Home did not open after setup:\n\(app.debugDescription)")
            XCTFail("Home did not open after setup")
            return
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        continueFromPermissionSheet(app)
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "iOS did not ask about notifications on Home")
        capture("183-notification-prompt")
        allow.tap()

        // The ad covers the app, hiding its log element: either means it is up.
        let deadline = Date().addingTimeInterval(25)
        var isShown = false
        while Date() < deadline, !isShown {
            let log = debugLog(app)
            isShown = log.isEmpty || log.contains("Interstitial: shown")
            if !isShown { Thread.sleep(forTimeInterval: 1) }
        }
        if !isShown {
            print("Ad log: \(debugLog(app))")
            throw XCTSkip("AdMob had no test interstitial to show this time")
        }
        Thread.sleep(forTimeInterval: 2)
        capture("184-ad-after-notifications")
    }

    /// Analytics: a new user's setup sends each funnel step once, in order (and where they left
    /// the app), then the notifications prompt, Premium and the keyboard's features. Debug
    /// builds send nothing to Firebase; the hidden log element lists what would be sent.
    @MainActor
    func test62AnalyticsEvents() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += ["-NKResetPreferences", "YES", "-NKSkipKeyboardSetup", "YES", "-NKAsksNotifications", "YES"]
        app.launch()
        let log = app.descendants(matching: .any)["ads.debugLog"]
        func events() -> String { log.value as? String ?? "" }
        func expect(_ names: [String], _ message: String, line: UInt = #line) {
            let deadline = Date().addingTimeInterval(8)
            while Date() < deadline, !names.allSatisfy(events().contains) {
                Thread.sleep(forTimeInterval: 0.5)
            }
            let text = events()
            for event in names where !text.contains(event) {
                XCTFail("\(message): \(event) was not sent", line: line)
            }
        }

        // Splash, then the language screen; leaving the app there is counted.
        let done = element(Identifier.languageDone, in: app)
        XCTAssertTrue(done.waitForExistence(timeout: 20), "Language screen did not appear")
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()
        XCTAssertTrue(done.waitForExistence(timeout: Timing.launchTimeout), "Language screen did not come back")
        expect(["Analytics: setup_01_splash", "Analytics: setup_02_language_screen", "Analytics: setup_left screen=language_selection"], "Language screen")

        done.tap()
        let primaryAction = element(Identifier.primaryAction, in: app)
        for page in 1...3 {
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Onboarding page \(page) did not appear")
            settle()
            primaryAction.tap()
        }
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not open after setup")
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        continueFromPermissionSheet(app)
        if allow.waitForExistence(timeout: 10) {
            allow.tap()
            expect(["Analytics: notification_prompt_shown", "Analytics: notification_permission granted=1"], "Notifications")
        } else {
            // An earlier test already answered it.
            print("Notifications: no prompt (answered before)")
        }
        expect([
            "Analytics: setup_03_language_chosen", "Analytics: setup_04_welcome", "Analytics: setup_05_add_keyboard",
            "Analytics: setup_06_add_keyboard_tap", "Analytics: setup_08_full_access", "Analytics: setup_09_full_access_tap",
            "Analytics: setup_11_home", "Analytics: onboarding_complete"
        ], "Setup")
        let funnel = events().components(separatedBy: "\n").filter { $0.range(of: #"^Analytics: setup_\d\d_"#, options: .regularExpression) != nil }
        print("Funnel events: \(funnel)")
        XCTAssertEqual(funnel, funnel.sorted(), "The funnel steps should arrive in order")
        XCTAssertEqual(Set(funnel).count, funnel.count, "Each funnel step should be sent once")

        // The welcome notification's banner covers the top of Home: let it come and go.
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .descendants(matching: .any)["NotificationShortLookView"].firstMatch
        if banner.waitForExistence(timeout: 5) {
            _ = waitForDisappearance(of: banner, timeout: 15)
        }

        // Premium: where it opened from, a plan picked, closed.
        element(Identifier.premiumButton, in: app).tap()
        let yearly = app.descendants(matching: .any)["premium.plan.yearly"]
        let monthly = app.descendants(matching: .any)["premium.plan.monthly"]
        XCTAssertTrue(yearly.waitForExistence(timeout: Timing.transitionTimeout), "Premium did not open")
        settle()
        (yearly.isSelected ? monthly : yearly).tap()
        app.descendants(matching: .any)["premium.close"].tap()
        expect(["Analytics: paywall_view source=home_crown", "Analytics: plan_selected plan=", "Analytics: paywall_close plan="], "Premium")

        // The keyboard's emoji panel: sent when the app goes to the background.
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        let emoji = keyElement("key.emoji", in: app)
        if emoji.waitForExistence(timeout: 5) {
            emoji.tap()
            settle()
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 2)
            app.activate()
            expect(["Analytics: feature_used feature=emoji where=app"], "Keyboard")
        } else {
            XCTFail("The keyboard's emoji key is missing")
        }
        print("Analytics log:\n\(events())")
        capture("187-analytics-home")
    }

    // MARK: - Guide videos (HLS from Firebase Storage)

    /// The per-language HLS onboarding video (the default link is now one MP4 for every language).
    private static let hlsOnboardingLink = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/videos%2FNeuralKey-Onboarding-HLS%2F{language}%2Fmaster.m3u8?alt=media"

    private static let videoLanguages: [(app: String, folder: String)] = [
        ("english", "en"), ("arabic", "ar"), ("spanish", "es"), ("french", "fr"),
        ("german", "de"), ("portuguese", "pt-BR"), ("russian", "ru"),
    ]

    /// A new user's app with the guide videos on (they are off in other tests).
    @MainActor
    private func makeVideoApp(language: String? = nil, extra: [String] = [], showsAds: Bool = false, fastClock: Bool = true) -> XCUIApplication {
        let app = makeApp(showsAds: showsAds)
        app.launchArguments += ["-NKResetPreferences", "YES", "-NKSkipKeyboardSetup", "YES", "-NKGuideVideos", "YES", "-NKGuideVideoNoPlayback", "YES"]
        if fastClock {
            app.launchArguments += ["-NKGuideVideoFastClock", "YES"]
        }
        if let language {
            app.launchArguments += ["-NKSelectedLanguage", language]
        }
        app.launchArguments += extra
        return app
    }

    @MainActor
    private func debugLog(_ app: XCUIApplication) -> String {
        // Not there while an ad covers the app.
        // The snapshot looks first without failing the test; its own value is cut at 512 characters.
        let log = app.descendants(matching: .any)["ads.debugLog"]
        guard (try? log.snapshot()) != nil, log.exists else { return "" }
        return log.value as? String ?? ""
    }

    @MainActor
    private func waitForLog(_ text: String, in app: XCUIApplication, timeout: TimeInterval = 15) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if debugLog(app).contains(text) { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// From the splash through the language screen to the welcome page's Continue.
    @MainActor
    private func continuePastWelcome(_ app: XCUIApplication, pick language: String? = nil) {
        let done = element(Identifier.languageDone, in: app)
        XCTAssertTrue(done.waitForExistence(timeout: 20), "Language screen did not appear")
        if let language {
            element(Identifier.languageOption(language), in: app).tap()
            settle()
        }
        done.tap()
        let primaryAction = element(Identifier.primaryAction, in: app)
        XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Welcome did not appear")
        settle()
        primaryAction.tap()
    }

    /// Waits for the video on screen to play (its spinner gone); false when it never does.
    @MainActor
    private func waitForVideoToPlay(_ app: XCUIApplication, timeout: TimeInterval = 25) -> Bool {
        let video = app.descendants(matching: .any)["guide.video"]
        let loading = app.descendants(matching: .any)["guide.loading"]
        guard video.waitForExistence(timeout: 10) else { return false }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !loading.exists { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }

    /// The video plays with no Skip and no X; at its end the X shows, and tapping it goes on.
    /// (Debug tests run the video's clock four times faster.)
    @MainActor
    private func closeVideoAtEnd(_ app: XCUIApplication, shot: String? = nil, _ name: String) {
        let video = app.descendants(matching: .any)["guide.video"]
        let close = app.descendants(matching: .any)["guide.close"]
        XCTAssertFalse(app.descendants(matching: .any)["guide.skip"].exists, "\(name): there should be no Skip")
        XCTAssertFalse(close.exists, "\(name): the X showed before the end")
        // Up to the 38-second onboarding video on the real clock.
        XCTAssertTrue(close.waitForExistence(timeout: 50), "\(name): no X at the end of the video")
        XCTAssertTrue(video.exists, "\(name): the video should stay on screen until the X")
        if let shot {
            Thread.sleep(forTimeInterval: 0.6)
            capture(shot)
        }
        close.tap()
        XCTAssertTrue(waitForDisappearance(of: video), "\(name): the X did not close the video")
    }

    /// The onboarding video in each of the seven languages: preloaded during the splash in the
    /// app's language (the splash waits for it), shown between the welcome page and the setup
    /// steps; no Skip, the X at the end goes on to them. Home's video loads during setup.
    @MainActor
    func test63OnboardingVideoLanguages() {
        continueAfterFailure = true
        for (language, folder) in Self.videoLanguages {
            let app = makeVideoApp(language: language)
            app.launch()
            XCTAssertTrue(
                waitForLog("video_preload_started language=\(folder) video_type=onboarding", in: app, timeout: 20),
                "\(language): the onboarding video did not start loading during the splash"
            )
            XCTAssertTrue(waitForLog("Splash: video wait ended", in: app, timeout: 20), "\(language): the splash did not wait for the video")
            continuePastWelcome(app)
            XCTAssertTrue(waitForVideoToPlay(app), "\(language): the onboarding video did not play")
            let video = app.descendants(matching: .any)["guide.video"]
            XCTAssertEqual(video.value as? String, "onboarding \(folder)", "\(language): wrong video")
            Thread.sleep(forTimeInterval: 2)
            capture("190-onboarding-video-\(folder)")
            let log = debugLog(app)
            XCTAssertTrue(log.contains("video_started language=\(folder)"), "\(language): video_started missing")
            // Preloaded: the screen used the same player (one preload, no second start).
            XCTAssertEqual(
                log.components(separatedBy: "video_preload_started language=\(folder) video_type=onboarding").count - 1, 1,
                "\(language): loaded more than once"
            )
            // Home's video already loading in the background.
            XCTAssertTrue(log.contains("video_preload_started language=\(folder) video_type=after_setup"), "\(language): after-setup video not preloading")
            closeVideoAtEnd(app, shot: folder == "en" || folder == "ar" ? "190b-onboarding-video-end-\(folder)" : nil, language)
            XCTAssertTrue(
                waitForLog("setup_05_add_keyboard", in: app, timeout: 8),
                "\(language): setup did not go on after the video"
            )
            XCTAssertTrue(waitForLog("video_completed language=\(folder)", in: app), "\(language): video_completed missing")
            capture("191-after-onboarding-video-\(folder)")
            app.terminate()
        }
    }

    /// The video's language: the phone's language (regional forms too) when no app language
    /// was picked, English when there is no video in it, and the newly picked one when the user
    /// changes language on the language screen (the earlier preparation is dropped).
    @MainActor
    func test64VideoLanguageDetection() {
        continueAfterFailure = true
        let phones = [
            ("en-GB", "en"), ("ar-SA", "ar"), ("es-MX", "es"), ("fr-CA", "fr"), ("de-DE", "de"),
            ("pt-PT", "pt-BR"), ("pt-BR", "pt-BR"), ("ru-RU", "ru"), ("hi-IN", "en"),
        ]
        for (phone, folder) in phones {
            let app = makeVideoApp(extra: ["-AppleLanguages", "(\(phone))"])
            app.launch()
            XCTAssertTrue(
                waitForLog("video_preload_started language=\(folder) video_type=onboarding", in: app, timeout: 20),
                "Phone in \(phone): expected the \(folder) video. Log: \(debugLog(app))"
            )
            app.terminate()
        }

        // Picked on the language screen: French instead of English (per-language HLS videos).
        let app = makeVideoApp(language: "english", extra: ["-NKRemote.onboarding_video_url", Self.hlsOnboardingLink])
        app.launch()
        continuePastWelcome(app, pick: "french")
        XCTAssertTrue(waitForVideoToPlay(app), "The French video did not play")
        XCTAssertEqual(app.descendants(matching: .any)["guide.video"].value as? String, "onboarding fr")
        let log = debugLog(app)
        XCTAssertTrue(log.contains("video_preload_started language=en video_type=onboarding"), "English should load first")
        XCTAssertTrue(log.contains("video_preload_started language=fr video_type=onboarding"), "French should load after the change")
        capture("192-onboarding-video-picked-fr")
        app.terminate()
    }

    /// After setup: iOS's notifications prompt first, then (once it is answered, Allow or Don't
    /// Allow) the after-setup video, then the ad; never at the same time. The video pauses in
    /// the background and goes on after; the X at the end closes it. Nothing plays again later.
    @MainActor
    func test65AfterSetupVideoAfterPrompt() {
        continueAfterFailure = true
        // The real clock: the 20-second video is still playing after the trip to the background.
        let app = makeVideoApp(language: "english", extra: ["-NKAsksNotifications", "YES"], showsAds: true, fastClock: false)
        app.launch()
        continuePastWelcome(app)
        if waitForVideoToPlay(app) {
            closeVideoAtEnd(app, "onboarding")
        }
        let primaryAction = element(Identifier.primaryAction, in: app)
        for page in 2...3 {
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Setup page \(page) did not appear")
            settle()
            primaryAction.tap()
        }
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not open")

        let alerts = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts
        let video = app.descendants(matching: .any)["guide.video"]
        let answer = ProcessInfo.processInfo.environment["NK_NOTIFICATION_ANSWER"] == "allow" ? "Allow" : "Don’t Allow"
        continueFromPermissionSheet(app)
        if alerts.firstMatch.waitForExistence(timeout: 10) {
            XCTAssertFalse(video.exists, "The video should wait for the notifications answer")
            capture("193-prompt-before-video")
            let button = alerts.buttons[answer].exists ? alerts.buttons[answer] : alerts.buttons.element(boundBy: answer == "Allow" ? 1 : 0)
            button.tap()
            print("Notifications: answered \(answer)")
        } else {
            print("Notifications: answered in an earlier test, no prompt")
        }
        XCTAssertTrue(waitForVideoToPlay(app), "The after-setup video did not play after the prompt")
        XCTAssertEqual(video.value as? String, "after_setup en")
        Thread.sleep(forTimeInterval: 2)
        capture("194-after-setup-video")

        // Background and back: it pauses and goes on.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.activate()
        XCTAssertTrue(video.waitForExistence(timeout: 5), "The video should still be there after the background")

        // To the end: the X; then the ad (Google's test interstitial).
        closeVideoAtEnd(app, shot: "194b-after-setup-video-end", "after setup")
        let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close' OR identifier CONTAINS[c] 'close'")).firstMatch
        if close.waitForExistence(timeout: 15) {
            capture("195a-ad-after-video")
            // The first tap may only close the test ad's validator popup.
            let logElement = app.descendants(matching: .any)["ads.debugLog"]
            for _ in 0..<4 where !logElement.exists {
                if close.exists { close.tap() }
                Thread.sleep(forTimeInterval: 1.5)
            }
        } else {
            print("Interstitial: none after the video (no ad loaded)")
        }
        XCTAssertTrue(waitForLog("video_type=after_setup", in: app, timeout: 10), "after-setup events missing")
        let log = debugLog(app)
        let lines = log.components(separatedBy: "\n")
        let completedLine = lines.firstIndex { $0.contains("video_completed") && $0.contains("video_type=after_setup") }
        XCTAssertNotNil(completedLine, "video_completed for the after-setup video missing")
        // The ad after the video, never during it.
        if let completedLine, let shownLine = lines.firstIndex(where: { $0.contains("Interstitial: shown") }) {
            XCTAssertTrue(completedLine < shownLine, "The ad showed before the video ended")
        }
        if let prompt = log.range(of: "notification_permission"), let started = log.range(of: "video_started language=en video_type=after_setup") {
            XCTAssertTrue(prompt.lowerBound < started.lowerBound, "The video started before the prompt was answered")
        }
        capture("195-home-after-video")
        app.terminate()

        // Opened again (and from Home): no video replays.
        let again = makeApp()
        again.launchArguments += ["-NKGuideVideos", "YES", "-NKInitialRoute", "home"]
        again.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: again).waitForExistence(timeout: Timing.launchTimeout))
        Thread.sleep(forTimeInterval: 4)
        XCTAssertFalse(again.descendants(matching: .any)["guide.video"].exists, "A video played again")
        XCTAssertFalse(debugLog(again).contains("video_preload_started"), "A returning user should load no video")
        again.terminate()
    }

    /// Plays a video from Apple's own HLS sample (no Firebase, no playlist loader) and the
    /// Firebase one: which of the two plays on this simulator.
    @MainActor
    func test67VideoPlaybackSources() {
        continueAfterFailure = true
        let sources = [
            ("apple", "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"),
            ("firebase", "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/videos%2FNeuralKey-Onboarding-HLS%2F{language}%2Fmaster.m3u8?alt=media"),
        ]
        for (name, link) in sources {
            let app = makeVideoApp(language: "english", extra: ["-NKRemote.onboarding_video_url", link, "-NKRemote.video_preload_timeout_seconds", "25"])
            app.launch()
            continuePastWelcome(app)
            let played = waitForVideoToPlay(app, timeout: 30)
            print("Video source \(name): played=\(played)")
            XCTAssertTrue(played, "\(name): did not play")
            Thread.sleep(forTimeInterval: 3)
            capture("197-video-source-\(name)")
            app.terminate()
        }
    }

    /// A video that can't play never holds the user up: a language without a video falls back
    /// to English; a missing video, an unreachable server and a server that never answers each
    /// close the video and go on with setup.
    @MainActor
    func test66VideoFailuresGoOn() {
        continueAfterFailure = true
        let missing = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/videos%2FNoSuchVideo%2F{language}%2Fmaster.m3u8?alt=media"
        let cases: [(name: String, language: String, extra: [String], expect: String)] = [
            ("fallback", "hindi", ["-NKRemote.video_supported_languages", "en,ar,es,fr,de,pt-BR,ru,hi",
                                   "-NKRemote.onboarding_video_url", Self.hlsOnboardingLink], "video_fallback_used"),
            ("missing", "english", ["-NKRemote.onboarding_video_url", missing], "error_category=http_404"),
            ("unreachable", "english", ["-NKRemote.onboarding_video_url", "https://127.0.0.1:9/{language}/master.m3u8"], "video_failed"),
            // The splash waits its longest (15 s) for it, then setup goes on without it.
            ("no answer", "english", ["-NKRemote.onboarding_video_url", "https://10.255.255.1/{language}/master.m3u8", "-NKRemote.video_preload_timeout_seconds", "4"], "video wait ended after 20"),
        ]
        for test in cases {
            let app = makeVideoApp(language: test.language, extra: test.extra)
            app.launch()
            continuePastWelcome(app)
            if test.name == "fallback" {
                XCTAssertTrue(waitForVideoToPlay(app), "fallback: the English video did not play")
                XCTAssertEqual(app.descendants(matching: .any)["guide.video"].value as? String, "onboarding en")
                capture("196-video-fallback-en")
                closeVideoAtEnd(app, "fallback")
            }
            XCTAssertTrue(
                waitForLog("setup_05_add_keyboard", in: app, timeout: 30),
                "\(test.name): setup did not go on"
            )
            XCTAssertTrue(waitForLog(test.expect, in: app), "\(test.name): \(test.expect) missing. Log: \(debugLog(app))")
            XCTAssertFalse(debugLog(app).contains("firebasestorage"), "\(test.name): a link was logged")
            app.terminate()
        }
    }

    /// Back from Settings with the keyboard and Full Access on (iOS restarts the app): Home at
    /// once, then iOS's notifications prompt, then an ad, as when setup reaches Home.
    @MainActor
    func test61FullAccessTripPromptThenAd() {
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "onboarding", "-NKResetPreferences", "YES", "-NKAsksNotifications", "YES"
        ]
        app.launch()
        let primaryAction = element(Identifier.primaryAction, in: app)
        XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Onboarding did not appear")
        primaryAction.tap()
        XCTAssertTrue(
            element(Identifier.pageIndicator, label: "Page 2 of 3", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Add Keyboard step did not appear"
        )
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(openSettings(from: app, settings: settings), "Open Settings did not open the Settings app")
        openKeyboardSettings(in: settings)
        let keyboardSwitch = settings.switches["Neural Key"]
        XCTAssertTrue(keyboardSwitch.waitForExistence(timeout: Timing.transitionTimeout), "NeuralKey keyboard switch is missing")
        turnOn(keyboardSwitch)
        let fullAccessSwitch = settings.switches["Allow Full Access"]
        XCTAssertTrue(fullAccessSwitch.waitForExistence(timeout: Timing.transitionTimeout), "Allow Full Access switch is missing")
        turnOn(fullAccessSwitch)
        let allowFullAccess = settings.alerts.buttons["Allow"]
        if allowFullAccess.waitForExistence(timeout: Timing.transitionTimeout) {
            allowFullAccess.tap()
        }
        XCTAssertTrue(waitUntilOn(fullAccessSwitch), "Full Access did not turn on")

        relaunch(app)
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not open")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        continueFromPermissionSheet(app)
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "Back from Settings, iOS did not ask about notifications on Home")
        capture("185-trip-notification-prompt")
        guard allow.exists else { return }
        allow.tap()
        // Then the ad (a test video ad can keep the simulator too busy to read the app's
        // elements, so this only takes a picture of the screen).
        Thread.sleep(forTimeInterval: 8)
        capture("186-trip-ad")
    }

    /// Starts the app again after iOS ended it (Full Access changed), as a normal launch.
    @MainActor
    private func relaunch(_ app: XCUIApplication) {
        if let index = app.launchArguments.firstIndex(of: "-NKResetPreferences"), index + 1 < app.launchArguments.count {
            app.launchArguments[index + 1] = "NO"
        }
        if let index = app.launchArguments.firstIndex(of: "-NKInitialRoute"), index + 1 < app.launchArguments.count {
            app.launchArguments.removeSubrange(index...(index + 1))
        }
        if app.state == .notRunning {
            app.launch()
        } else {
            app.activate()
        }
    }

    @MainActor
    func test52KeyTouchAreasAndBubble() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func tapAt(_ x: CGFloat, _ y: CGFloat) {
            origin.withOffset(CGVector(dx: x, dy: y)).tap()
            Thread.sleep(forTimeInterval: 0.4)
        }
        func text() -> String { (field.value as? String ?? "").lowercased() }

        for (name, menuName) in [("native", "English (US)"), ("neuralkey", "Neural Key")] {
            guard pickFromGlobeMenu([menuName], exact: true, in: app) else {
                XCTFail("\(menuName) is not in the keyboard list")
                continue
            }
            dismissKeyboardIntro(in: app)
            dismissSwitchKeyboardsTip(in: app)
            Thread.sleep(forTimeInterval: 1.5)
            func keyFrame(_ letter: String) -> CGRect {
                if name == "native" {
                    let lower = app.keys[letter], upper = app.keys[letter.uppercased()]
                    return (lower.exists ? lower : upper).frame
                }
                return key(letter, in: app).frame
            }
            let space = name == "native" ? app.keys["space"].frame : keyElement("key.space", in: app).frame
            let q = keyFrame("q"), w = keyFrame("w"), a = keyFrame("a")
            print("[touch] \(name): q \(q) w \(w) a \(a) space \(space)")
            guard q.width > 0, w.width > 0, a.width > 0, space.width > 0 else {
                XCTFail("\(name): keys not found")
                continue
            }
            let gapMid = (q.maxX + w.minX) / 2
            let rowGapMid = (q.maxY + a.minY) / 2
            let checks: [(String, CGFloat, CGFloat, String)] = [
                ("left of Q", max(q.minX - 3, 1), q.midY, "q"),
                ("gap, Q's half", gapMid - 1, q.midY, "q"),
                ("gap, W's half", gapMid + 1, q.midY, "w"),
                ("between rows, under Q", q.midX, rowGapMid - 2, "q"),
                ("between rows, over A", a.midX, rowGapMid + 2, "a"),
                // The lowest point the keyboard owns (iOS's globe row below belongs to iOS).
                ("under the space bar", space.midX, space.maxY - 1.5, " ")
            ]
            for (label, x, y, expected) in checks {
                let before = text()
                tapAt(x, y)
                let after = text()
                let typed = after.hasPrefix(before) ? String(after.dropFirst(before.count)) : after
                print("[touch] \(name) \(label) at (\(Int(x)), \(Int(y))): typed '\(typed)'")
                // The iPhone's keyboard guesses the key from the typing (a tap in a gap can go
                // either way), so only ours is held to the nearest key.
                if name == "neuralkey" {
                    XCTAssertEqual(typed, expected, "\(name): a tap \(label) should type '\(expected)'")
                }
            }
            // The bubble: hold G (middle row) and W (top row) and take the screenshot from
            // another thread while each is held.
            for letter in ["g", "w"] {
                let frame = keyFrame(letter)
                nonisolated(unsafe) var shot: XCUIScreenshot?
                let done = DispatchSemaphore(value: 0)
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.35) {
                    shot = XCUIScreen.main.screenshot()
                    done.signal()
                }
                origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY)).press(forDuration: 0.9)
                _ = done.wait(timeout: .now() + 5)
                let suffix = letter == "g" ? "bubble" : "bubble-top"
                if let shot {
                    let attachment = XCTAttachment(screenshot: shot)
                    attachment.name = "170-touch-\(name)-\(suffix)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    if let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty {
                        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent("170-touch-\(name)-\(suffix).png"))
                    }
                } else {
                    print("[touch] \(name): no \(suffix) screenshot")
                }
            }
            if name == "native" { clearNative(field, in: app) } else { keyElement("key.delete", in: app).press(forDuration: 3) }
        }
    }

    /// The iPhone's English keyboard and Neural Key's, in light and in dark, empty (capitals) and
    /// after one letter (small letters): 160-look-<native|neuralkey>-<light|dark>[-lower]. CI's
    /// keyboard_look.py measures both (key colour, key height, row gaps, letter size) and lists
    /// every difference.
    @MainActor
    func test39KeyboardLookLightDark() {
        continueAfterFailure = true
        defer { XCUIDevice.shared.appearance = .light }
        for (appearance, mode) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = appearance
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
                "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
                "-NKSystemKeyboardAppearance", mode
            ]
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            for (name, menuName, exact) in [("native", "English (US)", true), ("neuralkey", "Neural Key", true)] {
                guard pickFromGlobeMenu([menuName], exact: exact, in: app) else {
                    XCTFail("\(menuName) is not in the keyboard list (\(mode))")
                    continue
                }
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
                // The keyboard switches a moment after the menu closes: wait for it.
                let ours = key("q", in: app)
                let deadline = Date().addingTimeInterval(8)
                while Date() < deadline, ours.exists == (name == "native") {
                    Thread.sleep(forTimeInterval: 0.5)
                }
                XCTAssertEqual(ours.exists, name == "neuralkey", "\(menuName) did not show (\(mode))")
                settle()
                capture("160-look-\(name)-\(mode)")
                if name == "native" {
                    typeNative("a", in: app)
                } else {
                    key("a", in: app).tap()
                }
                settle()
                capture("160-look-\(name)-\(mode)-lower")
                if name == "native" {
                    clearNative(field, in: app)
                } else {
                    keyElement("key.delete", in: app).tap()
                }
            }
            app.terminate()
        }
    }

    /// Every kind of field an app can have (text, e-mail, web address, search, number pad, decimal
    /// pad, phone, numbers) and the 123 and #+= keys, on the iPhone's English keyboard and on
    /// Neural Key: 170-field-<kind>-<native|neuralkey>, 171-layer-<123|symbols>-<…>.
    @MainActor
    func test40FieldTypesAndLayers() {
        continueAfterFailure = true
        for kind in ["text", "email", "url", "search", "number", "decimal", "phone", "numbers"] {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
                "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
                "-NKSystemKeyboardType", kind
            ]
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            for (name, menuName, exact) in [("native", "English (US)", true), ("neuralkey", "Neural Key", true)] {
                // The globe under the keyboard is there for number pads too.
                if !pickFromGlobeMenu([menuName], exact: exact, in: app) {
                    print("Field \(kind): \(menuName) is not in the keyboard list")
                }
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
                settle()
                let labels = app.keys.allElementsBoundByIndex.map(\.label).filter { !$0.hasPrefix("Padding") }
                let ours = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier BEGINSWITH 'keyboard.key.'"))
                    .allElementsBoundByIndex.map { String($0.identifier.dropFirst("keyboard.key.".count)) }
                print("Field \(kind) \(name) | keys: \(labels.joined(separator: " ")) | ours: \(ours.joined(separator: " "))")
                capture("170-field-\(kind)-\(name)")
                if kind == "text" {
                    // The 123 and #+= layers (the iPhone's keys are "numbers", "symbols", "letters").
                    func layerKey(_ native: [String], _ ours: String) -> XCUIElement {
                        name == "native"
                            ? app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", native)).firstMatch
                            : keyElement("key.layer.\(ours)", in: app)
                    }
                    let numbersKey = layerKey(["numbers", "123"], "123")
                    if numbersKey.exists {
                        numbersKey.tap()
                        settle()
                        print("Layer 123 \(name) | keys: \(app.keys.allElementsBoundByIndex.map(\.label).joined(separator: " "))")
                        capture("171-layer-123-\(name)")
                        let symbolsKey = layerKey(["symbols", "more", "#+="], "#+=")
                        if symbolsKey.exists {
                            symbolsKey.tap()
                            settle()
                            print("Layer symbols \(name) | keys: \(app.keys.allElementsBoundByIndex.map(\.label).joined(separator: " "))")
                            capture("171-layer-symbols-\(name)")
                        } else {
                            print("No #+= key on \(name)")
                        }
                        let back = layerKey(["letters", "ABC"], "ABC")
                        if back.exists { back.tap() }
                    } else {
                        print("No 123 key on \(name)")
                    }
                }
            }
            app.terminate()
        }
    }

    /// Home › Keyboard Languages lists every language the keyboard types in, each with a switch:
    /// the app language's first, then English, then the phone region's (Pakistan: اردو).
    @MainActor
    func test41HomeKeyboards() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage, "-NKRegion", "PK"]
        app.launch()
        let row = element("home.keyboards", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: Timing.launchTimeout), "Home has no Keyboards row")
        if !row.isHittable { app.swipeUp() }
        capture("180-home-keyboards-row")
        row.tap()
        XCTAssertTrue(element("keyboards.title", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Keyboards did not open")
        let codes = ["ur", "en", "de", "fr", "es", "pt", "ru", "ar", "hi"]
        let options = codes.map { element("keyboards.option.\($0)", in: app) }
        XCTAssertTrue(options.allSatisfy(\.exists), "Keyboard Languages should list every language")
        let order = codes.indices.sorted { options[$0].frame.minY < options[$1].frame.minY }.map { codes[$0] }
        XCTAssertEqual(Array(order.prefix(2)), ["en", "ur"], "App in English in Pakistan: English, then اردو")
        settle()
        capture("181-home-keyboards")

        // The app's blue switches: German on, then off again. English has none.
        XCTAssertFalse(app.switches["keyboards.option.en"].exists, "English can't be turned off")
        let german = app.switches["keyboards.option.de"]
        let wasOn = switchIsOn(german) == true
        for isOn in [!wasOn, wasOn] {
            german.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            settle()
            XCTAssertEqual(switchIsOn(german), isOn, "The switch should turn \(isOn ? "on" : "off")")
            if isOn != wasOn { capture("181-home-keyboards-german") }
        }
        // A tap above the sheet closes it too; what was chosen stays.
        let title = element("keyboards.title", in: app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        XCTAssertTrue(waitForDisappearance(of: title), "A tap outside should close the sheet")
        XCTAssertTrue(element(Identifier.homeTitle, in: app).exists, "Home should be under the sheet")
        row.tap()
        XCTAssertTrue(title.waitForExistence(timeout: Timing.transitionTimeout), "The sheet did not open again")
        element("keyboards.done", in: app).tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboards.title", in: app)), "The X should close the sheet")
        app.terminate()

        for language in ["urdu", "arabic", "german", "portuguese"] {
            let app = makeApp()
            app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", language, "-NKRegion", "PK"]
            app.launch()
            let row = element("home.keyboards", in: app)
            XCTAssertTrue(row.waitForExistence(timeout: Timing.launchTimeout), "\(language): Home has no Keyboards row")
            if !row.isHittable { app.swipeUp() }
            row.tap()
            XCTAssertTrue(element("keyboards.title", in: app).waitForExistence(timeout: Timing.transitionTimeout), "\(language): Keyboards did not open")
            settle()
            capture("182-home-keyboards-\(language)")
            app.terminate()
        }
    }

    /// Every layout of every language, the iPhone's keyboard next to Neural Key's, in light and
    /// in dark: letters, shift, 123 and #+=. Captured as 190-<language>-<light|dark>-<layer>-<native|neuralkey>;
    /// scripts/ci/layout_sheets.py puts them side by side (one sheet a language).
    @MainActor
    func test42EveryLayoutLightDark() {
        continueAfterFailure = true
        defer { XCUIDevice.shared.appearance = .light }
        let nativeMenus: [String: ([String], Bool)] = [
            "english": (["English (US)"], true), "german": (["Deutsch", "German"], false),
            "french": (["Français", "French"], false), "spanish": (["Español", "Spanish"], false),
            "portuguese": (["Português", "Portuguese"], false), "urdu": (["اردو", "Urdu"], false),
            "russian": (["Русская", "Русский", "Russian"], false), "arabic": (["العربية", "Arabic"], false),
            "hindi": (["हिन्दी", "Hindi"], false)
        ]
        let firstKeys = ["urdu": "ق", "russian": "й", "arabic": "ض", "hindi": "ौ"]
        for (appearance, mode) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = appearance
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
                "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
                "-NKSystemKeyboardAppearance", mode
            ] + Self.allKeyboardLanguages
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            for (language, code) in Self.neuralKeyKeyboards {
                guard let entry = nativeMenus[language] else { continue }
                let (menu, exact) = entry
                for side in ["native", "neuralkey"] {
                    let ourFirstKey = key(firstKeys[language] ?? "q", in: app)
                    var shown = false
                    for _ in 0..<2 where !shown {
                        if side == "neuralkey" {
                            shown = showNeuralKeyLanguage(code, in: app) && ourFirstKey.waitForExistence(timeout: 10)
                            continue
                        }
                        guard pickFromGlobeMenu(menu, exact: exact, in: app) else { continue }
                        dismissKeyboardIntro(in: app)
                        dismissSwitchKeyboardsTip(in: app)
                        do {
                            // The keyboard switches a moment after the menu closes.
                            let deadline = Date().addingTimeInterval(8)
                            while Date() < deadline, ourFirstKey.exists { Thread.sleep(forTimeInterval: 0.5) }
                            shown = !ourFirstKey.exists
                        }
                    }
                    guard shown else {
                        print("Layouts \(language) \(mode): the \(side) keyboard did not show")
                        continue
                    }
                    settle()
                    let name = "190-\(language)-\(mode)"
                    capture("\(name)-letters-\(side)")
                    func layoutKey(labels: [String], ours: NSPredicate) -> XCUIElement {
                        app.descendants(matching: .any)
                            .matching(side == "native" ? NSPredicate(format: "label IN %@", labels) : ours)
                            .firstMatch
                    }
                    func ourKey(_ prefix: String) -> NSPredicate {
                        NSPredicate(format: "identifier BEGINSWITH %@", "keyboard.\(prefix)")
                    }
                    let shift = side == "native"
                        ? nativeRowStartKey(in: app) ?? app.buttons["shift"].firstMatch
                        : layoutKey(labels: [], ours: ourKey("key.shift"))
                    if shift.exists {
                        shift.tap()
                        settle()
                        capture("\(name)-shift-\(side)")
                        shift.tap()
                        settle()
                    } else {
                        print("Layouts \(language) \(side): no shift key")
                    }
                    let numbers = layoutKey(labels: Self.nativeNumbersLabels, ours: ourKey("key.layer.123"))
                    guard numbers.exists else {
                        print("Layouts \(language) \(side): no 123 key")
                        continue
                    }
                    numbers.tap()
                    settle()
                    capture("\(name)-123-\(side)")
                    if side == "native" {
                        print("Layouts \(language) native 123 | keys: \(app.keys.allElementsBoundByIndex.map(\.label).joined(separator: " "))")
                    }
                    let symbols = side == "native"
                        ? nativeRowStartKey(in: app) ?? app.buttons["symbols"].firstMatch
                        : layoutKey(labels: [], ours: ourKey("key.layer.#+="))
                    if symbols.exists {
                        symbols.tap()
                        settle()
                        capture("\(name)-symbols-\(side)")
                        if side == "native" {
                            print("Layouts \(language) native #+= | keys: \(app.keys.allElementsBoundByIndex.map(\.label).joined(separator: " "))")
                        }
                    } else {
                        print("Layouts \(language) \(side): no #+= key")
                    }
                    let letters = layoutKey(
                        labels: ["letters", "ABC"],
                        ours: NSPredicate(format: "identifier BEGINSWITH 'keyboard.key.layer.' AND NOT (identifier CONTAINS '123') AND NOT (identifier CONTAINS '#+=')")
                    )
                    if letters.exists {
                        letters.tap()
                        settle()
                    }
                }
            }
            app.terminate()
        }
    }

    /// The iPhone's 123 key in each language ("numbers", "Zahlen", "цифры", "أعداد"…).
    private static let nativeNumbersLabels = [
        "numbers", "123", "Zahlen", "nombres", "números", "цифры", "أعداد", "संख्याएँ", "نمبرات", "数字"
    ]

    /// The iPhone's delete key in each language.
    private static let nativeDeleteLabels = [
        "delete", "Löschen", "supprimer", "suprimir", "apagar", "Удалить", "حذف", "डिलीट करें", "删除"
    ]

    /// The first key of the iPhone keyboard's delete row: shift on letters, #+= on 123 (their
    /// names change with the language). Nil when that row starts with a letter (Arabic).
    @MainActor
    private func nativeRowStartKey(in app: XCUIApplication) -> XCUIElement? {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return nil }
        let delete = keyboard.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", Self.nativeDeleteLabels)).firstMatch
        guard delete.exists else { return nil }
        let row = delete.frame.midY
        let candidates = keyboard.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType == %d OR elementType == %d", XCUIElement.ElementType.key.rawValue, XCUIElement.ElementType.button.rawValue))
            .allElementsBoundByIndex
            .filter { abs($0.frame.midY - row) < 12 && $0.frame.width > 0 }
        guard let first = candidates.min(by: { $0.frame.minX < $1.frame.minX }),
              first.label.count > 1, first.frame.minX < delete.frame.minX else { return nil }
        return first
    }

    /// Neural Key's language keyboards, by their name in the globe's list.
    /// The emoji panel next to the iPhone's emoji keyboard, light and dark: the panel, every
    /// category's tab, scrolling, typing an emoji, skin tones, search, Recent, delete and ABC.
    @MainActor
    func test43EmojiPanel() {
        continueAfterFailure = true
        defer { XCUIDevice.shared.appearance = .light }
        for (appearance, mode) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            XCUIDevice.shared.appearance = appearance
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
                "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
                "-NKSystemKeyboardAppearance", mode
            ]
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)

            // The iPhone's emoji keyboard.
            if pickFromGlobeMenu(["English (US)"], exact: true, in: app) {
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
                settle()
                let nativeEmoji = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label IN %@", ["Emoji", "emoji"])).firstMatch
                if nativeEmoji.waitForExistence(timeout: 5) {
                    nativeEmoji.tap()
                    settle()
                    capture("200-emoji-\(mode)-native")
                } else {
                    print("Emoji \(mode): no emoji key on the iPhone keyboard")
                }
            }

            // Neural Key's emoji panel.
            let ourQ = key("q", in: app)
            var shown = false
            for _ in 0..<2 where !shown {
                guard pickFromGlobeMenu(["Neural Key"], exact: true, in: app) else { continue }
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
                shown = ourQ.waitForExistence(timeout: 10)
            }
            guard shown else {
                XCTFail("Emoji \(mode): Neural Key did not show")
                app.terminate()
                continue
            }
            keyElement("key.emoji", in: app).tap()
            let panel = app.descendants(matching: .any)["keyboard.emoji"]
            XCTAssertTrue(panel.waitForExistence(timeout: 5), "Emoji \(mode): the emoji panel did not open")
            settle()
            capture("200-emoji-\(mode)-neuralkey")

            let items = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.item")
            print("Emoji \(mode): \(items.count) emoji on screen, first: \(items.firstMatch.label)")
            let before = (field.value as? String) ?? ""
            if items.firstMatch.exists {
                items.firstMatch.tap()
                settle()
            }
            let after = (field.value as? String) ?? ""
            XCTAssertNotEqual(before, after, "Emoji \(mode): tapping an emoji typed nothing")
            print("Emoji \(mode): field is now \(after)")

            // Every category's tab puts its title at the top of the list and lights up; the row
            // of tabs follows (the last ones start past the keyboard's edge).
            func tab(_ category: String) -> XCUIElement {
                app.descendants(matching: .any)["keyboard.emoji.tab.\(category)"]
            }
            let header = app.descendants(matching: .any)["keyboard.emoji.back"]
            for category in ["smileys", "people", "animals", "food", "travel", "activity", "objects", "symbols", "flags"] {
                XCTAssertTrue(tab(category).exists, "Emoji \(mode): no \(category) tab")
                tab(category).tap()
                settle()
                let title = app.descendants(matching: .any)["keyboard.emoji.title.\(category)"]
                let below = title.exists ? title.frame.minY - header.frame.maxY : .infinity
                print("Emoji \(mode): \(category) title \(below) pt below the header, selected \(tab(category).isSelected)")
                XCTAssertTrue(below > -4 && below < 16, "Emoji \(mode): the \(category) tab did not scroll to its title")
                XCTAssertTrue(tab(category).isSelected, "Emoji \(mode): the \(category) tab is not lit up")
                if ["people", "animals", "flags"].contains(category) {
                    capture("201-emoji-\(mode)-\(category)")
                }
            }

            // Scrolling lights up the category in view: Smileys until People's title is at the top.
            tab("smileys").tap()
            settle()
            for _ in 0..<12 where !tab("people").isSelected {
                let next = app.descendants(matching: .any)["keyboard.emoji.title.people"]
                if next.exists { print("Emoji \(mode): People's title is \(next.frame.minY - header.frame.maxY) pt below the header") }
                panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                    .press(forDuration: 0.05, thenDragTo: panel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
                settle()
            }
            XCTAssertTrue(tab("people").isSelected, "Emoji \(mode): scrolling down did not light up People")
            XCTAssertLessThan(app.descendants(matching: .any)["keyboard.emoji.title.people"].frame.minY, header.frame.maxY + 40,
                              "Emoji \(mode): People lit up before it reached the top")
            capture("201-emoji-\(mode)-scrolled")

            // Skin tones: long-press 👋 (after a pick it shows in the picked tone, as on the iPhone).
            tab("people").tap()
            settle()
            let waves = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == 'keyboard.emoji.item' AND label IN %@",
                                      ["👋", "👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"]))
            // The last one: once used, 👋 is in Recent too, which comes first.
            var wave: XCUIElement { waves.element(boundBy: max(waves.count - 1, 0)) }
            // On screen: its middle inside the panel (off-screen emoji have no hit point).
            func onScreen(_ element: XCUIElement) -> Bool {
                guard element.exists else { return false }
                let frame = element.frame
                return !frame.isEmpty && panel.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
            }
            if onScreen(wave) {
                wave.press(forDuration: 0.8)
                settle()
                capture("202-emoji-\(mode)-skin-tones")
                let tones = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.tone")
                print("Emoji \(mode): \(tones.count) skin tones")
                XCTAssertEqual(tones.count, 6, "Emoji \(mode): 👋 should have its 5 skin tones")
                if tones.count > 3 {
                    tones.element(boundBy: 3).tap()
                    settle()
                }
            } else {
                XCTFail("Emoji \(mode): 👋 not found")
            }

            // Search: the letter keys type into it.
            let search = app.descendants(matching: .any)["keyboard.emoji.search"]
            if search.exists {
                search.tap()
                XCTAssertTrue(key("h", in: app).waitForExistence(timeout: 5), "Emoji \(mode): no keys for the search")
                for letter in ["h", "e", "a", "r", "t"] {
                    key(letter, in: app).tap()
                }
                settle()
                capture("203-emoji-\(mode)-search")
                let searchField = app.descendants(matching: .any)["keyboard.emoji.searchField"]
                print("Emoji \(mode): search \(searchField.value as? String ?? "?")")
                let results = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.result")
                print("Emoji \(mode): \(results.count) results, first \(results.firstMatch.label)")
                XCTAssertGreaterThan(results.count, 0, "Emoji \(mode): searching heart found nothing")
                let typed = (field.value as? String) ?? ""
                if results.firstMatch.exists {
                    results.firstMatch.tap()
                    settle()
                }
                XCTAssertNotEqual(typed, (field.value as? String) ?? "", "Emoji \(mode): a search result typed nothing")
                app.descendants(matching: .any)["keyboard.emoji.searchBack"].tap()
                XCTAssertTrue(panel.waitForExistence(timeout: 5), "Emoji \(mode): Back did not return to the emoji panel")
                settle()
                capture("204-emoji-\(mode)-recent")
                print("Emoji \(mode): field is now \((field.value as? String) ?? "")")
            }

            // Recent: the last emoji typed first, with its skin tones on long press.
            XCTAssertTrue(app.descendants(matching: .any)["keyboard.emoji.title.recent"].exists, "Emoji \(mode): no Recent")
            let recentWave = waves.firstMatch
            if onScreen(recentWave) {
                recentWave.press(forDuration: 0.8)
                settle()
                capture("204-emoji-\(mode)-recent-skin-tones")
                let tones = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.tone")
                XCTAssertEqual(tones.count, 6, "Emoji \(mode): 👋 in Recent should have its skin tones")
                if tones.count > 5 { tones.element(boundBy: 5).tap() }
                settle()
                XCTAssertTrue(((field.value as? String) ?? "").hasSuffix("👋🏿"), "Emoji \(mode): the tone picked in Recent was not typed")
                tab("recent").tap()
                settle()
                XCTAssertEqual(items.firstMatch.label, "👋🏿", "Emoji \(mode): Recent does not start with the last emoji typed")
            } else {
                XCTFail("Emoji \(mode): 👋 is not in Recent")
            }

            // Delete removes the last emoji; ABC and Back return to the keys.
            let full = (field.value as? String) ?? ""
            app.descendants(matching: .any)["keyboard.emoji.delete"].tap()
            settle()
            XCTAssertEqual((field.value as? String) ?? "", String(full.dropLast()), "Emoji \(mode): delete did not remove one emoji")
            app.descendants(matching: .any)["keyboard.emoji.abc"].tap()
            XCTAssertTrue(ourQ.waitForExistence(timeout: 5), "Emoji \(mode): ABC did not return to the keys")
            keyElement("key.emoji", in: app).tap()
            XCTAssertTrue(panel.waitForExistence(timeout: 5), "Emoji \(mode): the emoji panel did not open again")
            settle()
            app.descendants(matching: .any)["keyboard.emoji.back"].tap()
            XCTAssertTrue(ourQ.waitForExistence(timeout: 5), "Emoji \(mode): Back did not return to the keys")
            app.terminate()
        }
    }

    /// Home's own keyboard (before Neural Key is added in Settings) has every emoji too: the app reads
    /// the lists from the keyboard's framework.
    @MainActor
    func test99InAppEmoji() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        let emojiKey = keyElement("key.emoji", in: app)
        XCTAssertTrue(emojiKey.waitForExistence(timeout: Timing.transitionTimeout), "Home's keyboard has no emoji key")
        emojiKey.tap()
        let items = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.item")
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 5), "The emoji panel is empty")
        settle()
        capture("207-emoji-in-app")
    }

    /// The emoji panel with the phone on its side, in Safari (our app is portrait only).
    @MainActor
    func test88EmojiPanelLandscape() {
        continueAfterFailure = true
        defer { XCUIDevice.shared.orientation = .portrait }
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        Thread.sleep(forTimeInterval: 3)
        // Upright first: on its side, Safari's first-launch sheet can't be closed and the globe's
        // menu is hard to reach.
        XCTAssertTrue(focusSafariAddressBar(safari), "Could not open the keyboard in Safari")
        let ourQ = key("q", in: safari)
        // English: an earlier test may have left Neural Key in another language.
        for _ in 0..<3 where !ourQ.exists {
            _ = showNeuralKeyLanguage("en", in: safari)
            _ = ourQ.waitForExistence(timeout: 10)
        }
        guard ourQ.exists else { return XCTFail("Could not switch to Neural Key") }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 3)
        if !ourQ.exists {
            XCTAssertTrue(focusSafariAddressBar(safari), "Could not open the keyboard in Safari on its side")
        }
        guard ourQ.waitForExistence(timeout: 10) else { return XCTFail("Neural Key did not show on its side") }
        settle()
        keyElement("key.emoji", in: safari).tap()
        let panel = safari.descendants(matching: .any)["keyboard.emoji"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5), "The emoji panel did not open")
        settle()
        capture("207-emoji-landscape")
        safari.descendants(matching: .any)["keyboard.emoji.tab.animals"].tap()
        settle()
        capture("207-emoji-landscape-animals")
        safari.descendants(matching: .any)["keyboard.emoji.back"].tap()
        XCTAssertTrue(key("q", in: safari).waitForExistence(timeout: 5), "Back did not return to the keys")
    }

    /// The emoji panel on every Neural Key keyboard: it opens, an emoji types, and searching on
    /// the keyboard's own letters finds emoji by that language's words, as on the iPhone
    /// (205-emoji-<language>, 206-…-search).
    @MainActor
    func test44EmojiEveryKeyboard() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)

        var passed: [String] = []
        for (language, code) in Self.neuralKeyKeyboards {
            let keyboardName = "Neural Key \(language)"
            let emojiKey = keyElement("key.emoji", in: app)
            guard showNeuralKeyLanguage(code, in: app), emojiKey.exists else {
                XCTFail("\(keyboardName) did not show")
                continue
            }
            settle()
            emojiKey.tap()
            let items = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.item")
            guard items.firstMatch.waitForExistence(timeout: 5) else {
                XCTFail("\(keyboardName): the emoji panel did not open")
                continue
            }
            settle()
            capture("205-emoji-\(language)")
            let before = (field.value as? String) ?? ""
            items.firstMatch.tap()
            settle()
            let typed = (field.value as? String) ?? ""
            XCTAssertNotEqual(before, typed, "\(keyboardName): tapping an emoji typed nothing")

            // Search with this keyboard's letters, in its language.
            let word = Self.emojiSearchWords[language] ?? "happy"
            app.descendants(matching: .any)["keyboard.emoji.search"].tap()
            var missing: [String] = []
            for scalar in word.unicodeScalars {
                let letter = key(String(scalar), in: app)
                if letter.waitForExistence(timeout: 3) { letter.tap() } else { missing.append(String(scalar)) }
            }
            XCTAssertTrue(missing.isEmpty, "\(keyboardName): no keys for \(missing) while searching")
            settle()
            capture("206-emoji-\(language)-search")
            let results = app.descendants(matching: .any).matching(identifier: "keyboard.emoji.result")
            let found = results.allElementsBoundByIndex.prefix(8).map(\.label).joined()
            print("Emoji \(language): search '\(word)' found \(results.count): \(found)")
            XCTAssertGreaterThan(results.count, 0, "\(keyboardName): searching '\(word)' found nothing")
            if results.firstMatch.exists {
                let beforeResult = (field.value as? String) ?? ""
                results.firstMatch.tap()
                settle()
                XCTAssertNotEqual(beforeResult, (field.value as? String) ?? "", "\(keyboardName): the result typed nothing")
            }
            if results.count > 0 && missing.isEmpty { passed.append(language) }

            // Back to the letters for the next keyboard.
            app.descendants(matching: .any)["keyboard.emoji.searchBack"].tap()
            settle()
            app.descendants(matching: .any)["keyboard.emoji.back"].tap()
            settle()
            if let value = field.value as? String, !value.isEmpty {
                let delete = keyElement("key.delete", in: app)
                for _ in value { delete.tap() }
            }
        }
        print("Emoji works on: \(passed.joined(separator: ", "))")
    }

    /// Word suggestions from the downloaded language packs, on every Neural Key keyboard.
    /// The app (in Urdu) downloads English, Urdu and the added keyboards' languages in the
    /// background at launch; then it
    /// launches again with no network, and the keyboards must still suggest from what is
    /// installed.
    @MainActor
    func test45LanguagePacks() {
        continueAfterFailure = true
        let cases: [(language: String, code: String, typed: String, expected: String)] = [
            ("english", "en", "how are ", "you"),
            ("english", "en", "helo", "hello"),
            ("english", "en", "good mor", "morning"),
            ("urdu", "ur", "پاکستن", "پاکستان"),
            ("urdu", "ur", "کے ", "لئے"),
            ("urdu", "ur", "کی وجہ ", "سے"),
            ("spanish", "es", "manana", "mañana"),
            ("spanish", "es", "graciass", "gracias"),
            ("english", "en", "thank ", "you"),
            ("french", "fr", "bonjor", "bonjour"),
            ("portuguese", "pt", "obrigaado", "obrigado"),
            ("russian", "ru", "спасиба", "спасибо"),
            ("arabic", "ar", "مرحببا", "مرحبا"),
            ("hindi", "hi", "नमसते", "नमस्ते"),
            // German has no pack: it types, with no suggestions.
            ("german", "de", "hallo", "")
        ]
        var results: [String] = []
        for run in ["online", "offline"] {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
                "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", "urdu",
                "-NKSystemKeyboardAutocapitalization", "none"
            ] + Self.allKeyboardLanguages
            if run == "offline" { app.launchArguments += ["-NKLanguagePacksOffline", "YES"] }
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            // The packs download in the background (about a second each).
            Thread.sleep(forTimeInterval: run == "online" ? 8 : 2)
            field.tap()
            Thread.sleep(forTimeInterval: 2)

            for (index, item) in cases.enumerated() {
                XCTAssertTrue(showNeuralKeyLanguage(item.code, in: app), "Neural Key \(item.language) did not show")
                settle()
                for scalar in item.typed.unicodeScalars {
                    if scalar == " " {
                        keyElement("key.space", in: app).tap()
                    } else {
                        let letter = key(String(scalar), in: app)
                        if letter.waitForExistence(timeout: 3) { letter.tap() } else { XCTFail("No key \(scalar) on Neural Key \(item.language)") }
                    }
                }
                let found: Bool
                if item.expected.isEmpty {
                    found = ((field.value as? String) ?? "").contains(item.typed)
                } else {
                    let match = app.buttons
                        .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ==[c] %@", "keyboard.suggestion.", item.expected))
                        .firstMatch
                    found = match.waitForExistence(timeout: run == "online" && index == 0 ? Timing.dictionaryTimeout : 10)
                }
                let labels = suggestionLabels(in: app)
                let status = element("keyboard.prediction", in: app).value as? String ?? "?"
                results.append("\(run) \(item.language) \"\(item.typed)\" → \(labels) \(found ? "ok" : "MISSING \(item.expected)") [\(status)]")
                XCTAssertTrue(found, "\(run): \"\(item.typed)\" on Neural Key \(item.language) should suggest \"\(item.expected)\"; suggestions: \(labels)")
                settle()
                capture("207-pack-\(run)-\(item.language)-\(index)")
                if let value = field.value as? String, !value.isEmpty {
                    // A delete takes one character away: in Hindi a vowel sign is one of its own.
                    let delete = keyElement("key.delete", in: app)
                    for _ in value.unicodeScalars { delete.tap() }
                }
            }
            app.terminate()
        }
        print("Language packs:\n" + results.joined(separator: "\n"))
    }

    /// Names and chat words the downloaded dictionaries miss come from Neural Key's own lists
    /// (Zeeshan, بلال, chat phrases), and a name typed once comes back after two letters, in
    /// the keyboard itself.
    @MainActor
    func test46OwnWordsAndLearning() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
            "-NKSystemKeyboardAutocapitalization", "none", "-NKTestKeyboardLanguages", "en,ur"
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        Thread.sleep(forTimeInterval: 8)  // the packs download
        field.tap()
        Thread.sleep(forTimeInterval: 2)

        func type(_ text: String) {
            for scalar in text.unicodeScalars {
                if scalar == " " {
                    keyElement("key.space", in: app).tap()
                } else {
                    let letter = key(String(scalar), in: app)
                    if letter.waitForExistence(timeout: 3) { letter.tap() } else { XCTFail("No key \(scalar)") }
                }
            }
        }
        func clear() {
            guard let value = field.value as? String, !value.isEmpty else { return }
            let delete = keyElement("key.delete", in: app)
            for _ in value.unicodeScalars { delete.tap() }
        }
        func suggests(_ word: String) -> Bool {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label ==[c] %@", "keyboard.suggestion.", word))
                .firstMatch.waitForExistence(timeout: 8)
        }

        for (code, typed, expected, shot) in [
            ("en", "zeesh", "zeeshan", "220-own-words-zeeshan"),
            ("en", "kya haal ", "hai", "221-own-words-roman-urdu"),
            // Letters on the Urdu keyboard's first layer (ذ and ح are under shift).
            ("ur", "بلا", "بلال", "222-own-words-urdu-name"),
            ("ur", "عید ", "مبارک", "")
        ] {
            XCTAssertTrue(showNeuralKeyLanguage(code, in: app), "Neural Key \(code) did not show")
            settle()
            type(typed)
            XCTAssertTrue(suggests(expected), "\(code): \"\(typed)\" should suggest \"\(expected)\"; suggestions: \(suggestionLabels(in: app))")
            if !shot.isEmpty { capture(shot) }
            clear()
        }

        // Learning: a new name typed once, then a space, comes back after its first two letters.
        XCTAssertTrue(showNeuralKeyLanguage("en", in: app))
        settle()
        XCTAssertFalse(suggests("qwertzian"), "Not offered before it is typed")
        clear()
        type("qwertzian ")
        clear()
        type("qw")
        XCTAssertTrue(suggests("qwertzian"), "A name typed once should come back after two letters; suggestions: \(suggestionLabels(in: app))")
        capture("223-learned-word")
        clear()
    }

    /// A word to search emoji by in each keyboard's language, typed on its own keys.
    private static let emojiSearchWords: [String: String] = [
        "english": "happy", "german": "herz", "french": "visage", "spanish": "feliz",
        "portuguese": "gato", "urdu": "دل", "russian": "сердце", "arabic": "قلب", "hindi": "दिल"
    ]

    /// The Neural Key keyboard's languages: the test's name for each, and its code (the
    /// keyboard is one, its globe button switches language).
    private static let neuralKeyKeyboards: [(String, String)] = [
        ("english", "en"), ("german", "de"), ("french", "fr"), ("spanish", "es"), ("portuguese", "pt"),
        ("urdu", "ur"), ("russian", "ru"), ("arabic", "ar"), ("hindi", "hi")
    ]

    /// The AI tones' names follow the language the keyboard types in: moved to each language, the
    /// keyboard shows Improve, its title, the tones and Add Tone in that language. English comes
    /// last, after the others, so the names must change back too.
    ///
    /// First the Neural Key keyboard itself (its own process, as in WhatsApp). Without Full Access,
    /// which these simulators don't have, it shows only Improve and Add Tone. Then Home's keyboard, the
    /// same code with every tone.
    @MainActor
    func test100ToneNamesInKeyboardLanguage() {
        continueAfterFailure = true
        checkToneNames(inExtension: true)
        checkToneNames(inExtension: false)
    }

    @MainActor
    private func checkToneNames(inExtension: Bool) {
        let place = inExtension ? "extension" : "app"
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKDisableAds", "YES", "-NKPreviewRewrites", "YES",
            "-NKNoUpdatePrompt", "YES", "-NKResetPreferences", "YES", "-NKSelectedLanguage", Self.defaultLanguage,
            "-NKSystemKeyboardAutocapitalization", "none"
        ] + Self.allKeyboardLanguages + (inExtension ? ["-NKUseSystemKeyboard", "YES"] : [])
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        // On a simulator that has just started, the first tap can bring up no keyboard at all.
        let globe = app.descendants(matching: .any)["keyboard.toolbar.language"]
        let nextKeyboard = app.buttons.matching(NSPredicate(format: "label ==[c] 'Next keyboard'")).firstMatch
        for _ in 0..<3 where !globe.waitForExistence(timeout: 5) && !nextKeyboard.exists && !app.keyboards.firstMatch.exists {
            field.tap()
        }

        // code, Improve, Fix Grammar, Add Tone
        let names = [
            ("ur", "بہتر بنائیں", "گرامر درست کریں", "لہجہ شامل کریں"),
            ("hi", "सुधारें", "व्याकरण सुधारें", "टोन जोड़ें"),
            ("ar", "تحسين", "تصحيح القواعد", "إضافة نبرة"),
            ("ru", "Улучшить", "Исправить грамматику", "Добавить тон"),
            ("de", "Verbessern", "Grammatik korrigieren", "Ton hinzufügen"),
            ("fr", "Améliorer", "Corriger la grammaire", "Ajouter un ton"),
            ("es", "Mejorar", "Corregir gramática", "Añadir tono"),
            ("pt", "Melhorar", "Corrigir gramática", "Adicionar tom"),
            ("en", "Improve", "Fix Grammar", "Add Tone")
        ]
        for (code, improve, fixGrammar, addTone) in names {
            // The label of a missing element would end the test: look for each first.
            func check(_ id: String, _ name: String, says expected: String) {
                let item = element(id, in: app)
                if item.waitForExistence(timeout: Timing.transitionTimeout) {
                    XCTAssertTrue(item.label.contains(expected), "\(place), \(code): \(name) says \(item.label)")
                } else {
                    XCTFail("\(place), \(code): no \(name)")
                }
            }
            guard showNeuralKeyLanguage(code, in: app) else {
                capture("232-no-keyboard-\(place)-\(code)")
                XCTFail("\(place): Neural Key did not switch to \(code)")
                continue
            }
            check("keyboard.toolbar.improve", "the Improve button", says: improve)
            if inExtension { capture("230-toolbar-\(code)") }
            element("keyboard.toolbar.improve", in: app).tap()
            check("keyboard.improve.title", "the title", says: improve)
            settle()
            capture("231-tones-\(place)-\(code)")
            if !inExtension { check("keyboard.improve.tone.fixGrammar", "Fix Grammar", says: fixGrammar) }
            check("keyboard.improve.addTone", "Add Tone", says: addTone)
            let back = element("keyboard.improve.back", in: app)
            if back.exists { back.tap() }
        }
        app.terminate()
    }

    /// What the keyboard says about itself: "… start=3 memory=41/55MB stop=-".
    @MainActor
    private func keyboardStatus(_ name: String, in app: XCUIApplication) -> String? {
        let item = element("keyboard.prediction", in: app)
        guard item.waitForExistence(timeout: Timing.transitionTimeout), let status = item.value as? String,
              let value = status.components(separatedBy: name + "=").dropFirst().first else { return nil }
        // A reason has spaces ("closed by iOS"), and is the last.
        return name == "stop" ? value : value.components(separatedBy: " ")[0]
    }

    @MainActor
    private func openSystemKeyboard(languages: String) -> XCUIApplication {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage, "-NKSystemKeyboardAutocapitalization", "none",
            "-NKTestKeyboardLanguages", languages
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        Thread.sleep(forTimeInterval: 8)  // the packs download
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        return app
    }

    /// A keyboard that iOS closes while it is on screen, and one that crashes, are found when it
    /// starts again, for the log in Firestore (`KeyboardStopLog`).
    @MainActor
    func test101KeyboardStopsAreLogged() {
        continueAfterFailure = true
        let app = openSystemKeyboard(languages: "en")
        for (typed, reason) in [("zzclose", "closed by iOS"), ("zzcrash", "crash")] {
            XCTAssertTrue(showNeuralKeyLanguage("en", in: app), "Neural Key did not show")
            for letter in typed { key(String(letter), in: app).tap() }
            // It closes within 3 seconds; the iPhone's keyboard may take its place.
            Thread.sleep(forTimeInterval: 8)
            capture("240-after-\(typed)")
            // The field again, empty. Home first, as people leave an app.
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 2)
            app.terminate()
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            Thread.sleep(forTimeInterval: 2)
            XCTAssertTrue(showNeuralKeyLanguage("en", in: app), "Neural Key did not come back after \(typed)")
            XCTAssertEqual(keyboardStatus("stop", in: app), reason, "After \(typed)")
        }
        // Leaving the app being typed in is not a stop: nothing new is found.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(showNeuralKeyLanguage("en", in: app), "Neural Key did not show")
        XCTAssertEqual(keyboardStatus("stop", in: app), "crash", "Closing the app counted as a stop")
    }

    /// The Russian keyboard, whose word list is the longest: typing on it, and moving through the
    /// languages and back, the keyboard is never restarted, and its memory stays near English's.
    @MainActor
    func test102RussianKeyboardStaysOpen() {
        continueAfterFailure = true
        let app = openSystemKeyboard(languages: "en,ru,ar")
        XCTAssertTrue(showNeuralKeyLanguage("en", in: app), "Neural Key did not show")
        Thread.sleep(forTimeInterval: 5)
        let start = keyboardStatus("start", in: app)
        XCTAssertNotNil(start, "The keyboard doesn't say how often it started")
        print("Keyboard memory in English: \(keyboardStatus("memory", in: app) ?? "?")")
        for round in 1...3 {
            XCTAssertTrue(showNeuralKeyLanguage("ru", in: app), "Neural Key did not switch to Russian")
            Thread.sleep(forTimeInterval: 4)
            for word in ["привет", "спасиба", "завтра"] {
                for letter in word { key(String(letter), in: app).tap() }
                if word == "спасиба" {
                    XCTAssertTrue(suggestion("спасибо", in: app).waitForExistence(timeout: Timing.transitionTimeout),
                                  "\"спасиба\" should offer \"спасибо\"; suggestions: \(suggestionLabels(in: app))")
                    capture("241-russian-\(round)")
                }
                keyElement("key.space", in: app).tap()
            }
            print("Keyboard memory in Russian, round \(round): \(keyboardStatus("memory", in: app) ?? "?")")
            clearNeuralKey(in: app)
            for code in ["ar", "en"] {
                XCTAssertTrue(showNeuralKeyLanguage(code, in: app), "Neural Key did not switch to \(code)")
            }
        }
        XCTAssertEqual(keyboardStatus("start", in: app), start, "The keyboard was closed and started again")
    }

    /// Each language's own name, as the keyboard's globe button reports it.
    private static let keyboardLanguageNames: [String: String] = [
        "en": "English", "de": "Deutsch", "fr": "Français", "es": "Español", "pt": "Português",
        "ur": "اردو", "ru": "Русский", "ar": "العربية", "hi": "हिन्दी"
    ]

    /// Every language turned on in the keyboard (launch argument), for tests that use them all.
    private static let allKeyboardLanguages = ["-NKTestKeyboardLanguages", "en,de,fr,es,pt,ur,ru,ar,hi"]

    /// Shows the Neural Key keyboard typing in `code` ("ur"…): picks Neural Key from the iPhone's
    /// globe menu if another keyboard is up, then taps the toolbar's globe button until the
    /// keyboard is in that language. The field must be empty (the toolbar shows).
    @MainActor
    @discardableResult
    private func showNeuralKeyLanguage(_ code: String, in app: XCUIApplication) -> Bool {
        let globe = app.descendants(matching: .any)["keyboard.toolbar.language"]
        // Suggestions take the toolbar's place: closing them brings it back.
        let closeSuggestions = app.buttons["keyboard.suggestions.close"]
        if !globe.exists, closeSuggestions.exists {
            closeSuggestions.tap()
        }
        for _ in 0..<2 where !globe.waitForExistence(timeout: 2) {
            if pickFromGlobeMenu(["Neural Key"], exact: true, in: app) {
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
            }
            _ = globe.waitForExistence(timeout: 10)
        }
        guard globe.exists else { return false }
        let name = Self.keyboardLanguageNames[code] ?? code
        var switched = false
        for _ in 0..<12 where (globe.value as? String) != name {
            globe.tap()
            switched = true
            Thread.sleep(forTimeInterval: 0.4)
        }
        // The language's name shows on the space bar for a moment after a switch.
        if switched { Thread.sleep(forTimeInterval: 1.6) }
        return (globe.value as? String) == name
    }

    /// Keys each language keyboard must have, like the iPhone's (ñ; QWERTZ with ü ö ä).
    private static let languageKeys: [String: [String]] = [
        "spanish": ["ñ"], "german": ["z", "ü", "ö", "ä", "y"], "french": ["a", "z", "q", "m", "w", "'"],
        "urdu": ["ق", "ے", "ہ", "ھ", "ک", "گ", "چ"],
        "russian": ["й", "ц", "х", "ж", "э", "ю"],
        "arabic": ["ض", "ج", "ش", "ة", "ء", "ى"],
        "hindi": ["ौ", "ड", "ो", "ट", "ं", "य"]
    ]

    /// Each keyboard's name in the globe's long-press menu (iOS names them in their own language).
    /// The first is English, already showing.
    private static let menuNames: [[String]] = [
        ["English"], ["Deutsch", "German"], ["Français", "French"], ["Español", "Spanish"], ["Português", "Portuguese"],
        ["Русская", "Русский", "Russian"], ["العربية", "Arabic"], ["हिन्दी", "Hindi"],
        ["简体拼音", "拼音", "Pinyin", "Chinese"], ["اردو", "Urdu"], ["Emoji", "表情"]
    ]

    /// Long-presses the globe and picks the keyboard whose menu name starts with one of `names`.
    @MainActor
    private func pickFromGlobeMenu(_ names: [String], exact: Bool = false, in app: XCUIApplication) -> Bool {
        let window = app.windows.firstMatch.frame
        // The globe: iOS's "Next keyboard" button (also in landscape), else its place in portrait.
        let nextKeyboard = app.buttons.matching(NSPredicate(format: "label ==[c] 'Next keyboard'")).firstMatch
        if nextKeyboard.exists, nextKeyboard.isHittable {
            nextKeyboard.press(forDuration: 1.2)
        } else {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 42.5, dy: window.height - 34.3))
                .press(forDuration: 1.2)
        }
        Thread.sleep(forTimeInterval: 0.6)
        for name in names {
            // iOS lists Neural Key's keyboards as "Neural Key, English" and
            // "Neural Key Deutsch — Neural Key, German": the keyboard's name, then its app.
            let predicate = exact
                ? (name == "Neural Key"
                    ? NSPredicate(format: "label ==[c] 'Neural Key' OR label BEGINSWITH[c] 'Neural Key, '")
                    : NSPredicate(format: "label ==[c] %@ OR label BEGINSWITH[c] %@", name, name + " —"))
                : NSPredicate(format: "label BEGINSWITH[c] %@ AND NOT (label BEGINSWITH[c] 'Neural Key')", name)
            // A long list runs past the bottom of the screen: scroll it up to reach the item.
            for attempt in 0..<8 {
                let matches = app.descendants(matching: .any)
                    .matching(predicate)
                    .allElementsBoundByIndex
                    .filter { $0.elementType != .key }
                // In landscape the menu's frames are turned: tap the item where it is.
                if XCUIDevice.shared.orientation.isLandscape, let cell = matches.first(where: { $0.elementType == .cell }) {
                    cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    Thread.sleep(forTimeInterval: 1.2)
                    return true
                }
                if let item = matches.first(where: { $0.frame.minY < window.height - 60 && $0.frame.minY > 0 && $0.isHittable }) {
                    item.tap()
                    Thread.sleep(forTimeInterval: 1.2)
                    return true
                }
                guard let offscreen = matches.first(where: { $0.elementType == .cell }) else { break }
                // The menu may still be opening: look again before scrolling it.
                if attempt.isMultiple(of: 2) {
                    Thread.sleep(forTimeInterval: 0.8)
                    continue
                }
                // Scroll toward the item: up when it is below the screen, down when above.
                let x = offscreen.frame.midX
                let below = offscreen.frame.minY >= window.height - 60
                let (from, to) = below ? (window.height - 150, window.height - 450) : (window.height - 450, window.height - 150)
                let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: from))
                let end = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: to))
                start.press(forDuration: 0.05, thenDragTo: end)
                Thread.sleep(forTimeInterval: 0.6)
            }
        }
        print("Globe menu has none of \(names):\n\(app.debugDescription)")
        // Close the menu.
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.midX, dy: window.height * 0.2)).tap()
        return false
    }

    /// A word typed on each native keyboard, to see its suggestions.
    private static let sampleWords: [String: String] = [
        "english": "helo", "french": "bonjou", "spanish": "gracia", "portuguese": "obrigad", "german": "dank",
        "russian": "приве", "arabic": "مرحب", "urdu": "سلا", "hindi": "नम", "chinese": "nihao"
    ]

    /// Which native keyboard is showing, from its keys (labels are in the keyboard's language).
    @MainActor
    private func nativeKeyboardName(labels: [String], in app: XCUIApplication) -> String {
        if key("q", in: app).exists { return "neuralkey" }
        let all = labels.joined(separator: " ")
        let keys = Set(labels.map { $0.lowercased() })
        func has(_ text: String) -> Bool { keys.contains(text) }
        if has("ñ") { return "spanish" }
        if labels.first == "A" || labels.first == "a" { return "french" }
        if has("ü") || has("ß") || (has("z") && labels.firstIndex(of: "Z").map { $0 < 10 } == true) { return "german" }
        if has("й") { return "russian" }
        if has("ٹ") || has("ے") || has("ھ") { return "urdu" }
        if all.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) { return "arabic" }
        if all.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) { return "hindi" }
        if all.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) || (0x3000...0x303F).contains($0.value) || (0xFF00...0xFFEF).contains($0.value) }) {
            return "chinese"
        }
        guard labels.contains(where: { $0.count == 1 && $0.uppercased() == "Q" }) else { return "emoji" }
        return labels.contains("delete") ? "english" : "portuguese"
    }

    /// iOS's one-time tip on the first switch ("Quickly Change Keyboards … Continue").
    @MainActor
    private func dismissSwitchKeyboardsTip(in app: XCUIApplication) {
        let tip = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Change Keyboards'")).firstMatch
        let button = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label IN %@", ["Continue", "Continuar", "Weiter", "Продолжить", "متابعة", "जारी रखें", "继续"]))
            .firstMatch
        if button.exists {
            button.tap()
        } else if tip.exists {
            let window = app.windows.firstMatch.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.midX, dy: window.height - 45)).tap()
        } else {
            return
        }
        Thread.sleep(forTimeInterval: 1)
    }

    /// The globe (Next keyboard) key at the bottom left, whatever language it is named in.
    @MainActor
    private func tapGlobe(in app: XCUIApplication) {
        let window = app.windows.firstMatch.frame
        let point = CGPoint(x: 42.5, y: window.height - 34.3)
        let globe = app.buttons.allElementsBoundByIndex.first { $0.frame.contains(point) && $0.frame.width < 120 }
        if let globe {
            globe.tap()
        } else {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        }
    }

    @MainActor
    private func typeNative(_ word: String, in app: XCUIApplication) {
        for character in word {
            let label = String(character)
            if app.keys[label].exists {
                app.keys[label].tap()
            } else if app.keys[label.uppercased()].exists {
                app.keys[label.uppercased()].tap()
            } else {
                print("No native key for '\(label)'")
            }
        }
    }

    /// Clears the field with the keyboard's delete key (named in its own language).
    @MainActor
    private func clearNative(_ field: XCUIElement, in app: XCUIApplication) {
        let names = ["delete", "suprimir", "apagar", "Löschen", "supprimer", "effacer", "Удалить", "удалить", "حذف", "删除", "डिलीट", "डिलीट करें", "मिटाएँ"]
        let delete = app.keys.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        if delete.exists {
            delete.press(forDuration: 3)
        } else {
            print("No delete key; keys: \(app.keys.allElementsBoundByIndex.suffix(8).map(\.label))")
        }
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Premium (simulated with `-NKPremium YES`, as StoreKit would save it): no ads, Home says
    /// Unlimited without Get More, the keyboard shows no rewrites chip, and Improve still answers
    /// with 0 rewrites left, with no out-of-rewrites dialog. Premium is switched off again at the end.
    @MainActor
    func test36PremiumUnlimited() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKStartRewrites", "0",
            "-NKPreviewRewrites", "YES", "-NKPremium", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let unlimited = element("home.rewrites.unlimited", in: app)
        XCTAssertTrue(unlimited.waitForExistence(timeout: Timing.launchTimeout), "Home should say Rewrites: Unlimited")
        XCTAssertFalse(app.buttons["home.getMore"].exists, "Premium has no Get More (ad) button")
        Thread.sleep(forTimeInterval: 4)
        XCTAssertFalse(element("home.nativeAd", in: app).exists, "Premium shows no native ad")
        XCTAssertFalse(element("home.nativeAdLoading", in: app).exists, "Premium loads no native ad")
        capture("130-premium-home")

        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(element("keyboard.notice", in: app).exists, "Premium: no rewrites-left chip, even with 0 left")
        for word in ["hey", "how", "r", "u"] {
            type(word, in: app)
            keyElement("key.space", in: app).tap()
        }
        app.buttons["keyboard.suggestions.improve"].tap()
        let firstOption = app.buttons["keyboard.improve.option.1"]
        XCTAssertTrue(firstOption.waitForExistence(timeout: 20), "Improve should answer with 0 rewrites left (Premium)")
        XCTAssertFalse(element("keyboard.rewrites.emptyDialog", in: app).exists, "Premium never shows the out-of-rewrites dialog")
        settle()
        capture("131-premium-improve")

        app.terminate()
        let premiumScreen = makeApp()
        premiumScreen.launchArguments += [
            "-NKInitialRoute", "home", "-NKPremium", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        premiumScreen.launch()
        let premiumButton = premiumScreen.buttons["home.premiumButton"]
        XCTAssertTrue(premiumButton.waitForExistence(timeout: Timing.launchTimeout), "Premium button is missing")
        premiumButton.tap()
        let subscribe = premiumScreen.buttons["premium.subscribe"]
        XCTAssertTrue(subscribe.waitForExistence(timeout: Timing.transitionTimeout), "Subscribe button is missing")
        XCTAssertTrue(subscribe.label.contains("Manage"), "With Premium the button manages the subscription, not: \(subscribe.label)")
        settle()
        capture("132-premium-screen-subscribed")
        premiumScreen.terminate()

        // Premium off again (saved in the App Group), so later tests see the free app.
        let reset = makeApp()
        reset.launchArguments += ["-NKInitialRoute", "home", "-NKPremium", "NO", "-NKSelectedLanguage", Self.defaultLanguage]
        reset.launch()
        XCTAssertTrue(reset.buttons["home.getMore"].waitForExistence(timeout: Timing.launchTimeout), "Without Premium, Get More is back")
        capture("133-free-home")
        reset.terminate()
    }

    /// Premium with ads switched on (test ads): the menu opens with no interstitial, nothing
    /// loads, and Improve takes no rewrites: the free balance (5) is the same after Premium ends.
    /// The 12/34 key on the 123 keys opens the number pad (no toolbar above it); its keys type,
    /// ABC goes back to the letters and !?# to the 123 keys.
    @MainActor
    func test56NumberPad() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()

        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")
        keyElement("key.layer.123", in: app).tap()
        let padKey = keyElement("key.layer.numpad", in: app)
        XCTAssertTrue(padKey.waitForExistence(timeout: Timing.transitionTimeout), "The 12/34 key is missing on the 123 keys")
        settle()
        capture("86-number-pad-key")

        padKey.tap()
        XCTAssertTrue(keyElement("key.pad.op0", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Number pad did not open")
        XCTAssertFalse(app.buttons["keyboard.suggestion.0"].exists, "The number pad should have no suggestions row")
        settle()
        capture("87-number-pad")

        type("12", in: app)
        keyElement("key.pad.op0", in: app).tap()
        type("3", in: app)
        keyElement("key.pad.space", in: app).tap()
        keyElement("key.pad.space", in: app).tap()
        type("5", in: app)
        // Two quick spaces stay spaces on the number pad (no period).
        assertFieldText(field, equals: "12+3  5")
        keyElement("key.delete", in: app).tap()
        assertFieldText(field, equals: "12+3  ")

        keyElement("key.layer.!?#", in: app).tap()
        XCTAssertTrue(keyElement("key.layer.#+=", in: app).waitForExistence(timeout: Timing.transitionTimeout), "!?# should open the 123 keys")
        keyElement("key.layer.numpad", in: app).tap()
        keyElement("key.layer.ABC", in: app).tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "ABC should return to the letters")

        // Dark keyboard: the phone in Dark.
        keyElement("key.layer.123", in: app).tap()
        keyElement("key.layer.numpad", in: app).tap()
        XCTAssertTrue(setSimulatorAppearance("dark"))
        XCTAssertTrue(waitForValue("Dark", of: element("keyboard.appearance", in: app)), "The keyboard should turn dark")
        settle()
        capture("88-number-pad-dark")
        XCTAssertTrue(setSimulatorAppearance("light"))
    }

    /// The number pad's = works out the sum typed before it, and a space follows ("12+56" and =
    /// give "12+56=68 "): + - * /, * and / first; in the app and on every Neural Key keyboard (93-…).
    @MainActor
    func test60NumberPadCalculator() {
        continueAfterFailure = true
        let cases: [(String, String)] = [
            ("12+56=", "12+56=68 "), ("100-25=", "100-25=75 "), ("7*8=", "7*8=56 "), ("9/4=", "9/4=2.25 "),
            ("1234+4321=", "1234+4321=5555 "), ("5-9=", "5-9=-4 "), ("2+3*4=", "2+3*4=14 "),
            ("8/0=", "8/0="), ("12=", "12="), ("1 2+3=", "1 2+3=5 ")
        ]

        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")
        XCTAssertTrue(openNumberPad(in: app), "Number pad did not open")
        for (keys, expected) in cases {
            clearOnPad(field, in: app)
            typeOnPad(keys, in: app)
            assertFieldText(field, equals: expected)
            if keys == "12+56=" {
                settle()
                capture("93-number-pad-calculator")
            }
        }
        app.terminate()

        // Every Neural Key keyboard (its own number pad).
        let system = makeApp()
        system.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        system.launch()
        let systemField = system.textFields[Identifier.testField]
        XCTAssertTrue(systemField.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        systemField.tap()
        Thread.sleep(forTimeInterval: 2)
        var passed: [String] = []
        for (language, code) in Self.neuralKeyKeyboards {
            let letters = keyElement("key.layer.ABC", in: system)
            if letters.exists { letters.tap() }
            guard showNeuralKeyLanguage(code, in: system) else {
                XCTFail("Neural Key \(language) did not show")
                continue
            }
            guard openNumberPad(in: system) else {
                XCTFail("Neural Key \(language): the number pad did not open")
                continue
            }
            clearOnPad(systemField, in: system)
            typeOnPad("12+56=", in: system)
            XCTAssertEqual(fieldText(systemField), "12+56=68 ", "Neural Key \(language): 12+56= should give 68")
            typeOnPad("7*8=", in: system)
            XCTAssertEqual(fieldText(systemField), "12+56=68 7*8=56 ", "Neural Key \(language): 7*8= should give 56")
            if fieldText(systemField) == "12+56=68 7*8=56 " { passed.append(language) }
            if language == "english" {
                settle()
                capture("94-extension-number-pad-calculator")
            }
            clearOnPad(systemField, in: system)
        }
        print("Calculator: passed on \(passed.joined(separator: ", "))")
    }

    /// 123, then the 12/34 key.
    @MainActor
    private func openNumberPad(in app: XCUIApplication) -> Bool {
        let op = keyElement("key.pad.op0", in: app)
        if op.exists { return true }
        let numbers = keyElement("key.layer.123", in: app)
        guard numbers.waitForExistence(timeout: Timing.transitionTimeout) else { return false }
        numbers.tap()
        let padKey = keyElement("key.layer.numpad", in: app)
        guard padKey.waitForExistence(timeout: Timing.transitionTimeout) else { return false }
        padKey.tap()
        return op.waitForExistence(timeout: Timing.transitionTimeout)
    }

    /// Types on the number pad: digits, + - / * from the side column, space and =.
    @MainActor
    private func typeOnPad(_ keys: String, in app: XCUIApplication) {
        let ids: [Character: String] = [
            "+": "key.pad.op0", "-": "key.pad.op1", "/": "key.pad.op2", "*": "key.pad.op3",
            " ": "key.pad.space", "=": "key.pad.1.3"
        ]
        for character in keys {
            keyElement(ids[character] ?? "key.\(character)", in: app).tap()
        }
    }

    /// Empties the field with the number pad's delete key.
    @MainActor
    private func clearOnPad(_ field: XCUIElement, in app: XCUIApplication) {
        let delete = keyElement("key.delete", in: app)
        // An empty field reports its placeholder as its value.
        func text() -> String {
            let value = fieldText(field)
            return value == field.placeholderValue ? "" : value
        }
        for _ in 0..<(text().count + 2) where !text().isEmpty {
            delete.tap()
        }
    }

    /// Quick double taps reach the keyboard as two taps on every iOS (iOS 27 dropped the second
    /// one with a SwiftUI drag gesture): shift's caps lock and space's period. Prints PROBE lines.
    @MainActor
    func test58DoubleTapProbe() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")
        type("a", in: app)
        let shift = keyElement("key.shift", in: app)
        var results: [String] = []
        func record(_ name: String) {
            let line = "\(name): field=\"\(fieldText(field))\" q=\(key("q", in: app).label)"
            print("PROBE " + line)
            results.append(line)
        }
        func lower() {
            for _ in 0..<3 where key("q", in: app).label != "q" { shift.tap() }
        }
        shift.doubleTap()
        record("doubleTap")
        type("b", in: app)
        record("doubleTap+b")
        lower()
        shift.tap(); shift.tap()
        record("tap,tap")
        type("c", in: app)
        record("tap,tap+c")
        lower()
        shift.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        record("coordDoubleTap")
        type("d", in: app)
        record("coordDoubleTap+d")
        lower()
        type("ok", in: app)
        keyElement("key.space", in: app).doubleTap()
        record("spaceDoubleTap")
        print("PROBE RESULTS: " + results.joined(separator: " | "))
        XCTAssertEqual(results[1], "doubleTap+b: field=\"AB\" q=Q", "Double-tapping shift should turn on caps lock")
        XCTAssertEqual(results[5], "coordDoubleTap+d: field=\"ABcD\" q=Q", "Double-tapping shift should turn on caps lock")
        XCTAssertEqual(fieldText(field), "ABcDok. ", "Double-tapping space should type a period")
    }

    /// The space bar shows the keyboard's language, and holding it and sliding moves the cursor
    /// (a quick tap still types a space). In the app and in the system keyboard.
    @MainActor
    func test59SpaceBarLanguageAndCursor() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")
        checkSpaceBar(field: field, in: app, prefix: "app")
        app.terminate()

        let system = makeApp()
        system.launchArguments += ["-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES"]
        system.launch()
        let systemField = system.textFields[Identifier.testField]
        XCTAssertTrue(systemField.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        systemField.tap()
        if !selectNeuralKeyKeyboard(in: system) {
            enableNeuralKeyKeyboard()
            system.activate()
            XCTAssertTrue(systemField.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing after Settings")
            systemField.tap()
            XCTAssertTrue(selectNeuralKeyKeyboard(in: system), "Could not switch to the NeuralKey keyboard")
        }
        checkSpaceBar(field: systemField, in: system, prefix: "extension")
    }

    @MainActor
    private func checkSpaceBar(field: XCUIElement, in app: XCUIApplication, prefix: String) {
        let space = keyElement("key.space", in: app)
        XCTAssertEqual(space.value as? String, "EN", "\(prefix): the space bar should show the keyboard's language")
        settle()
        capture("91-\(prefix)-space-language")
        // iOS 27 once drew its keyboard background lower right after the switch: a second look later.
        Thread.sleep(forTimeInterval: 3)
        capture("92-\(prefix)-space-language-later")

        type("hello", in: app)
        assertFieldText(field, equals: "Hello")
        // Hold space, slide far left: the cursor goes to the start.
        let start = space.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: -220, dy: 0)))
        assertFieldText(field, equals: "Hello")
        type("x", in: app)
        XCTAssertEqual(fieldText(field).lowercased(), "xhello", "\(prefix): sliding left on space should move the cursor to the start")
        // Slide far right: back to the end.
        let left = space.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        left.press(forDuration: 0.6, thenDragTo: left.withOffset(CGVector(dx: 220, dy: 0)))
        type("z", in: app)
        XCTAssertEqual(fieldText(field).lowercased(), "xhelloz", "\(prefix): sliding right on space should move the cursor to the end")
        // A plain tap still types a space.
        space.tap()
        XCTAssertEqual(fieldText(field).lowercased(), "xhelloz ", "\(prefix): tapping space should still type a space")
    }

    /// The number pad in the keyboard extension (the system keyboard).
    @MainActor
    func test57ExtensionNumberPad() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES"]
        app.launch()

        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        if !selectNeuralKeyKeyboard(in: app) {
            enableNeuralKeyKeyboard()
            app.activate()
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing after Settings")
            field.tap()
            XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the NeuralKey keyboard")
        }
        keyElement("key.layer.123", in: app).tap()
        let padKey = keyElement("key.layer.numpad", in: app)
        XCTAssertTrue(padKey.waitForExistence(timeout: Timing.transitionTimeout), "The 12/34 key is missing on the 123 keys")
        settle()
        capture("89-extension-number-pad-key")
        padKey.tap()
        XCTAssertTrue(keyElement("key.pad.op0", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Number pad did not open")
        type("42", in: app)
        assertFieldText(field, equals: "42")
        settle()
        capture("90-extension-number-pad")
        keyElement("key.layer.ABC", in: app).tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "ABC should return to the letters")
    }

    @MainActor
    func test55PremiumNoAdsNoSpend() {
        continueAfterFailure = true
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKStartRewrites", "5",
            "-NKPreviewRewrites", "YES", "-NKPremium", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element("home.rewrites.unlimited", in: app).waitForExistence(timeout: Timing.launchTimeout), "Home should say Unlimited")
        Thread.sleep(forTimeInterval: 4)
        element(Identifier.menuButton, in: app).tap()
        XCTAssertTrue(element(Identifier.settingsTitle, in: app).waitForExistence(timeout: Timing.transitionTimeout), "Settings should open at once")
        let log = app.descendants(matching: .any)["ads.debugLog"]
        let adLog = log.exists ? (log.value as? String ?? "") : ""
        print("Premium ad log: \(adLog)")
        for kind in ["Interstitial", "Native", "Rewarded"] {
            XCTAssertFalse(adLog.contains("\(kind): loading"), "Premium loads no \(kind) ad")
            XCTAssertFalse(adLog.contains("\(kind): shown"), "Premium shows no \(kind) ad")
        }
        capture("190-premium-menu-no-ad")
        app.terminate()

        // Improve twice with Premium.
        let typing = makeApp(showsAds: true)
        typing.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKPremium", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        typing.launch()
        let field = typing.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 1)
        for word in ["hey", "how", "r", "u"] {
            type(word, in: typing)
            keyElement("key.space", in: typing).tap()
        }
        typing.buttons["keyboard.suggestions.improve"].tap()
        XCTAssertTrue(typing.buttons["keyboard.improve.option.1"].waitForExistence(timeout: 20), "Improve should answer (Premium)")
        XCTAssertFalse(element("keyboard.rewrites.emptyDialog", in: typing).exists, "Premium never shows the out-of-rewrites dialog")
        capture("191-premium-improve")
        typing.terminate()

        // Premium off: the free balance is still 5.
        let free = makeApp()
        free.launchArguments += ["-NKInitialRoute", "home", "-NKPremium", "NO", "-NKSelectedLanguage", Self.defaultLanguage]
        free.launch()
        XCTAssertTrue(free.buttons["home.getMore"].waitForExistence(timeout: Timing.launchTimeout), "Without Premium, Get More is back")
        let count = free.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Rewrites left'")).firstMatch
        print("Free balance after Premium: \(count.exists ? count.label : "-")")
        XCTAssertTrue(count.label.hasSuffix(" 5") || count.label.contains(": 5"), "Premium took rewrites: \(count.label)")
        capture("192-free-balance-unchanged")
        free.terminate()
    }

    /// Remote Config's prediction_versions (in remote_config_ios): a language whose version
    /// goes above the phone's downloads its pack again and the new version is saved; the other
    /// languages and the same versions again download nothing.
    @MainActor
    func test73LanguagePacksDataVersion() {
        continueAfterFailure = true
        let base = Int(Date().timeIntervalSince1970)
        let runs = [
            ("base", "en:\(base),ur:\(base)"),
            ("raised", "en:\(base + 1),ur:\(base)"),
            ("same", "en:\(base + 1),ur:\(base)"),
        ]
        for (run, versions) in runs {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKDisableAds", "YES", "-NKNoUpdatePrompt", "YES",
                "-NKSelectedLanguage", "urdu", "-NKPredictionVersions", versions,
            ]
            app.launch()
            XCTAssertTrue(app.textFields[Identifier.testField].waitForExistence(timeout: Timing.launchTimeout), "\(run): Home is missing")
            switch run {
            case "raised":
                XCTAssertTrue(waitForLog("downloading again: en-GB \(base + 1)", in: app, timeout: 10), "\(run): English was not downloaded again")
                XCTAssertTrue(waitForLog("prediction_versions saved: en-GB \(base + 1)", in: app, timeout: 40), "\(run): the new version was not saved")
                let lines = debugLog(app).components(separatedBy: "\n").filter { $0.contains("LanguagePacks") }
                XCTAssertFalse(lines.contains { $0.contains("ur-PK") }, "\(run): Urdu downloaded again though its version is the same")
                print("Language packs, raised: " + lines.joined(separator: " | "))
            case "same":
                Thread.sleep(forTimeInterval: 6)
                XCTAssertFalse(debugLog(app).contains("downloading again"), "\(run): downloaded again at the same versions")
            default:
                Thread.sleep(forTimeInterval: 6)
            }
            app.terminate()
        }
    }

    /// A video that isn't loaded yet when its screen opens (slow connection, no preload): the
    /// loading screen (app icon, title, bar with the share loaded) shows, then the video plays.
    @MainActor
    func test72VideoLoadingScreen() {
        continueAfterFailure = true
        for (language, folder) in [("english", "en"), ("arabic", "ar")] {
            let app = makeVideoApp(language: language, extra: [
                "-NKGuideVideoSlowLoad", "YES", "-NKRemote.video_preload_enabled", "false",
            ])
            app.launch()
            continuePastWelcome(app)
            let loader = app.descendants(matching: .any)["guide.loading"]
            XCTAssertTrue(loader.waitForExistence(timeout: 10), "\(language): the loading screen did not show")
            Thread.sleep(forTimeInterval: 2.5)
            capture("200-video-loading-\(folder)")
            XCTAssertTrue(waitForVideoToPlay(app), "\(language): the video did not play after loading")
            XCTAssertFalse(loader.exists, "\(language): the loading screen stayed over the video")
            app.terminate()
        }
    }

    /// The onboarding video as one MP4 (the default link): it downloads whole from the splash,
    /// the video screen plays it from the phone at once, and picking another language keeps the
    /// same download (one file for every language). Prints how long it took.
    @MainActor
    func test74MP4OnboardingVideo() {
        continueAfterFailure = true
        let app = makeVideoApp(language: "english")
        let launched = Date()
        app.launch()
        XCTAssertTrue(waitForLog("video_preload_started language=en video_type=onboarding", in: app, timeout: 20),
                      "The MP4 did not start downloading during the splash")
        continuePastWelcome(app, pick: "french")
        let reachedVideo = Date()
        XCTAssertTrue(waitForVideoToPlay(app, timeout: 120), "The MP4 did not play")
        print(String(format: "MP4 video: screen reached %.1f s after launch, playing %.1f s after launch (waited %.1f s on the video screen)",
                     reachedVideo.timeIntervalSince(launched), Date().timeIntervalSince(launched), Date().timeIntervalSince(reachedVideo)))
        Thread.sleep(forTimeInterval: 1)
        capture("201-mp4-video-playing")
        let log = debugLog(app)
        XCTAssertEqual(log.components(separatedBy: "video_preload_started language=en video_type=onboarding").count - 1, 1,
                       "Downloaded more than once")
        XCTAssertFalse(log.contains("video_preload_started language=fr video_type=onboarding"), "French started a second download")
        closeVideoAtEnd(app, shot: nil, "mp4")
        XCTAssertTrue(waitForLog("video_completed", in: app), "video_completed missing")
        app.terminate()
    }

    /// `guide_videos` in remote_config_ios: each video's link per language. A listed language
    /// gets its own link; one that isn't listed gets English's.
    @MainActor
    func test76GuideVideoLinksPerLanguage() {
        continueAfterFailure = true
        let mp4 = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/tutorialNeuralKey%2FAdobe%20Express%20-%20NeuralKeyGuide-v8%20(1).mp4?alt=media"
        let links = "{onboarding = {en = \"\(mp4)\"; fr = \"\(mp4)&lang=fr\";}; after_setup = {en = \"\(mp4)&video=after\";};}"
        for (language, expected) in [("french", "fr"), ("arabic", "en")] {
            let app = makeVideoApp(language: language, extra: ["-NKRemote.guide_videos", links])
            app.launch()
            XCTAssertTrue(waitForLog("video_preload_started language=\(expected) video_type=onboarding", in: app, timeout: 20),
                          "\(language): expected the \(expected) link. Log: \(debugLog(app))")
            continuePastWelcome(app)
            XCTAssertTrue(waitForVideoToPlay(app, timeout: 60), "\(language): the video did not play")
            XCTAssertEqual(app.descendants(matching: .any)["guide.video"].value as? String, "onboarding \(expected)")
            XCTAssertTrue(debugLog(app).contains("video_preload_started language=en video_type=after_setup"), "\(language): after-setup link not used")
            app.terminate()
        }

        // "enabled": false: that video doesn't show (the onboarding one off, Home's on).
        let off = "{onboarding = {enabled = false; en = \"\(mp4)\";}; after_setup = {enabled = true; en = \"\(mp4)&video=after\";};}"
        let app = makeVideoApp(language: "english", extra: ["-NKRemote.guide_videos", off])
        app.launch()
        continuePastWelcome(app)
        XCTAssertTrue(element(Identifier.primaryAction, in: app).waitForExistence(timeout: Timing.launchTimeout), "Setup did not go on")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(app.descendants(matching: .any)["guide.video"].exists, "The switched-off onboarding video showed")
        let log = debugLog(app)
        XCTAssertFalse(log.contains("video_type=onboarding"), "The switched-off onboarding video loaded")
        XCTAssertTrue(log.contains("video_preload_started language=en video_type=after_setup"), "Home's video (on) did not load")
        app.terminate()
    }

    /// `isAdShown: false` in guide_videos' after_setup: no interstitial after a new user's
    /// setup (both videos off here, so setup goes straight to Home).
    @MainActor
    func test77AfterSetupAdSwitchedOff() {
        continueAfterFailure = true
        let mp4 = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/tutorialNeuralKey%2FAdobe%20Express%20-%20NeuralKeyGuide-v8%20(1).mp4?alt=media"
        let links = "{onboarding = {enabled = false; en = \"\(mp4)\";}; after_setup = {enabled = false; isAdShown = false; en = \"\(mp4)\";};}"
        // No real ads (Google's test video ads freeze the build Mac's simulator); the switch is
        // checked before the ad would load.
        let app = makeVideoApp(language: "english", extra: ["-NKRemote.guide_videos", links, "-NKAsksNotifications", "NO"])
        app.launch()
        continuePastWelcome(app)
        let primaryAction = element(Identifier.primaryAction, in: app)
        for page in 2...3 {
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Setup page \(page) did not appear")
            settle()
            primaryAction.tap()
        }
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not open")
        XCTAssertTrue(waitForLog("after setup: off (isAdShown false)", in: app, timeout: 10), "The after-setup ad was not switched off. Log: \(debugLog(app))")
        capture("203-home-no-after-setup-ad")
        app.terminate()
    }

    /// Notifications allowed after setup: the device registers for push (Firebase Messaging),
    /// and the welcome notification comes only once the after-setup video and its ad are over.
    @MainActor
    func test79PushAndWelcomeAfterAd() {
        continueAfterFailure = true
        // The real clock: four times faster, a slow Mac finds the video over before it looks.
        let app = makeVideoApp(language: "english", extra: ["-NKAsksNotifications", "YES"], fastClock: false)
        app.launch()
        continuePastWelcome(app)
        XCTAssertTrue(waitForVideoToPlay(app, timeout: 30), "Onboarding video did not play")
        closeVideoAtEnd(app, "push onboarding")
        let primaryAction = element(Identifier.primaryAction, in: app)
        for _ in 2...3 where primaryAction.waitForExistence(timeout: Timing.launchTimeout) {
            settle()
            primaryAction.tap()
        }
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        continueFromPermissionSheet(app)
        XCTAssertTrue(allow.waitForExistence(timeout: 15), "iOS did not ask about notifications")
        allow.tap()
        XCTAssertTrue(waitForVideoToPlay(app, timeout: 30), "How-to-use video did not play")
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(debugLog(app).contains("Notifications: welcome"), "Welcome sent while the how-to-use video was on")
        closeVideoAtEnd(app, "push after setup")
        XCTAssertTrue(waitForLog("Notifications: welcome scheduled", in: app, timeout: 20), "No welcome notification after the video and ad")
        let log = debugLog(app)
        if let ad = log.range(of: "Interstitial: "), let welcome = log.range(of: "Notifications: welcome scheduled") {
            print("Push: welcome after the ad step: \(ad.lowerBound < welcome.lowerBound)")
        }
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard").descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'Welcome to Neural Key'")).firstMatch
        print("Push: welcome banner shown \(banner.waitForExistence(timeout: 8))")
        capture("190-welcome-notification")
        // CI's simulator gets no answer from Apple's push service: printed, not checked.
        print("Push: APNs \(waitForLog("Push: APNs", in: app, timeout: 20) ? "answered" : "no answer")")
        let registered = waitForLog("Push: FCM token received", in: app, timeout: 20)
        print("Push: " + debugLog(app).components(separatedBy: "\n").filter { $0.hasPrefix("Push:") }.joined(separator: " | "))
        print("Push: FCM token \(registered ? "received" : "not received")")

        // Opened again (setup done, nothing to download): the splash says so.
        app.terminate()
        let again = makeApp()
        again.launchArguments += ["-NKGuideVideos", "YES"]
        again.launch()
        func splashSays(_ text: String) -> XCUIElement {
            again.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
        }
        // On a slow Mac the splash is over before the test can look: the log then says whether it
        // waited for a video.
        if splashSays("Initializing Neural Network").waitForExistence(timeout: 5) {
            XCTAssertFalse(splashSays("Downloading resources").exists, "Returning splash says Downloading resources")
            capture("191-returning-splash")
        } else {
            print("Returning splash: over before the test could look")
        }
        XCTAssertTrue(waitForLog("Splash: finished", in: again, timeout: Timing.launchTimeout), "Returning splash did not finish")
        XCTAssertFalse(debugLog(again).contains("Splash: video wait"), "Returning splash waited for a video")
    }

    /// Get More's sheet: its second button is the rewarded ad.
    @MainActor
    private func watchAdFromOffer(in app: XCUIApplication) {
        let watchAd = app.buttons["offer.watchAd"]
        XCTAssertTrue(watchAd.waitForExistence(timeout: Timing.transitionTimeout), "Get More's sheet did not open")
        watchAd.tap()
    }

    /// Get More with an ad that never loads: the box covers Home (nothing under it can be
    /// tapped) and its text moves on; after 35 seconds it goes, and Home says no ad is available.
    @MainActor
    func test81AdWaitLimit() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKHoldRewarded", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        settle()
        let getMore = app.buttons["home.getMore"]
        // Where the menu button is, tapped as a place on the screen: the box is over it.
        let menu = element(Identifier.menuButton, in: app).frame
        getMore.tap()
        watchAdFromOffer(in: app)
        let start = Date()
        let loading = app.descendants(matching: .any)["ad.loading"]
        XCTAssertTrue(loading.waitForExistence(timeout: 3), "Loading Ad.. did not show")
        // The box runs on the clock (its text moves on, and it goes after 35 seconds): a slow Mac
        // can look too late for a step, which is then only printed.
        let firstText = loading.label
        XCTAssertTrue(firstText.contains("Loading Ad") || firstText.contains("Preparing your ad"), "First text: \(firstText)")
        capture("192-ad-loading")
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: menu.midX, dy: menu.midY)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertFalse(element(Identifier.settingsTitle, in: app).exists, "A tap on Home's menu went through the loading box")
        XCTAssertTrue(loading.exists || debugLog(app).contains("gave up waiting"), "The loading box went away on a tap")
        capture("193-ad-loading-after-tap")
        if firstText.contains("Loading Ad") {
            // "Preparing your ad" is next; a slow Mac may first see one of the texts after it.
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (label CONTAINS 'Loading Ad')"), object: loading)
            let result = XCTWaiter().wait(for: [moved], timeout: 8)
            XCTAssertTrue(result == .completed || debugLog(app).contains("gave up waiting"), "The text did not move on")
        }
        Thread.sleep(forTimeInterval: 1)
        capture("194-ad-preparing")
        XCTAssertTrue(loading.waitForNonExistence(timeout: 45), "The box should go after the wait limit")
        let waited = Date().timeIntervalSince(start)
        print("Ad wait: \(String(format: "%.1f", waited)) s")
        XCTAssertGreaterThan(waited, 30, "The wait ended early")
        XCTAssertTrue(waitForLog("still loading after 35 s: gave up waiting", in: app, timeout: 10), "The wait did not end by its limit")
        // Home says so for 4 seconds.
        let toast = element("home.toast", in: app)
        if waited <= 42 {
            XCTAssertTrue(toast.waitForExistence(timeout: 3), "Home did not say the ad is not available")
            XCTAssertTrue(((try? toast.snapshot())?.label ?? "Ad not available right now").contains("Ad not available right now"), "Home says something else")
        } else {
            print("Ad wait: too slow to see what Home says")
        }
        capture("195-ad-not-available")
        // Home works again, and Get More can be tried again.
        XCTAssertTrue(toast.waitForNonExistence(timeout: 8), "The message should go away")
        getMore.tap()
        watchAdFromOffer(in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 3), "Get More did not work a second time")
    }

    /// The light sweeping over Get More: a few shots close together.
    @MainActor
    func test82GetMoreShine() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKShowShine", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        Thread.sleep(forTimeInterval: 5)
        for index in 1...10 {
            capture("196-get-more-shine-\(index)")
        }
    }

    /// Holding a key on the Urdu keyboard: the iPhone's own keyboard first, then Neural Key's.
    /// Letting go without sliding types the key's own letter on both; sliding types the others. Screenshots while held: 230-native-…, 231-neuralkey-….
    @MainActor
    func test83UrduHeldKeys() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKPremium", "NO",
            "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        func typed() -> String {
            let value = field.value as? String ?? ""
            return value == field.placeholderValue ? "" : value
        }
        /// Holds a key with a screenshot while it is down; returns what letting go typed.
        func hold(_ key: XCUIElement, shot: String?) -> String {
            let before = typed()
            let asked = shot.map { hostCapture($0, command: "screenshot", waitsForHost: false) } ?? false
            key.press(forDuration: asked ? 2.6 : 0.9)
            if asked, let shot { _ = waitForHost(shot) }
            return String(typed().unicodeScalars.dropFirst(before.unicodeScalars.count))
        }

        // The iPhone's Urdu keyboard.
        let shots = ["ت": "te", "د": "dal", "ا": "alif", "ک": "kaf", "ہ": "he", "ی": "ye", "ن": "nun", "ز": "ze"]
        var native: [String: String] = [:]
        if pickFromGlobeMenu(["اردو", "Urdu"], in: app) {
            dismissKeyboardIntro(in: app)
            dismissSwitchKeyboardsTip(in: app)
            settle()
            for (letter, name) in shots.sorted(by: { $0.key < $1.key }) {
                let key = app.keys[letter]
                guard key.exists else {
                    print("No native key \(letter)")
                    continue
                }
                native[letter] = hold(key, shot: "230-native-\(name)")
                print("HELD native \(letter): '\(native[letter] ?? "")'")
            }
            clearNative(field, in: app)
        }
        XCTAssertEqual(native.count, shots.count, "The iPhone's Urdu keyboard was not compared")

        XCTAssertTrue(showNeuralKeyLanguage("ur", in: app), "Neural Key in Urdu did not show")
        settle()
        let letters = "وعرتےیئہپاسدفگھجکلزشچطبنم".map(String.init)
        let extraShots = ["ل": "lam", "م": "mim", "ے": "bari-ye", "ع": "ain"]
        for letter in letters {
            let name = shots[letter] ?? extraShots[letter]
            let result = hold(key(letter, in: app), shot: name.map { "231-neuralkey-\($0)" })
            print("HELD neuralkey \(letter): '\(result)'")
            XCTAssertEqual(result, letter, "Holding \(letter)")
            if let native = native[letter] {
                XCTAssertEqual(result, native, "Holding \(letter): not what the iPhone types")
            }
        }

        // Sliding to another one: ٹ is right of ت, and ن's list runs left. (ا's touch area
        // reaches the screen's edge, so its middle is left of the key's: a little further.)
        func slide(_ letter: String, cells: CGFloat, up: CGFloat = 0) -> String {
            let before = typed()
            let start = key(letter, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0.9,
                thenDragTo: start.withOffset(CGVector(dx: cells * 37, dy: -up)),
                withVelocity: .slow, thenHoldForDuration: 0.2
            )
            return String(typed().unicodeScalars.dropFirst(before.unicodeScalars.count))
        }
        XCTAssertEqual(slide("ت", cells: 1), "ٹ", "Sliding on ت")
        XCTAssertEqual(slide("ن", cells: -1), "ں", "Sliding on ن")
        XCTAssertEqual(slide("ا", cells: 4.4), "اً", "Sliding to اً")
        XCTAssertEqual(slide("ی", cells: -5), "یٰ", "Sliding to یٰ")

        // With shift on: the shown letter's own list, typed as shown.
        keyElement("key.shift", in: app).tap()
        settle()
        XCTAssertEqual(hold(key("د", in: app), shot: "231-neuralkey-shift-ddal"), "ڈ", "Holding ڈ")

        // The vowel marks next to space, in two rows.
        XCTAssertEqual(hold(key("\u{064F}", in: app), shot: "231-neuralkey-marks"), "\u{064F}", "Holding the vowel marks")
        XCTAssertEqual(slide("\u{064F}", cells: 0, up: 100), "\u{0652}", "Sliding to the second row of vowel marks")

        // 123: the Latin digits.
        keyElement("key.layer.123", in: app).tap()
        settle()
        XCTAssertEqual(hold(key("۵", in: app), shot: "231-neuralkey-digit"), "۵", "Holding ۵")
        XCTAssertEqual(slide("۵", cells: 1), "5", "Sliding on ۵")
    }

    /// Holding a key on the Arabic, Hindi and Russian keyboards, as `test83UrduHeldKeys`: the
    /// iPhone's keyboard first, then Neural Key's. Screenshots while held:
    /// 232-<language>-<native|neuralkey>-<number of the key in `held`>.
    @MainActor
    func test84ArabicHindiRussianHeldKeys() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKPremium", "NO",
            "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        func typed() -> String {
            let value = field.value as? String ?? ""
            return value == field.placeholderValue ? "" : value
        }
        func hold(_ key: XCUIElement, shot: String?) -> String {
            let before = typed()
            let asked = shot.map { hostCapture($0, command: "screenshot", waitsForHost: false) } ?? false
            key.press(forDuration: asked ? 2.6 : 0.9)
            if asked, let shot { _ = waitForHost(shot) }
            return String(typed().unicodeScalars.dropFirst(before.unicodeScalars.count))
        }
        func slide(_ letter: String, cells: CGFloat, up: CGFloat = 0) -> String {
            let before = typed()
            let start = key(letter, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0.9, thenDragTo: start.withOffset(CGVector(dx: cells * 37, dy: -up)),
                withVelocity: .slow, thenHoldForDuration: 0.2
            )
            return String(typed().unicodeScalars.dropFirst(before.unicodeScalars.count))
        }

        let cases: [(name: String, code: String, menu: [String], held: [String], slides: [(String, CGFloat, String)])] = [
            ("arabic", "ar", ["العربية", "Arabic"], ["ل", "ي", "ه", "ك", "ا"],
             [("ل", 1, "لا"), ("ي", 2, "ئ"), ("ك", -1, "گ"), ("و", -1, "ؤ")]),
            ("hindi", "hi", ["हिन्दी", "Hindi"], ["ज", "क", "न", "र", "ल"],
             [("ज", -4, "ज्ञ"), ("क", -1, "ख"), ("र", -3, "\u{094D}र"), ("न", 1, "ण")]),
            ("russian", "ru", ["Русская", "Русский", "Russian"], ["е", "ь"],
             [("е", 1, "ё"), ("ь", -1, "ъ"), ("г", -1, "ґ")])
        ]
        for item in cases {
            // The iPhone's keyboard.
            var native: [String: String] = [:]
            if pickFromGlobeMenu(item.menu, in: app) {
                dismissKeyboardIntro(in: app)
                dismissSwitchKeyboardsTip(in: app)
                settle()
                for (index, letter) in item.held.enumerated() {
                    let key = [letter, letter.uppercased()].map { app.keys[$0] }.first(where: \.exists)
                    guard let key else {
                        print("No native \(item.name) key \(letter)")
                        continue
                    }
                    native[letter] = hold(key, shot: "232-\(item.name)-native-\(index)")
                    print("HELD native \(item.name) \(letter): '\(native[letter] ?? "")'")
                }
                clearNative(field, in: app)
            }
            XCTAssertFalse(native.isEmpty, "The iPhone's \(item.name) keyboard was not compared")

            guard showNeuralKeyLanguage(item.code, in: app) else {
                XCTFail("Neural Key in \(item.name) did not show")
                continue
            }
            settle()
            for (index, letter) in item.held.enumerated() {
                // Russian starts with a capital.
                let result = hold(key(letter, in: app), shot: "232-\(item.name)-neuralkey-\(index)")
                print("HELD neuralkey \(item.name) \(letter): '\(result)'")
                XCTAssertEqual(result.lowercased(), letter, "Holding \(letter)")
                if let native = native[letter] {
                    XCTAssertEqual(result.lowercased(), native.lowercased(), "Holding \(letter): not what the iPhone types")
                }
            }
            for (letter, cells, expected) in item.slides {
                XCTAssertEqual(slide(letter, cells: cells), expected, "Sliding on \(letter)")
            }
            switch item.name {
            case "arabic":
                XCTAssertEqual(hold(key("\u{064B}", in: app), shot: "232-arabic-neuralkey-marks"), "\u{064B}", "Holding the vowel marks")
                XCTAssertEqual(slide("\u{064B}", cells: 0, up: 100), "\u{0652}", "Sliding to the second row of vowel marks")
                keyElement("key.layer.123", in: app).tap()
                settle()
                XCTAssertEqual(slide("٥", cells: 1), "5", "Sliding on ٥")
                keyElement("key.layer.ABC", in: app).tap()
            case "hindi":
                // ू with shift is ऊ, which offers ू: typed as shown, not shifted again.
                keyElement("key.shift", in: app).tap()
                settle()
                XCTAssertEqual(slide("\u{0942}", cells: 1), "\u{0942}", "Sliding on ऊ")
            default:
                keyElement("key.shift", in: app).tap()
                settle()
                XCTAssertEqual(slide("е", cells: 1), "Ё", "Sliding on Е")
            }
            settle()
            clearNeuralKey(in: app)
        }
    }

    /// Holding a key on the Latin keyboards types its own letter, as on the iPhone's English
    /// keyboard, and sliding types the accents. Screenshots while held:
    /// 233-<native|neuralkey>-<letter>.
    @MainActor
    func test85LatinHeldKeys() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKPremium", "NO",
            "-NKSelectedLanguage", Self.defaultLanguage
        ] + Self.allKeyboardLanguages
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        Thread.sleep(forTimeInterval: 2)
        func typed() -> String {
            let value = field.value as? String ?? ""
            return value == field.placeholderValue ? "" : value
        }
        func hold(_ key: XCUIElement, shot: String?) -> String {
            let before = typed()
            let asked = shot.map { hostCapture($0, command: "screenshot", waitsForHost: false) } ?? false
            key.press(forDuration: asked ? 2.6 : 0.9)
            if asked, let shot { _ = waitForHost(shot) }
            return String(typed().dropFirst(before.count))
        }
        func slide(_ letter: String, cells: CGFloat) -> String {
            let before = typed()
            let start = key(letter, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(
                forDuration: 0.9, thenDragTo: start.withOffset(CGVector(dx: cells * 37, dy: 0)),
                withVelocity: .slow, thenHoldForDuration: 0.2
            )
            return String(typed().dropFirst(before.count))
        }

        // The iPhone's English keyboard (the first letter is a capital on both).
        let letters = ["e", "a", "o", "n", "s"]
        var native: [String: String] = [:]
        if pickFromGlobeMenu(["English (US)"], exact: true, in: app) {
            dismissKeyboardIntro(in: app)
            dismissSwitchKeyboardsTip(in: app)
        }
        settle()
        for letter in letters {
            let nativeKey = [letter, letter.uppercased()].map { app.keys[$0] }.first(where: \.exists)
            guard let nativeKey else { continue }
            native[letter] = hold(nativeKey, shot: "233-native-\(letter)")
            print("HELD native english \(letter): '\(native[letter] ?? "")'")
        }
        clearNative(field, in: app)
        XCTAssertEqual(native.count, letters.count, "The iPhone's English keyboard was not compared")

        XCTAssertTrue(showNeuralKeyLanguage("en", in: app), "Neural Key in English did not show")
        settle()
        for letter in letters {
            let result = hold(key(letter, in: app), shot: "233-neuralkey-\(letter)")
            print("HELD neuralkey english \(letter): '\(result)'")
            XCTAssertEqual(result.lowercased(), letter, "Holding \(letter)")
            XCTAssertEqual(result.lowercased(), native[letter]?.lowercased(), "Holding \(letter): not what the iPhone types")
        }
        XCTAssertEqual(slide("e", cells: 1), "è", "Sliding on e")
        XCTAssertEqual(slide("o", cells: -1), "ô", "Sliding on o")
        XCTAssertEqual(slide("o", cells: -8), "õ", "Sliding to the end of o's accents")
        keyElement("key.shift", in: app).tap()
        settle()
        XCTAssertEqual(hold(key("e", in: app), shot: "233-neuralkey-shift-e"), "E", "Holding E")
        keyElement("key.shift", in: app).tap()
        settle()
        XCTAssertEqual(slide("e", cells: 1), "È", "Sliding on E")
        keyElement("key.layer.123", in: app).tap()
        settle()
        XCTAssertEqual(hold(key("0", in: app), shot: nil), "0", "Holding 0")
        XCTAssertEqual(slide("0", cells: -1), "°", "Sliding on 0")
        keyElement("key.layer.ABC", in: app).tap()
        settle()

        // The other Latin keyboards: one held, the others slid to.
        let others: [(code: String, held: String, slides: [(String, CGFloat, String)])] = [
            ("fr", "e", [("e", 1, "è"), ("u", -1, "û")]),
            ("de", "s", [("s", 1, "ß")]),
            ("es", "n", [("n", -1, "ñ")]),
            ("pt", "c", [("c", 1, "ç")])
        ]
        for item in others {
            clearNeuralKey(in: app)
            guard showNeuralKeyLanguage(item.code, in: app) else {
                XCTFail("Neural Key in \(item.code) did not show")
                continue
            }
            settle()
            XCTAssertEqual(hold(key(item.held, in: app), shot: nil).lowercased(), item.held, "Holding \(item.held) (\(item.code))")
            for (letter, cells, expected) in item.slides {
                XCTAssertEqual(slide(letter, cells: cells), expected, "Sliding on \(letter) (\(item.code))")
            }
        }
    }

    /// Empties the field with Neural Key's delete key.
    @MainActor
    private func clearNeuralKey(in app: XCUIApplication) {
        let field = app.textFields[Identifier.testField]
        for _ in 0..<4 {
            let value = field.value as? String ?? ""
            if value.isEmpty || value == field.placeholderValue { return }
            keyElement("key.delete", in: app).press(forDuration: 4)
        }
    }

    /// Crashlytics: a real crash, then the next launch knows of it and sends the report (the
    /// app log has Crashlytics' own lines about the upload).
    @MainActor
    func test80CrashReport() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKCrashReports", "YES", "-FIRDebugEnabled"]
        let options = XCTExpectedFailure.Options()
        options.isStrict = false
        XCTExpectFailure("The app crashes on purpose", options: options) {
            app.launchArguments += ["-NKTestCrash", "YES"]
            app.launch()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 40), "The app did not crash")
        }
        let again = makeApp()
        again.launchArguments += ["-NKInitialRoute", "home", "-NKCrashReports", "YES", "-FIRDebugEnabled"]
        again.launch()
        XCTAssertTrue(waitForLog("Crashlytics: crashed last time: yes", in: again, timeout: 20), "Crashlytics did not record the crash")
        // Time to send the report.
        Thread.sleep(forTimeInterval: 25)
    }

    /// The live `guide_videos` from Firebase, for every phone language: the onboarding MP4
    /// downloads first (during the splash), then Home's how-to-use MP4; each plays in the
    /// phone's language (Urdu and Hindi on the English files). Prints a line per language.
    @MainActor
    func test78LiveGuideVideosAllLanguages() {
        continueAfterFailure = true
        // Phone language → video language, onboarding file, after-setup file.
        let cases: [(phone: String, language: String, onboarding: String, afterSetup: String)] = [
            ("en-US", "en", "NeuralKeyGuide-v8 (1).mp4", "01-NeuralKey-After-Setup-English"),
            ("ur-PK", "ur", "NeuralKeyGuide-v8 (1).mp4", "01-NeuralKey-After-Setup-English"),
            ("hi-IN", "hi", "NeuralKeyGuide-v8 (1).mp4", "01-NeuralKey-After-Setup-English"),
            ("ar-SA", "ar", "NeuralKey-Arabic.mp4", "02-NeuralKey-After-Setup-Arabic"),
            ("es-ES", "es", "NeuralKey-Spanish.mp4", "03-NeuralKey-After-Setup-Spanish"),
            ("fr-FR", "fr", "NeuralKey-French.mp4", "04-NeuralKey-After-Setup-French"),
            ("de-DE", "de", "NeuralKey-German.mp4", "05-NeuralKey-After-Setup-German"),
            ("pt-BR", "pt-BR", "NeuralKey-Portuguese-Brazil.mp4", "06-NeuralKey-After-Setup-Portuguese-Brazil"),
            ("ru-RU", "ru", "NeuralKey-Russian.mp4", "07-NeuralKey-After-Setup-Russian"),
        ]
        for item in cases {
            let app = makeVideoApp(extra: ["-AppleLanguages", "(\(item.phone))", "-NKLiveGuideVideos", "YES"])
            app.launch()
            var problems: [String] = []
            func check(_ ok: Bool, _ problem: String) {
                XCTAssertTrue(ok, "\(item.phone): \(problem)")
                if !ok { problems.append(problem) }
            }
            // Urdu and Hindi play the English files (shown as "en" when the English one was
            // already loading before Remote Config's values came).
            let english = item.onboarding.hasPrefix("NeuralKeyGuide")
            func shownRight(_ value: String?, _ kind: String) -> Bool {
                value == "\(kind) \(item.language)" || (english && value == "\(kind) en")
            }
            check(waitForLog("MP4 downloaded tutorialNeuralKey/Adobe Express - \(item.onboarding)", in: app, timeout: 60), "wrong or no onboarding file")
            check(waitForLog("MP4 downloaded afterSetup/Adobe Express - \(item.afterSetup)", in: app, timeout: 60), "wrong or no how-to-use file")
            let log = debugLog(app)
            if let first = log.range(of: "MP4 downloaded tutorialNeuralKey/Adobe Express - \(item.onboarding)"),
               let second = log.range(of: "MP4 downloaded afterSetup") {
                check(first.lowerBound < second.lowerBound, "how-to-use finished before the onboarding one")
            }
            continuePastWelcome(app)
            check(waitForVideoToPlay(app, timeout: 30), "onboarding video did not play")
            let video = app.descendants(matching: .any)["guide.video"]
            check(shownRight(video.value as? String, "onboarding"), "onboarding shown as \(video.value as? String ?? "-")")
            closeVideoAtEnd(app, item.phone)
            let primaryAction = element(Identifier.primaryAction, in: app)
            for _ in 2...3 {
                if primaryAction.waitForExistence(timeout: Timing.launchTimeout) {
                    settle()
                    primaryAction.tap()
                }
            }
            check(waitForVideoToPlay(app, timeout: 30), "how-to-use video did not play on Home")
            check(shownRight(video.value as? String, "after_setup"), "how-to-use shown as \(video.value as? String ?? "-")")
            print("Live guide videos \(item.phone): \(problems.isEmpty ? "PASSED" : "FAILED: " + problems.joined(separator: "; "))")
            app.terminate()
        }
    }

    /// The user's report (iPhone 11): rewrite a message, copy an option, close the suggestions,
    /// paste it from the clipboard, then a space and a word: the suggestions must come back.
    @MainActor
    func test71SuggestionsAfterClipboardPaste() {
        continueAfterFailure = true
        let app = launchHome()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(key("h", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The keyboard did not open")
        settle()
        for (index, word) in ["hey", "how", "r", "u"].enumerated() {
            if index > 0 {
                keyElement("key.space", in: app).tap()
            }
            type(word, in: app)
        }
        let improve = app.buttons["keyboard.suggestions.improve"]
        XCTAssertTrue(improve.waitForExistence(timeout: Timing.transitionTimeout), "The suggestions row is missing")
        improve.tap()
        let copy = app.buttons["keyboard.improve.copy.1"]
        XCTAssertTrue(copy.waitForExistence(timeout: Timing.transitionTimeout), "The Improve options did not appear")
        copy.tap()
        app.buttons["keyboard.improve.back"].tap()

        let close = app.buttons["keyboard.suggestions.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Timing.transitionTimeout), "The suggestions row is missing after Improve")
        close.tap()
        let clipboardButton = app.buttons["keyboard.toolbar.clipboard"]
        XCTAssertTrue(clipboardButton.waitForExistence(timeout: Timing.transitionTimeout))
        clipboardButton.tap()
        let item = element("keyboard.clipboard.item", in: app)
        XCTAssertTrue(item.waitForExistence(timeout: Timing.transitionTimeout), "The copied text is not in the clipboard")
        item.tap()
        XCTAssertTrue(key("t", in: app).waitForExistence(timeout: Timing.transitionTimeout), "The keys did not come back after pasting")
        settle()
        capture("180-after-paste")

        keyElement("key.space", in: app).tap()
        type("th", in: app)
        settle()
        capture("181-typing-after-paste")
        XCTAssertTrue(
            app.buttons["keyboard.suggestions.improve"].waitForExistence(timeout: Timing.transitionTimeout),
            "No suggestions while typing after a paste (text: \(fieldText(field)))"
        )
        let first = app.buttons["keyboard.suggestion.0"]
        XCTAssertTrue(first.exists && !first.label.isEmpty, "The suggestions are empty after a paste")
    }

    /// Typing folds Improve from right to left into its round button, and Close unfolds it
    /// from left to right (slowed down with `-NKSlowTopRowMorph`, captured in the middle); a
    /// suggestion lights up under the finger like the iPhone's. Light and dark, free user.
    @MainActor
    func test70TopRowMorphAndSuggestionPress() {
        continueAfterFailure = true
        let appearances = setSimulatorAppearance("light") ? ["light", "dark"] : ["light"]
        addTeardownBlock { await MainActor.run { _ = self.setSimulatorAppearance("light") } }
        for appearance in appearances {
            _ = setSimulatorAppearance(appearance)
            let app = launchHome(extraArguments: ["-NKSlowTopRowMorph", "YES", "-NKPremium", "NO"])
            XCTAssertTrue(app.buttons["keyboard.toolbar.improve"].waitForExistence(timeout: Timing.transitionTimeout), "Improve is missing (\(appearance))")
            XCTAssertTrue(key("h", in: app).waitForExistence(timeout: Timing.transitionTimeout))
            settle()
            capture("170-\(appearance)-toolbar")

            type("h", in: app)
            hostCapture("171-\(appearance)-improve-folding-1", command: "screenshot")
            hostCapture("172-\(appearance)-improve-folding-2", command: "screenshot")
            XCTAssertTrue(app.buttons["keyboard.suggestions.improve"].waitForExistence(timeout: Timing.transitionTimeout), "Improve did not fold (\(appearance))")
            Thread.sleep(forTimeInterval: 3)
            type("ello", in: app)
            settle()
            capture("173-\(appearance)-suggestions")

            let suggestion = app.buttons["keyboard.suggestion.0"]
            XCTAssertTrue(suggestion.waitForExistence(timeout: Timing.transitionTimeout), "No suggestion (\(appearance))")
            let requested = hostCapture("174-\(appearance)-suggestion-pressed", command: "screenshot", waitsForHost: false)
            suggestion.press(forDuration: 1.2)
            if requested {
                XCTAssertTrue(waitForHost("174-\(appearance)-suggestion-pressed"), "The host did not capture the pressed suggestion")
            }
            settle()

            let close = app.buttons["keyboard.suggestions.close"]
            XCTAssertTrue(close.waitForExistence(timeout: Timing.transitionTimeout))
            close.tap()
            hostCapture("175-\(appearance)-improve-unfolding-1", command: "screenshot")
            hostCapture("176-\(appearance)-improve-unfolding-2", command: "screenshot")
            XCTAssertTrue(app.buttons["keyboard.toolbar.improve"].waitForExistence(timeout: Timing.transitionTimeout), "Improve did not unfold (\(appearance))")
            Thread.sleep(forTimeInterval: 3)
            capture("177-\(appearance)-toolbar-again")
            app.terminate()
        }
    }

    /// Native keyboard vs Neural Key, landscape then portrait, light then dark, in Safari (our app is portrait
    /// only), so key sizes, gaps, colours and the pressed look can be compared pixel by pixel.
    @MainActor
    func test35NativeComparison() {
        continueAfterFailure = true
        // Open the app once so Settings lists it (and its Keyboards page) straight away.
        let app = XCUIApplication()
        app.launch()
        Thread.sleep(forTimeInterval: 3)
        app.terminate()
        enableNeuralKeyKeyboard()
        enableFullAccess()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        Thread.sleep(forTimeInterval: 3)
        addTeardownBlock { await MainActor.run { _ = self.setSimulatorAppearance("light") } }
        for appearance in ["light", "dark"] {
            // The CI capture helper switches the simulator (XCUIDevice's appearance did not).
            XCTAssertTrue(setSimulatorAppearance(appearance), "Could not switch to \(appearance)")
            Thread.sleep(forTimeInterval: 2)
            let mode = appearance == "dark" ? "-dark" : ""
            for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = orientation
                Thread.sleep(forTimeInterval: 2)
                let name = (orientation == .portrait ? "portrait" : "landscape") + mode
                XCTAssertTrue(focusSafariAddressBar(safari), "Could not open the keyboard in Safari (\(name))")
                // The native keyboard first, then Neural Key.
                XCTAssertTrue(selectNativeKeyboard(in: safari), "Could not switch to the native keyboard (\(name))")
                settle()
                capture("120-native-\(name)")
                holdKey(safari.keys["g"])
                capture("121-native-\(name)-pressed")
                XCTAssertTrue(pickNeuralKeyKeyboard(in: safari), "Could not switch to Neural Key (\(name))")
                settle()
                capture("122-neuralkey-\(name)")
                holdKey(key("g", in: safari))
                capture("123-neuralkey-\(name)-pressed")
            }
            // The same as a user who opens the keyboard with the phone already in this mode.
            safari.terminate()
            safari.launch()
            Thread.sleep(forTimeInterval: 3)
            XCTAssertTrue(focusSafariAddressBar(safari), "Could not reopen the keyboard (\(appearance))")
            if pickNeuralKeyKeyboard(in: safari) {
                settle()
                capture("124-neuralkey-portrait\(mode)-reopened")
            }
        }
    }

    /// Presses a key without lifting, long enough for the screenshot to show it held.
    @MainActor
    private func holdKey(_ element: XCUIElement) {
        guard element.exists else { return }
        let point = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        point.press(forDuration: 0.25)
        settle()
    }

    @MainActor
    private func focusSafariAddressBar(_ safari: XCUIApplication) -> Bool {
        let candidates = [
            safari.textFields["Address"], safari.buttons["Address"],
            safari.textFields["TabBarItemTitle"], safari.buttons["TabBarItemTitle"],
            safari.otherElements["TabBarItemTitle"], safari.textFields.firstMatch
        ]
        for _ in 0..<3 {
            if safari.keyboards.firstMatch.exists || key("q", in: safari).exists { return true }
            for candidate in candidates where candidate.exists && candidate.isHittable {
                candidate.tap()
                Thread.sleep(forTimeInterval: 1.5)
                if safari.keyboards.firstMatch.exists || key("q", in: safari).exists { return true }
            }
            // A first-launch sheet may be in the way.
            for label in ["Continue", "Not Now", "Done", "OK"] where safari.buttons[label].exists {
                safari.buttons[label].tap()
            }
        }
        print("Safari address bar not found:\n\(safari.debugDescription)")
        return safari.keyboards.firstMatch.exists
    }

    /// Neural Key from the globe key's list of keyboards (a plain tap goes back to the keyboard
    /// used last, which may be Emoji), falling back to tapping through them.
    @MainActor
    private func pickNeuralKeyKeyboard(in app: XCUIApplication) -> Bool {
        if key("q", in: app).exists { return true }
        let nextKeyboard = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ==[c] %@", "Next keyboard"))
            .firstMatch
        if nextKeyboard.waitForExistence(timeout: Timing.transitionTimeout) {
            nextKeyboard.press(forDuration: 1.2)
            let item = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Neural Key"))
                .firstMatch
            if item.waitForExistence(timeout: 3) {
                item.tap()
                if key("q", in: app).waitForExistence(timeout: 4) { return true }
            }
        }
        for _ in 0..<6 {
            dismissKeyboardIntro(in: app)
            if key("q", in: app).waitForExistence(timeout: 2) { return true }
            guard nextKeyboard.exists else { return false }
            nextKeyboard.tap()
            Thread.sleep(forTimeInterval: 1)
        }
        return key("q", in: app).exists
    }

    /// Switches to the native English keyboard (Next keyboard until Neural Key's keys are gone).
    @MainActor
    private func selectNativeKeyboard(in app: XCUIApplication) -> Bool {
        let nextKeyboard = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ==[c] %@", "Next keyboard"))
            .firstMatch
        dismissKeyboardIntro(in: app)
        if key("q", in: app).exists || !(app.keys["q"].exists || app.keys["Q"].exists) {
            // The phone has many keyboards: pick the iPhone's English one from the globe menu.
            _ = pickFromGlobeMenu(["English (US)"], exact: true, in: app)
            Thread.sleep(forTimeInterval: 1)
        }
        for _ in 0..<20 {
            dismissKeyboardIntro(in: app)
            if !key("q", in: app).exists, app.keys["q"].exists || app.keys["Q"].exists {
                return true
            }
            guard nextKeyboard.waitForExistence(timeout: Timing.transitionTimeout) else { return false }
            nextKeyboard.tap()
            Thread.sleep(forTimeInterval: 1)
        }
        return false
    }

    /// Apple's rating dialog follows the congratulations dialog, each time a reward is closed (iOS
    /// limits how often only in the App Store version).
    @MainActor
    func test86RatingAfterReward() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKSkipRewarded", "YES",
            "-NKReviewPrompt", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()

        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Timing.launchTimeout), "Get More is missing")
        for round in 1...2 {
            getMore.tap()
            watchAdFromOffer(in: app)
            let done = app.buttons["reward.done"]
            XCTAssertTrue(done.waitForExistence(timeout: Timing.transitionTimeout), "No congratulations dialog, round \(round)")
            XCTAssertNil(ratingDialogButton(in: app, within: 2), "The rating dialog came before Done, round \(round)")
            capture("240-reward-\(round)")
            done.tap()
            let button = ratingDialogButton(in: app, within: 25)
            settle()
            capture("241-rating-after-reward-\(round)")
            guard let button else {
                print(app.debugDescription)
                XCTFail("The rating dialog did not follow the reward, round \(round)")
                return
            }
            button.tap()
            settle()
        }
    }

    /// The first Get More: with `calculator` on in guide_videos, our video in the user's language
    /// (downloaded beforehand, as the rewrites are running low) in place of the ad. It gives the
    /// rewrites at its end, then the rating dialog is asked for. The next Get More shows the ad.
    @MainActor
    func test91CalculatorVideoBeforeFirstAd() {
        continueAfterFailure = true
        for (language, folder) in [("english", "en"), ("arabic", "ar"), ("urdu", "en")] {
            let links = "{calculator = {enabled = true; en = \"\(Self.calculatorVideo("English"))\"; ar = \"\(Self.calculatorVideo("Arabic"))\";};}"
            let app = makeCalculatorVideoApp(links: links, language: language)
            app.launch()
            let getMore = app.buttons["home.getMore"]
            XCTAssertTrue(getMore.waitForExistence(timeout: Timing.launchTimeout), "\(language): Get More is missing")
            XCTAssertTrue(waitForLog("video_preload_started language=\(folder) video_type=calculator", in: app, timeout: 20),
                          "\(language): the video did not start downloading. Log: \(debugLog(app))")
            XCTAssertTrue(waitForLog("video_preload_ready", in: app, timeout: 60), "\(language): the video did not download")

            getMore.tap()
            watchAdFromOffer(in: app)
            XCTAssertTrue(waitForVideoToPlay(app), "\(language): the calculator video did not play")
            XCTAssertEqual(app.descendants(matching: .any)["guide.video"].value as? String, "calculator \(folder)")
            closeVideoAtEnd(app, shot: "250-calculator-video-end-\(language)", language)
            let done = app.buttons["reward.done"]
            XCTAssertTrue(done.waitForExistence(timeout: Timing.transitionTimeout), "\(language): no rewrites after the video")
            settle()
            capture("251-calculator-video-reward-\(language)")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '190' OR label CONTAINS '١٩٠'")).firstMatch.exists,
                          "\(language): 90 rewrites and 100 more should be 190")
            done.tap()
            let notNow = ratingDialogButton(in: app, within: 25)
            XCTAssertNotNil(notNow, "\(language): the rating dialog did not follow the video")
            settle()
            capture("252-calculator-video-rating-\(language)")
            notNow?.tap()
            settle()

            // Seen: from now on the ad (counted as watched at once here).
            getMore.tap()
            watchAdFromOffer(in: app)
            XCTAssertTrue(done.waitForExistence(timeout: Timing.transitionTimeout), "\(language): the second time should be the ad")
            XCTAssertEqual(debugLog(app).components(separatedBy: "video_started").count - 1, 1, "\(language): the video showed twice")
            app.terminate()
        }
    }

    /// The calculator video switched off, without a link, or missing on the server: the ad.
    @MainActor
    func test92CalculatorVideoFallsBackToAd() {
        continueAfterFailure = true
        let missing = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/no-such-video.mp4?alt=media"
        let cases = [
            ("off", "{calculator = {enabled = false; en = \"\(Self.calculatorVideo("English"))\";};}"),
            ("no link", "{calculator = {enabled = true; en = \"\";};}"),
            ("missing", "{calculator = {enabled = true; en = \"\(missing)\";};}"),
        ]
        for (name, links) in cases {
            let app = makeCalculatorVideoApp(links: links, language: Self.defaultLanguage)
            app.launch()
            let getMore = app.buttons["home.getMore"]
            XCTAssertTrue(getMore.waitForExistence(timeout: Timing.launchTimeout), "\(name): Get More is missing")
            Thread.sleep(forTimeInterval: 3)
            getMore.tap()
            watchAdFromOffer(in: app)
            XCTAssertTrue(app.buttons["reward.done"].waitForExistence(timeout: 30), "\(name): the ad did not take over. Log: \(debugLog(app))")
            let log = debugLog(app)
            XCTAssertFalse(log.contains("video_started"), "\(name): a video played")
            XCTAssertEqual(log.contains("video_type=calculator"), name == "missing", "\(name): unexpected video log \(log)")
            app.terminate()
        }
    }

    /// Ads on Facebook and Instagram: the first launch registers the install with Apple, without waiting
    /// for iOS's tracking question (left out of this test). Apple only takes it from App Store installs:
    /// on a simulator it answers "SKANErrorDomain error 10", so this checks that the app asked.
    @MainActor
    func test94AdInstallReport() {
        continueAfterFailure = true
        let app = makeApp()
        app.launchArguments += ["-NKResetPreferences", "YES"]
        app.launch()
        XCTAssertTrue(element(Identifier.languageDone, in: app).waitForExistence(timeout: 20), "Language screen did not appear")
        XCTAssertTrue(waitForLog("Install report: ", in: app), "The app did not register the install")
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertFalse(question.waitForExistence(timeout: 5), "iOS asked something on the first screen")
        capture("230-first-screen-no-question")
        print("Log:\n\(debugLog(app))")
    }

    /// A new user isn't asked anything before Home. There iOS asks about notifications, then about tracking,
    /// each after our own sheet, and Google's ads and Meta's app events start only after the answer.
    /// "Ask App Not to Track" gets ads too. The next launch asks nothing.
    @MainActor
    func test95TrackingQuestionBeforeAds() {
        continueAfterFailure = true
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let new = makeApp(showsAds: true)
        // iOS asks once per install: as if this were a new one.
        new.resetAuthorizationStatus(for: .userTracking)
        new.launchArguments += ["-NKResetPreferences", "YES", "-NKAsksTracking", "YES"]
        new.launch()
        XCTAssertTrue(element(Identifier.languageDone, in: new).waitForExistence(timeout: 20), "Language screen did not appear")
        XCTAssertFalse(question.waitForExistence(timeout: 5), "The tracking question should wait for Home")
        XCTAssertFalse(debugLog(new).contains("SDK: started"), "The ad networks should wait for the answer")
        new.terminate()

        let app = launchToPermissionSheet(extra: ["-NKAsksNotifications", "YES"])
        let title = app.staticTexts["permission.title"]
        // Notifications first (iOS asks once per install, so only on a fresh one).
        let step = app.staticTexts["permission.step"]
        if title.label.hasPrefix("Never miss") {
            XCTAssertEqual(step.label, "Permission 1 of 2")
            XCTAssertEqual(app.buttons["permission.continue"].label, "Allow")
            capture("231-notifications-sheet")
            app.buttons["permission.continue"].tap()
            XCTAssertTrue(question.waitForExistence(timeout: 10), "iOS did not ask about notifications after Continue")
            capture("231-notifications-question")
            question.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(waitForLog("Analytics: notification_permission", in: app), "The notifications answer was not recorded")
            XCTAssertTrue(waitForLabel(step, prefix: "Permission 2 of 2"), "The second sheet does not say that it is the second")
        } else {
            print("Notifications: answered in an earlier test, no sheet")
            XCTAssertFalse(step.exists, "One question only: nothing to count")
        }
        XCTAssertTrue(waitForLabel(title, prefix: "Help keep"), "The sheet about ads did not come up")
        Thread.sleep(forTimeInterval: 1)
        capture("232-ads-sheet")
        XCTAssertEqual(app.buttons["permission.continue"].label, "Allow")
        // Only the button takes it away.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        title.swipeDown()
        XCTAssertTrue(app.buttons["permission.continue"].isHittable, "The sheet closed without Continue")
        XCTAssertFalse(question.exists, "iOS should ask only after Continue")
        XCTAssertFalse(debugLog(app).contains("SDK: started"), "The ad networks should wait for the answer")
        XCTAssertFalse(debugLog(app).contains(": loading ca-app-pub"), "No ad should be requested before the answer")
        app.buttons["permission.continue"].tap()
        guard waitForTrackingQuestion(question, "refused") else { return }
        capture("233-tracking-question")
        // On iOS 27 the button is there twice (one inside the other).
        question.buttons["Ask App Not to Track"].firstMatch.tap()
        XCTAssertTrue(waitForLog("Analytics: tracking_permission granted=0", in: app), "The answer was not recorded")
        XCTAssertTrue(waitForLog("SDK: ready", in: app, timeout: 60), "The ad networks did not start")
        XCTAssertTrue(waitForLog("Native: loaded", in: app, timeout: 60), "No test ad on Home")
        XCTAssertFalse(app.buttons["permission.continue"].exists, "The sheet should be gone")
        XCTAssertFalse(debugLog(app).contains("Meta: started"), "Meta's app events should not start after a refusal")
        capture("234-home-ad-after-refusal")
        print("Log after the question:\n\(debugLog(app))")
        app.terminate()

        // The next launch: nothing is asked again.
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home did not open")
        XCTAssertFalse(app.buttons["permission.continue"].waitForExistence(timeout: 5), "The sheet should come only once")
        XCTAssertFalse(question.exists, "The tracking question should come only once")
    }

    /// "Allow" on iOS's question is recorded, then the ad networks and Meta's app events start and
    /// Home's ad loads.
    @MainActor
    func test96TrackingAllowed() {
        continueAfterFailure = true
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let app = launchToPermissionSheet()
        app.buttons["permission.continue"].tap()
        guard waitForTrackingQuestion(question, "allowed") else { return }
        question.buttons["Allow"].firstMatch.tap()
        XCTAssertTrue(waitForLog("Analytics: tracking_permission granted=1", in: app), "The answer was not recorded")
        XCTAssertTrue(waitForLog("SDK: ready", in: app, timeout: 60), "The ad networks did not start")
        XCTAssertTrue(waitForLog("Native: loaded", in: app, timeout: 60), "No test ad on Home")
        // Without Meta's client token in the build (the public copy), its app events stay off.
        if !waitForLog("Meta: off, no client token", in: app, timeout: 3) {
            XCTAssertTrue(waitForLog("Meta: started, tracking allowed", in: app), "Meta's app events did not start")
            XCTAssertTrue(waitForLog("Meta: install accepted", in: app, timeout: 60), "Meta did not take the install")
        }
        capture("235-home-ad-after-allow")
        print("Log after Allow:\n\(debugLog(app))")
    }

    /// A new user's Home, in order: the notifications sheet and iOS's question, the ads sheet and iOS's
    /// question, then the after-setup video, then the ad, whatever the answers. Remote Config's
    /// `guide_videos` → after_setup switches the video (`enabled`) and the ad (`isAdShown`) on and off.
    /// (Named to run before the other tests of these questions: iOS asks about notifications once per install.)
    @MainActor
    func test94PermissionsThenVideoThenAd() {
        continueAfterFailure = true
        let mp4 = "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/tutorialNeuralKey%2FAdobe%20Express%20-%20NeuralKeyGuide-v8%20(1).mp4?alt=media"
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        let cases: [(name: String, video: Bool, ad: Bool, answer: String)] = [
            ("video-and-ad", true, true, "Ask App Not to Track"),
            ("video-only", true, false, "Allow"),
            ("ad-only", false, true, "Allow"),
            ("neither", false, false, "Ask App Not to Track"),
        ]
        for item in cases {
            let links = "{onboarding = {enabled = false; en = \"\(mp4)\";}; after_setup = {enabled = \(item.video); isAdShown = \(item.ad); en = \"\(mp4)\";};}"
            let app = makeVideoApp(
                language: "english",
                extra: ["-NKRemote.guide_videos", links, "-NKAsksNotifications", "YES", "-NKAsksTracking", "YES"],
                showsAds: true
            )
            app.resetAuthorizationStatus(for: .userTracking)
            app.launch()
            continuePastWelcome(app)
            let primaryAction = element(Identifier.primaryAction, in: app)
            for page in 2...3 {
                XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "\(item.name): setup page \(page) did not appear")
                settle()
                primaryAction.tap()
            }

            let title = app.staticTexts["permission.title"]
            let next = app.buttons["permission.continue"]
            let video = app.descendants(matching: .any)["guide.video"]
            XCTAssertTrue(next.waitForExistence(timeout: Timing.launchTimeout), "\(item.name): no sheet on Home")
            Thread.sleep(forTimeInterval: 1)
            if title.label.hasPrefix("Never miss") {
                XCTAssertEqual(app.staticTexts["permission.step"].label, "Permission 1 of 2")
                XCTAssertEqual(next.label, "Allow")
                capture("237-first-sheet-\(item.name)")
                next.tap()
                XCTAssertTrue(question.waitForExistence(timeout: 10), "iOS did not ask about notifications")
                XCTAssertTrue(title.exists, "The sheet should stay under iOS's question")
                capture("238-notifications-question-\(item.name)")
                // Don't Allow: the second sheet still comes.
                question.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(waitForLabel(title, prefix: "Help keep"), "The second sheet did not come after Don't Allow")
                XCTAssertEqual(app.staticTexts["permission.step"].label, "Permission 2 of 2")
                Thread.sleep(forTimeInterval: 1)
            }
            XCTAssertTrue(title.label.hasPrefix("Help keep"), "\(item.name): the ads sheet is missing")
            XCTAssertEqual(next.label, "Allow")
            XCTAssertFalse(video.exists, "\(item.name): the video should wait for both answers")
            XCTAssertFalse(debugLog(app).contains("Interstitial: "), "\(item.name): the ad should wait for both answers")
            capture("239-second-sheet-\(item.name)")
            next.tap()
            guard waitForTrackingQuestion(question, item.name) else {
                app.terminate()
                continue
            }
            XCTAssertTrue(title.exists, "\(item.name): the sheet should stay under iOS's question")
            XCTAssertFalse(video.exists, "\(item.name): the video should wait for the tracking answer")
            capture("243-tracking-question-\(item.name)")
            question.buttons[item.answer].firstMatch.tap()

            if item.video {
                XCTAssertTrue(waitForVideoToPlay(app), "\(item.name): the video did not play after the answers")
                XCTAssertFalse(next.exists, "\(item.name): the sheet should be gone")
                capture("240-video-\(item.name)")
                let log = debugLog(app)
                let answered = log.range(of: "tracking_permission", options: .backwards)
                let started = log.range(of: "video_started", options: .backwards)
                XCTAssertNotNil(answered, "\(item.name): the tracking answer was not recorded")
                if let answered, let started {
                    XCTAssertTrue(answered.lowerBound < started.lowerBound, "\(item.name): the video started before the answer")
                }
                XCTAssertFalse(log.contains("Interstitial: shown"), "\(item.name): the ad should wait for the video")
                // On a slow Mac the video can be over by now: only that its X goes on to the ad.
                let close = app.descendants(matching: .any)["guide.close"]
                XCTAssertTrue(close.waitForExistence(timeout: 50), "\(item.name): no X at the end of the video")
                close.tap()
                // The ad comes up right after, which can hold up a slow Mac's only look: look once more.
                XCTAssertTrue(waitForDisappearance(of: video) || !video.exists, "\(item.name): the X did not close the video")
            }
            if item.ad {
                // The ad covers the app, hiding its log element: either means that it is up.
                let logElement = app.descendants(matching: .any)["ads.debugLog"]
                let deadline = Date().addingTimeInterval(40)
                var isShown = false, isOver = false
                while Date() < deadline, !isShown, !isOver {
                    isShown = !logElement.exists || debugLog(app).contains("Interstitial: shown")
                    isOver = debugLog(app).contains("Interstitial: not shown")
                    if !isShown { Thread.sleep(forTimeInterval: 0.5) }
                }
                print("Order \(item.name): ad shown=\(isShown), none to show=\(isOver)")
                XCTAssertTrue(isShown || isOver, "\(item.name): the ad's turn never came")
                Thread.sleep(forTimeInterval: 1.5)
                capture("241-ad-\(item.name)")
            } else {
                XCTAssertTrue(waitForLog("after setup: off (isAdShown false)", in: app, timeout: 15), "\(item.name): the ad was not switched off")
                Thread.sleep(forTimeInterval: 3)
                XCTAssertFalse(debugLog(app).contains("Interstitial: shown"), "\(item.name): an ad showed although it is off")
                capture("242-home-\(item.name)")
            }
            if !item.video {
                XCTAssertFalse(video.exists, "\(item.name): the video showed although it is off")
            }
            app.terminate()
        }
    }

    /// The sheet before iOS's tracking question, in every language.
    @MainActor
    func test97PermissionSheetLanguages() {
        continueAfterFailure = true
        for language in Self.languages where language != "english" {
            let app = launchToPermissionSheet(language: language)
            capture("236-ad-support-sheet-\(language)")
            app.terminate()
        }
    }

    /// The setup steps' bottom sheet, like iOS's Keyboards page, in every language; tapping its switch
    /// opens Settings, as the button does.
    @MainActor
    func test98KeyboardSetupSheet() {
        continueAfterFailure = true
        for language in Self.languages {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "onboarding", "-NKSelectedLanguage", language,
                "-NKResetPreferences", "YES", "-NKSkipKeyboardSetup", "YES",
            ]
            app.launch()
            let primaryAction = element(Identifier.primaryAction, in: app)
            XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "\(language): welcome did not appear")
            for page in 2...3 {
                primaryAction.tap()
                Thread.sleep(forTimeInterval: 1.5)
                XCTAssertTrue(app.buttons["Neural Key"].exists || page == 3, "\(language): the keyboard's switch is missing")
                capture("244-setup-\(page)-\(language)")
            }
            app.terminate()
        }

        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "onboarding", "-NKSelectedLanguage", "english", "-NKResetPreferences", "YES"]
        app.launch()
        let primaryAction = element(Identifier.primaryAction, in: app)
        XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Welcome did not appear")
        primaryAction.tap()
        let keyboardSwitch = app.buttons["Neural Key"]
        XCTAssertTrue(keyboardSwitch.waitForExistence(timeout: 5), "The keyboard's switch is missing")
        Thread.sleep(forTimeInterval: 1)
        keyboardSwitch.tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "The switch did not open Settings")
        Thread.sleep(forTimeInterval: 4)
        capture("245-settings-from-switch")
    }

    /// iOS's tracking question after Continue. A simulator showed it two minutes late once, and then over the
    /// next test: this waits for it, so that every case is tried, and fails when it took too long.
    @MainActor
    private func waitForTrackingQuestion(_ question: XCUIElement, _ name: String) -> Bool {
        let start = Date()
        let came = question.waitForExistence(timeout: 200)
        let seconds = Date().timeIntervalSince(start)
        print("Tracking question \(name): came=\(came) after \(String(format: "%.1f", seconds)) s")
        XCTAssertTrue(came, "\(name): iOS did not ask about tracking")
        XCTAssertLessThan(seconds, 20, "\(name): iOS asked about tracking late")
        return came
    }

    @MainActor
    private func waitForLabel(_ element: XCUIElement, prefix: String, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists, element.label.hasPrefix(prefix) { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    /// Our sheet before one of iOS's questions, when it comes up (not when iOS already has the answer).
    @MainActor
    private func continueFromPermissionSheet(_ app: XCUIApplication) {
        let button = app.buttons["permission.continue"]
        if button.waitForExistence(timeout: 10) {
            Thread.sleep(forTimeInterval: 1)
            button.tap()
        }
    }

    /// Someone who set up an earlier version: the splash goes straight to Home, where the sheet comes up.
    @MainActor
    private func launchToPermissionSheet(language: String = "english", extra: [String] = []) -> XCUIApplication {
        let app = makeApp(showsAds: true)
        app.resetAuthorizationStatus(for: .userTracking)
        app.launchArguments += [
            "-NKSelectedLanguage", language, "-NKAsksTracking", "YES", "-NKOnboardingDone", "YES",
            "-NKDisableInterstitial", "YES", "-NKMetaEvents", "YES",
        ] + extra
        app.launch()
        XCTAssertTrue(
            app.buttons["permission.continue"].waitForExistence(timeout: Timing.launchTimeout),
            "\(language): the sheet did not come up on Home"
        )
        // It has slid up.
        Thread.sleep(forTimeInterval: 1)
        return app
    }

    /// The keyboard's Refill, the first time: the calculator video starts downloading as the splash
    /// opens. When it isn't ready after it (a slow connection), a bar shows how far it has come,
    /// then it plays and gives the rewrites.
    @MainActor
    func test93CalculatorVideoAfterRefill() {
        continueAfterFailure = true
        for (language, folder, name) in [("english", "en", "English"), ("arabic", "ar", "Arabic")] {
            // 150 rewrites left: nothing loads before Refill.
            let app = makeCalculatorVideoApp(
                links: "{calculator = {enabled = true; \(folder) = \"\(Self.calculatorVideo(name))\";};}",
                language: language, rewrites: 150, extra: ["-NKGuideVideoSlowLoad", "YES"]
            )
            app.launch()
            XCTAssertTrue(app.buttons["home.getMore"].waitForExistence(timeout: Timing.launchTimeout), "\(language): Get More is missing")
            Thread.sleep(forTimeInterval: 3)
            XCTAssertFalse(debugLog(app).contains("video_type=calculator"), "\(language): the video loaded with rewrites to spare")
            app.open(URL(string: "neuralkey://rewrites")!)

            let loader = app.descendants(matching: .any)["guide.loading"]
            XCTAssertTrue(loader.waitForExistence(timeout: 30), "\(language): the loading screen did not show")
            Thread.sleep(forTimeInterval: 2)
            // A snapshot: the loader can go between looking for it and reading it.
            let loading = try? loader.snapshot()
            print("Calculator video loading, \(language): \(loading.map { "\($0.label) \($0.value ?? "-")" } ?? "gone")")
            capture("253-calculator-video-loading-\(folder)")
            XCTAssertTrue(waitForVideoToPlay(app), "\(language): the video did not play after loading")
            let log = debugLog(app)
            let refill = log.components(separatedBy: "URL: neuralkey://rewrites").last ?? ""
            let started = refill.range(of: "video_preload_started language=\(folder) video_type=calculator")
            let home = refill.range(of: "Route: splash → home")
            XCTAssertNotNil(started, "\(language): the video did not start downloading after Refill. Log: \(log)")
            if let started, let home {
                XCTAssertTrue(started.lowerBound < home.lowerBound, "\(language): the download started after the splash")
            } else {
                XCTFail("\(language): Refill did not go through the splash. Log: \(log)")
            }
            closeVideoAtEnd(app, language)
            XCTAssertTrue(app.buttons["reward.done"].waitForExistence(timeout: Timing.transitionTimeout), "\(language): no rewrites after the video")
            app.terminate()
        }
    }

    /// The calculator videos in Remote Config (about 17 seconds each).
    private static func calculatorVideo(_ language: String) -> String {
        "https://firebasestorage.googleapis.com/v0/b/find-my-phone-46f77.firebasestorage.app/o/calculator%2FAdobe%20Express%20-%20NeuralKey-Calculator-\(language)-1080p.mp4?alt=media"
    }

    /// Home with 90 rewrites left (running low) unless given, the ad counted as watched at once, and the
    /// rating dialog on.
    @MainActor
    private func makeCalculatorVideoApp(
        links: String, language: String, rewrites: Int = 90, extra: [String] = []
    ) -> XCUIApplication {
        makeVideoApp(language: language, extra: [
            "-NKInitialRoute", "home", "-NKStartRewrites", "\(rewrites)", "-NKSkipRewarded", "YES",
            "-NKReviewPrompt", "YES", "-NKRemote.guide_videos", links,
        ] + extra, fastClock: false)
    }

    /// "Not Now" on Apple's rating dialog, in the app or over it (in the simulator's language).
    @MainActor
    private func ratingDialogButton(in app: XCUIApplication, within timeout: TimeInterval) -> XCUIElement? {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            for host in [app, springboard] {
                let button = host.buttons.matching(NSPredicate(format: "label == %@", "Not Now")).firstMatch
                if button.exists { return button }
            }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date() < deadline
        return nil
    }

    /// The Celebrate tone: sixth of Improve's chips on a new install, further forward once it is
    /// used, and added once, after the tones used most, for someone who had already picked theirs.
    @MainActor
    func test87CelebrateTone() {
        let base = ["-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKSelectedLanguage", Self.defaultLanguage]
        func openImprove(_ extraArguments: [String]) -> XCUIApplication {
            let app = makeApp()
            app.launchArguments += base + extraArguments
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            type("hello", in: app)
            tapImprove(in: app)
            return app
        }
        func tapImprove(in app: XCUIApplication) {
            let improve = app.buttons["keyboard.suggestions.improve"]
            XCTAssertTrue(improve.waitForExistence(timeout: Timing.transitionTimeout), "Improve is missing")
            improve.tap()
            XCTAssertTrue(app.buttons["keyboard.improve.option.1"].waitForExistence(timeout: Timing.transitionTimeout), "No options")
        }
        let prefix = "keyboard.improve.tone."
        func chips(in app: XCUIApplication) -> [String] {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
                .allElementsBoundByIndex
                .sorted { $0.frame.minX < $1.frame.minX }
                .map { String($0.identifier.dropFirst(prefix.count)) }
        }

        // A new install.
        var app = openImprove(["-NKResetPreferences", "YES"])
        XCTAssertEqual(Array(chips(in: app).prefix(7)), ["improve", "rephrase", "humanize", "fixGrammar", "simplify", "celebrate", "emojify"], "New install")
        settle()
        capture("250-celebrate-row")
        // Sixth is past the screen's edge: drag the row until it shows.
        let celebrate = app.buttons[prefix + "celebrate"]
        let rowY = app.buttons[prefix + "improve"].frame.midY
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for _ in 0..<4 where celebrate.frame.maxX > app.frame.width * 0.9 {
            origin.withOffset(CGVector(dx: app.frame.width * 0.8, dy: rowY))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.width * 0.35, dy: rowY)))
            settle()
        }
        celebrate.tap()
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label CONTAINS '(celebrate)'")).firstMatch
                .waitForExistence(timeout: Timing.transitionTimeout),
            "Celebrate's options did not appear"
        )
        settle()
        capture("251-celebrate-picked")

        // Used once more than the others, it comes first of the tones.
        app.buttons["keyboard.improve.back"].tap()
        tapImprove(in: app)
        XCTAssertEqual(Array(chips(in: app).prefix(4)), ["improve", "rephrase", "celebrate", "humanize"], "Order by use")
        app.terminate()

        // The first launch after the update, with tones picked before it (saved ones are read from
        // the launch arguments), then a normal launch: Celebrate was added among them.
        app = makeApp()
        app.launchArguments += base + [
            "-NKCelebratePlaced", "NO", "-NKSelectedTones", "(humanize,persuasive,simplify,funny,formal)"
        ]
        app.launch()
        XCTAssertTrue(app.textFields[Identifier.testField].waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        settle()
        app.terminate()
        app = openImprove([])
        let updated = chips(in: app)
        XCTAssertEqual(
            updated, ["improve", "rephrase", "humanize", "simplify", "celebrate", "formal", "funny", "persuasive"],
            "After an update: the tones picked before it stay, with Celebrate among them"
        )
    }

    /// Get More right after launch, before the rewarded ad has loaded: "Loading Ad.." shows
    /// over Home until the ad opens (or it fails and the toast says so).
    @MainActor
    func test33AdLoading() {
        continueAfterFailure = true
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKDisableInterstitial", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        settle()
        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Timing.transitionTimeout), "Get More is missing")
        getMore.tap()
        watchAdFromOffer(in: app)
        let loading = app.descendants(matching: .any)["ad.loading"]
        if loading.waitForExistence(timeout: 3) {
            capture("90-ad-loading")
            // Without a test ad to give, AdMob takes about a minute to fail.
            XCTAssertTrue(loading.waitForNonExistence(timeout: 75), "Loading Ad.. should go once the ad opens or fails")
        } else {
            capture("90-ad-loaded-at-once")
        }
    }

    @MainActor
    func test28RewardedAd() throws {
        continueAfterFailure = true
        let app = makeApp(showsAds: true)
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKResetPreferences", "YES", "-NKDisableInterstitial", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        XCTAssertTrue(element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout), "Home screen did not appear")
        Thread.sleep(forTimeInterval: 8)

        let getMore = app.buttons["home.getMore"]
        XCTAssertTrue(getMore.waitForExistence(timeout: Timing.transitionTimeout), "Get More is missing")
        getMore.tap()
        watchAdFromOffer(in: app)
        Thread.sleep(forTimeInterval: 6)
        capture("91-rewarded-ad")
        // Google's test rewarded unit sometimes has no ad to give (AdMob waits about a minute,
        // then fails): Home says so in its toast, and there is nothing more to test here.
        let loading = app.descendants(matching: .any)["ad.loading"]
        if loading.exists {
            _ = loading.waitForNonExistence(timeout: 75)
            if element("home.toast", in: app).waitForExistence(timeout: 3) {
                capture("91-rewarded-ad-no-fill")
                throw XCTSkip("AdMob had no test rewarded ad to show this time")
            }
        }

        // Let the test ad play to the end, then close it.
        // The dialog's Done button tells it is up (and stops the taps: one more at the top
        // right would land on Home's menu once the ad is gone).
        let dialog = app.buttons["reward.done"]
        let deadline = Date().addingTimeInterval(75)
        var waited: TimeInterval = 0
        var attempt = 0
        while !dialog.exists, Date() < deadline {
            Thread.sleep(forTimeInterval: 3)
            waited += 3
            guard waited >= 33 else { continue }
            attempt += 1
            // The visible ✕ (next to "Reward granted", top right) has no label; the labelled
            // "Close Advertisement" button may belong to the video behind the end card. Try both.
            let close = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'close' OR identifier CONTAINS[c] 'close'")).firstMatch
            if attempt.isMultiple(of: 2), close.exists, close.isHittable {
                close.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.945, dy: 0.089)).tap()
            }
            // Give the ad time to close and the dialog time to come up before another tap.
            if dialog.waitForExistence(timeout: 8) {
                break
            }
        }
        XCTAssertTrue(dialog.waitForExistence(timeout: 5), "The congratulations dialog should show after the reward")
        settle()
        capture("92-reward-dialog")

        app.buttons["reward.done"].tap()
        XCTAssertTrue(dialog.waitForNonExistence(timeout: 3), "Done should close the dialog")
        settle()
        capture("93-home-after-reward")
    }

    /// Opens Home with a fresh setup and taps the test field, so the in-app keyboard shows.
    @MainActor
    private func launchHome(extraArguments: [String] = []) -> XCUIApplication {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKPreviewRewrites", "YES", "-NKResetPreferences", "YES",
            "-NKSelectedLanguage", Self.defaultLanguage
        ] + extraArguments
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        return app
    }

    /// Sets the simulator to Light or Dark through the CI capture helper.
    @MainActor
    @discardableResult
    private func setSimulatorAppearance(_ style: String) -> Bool {
        let done = hostCapture("appearance-\(style)-\(UUID().uuidString.prefix(6))", command: "appearance-\(style)")
        if done {
            Thread.sleep(forTimeInterval: 1.5)
        }
        return done
    }

    @MainActor
    private func waitForValue(_ value: String, of element: XCUIElement) -> Bool {
        let deadline = Date().addingTimeInterval(Timing.transitionTimeout)
        while Date() < deadline {
            if element.value as? String == value { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    /// Debug prompt lab: sample messages through the old, current and candidate rewrite prompts
    /// with the real Gemini API; the options and token use go to the app log ("PromptLab|").
    @MainActor
    func test98PromptLab() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage, "-NKPromptLab", "YES"]
        // PROMPT_LAB_PARALLEL=N: N requests at once, to test the API key's rate limit.
        if let parallel = ProcessInfo.processInfo.environment["PROMPT_LAB_PARALLEL"], !parallel.isEmpty {
            app.launchArguments += ["-NKPromptLabParallel", parallel]
        }
        app.launch()
        let log = app.descendants(matching: .any)["ads.debugLog"]
        let deadline = Date().addingTimeInterval(1200)
        var finished = false
        while Date() < deadline {
            if (log.value as? String ?? "").contains("PromptLab: done") {
                finished = true
                break
            }
            Thread.sleep(forTimeInterval: 3)
        }
        XCTAssertTrue(finished, "The prompt lab did not finish in 20 minutes")
        app.terminate()
    }

    /// Improve with the real Gemini API. Skipped when the build has no API key.
    @MainActor
    func test18ImproveLive() throws {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKSelectedLanguage", Self.defaultLanguage]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        type("hey", in: app)
        keyElement("key.space", in: app).tap()
        for word in ["how", "r", "u", "wanna", "meet", "tmrw"] {
            type(word, in: app)
            keyElement("key.space", in: app).tap()
        }
        app.buttons["keyboard.suggestions.improve"].tap()

        let message = element("keyboard.improve.message", in: app)
        let firstOption = app.buttons["keyboard.improve.option.1"]
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline, !firstOption.exists, !message.exists {
            Thread.sleep(forTimeInterval: 0.5)
        }
        if message.exists {
            capture("60-improve-live-message")
            if message.label.contains("not configured") {
                throw XCTSkip("No Gemini API key in this build: \(message.label)")
            }
            XCTFail("Gemini returned an error: \(message.label)")
            return
        }
        XCTAssertTrue(firstOption.exists, "Gemini did not answer within 40 seconds")
        XCTAssertTrue(app.buttons["keyboard.improve.option.3"].exists, "Gemini should give three options")
        print("Gemini options: \((1...3).map { app.buttons["keyboard.improve.option.\($0)"].label })")
        settle()
        capture("60-improve-live")

        // Training data: switching the tone saves Improve's options with none picked; applying a
        // Rephrase option saves those with the picked one. The app log shows Firestore's answer.
        app.buttons["keyboard.improve.tone.rephrase"].tap()
        XCTAssertTrue(firstOption.waitForExistence(timeout: 40), "Rephrase did not answer")
        let picked = firstOption.label
        firstOption.tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboard.improve", in: app)), "Applying an option should close Improve")
        print("Applied Rephrase option: \(picked)")
        // Give the uploads time to finish before the app is closed.
        Thread.sleep(forTimeInterval: 8)
    }

    /// Improve inside the real Neural Key keyboard (the extension) with Full Access on, the only
    /// way an extension may reach the network: the toolbar on an empty field, the wand in the
    /// suggestions row, then Gemini's options put into the field. A build without an API key
    /// shows "not configured" and the test is skipped after checking the panel.
    @MainActor
    func test19ExtensionImprove() throws {
        enableNeuralKeyKeyboard()
        enableFullAccess()

        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKSelectedLanguage", Self.defaultLanguage
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the Neural Key keyboard")

        let toolbarImprove = element("keyboard.toolbar.improve", in: app)
        XCTAssertTrue(toolbarImprove.waitForExistence(timeout: Timing.transitionTimeout), "The keyboard toolbar should show on an empty field")
        for id in ["translate", "clipboard", "settings"] {
            XCTAssertTrue(element("keyboard.toolbar.\(id)", in: app).exists, "Toolbar button \(id) is missing")
        }
        settle()
        capture("61-extension-toolbar")

        type("hey", in: app)
        for word in ["how", "r", "u", "wanna", "meet", "tmrw"] {
            keyElement("key.space", in: app).tap()
            type(word, in: app)
        }
        let typed = fieldText(field)
        let wand = element("keyboard.suggestions.improve", in: app)
        XCTAssertTrue(wand.waitForExistence(timeout: Timing.transitionTimeout), "Typing should show the suggestions row with Improve")
        wand.tap()

        let message = element("keyboard.improve.message", in: app)
        let firstOption = element("keyboard.improve.option.1", in: app)
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline, !firstOption.exists, !message.exists {
            Thread.sleep(forTimeInterval: 0.5)
        }
        if message.exists {
            settle()
            capture("62-extension-improve-message")
            XCTAssertFalse(message.label.contains("Full Access"), "Full Access is on, but the keyboard says: \(message.label)")
            if message.label.contains("not configured") {
                throw XCTSkip("No Gemini API key in this build: \(message.label)")
            }
            XCTFail("Gemini returned an error: \(message.label)")
            return
        }
        XCTAssertTrue(firstOption.exists, "Gemini did not answer within 40 seconds")
        XCTAssertTrue(element("keyboard.improve.option.3", in: app).exists, "Gemini should give three options")
        print("Extension Gemini options: \((1...3).map { element("keyboard.improve.option.\($0)", in: app).label })")
        settle()
        capture("62-extension-improve-options")

        firstOption.tap()
        XCTAssertTrue(waitForDisappearance(of: element("keyboard.improve", in: app)), "Picking an option should close Improve")
        let applied = fieldText(field)
        print("Field after applying option 1: \(applied)")
        XCTAssertFalse(applied.isEmpty, "The option should be in the field")
        XCTAssertNotEqual(applied, typed, "The field should hold the rewritten text, not the typed text")
        settle()
        capture("63-extension-improve-applied")
    }

    @MainActor
    func test06InAppKeyboard() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()

        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")
        XCTAssertEqual(key("q", in: app).label, "Q", "An empty field should start capitalized")

        type("hello", in: app)
        assertFieldText(field, equals: "Hello")
        let verbatim = app.buttons["keyboard.suggestion.0"]
        XCTAssertEqual(verbatim.label, "“Hello”", "The typed word should be offered as the first suggestion")
        verbatim.tap()
        assertFieldText(field, equals: "Hello ")

        type("worl", in: app)
        keyElement("key.delete", in: app).tap()
        assertFieldText(field, equals: "Hello wor")

        keyElement("key.shift", in: app).tap()
        XCTAssertEqual(key("l", in: app).label, "L", "Shift should capitalize the next letter")
        type("l", in: app)
        XCTAssertEqual(key("d", in: app).label, "d", "Shift should release after one letter")
        type("d", in: app)
        assertFieldText(field, equals: "Hello worLd")

        keyElement("key.shift", in: app).doubleTap()
        type("ab", in: app)
        assertFieldText(field, equals: "Hello worLdAB")
        keyElement("key.shift", in: app).tap()
        XCTAssertEqual(key("c", in: app).label, "c", "Caps lock should turn off")

        keyElement("key.layer.123", in: app).tap()
        XCTAssertTrue(key("1", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Numbers layer did not open")
        type("7", in: app)
        keyElement("key.layer.#+=", in: app).tap()
        XCTAssertTrue(key("[", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Symbols layer did not open")
        settle()
        capture("18-keyboard-symbols")
        type("#", in: app)
        keyElement("key.space", in: app).tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Space should return to letters")
        assertFieldText(field, equals: "Hello worLdAB7# ")

        type("ok", in: app)
        keyElement("key.space", in: app).doubleTap()
        assertFieldText(field, equals: "Hello worLdAB7# ok. ")
        XCTAssertEqual(key("q", in: app).label, "Q", "A new sentence should start capitalized")

        key("e", in: app).press(forDuration: 1.2)
        XCTAssertTrue(fieldText(field).hasSuffix("E"), "Letting go of a held key should type its own letter")

        keyElement("key.return", in: app).tap()
        XCTAssertTrue(waitForDisappearance(of: key("q", in: app)), "Return should dismiss the keyboard")
    }

    @MainActor
    func test07KeyboardDesignStates() {
        let states: [(capture: String, arguments: [String], layer: String?)] = [
            ("13-keyboard-letters", ["-NKKeyboardAutoCapitalize", "NO"], nil),
            ("14-keyboard-numbers", ["-NKKeyboardSuggestions", "NO"], "key.layer.123"),
            ("15-keyboard-go", [
                "-NKKeyboardSuggestions", "NO", "-NKKeyboardSystemRow", "NO",
                "-NKKeyboardReturnKey", "go", "-NKKeyboardAutoCapitalize", "NO"
            ], nil),
            ("16-keyboard-phone", ["-NKKeyboardType", "phonePad"], nil),
            ("17-keyboard-popup", ["-NKKeyboardAutoCapitalize", "NO", "-NKKeyboardPreviewKey", "g"], nil)
        ]

        for state in states {
            let app = makeApp()
            app.launchArguments += ["-NKInitialRoute", "home"] + state.arguments
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            XCTAssertTrue(
                keyElement("key.delete", in: app).waitForExistence(timeout: Timing.transitionTimeout),
                "Keyboard did not appear for \(state.capture)"
            )
            if let layer = state.layer {
                keyElement(layer, in: app).tap()
            }
            if state.capture == "16-keyboard-phone" {
                type("5", in: app)
                assertFieldText(field, equals: "5")
                keyElement("key.delete", in: app).tap()
            }
            settle()
            capture(state.capture)
            app.terminate()
        }
    }

    @MainActor
    func test08KeyboardSetupThroughSettings() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "onboarding", "-NKResetPreferences", "YES"]
        app.launch()

        let primaryAction = element(Identifier.primaryAction, in: app)
        XCTAssertTrue(primaryAction.waitForExistence(timeout: Timing.launchTimeout), "Onboarding did not appear")
        primaryAction.tap()
        XCTAssertTrue(
            element(Identifier.pageIndicator, label: "Page 2 of 3", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Add Keyboard step did not appear"
        )
        settle()
        capture("20-setup-add-keyboard")

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(openSettings(from: app, settings: settings), "Open Settings did not open the Settings app")
        openKeyboardSettings(in: settings)

        let keyboardSwitch = settings.switches["Neural Key"]
        XCTAssertTrue(keyboardSwitch.waitForExistence(timeout: Timing.transitionTimeout), "NeuralKey keyboard switch is missing in Settings")
        turnOn(keyboardSwitch)
        XCTAssertTrue(waitUntilOn(keyboardSwitch), "NeuralKey keyboard did not turn on")
        settle()
        capture("21-settings-keyboard-added")

        app.activate()
        XCTAssertTrue(
            element(Identifier.pageIndicator, label: "Page 3 of 3", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "Returning after adding the keyboard should show the Full Access step"
        )
        settle()
        capture("22-setup-full-access")

        XCTAssertTrue(openSettings(from: app, settings: settings), "Open Settings did not reopen Settings")
        openKeyboardSettings(in: settings)
        let fullAccessSwitch = settings.switches["Allow Full Access"]
        XCTAssertTrue(fullAccessSwitch.waitForExistence(timeout: Timing.transitionTimeout), "Allow Full Access switch is missing")
        if switchIsOn(fullAccessSwitch) == false {
            turnOn(fullAccessSwitch)
            let allow = settings.alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: Timing.transitionTimeout) {
                allow.tap()
            }
        }
        XCTAssertTrue(waitUntilOn(fullAccessSwitch), "Full Access did not turn on")
        settle()
        capture("23-settings-full-access")

        // iOS terminates the app when Full Access changes, so this relaunches it;
        // the saved setup progress must bring the user straight to Home (not as a new install).
        if let index = app.launchArguments.firstIndex(of: "-NKResetPreferences"), index + 1 < app.launchArguments.count {
            app.launchArguments[index + 1] = "NO"
        }
        // activate() would start it again with the first launch's arguments (a new install).
        if app.state == .notRunning {
            app.launch()
        } else {
            app.activate()
        }
        XCTAssertTrue(
            element(Identifier.homeTitle, in: app).waitForExistence(timeout: Timing.launchTimeout),
            "Returning after allowing Full Access should continue to Home"
        )
        XCTAssertTrue(app.staticTexts["Allow Full Access"].exists, "Home should list the Allow Full Access step")
        XCTAssertTrue(app.staticTexts["Keyboard Enabled ✓"].exists, "Home should show the keyboard as enabled")
        XCTAssertTrue(app.staticTexts["Full Access Allowed ✓"].exists, "Home should show Full Access as allowed")
        print("Home setup rows: \(app.switches.allElementsBoundByIndex.map(\.label))")
        settle()
        capture("24-home-after-setup")
    }

    @MainActor
    func test09NeuralKeyKeyboardExtension() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES"]
        app.launch()

        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        if !selectNeuralKeyKeyboard(in: app) {
            // Not enabled yet (test08 normally does it): turn it on in Settings and come back.
            enableNeuralKeyKeyboard()
            app.activate()
            // Coming back from Settings can take a moment, and the first globe press sometimes
            // only brings the system keyboard back: try twice.
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing after Settings")
            field.tap()
            var switched = selectNeuralKeyKeyboard(in: app)
            if !switched {
                settle()
                field.tap()
                switched = selectNeuralKeyKeyboard(in: app)
            }
            XCTAssertTrue(switched, "Could not switch to the NeuralKey keyboard")
        }
        XCTAssertEqual(key("q", in: app).label, "Q", "An empty field should start capitalized")
        settle()
        capture("25-extension-letters")

        type("hello", in: app)
        keyElement("key.space", in: app).tap()
        type("world", in: app)
        assertFieldText(field, equals: "Hello world")
        settle()
        capture("26-extension-typing")

        keyElement("key.layer.123", in: app).tap()
        XCTAssertTrue(key("1", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Numbers layer did not open")
        type("7", in: app)
        assertFieldText(field, equals: "Hello world7")
        settle()
        capture("27-extension-numbers")

        keyElement("key.delete", in: app).tap()
        assertFieldText(field, equals: "Hello world")
        app.terminate()

        // A light keyboard field: NeuralKey should switch to its light look.
        let lightApp = makeApp()
        lightApp.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKSystemKeyboardAppearance", "light"
        ]
        lightApp.launch()
        let lightField = lightApp.textFields[Identifier.testField]
        XCTAssertTrue(lightField.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        lightField.tap()
        XCTAssertTrue(selectNeuralKeyKeyboard(in: lightApp), "NeuralKey keyboard is not active in the light field")
        type("hi", in: lightApp)
        assertFieldText(lightField, equals: "Hi")
        settle()
        capture("28-extension-light")
    }

    /// Taps Open Settings, retrying once when a slow simulator drops the tap mid-transition.
    @MainActor
    private func openSettings(from app: XCUIApplication, settings: XCUIApplication) -> Bool {
        for _ in 0..<2 {
            let action = element(Identifier.primaryAction, in: app)
            guard action.waitForExistence(timeout: Timing.transitionTimeout) else { return false }
            action.tap()
            if settings.wait(for: .runningForeground, timeout: Timing.launchTimeout) {
                return true
            }
            app.activate()
        }
        return false
    }

    /// Taps the empty space between and around keys on the NeuralKey keyboard: as on iOS, every
    /// gap belongs to the nearest key, so there is no dead space between the white key faces.
    @MainActor
    func test12KeyTouchAreasCoverGaps() {
        let app = makeApp()
        app.launchArguments += [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES",
            "-NKSystemKeyboardAppearance", "light", "-NKSystemKeyboardAutocapitalization", "none"
        ]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        if !selectNeuralKeyKeyboard(in: app) {
            enableNeuralKeyKeyboard()
            app.activate()
            // Coming back from Settings can take a moment, and the first globe press sometimes
            // only brings the system keyboard back: try twice.
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing after Settings")
            field.tap()
            var switched = selectNeuralKeyKeyboard(in: app)
            if !switched {
                settle()
                field.tap()
                switched = selectNeuralKeyKeyboard(in: app)
            }
            XCTAssertTrue(switched, "Could not switch to the NeuralKey keyboard")
        }
        settle()

        let q = key("q", in: app).frame
        let w = key("w", in: app).frame
        let p = key("p", in: app).frame
        let a = key("a", in: app).frame
        let l = key("l", in: app).frame
        let z = key("z", in: app).frame
        let shift = keyElement("key.shift", in: app).frame
        let space = keyElement("key.space", in: app).frame
        let screen = app.windows.firstMatch.frame
        print("Key touch areas: q \(q), w \(w), p \(p), a \(a), l \(l), shift \(shift), z \(z), space \(space), screen \(screen)")

        // Touch areas meet edge to edge: no dead space between keys, rows or at the screen edges.
        let tolerance: CGFloat = 0.5
        XCTAssertEqual(q.maxX, w.minX, accuracy: tolerance, "Gap between q and w is not fully covered")
        XCTAssertEqual(shift.maxX, z.minX, accuracy: tolerance, "Gap between shift and z is not fully covered")
        XCTAssertEqual(q.maxY, a.minY, accuracy: tolerance, "Gap between the first and second rows is not fully covered")
        XCTAssertEqual(a.minX, screen.minX, accuracy: tolerance, "Margin left of a is not covered")
        XCTAssertEqual(p.maxX, screen.maxX, accuracy: tolerance, "Margin right of p is not covered")
        // iOS's globe strip starts right under the bottom row, so that row is as tall as the others.
        XCTAssertEqual(space.height, q.height, accuracy: 1, "The bottom row should take touches down to the bottom edge")

        // Taps that land in the empty space still type the nearest key.
        let taps: [(String, CGPoint)] = [
            ("q, right of its face", CGPoint(x: q.maxX - 1, y: q.midY)),
            ("w, left of its face", CGPoint(x: w.minX + 1, y: w.midY)),
            ("a, in the left margin", CGPoint(x: a.minX + 2, y: a.midY)),
            ("l, in the right margin", CGPoint(x: l.maxX - 2, y: l.midY)),
            ("q, below its face", CGPoint(x: q.midX, y: q.maxY - 1)),
            ("a, above its face", CGPoint(x: a.midX, y: a.minY + 1)),
            ("space, below the bottom row", CGPoint(x: space.midX, y: space.maxY - 2)),
            ("z, between shift and z", CGPoint(x: z.minX + 1, y: z.midY))
        ]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (description, point) in taps {
            origin.withOffset(CGVector(dx: point.x, dy: point.y)).tap()
            print("Tapped \(description) at \(point): field is now \(fieldText(field))")
        }
        assertFieldText(field, equals: "qwalqa z")
        settle()
        capture("45-touch-areas")
    }

    /// Word prediction in the in-app keyboard, from the word lists the app downloads at launch:
    /// a SymSpell correction ("helo" → "Hello"), next-word suggestions after a space, and a new
    /// word learned after it is typed twice.
    @MainActor
    func test13WordPrediction() {
        let app = makeApp()
        app.launchArguments += ["-NKInitialRoute", "home"]
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "In-app keyboard did not appear")

        type("helo", in: app)
        let correction = suggestion("Hello", in: app)
        XCTAssertTrue(
            correction.waitForExistence(timeout: Timing.dictionaryTimeout),
            "\"Helo\" should offer \"Hello\" once the word lists are downloaded; suggestions: \(suggestionLabels(in: app))"
        )
        settle()
        capture("46-prediction-correction")
        correction.tap()
        assertFieldText(field, equals: "Hello ")
        print("Next words after \"Hello\": \(suggestionLabels(in: app))")
        XCTAssertFalse(app.buttons["keyboard.suggestion.0"].label.isEmpty, "A next word should be suggested after a space")
        settle()
        capture("47-prediction-next-word")

        for _ in 0..<2 {
            type("zorvak", in: app)
            keyElement("key.space", in: app).tap()
        }
        type("zorv", in: app)
        XCTAssertTrue(
            suggestion("zorvak", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "A word typed twice should be learned; suggestions: \(suggestionLabels(in: app))"
        )
        settle()
        capture("48-prediction-learned-word")

        // A long word with three letters too many.
        keyElement("key.space", in: app).tap()
        type("confidentllyyy", in: app)
        XCTAssertTrue(
            suggestion("confidently", in: app).waitForExistence(timeout: Timing.transitionTimeout),
            "\"confidentllyyy\" should offer \"confidently\"; suggestions: \(suggestionLabels(in: app))"
        )
        settle()
        capture("48b-prediction-long-misspelling")
    }

    /// Captures the NeuralKey keyboard in the design's state (lowercase, default suggestions)
    /// in light mode, compared with the design references 13/14 (letters/numbers), and dark mode.
    @MainActor
    func test11ExtensionMatchesDesign() {
        for appearance in ["light", "dark"] {
            let app = makeApp()
            app.launchArguments += [
                "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES",
                "-NKSystemKeyboardAppearance", appearance, "-NKSystemKeyboardAutocapitalization", "none"
            ]
            app.launch()
            let field = app.textFields[Identifier.testField]
            XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
            field.tap()
            if !selectNeuralKeyKeyboard(in: app) {
                enableNeuralKeyKeyboard()
                app.activate()
                field.tap()
                XCTAssertTrue(selectNeuralKeyKeyboard(in: app), "Could not switch to the NeuralKey keyboard")
            }
            XCTAssertEqual(key("q", in: app).label, "q", "A field without autocapitalization should start lowercase")
            settle()
            capture("42-extension-letters-\(appearance)")

            keyElement("key.layer.123", in: app).tap()
            XCTAssertTrue(key("1", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Numbers layer did not open")
            settle()
            capture("44-extension-numbers-\(appearance)")
            app.terminate()
        }
    }

    /// A filmed walk through the whole NeuralKey keyboard: it pops up, types with key
    /// bubbles, and covers shift, caps lock, accents, numbers, symbols, delete and return.
    @MainActor
    func test10KeyboardTour() {
        let launchArguments = [
            "-NKInitialRoute", "home", "-NKUseSystemKeyboard", "YES", "-NKSystemKeyboardAppearance", "light"
        ]

        // Make NeuralKey the active keyboard first, so the filmed tap brings it straight up.
        let setup = makeApp()
        setup.launchArguments += launchArguments
        setup.launch()
        let setupField = setup.textFields[Identifier.testField]
        XCTAssertTrue(setupField.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        setupField.tap()
        if !selectNeuralKeyKeyboard(in: setup) {
            enableNeuralKeyKeyboard()
            setup.activate()
            setupField.tap()
            XCTAssertTrue(selectNeuralKeyKeyboard(in: setup), "Could not switch to the NeuralKey keyboard")
        }
        setup.terminate()

        let app = makeApp()
        app.launchArguments += launchArguments
        app.launch()
        let field = app.textFields[Identifier.testField]
        XCTAssertTrue(field.waitForExistence(timeout: Timing.launchTimeout), "Test field is missing")
        settle()

        field.tap()
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "NeuralKey keyboard did not pop up")
        settle()
        capture("30-tour-keyboard-up")

        holdKey("h", capture: "31-tour-popup-h", in: app)
        tourType("ello", in: app)
        assertFieldText(field, equals: "Hello")
        settle()
        capture("32-tour-hello")

        tourTap("key.space", in: app)
        tourType("world", in: app)
        keyElement("key.space", in: app).doubleTap()
        assertFieldText(field, equals: "Hello world. ")
        settle()
        capture("33-tour-sentence")

        holdKey("e", capture: "34-tour-accents", in: app)
        XCTAssertTrue(fieldText(field).hasSuffix("E"), "Letting go of a held e should type its own letter")
        tourTap("key.delete", in: app)
        assertFieldText(field, equals: "Hello world. ")

        tourType("i", in: app)
        keyElement("key.shift", in: app).doubleTap()
        tourType("os", in: app)
        assertFieldText(field, equals: "Hello world. IOS")
        settle()
        capture("35-tour-caps-lock")
        tourTap("key.shift", in: app)
        tourTap("key.space", in: app)

        tourTap("key.layer.123", in: app)
        XCTAssertTrue(key("1", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Numbers layer did not open")
        settle()
        capture("36-tour-numbers")
        holdKey("2", capture: "37-tour-popup-2", in: app)
        tourType("026", in: app)

        tourTap("key.layer.#+=", in: app)
        XCTAssertTrue(key("[", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Symbols layer did not open")
        settle()
        capture("38-tour-symbols")
        holdKey("#", capture: "39-tour-popup-hash", in: app)
        tourTap("key.space", in: app)
        XCTAssertTrue(key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout), "Space should return to letters")

        tourType("oj", in: app)
        tourTap("key.delete", in: app)
        tourType("k", in: app)
        assertFieldText(field, equals: "Hello world. IOS 2026# ok")
        settle()
        capture("40-tour-final")

        tourTap("key.return", in: app)
        XCTAssertTrue(waitForDisappearance(of: key("q", in: app)), "Return should close the keyboard")
        settle()
        capture("41-tour-keyboard-closed")
    }

    /// Types with a short hold on each key so its bubble shows in the video, like a finger would.
    @MainActor
    private func tourType(_ characters: String, in app: XCUIApplication) {
        for character in characters {
            key(String(character).lowercased(), in: app).press(forDuration: Timing.keyHold)
        }
    }

    @MainActor
    private func tourTap(_ id: String, in app: XCUIApplication) {
        keyElement(id, in: app).press(forDuration: Timing.keyHold)
    }

    /// Holds a key while the CI host takes a screenshot, so the key bubble (or accent menu) is captured.
    @MainActor
    private func holdKey(_ character: String, capture name: String, in app: XCUIApplication) {
        let element = key(character, in: app)
        XCTAssertTrue(element.waitForExistence(timeout: Timing.transitionTimeout), "Key \(character) is missing")
        let requested = hostCapture(name, command: "screenshot", waitsForHost: false)
        element.press(forDuration: Timing.popupHold)
        if requested {
            XCTAssertTrue(waitForHost(name), "The host did not capture \(name)")
        }
    }

    /// Asks the CI script (scripts/ci/run_simulator_capture.sh) to screenshot or film the simulator.
    /// Returns false when no host is listening, for example when run from Xcode.
    @MainActor
    @discardableResult
    private func hostCapture(_ name: String, command: String, waitsForHost: Bool = true) -> Bool {
        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty else { return false }
        let requests = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(".requests", isDirectory: true)
        guard FileManager.default.fileExists(atPath: requests.path) else { return false }
        do {
            try Data(command.utf8).write(to: requests.appendingPathComponent(name + ".request"), options: .atomic)
        } catch {
            return false
        }
        return waitsForHost ? waitForHost(name) : true
    }

    @MainActor
    private func waitForHost(_ name: String) -> Bool {
        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"] else { return false }
        let request = URL(fileURLWithPath: directory).appendingPathComponent(".requests/\(name).request").path
        let deadline = Date().addingTimeInterval(Timing.hostTimeout)
        while FileManager.default.fileExists(atPath: request), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        return !FileManager.default.fileExists(atPath: request)
    }

    /// Turns the NeuralKey keyboard on in Settings unless an earlier test already did.
    @MainActor
    private func enableNeuralKeyKeyboard() {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        if settings.state == .notRunning {
            settings.launch()
        } else {
            settings.activate()
        }
        openKeyboardSettings(in: settings)
        let keyboardSwitch = settings.switches["Neural Key"]
        XCTAssertTrue(keyboardSwitch.waitForExistence(timeout: Timing.transitionTimeout), "NeuralKey keyboard switch is missing in Settings")
        turnOn(keyboardSwitch)
        XCTAssertTrue(waitUntilOn(keyboardSwitch), "NeuralKey keyboard did not turn on")
    }

    /// Turns on Allow Full Access for Neural Key (call after enableNeuralKeyKeyboard, which
    /// leaves Settings on the keyboard's page) and confirms the system alert.
    @MainActor
    private func enableFullAccess() {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        openKeyboardSettings(in: settings)
        let fullAccessSwitch = settings.switches["Allow Full Access"]
        XCTAssertTrue(fullAccessSwitch.waitForExistence(timeout: Timing.transitionTimeout), "Allow Full Access switch is missing")
        if switchIsOn(fullAccessSwitch) == false {
            turnOn(fullAccessSwitch)
            let allow = settings.alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: Timing.transitionTimeout) {
                allow.tap()
            }
        }
        XCTAssertTrue(waitUntilOn(fullAccessSwitch), "Full Access did not turn on")
    }

    /// Taps the system globe key until the NeuralKey keyboard is the active one.
    @MainActor
    private func selectNeuralKeyKeyboard(in app: XCUIApplication) -> Bool {
        let nextKeyboard = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ==[c] %@", "Next keyboard"))
            .firstMatch
        if key("q", in: app).waitForExistence(timeout: 2) {
            return true
        }
        // Neural Key keeps the language an earlier test left it in: back to English.
        let ownGlobe = app.descendants(matching: .any)["keyboard.toolbar.language"]
        func isBackInEnglish() -> Bool {
            ownGlobe.exists && showNeuralKeyLanguage("en", in: app)
                && key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout)
        }
        if isBackInEnglish() { return true }
        // The phone has many keyboards (one per language): pick Neural Key from the globe menu.
        dismissKeyboardIntro(in: app)
        if pickFromGlobeMenu(["Neural Key"], exact: true, in: app) {
            dismissKeyboardIntro(in: app)
            dismissSwitchKeyboardsTip(in: app)
            if key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout) || isBackInEnglish() {
                return true
            }
        }
        for _ in 0..<20 {
            if key("q", in: app).waitForExistence(timeout: 2) {
                return true
            }
            dismissKeyboardIntro(in: app)
            guard nextKeyboard.waitForExistence(timeout: Timing.transitionTimeout) else {
                print("Next keyboard key not found:\n\(app.debugDescription)")
                return false
            }
            nextKeyboard.tap()
        }
        let found = key("q", in: app).waitForExistence(timeout: Timing.transitionTimeout)
        if !found {
            print("NeuralKey keyboard keys not found:\n\(app.debugDescription)")
        }
        return found
    }

    /// On a fresh simulator, iOS covers the first system keyboard with a "slide to type" intro
    /// whose Continue button must be tapped before the globe key responds.
    @MainActor
    private func dismissKeyboardIntro(in app: XCUIApplication) {
        let intro = app.descendants(matching: .any)["UIContinuousPathIntroductionView"]
        guard intro.exists else { return }
        let continueButton = intro.buttons["Continue"]
        if continueButton.exists {
            continueButton.tap()
            _ = waitForDisappearance(of: intro)
        }
    }

    @MainActor
    private func openKeyboardSettings(in settings: XCUIApplication) {
        if settings.switches["Neural Key"].waitForExistence(timeout: 3) {
            return
        }
        let keyboards = labelled("Keyboards", in: settings)
        if !keyboards.waitForExistence(timeout: Timing.transitionTimeout) {
            // Settings opened on its root page: go to Apps › NeuralKey instead.
            print("Settings did not open the NeuralKey page:\n\(settings.debugDescription)")
            openAppPage(in: settings)
        }
        guard keyboards.waitForExistence(timeout: Timing.launchTimeout) else {
            print("Keyboards row not found:\n\(settings.debugDescription)")
            XCTFail("Keyboards row is missing in NeuralKey settings")
            return
        }
        keyboards.tap()
    }

    @MainActor
    private func openAppPage(in settings: XCUIApplication) {
        let apps = labelled("Apps", in: settings)
        for _ in 0..<6 where !(apps.exists && apps.isHittable) {
            settings.swipeUp()
        }
        guard apps.exists else { return }
        apps.tap()
        let appRow = labelled("Neural Key", in: settings)
        // iOS 26 floats a search field over the end of the list: a row under it counts as
        // hittable, but the tap lands in the field.
        let bottom = settings.frame.maxY - 140
        for _ in 0..<8 where !(appRow.exists && appRow.isHittable && appRow.frame.maxY < bottom) {
            settings.swipeUp(velocity: .slow)
        }
        if appRow.exists {
            appRow.tap()
        }
    }

    @MainActor
    private func labelled(_ label: String, in settings: XCUIApplication) -> XCUIElement {
        settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND elementType != %@", label, NSNumber(value: XCUIElement.ElementType.switch.rawValue)))
            .firstMatch
    }

    @MainActor
    private func turnOn(_ toggle: XCUIElement) {
        guard switchIsOn(toggle) != true else { return }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    @MainActor
    private func waitUntilOn(_ toggle: XCUIElement) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
        return XCTWaiter.wait(for: [expectation], timeout: Timing.transitionTimeout) == .completed
    }

    @MainActor
    private func switchIsOn(_ element: XCUIElement) -> Bool? {
        guard let value = element.value as? String else { return nil }
        return value == "1"
    }

    @MainActor
    private func key(_ character: String, in app: XCUIApplication) -> XCUIElement {
        keyElement("key." + character, in: app)
    }

    @MainActor
    private func keyElement(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["keyboard." + id]
    }

    @MainActor
    private func type(_ characters: String, in app: XCUIApplication) {
        for character in characters {
            key(String(character).lowercased(), in: app).tap()
        }
    }

    @MainActor
    private func suggestion(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "keyboard.suggestion.", text))
            .firstMatch
    }

    @MainActor
    private func suggestionLabels(in app: XCUIApplication) -> [String] {
        (0..<3).map {
            let button = app.buttons["keyboard.suggestion.\($0)"]
            return button.exists ? button.label : ""
        }
    }

    /// The app with the Home headline frozen on its first phrase, so screenshots are stable.
    @MainActor
    /// Ads are off unless a test is about them: the AdMob test ad's validator popup would sit
    /// over the page and the keyboard.
    /// `liveAds`: the ad units live Remote Config gives (no test override), to see what AdMob answers.
    private func makeApp(showsAds: Bool = false, showsUpdate: Bool = false, liveAds: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-NKFreezeHomeHeadline", "YES"]
        if !showsUpdate {
            app.launchArguments += ["-NKNoUpdatePrompt", "YES"]
        }
        if liveAds {
            // Remote Config's own values.
        } else if showsAds {
            app.launchArguments += ["-NKTestAds", "YES"]
        } else {
            app.launchArguments += ["-NKDisableAds", "YES"]
        }
        return app
    }

    @MainActor
    private func fieldText(_ field: XCUIElement) -> String {
        field.value as? String ?? ""
    }

    @MainActor
    private func assertFieldText(_ field: XCUIElement, equals expected: String, line: UInt = #line) {
        XCTAssertEqual(fieldText(field), expected, "Field text mismatch", line: line)
    }

    @MainActor
    private func selectedCount(prefix: String, in app: XCUIApplication) -> Int {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND selected == true", prefix))
            .count
    }

    @MainActor
    private func assertExclusiveSelection(
        _ selected: String,
        among options: [String],
        prefix: String,
        in app: XCUIApplication
    ) {
        let target = app.buttons[prefix + selected]
        XCTAssertTrue(target.waitForExistence(timeout: Timing.transitionTimeout), "Option '\(selected)' is missing")
        XCTAssertTrue(target.isSelected, "Option '\(selected)' is not selected")

        let optionButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
        XCTAssertEqual(optionButtons.count, options.count, "Expected \(options.count) options with prefix '\(prefix)'")
        let selectedButtons = optionButtons.matching(NSPredicate(format: "selected == true"))
        XCTAssertEqual(selectedButtons.count, 1, "Exactly one option should be selected after selecting '\(selected)'")
    }

    private func assertFrame(_ frame: CGRect, equals expected: CGRect, _ message: String) {
        XCTAssertEqual(frame.minX, expected.minX, accuracy: Self.frameTolerance, message)
        XCTAssertEqual(frame.minY, expected.minY, accuracy: Self.frameTolerance, message)
        XCTAssertEqual(frame.width, expected.width, accuracy: Self.frameTolerance, message)
        XCTAssertEqual(frame.height, expected.height, accuracy: Self.frameTolerance, message)
    }

    @MainActor
    private func element(_ identifier: String, label: String? = nil, in app: XCUIApplication) -> XCUIElement {
        let predicate = label.map { NSPredicate(format: "identifier == %@ AND label == %@", identifier, $0) }
            ?? NSPredicate(format: "identifier == %@", identifier)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = Timing.transitionTimeout) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func settle() {
        Thread.sleep(forTimeInterval: Timing.settle)
    }

    @MainActor
    private func capture(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        guard let directory = ProcessInfo.processInfo.environment["NK_CAPTURE_DIR"], !directory.isEmpty else { return }
        let directoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try screenshot.pngRepresentation.write(to: directoryURL.appendingPathComponent("\(name).png"))
        } catch {
            XCTFail("Could not save screenshot \(name): \(error)")
        }
    }
}
