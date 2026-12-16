import XCTest

@MainActor final class GatewaySettingsUITests: XCTestCase {
    func testMapTestProfilesCanBeOpenedAndRemovedFromTheMap() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "happy"
        app.launch()
        let menu = app.buttons["app.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        let testMarker = app.buttons["map.profile.local-test-maja"]
        XCTAssertFalse(testMarker.exists)
        menu.tap()
        let toggle = app.switches["app.menu.testProfiles"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(testMarker.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["map.profile.local-test-iga"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "echoes-local-test-profiles"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        testMarker.tap()
        XCTAssertTrue(app.navigationBars["Profil testowy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Echoes — Pink Floyd"].exists)
        XCTAssertFalse(app.buttons["Zablokuj użytkownika"].exists)
        app.buttons["map.testProfile.close"].tap()
        menu.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        XCTAssertTrue(testMarker.waitForNonExistence(timeout: 5))
    }

    func testAccountCategoriesKeepFormsInsideThemedScreens() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "happy"
        app.launch()
        selectCommunityTab(app, "Konto")
        XCTAssertTrue(app.buttons["account.category.profile"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["settings.name"].exists)
        XCTAssertTrue(app.switches["account.ghost"].isHittable)
        XCTAssertFalse(app.buttons["account.category.visibility"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "echoes-account-categories"
        shot.lifetime = .keepAlways
        add(shot)
        for (category, title) in [
            ("profile", "Twój profil"), ("music", "Muzyka"),
            ("privacy", "Dane i konto"), ("blocked", "Zablokowani użytkownicy"),
        ] {
            openAccountCategory(app, category)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            if category == "profile" {
                XCTAssertTrue(app.textFields["settings.name"].exists)
                XCTAssertFalse(app.switches["account.ghost"].isHittable)
            }
            if category == "privacy" { XCTAssertTrue(app.buttons["settings.native.account"].exists) }
            app.buttons["account.category.close"].tap()
        }
        selectCommunityTab(app, "Mapa")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "community.map").firstMatch.waitForExistence(
                timeout: 5))
        XCTAssertEqual(app.activityIndicators.count, 0)
        let mapShot = XCTAttachment(screenshot: app.screenshot())
        mapShot.name = "echoes-original-map-style"
        mapShot.lifetime = .keepAlways
        add(mapShot)
    }

    func testSidePanelSeparatesInformationFromAccount() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "happy"
        app.launch()
        let menu = app.buttons["app.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["map.attribution"].waitForNonExistence(timeout: 8))
        for (page, title) in [
            ("privacy", "Prywatność"), ("rules", "Zasady społeczności"), ("support", "Pomoc i kontakt"),
            ("mapSources", "Źródła i licencje mapy"), ("about", "O aplikacji"),
        ] {
            menu.tap()
            let item = app.buttons["app.menu." + page]
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            if page == "privacy" {
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "echoes-side-panel"
                screenshot.lifetime = .keepAlways
                add(screenshot)
            }
            item.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            if page == "support" {
                XCTAssertTrue(
                    app.staticTexts["app.support.pending"].exists
                        || app.descendants(matching: .any).matching(identifier: "app.support.link").firstMatch
                            .exists
                )
            }
            if page == "mapSources" {
                XCTAssertTrue(
                    app.descendants(matching: .any).matching(
                        NSPredicate(format: "label == %@", "© OpenStreetMap contributors")
                    ).firstMatch.exists)
                XCTAssertTrue(
                    app.descendants(matching: .any).matching(
                        NSPredicate(format: "label == %@", "© OpenMapTiles")
                    ).firstMatch.exists)
            }
            app.buttons["app.information.close"].tap()
            XCTAssertTrue(app.buttons["app.information.close"].waitForNonExistence(timeout: 5))
        }
        selectCommunityTab(app, "Konto")
        XCTAssertFalse(app.buttons["account.category.help"].exists)
        XCTAssertFalse(app.buttons["app.menu.privacy"].exists)
        openAccountCategory(app, "privacy")
        XCTAssertTrue(app.buttons["settings.native.account"].waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label == %@",
                    "Dokładna pozycja trafia do pośrednika przy wyszukiwaniu okolicy, także gdy profil jest ukryty. Do CloudKit trafia przybliżona pozycja. Wiadomości znikają z kanału po 2 godzinach."
                )
            ).firstMatch.exists)
        selectCommunityTab(app, "Mapa")
        assertCommunityMapReady(app)
        XCTAssertEqual(app.activityIndicators.count, 0)
        XCTAssertEqual(app.buttons["app.menu"].value as? String, "Zamknięte")
        app.buttons["app.menu"].tap()
        if !app.buttons["app.menu.close"].waitForExistence(timeout: 5) { print(app.debugDescription) }
        XCTAssertEqual(app.buttons["app.menu"].value as? String, "Otwarte")
        XCTAssertTrue(app.buttons["app.menu.close"].exists)
        app.buttons["app.menu.close"].tap()
        XCTAssertTrue(app.buttons["app.menu.close"].waitForNonExistence(timeout: 5))
    }

    func testPhotoSettingsRemainReachableWithLargestAccessibilityText() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "avatar-owner-existing-approved"
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        openAccountCategory(app, "profile")
        let avatar = app.buttons["settings.avatar"]
        for _ in 0..<9 where !avatar.exists || !avatar.isHittable { app.swipeUp() }
        XCTAssertTrue(avatar.isHittable)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "settings-photo-largest-accessibility-text"
        attachment.lifetime = .keepAlways
        add(attachment)
        avatar.tap()
        XCTAssertTrue(app.navigationBars["Twoje zdjęcie"].waitForExistence(timeout: 10))
    }

    func testNicknameKeyboardCanBeDismissedWithLargestAccessibilityText() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "avatar-owner-existing-approved"
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        openAccountCategory(app, "profile")
        let name = app.textFields["settings.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let original = name.value as? String
        name.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        let hide = app.buttons["settings.keyboard.hide"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5) && hide.isHittable)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "settings-nickname-keyboard-largest-accessibility-text"
        attachment.lifetime = .keepAlways
        add(attachment)
        hide.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, original)
        XCTAssertTrue(app.buttons["Zapisz pseudonim"].exists)
    }
}
