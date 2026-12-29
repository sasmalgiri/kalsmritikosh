//
//  ReadingOutcomeTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Evidence-reading programme W7 on the phone (owner 2026-12-20; Human Review brief §3.4; case store v7): a draft waiting
//  for a person can be closed without approving text — "No readable text" (checked; no text, no passage, the page stays
//  unread) or "Request a better copy" (a case request for that page, made in the same transaction). Each has an operation
//  ID (a retry returns the first outcome), and a failed write records nothing.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Evidence reading on the phone — W7 (no readable text, request a better copy)", .serialized)
struct ReadingOutcomeTests {
    let t0 = Date(timeIntervalSince1970: 1_790_100_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    func photoWithDraft(_ f: PilotFixture, _ text: String) async throws -> (StandaloneCase, EvidenceRecord, CaseReadingDraft) {
        let c = try await f.openCase("Harbour Lane receipts", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let photo = try #require(try await f.store.admit(CaseStoreFixture.input(.photo, "Faded receipt", parts: [try SliceFixture.data(try P0Fixture.page(3), f.dir, "jpg")]),
                                                         to: c.id, as: f.owner).value)
        let draft = try #require(await f.store.addManualText(photo.id, part: 1, place: .page(1), text: text, language: "en", as: f.owner, at: at(1)).value)
        return (c, photo, draft)
    }

    @Test("No readable text: recorded once (a retry returns it), the draft leaves the review area, no text is approved and the page stays unread")
    func noReadableText() async throws {
        let f = try await PilotFixture.make("w7-notext"); defer { f.cleanUp() }
        let (c, photo, draft) = try await photoWithDraft(f, "~ ~ ;;")
        let db = try #require(await f.store.database)
        func count(_ table: String) throws -> Int { try db.query("SELECT COUNT(*) FROM \(table);").first?.i(0) ?? -1 }
        let op = UUID()
        // A failed write records nothing.
        let failed = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.approvalWrite)) {
            await f.store.recordNoReadableText(draft.id, operation: op, as: f.owner, at: at(2))
        }
        #expect(failed.unavailable?.reason == .interrupted)
        #expect(try count("reading_outcomes") == 0)
        let done = try #require(await f.store.recordNoReadableText(draft.id, operation: op, as: f.owner, at: at(3)).value)
        #expect(done.kind == .noReadableText && done.reason == "No readable text on this page" && done.requestID == nil)
        #expect(await f.store.recordNoReadableText(draft.id, operation: op, as: f.owner, at: at(4)).value == done)
        #expect(try count("reading_outcomes") == 1 && count("reading_decisions") == 0 && count("text_versions") == 0 && count("passages") == 0)
        #expect(await f.store.readingDrafts(of: photo.id, as: f.owner).value?.isEmpty == true)
        #expect(await f.store.readingOutcomes(of: photo.id, as: f.owner).value?.map(\.kind) == [.noReadableText])
        #expect(await f.store.findPassages("~", in: c.id, as: f.owner).value?.hits.isEmpty == true)
        #expect(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first?.status != .read)
        // A closed draft cannot be closed again with another request, nor by someone who only views the case.
        #expect(await f.store.recordNoReadableText(draft.id, operation: UUID(), as: f.owner).unavailable != nil)
        #expect(await f.store.recordNoReadableText(draft.id, operation: UUID(), as: f.viewer).unavailable?.reason == .notPermitted)
    }

    @Test("Request a better copy: a case request prefilled for the page and the draft set aside — one transaction, once")
    func betterCopy() async throws {
        let f = try await PilotFixture.make("w7-copy"); defer { f.cleanUp() }
        let (c, photo, draft) = try await photoWithDraft(f, "Rcvd 12,?50")
        let db = try #require(await f.store.database)
        func count(_ table: String) throws -> Int { try db.query("SELECT COUNT(*) FROM \(table);").first?.i(0) ?? -1 }
        #expect(await f.store.requestBetterCopy(draft.id, description: "Better copy", item: "Faded receipt, page 1", recipient: " ",
                                                operation: UUID(), as: f.owner).unavailable?.reason == .incomplete)
        let op = UUID()
        let failed = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.approvalWrite)) {
            await f.store.requestBetterCopy(draft.id, description: "Better copy of Faded receipt, page 1 — the scan is unreadable",
                                            item: "Faded receipt, page 1", recipient: "Harbour Lane accounts", operation: op, as: f.owner, at: at(2))
        }
        #expect(failed.unavailable != nil)
        #expect(try count("requests") == 0 && count("reading_outcomes") == 0)
        let done = try #require(await f.store.requestBetterCopy(draft.id, description: "Better copy of Faded receipt, page 1 — the scan is unreadable",
                                                                item: "Faded receipt, page 1", recipient: "Harbour Lane accounts",
                                                                operation: op, as: f.owner, at: at(3)).value)
        #expect(done.kind == .betterCopyRequested)
        let requestID = try #require(done.requestID)
        let requests = try await f.store.requestRecords(db, c.id)
        #expect(requests.map(\.id) == [requestID])
        #expect(requests.first?.description == "Better copy of Faded receipt, page 1 — the scan is unreadable"
                && requests.first?.recipient == "Harbour Lane accounts")
        #expect(try db.query("SELECT label FROM request_items WHERE request_id = ?;", [.text(requestID.uuidString)]).first?.s(0) == "Faded receipt, page 1")
        // The retry: the first outcome, no second request.
        #expect(await f.store.requestBetterCopy(draft.id, description: "x", item: "y", recipient: "z", operation: op, as: f.owner).value == done)
        #expect(try count("requests") == 1)
        #expect(await f.store.readingDrafts(of: photo.id, as: f.owner).value?.isEmpty == true)
        #expect(await f.store.findPassages("12,?50", in: c.id, as: f.owner).value?.hits.isEmpty == true)
    }

    @Test("v7: the outcomes table exists after migration and is append-only")
    func schema() async throws {
        let f = try await PilotFixture.make("w7-schema"); defer { f.cleanUp() }
        let (_, _, draft) = try await photoWithDraft(f, "nothing")
        _ = try #require(await f.store.recordNoReadableText(draft.id, operation: UUID(), as: f.owner).value)
        let db = try #require(await f.store.database)
        #expect(try db.query("PRAGMA user_version;").first?.i(0) == CaseStoreSchema.latest && CaseStoreSchema.latest == 7)
        #expect(throws: (any Error).self) { try db.exec("UPDATE reading_outcomes SET reason = 'x';") }
        #expect(throws: (any Error).self) { try db.exec("DELETE FROM reading_outcomes;") }
    }
}
#endif
