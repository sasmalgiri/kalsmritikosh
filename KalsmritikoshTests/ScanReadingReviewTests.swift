//
//  ScanReadingReviewTests.swift
//  KalsmritikoshTests
//
//  Evidence reading W7 (owner 2026-12-18; Human Review brief §3) — the Mac review queue and review screen over the W2
//  approval core: the case's OCR pages appear in the queue (registered without a question being asked) with their state;
//  Approve needs the whole-page check and text; an edit is saved as a new revision (parent = the reading shown, with its
//  reason) and exactly that revision is approved; a failed approval keeps the typed text and the retry reuses the same
//  operation and revision; hold and withdraw need a reason; the review screen renders.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import PDFKit
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Evidence reading W7 — scan reading review queue and screen")
struct ScanReadingReviewTests {
    typealias T = TranscriptionReviewTests

    static func model(_ r: T.Rig, _ caseID: UUID, versions: Set<UUID>,
                      original: (@Sendable (UUID) async throws -> ScanReviewOriginal)? = nil) -> ScanReadingReviewModel {
        ScanReadingReviewModel(caseID: caseID, actor: "Reviewer", database: r.db, scope: { _ in versions }, original: original)
    }

    @Test("The queue: a case's OCR page is registered and listed as unverified with its document, page and method; born-digital pages are not listed")
    func queue() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "Cover\n\nReceived 12,950.00", blocks: [("Cover", "native", 1), ("Received 12,950.00", "ocr", 2)])
        let m = Self.model(r, caseID, versions: [scan.version])
        await m.load()
        #expect(m.loadError == nil)
        #expect(m.rows.count == 1)
        let row = try #require(m.rows.first)
        #expect(row.occurrence.span == .page(2) && row.state == .unverified && row.methodLabel == "OCR" && row.pageLabel == "Page 2")
        #expect(row.documentName.hasSuffix(".pdf"))
        #expect(m.pendingCount == 1)
        #expect(ScanReadingReviewModel.methodLabel(.ai) == "AI reading" && ScanReadingReviewModel.methodLabel(.manual) == "Typed")
        // The consent sheet's line names the waiting page.
        let line = await AppState.scanPagesAwaitingReview(caseID: caseID, drafts: TranscriptionDraftReader(database: r.db))
        // Subject cases (2026-12-22): said of every kind of machine reading, not only scans.
        #expect(line.first?.reason?.contains("1 machine readings (scans, photos, handwriting or recordings) are waiting") == true)
    }

    @Test("Approve: needs the page check and text; an edit becomes a new revision (parent = shown, reason kept) and that revision is approved and read by the case")
    func approveEdited() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Amount 12,950.00 released", "ocr", nil)])
        let m = Self.model(r, caseID, versions: [scan.version])
        await m.load()
        await m.reviewNext()
        let shown = try #require(m.selected?.revision)
        #expect(m.editorText == "Amount 12,950.00 released")
        // Without the check nothing happens.
        #expect(!m.canApprove)
        await m.approve()
        #expect(try await T.count(r.db, "SELECT COUNT(*) FROM transcription_decisions;") == 0)
        m.editorText = "Amount 12,450.00 not released"
        m.editReason = "digit misread; missed word"
        #expect(m.edited && !m.canApprove)
        m.confirmed = true
        #expect(m.canApprove)
        await m.approve()
        #expect(m.error == nil, "\(m.error ?? "")")
        #expect(m.notice == "Approved — this page's text is now used in the case.")
        #expect(m.selected?.state == .approved)
        let approved = try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version)
        #expect(approved.map(\.text) == ["Amount 12,450.00 not released"])
        let first = try #require(approved.first)
        let rev = try #require(try await r.review.revision(id: first.revisionID))
        #expect(rev.parentRevisionID == shown.id && rev.pageChecked && rev.method == .reviewer && rev.actor == "Reviewer")
        #expect(rev.edits == [TranscriptionEdit(original: "Amount 12,950.00 released", replacement: "Amount 12,450.00 not released",
                                                reason: "digit misread; missed word")])
        #expect(try await T.caseText(r, caseID, scan).contains("12,450.00 not released"))
        #expect(m.pendingCount == 0)
        // An approved page with unchanged text is not approved again.
        m.confirmed = true
        #expect(!m.canApprove)
    }

    @Test("A failed approval keeps the typed text; the retry reuses the same operation and revision and commits once; unresolved marks are refused")
    func failureKeepsText() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Cheque 004512 [illegible]", "ocr", nil)])
        let m = Self.model(r, caseID, versions: [scan.version])
        await m.load()
        await m.reviewNext()
        m.confirmed = true
        #expect(m.unresolvedMarks == 1)
        await m.approve()
        #expect(m.error == TranscriptionReviewError.unresolvedMarks(1).errorDescription)
        m.editorText = "Cheque 004512 Sen"
        await TranscriptionReviewFaults.$failAfterPointer.withValue(true) { await m.approve() }
        #expect(m.error == TranscriptionReviewError.injectedFailure.errorDescription)
        #expect(m.editorText == "Cheque 004512 Sen", "the typed text must survive a failure")
        let attempt = try #require(m.attempt)
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).isEmpty)
        await m.approve()
        #expect(m.error == nil)
        let decisions = try await r.review.decisions(occurrenceID: attempt.occurrenceID)
        #expect(decisions.map(\.id) == [attempt.operationID])
        #expect(decisions.first?.revisionID == attempt.revision.id)
        #expect(try await T.count(r.db, "SELECT COUNT(*) FROM transcription_revisions WHERE actor = 'Reviewer' AND text = 'Cheque 004512 Sen';") == 1)
    }

    @Test("Hold needs a reason and shows On hold; Withdraw stops an approved page at once")
    func holdAndWithdraw() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Total due 8,400", "ocr", nil)])
        let m = Self.model(r, caseID, versions: [scan.version])
        await m.load()
        await m.reviewNext()
        await m.hold()
        #expect(m.error == TranscriptionReviewError.reasonRequired.errorDescription)
        m.holdReason = "page cut off at the bottom"
        await m.hold()
        #expect(m.selected?.state == .onHold(reason: "page cut off at the bottom"))
        #expect(m.pendingCount == 0)
        m.confirmed = true
        await m.approve()
        #expect(m.selected?.state == .approved)
        #expect(try await T.caseText(r, caseID, scan).contains("Total due 8,400"))
        m.withdrawReason = "total misread"
        await m.withdraw()
        #expect(m.error == nil)
        #expect(m.selected?.state == .unverified)
        #expect(!(try await T.caseText(r, caseID, scan)).contains("8,400"))
    }

    @Test("The original page: a PDF page is drawn; a missing page or an unopenable original is said plainly")
    func originalPage() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", blocks: [("Signed A. Bose", "ocr", 1)])
        let pdf = Self.onePagePDF()
        let m = Self.model(r, caseID, versions: [scan.version]) { _ in ScanReviewOriginal(data: pdf, type: .pdf, fileName: "scan.pdf") }
        await m.load()
        await m.reviewNext()
        #expect(m.pageImage != nil && m.pageNote == nil)
        #expect(ScanReadingReviewModel.render(ScanReviewOriginal(data: pdf, type: .pdf, fileName: "x.pdf"), page: 2) == nil)
        struct Gone: Error {}
        let failing = Self.model(r, caseID, versions: [scan.version]) { _ in throw Gone() }
        await failing.load()
        await failing.reviewNext()
        #expect(failing.pageImage == nil)
        #expect(failing.pageNote?.contains("could not be opened") == true)
    }

    @Test("Render: the review screen draws (original left, reading right, check and buttons below) at its minimum size")
    func render() async throws {
        let r = try await T.rig()
        let caseID = try await T.makeCase(r)
        let scan = try await T.makeDoc(r.db, content: "", blocks: [("Signed A. Bose", "ocr", 1)])
        let pdf = Self.onePagePDF()
        let m = Self.model(r, caseID, versions: [scan.version]) { _ in ScanReviewOriginal(data: pdf, type: .pdf, fileName: "scan.pdf") }
        await m.load()
        await m.reviewNext()
        let image = try #require(Self.renderInWindow(ScanReadingReviewScreen(model: m), size: CGSize(width: 900, height: 600)))
        #expect(image.pixelsWide >= 900 && image.pixelsHigh >= 600)
        #expect(ScanReadingReviewScreen.readingTitle(.unverified) == "Scan reading · Unverified")
    }

    /// The screen as the app shows it: hosted in an off-screen window and drawn into a bitmap (ImageRenderer cannot tear
    /// down a screen holding AppKit text fields).
    static func renderInWindow<V: View>(_ view: V, size: CGSize) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        defer { window.contentView = nil; window.close() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    static func onePagePDF() -> Data {
        let image = NSImage(size: NSSize(width: 200, height: 260), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            NSColor.black.setFill(); NSRect(x: 20, y: 200, width: 160, height: 12).fill()
            return true
        }
        let doc = PDFDocument()
        if let page = PDFPage(image: image) { doc.insert(page, at: 0) }
        return doc.dataRepresentation() ?? Data()
    }
}

#endif