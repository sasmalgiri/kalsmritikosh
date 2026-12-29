//
//  EvidenceReadingTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Evidence-reading programme W1 (owner 2026-12-18; Human Review brief §2 rows 4–6, §4 B–D, §5; OCR brief §2 rows 1–2) on
//  the phone's encrypted case store, offline, synthetic material only:
//    • the reproduce_lookup.py scenario as a native regression: two parts with identical bytes keep separate statuses;
//    • HR05: page 4 of a 10-page scan typed by hand is cited as page 4; the other pages keep their status;
//    • HR10 (phone): a failed draft save keeps nothing half-saved; a failed approval publishes nothing and keeps the draft;
//      exactly one decision after the retry; a double tap (same or another request) makes one decision;
//    • HR12 (phone): a correction of approved text (the scan unchanged) makes the dependent finding and report stale;
//    • a partly read reading is never current case text;
//    • an image-only PDF's pages are rendered and read on the device as drafts at their page; a locked PDF is said to be
//      locked; a retry reads only the incomplete pages of the same version and keeps the earlier attempt;
//    • the v5 → v6 migration keeps every earlier reading current and makes a rollback copy.
//  Page recognition is scripted (Vision stalls CI runners); the page picture it receives is the real rendered page.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

/// Returns its results in order, one per call (the same bytes can read differently on two attempts).
nonisolated final class SequencedPages: CasePageRecognizer, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [CaseReadResult]
    private(set) var calls = 0
    /// Pixel sizes of the pictures received (a real rendered page, decodable).
    private(set) var sizes: [CGSize] = []
    init(_ results: [CaseReadResult]) { self.results = results }
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        var size = CGSize.zero
        if let src = CGImageSourceCreateWithURL(image as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            size = CGSize(width: img.width, height: img.height)
        }
        return lock.withLock {
            calls += 1
            sizes.append(size)
            return results.isEmpty ? .notRead("ocr", .noTextFound) : (results.count == 1 ? results[0] : results.removeFirst())
        }
    }
}

nonisolated enum ReadingFixture {
    static func ocr(_ lines: [String], status: CaseReadStatus = .read, uncertain: [Int] = []) -> CaseReadResult {
        var r = CaseReadResult(method: "ocr", status: status, reason: status == .read ? nil : .lowConfidence,
                               segments: lines.map { CaseReadSegment(locator: .page, start: 1, end: 1, text: $0) })
        r.uncertain = uncertain
        return r
    }

    /// A PDF whose pages carry real text (Core Text) where `text[i]` is non-nil, and only a picture otherwise.
    static func pdf(_ text: [String?], password: String? = nil) throws -> Data {
        let out = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: out as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 300, height: 200)
        var info: [CFString: Any] = [:]
        if let password { info[kCGPDFContextUserPassword] = password; info[kCGPDFContextOwnerPassword] = password + "-owner" }
        let ctx = try #require(CGContext(consumer: consumer, mediaBox: &box, info.isEmpty ? nil : info as CFDictionary))
        let source = try #require(CGImageSourceCreateWithData(try P0Fixture.page(3) as CFData, nil))
        let picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        for t in text {
            ctx.beginPDFPage(nil)
            ctx.draw(picture, in: CGRect(x: 20, y: 20, width: 120, height: 160))
            if let t {
                let font = CTFontCreateWithName("Helvetica" as CFString, 10, nil)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
                ctx.textPosition = CGPoint(x: 150, y: 100)
                CTLineDraw(line, ctx)
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return out as Data
    }
}

@Suite("Evidence reading on the phone — W1 (text identity, approval, freshness, page reading)", .serialized)
struct EvidenceReadingTests {

    let t0 = Date(timeIntervalSince1970: 1_790_000_000)
    func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    func investigation(_ f: PilotFixture) async throws -> StandaloneCase {
        try await f.openCase("Harbour Lane receipts", .investigator, country: "GB", assignment: "investigator.internal",
                             jurisdiction: "GB-ENG", recipients: ["Audit committee"])
    }

    @Test("reproduce_lookup regression: two parts with identical bytes keep separate statuses, passages and citations")
    func identicalBytesSeparateParts() async throws {
        let f = try await PilotFixture.make("w1-same"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let page = try P0Fixture.page(1)
        let scan = try #require(try await f.store.admit(CaseStoreFixture.input(.scan, "Receipt copies",
                                                                               parts: [try SliceFixture.data(page, f.dir, "jpg"), try SliceFixture.data(page, f.dir, "jpg")]),
                                                        to: c.id, as: f.owner).value)
        #expect(scan.parts.count == 2 && scan.parts[0].sha256 == scan.parts[1].sha256, "the same bytes on two parts")
        // The same bytes read differently on the two attempts: part 1 not read, part 2 read.
        let pages = SequencedPages([.notRead("ocr", .noTextFound), ReadingFixture.ocr(["Receipt R-19 paid 5,000"])])
        _ = await f.store.setEvidenceLanguage(scan.id, "en", as: f.owner)
        _ = await f.store.readEvidence(scan.id, with: CaseLocalReader(pages: pages, speech: nil), as: f.owner)
        // D15: part 2's reading is a draft until a person checks it; approved, it is part 2's case text alone.
        await SliceFixture.approveDrafts(f.store, scan.id, as: f.owner)
        let entry = try #require(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first { $0.evidenceID == scan.id })
        #expect(entry.status == .partlyRead && entry.partsRead == 1 && entry.unreadParts == [1], "not 'read' for both (the old part-hash lookup)")
        let hits = try #require(await f.store.findPassages("R-19", in: c.id, as: f.owner).value?.hits)
        #expect(hits.map(\.part) == [2])
        // A citation of part 2's passage names part 2, never part 1.
        let finding = try #require(await f.store.draftFinding(question: "Was R-19 paid?", text: "Yes.", limits: "", citing: [.init(passageID: hits[0].id, stance: .supports)],
                                                              in: c.id, as: f.owner).value)
        #expect(await f.store.finding(finding, as: f.owner).value?.citations.first?.part == 2)
        // A typed reading of part 1 is part 1's alone (HR08: never another occurrence's).
        let typed = try #require(await f.store.addManualText(scan.id, part: 1, place: .page(1), text: "Receipt R-19 (copy)", language: "en", as: f.owner).value)
        #expect(await f.store.approveReading(typed.id, digest: typed.digest, operation: UUID(), as: f.owner).value != nil)
        let after = try #require(await f.store.findPassages("R-19", in: c.id, as: f.owner).value?.hits)
        #expect(Set(after.map(\.part)) == [1, 2] && after.first { $0.part == 1 }?.method == "manual" && after.first { $0.part == 2 }?.method == "ocr")
        #expect(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first?.status == .read)
    }

    @Test("HR05: page 4 of a 10-page scan typed by hand is cited as page 4; the other nine keep their status; the real page is required")
    func typedPageFourOfTen() async throws {
        let f = try await PilotFixture.make("w1-hr05"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let pdf = try P0Fixture.pdf(try (1...10).map(P0Fixture.page))
        let file = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Scanned statement (10 pages)", parts: [try SliceFixture.data(pdf, f.dir, "pdf")]),
                                                        to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(file.id, "en", as: f.owner)
        let read = try #require(await f.store.readEvidence(file.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner, at: at(1)).value)
        #expect(read.status == .inaccessible, "an image-only PDF without a page reader: nothing read")
        // The real page is required, and must be in the part.
        #expect(await f.store.addManualText(file.id, part: 1, place: nil, text: "x", language: "en", as: f.owner).unavailable?.intended == "page")
        #expect(await f.store.addManualText(file.id, part: 1, place: .page(11), text: "x", language: "en", as: f.owner).unavailable?.intended == "page")
        let typed = try #require(await f.store.addManualText(file.id, part: 1, place: .page(4), text: "4 March: transfer INV-77 EUR 600,000.00",
                                                             language: "en", as: f.owner, at: at(2)).value)
        #expect(typed.pages == [4] && typed.start == 4)
        #expect(await f.store.findPassages("INV-77", in: c.id, as: f.owner).value?.hits.isEmpty == true, "a draft is not case text")
        let approval = try #require(await f.store.approveReading(typed.id, digest: typed.digest, operation: UUID(), as: f.owner, at: at(3)).value)
        #expect(approval.generation == 1)
        let hit = try #require(await f.store.findPassages("INV-77", in: c.id, as: f.owner).value?.hits.first)
        #expect(hit.locator == .page && hit.start == 4 && hit.end == 4 && hit.part == 1 && hit.method == "manual")
        let cov = try #require(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first)
        #expect(cov.status == .partlyRead, "nine pages are still not read")
        let db = try #require(await f.store.database)
        let part = try #require(try await f.store.newestParts(db, file.id).parts.first)
        #expect(try await f.store.partText(db, c.id, file.id, part).incompletePages == [1, 2, 3, 5, 6, 7, 8, 9, 10])
        // Cited as page 4.
        let finding = try #require(await f.store.draftFinding(question: "Transfer on 4 March?", text: "Yes.", limits: "", citing: [.init(passageID: hit.id, stance: .supports)],
                                                              in: c.id, as: f.owner).value)
        let cite = try #require(await f.store.finding(finding, as: f.owner).value?.citations.first)
        #expect(cite.locator == .page && cite.start == 4 && cite.textVersionID == approval.textVersionID && cite.textDigest == typed.digest)
    }

    @Test("HR10 (phone): a failed save keeps nothing half-saved; a failed approval publishes nothing and keeps the draft; one decision after the retry; a double tap makes one decision")
    func failedSaveAndApproval() async throws {
        let f = try await PilotFixture.make("w1-hr10"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let photo = try #require(try await f.store.admit(CaseStoreFixture.input(.photo, "Handwritten note", parts: [try SliceFixture.data(try P0Fixture.page(5), f.dir, "jpg")]),
                                                         to: c.id, as: f.owner).value)
        let db = try #require(await f.store.database)
        func count(_ table: String) throws -> Int { try db.query("SELECT COUNT(*) FROM \(table);").first?.i(0) ?? -1 }
        // Out of space while saving the draft: nothing saved (the screen keeps what was typed).
        let failedSave = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.draftWrite)) {
            await f.store.addManualText(photo.id, part: 1, place: .page(1), text: "Paid 12,450.00 — not approved", language: "en", as: f.owner, at: at(1))
        }
        #expect(failedSave.unavailable != nil)
        #expect(try count("reading_revisions") == 0)
        #expect(await f.store.readingDrafts(of: photo.id, as: f.owner).value?.isEmpty == true)
        let draft = try #require(await f.store.addManualText(photo.id, part: 1, place: .page(1), text: "Paid 12,450.00 — not approved", language: "en",
                                                             as: f.owner, at: at(2)).value)
        // A digest other than the text shown: refused.
        #expect(await f.store.approveReading(draft.id, digest: String(repeating: "0", count: 64), operation: UUID(), as: f.owner).unavailable?.intended == "digest")
        // Interrupted approval: nothing published, the draft kept.
        let op = UUID()
        let failed = await CaseStoreFaults.$current.withValue(CaseStoreFaults(.approvalWrite)) {
            await f.store.approveReading(draft.id, digest: draft.digest, operation: op, as: f.owner, at: at(3))
        }
        #expect(failed.unavailable?.reason == .interrupted)
        #expect(try count("reading_decisions") == 0 && count("text_versions") == 0 && count("passages") == 0)
        #expect(await f.store.readingDrafts(of: photo.id, as: f.owner).value?.map(\.id) == [draft.id], "the draft is kept")
        #expect(await f.store.findPassages("12,450", in: c.id, as: f.owner).value?.hits.isEmpty == true)
        // The retry (the same request): exactly one decision.
        let ok = try #require(await f.store.approveReading(draft.id, digest: draft.digest, operation: op, as: f.owner, at: at(4)).value)
        #expect(try count("reading_decisions") == 1)
        // A double tap: the same request, or another one, returns the first outcome — still one decision.
        #expect(await f.store.approveReading(draft.id, digest: draft.digest, operation: op, as: f.owner, at: at(5)).value == ok)
        #expect(await f.store.approveReading(draft.id, digest: draft.digest, operation: UUID(), as: f.owner, at: at(6)).value?.decisionID == ok.decisionID)
        #expect(try count("reading_decisions") == 1 && count("text_versions") == 1)
        // A request ID reused for another draft is refused.
        let other = try #require(await f.store.addManualText(photo.id, part: 1, place: .page(1), text: "Paid 12,950.00", language: "en", as: f.owner, at: at(7)).value)
        #expect(await f.store.approveReading(other.id, digest: other.digest, operation: op, as: f.owner).unavailable?.intended == "operation")
        #expect(await f.store.findPassages("12,450.00 — not approved", in: c.id, as: f.owner).value?.hits.count == 1, "the text exactly as typed")
        #expect(await f.store.approveReading(draft.id, digest: draft.digest, operation: UUID(), as: f.viewer).unavailable?.reason == .notPermitted)
    }

    @Test("HR12 (phone): correcting approved text (the scan unchanged) marks the dependent finding for review and the report reference stale")
    func correctionMakesReportStale() async throws {
        let f = try await PilotFixture.make("w1-hr12"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let scan = try #require(try await f.store.admit(CaseStoreFixture.input(.scan, "Payment form", parts: [try SliceFixture.data(try P0Fixture.page(7), f.dir, "jpg")]),
                                                        to: c.id, as: f.owner).value)
        let first = try #require(await f.store.addManualText(scan.id, part: 1, place: .page(1), text: "Amount 12,950.00", language: "en", as: f.owner, at: at(1)).value)
        _ = try #require(await f.store.approveReading(first.id, digest: first.digest, operation: UUID(), as: f.owner, at: at(2)).value)
        let hit = try #require(await f.store.findPassages("12,950.00", in: c.id, as: f.owner).value?.hits.first)
        let finding = try #require(await f.store.draftFinding(question: "Amount paid", text: "12,950.00", limits: "", citing: [.init(passageID: hit.id, stance: .supports)],
                                                              in: c.id, as: f.owner, at: at(3)).value)
        #expect(await f.store.decideFinding(finding, approve: true, note: "Checked", as: f.reviewer, at: at(4)).value != nil)
        let draft = CaseReportDraft(recipient: "Audit committee", language: "en", findingIDs: [finding])
        let before = try #require(await f.store.previewReport(draft, in: c.id, as: f.owner, at: at(5)).value)
        #expect(before.problems.isEmpty, "\(before.problems)")
        // The reviewer looks at the scan again: it says 12,450.00. A corrected draft of the same page, approved.
        let fix = try #require(await f.store.addManualText(scan.id, part: 1, place: .page(1), text: "Amount 12,450.00", language: "en", revising: first.id,
                                                           as: f.owner, at: at(6)).value)
        let approval = try #require(await f.store.approveReading(fix.id, digest: fix.digest, operation: UUID(), as: f.owner, at: at(7)).value)
        #expect(approval.generation == 2 && approval.flagged.count == 1, "the finding quoting the replaced text is flagged at once")
        #expect(await f.store.finding(finding, as: f.owner).value?.status == .needsReview)
        let flag = try #require(await f.store.reviewFlags(in: c.id, as: f.owner).value?.first)
        #expect(flag.oldText == "Amount 12,950.00" && flag.newText == "Amount 12,450.00", "both texts visible")
        let after = try #require(await f.store.previewReport(draft, in: c.id, as: f.owner, at: at(8)).value)
        #expect(after.problems.contains(.findingNeedsReview(finding)))
        let cite = try #require(await f.store.finding(finding, as: f.owner).value?.citations.first)
        #expect(after.problems.contains(.referenceTextChanged(cite.id)), "pinned to the approved text, not only the scan's hash")
        // Only current text: the replaced passage can no longer be cited; search finds the correction only.
        #expect(await f.store.draftFinding(question: "q", text: "t", limits: "", citing: [.init(passageID: hit.id, stance: .supports)], in: c.id, as: f.owner).unavailable != nil)
        #expect(await f.store.findPassages("Amount", in: c.id, as: f.owner).value?.hits.map(\.text) == ["Amount 12,450.00"])
    }

    @Test("a partly read reading is never current case text: shown as partial, offered for a person's check, current only once approved")
    func partlyReadNeverCurrent() async throws {
        let f = try await PilotFixture.make("w1-partly"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let photo = try #require(try await f.store.admit(CaseStoreFixture.input(.photo, "Faded receipt", parts: [try SliceFixture.data(try P0Fixture.page(2), f.dir, "jpg")]),
                                                         to: c.id, as: f.owner).value)
        let unsure = SequencedPages([ReadingFixture.ocr(["Received from A. Rao", "Rs 5,0?0"], status: .partlyRead, uncertain: [1])])
        let entry = try #require(await f.store.readEvidence(photo.id, with: CaseLocalReader(pages: unsure, speech: nil), as: f.owner, at: at(1)).value)
        // D15: a photo's reading is a draft like a scanned page's: the photo is not read until a person approves it.
        #expect(entry.status == .inaccessible && entry.reason == CaseReadReason.awaitingReview.rawValue && entry.awaitingReview == [1])
        #expect(await f.store.findPassages("Rao", in: c.id, as: f.owner).value?.hits.isEmpty == true, "partial text is not searched")
        #expect(await f.store.board(c.id, as: f.owner).value != nil)
        let drafts = try #require(await f.store.readingDrafts(of: photo.id, as: f.owner).value)
        #expect(drafts.count == 1 && drafts[0].uncertain == [1] && drafts[0].status == .partlyRead && drafts[0].pages == [1])
        // Not re-read automatically (partly read, same language); the person checks and corrects the unsure line.
        _ = await f.store.readEvidence(photo.id, with: CaseLocalReader(pages: unsure, speech: nil), as: f.owner, at: at(2))
        #expect(unsure.calls == 1)
        let fixed = try #require(await f.store.addManualText(photo.id, part: 1, place: .page(1), text: "Received from A. Rao\nRs 5,000", language: "en",
                                                             revising: drafts[0].id, as: f.owner, at: at(3)).value)
        #expect(await f.store.approveReading(fixed.id, digest: fixed.digest, operation: UUID(), as: f.owner, at: at(4)).value != nil)
        #expect(await f.store.findPassages("Rs 5,000", in: c.id, as: f.owner).value?.hits.count == 1)
        #expect(await f.store.coverage(of: c.id, as: f.owner).value?.entries.first?.status == .read)
        #expect(await f.store.readingDrafts(of: photo.id, as: f.owner).value?.isEmpty == true)
    }

    @Test("an image-only PDF: each page rendered and read on the device as a draft at its page; locked PDFs said; video needs the Mac; retry reads only the incomplete pages")
    func imageOnlyPDFAndRetry() async throws {
        let f = try await PilotFixture.make("w1-pdf"); defer { f.cleanUp() }
        let c = try await investigation(f)
        let pdf = try ReadingFixture.pdf([nil, nil, nil])
        let file = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Scanned invoice", parts: [try SliceFixture.data(pdf, f.dir, "pdf")]),
                                                        to: c.id, as: f.owner).value)
        let pages = SequencedPages([ReadingFixture.ocr(["Invoice INV-77"])])
        let entry = try #require(await f.store.readEvidence(file.id, with: CaseLocalReader(pages: pages, speech: nil), as: f.owner, at: at(1)).value)
        #expect(pages.calls == 3 && pages.sizes.allSatisfy { $0.width > 100 && $0.height > 100 }, "every page rendered as a real picture")
        #expect(entry.status == .inaccessible && entry.reason == CaseReadReason.awaitingReview.rawValue)
        let drafts = try #require(await f.store.readingDrafts(of: file.id, as: f.owner).value)
        #expect(drafts.map(\.pages) == [[1], [2], [3]] && drafts.allSatisfy { $0.locator == .page && $0.method == "ocr" && $0.start == Double($0.pages?.first ?? 0) })
        #expect(await f.store.findPassages("INV-77", in: c.id, as: f.owner).value?.hits.isEmpty == true, "a machine reading is a draft")
        _ = await f.store.readEvidence(file.id, with: CaseLocalReader(pages: pages, speech: nil), as: f.owner, at: at(2))
        #expect(pages.calls == 3, "drafts waiting: not read again")
        let second = try #require(drafts.first { $0.pages == [2] })
        _ = try #require(await f.store.approveReading(second.id, digest: second.digest, operation: UUID(), as: f.owner, at: at(3)).value)
        let hit = try #require(await f.store.findPassages("INV-77", in: c.id, as: f.owner).value?.hits.first)
        #expect(hit.start == 2 && hit.locator == .page && hit.method == "ocr")

        // Mixed: page 1 has its own text, page 2 only a picture. Partly read: not re-scheduled; the retry reads page 2 only.
        let mixed = try ReadingFixture.pdf(["Statement of account 7718 for March 2026", nil])
        let m = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Statement", parts: [try SliceFixture.data(mixed, f.dir, "pdf")]),
                                                     to: c.id, as: f.owner).value)
        let first = try #require(await f.store.readEvidence(m.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner, at: at(4)).value)
        #expect(first.status == .partlyRead)
        #expect(await f.store.findPassages("account 7718", in: c.id, as: f.owner).value?.hits.first?.start == 1, "the page with its own text is read")
        let retryPages = SequencedPages([ReadingFixture.ocr(["Closing balance 400,000.00"])])
        _ = await f.store.readEvidence(m.id, with: CaseLocalReader(pages: retryPages, speech: nil), as: f.owner, at: at(5))
        #expect(retryPages.calls == 0, "a partly read part is not re-scheduled automatically")
        _ = await f.store.retryIncompletePages(m.id, with: CaseLocalReader(pages: retryPages, speech: nil), as: f.owner, at: at(6))
        #expect(retryPages.calls == 1, "only the incomplete page")
        #expect(await f.store.readingDrafts(of: m.id, as: f.owner).value?.map(\.pages) == [[2]])
        let db = try #require(await f.store.database)
        #expect(try db.query("SELECT COUNT(*) FROM text_versions WHERE evidence_id = ?;", [.text(m.id.uuidString)]).first?.i(0) == 2, "earlier attempt kept beside the retry's")

        // A locked PDF: said to be locked, nothing rendered.
        let locked = try ReadingFixture.pdf(["Confidential schedule of payments for March"], password: "secret")
        let l = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Locked schedule", parts: [try SliceFixture.data(locked, f.dir, "pdf")]),
                                                     to: c.id, as: f.owner).value)
        let lockedPages = SequencedPages([])
        let le = try #require(await f.store.readEvidence(l.id, with: CaseLocalReader(pages: lockedPages, speech: nil), as: f.owner, at: at(7)).value)
        #expect(le.reason == CaseReadReason.locked.rawValue && lockedPages.calls == 0)
        // A video: needs the Mac.
        let video = try #require(try await f.store.admit(CaseStoreFixture.input(.video, "CCTV clip", parts: [try SliceFixture.data(Data("fake-video".utf8), f.dir, "mov")]),
                                                         to: c.id, as: f.owner).value)
        #expect(await f.store.readEvidence(video.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner).value?.reason == CaseReadReason.needsMac.rawValue)
        #expect(await f.store.addManualText(video.id, part: 1, place: .page(1), text: "x", language: "en", as: f.owner).unavailable?.intended == "time",
                "a recording needs its time range")
    }

    @Test("v5 → v6: every earlier reading stays current case text, a rollback copy is made, the review tables exist")
    func migrationFromV5() async throws {
        let root = try CaseStoreFixture.root("w1-v6"); defer { try? FileManager.default.removeItem(at: root) }
        let key = Data((0..<32).map { UInt8($0 * 3 % 256) })
        let path = root.appendingPathComponent(CaseStore.databaseName).path
        let caseID = UUID().uuidString, ev = UUID().uuidString, tv = UUID().uuidString
        let sha = String(repeating: "a", count: 64)
        do {
            let db = try CaseSQL(path: path, key: key)
            for (v, script) in CaseStoreSchema.migrations where v <= 5 { try db.exec(script) }
            try db.exec("PRAGMA user_version = 5;")
            try db.exec("INSERT INTO cases (id, created_at, created_by, created_tz) VALUES (?, 1, 'Asha', 'UTC');", [.text(caseID)])
            try db.exec("INSERT INTO case_members (case_id, actor, role, granted_at, granted_by) VALUES (?, 'Asha', 'owner', 1, 'Asha');", [.text(caseID)])
            try db.exec("""
                INSERT INTO evidence (id, case_id, kind, title, origin, collector, acquired_at, acquired_tz, raw_camera_original, capture_note, created_at)
                VALUES (?, ?, 'file', 'Old memo', 'received', 'Asha', 1, 'UTC', 0, '', 1);
                """, [.text(ev), .text(caseID)])
            try db.exec("INSERT INTO source_versions (id, evidence_id, version, part, object_file, sha256, byte_size, created_at) VALUES (?, ?, 1, 1, 'old-1.kenc', ?, 10, 1);",
                        [.text(UUID().uuidString), .text(ev), .text(sha)])
            try db.exec("""
                INSERT INTO text_versions (id, evidence_id, case_id, version, part, part_sha, method, language, status, reason, derivative_id, actor, at)
                VALUES (?, ?, ?, 1, 1, ?, 'plainText', 'en', 'read', NULL, NULL, 'Asha', 2);
                """, [.text(tv), .text(ev), .text(caseID), .text(sha)])
            try db.exec("""
                INSERT INTO passages (id, text_version_id, evidence_id, case_id, part_sha, locator, start, end, ordinal, text, folded)
                VALUES (?, ?, ?, ?, ?, 'row', 1, 1, 0, 'Supplier paid once', 'supplier paid once');
                """, [.text(UUID().uuidString), .text(tv), .text(ev), .text(caseID), .text(sha)])
        }
        let store = CaseStore(root: root, keyring: MemoryCaseKeyring(key))
        #expect(await store.open() == .ready)
        #expect(try #require(await store.lastRollbackCopy).lastPathComponent == CaseStore.databaseName + ".before-v\(CaseStoreSchema.latest)")
        let db = try #require(await store.database)
        #expect(try db.query("PRAGMA user_version;").first?.i(0) == CaseStoreSchema.latest)
        #expect(["pages_json", "review", "text_digest"].allSatisfy { col in (try? db.query("PRAGMA table_info(text_versions);").compactMap { $0.s(1) }.contains(col)) == true })
        #expect(try db.query("SELECT COUNT(*) FROM reading_current;").first?.i(0) == 0)
        let asha = CaseActor(name: "Asha")
        let caseUUID = try #require(UUID(uuidString: caseID))
        #expect(await store.findPassages("paid once", in: caseUUID, as: asha).value?.hits.count == 1, "an earlier reading stays current")
        #expect(await store.coverage(of: caseUUID, as: asha).value?.entries.first?.status == .read)
        await store.close()
    }
}
#endif
