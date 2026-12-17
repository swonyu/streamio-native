import XCTest
final class StreamioUITests: XCTestCase {
    private func useDeviceLanguage(_ app: XCUIApplication, expectedTab: String = "My Library") {
        let system = app.buttons["language-system"]
        if system.waitForExistence(timeout: 2) {
            system.tap()
        } else if !app.tabBars.buttons[expectedTab].exists {
            openLanguageChoices(app)
            system.tap()
        }
    }

    private func openLanguageChoices(_ app: XCUIApplication) {
        let about = app.tabBars.buttons.matching(NSPredicate(format: "label IN %@", ["About", "حول التطبيق"])).firstMatch
        if !about.isSelected { about.tap() }
        let row = app.descendants(matching: .any).matching(identifier: "app-language-settings").firstMatch
        guard row.waitForExistence(timeout: 6) else {
            let bars = app.navigationBars.allElementsBoundByIndex.map(\.identifier)
            XCTFail("Language settings should be available in About. Visible navigation bars: \(bars)")
            return
        }
        row.tap()
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testAppLanguagePersistsAndFollowsDevice() throws {
        let app = XCUIApplication()
        let englishDevice = ["-AppleLanguages", "(en)", "-AppleLocale", "en_SA"]
        let arabicDevice = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launchArguments = englishDevice
        app.launch()

        let system = app.buttons["language-system"]
        if system.waitForExistence(timeout: 3) {
            XCTAssertTrue(app.navigationBars["App language"].exists)
            XCTAssertEqual(system.label, "Use device language")
            XCTAssertEqual(app.buttons["language-en"].label, "English")
            XCTAssertEqual(app.buttons["language-ar"].label, "العربية")
            for id in ["system", "en", "ar"] { XCTAssertTrue(app.buttons["language-" + id].isHittable) }
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .textClipped])
            capture("Fresh install language choices", in: app)
        } else {
            openLanguageChoices(app)
        }
        app.buttons["language-ar"].tap()
        let arabicAbout = app.tabBars.buttons["حول التطبيق"]
        let arabicDiscover = app.tabBars.buttons["اكتشف"]
        XCTAssertTrue(arabicAbout.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(arabicDiscover.frame.midX, arabicAbout.frame.midX)
        capture("Arabic interface on an English device", in: app)

        app.terminate()
        app.launch()
        XCTAssertTrue(arabicAbout.waitForExistence(timeout: 8))
        XCTAssertFalse(system.exists)
        app.tabBars.buttons["الكتالوج"].tap()
        let address = app.textFields["https://example.com/manifest.json"]
        address.tap()
        address.typeText("invalid")
        app.buttons["اتصال"].tap()
        XCTAssertTrue(app.staticTexts["استخدم مصدر HTTPS عاماً دون بيانات تسجيل دخول."].waitForExistence(timeout: 5))
        openLanguageChoices(app)
        XCTAssertTrue(app.buttons["language-ar"].isSelected)
        app.buttons["language-en"].tap()
        XCTAssertTrue(app.tabBars.buttons["About"].waitForExistence(timeout: 8))
        app.tabBars.buttons["Catalogue"].tap()
        XCTAssertTrue(app.staticTexts["Use a public HTTPS source without credentials."].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = arabicDevice
        app.launch()
        let englishAbout = app.tabBars.buttons["About"]
        XCTAssertTrue(englishAbout.waitForExistence(timeout: 8))
        XCTAssertLessThan(app.tabBars.buttons["Discover"].frame.midX, englishAbout.frame.midX)
        openLanguageChoices(app)
        XCTAssertTrue(app.buttons["language-en"].isSelected)
        system.tap()
        XCTAssertTrue(arabicAbout.waitForExistence(timeout: 8))
        openLanguageChoices(app)
        XCTAssertTrue(system.isSelected)
        XCTAssertEqual(system.label, "استخدام لغة الجهاز")
        capture("Device language selected in Arabic", in: app)

        app.terminate()
        app.launchArguments = englishDevice
        app.launch()
        XCTAssertTrue(englishAbout.waitForExistence(timeout: 8))
        XCTAssertFalse(system.exists)
    }

    private func saveSampleBookmark(in app: XCUIApplication) {
        app.buttons["Save title"].tap()
        let site = app.textFields["website-address"]
        if site.waitForExistence(timeout: 1) {
            site.tap()
            site.typeText("https://example.org")
            app.buttons["website-save"].tap()
        }
        let title = app.textFields["Title"]
        let link = app.textFields["https://example.org/…"]
        title.tap()
        title.typeText("UI Acceptance Title")
        link.tap()
        link.typeText("https://example.org/#/detail/movie/ui-test")
        app.buttons["Save"].tap()
    }

    func testSaveSearchAndCancel() {
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]; app.launch()
        useDeviceLanguage(app)
        app.tabBars.buttons["My Library"].tap()
        saveSampleBookmark(in: app)
        XCTAssertTrue(app.staticTexts["UI Acceptance Title"].waitForExistence(timeout: 3))
        app.buttons["Save title"].tap(); app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["UI Acceptance Title"].exists)
        app.tabBars.buttons["Catalogue"].tap()
        XCTAssertTrue(app.buttons["Connect"].exists)
        XCTAssertFalse(app.buttons["Connect"].isEnabled)

        app.tabBars.buttons["Discover"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("ui acceptance")
        let match = app.buttons.containing(.staticText, identifier: "UI Acceptance Title").firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        search.typeText(" missing")
        XCTAssertTrue(app.staticTexts["No matching titles"].waitForExistence(timeout: 5))
        XCTAssertFalse(match.exists)

        app.terminate()
        app.launch()
        app.tabBars.buttons["My Library"].tap()
        XCTAssertTrue(app.staticTexts["UI Acceptance Title"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSystemShortcutsOpenLibraryAndSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        useDeviceLanguage(app)
        app.tabBars.buttons["My Library"].tap()
        saveSampleBookmark(in: app)
        openLanguageChoices(app)
        app.buttons["language-ar"].tap()
        app.buttons["streamio-shortcuts"].tap()

        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 10))
        let welcome = shortcuts.buttons["Continue"]
        if welcome.waitForExistence(timeout: 10), welcome.isHittable {
            welcome.tap()
            app.activate()
            app.buttons["streamio-shortcuts"].tap()
        }
        let library = shortcuts.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Open My Library")).firstMatch
        let search = shortcuts.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Search Titles")).firstMatch
        let visible = NSPredicate(format: "exists == true AND hittable == true")
        let tiles = [library, search].map { XCTNSPredicateExpectation(predicate: visible, object: $0) }
        guard XCTWaiter.wait(for: tiles, timeout: 15) == .completed else {
            XCTFail("Both Streamio actions should be tappable in Apple Shortcuts.")
            return
        }

        let actions = XCTAttachment(screenshot: shortcuts.screenshot())
        actions.name = "Streamio actions in Apple Shortcuts"
        actions.lifetime = .keepAlways
        add(actions)

        app.terminate()
        library.tap()
        guard app.wait(for: .runningForeground, timeout: 40),
              app.navigationBars["مكتبتي"].waitForExistence(timeout: 12) else {
            XCTFail("Open My Library should launch Streamio in its library.")
            return
        }
        shortcuts.activate()
        search.tap()
        let prompt = XCUIApplication(bundleIdentifier: "com.apple.ShortcutsUI")
        let input = prompt.textFields.firstMatch
        guard input.waitForExistence(timeout: 15) else {
            XCTFail("Shortcuts should ask which title to find.")
            return
        }
        XCTAssertEqual(input.placeholderValue, "Title")
        let keyboardWelcome = prompt.buttons["Continue"]
        if keyboardWelcome.exists { keyboardWelcome.tap() }
        let query = "UI Acceptance"
        input.tap()
        input.typeText(query)
        prompt.scrollViews.buttons.matching(NSPredicate(format: "label IN %@", ["Done", "تم"])).firstMatch.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 40))
        let match = app.buttons.containing(.staticText, identifier: "UI Acceptance Title").firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 10))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, query)
        let results = XCTAttachment(screenshot: app.screenshot())
        results.name = "English Shortcuts search in the Arabic app"
        results.lifetime = .keepAlways
        add(results)
        XCTAssertTrue(app.tabBars.buttons["اكتشف"].isSelected)
        openLanguageChoices(app)
        app.buttons["language-system"].tap()
    }

    func testArabicNavigationAndScreenshot() {
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]; app.launch()
        useDeviceLanguage(app, expectedTab: "مكتبتي")
        XCTAssertTrue(app.tabBars.buttons["مكتبتي"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.searchFields["ابحث عن عنوان"].exists)
        let home = XCTAttachment(screenshot: app.screenshot()); home.name = "Arabic Discover"; home.lifetime = .keepAlways; add(home)
        app.tabBars.buttons["الكتالوج"].tap()
        XCTAssertTrue(app.buttons["اتصال"].exists)
        let catalog = XCTAttachment(screenshot: app.screenshot()); catalog.name = "Arabic Catalogue"; catalog.lifetime = .keepAlways; add(catalog)
    }
    @MainActor
    func testDiscoverAtAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        useDeviceLanguage(app)
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.name = "Discover accessibility text"; screenshot.lifetime = .keepAlways; add(screenshot)
        XCTAssertTrue(app.buttons["Browse catalogue"].isHittable)
        let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open website", "Set up website"])).firstMatch
        for _ in 0..<5 { if open.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(open.isHittable)
        openLanguageChoices(app)
        for id in ["system", "en", "ar"] {
            let choice = app.buttons["language-" + id]
            if !choice.isHittable { app.swipeUp() }
            XCTAssertTrue(choice.isHittable, id)
        }
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
        capture("Language choices at Accessibility XXXL", in: app)
    }
}
