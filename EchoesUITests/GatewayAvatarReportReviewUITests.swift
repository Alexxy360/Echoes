import XCTest

/// Real view/host/journal/client, synthetic identity/provider, isolated disk state for restart tests.
@MainActor final class GatewayAvatarReportReviewUITests: XCTestCase {
    private var launchedAt: TimeInterval = 0
    private var currentApplication: XCUIApplication?
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func application(_ mode: String = "normal", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        currentApplication = app
        app.launchEnvironment["ECHOES_AVATAR_REPORT_REVIEW_UI_PREVIEW"] = mode
        app.launchEnvironment["ECHOES_AVATAR_REPORT_REVIEW_UI_RUN"] = UUID().uuidString.lowercased()
        if large {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        launchedAt = ProcessInfo.processInfo.systemUptime
        app.launch()
        XCTAssertTrue(element(app, "avatar.report.review.previewNotice").waitForExistence(timeout: 15))
        XCTAssertTrue(element(app, "avatar.report.review.form").exists)
        return app
    }
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }
    override func tearDown() {
        // Each case keeps its own restart assertions. Even a failed case must release
        // its process before the next fixture launches; the failure remains recorded.
        if let app = currentApplication, app.state != .notRunning {
            XCUIDevice.shared.press(.home)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        currentApplication = nil
        super.tearDown()
    }
    private func wait(_ target: XCUIElement, _ format: String, timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: target)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
    }
    private func visibleBottom(_ app: XCUIApplication, confirmation: Bool) -> CGFloat {
        var bottom = element(app, "avatar.report.review.fixture.count").frame.minY - 8
        let actions = element(app, "avatar.report.review.fixedActions")
        if confirmation, actions.exists {
            let frame = actions.frame
            if frame.height > 0 { bottom = min(bottom, frame.minY - 8) }
        }
        return bottom
    }
    private struct ScrollObservation {
        let top: CGFloat
        let bottom: CGFloat
        let targetFrame: CGRect?
        func contains(_ frame: CGRect?, topInset: CGFloat = 0) -> Bool {
            guard let frame, frame.height > 0 else { return false }
            return frame.minY >= top + topInset && frame.maxY <= bottom
        }
    }
    // Sample geometry once per gesture. Each XCUIElement attribute may resolve a new AX snapshot.
    // A later gesture or post-ACK layout check always samples again.
    private func observeScroll(
        _ app: XCUIApplication, confirmation: Bool, targetFrame: CGRect?,
        navigation: XCUIElement? = nil
    ) -> ScrollObservation {
        let currentNavigation: XCUIElement
        if let navigation {
            currentNavigation = navigation
        } else {
            let confirmationBar = app.navigationBars["Potwierdzenie"]
            currentNavigation =
                confirmationBar.exists ? confirmationBar : app.navigationBars["Zgłoszenia zdjęć"]
        }
        return .init(
            top: currentNavigation.frame.maxY + 8,
            bottom: visibleBottom(app, confirmation: confirmation), targetFrame: targetFrame)
    }
    private func scroll(
        _ app: XCUIApplication, up: Bool, confirmation: Bool = false, toward target: XCUIElement? = nil,
        precise: Bool = false, observed: ScrollObservation? = nil
    ) {
        let observed =
            observed
            ?? observeScroll(
                app, confirmation: confirmation, targetFrame: target.flatMap { $0.exists ? $0.frame : nil })
        let top = observed.top
        let bottom = observed.bottom
        guard bottom > top + 50 else {
            XCTFail("No visible scroll viewport")
            return
        }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = app.frame.width / 2
        let center = (top + bottom) / 2
        let delta = observed.targetFrame.map { abs($0.midY - center) }
        let distance = min(
            precise ? 320 : .infinity, (bottom - top) * 0.9,
            max(60, (delta ?? bottom - top) * 0.7))
        let high = center - distance / 2
        let low = center + distance / 2
        let velocity: XCUIGestureVelocity =
            precise
            ? XCUIGestureVelocity(rawValue: 1000)
            : (delta ?? .infinity) < bottom - top ? .slow : XCUIGestureVelocity(rawValue: 2000)
        origin.withOffset(.init(dx: x, dy: up ? low : high)).press(
            forDuration: 0.03, thenDragTo: origin.withOffset(.init(dx: x, dy: up ? high : low)),
            withVelocity: velocity, thenHoldForDuration: precise ? 0.2 : 0)
    }
    private func visible(_ app: XCUIApplication, _ id: String, confirmation: Bool = false) -> XCUIElement {
        let target = element(app, id)
        for _ in 0..<16 {
            let exists = target.exists
            if exists && target.isHittable { return target }
            let observed = observeScroll(
                app, confirmation: confirmation, targetFrame: exists ? target.frame : nil)
            scroll(
                app, up: observed.targetFrame.map { $0.midY > observed.top - 8 } ?? true,
                confirmation: confirmation, toward: target, observed: observed)
        }
        XCTAssertTrue(target.isHittable, failureState(app))
        return target
    }
    private func fullyVisibleButton(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let target = app.buttons[id]
        for _ in 0..<16 {
            let frame = target.exists ? target.frame : nil
            let observed = observeScroll(app, confirmation: false, targetFrame: frame)
            if observed.contains(frame), target.isHittable { return target }
            scroll(
                app, up: frame.map { $0.maxY > observed.bottom } ?? true,
                toward: target, observed: observed)
        }
        XCTFail("Button is not fully visible: " + id + "; " + failureState(app))
        return target
    }
    private func tap(_ app: XCUIApplication, _ id: String, confirmation: Bool = false) {
        visible(app, id, confirmation: confirmation).tap()
    }
    private func count(_ app: XCUIApplication, _ value: Int) {
        wait(
            element(app, "avatar.report.review.fixture.count"),
            "label CONTAINS 'Decyzje: \(value)' AND label CONTAINS 'Wylogowania: 0'")
    }
    private func openItem(_ app: XCUIApplication) {
        tap(app, "avatar.report.review.item.0")
        XCTAssertTrue(element(app, "avatar.report.review.reason").waitForExistence(timeout: 10))
    }
    private func reachImage(_ app: XCUIApplication, confirmation: Bool = false) {
        let prefix = confirmation ? "avatar.report.review.confirmation" : "avatar.report.review"
        if element(app, prefix + ".missingPhoto").exists { return }
        let image = element(app, prefix + ".image")
        for _ in 0..<20 {
            let frame = image.exists ? image.frame : nil
            let observed = observeScroll(app, confirmation: confirmation, targetFrame: frame)
            if let frame, frame.width > 0, observed.contains(frame) { return }
            scroll(
                app, up: frame.map { $0.maxY > observed.bottom } ?? true,
                confirmation: confirmation, toward: image, observed: observed)
        }
        XCTFail("The actual image was not fully visible before reading the reason: " + failureState(app))
    }
    private func reachEnd(_ app: XCUIApplication, confirmation: Bool = false) {
        reachImage(app, confirmation: confirmation)
        let prefix = confirmation ? "avatar.report.review.confirmation" : "avatar.report.review"
        let end = element(app, prefix + ".end")
        for _ in 0..<20 {
            let navigation = app.navigationBars[confirmation ? "Potwierdzenie" : "Zgłoszenia zdjęć"]
            guard navigation.exists else {
                XCTFail("Material screen disappeared before reaching its end; " + failureState(app))
                return
            }
            var frame = end.exists ? end.frame : nil
            var observed = observeScroll(
                app, confirmation: confirmation, targetFrame: frame, navigation: navigation)
            if observed.contains(frame) {
                if !confirmation { wait(app.buttons["avatar.report.review.dismiss"], "enabled == true") }
                // ACK can change the status row's height. Check fresh geometry after that change.
                frame = end.exists ? end.frame : nil
                observed = observeScroll(
                    app, confirmation: confirmation, targetFrame: frame, navigation: navigation)
                if observed.contains(frame) { break }
            }
            let up: Bool
            if let frame, frame.height > 0 {
                up = frame.midY > (observed.top + observed.bottom) / 2
            } else {
                // Form can recycle the marker after an overshoot. Locate the following actions.
                let followingIDs =
                    confirmation
                    ? ["avatar.report.review.confirm", "avatar.report.review.confirmCancel"]
                    : [
                        "avatar.report.review.dismiss", "avatar.report.review.hide",
                        "avatar.report.review.page",
                        "avatar.report.review.refresh",
                    ]
                up = !followingIDs.contains { id in
                    let following = element(app, id)
                    guard following.exists else { return false }
                    let frame = following.frame
                    return frame.height > 0 && frame.maxY > observed.top && frame.minY < observed.bottom
                }
            }
            scroll(
                app, up: up, confirmation: confirmation, toward: end, precise: true, observed: observed)
        }
        let frame = end.exists ? end.frame : nil
        let observed = observeScroll(app, confirmation: confirmation, targetFrame: frame)
        XCTAssertTrue(observed.contains(frame, topInset: -8), failureState(app))
        if !confirmation { wait(visible(app, "avatar.report.review.dismiss"), "enabled == true") }
    }
    private func choose(_ app: XCUIApplication, hide: Bool = true) {
        reachEnd(app)
        tap(app, hide ? "avatar.report.review.hide" : "avatar.report.review.dismiss")
        XCTAssertTrue(element(app, "avatar.report.review.confirmationContent").waitForExistence(timeout: 5))
    }
    private func confirm(_ app: XCUIApplication) {
        reachEnd(app, confirmation: true)
        wait(app.buttons["avatar.report.review.confirm"], "enabled == true")
        XCTAssertTrue(app.buttons["avatar.report.review.confirm"].isHittable)
        fullyVisibleButton(app, "avatar.report.review.confirm").tap()
    }
    private func outcome(_ app: XCUIApplication, contains: String) {
        let target = visible(app, "avatar.report.review.outcome")
        wait(target, "label CONTAINS '\(contains)'")
    }
    private func attach(_ app: XCUIApplication, _ name: String) {
        let value = XCTAttachment(screenshot: app.screenshot())
        value.name = "avatar-" + name
        value.lifetime = .keepAlways
        add(value)
    }
    private func failureState(_ app: XCUIApplication) -> String {
        UIFailureContext.describe(
            app, since: launchedAt,
            ids: [
                "avatar.report.review.expired", "avatar.report.review.closed", "avatar.report.review.error",
                "avatar.report.review.displayStatus", "avatar.report.review.confirmationContent",
                "avatar.report.review.confirmation.end", "avatar.report.review.confirm",
                "avatar.report.review.unknown", "avatar.report.review.outcome",
                "avatar.report.review.fixture.count",
            ])
    }

    func testHideRequiresMaterialAndSeparateCancelableConfirmation() {
        let app = application()
        XCTAssertFalse(app.buttons["avatar.report.review.hide"].exists)
        openItem(app)
        XCTAssertTrue(element(app, "avatar.report.review.image").exists)
        choose(app)
        count(app, 0)
        attach(app, "report-confirmation-before-decision")
        fullyVisibleButton(app, "avatar.report.review.confirmCancel").tap()
        count(app, 0)
        choose(app)
        confirm(app)
        outcome(app, contains: "Ukrycie zdjęcia")
        count(app, 1)
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        attach(app, "report-hidden-confirmed")
    }
    func testDismissAndAcknowledgementCloseOnlyResolvedReport() {
        let app = application()
        openItem(app)
        choose(app, hide: false)
        confirm(app)
        outcome(app, contains: "Odrzucenie zgłoszenia")
        count(app, 1)
        tap(app, "avatar.report.review.acknowledge")
        tap(app, "avatar.report.review.refresh")
        XCTAssertTrue(element(app, "avatar.report.review.empty").waitForExistence(timeout: 10))
        count(app, 1)
    }
    func testLostACKSurvivesRealProcessRestartAndRecoveryDoesNotResend() {
        let app = application("lost")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        count(app, 1)
        attach(app, "report-unknown-before-restart")
        app.terminate()
        app.launch()
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        count(app, 1)
        tap(app, "avatar.report.review.recover")
        outcome(app, contains: "Ukrycie zdjęcia")
        count(app, 1)
        attach(app, "report-recovered-after-process-restart")
    }
    func testNotAppliedCannotBeAcknowledgedUntilExplicitCancelableServerClosure() {
        let app = application("not-applied")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "avatar.report.review.recover")
        outcome(app, contains: "nie jest potwierdzona")
        XCTAssertFalse(app.buttons["avatar.report.review.acknowledge"].exists)
        tap(app, "avatar.report.review.retire")
        XCTAssertTrue(element(app, "avatar.report.review.retireConfirmation").waitForExistence(timeout: 5))
        attach(app, "report-retirement-explicit-confirmation")
        tap(app, "avatar.report.review.retireCancel")
        wait(element(app, "avatar.report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 0'")
        tap(app, "avatar.report.review.retire")
        tap(app, "avatar.report.review.retireConfirm")
        outcome(app, contains: "próba została zamknięta")
        wait(element(app, "avatar.report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        attach(app, "report-retired-no-undo-claim")
        count(app, 1)
        XCTAssertFalse(app.buttons["avatar.report.review.item.0"].exists)
        tap(app, "avatar.report.review.acknowledge")
        tap(app, "avatar.report.review.refresh")
        openItem(app)
        count(app, 1)
    }
    func testLostRetirementACKSurvivesProcessRestartAndReadOnlyRecovery() {
        let app = application("retire-lost")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "avatar.report.review.retire")
        tap(app, "avatar.report.review.retireConfirm")
        wait(element(app, "avatar.report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        wait(element(app, "avatar.report.review.unknown"), "label CONTAINS 'potwierdzenie zamknięcia'")
        XCTAssertFalse(app.buttons["avatar.report.review.acknowledge"].exists)
        app.terminate()
        app.launch()
        wait(element(app, "avatar.report.review.unknown"), "exists == true", timeout: 15)
        count(app, 1)
        attach(app, "report-retiring-after-process-restart")
        tap(app, "avatar.report.review.recover")
        outcome(app, contains: "próba została zamknięta")
        wait(element(app, "avatar.report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        count(app, 1)
        app.terminate()
        app.launch()
        outcome(app, contains: "próba została zamknięta")
        tap(app, "avatar.report.review.acknowledge")
        count(app, 1)
    }
    func testRetirementConfirmationAccessibilitySizeAndBackgroundCannotSend() {
        let app = application("not-applied", large: true)
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "avatar.report.review.retire")
        XCTAssertTrue(element(app, "avatar.report.review.retireConfirmation").waitForExistence(timeout: 5))
        let confirm = fullyVisibleButton(app, "avatar.report.review.retireConfirm")
        XCTAssertTrue(confirm.isEnabled && confirm.isHittable)
        attach(app, "report-retirement-accessibility-size")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(visible(app, "avatar.report.review.closed").exists)
        XCTAssertFalse(app.buttons["avatar.report.review.retireConfirm"].exists)
        attach(app, "report-retirement-background-closed-large")
        tap(app, "avatar.report.review.reconnect")
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        wait(element(app, "avatar.report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 0'")
        count(app, 1)
    }
    func testSupersededDoesNotClaimSuccessAndCannotRestoreOldMaterial() {
        let app = application("superseded")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "avatar.report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "avatar.report.review.recover")
        outcome(app, contains: "Nie możemy potwierdzić")
        count(app, 1)
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        attach(app, "report-superseded")
    }
    func testMissingPhotoAllowsOnlyDismissal() {
        let app = application("missing")
        openItem(app)
        XCTAssertTrue(element(app, "avatar.report.review.missingPhoto").exists)
        reachEnd(app)
        XCTAssertFalse(app.buttons["avatar.report.review.hide"].isEnabled)
        choose(app, hide: false)
        confirm(app)
        outcome(app, contains: "Odrzucenie zgłoszenia")
        count(app, 1)
        attach(app, "report-missing-photo-dismissed")
    }
    func testExpiryClosesConfirmationAndRequiresFreshMaterial() {
        let app = application("expiry")
        openItem(app)
        choose(app)
        wait(element(app, "avatar.report.review.confirmationContent"), "exists == false", timeout: 22)
        XCTAssertTrue(element(app, "avatar.report.review.expired").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        count(app, 0)
        attach(app, "report-expired-confirmation")
        tap(app, "avatar.report.review.reload")
        XCTAssertTrue(element(app, "avatar.report.review.image").waitForExistence(timeout: 10))
        count(app, 0)
    }
    func testBackgroundDropsMaterialAndRequiresExplicitReopen() {
        let app = application()
        openItem(app)
        choose(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(element(app, "avatar.report.review.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        XCTAssertFalse(element(app, "avatar.report.review.confirmationContent").exists)
        count(app, 0)
        tap(app, "avatar.report.review.reconnect")
        openItem(app)
        count(app, 0)
    }
    func testLateResponseCannotShowMaterialAfterNativeAccountChange() {
        let app = application("delayed")
        tap(app, "avatar.report.review.item.0")
        XCTAssertTrue(element(app, "avatar.report.review.busy").waitForExistence(timeout: 5))
        app.buttons["avatar.report.review.fixture.menu"].tap()
        app.buttons["Zmień konto testowe"].tap()
        app.buttons["avatar.report.review.fixture.menu"].tap()
        app.buttons["Zwolnij odpowiedź"].tap()
        XCTAssertTrue(element(app, "avatar.report.review.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        count(app, 0)
        tap(app, "avatar.report.review.reconnect")
        openItem(app)
        count(app, 0)
    }
    func testPaginationReplacesPageAndPassesEmptyPageWithProgress() {
        let app = application("pages")
        tap(app, "avatar.report.review.next")
        wait(element(app, "avatar.report.review.page"), "label == 'Strona 2'")
        XCTAssertTrue(element(app, "avatar.report.review.empty").exists)
        XCTAssertFalse(app.buttons["avatar.report.review.item.0"].exists)
        tap(app, "avatar.report.review.next")
        wait(element(app, "avatar.report.review.page"), "label == 'Strona 3'")
        XCTAssertFalse(app.buttons["avatar.report.review.next"].exists)
        openItem(app)
        count(app, 0)
    }
    func testEmptyDeniedAndFailedReadNeverClaimMaterialOrSignOut() {
        for (mode, id) in [
            ("empty", "avatar.report.review.empty"), ("denied", "avatar.report.review.denied"),
            ("unavailable", "avatar.report.review.error"),
        ] {
            let app = application(mode)
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 10))
            XCTAssertFalse(element(app, "avatar.report.review.image").exists)
            XCTAssertFalse(app.buttons["avatar.report.review.item.0"].exists)
            count(app, 0)
            if mode == "unavailable" { XCTAssertFalse(element(app, "avatar.report.review.empty").exists) }
            attach(app, "report-state-" + mode)
            app.terminate()
        }
    }
    func testLongestMaterialAndConfirmationRemainReachableAtLargestText() {
        // CI158 reached its verified outcome/count at 200s, after the ordinary 180s case limit.
        executionTimeAllowance = 240
        print("Avatar report review test allowance: \(executionTimeAllowance)s; \(name)")
        let app = application("long", large: true)
        openItem(app)
        wait(
            element(app, "avatar.report.review.displayStatus"),
            "label == 'Obejrzyj zdjęcie i przewiń do końca opisu, aby wybrać decyzję.'")
        count(app, 0)
        attach(app, "report-largest-text-before-end")
        choose(app)
        XCTAssertFalse(app.buttons["avatar.report.review.confirm"].isEnabled)
        reachEnd(app, confirmation: true)
        wait(app.buttons["avatar.report.review.confirm"], "enabled == true")
        // After reaching the material end, actions may require further scrolling at AX XXXL.
        XCTAssertTrue(fullyVisibleButton(app, "avatar.report.review.confirmCancel").isEnabled)
        XCTAssertTrue(fullyVisibleButton(app, "avatar.report.review.confirm").isEnabled)
        attach(app, "report-largest-text-confirmation-end")
        fullyVisibleButton(app, "avatar.report.review.confirm").tap()
        outcome(app, contains: "Ukrycie zdjęcia")
        count(app, 1)
        attach(app, "report-largest-text-outcome")
    }
    func testDamagedFrameNeverShowsReasonOrImageAndCannotCreateDecision() {
        let app = application("damaged")
        tap(app, "avatar.report.review.item.0")
        let error = element(app, "avatar.report.review.error")
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(error.label, "Nie udało się odczytać zgłoszeń. Spróbuj ponownie.")
        XCTAssertFalse(element(app, "avatar.report.review.reason").exists)
        XCTAssertFalse(element(app, "avatar.report.review.image").exists)
        XCTAssertFalse(app.buttons["avatar.report.review.hide"].exists)
        XCTAssertFalse(app.buttons["avatar.report.review.dismiss"].exists)
        count(app, 0)
        attach(app, "report-damaged-frame-closed")
    }

}
