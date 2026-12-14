import XCTest

@MainActor final class GatewaySettingsUITests: XCTestCase {
    func testAccountCategoriesKeepFormsInsideThemedScreens() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = "happy"
        app.launch()
        selectCommunityTab(app, "Konto")
        XCTAssertTrue(app.buttons["account.category.profile"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["settings.name"].exists)
        XCTAssertFalse(app.switches["account.ghost"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "echoes-account-categories"; shot.lifetime = .keepAlways; add(shot)
        for (category, title) in [("profile", "Twój profil"), ("visibility", "Widoczność"), ("music", "Muzyka"), ("privacy", "Prywatność i dane"), ("blocked", "Zablokowani użytkownicy"), ("help", "Pomoc i zasady")] {
            openAccountCategory(app, category)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            if category == "profile" { XCTAssertTrue(app.textFields["settings.name"].exists); XCTAssertFalse(app.switches["account.ghost"].exists) }
            if category == "visibility" { XCTAssertTrue(app.switches["account.ghost"].exists); XCTAssertFalse(app.textFields["settings.name"].exists) }
            if category == "privacy" { XCTAssertTrue(app.buttons["settings.native.account"].exists) }
            app.buttons["account.category.close"].tap()
        }
        selectCommunityTab(app, "Mapa")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "community.map").firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.activityIndicators.count, 0)
        let mapShot = XCTAttachment(screenshot: app.screenshot()); mapShot.name = "echoes-original-map-style"; mapShot.lifetime = .keepAlways; add(mapShot)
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
