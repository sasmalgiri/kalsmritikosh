//
//  AIConflictReviewFixesTests.swift
//  KalsmritikoshTests
//
//  Code review of c157aaa6 (2026-11-16): the AI conflict contract's same-figure guard read only the first figure of a
//  quote (a date's day shared by both sides made two different counts "the same figure"), dates were compared by the
//  first one read (pattern order, not text order), and the wrong-person check ran only when the reply named the person
//  (the removed two-sided pass fell back to the batch's subject). Scripted replies only: no model, no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("AI conflict contract — review fixes (figures, dates, the batch's subject)")
struct AIConflictReviewFixesTests {
    typealias F = CaseContradictionFinder

    static func reply(_ conflicts: [[String: Any]]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: ["complete": true, "conflicts": conflicts], options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    static func batch(_ docs: [F.Document], subject: String? = nil) -> F.Batch {
        F.Batch(subject: subject, passages: docs.map { .init(objectID: $0.objectID, text: $0.text) })
    }

    @Test("A count is not read from a date: two counts on the same day, with no values given, are kept")
    func countsSharingADate() {
        let a = F.Document(objectID: UUID(), text: "On 3 March 2024, five victims were reported to the police.")
        let b = F.Document(objectID: UUID(), text: "On 3 March 2024, two victims were reported to the police.")
        let reply = Self.reply([["kind": "count", "description": "Two counts of victims.",
                                 "sides": [["document": 1, "quote": "On 3 March 2024, five victims were reported to the police."],
                                           ["document": 2, "quote": "On 3 March 2024, two victims were reported to the police."]]]])
        let v = AIConflictContract.verify(reply: reply, batch: Self.batch([a, b]), allDocuments: [a, b])
        #expect(v.verified.count == 1, "\(v.dropped)")
        #expect(AIConflictContract.derivedValue(kind: .count, quote: "On 3 March 2024, five victims were reported.") == "five")
        #expect(AIConflictContract.derivedValue(kind: .count, quote: "On 2024-03-03, 12 victims were reported.") == "12")
    }

    @Test("The same figure written two ways is still dropped; different amounts beside a shared number are not")
    func sameFigureReadsEveryFigure() {
        #expect(AIConflictContract.sameFigure(kind: .amountQuantity, values: ["paid $50,000 to 3 men", "paid 50,000 dollars to 4 men"]) != nil)
        #expect(AIConflictContract.sameFigure(kind: .amountQuantity, values: ["Count 3: he paid $500", "Count 3: he paid $700"]) == nil)
        #expect(AIConflictContract.sameFigure(kind: .count, values: ["On 3 March, five victims", "On 3 March, two victims"]) == nil)
        #expect(AIConflictContract.sameFigure(kind: .count, values: ["five victims", "5 victims"]) != nil)
    }

    @Test("Dates: one same date on every side is dropped; several dates are compared whole, not by the first one read")
    func datesComparedWhole() {
        #expect(AIConflictContract.sameFigure(kind: .dateTime, values: ["on 3 March 2024", "on March 3, 2024"]) != nil)
        // The ISO date is read first (pattern order) though it is second in the text; the sides still differ.
        #expect(AIConflictContract.sameFigure(kind: .dateTime, values: ["filed on June 9, 2024 after the 2024-05-01 meeting",
                                                                        "filed on 2024-05-01"]) == nil)
        #expect(AIConflictContract.sameFigure(kind: .dateTime, values: ["on 3 March 2024", "on 5 March 2024"]) == nil)
    }

    @Test("No \"about\" in the reply: the sides are checked against the batch's person, and a side about another Kelly is dropped")
    func batchSubjectFallback() {
        let a = F.Document(objectID: UUID(), text: "Brian M. Kelly, 50, of Boca Raton, received $120,000 from the scheme.")
        let other = F.Document(objectID: UUID(), text: "Michael Kelly, 44, of Miami, received $95,000 from homeowners.")
        let same = F.Document(objectID: UUID(), text: "Kelly received $95,000 from homeowners, according to the plea agreement.")
        func conflict(_ quoteB: String) -> String {
            Self.reply([["kind": "amount_quantity", "description": "Two amounts.",
                         "sides": [["document": 1, "quote": "received $120,000 from the scheme", "value": "$120,000"],
                                   ["document": 2, "quote": quoteB, "value": "$95,000"]]]])
        }
        let wrong = AIConflictContract.verify(reply: conflict("Michael Kelly, 44, of Miami, received $95,000 from homeowners"),
                                              batch: Self.batch([a, other], subject: "Brian M. Kelly"), allDocuments: [a, other])
        #expect(wrong.verified.isEmpty, "\(wrong.verified.map(\.description))")
        #expect(wrong.dropped.contains { $0.contains("Brian M. Kelly") && ($0.hasPrefix("a passage does not name") || $0.hasPrefix("a sentence is about someone else")) },
                "\(wrong.dropped)")
        let right = AIConflictContract.verify(reply: conflict("Kelly received $95,000 from homeowners"),
                                              batch: Self.batch([a, same], subject: "Brian M. Kelly"), allDocuments: [a, same])
        #expect(right.verified.count == 1, "\(right.dropped)")
    }

    // MARK: - Case plan 2026-11-16 (SEARCH-13): a capped run says what it did not compare

    @Test("A run that compared fewer documents than the case holds says so; the AI coverage never says 'every document' then")
    func cappedRunIsDisclosed() {
        var run = CaseContradictionRun()
        run.documents = 400
        run.documentsInCase = 512
        let text = CaseContradictionReviewModel.rulesRunText(run)
        #expect(text.hasPrefix(PlatformWording.device("Compared 400 of this case's 512 documents on this Mac (the other 112 were not compared in this run)")), "\(text)")
        run.documentsInCase = 400
        #expect(CaseContradictionReviewModel.rulesRunText(run).hasPrefix(PlatformWording.device("Compared 400 documents on this Mac")))
        let capped = InvestigationContradictionGapService.coverage(sent: 300, of: 512, withheld: 0, tooLarge: 0, rulesChecked: 400)
        #expect(!capped.contains("every document") && capped.contains("The rules checked 400 of the 512 documents; the other 112 were not compared in this run."), "\(capped)")
        #expect(InvestigationContradictionGapService.coverage(sent: 2, of: 2, withheld: 0, tooLarge: 0, rulesChecked: 2).hasSuffix("The rules checked every document."))
    }

    @Test("SEARCH-13: a capped run offers a continuation from where it stopped; a continuation page says which documents it compared")
    func continuationPages() {
        var run = CaseContradictionRun()
        run.documents = 400; run.documentsInCase = 950
        #expect(run.continuation == 400)
        run.startingAt = 400
        #expect(run.continuation == 800)
        let page = CaseContradictionReviewModel.rulesRunText(run)
        #expect(page.hasPrefix(PlatformWording.device("Compared documents 401–800 of this case's 950 on this Mac: 0 found by the rules. No earlier document shares a name, record identifier or reference with this page")), "\(page)")
        run.carried = 3; run.crossPageFindings = 1
        #expect(CaseContradictionReviewModel.rulesRunText(run).contains("3 earlier documents sharing a name, record identifier or reference with this page were compared with it (1 found that way)"))
        run.carried = 0
        run.startingAt = 800; run.documents = 150
        #expect(run.continuation == nil, "nothing left after the last page")
        run.documentsInCase = nil
        #expect(run.continuation == nil, "an unknown total offers no continuation")
    }

    @Test("Large cases: the subjects and passages the batch limits leave out are counted and named, not dropped silently")
    func batchLimitsRecorded() {
        let people = ["Arjun Mehta", "Bina Rao", "Chetan Iyer", "Divya Nair", "Eshan Gupta", "Farah Khan", "Gopal Das", "Hema Pillai"]
        let docs = (0..<3).map { i in
            F.Document(objectID: UUID(), text: people.map { "\($0) signed the purchase order on day \(i + 1)." }.joined(separator: " "))
        }
        let plan = F.batchPlan(docs, maxSubjects: 6, maxPassages: 2)
        #expect(plan.subjects == 8, "\(plan.subjects)")
        #expect(plan.subjectsSent == 6 && plan.subjectsLeftOut.count == 2)
        #expect(plan.passagesLeftOut == 6, "\(plan.passagesLeftOut)")   // 6 subjects × (3 documents − 2 per subject)
        #expect(!plan.complete)
        #expect(F.batches(docs, maxSubjects: 6, maxPassages: 2).count == plan.batches.count)
        let line = InvestigationContradictionGapService.leftOutLine(subjects: plan.subjectsLeftOut, passages: plan.passagesLeftOut)
        #expect(line.contains("2 subject(s) named in two or more documents were not sent") && line.contains("6 passage(s) beyond the per-subject limit"), "\(line)")
        #expect(InvestigationContradictionGapService.leftOutLine(subjects: [], passages: 0).isEmpty)
    }

    // MARK: - Review fixes B (every side treated alike)

    @Test("Citations: a side beyond A and B whose document no longer resolves is left out, as A and B are, not cited on its old version")
    func extraSideCitationsLikeAB() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let va = UUID(), vb = UUID(), vcOld = UUID(), vd = UUID()
        let conflict = Contradiction(description: "Three counts.", claimA: "five victims", claimB: "two victims", evidenceA: a, evidenceB: b)
        let extra = [ConflictSide(objectID: c, sourceVersionID: vcOld, quote: "nine victims", locator: "in the text"),
                     ConflictSide(objectID: d, sourceVersionID: vd, quote: "four victims", locator: "in the text")]
        let open = CaseItemReviewStatus(history: [], changedObjects: [])
        // c is known and resolves no more (nil); d was never looked up, so the version its words were read from stands.
        let item = CaseContradictionReviewItem(contradiction: conflict, status: open,
                                               currentVersions: [a: va, b: vb, c: nil], extraSides: extra)
        let refs = JobResultHandoff.reviewCitations(item)
        #expect(refs.map(\.objectID) == [a, b, d])
        #expect(refs.map(\.sourceVersionID) == [va, vb, vd])
        #expect(!refs.contains { $0.sourceVersionID == vcOld })
    }

    @Test("Side by side: every side of a conflict of three or more is shown, lettered as the case map letters them")
    func comparisonCarriesEverySide() {
        let conflict = Contradiction(kind: .amount, description: "Three amounts.", claimA: "paid $500", claimB: "paid $700")
        func side(_ q: String) -> CaseConflictSide {
            CaseConflictComparer.side(quote: q, objectID: UUID(), version: nil, current: nil, name: "doc", text: nil)
        }
        let cmp = CaseConflictComparer.compare(conflict, a: side("paid $500"), b: side("paid $700"), extra: [side("paid $900")])
        #expect(cmp.extra.count == 1)
        #expect(cmp.lines.contains { $0.hasPrefix("Account C:") && $0.contains("paid $900") }, "\(cmp.lines)")
        // Two sides: unchanged.
        #expect(CaseConflictComparer.compare(conflict, a: side("paid $500"), b: side("paid $700")).extra.isEmpty)
    }
}
