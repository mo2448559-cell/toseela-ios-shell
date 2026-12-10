import XCTest

final class CustomerFlow: XCTestCase {
    override func setUp() { super.setUp(); continueAfterFailure = false }

    @MainActor private func button(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.buttons.matching(identifier: identifier).firstMatch
    }

    @MainActor func testDismissAnnouncementAndKeepItDismissed() {
        let app = XCUIApplication()
        app.launchArguments = ["-demoAnnouncement", "1", "-demoAnnouncementID", String(Int.random(in: 100_000_000...999_999_999))]
        app.launch()
        let dismiss = button(app, "إغلاق الإعلان")
        XCTAssertTrue(dismiss.waitForExistence(timeout: 30))
        dismiss.tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: dismiss)
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 4), .completed)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "أهلاً")).firstMatch.waitForExistence(timeout: 20))
        XCTAssertFalse(dismiss.exists)
    }

    @MainActor func testCustomerSignInAndOrderQuote() throws {
        // Injected only by an approved CI test environment. Never commit credentials.
        guard let password = ProcessInfo.processInfo.environment["TOSEELA_TEST_CUSTOMER_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("No test-only credential supplied")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-startStore", "أسواق الندى", "-addDemo", "1", "-showCart", "1", "-showForm", "1"]
        app.launch()
        let proceed = button(app, "checkoutContinue")
        XCTAssertTrue(proceed.waitForExistence(timeout: 60))
        proceed.tap()
        let phone = app.textFields["customerPhone"]
        XCTAssertTrue(phone.waitForExistence(timeout: 20))
        phone.tap(); phone.typeText("0599900002")
        let pass = app.secureTextFields["customerPassword"]
        pass.tap(); pass.typeText(password)
        let login = button(app, "customerSignIn")
        XCTAssertTrue(login.exists)
        if !login.isHittable { app.swipeUp() }
        login.tap()
        let confirm = button(app, "confirmCustomerOrder")
        XCTAssertTrue(confirm.waitForExistence(timeout: 30))
        let priced = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: confirm)
        XCTAssertEqual(XCTWaiter.wait(for: [priced], timeout: 30), .completed)
        // Deliberately stop before placing a live-backend order in automated CI.
    }
}
