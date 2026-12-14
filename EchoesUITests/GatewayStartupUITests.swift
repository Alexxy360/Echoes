import XCTest

/// The ordinary account root, runtime, authentication host, bootstrap, profile store and session
/// all execute together. Only their identity/network/storage providers are synthetic.
@MainActor final class GatewayStartupUITests: XCTestCase {
    private func application(_ mode: String = "held", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_STARTUP_UI_PREVIEW"] = mode
        // Deliberate legacy state must not enter this account's private profile or accepted rules.
        app.launchArguments += ["-userName", "LegacyAnonymous", "-privacyAcceptedV2", "YES"]
        if large {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        app.launch()
        return app
    }
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func stage(_ app: XCUIApplication, _ value: String) {
        let item = element(app, "startup.preview.stage")
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", value), object: item)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expected], timeout: 10), .completed,
            "Expected stage \(value), actual \(item.label); lifecycle: \(element(app, "startup.preview.lifecycle").label)")
    }
    private func advance(_ app: XCUIApplication) {
        let button = app.buttons["startup.preview.advance"]
        XCTAssertTrue(button.isHittable)
        button.tap()
    }
    private func assertLoadingFillsWindowWithoutChrome(_ app: XCUIApplication, stage value: String) {
        stage(app, value)
        let loading = element(app, "gateway.entry.loading")
        XCTAssertTrue(loading.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(loading.frame.minX, window.minX, accuracy: 1)
        XCTAssertEqual(loading.frame.minY, window.minY, accuracy: 1)
        XCTAssertEqual(loading.frame.width, window.width, accuracy: 1)
        XCTAssertEqual(loading.frame.height, window.height, accuracy: 1)
        XCTAssertTrue(element(app, "gateway.entry.progress").exists)
        XCTAssertEqual(app.navigationBars.count, 0)
        XCTAssertFalse(app.buttons["Ustawienia"].exists)
        XCTAssertFalse(app.buttons["Czat w okolicy"].exists)
        XCTAssertFalse(element(app, "map.controls").exists)
        XCTAssertFalse(element(app, "gateway.auth.signIn").exists)
        XCTAssertFalse(element(app, "onboarding.enter").exists)
        XCTAssertFalse(app.staticTexts["Logowanie Apple"].exists)
        XCTAssertFalse(app.staticTexts["Okolica"].exists)
    }
    private func releaseThroughProfile(_ app: XCUIApplication) {
        for value in ["authentication", "bootstrapUpload", "bootstrapPhoto"] {
            assertLoadingFillsWindowWithoutChrome(app, stage: value)
            advance(app)
        }
        assertLoadingFillsWindowWithoutChrome(app, stage: "profile")
    }
    private func assertMapReady(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Twój profil jest ukryty."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Ustawienia"].isEnabled)
        XCTAssertTrue(app.buttons["Czat w okolicy"].isEnabled)
        XCTAssertTrue(element(app, "map.controls").exists)
        XCTAssertFalse(element(app, "gateway.entry.loading").exists)
        XCTAssertFalse(element(app, "onboarding.enter").exists)
        XCTAssertFalse(element(app, "gateway.auth.signIn").exists)
        XCTAssertFalse(app.navigationBars.buttons["Back"].exists)
        XCTAssertFalse(app.navigationBars.buttons["Echoes"].exists)
    }
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
    private func reveal(_ app: XCUIApplication, _ item: XCUIElement) {
        for _ in 0..<8 where !item.isHittable { app.swipeUp() }
        XCTAssertTrue(item.isHittable)
    }

    func testRestoredAccountUsesOneFullWindowStartupUntilRealConnectionIsReady() {
        let app = application()
        releaseThroughProfile(app)
        attach(app, "whole-root-profile-held")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        attach(app, "whole-root-stop-held")
        advance(app)
        assertMapReady(app)
        XCTAssertEqual(
            element(app, "startup.preview.events").label,
            "authentication,bootstrapUpload,bootstrapPhoto,profile,connection")
        XCTAssertEqual(element(app, "startup.preview.stopCount").label, "Próby ukrycia: 1")
        app.buttons["Ustawienia"].tap()
        let name = element(app, "settings.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Zapisany profil")
        attach(app, "whole-root-restored-map-settings")
    }

    func testFreshPrivateProfileFirstShowsConsentAfterProfileReadAndConnectsOnlyAfterAcceptance() {
        let app = application("fresh")
        releaseThroughProfile(app)
        advance(app)
        let name = element(app, "onboarding.name")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertNotEqual(name.value as? String, "LegacyAnonymous")
        XCTAssertEqual(element(app, "startup.preview.stopCount").label, "Próby ukrycia: 0")
        XCTAssertFalse(app.buttons["Ustawienia"].exists)
        XCTAssertFalse(app.buttons["Czat w okolicy"].exists)
        name.tap()
        name.typeText("NowyProfil")
        let hide = app.buttons["onboarding.keyboard.hide"]
        if hide.waitForExistence(timeout: 5) { hide.tap() }
        let enter = app.buttons["onboarding.enter"]
        reveal(app, enter)
        XCTAssertTrue(enter.isEnabled)
        attach(app, "whole-root-first-consent")
        enter.tap()
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        assertMapReady(app)
    }

    func testStaleInitialStopRequiresExplicitRecoveryWithFreshGenerationAndRequest() {
        let app = application("stale-stop")
        releaseThroughProfile(app)
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        let retry = app.buttons["gateway.entry.retryConnection"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "onboarding.enter").exists)
        XCTAssertFalse(element(app, "gateway.auth.signIn").exists)
        XCTAssertFalse(element(app, "map.controls").exists)
        XCTAssertEqual(element(app, "startup.preview.stopCount").label, "Próby ukrycia: 1")
        attach(app, "whole-root-stale-stop-recovery")
        retry.tap()
        assertMapReady(app)
        XCTAssertEqual(element(app, "startup.preview.visibilityReads").label, "Odczyty widoczności: 2")
        XCTAssertEqual(element(app, "startup.preview.stopCount").label, "Próby ukrycia: 2")
        XCTAssertEqual(element(app, "startup.preview.stopIdentity").label, "Nowa próba ukrycia")
    }

    func testProfileReadFailureKeepsConsentAndMapClosedUntilExplicitRetry() {
        let app = application("profile-failure")
        releaseThroughProfile(app)
        advance(app)
        XCTAssertTrue(element(app, "profile.error").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "onboarding.enter").exists)
        XCTAssertFalse(element(app, "map.controls").exists)
        let retry = app.buttons["profile.refresh"]
        XCTAssertTrue(retry.isHittable)
        retry.tap()
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        assertMapReady(app)
    }

    func testBootstrapFailureDoesNotSkipProfileAndConnectionOnExplicitRetry() {
        let app = application("bootstrap-failure")
        for value in ["authentication", "bootstrapUpload", "bootstrapPhoto"] {
            assertLoadingFillsWindowWithoutChrome(app, stage: value)
            advance(app)
        }
        let retry = app.buttons["gateway.auth.community"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "onboarding.enter").exists)
        XCTAssertFalse(element(app, "map.controls").exists)
        retry.tap()
        assertLoadingFillsWindowWithoutChrome(app, stage: "profile")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        assertMapReady(app)
    }

    func testBackgroundDuringHeldBootstrapDrainsOldOpeningBeforeFreshStartup() {
        let app = application()
        assertLoadingFillsWindowWithoutChrome(app, stage: "authentication")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "bootstrapUpload")
        XCUIDevice.shared.press(.home)
        app.activate()
        assertLoadingFillsWindowWithoutChrome(app, stage: "bootstrapUpload")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "bootstrapPhoto")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "profile")
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        assertMapReady(app)
        XCTAssertEqual(element(app, "startup.preview.stopCount").label, "Próby ukrycia: 1")
    }

}
