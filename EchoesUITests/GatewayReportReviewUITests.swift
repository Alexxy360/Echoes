import XCTest

/// Real view/host/journal/client, synthetic identity/provider, isolated disk state for restart tests.
@MainActor final class GatewayReportReviewUITests: XCTestCase {
    private var launchedAt: TimeInterval = 0
    private var currentApplication: XCUIApplication?
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func application(_ mode: String = "normal", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        currentApplication = app
        app.launchEnvironment["ECHOES_REPORT_REVIEW_UI_PREVIEW"] = mode
        app.launchEnvironment["ECHOES_REPORT_REVIEW_UI_RUN"] = UUID().uuidString.lowercased()
        if large {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        launchedAt = ProcessInfo.processInfo.systemUptime
        app.launch()
        XCTAssertTrue(element(app, "report.review.previewNotice").waitForExistence(timeout: 15))
        return app
    }
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }
    override func tearDown() {
        // XCTest has already recorded a failed assertion and its attachments. Close the
        // process for the next case without suppressing that failure or restarting it.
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
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        let context =
            result == .completed ? "" : currentApplication.map(failureState) ?? "No current application"
        XCTAssertEqual(result, .completed, context)
    }
    private func visibleBottom(_ app: XCUIApplication, confirmation: Bool) -> CGFloat {
        var bottom = element(app, "report.review.fixture.count").frame.minY - 8
        let actions = element(app, "report.review.fixedActions")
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
        var centerX: CGFloat? = nil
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
                confirmationBar.exists ? confirmationBar : app.navigationBars["Zgłoszenia"]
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
        let x = observed.centerX ?? app.frame.width / 2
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
            element(app, "report.review.fixture.count"),
            "label CONTAINS 'Decyzje: \(value)' AND label CONTAINS 'Wylogowania: 0'")
    }
    private func openItem(_ app: XCUIApplication) {
        tap(app, "report.review.item.0")
        XCTAssertTrue(element(app, "report.review.reason").waitForExistence(timeout: 10))
    }
    private struct MaterialObservation {
        let scroll: ScrollObservation
        let followingActionsVisible: Bool
    }
    private func observeMaterial(
        _ app: XCUIApplication, confirmation: Bool
    ) -> MaterialObservation? {
        // A single public XCTest snapshot supplies all geometry for this gesture. Separate
        // exists/frame queries can each rebuild the remote AX tree and outlive the read receipt.
        let root: any XCUIElementSnapshot
        do {
            root = try app.snapshot()
        } catch {
            XCTFail("Cannot snapshot material screen: \(error)")
            return nil
        }
        let prefix = confirmation ? "report.review.confirmation" : "report.review"
        let title = confirmation ? "Potwierdzenie" : "Zgłoszenia"
        let followingIDs =
            confirmation
            ? ["report.review.confirm", "report.review.confirmCancel"]
            : [
                "report.review.dismiss", "report.review.hide", "report.review.page",
                "report.review.refresh",
            ]
        let wanted = Set(
            followingIDs + [prefix + ".end", "report.review.fixture.count", "report.review.fixedActions"])
        var frames: [String: CGRect] = [:]
        var navigation: CGRect?
        var pending: [any XCUIElementSnapshot] = [root]
        while let value = pending.popLast() {
            if navigation == nil, value.elementType == .navigationBar,
                value.identifier == title || value.label == title
            {
                navigation = value.frame
            }
            if wanted.contains(value.identifier), frames[value.identifier] == nil {
                frames[value.identifier] = value.frame
            }
            pending.append(contentsOf: value.children.reversed())
        }
        guard let navigation, let fixture = frames["report.review.fixture.count"] else {
            XCTFail("Material viewport disappeared before reaching its end; " + failureState(app))
            return nil
        }
        var bottom = fixture.minY - 8
        if confirmation, let actions = frames["report.review.fixedActions"], actions.height > 0 {
            bottom = min(bottom, actions.minY - 8)
        }
        let scroll = ScrollObservation(
            top: navigation.maxY + 8, bottom: bottom, targetFrame: frames[prefix + ".end"],
            centerX: root.frame.width / 2)
        return .init(
            scroll: scroll,
            followingActionsVisible: followingIDs.contains { id in
                guard let frame = frames[id] else { return false }
                return frame.height > 0 && frame.maxY > scroll.top && frame.minY < scroll.bottom
            })
    }
    private func reachEnd(_ app: XCUIApplication, confirmation: Bool = false) {
        let prefix = confirmation ? "report.review.confirmation" : "report.review"
        let end = element(app, prefix + ".end")
        for _ in 0..<20 {
            guard var material = observeMaterial(app, confirmation: confirmation) else { return }
            var observed = material.scroll
            var frame = observed.targetFrame
            if observed.contains(frame) {
                if !confirmation { wait(app.buttons["report.review.dismiss"], "enabled == true") }
                // ACK can change the status row's height. Check fresh geometry after that change.
                guard let fresh = observeMaterial(app, confirmation: confirmation) else { return }
                material = fresh
                observed = fresh.scroll
                frame = observed.targetFrame
                if observed.contains(frame) { break }
            }
            let up: Bool
            if let frame, frame.height > 0 {
                up = frame.midY > (observed.top + observed.bottom) / 2
            } else {
                // Form can recycle the marker after an overshoot. Locate the following actions.
                up = !material.followingActionsVisible
            }
            scroll(
                app, up: up, confirmation: confirmation, toward: end, precise: true, observed: observed)
        }
        guard let material = observeMaterial(app, confirmation: confirmation) else { return }
        let observed = material.scroll
        let frame = observed.targetFrame
        XCTAssertTrue(observed.contains(frame, topInset: -8), failureState(app))
        if !confirmation { wait(visible(app, "report.review.dismiss"), "enabled == true") }
    }
    private func choose(_ app: XCUIApplication, hide: Bool = true) {
        reachEnd(app)
        tap(app, hide ? "report.review.hide" : "report.review.dismiss")
        XCTAssertTrue(element(app, "report.review.confirmationContent").waitForExistence(timeout: 5))
    }
    private func confirm(_ app: XCUIApplication) {
        reachEnd(app, confirmation: true)
        wait(app.buttons["report.review.confirm"], "enabled == true")
        XCTAssertTrue(app.buttons["report.review.confirm"].isHittable)
        app.buttons["report.review.confirm"].tap()
    }
    private func outcome(_ app: XCUIApplication, contains: String) {
        let target = visible(app, "report.review.outcome")
        wait(target, "label CONTAINS '\(contains)'")
    }
    private func attach(_ app: XCUIApplication, _ name: String) {
        let value = XCTAttachment(screenshot: app.screenshot())
        value.name = name
        value.lifetime = .keepAlways
        add(value)
    }
    private func failureState(_ app: XCUIApplication) -> String {
        UIFailureContext.describe(
            app, since: launchedAt,
            ids: [
                "report.review.unknown", "report.review.outcome", "report.review.expired",
                "report.review.closed", "report.review.error", "report.review.busy",
                "report.review.confirmationContent", "report.review.confirm", "report.review.retire",
                "report.review.fixture.count",
            ])
    }

    func testHideRequiresMaterialAndSeparateCancelableConfirmation() {
        let app = application()
        XCTAssertFalse(app.buttons["report.review.hide"].exists)
        openItem(app)
        XCTAssertTrue(element(app, "report.review.message").exists)
        choose(app)
        count(app, 0)
        attach(app, "report-confirmation-before-decision")
        app.buttons["report.review.confirmCancel"].tap()
        count(app, 0)
        choose(app)
        confirm(app)
        outcome(app, contains: "Ukrycie wiadomości")
        count(app, 1)
        XCTAssertFalse(element(app, "report.review.message").exists)
        attach(app, "report-hidden-confirmed")
    }
    func testDismissAndAcknowledgementCloseOnlyResolvedReport() {
        let app = application()
        openItem(app)
        choose(app, hide: false)
        confirm(app)
        outcome(app, contains: "Odrzucenie zgłoszenia")
        count(app, 1)
        tap(app, "report.review.acknowledge")
        tap(app, "report.review.refresh")
        XCTAssertTrue(element(app, "report.review.empty").waitForExistence(timeout: 10))
        count(app, 1)
    }
    func testLostACKSurvivesRealProcessRestartAndRecoveryDoesNotResend() {
        let app = application("lost")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 10))
        count(app, 1)
        attach(app, "report-unknown-before-restart")
        app.terminate()
        app.launch()
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "report.review.message").exists)
        count(app, 1)
        tap(app, "report.review.recover")
        outcome(app, contains: "Ukrycie wiadomości")
        count(app, 1)
        attach(app, "report-recovered-after-process-restart")
    }
    func testNotAppliedCannotBeAcknowledgedUntilExplicitCancelableServerClosure() {
        let app = application("not-applied")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "report.review.recover")
        outcome(app, contains: "nie jest potwierdzona")
        XCTAssertFalse(app.buttons["report.review.acknowledge"].exists)
        tap(app, "report.review.retire")
        XCTAssertTrue(element(app, "report.review.retireConfirmation").waitForExistence(timeout: 5))
        attach(app, "report-retirement-explicit-confirmation")
        tap(app, "report.review.retireCancel")
        wait(element(app, "report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 0'")
        tap(app, "report.review.retire")
        tap(app, "report.review.retireConfirm")
        outcome(app, contains: "próba została zamknięta")
        wait(element(app, "report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        attach(app, "report-retired-no-undo-claim")
        count(app, 1)
        XCTAssertFalse(app.buttons["report.review.item.0"].exists)
        tap(app, "report.review.acknowledge")
        tap(app, "report.review.refresh")
        openItem(app)
        count(app, 1)
    }
    func testLostRetirementACKSurvivesProcessRestartAndReadOnlyRecovery() {
        let app = application("retire-lost")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "report.review.retire")
        tap(app, "report.review.retireConfirm")
        wait(element(app, "report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        wait(element(app, "report.review.unknown"), "label CONTAINS 'potwierdzenie zamknięcia'")
        XCTAssertFalse(app.buttons["report.review.acknowledge"].exists)
        app.terminate()
        app.launch()
        wait(element(app, "report.review.unknown"), "exists == true", timeout: 15)
        count(app, 1)
        attach(app, "report-retiring-after-process-restart")
        tap(app, "report.review.recover")
        outcome(app, contains: "próba została zamknięta")
        wait(element(app, "report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 1'")
        count(app, 1)
        app.terminate()
        app.launch()
        outcome(app, contains: "próba została zamknięta")
        tap(app, "report.review.acknowledge")
        count(app, 1)
    }
    func testRetirementConfirmationAccessibilitySizeAndBackgroundCannotSend() {
        let app = application("not-applied", large: true)
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(
            element(app, "report.review.unknown").waitForExistence(timeout: 10), failureState(app))
        tap(app, "report.review.retire")
        XCTAssertTrue(element(app, "report.review.retireConfirmation").waitForExistence(timeout: 5))
        let confirm = fullyVisibleButton(app, "report.review.retireConfirm")
        XCTAssertTrue(confirm.isEnabled && confirm.isHittable)
        attach(app, "report-retirement-accessibility-size")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(visible(app, "report.review.closed").exists)
        XCTAssertFalse(app.buttons["report.review.retireConfirm"].exists)
        attach(app, "report-retirement-background-closed-large")
        tap(app, "report.review.reconnect")
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 10))
        wait(element(app, "report.review.fixture.count"), "value CONTAINS 'Zamknięcia: 0'")
        count(app, 1)
    }
    func testSupersededDoesNotClaimSuccessAndCannotRestoreOldMaterial() {
        let app = application("superseded")
        openItem(app)
        choose(app)
        confirm(app)
        XCTAssertTrue(element(app, "report.review.unknown").waitForExistence(timeout: 10))
        tap(app, "report.review.recover")
        outcome(app, contains: "Nie możemy potwierdzić")
        count(app, 1)
        XCTAssertFalse(element(app, "report.review.message").exists)
        attach(app, "report-superseded")
    }
    func testMissingMessageAllowsOnlyDismissal() {
        let app = application("missing")
        openItem(app)
        XCTAssertTrue(element(app, "report.review.missingMessage").exists)
        reachEnd(app)
        XCTAssertFalse(app.buttons["report.review.hide"].isEnabled)
        choose(app, hide: false)
        confirm(app)
        outcome(app, contains: "Odrzucenie zgłoszenia")
        count(app, 1)
        attach(app, "report-missing-message-dismissed")
    }
    func testExpiryClosesConfirmationAndRequiresFreshMaterial() {
        let app = application("expiry")
        openItem(app)
        choose(app)
        wait(element(app, "report.review.confirmationContent"), "exists == false", timeout: 22)
        XCTAssertTrue(element(app, "report.review.expired").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "report.review.message").exists)
        count(app, 0)
        attach(app, "report-expired-confirmation")
        tap(app, "report.review.reload")
        XCTAssertTrue(element(app, "report.review.message").waitForExistence(timeout: 10))
        count(app, 0)
    }
    func testBackgroundDropsMaterialAndRequiresExplicitReopen() {
        let app = application()
        openItem(app)
        choose(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(element(app, "report.review.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "report.review.message").exists)
        XCTAssertFalse(element(app, "report.review.confirmationContent").exists)
        count(app, 0)
        tap(app, "report.review.reconnect")
        openItem(app)
        count(app, 0)
    }
    func testLateResponseCannotShowMaterialAfterNativeAccountChange() {
        let app = application("delayed")
        tap(app, "report.review.item.0")
        XCTAssertTrue(element(app, "report.review.busy").waitForExistence(timeout: 5))
        app.buttons["report.review.fixture.menu"].tap()
        app.buttons["Zmień konto testowe"].tap()
        app.buttons["report.review.fixture.menu"].tap()
        app.buttons["Zwolnij odpowiedź"].tap()
        XCTAssertTrue(element(app, "report.review.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "report.review.message").exists)
        count(app, 0)
        tap(app, "report.review.reconnect")
        openItem(app)
        count(app, 0)
    }
    func testPaginationReplacesPageAndPassesEmptyPageWithProgress() {
        let app = application("pages")
        tap(app, "report.review.next")
        wait(element(app, "report.review.page"), "label == 'Strona 2'")
        XCTAssertTrue(element(app, "report.review.empty").exists)
        XCTAssertFalse(app.buttons["report.review.item.0"].exists)
        tap(app, "report.review.next")
        wait(element(app, "report.review.page"), "label == 'Strona 3'")
        XCTAssertFalse(app.buttons["report.review.next"].exists)
        openItem(app)
        count(app, 0)
    }
    func testEmptyDeniedAndFailedReadNeverClaimMaterialOrSignOut() {
        for (mode, id) in [
            ("empty", "report.review.empty"), ("denied", "report.review.denied"),
            ("unavailable", "report.review.error"),
        ] {
            let app = application(mode)
            XCTAssertTrue(element(app, id).waitForExistence(timeout: 10))
            XCTAssertFalse(element(app, "report.review.message").exists)
            XCTAssertFalse(app.buttons["report.review.item.0"].exists)
            count(app, 0)
            if mode == "unavailable" { XCTAssertFalse(element(app, "report.review.empty").exists) }
            attach(app, "report-state-" + mode)
            app.terminate()
        }
    }
    func testLongestMaterialAndConfirmationRemainReachableAtLargestText() {
        let app = application("long", large: true)
        openItem(app)
        wait(
            element(app, "report.review.displayStatus"),
            "label == 'Przewiń do końca treści, aby wybrać decyzję.'")
        count(app, 0)
        attach(app, "report-largest-text-before-end")
        choose(app)
        XCTAssertFalse(app.buttons["report.review.confirm"].isEnabled)
        reachEnd(app, confirmation: true)
        wait(app.buttons["report.review.confirm"], "enabled == true")
        // After reaching the material end, actions may require further scrolling at AX XXXL.
        XCTAssertTrue(fullyVisibleButton(app, "report.review.confirmCancel").isEnabled)
        XCTAssertTrue(fullyVisibleButton(app, "report.review.confirm").isEnabled)
        attach(app, "report-largest-text-confirmation-end")
        app.buttons["report.review.confirm"].tap()
        outcome(app, contains: "Ukrycie wiadomości")
        count(app, 1)
        attach(app, "report-largest-text-outcome")
    }
}
