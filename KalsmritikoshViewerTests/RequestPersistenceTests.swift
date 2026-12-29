//
//  RequestPersistenceTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Gap assessment 2026-12-18 §1A — "a second request missing on iPad, including from the case log". The store's own
//  contract for two requests in one case: both are written with their items and their own "requestPrepared" log entry,
//  both are listed and both survive re-opening the store; an incomplete request (no recipient or no item) writes nothing
//  and says why — which is what a sheet left open after Save shows.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Requests: two in one case are both kept, listed and logged; an incomplete one writes nothing", .serialized)
struct RequestPersistenceTests {

    @Test("Request A then request B in the same case: two records with their items, two log entries, both listed after a fresh read")
    func twoRequestsBothKept() async throws {
        let f = try await PilotFixture.make("requests-two"); defer { f.cleanUp() }
        let s = f.store
        let c = try await ViewerSpatialAdapterTests.hr(f)
        let a = try #require(await s.createRequest("Approval records", items: ["Invoice HLS-2041 approval email"], recipient: "Finance",
                                                   owner: "", dueAt: nil, in: c.id, as: f.worker).value)
        let b = try #require(await s.createRequest("Bank statements", items: ["March 2026 page 2", "March 2026 page 3"], recipient: "Bank",
                                                   owner: "", dueAt: nil, in: c.id, as: f.worker).value)
        #expect(a.id != b.id)
        #expect(a.items.count == 1 && b.items.count == 2)
        let listed = try #require(await s.requests(in: c.id, as: f.worker).value)
        #expect(Set(listed.map(\.id)) == [a.id, b.id], "both requests are listed")
        let log = try #require(await s.log(c.id, as: f.worker).value)
        let prepared = log.filter { $0.action == "requestPrepared" }
        #expect(prepared.count == 2, "\(prepared)")
        // A fresh store over the same files (the app relaunched) reads both again.
        let reopened = CaseStore(root: f.root, keyring: f.keyring)
        #expect(await reopened.open() == .ready)
        let again = try #require(await reopened.requests(in: c.id, as: f.worker).value)
        #expect(Set(again.map(\.id)) == [a.id, b.id])
    }

    @Test("An incomplete request — no recipient, or no item — writes nothing, logs nothing and says it is incomplete")
    func incompleteWritesNothing() async throws {
        let f = try await PilotFixture.make("requests-incomplete"); defer { f.cleanUp() }
        let s = f.store
        let c = try await ViewerSpatialAdapterTests.hr(f)
        let noRecipient = await s.createRequest("Bank statements", items: ["Page 2"], recipient: "", owner: "", dueAt: nil, in: c.id, as: f.worker)
        let noItem = await s.createRequest("Bank statements", items: ["  "], recipient: "Bank", owner: "", dueAt: nil, in: c.id, as: f.worker)
        #expect(noRecipient.unavailable?.reason == .incomplete && noItem.unavailable?.reason == .incomplete)
        let listed = try #require(await s.requests(in: c.id, as: f.worker).value)
        #expect(listed.isEmpty)
        let log = try #require(await s.log(c.id, as: f.worker).value)
        #expect(!log.contains { $0.action == "requestPrepared" })
        // A recipient of spaces only is no recipient.
        let spaces = await s.createRequest("Bank statements", items: ["Page 2"], recipient: "   ", owner: "", dueAt: nil, in: c.id, as: f.worker)
        #expect(spaces.unavailable?.reason == .incomplete)
    }

    #if os(iOS)
    // The sheet is the phone's (KalsmritikoshViewer); the store contract above runs on both.
    @Test("The request sheet names each empty field (gap 2026-12-18 §1A), and only those")
    func sheetNamesMissingFields() {
        #expect(RequestEditor.missing(description: "Statements", items: "Page 2", recipient: "Bank").isEmpty)
        let none = RequestEditor.missing(description: " ", items: "\n  \n", recipient: "  ")
        #expect(none.count == 3)
        #expect(RequestEditor.missing(description: "Statements", items: "Page 2", recipient: "") ==
                [ViewerText.text("request.missing.recipient", "Add who it is sent to.")])
        #expect(RequestEditor.missing(description: "Statements", items: "", recipient: "Bank") ==
                [ViewerText.text("request.missing.items", "Add at least one item.")])
    }
    #endif
}
#endif
