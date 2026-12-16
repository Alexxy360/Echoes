import XCTest

@MainActor extension XCTestCase {
    func communityTab(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.tabBars.buttons[label].firstMatch
    }
    func selectCommunityTab(_ app: XCUIApplication, _ label: String) {
        let close = app.buttons["account.category.close"]
        if close.exists { close.tap(); XCTAssertTrue(close.waitForNonExistence(timeout: 5)) }
        let tab = communityTab(app, label)
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "Missing tab: " + label)
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true AND isHittable == true"), object: tab)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, "Unavailable tab: " + label)
        tab.tap()
    }
    func openAccountCategory(_ app: XCUIApplication, _ category: String) {
        selectCommunityTab(app, "Konto")
        let item = app.buttons["account.category." + category]
        for _ in 0..<6 where !item.isHittable { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 5) && item.isHittable)
        item.tap()
        XCTAssertTrue(app.buttons["account.category.close"].waitForExistence(timeout: 5))
    }
    func communityChatButton(_ app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons["map.chat"].firstMatch
        return identified.exists ? identified : app.buttons["Czat w okolicy"].firstMatch
    }
    func openCommunityChat(_ app: XCUIApplication) {
        selectCommunityTab(app, "Mapa")
        let button = communityChatButton(app)
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true AND isHittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        button.tap()
    }
    func closeCommunityChat(_ app: XCUIApplication) {
        let close = app.buttons["Zamknij"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "chat.draft").firstMatch
            .waitForNonExistence(timeout: 5))
    }
    func assertCommunityMapReady(_ app: XCUIApplication) {
        let tab = communityTab(app, "Mapa")
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isEnabled == true AND isSelected == true"), object: tab)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "community.map").firstMatch
            .waitForExistence(timeout: 10))
    }
}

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
        XCTAssertFalse(communityTab(app, "Dom").exists)
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(communityTab(app, "Konto").exists)
        XCTAssertFalse(element(app, "account.ghost").exists)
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
        assertCommunityMapReady(app)
        XCTAssertTrue(communityTab(app, "Dom").isEnabled)
        XCTAssertTrue(communityTab(app, "Konto").isEnabled)
        XCTAssertFalse(element(app, "account.ghost").exists)
        XCTAssertFalse(app.buttons["Ustawienia"].exists)
        XCTAssertTrue(communityChatButton(app).isEnabled)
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
        openAccountCategory(app, "profile")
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
        XCTAssertFalse(communityTab(app, "Konto").exists)
        XCTAssertFalse(communityTab(app, "Dom").exists)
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
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(element(app, "community.map").exists)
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
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(element(app, "community.map").exists)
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
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(element(app, "community.map").exists)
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
    private func writeWarmDraft(_ app: XCUIApplication) -> String {
        openCommunityChat(app)
        let draft = element(app, "chat.draft")
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.tap()
        draft.typeText("Szkic po powrocie")
        let text = draft.value as? String ?? ""
        XCTAssertTrue(text.contains("Szkic po powrocie"))
        let hide = app.buttons["chat.keyboard.hide"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.tap()
        closeCommunityChat(app)
        return text
    }
    private func assertRetainedPausedMap(
        _ app: XCUIApplication, presentation: String, coldCalls: String, camera: String, draft: String
    ) {
        waitForLabel(app, "startup.preview.paused", "paused")
        XCTAssertFalse(element(app, "gateway.entry.loading").exists)
        XCTAssertTrue(communityTab(app, "Mapa").isSelected)
        XCTAssertTrue(element(app, "community.map").exists)
        XCTAssertFalse(element(app, "account.ghost").exists)
        XCTAssertFalse(element(app, "chat.draft").exists)
        XCTAssertFalse(communityChatButton(app).isEnabled)
        XCTAssertEqual(app.activityIndicators.count, 0)
        XCTAssertFalse(element(app, "community.resume.refreshing").exists)
        for text in ["Odświeżanie…", "Szukamy osób w okolicy…", "Wczytywanie profilu…", "Łączenie…"] {
            XCTAssertFalse(app.staticTexts[text].exists)
        }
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
        let map = element(app, "community.map")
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
        let draft = writeWarmDraft(app)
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
        openCommunityChat(app)
        let restored = element(app, "chat.draft")
        XCTAssertTrue(restored.waitForExistence(timeout: 5))
        XCTAssertEqual(restored.value as? String, draft)
        closeCommunityChat(app)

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

    func testSidePanelClosesOnWarmReturnWithoutReplacingTheMap() {
        let app = application()
        readyForWarmReturn(app)
        let presentation = element(app, "startup.preview.presentation").label
        let coldCalls = element(app, "startup.preview.coldCalls").label
        app.buttons["app.menu"].tap()
        XCTAssertTrue(app.buttons["app.menu.close"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.paused", "active")
        XCTAssertTrue(app.buttons["app.menu.close"].waitForNonExistence(timeout: 5))
        assertMapReady(app)
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
        XCTAssertEqual(element(app, "startup.preview.coldCalls").label, coldCalls)
        XCTAssertEqual(app.buttons["app.menu"].value as? String, "Zamknięte")
        XCTAssertEqual(app.activityIndicators.count, 0)
    }

    func testRevocationDuringHeldWarmValidationClearsDraftAndLateResponseCannotRestoreMap() {
        let app = application()
        readyForWarmReturn(app)
        let draft = writeWarmDraft(app)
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
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(element(app, "community.map").exists)
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=1;pending=;released=1")
        XCTAssertEqual(element(app, "startup.preview.presentation").label, "none")
        XCTAssertEqual(element(app, "startup.preview.draft").label, "<empty>")
        XCTAssertTrue(element(app, "gateway.auth.signIn").exists)
        XCTAssertFalse(communityTab(app, "Mapa").exists)
        XCTAssertFalse(element(app, "community.map").exists)
        attach(app, "warm-revocation-rejects-late-validation")
    }


    func testAccountShowsPresenceSettingsWithoutOpeningACategory() {
        let app = application()
        readyForWarmReturn(app)
        selectCommunityTab(app, "Konto")

        let ghost = app.switches["account.ghost"]
        let interval = app.segmentedControls["account.presence.interval"]
        let precision = app.segmentedControls["account.presence.precision"]
        XCTAssertTrue(interval.waitForExistence(timeout: 5))
        XCTAssertTrue(precision.waitForExistence(timeout: 5))
        XCTAssertTrue(ghost.isHittable)
        XCTAssertLessThan(ghost.frame.maxY, interval.frame.minY)
        XCTAssertEqual(interval.buttons.allElementsBoundByIndex.map(\.label), ["1 min", "2 min", "5 min"])
        XCTAssertEqual(precision.buttons.allElementsBoundByIndex.map(\.label), ["1 km", "2 km", "5 km", "10 km"])
        XCTAssertTrue(interval.buttons["1 min"].isSelected)
        XCTAssertTrue(precision.buttons["1 km"].isSelected)
        XCTAssertTrue(interval.buttons["5 min"].isHittable && precision.buttons["10 km"].isHittable)
        interval.buttons["5 min"].tap()
        precision.buttons["10 km"].tap()

        selectCommunityTab(app, "Mapa")
        selectCommunityTab(app, "Konto")
        XCTAssertTrue(interval.buttons["5 min"].isSelected)
        XCTAssertTrue(precision.buttons["10 km"].isSelected)
    }

    func testNativeTabsKeepMapQuietAndGhostControlsOnlyInAccount() {
        let app = application()
        readyForWarmReturn(app)
        let home = communityTab(app, "Dom")
        let mapTab = communityTab(app, "Mapa")
        let account = communityTab(app, "Konto")
        XCTAssertEqual(app.tabBars.buttons.count, 3)
        XCTAssertLessThan(home.frame.midX, mapTab.frame.midX)
        XCTAssertLessThan(mapTab.frame.midX, account.frame.midX)
        XCTAssertTrue(mapTab.isSelected)
        XCTAssertFalse(element(app, "account.ghost").exists)
        XCTAssertFalse(app.buttons["Ustawienia"].exists)
        XCTAssertTrue(communityChatButton(app).isEnabled)
        XCTAssertEqual(app.activityIndicators.count, 0)
        let marker = app.buttons["map.profile.71000000-0000-4000-8000-000000000002"]
        XCTAssertTrue(marker.waitForExistence(timeout: 10))
        let camera = element(app, "startup.preview.camera")
        let observed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", "unavailable"), object: camera)
        XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 10), .completed)
        let initialCamera = camera.label
        let map = element(app, "community.map")
        map.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: map.coordinate(withNormalizedOffset: .init(dx: 0.6, dy: 0.7)))
        let moved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label != %@", initialCamera), object: camera)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed)
        let pannedCamera = camera.label
        let presentation = element(app, "startup.preview.presentation").label
        selectCommunityTab(app, "Dom")
        XCTAssertTrue(element(app, "home.rankings").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Polska · Dzisiaj"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Utwór testowy"].exists)
        XCTAssertFalse(element(app, "chat.draft").exists)
        XCTAssertFalse(element(app, "account.ghost").exists)
        selectCommunityTab(app, "Mapa")
        let draft = writeWarmDraft(app)
        selectCommunityTab(app, "Konto")
        let ghost = app.switches["account.ghost"]
        XCTAssertTrue(ghost.waitForExistence(timeout: 5))
        XCTAssertEqual(ghost.label, "Tryb duszka")
        XCTAssertEqual(ghost.value as? String, "1")
        XCTAssertFalse(element(app, "settings.name").exists)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: ghost)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        ghost.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: ghost)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        XCTAssertEqual(element(app, "startup.preview.publishCount").label, "1")
        // Turning ghost mode on hides immediately, including during the publication cooldown.
        ghost.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: ghost)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 5), .completed)
        waitForLabel(app, "startup.preview.stopCount", "Próby ukrycia: 2")
        selectCommunityTab(app, "Mapa")
        assertMapReady(app)
        XCTAssertEqual(camera.label, pannedCamera)
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
        XCTAssertFalse(element(app, "account.ghost").exists)
        attach(app, "native-tabs-map-after-ghost-mode-and-tab-switches")
        let coldCalls = element(app, "startup.preview.coldCalls").label
        diagnosticAction(app, "startup.preview.resume.arm")
        XCUIDevice.shared.press(.home)
        app.activate()
        waitForLabel(app, "startup.preview.resume.state", "armed=0;entered=1;pending=1;released=0")
        assertRetainedPausedMap(app, presentation: presentation, coldCalls: coldCalls, camera: pannedCamera, draft: draft)
        attach(app, "native-tabs-quiet-map-held-warm-validation")
        diagnosticAction(app, "startup.preview.resume.release")
        waitForLabel(app, "startup.preview.paused", "active")
        assertMapReady(app)
        XCTAssertEqual(camera.label, pannedCamera)
        XCTAssertEqual(element(app, "startup.preview.presentation").label, presentation)
    }

}
