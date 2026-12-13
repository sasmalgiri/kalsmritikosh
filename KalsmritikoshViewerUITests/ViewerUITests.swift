//
//  ViewerUITests.swift
//  KalsmritikoshViewerUITests
//
//  iOS completion instructions 2026-12-13, §5 — the real SwiftUI screens on a simulator. No launch argument changes
//  what the app may show: the app is launched as a person would launch it. A fresh simulator has no saved archive, so
//  these check the public surface (Start, help, the fictional sample) and the lifecycle (leaving and returning).
//  Lock and passcode behaviour on hardware is device plan D01/D02.
//

import XCTest

final class ViewerUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testStartAndSampleOpenWithoutAMac() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 20), "the Start tab is shown")
        XCTAssertEqual(app.tabBars.buttons.count, 3, "Start, Your archive, Snapshot")
        let sample = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sample'")).firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 10), "the fictional sample is offered on a fresh install")
        sample.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'fictional' OR label CONTAINS[c] 'invented'")).firstMatch.waitForExistence(timeout: 10),
                      "the sample says it is fictional")
    }

    func testLeavingAndReturningKeepsTheAppUsable() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 20))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        // No saved archive: nothing protected, so the archive tab shows setup (not content, not a stuck cover).
        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'folder'")).firstMatch.waitForExistence(timeout: 10))
    }
}
