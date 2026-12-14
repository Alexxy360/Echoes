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


    private func readyForWarmReturn(_ app: XCUIApplication) {
        releaseThroughProfile(app)
        advance(app)
        assertLoadingFillsWindowWithoutChrome(app, stage: "connection")
        advance(app)
        assertMapReady(app)
    }
    private func diagnosticAction(_ app: XCUIApplication, _ id: String) {
        app.buttons["startup.preview.resume.actions"].tap()
        let action = app.buttons[id]
        XCTAssertTrue(action.waitForExistence(timeout: 5))
        action.tap()
    }
    private func waitForLabel(_ app: XCUIApplication, _ id: String, _ value: String) {
        let item = element(app, id)
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        let expected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", value), object: item)
        XCTAssertEqual(
            XCTWaiter.wait(for: [expected], timeout: 10), .completed,
            "Expected \(id)=\(value), actual \(item.label)")
    }
    private func writeWarmDraft(_ app: XCUIApplication, close: Bool) -> String {
        app.buttons["Czat w okolicy"].tap()
        let draft = element(app, "chat.draft")
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.tap()
        draft.typeText("Szkic po powrocie")
        let text = draft.value as? String ?? ""
        XCTAssertTrue(text.contains("Szkic po powrocie"))
        let hide = app.buttons["chat.keyboard.hide"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        if close { app.buttons["Zamknij"].tap() }
        return text
    }
    private func assertRetainedPausedMap(
        _ app: XCUIApplication, presentation: String, coldCalls: String, camera: String, draft: String
    ) {
        waitForLabel(app, "startup.preview.paused", "paused")
        XCTAssertFalse(element(app, "gateway.entry.loading").exists)
        XCTAssertTrue(element(app, "map.controls").exists)
        XCTAssertFalse(app.buttons["Czat w okolicy"].isEnabled)
        XCTAssertFalse(app.switches["Widoczność na mapie"].isEnabled)
        XCTAssertEqual(app.switches["Widoczność na mapie"].value as? String, "0")
        // A real background dismisses the sheet while its session-owned draft remains.
        XCTAssertTrue(element(app, "chat.draft").waitForNonExistence(timeout: 5))
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
        XCTAssertEqual(element(app, "startup.preview.coldCalls").label, coldCalls)
        XCTAssertEqual(element(app, "startup.preview.camera").label, camera)
        XCTAssertEqual(element(app, "startup.preview.draft").label, draft)
    }

    func testWarmReturnRetainsMapCameraAndDraftWhileValidationIsHeldAndOldCallbacksDrain() {
        let app = application()
        readyForWarmReturn(app)
        let camera = element(app, "startup.preview.camera")
        let observed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", "unavailable"), object: camera)
        XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 10), .completed)
        let initialCamera = camera.label
        let map = app.maps.firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        map.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.65))
            .press(forDuration: 0.1, thenDragTo: map.coordinate(withNormalizedOffset: .init(dx: 0.65, dy: 0.65)))
        let moved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", initialCamera), object: camera)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed)
        let pannedCamera = camera.label // Actual MapKit onMapCameraChange region, not session location.
        let presentation = element(app, "startup.preview.presentation").label
        XCTAssertNotEqual(presentation, "none")
        let coldCalls = element(app, "startup.preview.coldCalls").label
        diagnosticAction(app, "startup.preview.resume.arm")
        let draft = writeWarmDraft(app, close: false)
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=1;pending=1;released=0")
        assertRetainedPausedMap(app, presentation: presentation, coldCalls: coldCalls, camera: pannedCamera, draft: draft)
        let pausedRequests = element(app, "startup.preview.communityCalls").label
        attach(app, "warm-return-paused-with-retained-map-camera")
        XCTAssertEqual(element(app, "startup.preview.communityCalls").label, pausedRequests)
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.paused", "active")
        assertMapReady(app)
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
        XCTAssertEqual(element(app, "startup.preview.coldCalls").label, coldCalls)
        XCTAssertEqual(element(app, "startup.preview.camera").label, pannedCamera)
        app.buttons["Czat w okolicy"].tap()
        let restored = element(app, "chat.draft")
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertEqual(restored.value as? String, draft)
        app.buttons["Zamknij"].tap()

        // The next two callbacks are independently held. A late first return cannot reopen access.
        diagnosticAction(app, "startup.preview.resume.arm")
        diagnosticAction(app, "startup.preview.resume.arm")
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.resume.state", "armed=1;entered=2;pending=2;released=1")
        assertRetainedPausedMap(app, presentation: presentation, coldCalls: coldCalls, camera: pannedCamera, draft: draft)
        let secondPausedRequests = element(app, "startup.preview.communityCalls").label
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.paused", "paused")
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=3;pending=3;released=2")
        assertRetainedPausedMap(app, presentation: presentation, coldCalls: coldCalls, camera: pannedCamera, draft: draft)
        XCTAssertEqual(element(app, "startup.preview.communityCalls").label, secondPausedRequests)
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.paused", "active")
        assertMapReady(app)
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
        XCTAssertEqual(element(app, "startup.preview.coldCalls").label, coldCalls)
        XCTAssertEqual(element(app, "startup.preview.camera").label, pannedCamera)
        XCTAssertEqual(element(app, "startup.preview.draft").label, draft)
    }

    func testRevocationDuringHeldWarmValidationClearsDraftAndLateResponseCannotRestoreMap() {
        let app = application()
        readyForWarmReturn(app)
        let draft = writeWarmDraft(app, close: true)
        XCTAssertEqual(element(app, "startup.preview.draft").label, draft)
        diagnosticAction(app, "startup.preview.resume.arm")
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=1;pending=1;released=0")
        waitForLabel(app, "startup.preview.paused", "paused")
        diagnosticAction(app, "startup.preview.identity.revoke")
        waitForLabel(app, "startup.preview.presentation", "none")
        waitForLabel(app, "startup.preview.draft", "<empty>")
        XCTAssertTrue(element(app, "gateway.auth.signIn").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "map.controls").exists)
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=1;pending=;released=1")
        XCTAssertEqual(element(app, "startup.preview.presentation").label, "none")
        XCTAssertEqual(element(app, "startup.preview.draft").label, "<empty>")
        XCTAssertTrue(element(app, "gateway.auth.signIn").exists)
        XCTAssertFalse(element(app, "map.controls").exists)
        attach(app, "warm-revocation-rejects-late-validation")
    }

}
