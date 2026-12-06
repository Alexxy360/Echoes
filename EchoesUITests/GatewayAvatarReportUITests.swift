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
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // CI156 reached the second reason check at 179.88s after real expiry.
        // Preserve the full confirmation/expiry/back journey with its own limit.
        executionTimeAllowance =
            name.contains("testLargestAccessibilityTextCanReachExplicitConfirmationAndCloseWithoutSubmitting")
            ? 240 : 180
        print("Avatar report test allowance: \(executionTimeAllowance)s; \(name)")
    }
    private struct Layout {
        let bounds: CGRect
        let navigationBottom: CGFloat
        let frames: [String: CGRect]

        func viewport(fixed: Bool) -> CGRect {
            var bottom = bounds.maxY - 24
            if !fixed, let actions = frames["avatar.report.fixedActions"] {
                bottom = min(bottom, actions.minY - 8)
            }
            return CGRect(
                x: bounds.minX + 20, y: navigationBottom + 8, width: bounds.width - 40,
                height: max(0, bottom - navigationBottom - 8))
        }
    }
    private func layout(_ app: XCUIApplication) throws -> Layout {
        // Attribute reads must come from one hierarchy. Form may virtualize a row between
        // separate exists/frame queries, especially when an expiring image changes its height.
        let root = try app.snapshot()
        var pending: [any XCUIElementSnapshot] = [root]
        var frames: [String: CGRect] = [:]
        var navigationBottom: CGFloat?
        while let node = pending.popLast() {
            if frames[node.identifier] == nil, !node.identifier.isEmpty, !node.frame.isEmpty {
                frames[node.identifier] = node.frame
            }
            if navigationBottom == nil, node.elementType == .navigationBar,
                node.frame.height > 0, node.frame.intersects(root.frame)
            {
                navigationBottom = node.frame.maxY
            }
            pending.append(contentsOf: node.children.reversed())
        }
        return Layout(
            bounds: root.frame, navigationBottom: navigationBottom ?? root.frame.minY + 142,
            frames: frames)
    }
    private func scroll(
        _ app: XCUIApplication, in visible: CGRect, up: Bool, toward frame: CGRect? = nil
    ) {
        guard visible.height > 60 else { return }
        // Overlap successive viewports so a materialized row cannot be skipped completely.
        let distance = min(
            visible.height * 0.4,
            max(60, abs((frame?.midY ?? (up ? visible.maxY : visible.minY)) - visible.midY) * 0.7))
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let high = visible.midY - distance / 2
        let low = visible.midY + distance / 2
        origin.withOffset(CGVector(dx: visible.midX, dy: up ? low : high)).press(
            forDuration: 0.03,
            thenDragTo: origin.withOffset(CGVector(dx: visible.midX, dy: up ? high : low)),
            withVelocity: .slow, thenHoldForDuration: 0)
    }
    private func revealFailure(_ id: String, _ detail: String) {
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "photo-report-unreachable-" + id
        capture.lifetime = .keepAlways
        add(capture)
        XCTFail("Element nie został pokazany w widocznym obszarze: " + id + "; " + detail)
    }
    @discardableResult private func reveal(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let element = item(app, id)
        let fixed = ["avatar.report.back", "avatar.report.confirm", "avatar.report.confirmCancel"]
            .contains(id)
        let confirmation = id.hasPrefix("avatar.report.confirmation.") || fixed
        if confirmation,
            !item(app, "avatar.report.confirmationContent").waitForExistence(timeout: 10)
        {
            revealFailure(id, "Brak otwartego potwierdzenia")
            return element
        }
        var lastDetail = "Brak zrzutu hierarchii"
        for _ in 0..<9 {
            guard let current = try? layout(app) else {
                lastDetail = "Nie udało się odczytać bieżącej hierarchii"
                break
            }
            let visible = current.viewport(fixed: fixed)
            let frame = current.frames[id]
            lastDetail = "ramka=\(String(describing: frame)); obszar=\(visible)"
            if let frame, frame.height > 0, frame.minY >= visible.minY,
                frame.maxY <= visible.maxY,
                id == "avatar.report.photo" || element.isHittable
            {
                return element
            }
            // Fixed actions never indicate that a scrollable reason was passed. They remain
            // visible even while that reason is virtualized below the current viewport.
            if fixed || visible.height <= 60 { break }
            if confirmation, current.frames["avatar.report.confirmationContent"] == nil { break }
            let order =
                confirmation
                ? ["avatar.report.confirmation.expired", "avatar.report.confirmation.reason"]
                : [
                    "avatar.report.displayStatus", "avatar.report.photo", "avatar.report.expired",
                    "avatar.report.refresh", "avatar.report.reason", "avatar.report.next",
                ]
            let overshot = order.drop(while: { $0 != id }).dropFirst().contains { followingID in
                current.frames[followingID]?.intersects(visible) == true
            }
            scroll(
                app, in: visible, up: frame.map { $0.midY > visible.midY } ?? !overshot,
                toward: frame)
        }
        revealFailure(id, lastDetail)
        return element
    }
    @discardableResult private func revealConfirmationMaterial(_ app: XCUIApplication) -> String? {
        // At the largest text size the expiry paragraph may exceed one viewport. Bring its
        // beginning into view; the reason is checked separately in its own visible viewport.
        for _ in 0..<9 {
            guard let current = try? layout(app),
                current.frames["avatar.report.confirmationContent"] != nil
            else { break }
            let visible = current.viewport(fixed: false)
            let id =
                current.frames["avatar.report.confirmation.expired"] != nil
                ? "avatar.report.confirmation.expired" : "avatar.report.photo"
            let frame = current.frames[id]
            if let frame, frame.minY >= visible.minY, frame.minY < visible.maxY - 40,
                id == "avatar.report.confirmation.expired" || frame.maxY <= visible.maxY
            {
                return id
            }
            guard visible.height > 60 else { break }
            // Direction and distance must aim at the same part of a tall expiry notice.
            // Its centre can be far below the viewport even when the first line is above it;
            // mixing those targets oscillates past the beginning on every gesture.
            let target = frame.map {
                id == "avatar.report.confirmation.expired"
                    ? CGRect(x: $0.minX, y: $0.minY, width: $0.width, height: min(64, $0.height)) : $0
            }
            let up = target.map { $0.midY > visible.midY } ?? false
            scroll(app, in: visible, up: up, toward: target)
        }
        revealFailure("avatar.report.confirmation.material", "Nie widać zdjęcia lub komunikatu wygaśnięcia")
        return nil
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
        // Refresh can replace the expiry paragraph with an image above the current
        // scroll position. Materialize that Form row and show its pixels before ACK.
        let photo = reveal(app, "avatar.report.photo")
        XCTAssertTrue(
            photo.waitForExistence(timeout: 12),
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
        // A failed case is already negative. Preserve its synthetic evidence instead of
        // obscuring it with a second UI flow against a timed-out or unresponsive process.
        guard (testRun?.failureCount ?? 0) == 0 else { return }
        XCTAssertEqual(app.state, .runningForeground)
        // Cleanup is not a restart scenario. Dismiss only the fixture's current sheets,
        // then erase its exact synthetic journal through the existing fixture action.
        for title in ["Potwierdzenie", "Zgłoś zdjęcie", "Profil", "Ustawienia"] {
            let navigation = app.navigationBars[title]
            if navigation.exists {
                let button = navigation.buttons[title == "Ustawienia" ? "Gotowe" : "Zamknij"]
                if button.exists {
                    button.tap()
                    XCTAssertTrue(navigation.waitForNonExistence(timeout: 5))
                }
            }
        }
        app.buttons["community.preview.actions"].tap()
        let button = app.buttons["avatar.report.preview.cleanup"]
        guard button.waitForExistence(timeout: 5), button.isHittable else {
            XCTFail("Nie można otworzyć sprzątania danych testowych")
            return
        }
        button.tap()
        XCTAssertTrue(item(app, "avatar.report.preview.cleaned").waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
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
        XCTAssertEqual(
            reveal(value, "avatar.report.confirmation.reason").label, "Nieodpowiednie zdjęcie")
        attach(value, "photo-report-largest-accessibility-text")
        let material = revealConfirmationMaterial(value)
        if material == "avatar.report.photo" {
            XCTAssertTrue(item(value, "avatar.report.photo").waitForNonExistence(timeout: 36))
        }
        _ = revealConfirmationMaterial(value)
        XCTAssertTrue(item(value, "avatar.report.confirmation.expired").exists)
        XCTAssertFalse(item(value, "avatar.report.photo").exists)
        XCTAssertFalse(value.buttons["avatar.report.confirm"].isEnabled)
        XCTAssertEqual(
            reveal(value, "avatar.report.confirmation.reason").label, "Nieodpowiednie zdjęcie")
        attach(value, "photo-report-largest-expired-confirmation-keeps-reason")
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
