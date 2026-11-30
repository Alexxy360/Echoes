import XCTest

/// Actual profile/form/protected-image host/journal/HTTPClient; provider and identity synthetic.
@MainActor final class GatewayAvatarReportUITests: XCTestCase {
    private var launchedAt: TimeInterval = 0
    private func item(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private enum FlowError: Error { case missing(String) }
    private func app(_ mode: String = "avatar-report", large: Bool = false) -> XCUIApplication {
        let value = XCUIApplication()
        value.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = mode
        value.launchEnvironment["ECHOES_AVATAR_REPORT_UI_RUN_ID"] = UUID().uuidString.lowercased()
        value.launchArguments = []
        if large {
            value.launchArguments = [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        launchedAt = ProcessInfo.processInfo.systemUptime
        value.launch()
        XCTAssertTrue(item(value, "community.preview.banner").waitForExistence(timeout: 15))
        return value
    }
    private func viewport(_ app: XCUIApplication, fixed: Bool = false) -> CGRect {
        let bounds = app.frame
        let navigation = app.navigationBars.firstMatch
        let top = navigation.exists ? navigation.frame.maxY + 8 : bounds.minY + 150
        let actions = item(app, "avatar.report.fixedActions")
        let bottom =
            !fixed && actions.exists ? min(bounds.maxY - 24, actions.frame.minY - 8) : bounds.maxY - 24
        return CGRect(
            x: bounds.minX + 20, y: top, width: bounds.width - 40,
            height: max(0, bottom - top))
    }
    private func scroll(_ app: XCUIApplication, up: Bool, toward frame: CGRect? = nil) {
        let visible = viewport(app)
        guard visible.height > 60 else {
            XCTFail("Brak widocznego obszaru formularza")
            return
        }
        let distance = min(
            visible.height * 0.75,
            max(60, abs((frame?.midY ?? (up ? visible.maxY : visible.minY)) - visible.midY) * 0.7))
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let high = visible.midY - distance / 2
        let low = visible.midY + distance / 2
        origin.withOffset(CGVector(dx: visible.midX, dy: up ? low : high)).press(
            forDuration: 0.03,
            thenDragTo: origin.withOffset(CGVector(dx: visible.midX, dy: up ? high : low)),
            withVelocity: .slow, thenHoldForDuration: 0)
    }
    @discardableResult private func reveal(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let element = item(app, id)
        let confirmation =
            id.hasPrefix("avatar.report.confirmation.") || id == "avatar.report.back"
            || id == "avatar.report.confirm" || id == "avatar.report.confirmCancel"
        for _ in 0..<9 {
            if confirmation, !item(app, "avatar.report.confirmationContent").exists { break }
            let fixed = ["avatar.report.back", "avatar.report.confirm", "avatar.report.confirmCancel"]
                .contains(id)
            let visible = viewport(app, fixed: fixed)
            let frame: CGRect? = element.exists ? element.frame : nil
            if let frame, frame.height > 0, frame.minY >= visible.minY,
                frame.maxY <= visible.maxY, element.isHittable
            {
                return element
            }
            let following =
                confirmation
                ? ["avatar.report.confirmation.reason", "avatar.report.confirm", "avatar.report.back"]
                : ["avatar.report.refresh", "avatar.report.reason", "avatar.report.next"]
            let belowTarget = following.drop(while: { $0 != id }).dropFirst()
            let overshot = belowTarget.contains { followingID in
                let value = item(app, followingID)
                return value.exists && value.frame.intersects(visible)
            }
            scroll(app, up: frame.map { $0.midY > visible.midY } ?? !overshot, toward: frame)
        }
        return element
    }
    private func tap(_ app: XCUIApplication, _ id: String) throws {
        let button = reveal(app, id)
        guard button.exists, button.isHittable, button.isEnabled else {
            XCTFail("Przycisk niedostępny: " + id + "; " + failureState(app))
            throw FlowError.missing(id)
        }
        button.tap()
    }
    private func failureState(_ app: XCUIApplication) -> String {
        UIFailureContext.describe(
            app, since: launchedAt,
            ids: [
                "avatar.report.next", "avatar.report.expired", "avatar.report.refresh",
                "avatar.report.displayStatus", "avatar.report.reason", "avatar.report.busy",
                "avatar.report.error", "avatar.report.pending", "avatar.report.confirmation.reason",
            ])
    }
    private func open(_ app: XCUIApplication) throws {
        let profile = app.buttons["map.profile.22222222-2222-4222-8222-222222222222"]
        XCTAssertTrue(profile.waitForExistence(timeout: 15))
        profile.tap()
        let button = app.buttons["avatar.report.open"]
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        button.tap()
        XCTAssertTrue(item(app, "avatar.report.form").waitForExistence(timeout: 12))
        try waitForDisplayedPhoto(app)
    }
    private func waitForDisplayedPhoto(_ app: XCUIApplication) throws {
        XCTAssertTrue(
            item(app, "avatar.report.photo").waitForExistence(timeout: 12),
            String(app.debugDescription.prefix(6500)))
        let displayed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Zdjęcie zostało wyświetlone."),
            object: item(app, "avatar.report.displayStatus"))
        guard XCTWaiter.wait(for: [displayed], timeout: 8) == .completed else {
            XCTFail("Podgląd nie otrzymał potwierdzenia widoczności")
            throw FlowError.missing("avatar.report.displayStatus")
        }
    }
    private func enter(_ app: XCUIApplication) throws {
        let field = reveal(app, "avatar.report.reason")
        guard field.exists, field.isHittable else {
            XCTFail("Pole powodu nie jest dostępne po przewinięciu")
            throw FlowError.missing("avatar.report.reason")
        }
        field.tap()
        field.typeText("Nieodpowiednie zdjęcie")
        if app.buttons["avatar.report.keyboard.hide"].exists {
            app.buttons["avatar.report.keyboard.hide"].tap()
        }
    }
    private func refreshDisplayedPhoto(_ app: XCUIApplication) throws {
        let expected = "Nieodpowiednie zdjęcie"
        XCTAssertEqual(reveal(app, "avatar.report.reason").value as? String, expected)
        let refresh = reveal(app, "avatar.report.refresh")
        guard refresh.exists, refresh.isHittable, refresh.isEnabled else {
            XCTFail("Jawne odświeżenie jest niedostępne; " + failureState(app))
            throw FlowError.missing("avatar.report.refresh")
        }
        refresh.tap()
        try waitForDisplayedPhoto(app)
        XCTAssertEqual(reveal(app, "avatar.report.reason").value as? String, expected)
    }
    private func attach(_ app: XCUIApplication, _ name: String) {
        let value = XCTAttachment(screenshot: app.screenshot())
        value.name = name
        value.lifetime = .keepAlways
        add(value)
    }
    private func cleanup(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(item(app, "community.preview.banner").waitForExistence(timeout: 15))
        app.buttons["community.preview.actions"].tap()
        let button = app.buttons["avatar.report.preview.cleanup"]
        guard button.waitForExistence(timeout: 5), button.isHittable else {
            XCTFail("Nie można otworzyć sprzątania danych testowych")
            app.terminate()
            return
        }
        button.tap()
        XCTAssertTrue(item(app, "avatar.report.preview.cleaned").waitForExistence(timeout: 5))
        app.terminate()
    }
    func testActualProfilePhotoRequiresReasonAndConfirmationBeforeOneSubmissionAndAck() throws {
        let value = app()
        defer { cleanup(value) }
        try open(value)
        XCTAssertTrue(value.buttons["avatar.report.refresh"].exists)
        XCTAssertFalse(value.buttons["avatar.report.next"].isEnabled)
        try enter(value)
        try refreshDisplayedPhoto(value)
        try tap(value, "avatar.report.next")
        XCTAssertTrue(value.staticTexts["avatar.report.confirmation.reason"].waitForExistence(timeout: 5))
        attach(value, "photo-report-explicit-confirmation")
        try tap(value, "avatar.report.back")
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
        try tap(value, "avatar.report.next")
        try tap(value, "avatar.report.confirm")
        XCTAssertTrue(
            item(value, "avatar.report.resolved").waitForExistence(timeout: 10),
            String(value.debugDescription.prefix(6500)))
        attach(value, "photo-report-accepted")
        try tap(value, "avatar.report.ack")
        XCTAssertFalse(item(value, "avatar.report.pending").exists)
    }
    private func restart(_ value: XCUIApplication) {
        value.terminate()
        value.launch()
        XCTAssertTrue(item(value, "community.preview.banner").waitForExistence(timeout: 15))
    }
    private func openRecovery(_ value: XCUIApplication) throws {
        value.buttons["Ustawienia"].tap()
        try tap(value, "settings.avatarReport")
        XCTAssertTrue(item(value, "avatar.report.form").waitForExistence(timeout: 10))
    }
    private func submit(_ value: XCUIApplication) throws {
        try enter(value)
        try refreshDisplayedPhoto(value)
        try tap(value, "avatar.report.next")
        try tap(value, "avatar.report.confirm")
    }
    private func returnToMap(_ value: XCUIApplication) throws {
        value.navigationBars["Zgłoś zdjęcie"].buttons["Zamknij"].tap()
        value.navigationBars["Ustawienia"].buttons["Gotowe"].tap()
        XCTAssertTrue(item(value, "community.preview.banner").waitForExistence(timeout: 5))
    }
    func testLostSubmissionACKRestartsAndRecoversFromSettingsWithoutNewPhotoOrSecondSubmission() throws {
        let value = app("avatar-report-lost")
        defer { cleanup(value) }
        try open(value)
        try submit(value)
        XCTAssertTrue(item(value, "avatar.report.error").waitForExistence(timeout: 10))
        restart(value)
        try openRecovery(value)
        XCTAssertTrue(item(value, "avatar.report.pending").waitForExistence(timeout: 10))
        XCTAssertFalse(item(value, "avatar.report.reason").exists)
        XCTAssertFalse(item(value, "avatar.report.photo").exists)
        try tap(value, "avatar.report.recover")
        XCTAssertTrue(item(value, "avatar.report.resolved").waitForExistence(timeout: 10))
        attach(value, "photo-report-recovered-after-process-restart")
        try tap(value, "avatar.report.ack")
        XCTAssertTrue(item(value, "avatar.report.empty").waitForExistence(timeout: 5))
        try returnToMap(value)
        XCTAssertEqual(item(value, "avatar.report.preview.submits").label, "Wysyłki: 1")
    }
    func testLostCancellationACKRestartsAsCancellingAndReadOnlyRecoveryConfirmsSameFence() throws {
        let value = app("avatar-report-cancel-lost")
        defer { cleanup(value) }
        try open(value)
        try submit(value)
        XCTAssertTrue(item(value, "avatar.report.error").waitForExistence(timeout: 10))
        try tap(value, "avatar.report.reconnect")
        try tap(value, "avatar.report.cancel")
        try tap(value, "avatar.report.confirmCancel")
        XCTAssertTrue(item(value, "avatar.report.error").waitForExistence(timeout: 10))
        restart(value)
        try openRecovery(value)
        let pending = item(value, "avatar.report.pending")
        XCTAssertTrue(pending.waitForExistence(timeout: 10))
        XCTAssertTrue(pending.label.contains("Anulowanie"))
        XCTAssertFalse(value.buttons["avatar.report.ack"].exists)
        try tap(value, "avatar.report.recover")
        let result = item(value, "avatar.report.resolved")
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertEqual(result.label, "Próba została anulowana.")
        attach(value, "photo-report-cancelled-after-process-restart")
        try tap(value, "avatar.report.ack")
        try returnToMap(value)
        XCTAssertEqual(item(value, "avatar.report.preview.submits").label, "Wysyłki: 1")
        XCTAssertEqual(item(value, "avatar.report.preview.cancels").label, "Anulowania: 1")
    }
    func testUnknownResultStaysPendingUntilUserExplicitlyConfirmsCancellation() throws {
        let value = app("avatar-report-unknown")
        defer { cleanup(value) }
        try open(value)
        try submit(value)
        XCTAssertTrue(item(value, "avatar.report.error").waitForExistence(timeout: 10))
        try tap(value, "avatar.report.reconnect")
        try tap(value, "avatar.report.recover")
        XCTAssertTrue(item(value, "avatar.report.pending").waitForExistence(timeout: 10))
        XCTAssertFalse(value.buttons["avatar.report.ack"].exists)
        try tap(value, "avatar.report.cancel")
        attach(value, "photo-report-explicit-cancellation")
        try tap(value, "avatar.report.back")
        XCTAssertTrue(item(value, "avatar.report.pending").exists)
        try tap(value, "avatar.report.cancel")
        try tap(value, "avatar.report.confirmCancel")
        let result = item(value, "avatar.report.resolved")
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertEqual(result.label, "Próba została anulowana.")
    }
    func testExpiredPhotoPreservesReasonAndExplicitFreshReadRequiresNewDisplayBeforeConfirmation() throws {
        let value = app()
        defer { cleanup(value) }
        try open(value)
        try enter(value)
        value.swipeDown()
        XCTAssertTrue(item(value, "avatar.report.expired").waitForExistence(timeout: 36))
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
        XCTAssertTrue(reveal(value, "avatar.report.next").isEnabled)
        try tap(value, "avatar.report.refresh")
        XCTAssertTrue(item(value, "avatar.report.photo").waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: value.buttons["avatar.report.next"])
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
        attach(value, "photo-report-draft-after-fresh-protected-read")
        try tap(value, "avatar.report.next")
        XCTAssertTrue(item(value, "avatar.report.confirmation.reason").waitForExistence(timeout: 5))
    }
    func testExpiredFormFetchesFreshConfirmationAndExpiredConfirmationKeepsReasonAndBack() throws {
        let value = app()
        defer { cleanup(value) }
        try open(value)
        try enter(value)
        _ = reveal(value, "avatar.report.refresh")
        XCTAssertTrue(item(value, "avatar.report.expired").waitForExistence(timeout: 36))
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
        // Next performs a protected read even after the old preview expires; it sends no report.
        try tap(value, "avatar.report.next")
        XCTAssertTrue(item(value, "avatar.report.confirmation.reason").waitForExistence(timeout: 5))
        XCTAssertTrue(item(value, "avatar.report.photo").waitForExistence(timeout: 5))
        XCTAssertTrue(item(value, "avatar.report.confirmation.expired").waitForExistence(timeout: 36))
        XCTAssertTrue(item(value, "avatar.report.confirmation.reason").exists)
        XCTAssertFalse(item(value, "avatar.report.photo").exists)
        XCTAssertFalse(value.buttons["avatar.report.confirm"].isEnabled)
        attach(value, "photo-report-expired-confirmation-keeps-draft-and-back")
        try tap(value, "avatar.report.back")
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
        value.navigationBars["Zgłoś zdjęcie"].buttons["Zamknij"].tap()
        value.navigationBars["Profil"].buttons["Zamknij"].tap()
        XCTAssertTrue(item(value, "community.preview.banner").waitForExistence(timeout: 5))
        XCTAssertEqual(item(value, "avatar.report.preview.submits").label, "Wysyłki: 0")
    }
    func testLargestAccessibilityTextCanReachExplicitConfirmationAndCloseWithoutSubmitting() throws {
        let value = app(large: true)
        defer { cleanup(value) }
        try open(value)
        try enter(value)
        try refreshDisplayedPhoto(value)
        try tap(value, "avatar.report.next")
        XCTAssertTrue(reveal(value, "avatar.report.confirmation.reason").exists)
        attach(value, "photo-report-largest-accessibility-text")
        try tap(value, "avatar.report.back")
        XCTAssertEqual(reveal(value, "avatar.report.reason").value as? String, "Nieodpowiednie zdjęcie")
    }
    func testBackgroundRemovesPhotoReasonAndConfirmationFromOldDomain() throws {
        let value = app()
        defer { cleanup(value) }
        try open(value)
        try enter(value)
        try refreshDisplayedPhoto(value)
        try tap(value, "avatar.report.next")
        XCTAssertTrue(item(value, "avatar.report.confirmation.reason").waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        value.activate()
        XCTAssertTrue(item(value, "community.preview.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(item(value, "avatar.report.photo").exists)
        XCTAssertFalse(item(value, "avatar.report.reason").exists)
        XCTAssertFalse(value.buttons["avatar.report.confirm"].exists)
    }

}
