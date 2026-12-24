//
//  ViewerUITests.swift
//  KalsmritikoshViewerUITests
//
//  iOS completion instructions 2026-12-13, §5 — the real SwiftUI screens on a simulator. The app is launched as a person
//  would launch it, except that the tests after the first one skip the first-launch agreement (`--ui-skip-agreement`,
//  DEBUG only; owner 2026-12-24), which `testAgreementIsAskedFirst` walks itself. A fresh simulator has no saved archive, so
//  these check the public surface (Start, help, the fictional sample) and the lifecycle (leaving and returning).
//  Lock and passcode behaviour on hardware is device plan D01/D02.
//

import UIKit
import XCTest

final class ViewerUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Owner 2026-12-24: on a fresh install the agreement comes first; Agree is enabled only once the switch is on.
    /// Controls are found by identifier in any role (a button in a list may be exposed as a cell) or by their words.
    func testAgreementIsAskedFirst() {
        let app = XCUIApplication()
        app.launch()
        func any(_ id: String, _ label: String) -> XCUIElement {
            let byID = app.descendants(matching: .any).matching(identifier: id).firstMatch
            return byID.exists ? byID : app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        }
        let title = app.staticTexts["Before you start"].firstMatch
        if title.waitForExistence(timeout: 20) || app.navigationBars["Before you start"].exists {
            let agree = any("agreement.agree", "Agree and continue")
            XCTAssertTrue(agree.waitForExistence(timeout: 10), "the Agree button is on the agreement screen:\n\(app.debugDescription)")
            XCTAssertFalse(agree.isEnabled, "Agree is disabled until the person ticks the agreement")
            let toggle = app.switches.firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 10), "the agreement switch:\n\(app.debugDescription)")
            if toggle.switches.firstMatch.exists { toggle.switches.firstMatch.tap() } else { toggle.tap() }
            if (toggle.value as? String) != "1" { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap() }
            XCTAssertEqual(toggle.value as? String, "1", "the switch is on")
            XCTAssertTrue(agree.isEnabled, "ticked, Agree is enabled")
            agree.tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 10), "after agreeing, the agreement screen is gone")
        }
        // Agreed now or on an earlier run on this simulator: the app is shown.
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 20)
                      || app.buttons["Start"].firstMatch.exists, "after agreeing, the app is shown:\n\(app.debugDescription)")
    }

    func testStartAndSampleOpenWithoutAMac() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-skip-agreement"]   // the agreement screen has its own test
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 20), "the Start tab is shown")
        // iPhone: Start, Cases, Capture, Review and More (Reports, Your archive, Snapshot); iPad shows them in a sidebar.
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertEqual(app.tabBars.buttons.count, 5, "Start, Cases, Capture, Review, More")
        }
        let sample = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sample'")).firstMatch
        XCTAssertTrue(sample.waitForExistence(timeout: 10), "the fictional sample is offered on a fresh install")
        sample.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'fictional' OR label CONTAINS[c] 'invented'")).firstMatch.waitForExistence(timeout: 10),
                      "the sample says it is fictional")
    }

    func testLeavingAndReturningKeepsTheAppUsable() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-skip-agreement"]   // the agreement screen has its own test
        app.launch()
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).waitForExistence(timeout: 20))
        XCUIDevice.shared.press(.home)
        // The simulator may go straight to "background suspended" (CI run 49999230092): either background state counts.
        let backgrounded = NSPredicate { _, _ in
            app.state == .runningBackground || app.state == .runningBackgroundSuspended
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: backgrounded, object: nil)], timeout: 10), .completed,
                       "the app went to the background (state \(app.state.rawValue))")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        // No saved archive and no case: nothing protected, so the archive tab shows setup (not content, not a stuck cover).
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        app.tabBars.buttons.element(boundBy: 4).tap()          // More
        let archive = app.staticTexts["Your archive"]
        XCTAssertTrue(archive.waitForExistence(timeout: 10))
        archive.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'folder'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// §7 S6 — Reports is reachable without a Mac (under More on iPhone) and asks for a case first.
    func testReportsTabAsksForACase() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-skip-agreement"]   // the agreement screen has its own test
        app.launch()
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 4).waitForExistence(timeout: 20))
        app.tabBars.buttons.element(boundBy: 4).tap()          // More
        let reports = app.staticTexts["Reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 10))
        reports.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'case'")).firstMatch.waitForExistence(timeout: 10))
    }
}

/// Runs after `ViewerUITests` (the scheme runs test classes in alphabetical order, not randomised): opening Cases creates
/// the device's encrypted case store, and from the next launch a device holding a case store starts locked (P0-03), so
/// the Start / archive / Reports checks above must see the app before it exists. The simulator keeps app data between
/// tests of one run (CI 49140537225: with Keychain access working, these ran after the Cases test and met the lock).
final class ViewerUITestsWithCaseStore: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// §7 S1 — a fresh install offers Cases without a Mac: the person's name first, then New case.
    func testCasesTabOffersANewCaseWithoutAMac() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-skip-agreement"]   // the agreement screen has its own test
        app.launch()
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).waitForExistence(timeout: 20))
        app.tabBars.buttons.element(boundBy: 1).tap()           // Cases
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10), "the name field is shown before the first case")
        XCTAssertTrue(app.buttons["case.new"].exists)
    }
}
