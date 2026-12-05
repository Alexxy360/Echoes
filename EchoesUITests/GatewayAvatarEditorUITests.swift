import UIKit
import XCTest

/// Real editor/file preparation/journal/controller; synthetic identity and backend only.
@MainActor final class GatewayAvatarEditorUITests: XCTestCase {
    private var launchedAt: TimeInterval = 0
    private var currentApplication: XCUIApplication?
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func application(_ mode: String = "avatar-owner", large: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        currentApplication = app
        app.launchEnvironment["ECHOES_GATEWAY_COMMUNITY_UI_PREVIEW"] = mode
        if large {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        launchedAt = ProcessInfo.processInfo.systemUptime
        app.launch()
        XCTAssertTrue(element(app, "community.preview.banner").waitForExistence(timeout: 15))
        return app
    }
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // These journeys upload, expire, discard and choose again at AX XXXL.
        // CI156 reached the second choice at 166s; keep their full sequence intact.
        let extendedJourneys = [
            "testExpiredSelectionRemainsRecoverableAtLargestAccessibilityTextSize",
            "testNewChoiceAfterExpiryCanUploadWithFreshConsentAtLargestAccessibilityTextSize",
        ]
        executionTimeAllowance = extendedJourneys.contains { name.contains($0) } ? 240 : 180
        print("Avatar editor test allowance: \(executionTimeAllowance)s; \(name)")
    }
    override func tearDown() {
        // XCTest has already recorded a failed assertion and its attachments. Close the
        // process for the next case without suppressing that failure or restarting it.
        if let app = currentApplication, app.state != .notRunning {
            // End completed fixtures before the next case's launch. Backgrounding closes
            // their view domains; explicit process-restart assertions stay in each test.
            XCUIDevice.shared.press(.home)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        currentApplication = nil
        super.tearDown()
    }
    private struct Layout {
        let bounds: CGRect
        let navigationBottom: CGFloat
        let frames: [String: CGRect]
        func viewport(fixed: Bool) -> CGRect {
            let bottom =
                fixed
                ? bounds.maxY - 20
                : min(bounds.maxY - 20, (frames["avatar.editor.fixedActions"]?.minY ?? bounds.maxY) - 8)
            return CGRect(
                x: bounds.minX + 20, y: navigationBottom + 8, width: bounds.width - 40,
                height: max(0, bottom - navigationBottom - 8))
        }
    }
    private func layout(_ app: XCUIApplication) throws -> Layout {
        let root = try app.snapshot()
        var pending: [any XCUIElementSnapshot] = [root]
        var frames: [String: CGRect] = [:]
        var navigationBottom: CGFloat?
        while let node = pending.popLast() {
            if frames[node.identifier] == nil, !node.identifier.isEmpty, !node.frame.isEmpty {
                frames[node.identifier] = node.frame
            }
            if node.elementType == .navigationBar,
                node.frame.height > 0, node.frame.intersects(root.frame)
            {
                // A presented editor can retain the map's navigation bar in the tree.
                // Keep content below every visible bar, including the foreground sheet.
                navigationBottom = max(navigationBottom ?? root.frame.minY, node.frame.maxY)
            }
            pending.append(contentsOf: node.children.reversed())
        }
        return Layout(
            bounds: root.frame, navigationBottom: navigationBottom ?? root.frame.minY + 142,
            frames: frames)
    }
    private func visibleElement(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let target = element(app, id)
        let fixed = id == "avatar.editor.confirm" || id == "avatar.editor.confirmCancel"
        var detail = "No current hierarchy"
        for _ in 0..<16 {
            guard let current = try? layout(app) else { break }
            let area = current.viewport(fixed: fixed)
            let frame = current.frames[id]
            detail = "frame=\(String(describing: frame)); viewport=\(area)"
            if let frame, frame.width > 0, frame.height > 0,
                frame.minY >= area.minY, frame.maxY <= area.maxY,
                id == "avatar.editor.status" || id == "avatar.editor.approvedImage" || target.isHittable
            {
                return target
            }
            if fixed || area.height <= 60 { break }
            let up: Bool
            if let frame {
                up = frame.midY > area.midY
            } else if id == "avatar.editor.status" {
                up = false
            } else {
                // Match actual section order. The existing image precedes its fetch button;
                // fixed confirmation actions never describe scroll position.
                let order =
                    id.hasPrefix("settings.")
                    ? [
                        "settings.name", "settings.saveName", "settings.currentName", "settings.avatar",
                        "settings.avatarReport", "settings.native.privacy", "settings.native.account",
                    ]
                    : [
                        "avatar.editor.status", "avatar.editor.sample", "avatar.editor.consent",
                        "avatar.editor.submit", "avatar.editor.approvedImage",
                        "avatar.editor.loadApprovedPreview",
                        "avatar.editor.refresh", "avatar.editor.recover", "avatar.editor.retry",
                        "avatar.editor.publish", "avatar.editor.clear", "avatar.editor.discard",
                    ]
                let overshot = order.drop(while: { $0 != id }).dropFirst().contains {
                    current.frames[$0]?.intersects(area) == true
                }
                up = !overshot
            }
            scroll(app, in: area, up: up, toward: frame)
        }
        attach(app, "unreachable-" + id)
        XCTFail("Element not visible: " + id + "; " + detail + "; " + failureState(app))
        return target
    }
    private func visibleButton(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        visibleElement(app, id)
    }
    private func tap(_ app: XCUIApplication, _ id: String) { visibleButton(app, id).tap() }
    private func open(_ app: XCUIApplication) {
        app.buttons["Ustawienia"].tap()
        tap(app, "settings.avatar")
        XCTAssertTrue(element(app, "avatar.editor.previewNotice").waitForExistence(timeout: 10))
        let sample = visibleElement(app, "avatar.editor.sample")
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: sample)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }
    private func choose(_ app: XCUIApplication) {
        tap(app, "avatar.editor.sample")
        XCTAssertTrue(visibleElement(app, "avatar.editor.consent").exists)
    }
    private func acceptAndSend(_ app: XCUIApplication) {
        acceptConsent(app)
        tap(app, "avatar.editor.submit")
    }
    private func status(_ app: XCUIApplication, contains: String) {
        let value = visibleElement(app, "avatar.editor.status")
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", contains), object: value)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, failureState(app))
    }
    private func scroll(_ app: XCUIApplication, in area: CGRect, up: Bool, toward frame: CGRect? = nil) {
        guard area.height > 60 else {
            XCTFail("No visible editor viewport")
            return
        }
        let distance: CGFloat
        if let frame {
            distance = min(area.height * 0.4, max(60, abs(frame.midY - area.midY) * 0.7))
        } else {
            // Overlap successive viewports so tall accessibility rows cannot be skipped.
            // A shorter downward gesture also avoids dragging a sheet past its scroll edge.
            distance = area.height * 0.4
        }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let high = area.midY - distance / 2
        let low = area.midY + distance / 2
        origin.withOffset(.init(dx: area.midX, dy: up ? low : high)).press(
            forDuration: 0.03, thenDragTo: origin.withOffset(.init(dx: area.midX, dy: up ? high : low)),
            withVelocity: .default, thenHoldForDuration: 0.2)
    }
    private func acceptConsent(_ app: XCUIApplication) {
        _ = visibleElement(app, "avatar.editor.consent")
        let consent = app.switches.matching(identifier: "avatar.editor.consent").firstMatch
        guard let control = try? consent.snapshot() else {
            XCTFail("Consent switch is unavailable; " + failureState(app))
            return
        }
        XCTAssertFalse(control.label.isEmpty)
        XCTAssertTrue(control.isEnabled)
        XCTAssertEqual(control.value as? String, "0")
        XCTAssertGreaterThan(control.frame.width, 0)
        // CI157 recorded e0 after a press: no binding callback. Exercise the native
        // switch with one horizontal thumb gesture, independent of the Form's tap routing.
        consent.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.5)).press(
            forDuration: 0.1,
            thenDragTo: consent.coordinate(withNormalizedOffset: .init(dx: 0.75, dy: 0.5)),
            withVelocity: .slow, thenHoldForDuration: 0.1)
        let accepted = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "1"), object: consent)
        let outcome = XCTWaiter.wait(for: [accepted], timeout: 5)
        let originalState = failureState(app)
        var trace = ""
        if outcome != .completed {
            attach(app, "consent-not-accepted-before-inspection")
            trace = "; consentEvents=" + inspectConsentEvents(app)
        }
        // Inspect only after freezing the failed outcome. Never retry the input or
        // let the diagnostic alert's redraw change the original assertion result.
        XCTAssertEqual(outcome, .completed, originalState + trace)
    }
    private func inspectConsentEvents(_ app: XCUIApplication) -> String {
        let inspect = app.buttons["avatar.editor.consent.inspect"]
        guard inspect.waitForExistence(timeout: 2), inspect.isHittable else {
            return "inspection-unavailable"
        }
        inspect.tap()
        let alert = app.alerts["Zdarzenia zgody"]
        guard alert.waitForExistence(timeout: 2) else { return "inspection-alert-unavailable" }
        // The native alert does not retain SwiftUI Text's accessibility identifier.
        let labels = alert.staticTexts.allElementsBoundByIndex.map(\.label)
        let value =
            labels.first {
                $0 == "e0"
                    || $0.range(
                        of: #"^e[0-9]+r[01]a[01]c[01]b[01]s[01]"#, options: .regularExpression) != nil
            } ?? "inspection-events-unavailable"
        print("Avatar consent events: " + value)
        let close = alert.buttons["Zamknij"]
        if close.exists, close.isHittable { close.tap() }
        return value
    }
    private func closeEditor(_ app: XCUIApplication) {
        app.navigationBars["Twoje zdjęcie"].buttons["Gotowe"].tap()
    }
    private func previewAndPublish(_ app: XCUIApplication, cancelFirst: Bool = false) {
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        tap(app, "avatar.editor.loadApprovedPreview")
        displayApprovedImage(app)
        tap(app, "avatar.editor.publish")
        XCTAssertTrue(app.staticTexts["Opublikować to zdjęcie?"].waitForExistence(timeout: 5))
        displayApprovedImage(app, confirmation: true)
        attach(app, "owner-approved-image-publication-confirmation")
        if cancelFirst {
            app.buttons["avatar.editor.confirmCancel"].tap()
            status(app, contains: "zatwierdzone")
            XCTAssertFalse(element(app, "avatar.editor.pendingPublication").exists)
            // Reading status at AX XXXL can outlast the first preview. This is an explicit fetch.
            tap(app, "avatar.editor.loadApprovedPreview")
            displayApprovedImage(app)
            tap(app, "avatar.editor.publish")
            displayApprovedImage(app, confirmation: true)
        }
        tap(app, "avatar.editor.confirm")
    }
    private func displayApprovedImage(_ app: XCUIApplication, confirmation: Bool = false) {
        let content = element(app, confirmation ? "avatar.editor.confirmationContent" : "avatar.editor.form")
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars[confirmation ? "Potwierdzenie" : "Twoje zdjęcie"].exists)
        _ = visibleElement(app, "avatar.editor.approvedImage")
    }
    private func failureState(_ app: XCUIApplication) -> String {
        UIFailureContext.describe(
            app, since: launchedAt,
            ids: [
                "avatar.editor.form", "avatar.editor.consent",
                "avatar.editor.fixedActions",
                "avatar.editor.status", "avatar.editor.error", "avatar.editor.approvedPreviewUnavailable",
                "avatar.editor.approvedImage", "avatar.editor.confirmationContent", "avatar.editor.confirm",
                "avatar.editor.loadApprovedPreview", "avatar.editor.publish",
                "avatar.editor.pendingPublication",
            ])
    }
    private func attach(_ app: XCUIApplication, _ name: String) {
        let value = XCTAttachment(screenshot: app.screenshot())
        value.name = name
        value.lifetime = .keepAlways
        add(value)
    }
    func testSelectionRequiresExplicitConsentAndDoesNotAutomaticallyPublish() {
        let app = application()
        open(app)
        choose(app)
        XCTAssertFalse(visibleButton(app, "avatar.editor.submit").isEnabled)
        XCTAssertEqual(app.switches["avatar.editor.consent"].value as? String, "0")
        attach(app, "owner-photo-consent-before-upload")
        acceptAndSend(app)
        status(app, contains: "czeka na sprawdzenie")
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        attach(app, "owner-photo-pending-review")
        // Validate the diagnostic only after this complete journey's assertions.
        XCTAssertEqual(inspectConsentEvents(app), "e1r1a1c1b0s1")
    }
    func testExpiredSelectionCanBeForgottenWithoutRetransmissionAndAllowsANewChoice() {
        let app = application("avatar-owner-expired")
        forgetExpiredSelection(app)
        choose(app)
        XCTAssertFalse(visibleButton(app, "avatar.editor.submit").isEnabled)
        acceptAndSend(app)
        status(app, contains: "czeka na sprawdzenie")
        attach(app, "owner-photo-expired-new-selection")
    }
    func testExpiredSelectionRemainsRecoverableAtLargestAccessibilityTextSize() {
        let app = application("avatar-owner-expired", large: true)
        forgetExpiredSelection(app)
        choose(app)
        XCTAssertFalse(visibleButton(app, "avatar.editor.submit").isEnabled)
        attach(app, "owner-photo-expired-new-selection-needs-consent")
    }
    func testNewChoiceAfterExpiryCanUploadWithFreshConsentAtLargestAccessibilityTextSize() {
        let app = application("avatar-owner-expired", large: true)
        forgetExpiredSelection(app)
        choose(app)
        // acceptAndSend checks the new toggle is off before explicitly accepting it.
        acceptAndSend(app)
        status(app, contains: "czeka na sprawdzenie")
        attach(app, "owner-photo-expired-new-selection-after-fresh-consent")
    }
    private func forgetExpiredSelection(_ app: XCUIApplication) {
        open(app)
        choose(app)
        acceptAndSend(app)
        status(app, contains: "czeka na sprawdzenie")
        tap(app, "avatar.editor.refresh")
        status(app, contains: "wygasł")
        XCTAssertFalse(app.buttons["avatar.editor.retry"].exists)
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        XCTAssertFalse(visibleButton(app, "avatar.editor.recover").isEnabled)
        attach(app, "owner-photo-expired-before-forget")
        tap(app, "avatar.editor.discard")
        XCTAssertTrue(app.staticTexts["Zapomnieć tę próbę na urządzeniu?"].waitForExistence(timeout: 5))
        tap(app, "avatar.editor.confirm")
        status(app, contains: "Możesz wybrać nowe")
    }
    func testApprovedPhotoStillRequiresPublishAndClearRequiresConfirmation() {
        let app = application("avatar-owner-approved")
        open(app)
        choose(app)
        acceptAndSend(app)
        status(app, contains: "zatwierdzone")
        previewAndPublish(app)
        status(app, contains: "jest opublikowane")
        let published = element(app, "community.avatar.ownerEditor")
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Wczytane"), object: published)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        attach(app, "owner-photo-published")
        tap(app, "avatar.editor.clear")
        XCTAssertTrue(app.staticTexts["Wycofać zdjęcie i zgodę?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["avatar.editor.confirmCancel"].waitForExistence(timeout: 5))
        app.buttons["avatar.editor.confirmCancel"].tap()
        status(app, contains: "jest opublikowane")
        tap(app, "avatar.editor.clear")
        let confirm = app.buttons["avatar.editor.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        status(app, contains: "Brak opublikowanego")
        attach(app, "owner-photo-withdrawn")
    }
    func testLostPublicationReplyKeepsMetadataAndRecoversWithoutBlindPublishOrDiscard() {
        let app = application("avatar-owner-publish-lost")
        open(app)
        choose(app)
        acceptAndSend(app)
        status(app, contains: "zatwierdzone")
        previewAndPublish(app)
        status(app, contains: "Sprawdź aktualny stan")
        XCTAssertTrue(element(app, "avatar.editor.pendingPublication").waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        XCTAssertFalse(app.buttons["avatar.editor.discard"].exists)
        XCTAssertFalse(app.buttons["avatar.editor.retry"].exists)
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        attach(app, "owner-photo-publication-unknown-metadata")
        tap(app, "avatar.editor.recover")
        status(app, contains: "jest opublikowane")
        XCTAssertFalse(element(app, "avatar.editor.pendingPublication").exists)
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Wczytane"),
            object: element(app, "community.avatar.ownerEditor"))
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        attach(app, "owner-photo-publication-metadata-recovered")
    }
    func testClosingDraftDropsItsPreviewAndConsentOnReopen() {
        let app = application()
        open(app)
        choose(app)
        acceptConsent(app)
        closeEditor(app)
        tap(app, "settings.avatar")
        XCTAssertTrue(element(app, "avatar.editor.previewNotice").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        XCTAssertFalse(app.switches["avatar.editor.consent"].exists)
        choose(app)
        XCTAssertEqual(app.switches["avatar.editor.consent"].value as? String, "0")
        XCTAssertFalse(visibleButton(app, "avatar.editor.submit").isEnabled)
    }
    func testLostReplyIsRecoveredAfterReopeningEditorWithoutRechoosingPhoto() {
        let app = application("avatar-owner-lost")
        open(app)
        choose(app)
        acceptAndSend(app)
        XCTAssertTrue(element(app, "avatar.editor.error").waitForExistence(timeout: 10))
        closeEditor(app)
        tap(app, "settings.avatar")
        status(app, contains: "czeka na sprawdzenie")
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        XCTAssertFalse(app.switches["avatar.editor.consent"].exists)
        tap(app, "avatar.editor.recover")
        status(app, contains: "czeka na sprawdzenie")
        attach(app, "owner-photo-recovered-same-attempt")
    }
    func testBackgroundDropsUnsentPreviewAndClosesItsDomain() {
        let app = application()
        open(app)
        choose(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(element(app, "community.preview.closed").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        app.buttons["Otwórz nową sesję testową"].tap()
        open(app)
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        XCTAssertFalse(app.switches["avatar.editor.consent"].exists)
        attach(app, "owner-photo-after-background")
    }
    func testPublishedOwnPhotoReloadsWithoutLocationOrAnUnsentDraft() {
        let app = application("avatar-owner-no-location")
        open(app)
        choose(app)
        acceptAndSend(app)
        status(app, contains: "zatwierdzone")
        previewAndPublish(app)
        status(app, contains: "jest opublikowane")
        closeEditor(app)
        tap(app, "settings.avatar")
        status(app, contains: "jest opublikowane")
        let image = element(app, "community.avatar.ownerEditor")
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "Wczytane"), object: image)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        attach(app, "owner-published-without-location")
        tap(app, "avatar.editor.clear")
        app.buttons["avatar.editor.confirm"].tap()
        status(app, contains: "Brak opublikowanego")
        XCTAssertFalse(image.exists)
        attach(app, "owner-withdrawn-without-location")
    }
    func testSystemPhotoPickerCanBeCancelledWithoutUploadingOrClosingTheEditor() {
        let app = application()
        open(app)
        tap(app, "avatar.editor.choose")
        let english = app.buttons["Cancel"]
        let polish = app.buttons["Anuluj"]
        XCTAssertTrue(english.waitForExistence(timeout: 10) || polish.waitForExistence(timeout: 3))
        if english.exists { english.tap() } else { polish.tap() }
        XCTAssertTrue(element(app, "avatar.editor.previewNotice").waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["avatar.editor.consent"].exists)
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
    }
    func testExistingApprovedPhotoNeedsCurrentPreviewAndSeparateConfirmationWithoutUpload() {
        let app = application("avatar-owner-existing-approved")
        open(app)
        status(app, contains: "zatwierdzone")
        XCTAssertFalse(element(app, "avatar.editor.preview").exists)
        XCTAssertFalse(app.switches["avatar.editor.consent"].exists)
        XCTAssertFalse(app.buttons["avatar.editor.recover"].exists)
        attach(app, "owner-existing-approved-without-journal")
        previewAndPublish(app, cancelFirst: true)
        status(app, contains: "jest opublikowane")
        attach(app, "owner-existing-photo-explicitly-published")
    }
    func testExistingPendingPhotoCannotPreviewOrPublishWithoutUploadJournal() {
        let app = application("avatar-owner-existing-pending")
        open(app)
        status(app, contains: "czeka na sprawdzenie")
        XCTAssertFalse(app.buttons["avatar.editor.loadApprovedPreview"].exists)
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        XCTAssertFalse(element(app, "avatar.editor.approvedImage").exists)
        attach(app, "owner-existing-pending-not-publishable")
    }
    func testApprovedImageExpiresInConfirmationAndRequiresNewExplicitPreview() {
        let app = application("avatar-owner-existing-approved")
        open(app)
        tap(app, "avatar.editor.loadApprovedPreview")
        displayApprovedImage(app)
        tap(app, "avatar.editor.publish")
        displayApprovedImage(app, confirmation: true)
        let confirm = app.buttons["avatar.editor.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5) && confirm.isEnabled)
        XCTAssertTrue(element(app, "avatar.editor.approvedPreviewUnavailable").waitForExistence(timeout: 35))
        XCTAssertFalse(confirm.isEnabled)
        XCTAssertFalse(element(app, "avatar.editor.approvedImage").exists)
        attach(app, "owner-publication-confirmation-expired")
        app.buttons["avatar.editor.confirmCancel"].tap()
        status(app, contains: "zatwierdzone")
        previewAndPublish(app)
        status(app, contains: "jest opublikowane")
    }
    func testExistingApprovedPublicationConfirmationSupportsLargestAccessibilityText() {
        let app = application("avatar-owner-existing-approved", large: true)
        open(app)
        previewAndPublish(app, cancelFirst: true)
        status(app, contains: "jest opublikowane")
        attach(app, "owner-existing-approved-published-largest-text")
    }
    func testBackgroundDropsApprovedPreviewAndReopenRequiresNewFetchAndDisplay() {
        let app = application("avatar-owner-existing-approved")
        open(app)
        tap(app, "avatar.editor.loadApprovedPreview")
        displayApprovedImage(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(element(app, "community.preview.closed").waitForExistence(timeout: 10))
        app.buttons["Otwórz nową sesję testową"].tap()
        open(app)
        status(app, contains: "zatwierdzone")
        XCTAssertFalse(element(app, "avatar.editor.approvedImage").exists)
        XCTAssertFalse(app.buttons["avatar.editor.publish"].exists)
        attach(app, "owner-approved-preview-after-background")
    }
    func testConsentAndSubmitAreReachableWithLargestAccessibilityText() {
        let app = application("avatar-owner", large: true)
        open(app)
        choose(app)
        XCTAssertFalse(visibleButton(app, "avatar.editor.submit").isEnabled)
        attach(app, "owner-photo-accessibility-consent")
        acceptAndSend(app)
        status(app, contains: "czeka na sprawdzenie")
        tap(app, "avatar.editor.clear")
        XCTAssertTrue(app.staticTexts["Wycofać zdjęcie i zgodę?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["avatar.editor.confirm"].isHittable)
        XCTAssertTrue(app.buttons["avatar.editor.confirmCancel"].isHittable)
        attach(app, "owner-photo-accessibility-clear")
        app.buttons["avatar.editor.confirm"].tap()
        status(app, contains: "Brak opublikowanego")
    }
}
