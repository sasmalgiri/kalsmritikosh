//
//  KalsmritikoshUITests.swift
//  KalsmritikoshUITests
//
//  Track C (owner 2026-12-06: "a thorough automated UI check … do it in this version"). The real app, driven as a
//  person drives it, on a DISPOSABLE ledger and folder (`--acceptance-case`) with the owner's preferences saved and put
//  back (`--ui-test`, UITestIsolation) and a simulated AI plan that sends nothing (`--ui-walk-simulated-plan`). Each
//  step keeps a screenshot. Needs an unlocked screen and the test runner allowed under Privacy & Security ▸
//  Accessibility; it is not run on hosted CI.
//

import XCTest

final class KalsmritikoshUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The app built with these tests (beside the test runner in the build products), never another copy on this Mac.
    private var builtApp: URL {
        var url = Bundle(for: Self.self).bundleURL   // …/KalsmritikoshUITests-Runner.app/Contents/PlugIns/KalsmritikoshUITests.xctest
        while url.pathExtension != "app" && url.path != "/" { url.deleteLastPathComponent() }
        return url.deletingLastPathComponent().appendingPathComponent("Kalsmritikosh.app")
    }

    private func launch(plan: String? = nil) -> XCUIApplication {
        let app = XCUIApplication(url: builtApp)
        // A copy left running by an earlier test or run is closed first: the runner otherwise inspects that old window
        // (run 2026-12-07 19:20 read a 19:06 instance still showing its error).
        if app.state != .notRunning { app.terminate() }
        app.launchArguments = ["--ui-test", "--acceptance-case"] + (plan.map { ["--ui-walk-simulated-plan=\($0)"] } ?? [])
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 30), "the window opens")
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// Dismiss whatever first-run sheet is up (introduction, focus picker) so the walk reaches the window.
    private func dismissSheets(_ app: XCUIApplication) {
        for _ in 0..<3 {
            guard app.sheets.firstMatch.waitForExistence(timeout: 2) else { return }
            app.typeKey(.escape, modifierFlags: [])
        }
    }

    // MARK: L1 — the first 15 minutes

    @MainActor
    func testFirstLaunchShowsValueBeforeThePlans() throws {
        let app = launch()
        shot(app, "01 first launch")
        XCTAssertFalse(app.otherElements["purchase.screen"].exists, "no whole-window paywall at first launch")
        dismissSheets(app)
        XCTAssertTrue(app.descendants(matching: .any)["purchase.strip"].waitForExistence(timeout: 10), "the gentle plans strip")
        shot(app, "02 window with the plans strip")
    }

    // MARK: Every area opens

    @MainActor
    func testEveryAreaOpens() throws {
        let app = launch()
        dismissSheets(app)
        for (key, name) in [("1", "Cases"), ("2", "Evidence"), ("3", "Search"), ("4", "Outputs")] {
            app.typeKey(key, modifierFlags: .command)
            XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5))
            shot(app, "area \(name)")
        }
        // Everything else: the short list, then Show all tools.
        let more = app.buttons["Everything else"].firstMatch
        if more.waitForExistence(timeout: 5) { more.click() } else { app.staticTexts["Everything else"].firstMatch.click() }
        XCTAssertTrue(app.descendants(matching: .any)["nav.moreTools"].waitForExistence(timeout: 10))
        shot(app, "more tools (short)")
        let showAll = app.buttons["nav.moreTools.showAll"]
        XCTAssertTrue(showAll.waitForExistence(timeout: 5))
        showAll.click()
        XCTAssertTrue(app.buttons["nav.moreTools.sopBoard"].waitForExistence(timeout: 5), "specialist screens on Show all tools")
        shot(app, "more tools (all)")
        showAll.click()
    }

    // MARK: The core case flow

    @MainActor
    func testNewCaseFlow() throws {
        let app = launch()
        dismissSheets(app)
        app.typeKey("1", modifierFlags: .command)
        let newCase = app.buttons["cases.newCase"]
        XCTAssertTrue(newCase.waitForExistence(timeout: 15), "New case… on Cases")
        newCase.click()
        let question = app.textFields.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 10))
        question.click()
        question.typeText("Was the supplier paid twice, and who approved it?")
        shot(app, "new case sheet")
        let create = app.buttons["newCase.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.click()
        XCTAssertTrue(app.buttons["Add documents…"].firstMatch.waitForExistence(timeout: 20), "the case opens with Add documents…")
        shot(app, "new case opened")
    }

    // MARK: Settings ▸ Online exists

    @MainActor
    func testSettingsHasOnline() throws {
        let app = launch()
        dismissSheets(app)
        app.typeKey(",", modifierFlags: .command)
        // The group headers are found by identifier (2026-12-08: their label reached accessibility only once named).
        XCTAssertTrue(app.descendants(matching: .any)["settings.group.online"].firstMatch.waitForExistence(timeout: 15),
                      "Settings ▸ Online is a real group")
        shot(app, "settings")
    }
}
