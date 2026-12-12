//
//  GapReviewE06Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E06 — repair a failed import where the person sees it. Each file not read gets the remedies its
//  reason allows (Retry reading, Choose a clearer copy, Request the missing page, Record limitation); a deliberate decision
//  (a duplicate, an excluded document) is not a technical failure and is never retried; after a repair the counts are read
//  again, the answers given while the document could not be read are named with a recheck, and "no match in the readable
//  material" is never said as "it did not happen".
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E06 — repair a failed import where it is shown")
struct GapReviewE06Tests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func source(_ path: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    @Test("A duplicate, an unreadable scan and a readable document: only the scan gets remedies, matched to its reason; the duplicate is a decision")
    func remediesFollowTheReason() {
        let scan = UUID()
        var r = CaseDocumentsAddReceipt()
        r.added = ["invoice.pdf"]
        r.notRead = [.init(name: "scan-march.pdf", reason: "text recognition (OCR) failed", sourceVersionID: scan)]
        r.alreadyDecided = ["invoice copy.pdf"]
        let items = ImportRepair.items(receipt: r, excluded: [])
        #expect(items.count == 2, "a readable document listed for repair")
        let s = try? #require(items.first { $0.name == "scan-march.pdf" })
        #expect(s?.problem == .unreadable && s?.remedies == [.retryReading, .clearerCopy, .recordLimitation])
        #expect(s?.isTechnicalFailure == true)
        let dup = items.first { $0.name == "invoice copy.pdf" }
        #expect(dup?.problem == .deliberate && dup?.remedies == [] && dup?.isTechnicalFailure == false)
        #expect(dup?.note?.contains("not read again") == true)
    }

    @Test("Each recorded reason has its own remedies: missing pages can be requested; a password or a format needs another copy; nothing retries what cannot change")
    func reasonTable() {
        #expect(ImportRepair.classify("some pages could not be read (text recognition failed)") == .partial)
        #expect(ImportRepair.remedies(.partial).first == .requestMissingPage)
        #expect(ImportRepair.classify("password-protected") == .protected)
        #expect(!ImportRepair.remedies(.protected).contains(.retryReading))
        #expect(ImportRepair.remedies(.protected).contains(.clearerCopy))
        #expect(ImportRepair.classify("unsupported file type") == .unsupported)
        #expect(ImportRepair.classify("waiting to be read") == .transient)
        #expect(ImportRepair.remedies(.transient).first == .retryReading)
        #expect(ImportRepair.classify("too large") == .tooLarge && !ImportRepair.remedies(.tooLarge).contains(.retryReading))
        #expect(ImportRepair.classify("skipped for safety") == .safety && ImportRepair.remedies(.safety) == [.recordLimitation])
        #expect(ImportRepair.classify("the file is damaged") == .unreadable)
        // Every remedy is offered with a label in the catalogue.
        for remedy in ImportRemedy.allCases { #expect(!remedy.label.isEmpty) }
    }

    @Test("A document excluded from the case is never retried — not offered, and refused if asked")
    func excludedNeverRetried() {
        let excluded = UUID()
        var r = CaseDocumentsAddReceipt()
        r.notRead = [.init(name: "excluded.pdf", reason: "text recognition (OCR) failed", sourceVersionID: excluded)]
        let items = ImportRepair.items(receipt: r, excluded: [excluded])
        #expect(items.first?.problem == .deliberate && items.first?.remedies == [])
        #expect(!ImportRepair.mayRetry(excluded, inCase: [UUID()]))
        #expect(ImportRepair.mayRetry(excluded, inCase: [excluded]))
        // Coverage entries carry their version so the overview offers the same remedies.
        let entry = CaseCoverageReadout.Entry(name: "scan.pdf", status: .notRead, reason: "text recognition (OCR) failed", sourceVersionID: UUID())
        #expect(ImportRepair.item(entry, excluded: [])?.remedies.contains(.retryReading) == true)
        #expect(ImportRepair.item(entry, excluded: [entry.sourceVersionID!])?.remedies == [])
    }

    @Test("After a repair: the counts before and after, the answers given meanwhile named for a recheck, unrelated documents untouched")
    func afterRepair() {
        let before = CaseCoverageReadout(read: 2, entries: [.init(name: "scan-march.pdf", status: .notRead, reason: "text recognition (OCR) failed"),
                                                            .init(name: "locked.pdf", status: .notRead, reason: "password-protected")], notes: [])
        let after = CaseCoverageReadout(read: 3, entries: [.init(name: "locked.pdf", status: .notRead, reason: "password-protected")], notes: [])
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let conv = UUID()
        let turns = [
            ConversationTurn(conversationID: conv, ordinal: 0, role: .user, body: "Was INV-2041 paid twice?", createdAt: t0),
            ConversationTurn(conversationID: conv, ordinal: 1, role: .assistant, body: "No second payment was found.", createdAt: t0.addingTimeInterval(5)),
            ConversationTurn(conversationID: conv, ordinal: 2, role: .user, body: "Later question", createdAt: t0.addingTimeInterval(500)),
            ConversationTurn(conversationID: conv, ordinal: 3, role: .assistant, body: "Answer after", createdAt: t0.addingTimeInterval(505)),
        ]
        let result = ImportRepair.outcome(name: "scan-march.pdf", before: before, after: after, turns: turns, repairedAt: t0.addingTimeInterval(100))
        #expect(result.repaired)
        #expect(result.countsLine.contains("2") && result.countsLine.contains("3"))
        #expect(result.affectedQuestions == ["Was INV-2041 paid twice?"], "an answer given after the repair, or none, was named")
        #expect(result.stillNotRead == ["locked.pdf"], "an unrelated document changed")
        let notFixed = ImportRepair.outcome(name: "scan-march.pdf", before: before, after: before, turns: turns, repairedAt: t0.addingTimeInterval(100))
        #expect(!notFixed.repaired && notFixed.affectedQuestions.isEmpty)
    }

    @Test("No match in the readable material is not 'it did not happen' — said beside the documents not read")
    func negativeScope() {
        let line = ImportRepair.negativeScope(notRead: 2)
        #expect(line?.contains("readable") == true && line?.contains("not that it did not happen") == true)
        #expect(ImportRepair.negativeScope(notRead: 0) == nil)
    }

    @Test("Wiring: the receipt and the overview show the remedies beside each file; retry goes through the reader and keeps the original; a page request is a draft, never sent")
    func wiring() {
        let views = Self.source("Kalsmritikosh/UI/ImportRepairViews.swift")
        #expect(views.contains("reprocess(sourceVersionID:") && views.contains("ensureUpgrade"))
        #expect(views.contains("mayRetry"))
        #expect(views.contains("createEvidenceRequest") && !views.contains("send("))
        #expect(views.contains("logAction") && views.contains("NSOpenPanel"))
        #expect(views.contains("SearchHandoff"))
        let chrome = Self.source("Kalsmritikosh/UI/CaseWorkspaceChrome.swift")
        #expect(chrome.contains("ImportRepairList"))
        let file = Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(file.contains("ImportRepairList(") && file.contains("negativeScope"))
    }
}
