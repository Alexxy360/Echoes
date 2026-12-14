import XCTest

@MainActor
final class EchoesUITests: XCTestCase {
    private func application(onboarding: Bool = false, largeText: Bool = false, failSend: Bool = false)
        -> XCUIApplication
    {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_DEMO_MODE"] = "1"
        if onboarding { app.launchEnvironment["ECHOES_DEMO_ONBOARDING"] = "1" }
        if failSend { app.launchEnvironment["ECHOES_DEMO_FAIL_SEND"] = "1" }
        if largeText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        app.launch()
        return app
    }

    func testOrdinarySignInShowsWelcomeInsteadOfTechnicalAccountSections() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] = "sign-in"
        app.launch()
        // UIViewRepresentable exposes this identifier on its accessibility container.
        let signIn = app.descendants(matching: .any).matching(identifier: "gateway.auth.signIn").firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertTrue(signIn.isHittable)
        XCTAssertTrue(app.staticTexts["Usłysz swoją okolicę"].exists)
        XCTAssertFalse(app.staticTexts["Logowanie Apple"].exists)
        XCTAssertFalse(app.staticTexts["Okolica"].exists)
        XCTAssertFalse(app.staticTexts["Konto"].exists)
        XCTAssertFalse(app.buttons["gateway.auth.community"].exists)
        XCTAssertTrue(app.buttons["gateway.auth.deletion"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "ordinary-sign-in-welcome"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testStartupDoesNotSpeculativelyDisplayLoginOrConsent() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] = "loading"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["gateway.entry.loading"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["gateway.entry.progress"].exists)
        XCTAssertFalse(app.buttons["gateway.auth.signIn"].exists)
        XCTAssertFalse(app.buttons["onboarding.enter"].exists)
        XCTAssertFalse(app.staticTexts["Logowanie Apple"].exists)
        XCTAssertFalse(app.staticTexts["Okolica"].exists)
        XCTAssertFalse(app.staticTexts["Konto"].exists)
    }

    func testOnboardingEntersPrivatelyAndSettingsOpen() {
        let app = application(onboarding: true)
        let enter = app.buttons["onboarding.enter"]
        XCTAssertTrue(enter.waitForExistence(timeout: 10))
        enter.tap()
        assertCommunityMapReady(app)
        openAccountCategory(app, "visibility")
        let ghost = app.switches["account.ghost"]
        XCTAssertTrue(ghost.waitForExistence(timeout: 5))
        XCTAssertEqual(ghost.value as? String, "1")
        openAccountCategory(app, "profile")
        XCTAssertTrue(app.textFields["Pseudonim"].waitForExistence(timeout: 5))
        openAccountCategory(app, "privacy")
        let deleteButton = app.buttons["Usuń moje dane i konto"]
        for _ in 0..<4 where !deleteButton.exists { app.swipeUp() }
        XCTAssertTrue(deleteButton.exists)
        attach(app, name: "settings")
    }

    func testChatSendsDraftAndKeepsNewMessageVisible() {
        let app = application()
        openCommunityChat(app)
        let draft = app.descendants(matching: .any).matching(identifier: "chat.draft").firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.tap()
        draft.typeText("Wiadomość demonstracyjna")
        let send = app.buttons["chat.send"]
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(app.staticTexts["Wiadomość demonstracyjna"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(draft.value as? String, "Wiadomość demonstracyjna")
        attach(app, name: "chat")
    }

    func testLargeTextKeepsPrimaryNavigationUsable() {
        let app = application(largeText: true)
        assertCommunityMapReady(app)
        let window = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch
        XCTAssertLessThan(tabBar.frame.height, window.height * 0.45)
        for label in ["Dom", "Mapa", "Konto"] {
            let tab = communityTab(app, label)
            XCTAssertTrue(tab.isHittable)
            XCTAssertGreaterThanOrEqual(tab.frame.minX, window.minX)
            XCTAssertLessThanOrEqual(tab.frame.maxX, window.maxX + 1)
        }
        attach(app, name: "map-large-text")
        openAccountCategory(app, "visibility")
        XCTAssertTrue(app.switches["account.ghost"].waitForExistence(timeout: 5))
        openAccountCategory(app, "profile")
        XCTAssertTrue(app.textFields["settings.name"].waitForExistence(timeout: 5))
    }

    func testGatewayApplicationMissingConfigurationFailsClosedWithoutLegacyEntry() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_APPLICATION_UI_PREVIEW"] = "1"
        app.launchEnvironment["ECHOES_DEMO_MODE"] = "1"
        app.launch()
        XCTAssertTrue(
            app.staticTexts.matching(identifier: "gateway.auth.unconfigured").firstMatch.waitForExistence(
                timeout: 10))
        XCTAssertTrue(app.navigationBars["Echoes"].exists)
        XCTAssertTrue(app.staticTexts["Logowanie jest niedostępne w tej wersji aplikacji."].exists)
        XCTAssertFalse(app.buttons["gateway.auth.signIn"].exists)
        XCTAssertFalse(communityTab(app, "Dom").exists)
        XCTAssertFalse(
            app.staticTexts[
                "Ten test wymaga przygotowanej konfiguracji Development. Żadne dane logowania nie są teraz wysyłane."
            ].exists)
        attach(app, name: "account-application-unconfigured")
    }

    func testOrdinaryLaunchWithoutConfigurationShowsAccountUnavailable() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(
            app.staticTexts.matching(identifier: "gateway.auth.unconfigured").firstMatch.waitForExistence(
                timeout: 10))
        XCTAssertTrue(app.navigationBars["Echoes"].exists)
        XCTAssertFalse(app.buttons["gateway.auth.signIn"].exists)
        XCTAssertFalse(communityTab(app, "Dom").exists)
        XCTAssertFalse(app.buttons["onboarding.enter"].exists)
        attach(app, name: "ordinary-account-unconfigured")
    }

    func testDevelopmentAccountEntryKeepsItsInactiveTrialExplanation() {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOES_GATEWAY_AUTH_CHECK"] = "1"
        app.launch()
        XCTAssertTrue(
            app.staticTexts.matching(identifier: "gateway.auth.unconfigured").firstMatch.waitForExistence(
                timeout: 10))
        XCTAssertTrue(app.navigationBars["Logowanie — Development"].exists)
        XCTAssertTrue(
            app.staticTexts[
                "Ten test wymaga przygotowanej konfiguracji Development. Żadne dane logowania nie są teraz wysyłane."
            ].exists)
        XCTAssertFalse(app.buttons["gateway.auth.signIn"].exists)
        XCTAssertFalse(communityTab(app, "Dom").exists)
        attach(app, name: "account-development-unconfigured")
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSendErrorKeepsDraftAndShowsFeedbackInsideChat() {
        let app = application(failSend: true)
        openCommunityChat(app)
        let draft = app.descendants(matching: .any).matching(identifier: "chat.draft").firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        draft.tap()
        draft.typeText("Zachowaj szkic po błędzie")
        // Establish the complete input before testing whether a failed send preserves it.
        let completeDraft = XCTNSPredicateExpectation(
            predicate: NSPredicate { element, _ in
                // Match the final Swift assertion's canonical Unicode equality.
                // The Polish keyboard can expose the same text as decomposed scalars.
                (element as? XCUIElement)?.value as? String == "Zachowaj szkic po błędzie"
            }, object: draft)
        _ = XCTWaiter.wait(for: [completeDraft], timeout: 5)
        // A slow AX read can complete at the waiter's deadline. Gate Send on one fresh,
        // exact snapshot instead of failing after a timeout with already-complete input.
        let enteredDraft = draft.value as? String
        guard enteredDraft == "Zachowaj szkic po błędzie" else {
            let scalars = enteredDraft.map { $0.unicodeScalars.map { $0.value } }
            XCTFail(
                "Draft entry did not finish before Send; actual value: \(String(describing: enteredDraft)); scalars: \(String(describing: scalars))"
            )
            attach(app, name: "chat-incomplete-input-before-send")
            return
        }
        app.buttons["chat.send"].tap()
        XCTAssertTrue(
            app.staticTexts["Usługa jest chwilowo niedostępna. Spróbuj ponownie później."].waitForExistence(
                timeout: 5))
        XCTAssertEqual(draft.value as? String, "Zachowaj szkic po błędzie")
        XCTAssertTrue(app.buttons["chat.send"].isEnabled)
        attach(app, name: "chat-send-error")
    }
}
