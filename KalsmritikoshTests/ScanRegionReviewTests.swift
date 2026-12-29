//
//  ScanRegionReviewTests.swift
//  KalsmritikoshTests
//
//  Evidence reading W7 (owner 2026-12-20; Human Review brief §3.3–3.4) — region marking in scan review and the two page
//  outcomes: machine-read line boxes link both ways with the reading and marks round-trip through the reviewer's revision
//  and the approval's region checks; "Remove spurious text" and "Add missed text" change the approved text; crossed-out
//  and unclear marks block approval until resolved (re-counted by the repository, not taken from the client); "Request a
//  better copy" makes a linked case evidence request and holds the page in one transaction, and a copy received against
//  it is offered for review; "No readable text" is recorded as checked with no text and stays out of the case; v238; the
//  review screen renders with regions.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Evidence reading W7 — region marking, better copy, no readable text (v238)")
struct ScanRegionReviewTests {
    typealias T = TranscriptionReviewTests

    /// A picture with two OCR lines whose Vision boxes are recorded (normalised, bottom-left origin).
    static func pictureWithLines(_ r: T.Rig) async throws -> T.Doc {
        let doc = try await T.makeDoc(r.db, content: "", sourceType: "png")
        let lines: [(String, [Double])] = [("Received 12,950.00 from R. Sen", [0.1, 0.8, 0.6, 0.05]),
                                           ("Signed A. Bose", [0.1, 0.6, 0.3, 0.05])]
        for (i, line) in lines.enumerated() {
            let block = UUID()
            let attrs = "{\"regionNormalized\":[\(line.1.map { String($0) }.joined(separator: ","))]}"
            try await r.db.exec("""
                INSERT INTO evidence_blocks (id, document_id, source_version_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method,
                    extraction_confidence, attributes)
                VALUES (?,?,?,?,'paragraph',?,?,?,'ocr',0.7,?);
                """, [.uuid(block), .uuid(UUID()), .uuid(doc.version), .integer(Int64(i)), .text(line.0), .text(line.0),
                      .text("{\"line\":\(i)}"), .text(attrs)])
            try await r.db.exec("INSERT INTO evidence_block_objects (evidence_block_id, knowledge_object_id, linked_at) VALUES (?,?,0);",
                                [.uuid(block), .uuid(doc.object)])
        }
        return doc
    }

    static func opened(_ r: T.Rig, _ caseID: UUID, _ doc: T.Doc) async -> ScanReadingReviewModel {
        let m = ScanReadingReviewTests.model(r, caseID, versions: [doc.version])
        await m.load()
        await m.reviewNext()
        return m
    }

    @Test("Region link round trip: line boxes from the reader's boxes (never invented), line ↔ text both ways, marks saved with the revision and recorded as region checks")
    func regionRoundTrip() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let m = await Self.opened(r, caseID, doc)
        #expect(m.editorText == "Received 12,950.00 from R. Sen\nSigned A. Bose")
        let boxes = m.lineBoxes
        #expect(boxes.count == 2)
        let first = try #require(boxes.first)
        // Bottom-left Vision box (y 0.8, h 0.05) → top-left y 0.15.
        #expect(abs(first.region.y - 0.15) < 1e-9 && abs(first.region.x - 0.1) < 1e-9)
        // Box → text.
        m.selectLine(first.id)
        #expect(m.editorFocus?.range == NSRange(location: 0, length: 30))
        // Text → box: the caret in the second line lights its box.
        m.editorSelectionChanged(NSRange(location: 34, length: 0))
        #expect(m.selectedLineID == boxes[1].id)
        // A click on the page selects the line under it.
        m.drewRegion(TranscriptionRegion(x: 0.2, y: 0.17, width: 0, height: 0))
        #expect(m.selectedLineID == first.id)
        // A drawn region marked crossed out, resolved, and approved.
        let drawn = TranscriptionRegion(x: 0.5, y: 0.5, width: 0.2, height: 0.1)
        m.drewRegion(drawn)
        #expect(m.pendingRegion == drawn && m.markRegion == drawn)
        m.markText = "Signed A. Bose"
        #expect(m.addMark(.crossedOut) == nil)
        let mark = try #require(m.marks.first)
        #expect(mark.region == drawn && mark.blocksApproval && m.unresolvedMarks == 1)
        m.resolutionText = "A. Bose"
        m.resolveMark(mark.id)
        #expect(m.editorText == "Received 12,950.00 from R. Sen\n[crossed out: A. Bose]")
        #expect(m.unresolvedMarks == 0)
        m.confirmed = true
        await m.approve()
        #expect(m.error == nil, "\(m.error ?? "")")
        let approved = try #require(try await r.resolver.approved(caseID: caseID, sourceVersionID: doc.version).first)
        let rev = try #require(try await r.review.revision(id: approved.revisionID))
        #expect(rev.regions.count == 1 && rev.regions[0].id == mark.id && rev.regions[0].region == drawn && !rev.regions[0].blocksApproval)
        // The decision records the mark (its place and digests — not its words).
        let checksJSON = try #require(try await r.db.query("SELECT region_checks_json FROM transcription_decisions WHERE id = ?;", [.uuid(approved.decisionID)]).first?.string(0))
        let checks = try JSONDecoder().decode([TranscriptionRegionCheck].self, from: Data(checksJSON.utf8))
        #expect(checks.map(\.markID) == [mark.id] && checks[0].resolved && checks[0].region == drawn)
        #expect(!checksJSON.contains("Bose"))
        // Reopened, the page shows its marks again.
        await m.select(m.selectedID)
        #expect(m.marks == rev.regions)
    }

    @Test("Without recorded line places no box is shown (the reviewer locates the text); a PDF page-space box is placed by the page size")
    func noInventedBoxes() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Total due 8,400", "ocr", nil)])
        let m = await Self.opened(r, caseID, doc)
        #expect(m.lineBoxes.isEmpty)
        let line = TranscriptionLineRegion(id: "x", text: "t", box: [100, 600, 200, 20], space: .pagePointsBottomLeft)
        #expect(line.region(pageSize: nil) == nil)
        let placed = try #require(line.region(pageSize: CGSize(width: 500, height: 800)))
        #expect(abs(placed.x - 0.2) < 1e-9 && abs(placed.y - 0.225) < 1e-9 && abs(placed.width - 0.4) < 1e-9)
    }

    @Test("Remove spurious text: needs a reason; the words leave the approved text; the mark is kept with the revision")
    func spuriousRemoval() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let m = await Self.opened(r, caseID, doc)
        let second = m.lineBoxes[1]
        m.selectLine(second.id)
        #expect(m.addMark(.spuriousText) != nil, "a removal needs its reason")
        #expect(m.marks.isEmpty && m.editorText.contains("Signed A. Bose"))
        m.markReason = "stamp bleed-through from the next page"
        #expect(m.addMark(.spuriousText) == nil)
        #expect(!m.editorText.contains("Bose"))
        m.confirmed = true
        await m.approve()
        #expect(m.error == nil, "\(m.error ?? "")")
        let text = try await T.caseText(r, caseID, doc)
        #expect(text.contains("12,950.00") && !text.contains("Bose"))
        let approved = try #require(try await r.resolver.approved(caseID: caseID, sourceVersionID: doc.version).first)
        let rev = try #require(try await r.review.revision(id: approved.revisionID))
        #expect(rev.regions.map(\.kind) == [.spuriousText] && rev.regions[0].text == "Signed A. Bose"
                && rev.regions[0].reason == "stamp bleed-through from the next page" && rev.regions[0].region == second.region)
        #expect(rev.edits.first?.original.contains("Bose") == true)
    }

    @Test("Add missed text: the typed words are added at the caret with their region and reach the approved text")
    func missedText() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let m = await Self.opened(r, caseID, doc)
        #expect(m.addMark(.missedText) != nil, "missed text needs its words")
        m.drewRegion(TranscriptionRegion(x: 0.1, y: 0.9, width: 0.5, height: 0.05))
        m.markText = "not"
        m.editorSelectionChanged(NSRange(location: (m.editorText as NSString).length, length: 0))
        m.drewRegion(TranscriptionRegion(x: 0.1, y: 0.9, width: 0.5, height: 0.05))
        #expect(m.addMark(.missedText) == nil)
        #expect(m.editorText == "Received 12,950.00 from R. Sen\nSigned A. Bose\nnot")
        m.confirmed = true
        await m.approve()
        #expect(m.error == nil, "\(m.error ?? "")")
        #expect(try await T.caseText(r, caseID, doc).contains("Signed A. Bose\nnot"))
        let approved = try #require(try await r.resolver.approved(caseID: caseID, sourceVersionID: doc.version).first)
        #expect(try await r.review.revision(id: approved.revisionID)?.regions.first?.kind == .missedText)
    }

    @Test("Crossed-out and unclear marks block approval until resolved — in the model and in the repository (the client's count is not trusted)")
    func marksBlockApproval() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let m = await Self.opened(r, caseID, doc)
        m.selectLine(m.lineBoxes[0].id)
        m.markText = "12,950.00"
        #expect(m.addMark(.unclear) == nil)
        m.confirmed = true
        await m.approve()
        #expect(m.error == TranscriptionReviewError.unresolvedMarks(1).errorDescription)
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: doc.version).isEmpty)
        // An unclear mark resolves only to words.
        let unclear = try #require(m.marks.first)
        #expect(m.resolveMark(unclear.id) != nil && m.marks[0].blocksApproval)
        m.resolutionText = "12,450.00"
        m.resolveMark(unclear.id)
        #expect(m.editorText.hasPrefix("Received 12,450.00 from"))
        await m.approve()
        #expect(m.error == nil, "\(m.error ?? "")")
        #expect(try await T.caseText(r, caseID, doc).contains("12,450.00"))
        // The repository counts saved marks itself: a revision claiming 0 unresolved with an unresolved crossed-out mark is refused.
        let occ = try #require(m.selected?.occurrence)
        let blocked = try await r.review.saveRevision(caseID: caseID, occurrenceID: occ.id, text: "Received 12,450.00 from R. Sen",
                                                      regions: [TranscriptionRegionMark(kind: .crossedOut, region: nil, text: "R. Sen")],
                                                      pageChecked: true, unresolvedCount: 0, actor: "Reviewer")
        await #expect(throws: TranscriptionReviewError.unresolvedMarks(1)) {
            try await r.review.approve(T.approveRequest(caseID, occ, blocked, doc))
        }
    }

    @Test("Request a better copy: a linked evidence request (prefilled) and the page on hold in one transaction; a retry returns the same; a received copy is offered for review")
    func betterCopy() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let m = await Self.opened(r, caseID, doc)
        let row = try #require(m.selected)
        #expect(m.copyRequestText == "Better copy of \(row.documentName), page 1 — the scan is unreadable")
        await m.requestBetterCopy()
        #expect(m.error == nil, "\(m.error ?? "")")
        let held = try #require(m.selected)
        #expect(held.state == .onHold(reason: "Waiting for a better copy — the scan is unreadable"))
        #expect(held.outcome?.kind == .betterCopyRequested && m.pendingCount == 0 && !m.canRequestBetterCopy)
        let analysis = InvestigationAnalysisRepository(database: r.db)
        let requests = try await analysis.requests(caseID: caseID)
        let request = try #require(requests.first)
        #expect(requests.count == 1 && request.id == held.outcome?.requestID && request.description == m.copyRequestText)
        #expect(try await analysis.items(requestID: request.id).map(\.label) == ["\(row.documentName), Page 1"])
        #expect(!(try await T.caseText(r, caseID, doc)).contains("12,950"))
        // The same operation again: the first outcome and the same request — nothing new.
        let decision = try #require(held.outcome?.decisionID)
        let again = try await r.review.requestBetterCopy(
            TranscriptionWithdrawalRequest(operationID: decision, caseID: caseID, occurrenceID: held.id, action: .hold, baseGeneration: 0,
                                           actor: "Reviewer", role: "reviewer", reason: "Waiting for a better copy — the scan is unreadable"),
            details: EvidenceRequestDetails(description: "x"))
        #expect(again.outcome == .alreadyRecorded(decisionID: decision, generation: 1) && again.requestID == request.id)
        #expect(try await analysis.requests(caseID: caseID).count == 1)
        // A failed write makes neither the request nor the hold.
        let other = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Faint total", "ocr", nil)])
        let (occ2, _) = try await T.suggest(r, caseID, other, text: "Faint total")
        await #expect(throws: (any Error).self) {
            try await r.review.requestBetterCopy(
                TranscriptionWithdrawalRequest(operationID: UUID(), caseID: caseID, occurrenceID: occ2.id, action: .hold, baseGeneration: 0,
                                               actor: "Reviewer", role: "reviewer", reason: "unreadable"),
                details: EvidenceRequestDetails(description: "   "))
        }
        #expect(try await analysis.requests(caseID: caseID).count == 1)
        #expect(try await r.review.decisions(occurrenceID: occ2.id).isEmpty)
        // A copy received against the request is offered; "Review the new copy" opens its page.
        let copy = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Received 12,450.00 from R. Sen", "ocr", nil)])
        _ = try await analysis.linkReceipt(requestID: request.id, itemID: nil, sourceVersionID: copy.version, knowledgeObjectID: copy.object,
                                           origin: .manual, note: nil, actor: "Reviewer", at: Date())
        await m.load(register: false)
        await m.select(held.id)
        #expect(m.selected?.receivedCopies.map(\.sourceVersionID) == [copy.version])
        await m.reviewNext()
        await m.select(held.id)
        await m.reviewReceivedCopy()
        #expect(m.selected?.occurrence.sourceVersionID == copy.version)
        #expect(m.editorText == "Received 12,450.00 from R. Sen")
        // The earlier page stays on hold.
        #expect(m.rows.first { $0.id == held.id }?.outcome?.kind == .betterCopyRequested)
    }

    @Test("No readable text: needs the page check; recorded as checked with no text (not approval); excluded from the case and counted apart")
    func noReadableText() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("~~ ;; ~~", "ocr", nil)])
        let m = await Self.opened(r, caseID, doc)
        #expect(!m.canRecordNoText)
        await m.recordNoReadableText()
        #expect(try await T.count(r.db, "SELECT COUNT(*) FROM transcription_decisions;") == 0)
        m.confirmed = true
        await m.recordNoReadableText()
        #expect(m.error == nil, "\(m.error ?? "")")
        let row = try #require(m.selected)
        #expect(row.state == .noReadableText && row.state.label == "Checked: no readable text" && !row.state.awaiting)
        #expect(m.pendingCount == 0)
        let decisions = try await r.review.decisions(occurrenceID: row.id)
        #expect(decisions.map(\.action) == [.hold] && decisions[0].reason == "No readable text on this page" && decisions[0].revisionID == nil)
        #expect(try await r.review.pageOutcomes(occurrenceID: row.id).map(\.kind) == [.noReadableText])
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: doc.version).isEmpty)
        #expect(!(try await T.caseText(r, caseID, doc)).contains("~~"))
        let summary = try await r.review.publicationSummary(caseID: caseID, sourceVersionID: doc.version)
        #expect(summary.noReadableText == 1 && summary.onHold == 0 && summary.awaitingReview == 0 && summary.approved == 0)
        // The consent sheet's waiting line no longer counts it.
        #expect(await AppState.scanPagesAwaitingReview(caseID: caseID, drafts: TranscriptionDraftReader(database: r.db)).isEmpty)
        // An operation id already used for a plain hold is not turned into this outcome.
        let other = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("x", "ocr", nil)])
        let (occ2, _) = try await T.suggest(r, caseID, other, text: "x")
        let op = UUID()
        let hold = TranscriptionWithdrawalRequest(operationID: op, caseID: caseID, occurrenceID: occ2.id, action: .hold, baseGeneration: 0,
                                                  actor: "Reviewer", role: "reviewer", reason: "torn")
        _ = try await r.review.withdraw(hold)
        await #expect(throws: TranscriptionReviewError.operationIDReused) { try await r.review.recordNoReadableText(hold) }
    }

    @Test("v238: a v237 ledger migrates; an outcome needs a hold of its page; region marks are fixed except by a person erasure")
    func migration238() async throws {
        let r = try await T.rig(atVersion: 237)
        #expect(!(try await MigrationFixtureBuilder.tableExists(r.db, "transcription_page_outcomes")))
        try await SchemaMigrations.migrate(r.db)
        #expect(try await MigrationFixtureBuilder.tableExists(r.db, "transcription_page_outcomes"))
        #expect(try await T.count(r.db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name = 'transcription_page_outcomes';") == 1)
        let caseID = try await T.makeCase(r)
        let doc = try await T.makeDoc(r.db, content: "", sourceType: "png")
        let (occ, draft) = try await T.suggest(r, caseID, doc, text: "Paid 400")
        let rev = try await T.checked(r, caseID, occ, try #require(draft).text)
        let approval = try await r.review.approve(T.approveRequest(caseID, occ, rev, doc))
        // An approval is not a hold: no outcome may name it.
        await #expect(throws: (any Error).self) {
            try await r.db.exec("INSERT INTO transcription_page_outcomes (decision_id, case_id, occurrence_id, kind, actor, created_at) VALUES (?,?,?,'noReadableText','x',0);",
                                [.uuid(approval.decisionID), .uuid(caseID), .uuid(occ.id)])
        }
        await #expect(throws: (any Error).self) {
            try await r.db.exec("UPDATE transcription_revisions SET regions_json = '[]' WHERE id = ?;", [.uuid(rev.id)])
        }
        #expect(CaseDataInventory.entries.contains { $0.table == "transcription_page_outcomes" })
    }

    @Test("Render: the review screen draws with line boxes, a drawn region and marks")
    func renderWithRegions() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let doc = try await Self.pictureWithLines(r)
        let png = Self.pagePNG()
        let m = ScanReadingReviewTests.model(r, caseID, versions: [doc.version]) { _ in ScanReviewOriginal(data: png, type: .png, fileName: "scan.png") }
        await m.load()
        await m.reviewNext()
        #expect(m.pageImage != nil && m.lineBoxes.count == 2)
        m.selectLine(m.lineBoxes[1].id)
        m.markText = "Bose"
        m.addMark(.unclear)
        m.drewRegion(TranscriptionRegion(x: 0.5, y: 0.5, width: 0.3, height: 0.2))
        let image = try #require(ScanReadingReviewTests.renderInWindow(ScanReadingReviewScreen(model: m), size: CGSize(width: 1100, height: 760)))
        #expect(image.pixelsWide >= 1100 && image.pixelsHigh >= 760)
        #expect(ScanReadingReviewScreen.readingTitle(.noReadableText) == "Scan reading · Checked: no readable text")
        #expect(ScanRegionLayer.rect(TranscriptionRegion(x: 0.5, y: 0.25, width: 0.5, height: 0.5), in: CGSize(width: 200, height: 400))
                == CGRect(x: 100, y: 100, width: 100, height: 200))
    }

    static func pagePNG() -> Data {
        let image = NSImage(size: NSSize(width: 200, height: 260), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            NSColor.black.setFill(); NSRect(x: 20, y: 200, width: 120, height: 12).fill()
            return true
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return Data() }
        return data
    }
}

#endif