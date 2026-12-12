//
//  L4CheckerFixesTests.swift
//  KalsmritikoshTests
//
//  Lovable programme L4 "Trust on real-shaped data" (2026-12-07) — the checker and money items left open by FAIR12-LIVE and
//  the deep dive of 2026-12-02, each pinned here and measured on the same recorded replies (docs/evidence/L4_CHECKER_FIXES.md):
//  • harbor: a ledger posting that names its own expense account as the payer ("6420 Consulting fees → Bluewater", no
//    currency, 2026-03-04) is the banks' "$180,000 … 13 Mar" payment under the same code, counted once; with no currency
//    named in the case and one unclear symbol ("$"), the bare amounts are in that currency (one kept sum, not two buckets);
//  • E21: a date the question names is taken as the question's reference only when the claim states its own date on that
//    side of it (else "after 30 September" passed with no date in the quote); "more than £1.6 million" and "no later than"
//    are bounds, not comparisons with another document; "before the 9 July payment" relates the claim's own date to another
//    record's, its order checked;
//  • page re-send loop: a page sent twice in one launch without coming back marked is not sent again until relaunch.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("L4 — harbor ledger payer, E21 question dates, bounds and dated relations, page re-send cap")
struct L4CheckerFixesTests {
    typealias C = VerifiedAnswerComposer

    static func rec(_ amount: String, _ from: String, _ to: String, _ date: String, ref: String? = nil, quote: String, doc: UUID) -> CaseAIRecord {
        CaseAIRecord(kind: .fact, text: "\(from) → \(to): \(amount) (payment)" + (ref.map { ", ref \($0)" } ?? ""), entityType: CaseAIRecord.moneyType, role: "payment",
                     dateText: date, from: from, to: to, relation: amount, quote: quote, document: doc, origin: "picture")
    }

    @Test("Harbor: the ledger's expense-account posting (no currency, 9 days earlier) is the banks' coded payment — counted once")
    func harborLedgerPayer() throws {
        let payerBank = UUID(), payeeBank = UUID(), email = UUID(), ledger = UUID()
        let records = [
            Self.rec("180,000.00", "DEEPLINE DREDGING INC", "BLUEWATER MARINE CONSULTING LLC", "13 Mar", ref: "BMC-0311",
                     quote: "13 Mar Wire in — DEEPLINE DREDGING INC — BMC-0311 180,000.00 181,250.00", doc: payeeBank),
            Self.rec("180000.00", "Deepline Dredging Inc.", "BLUEWATER MARINE CONSULTING LLC", "2026-03-13", ref: "BMC-0311",
                     quote: "2026-03-13,Outgoing wire - BLUEWATER MARINE CONSULTING LLC - BMC-0311,Harbor Federal ****0092,180000.00", doc: payerBank),
            Self.rec("$180,000", "Deepline Dredging Inc.", "Bluewater Marine Consulting", "Fri, 13 Mar 2026 16:42:10 -0500", ref: "BMC-0311",
                     quote: "We sent the survey advisory fee of $180,000 against your invoice BMC-0311 today", doc: email),
            Self.rec("180000.00", "6420 Consulting fees", "Bluewater Marine Consulting LLC", "2026-03-04", ref: "BMC-0311",
                     quote: "2026-03-04,AP-0519,6420 Consulting fees,Bluewater Marine Consulting LLC,BMC-0311,Survey advisory,180000.00,", doc: ledger)]
        let flows = CaseAIUnderstanding.partyFlows(records)
        let bluewater = try #require(flows.first { $0.names.contains("BLUEWATER MARINE CONSULTING LLC") })
        #expect(bluewater.inTotals.values.reduce(0, +) == 180_000, "\(bluewater.inTotals)")
        let deepline = try #require(flows.first { $0.names.contains("DEEPLINE DREDGING INC") })
        #expect(deepline.outTotals.values.reduce(0, +) == 180_000, "\(deepline.outTotals)")
        // The ledger's own account is not left as a payer of a second 180,000.
        #expect(flows.first { $0.names.contains("6420 Consulting fees") }?.outTotals.values.reduce(0, +) ?? 0 == 0)
        // The bare amounts out of the account are in the case's one (unclear) currency: one sum kept, not two buckets.
        let out = records + [
            Self.rec("95,000.00", "BLUEWATER MARINE CONSULTING LLC", "OKAFOR FAMILY TRUST", "18 Mar",
                     quote: "18 Mar Wire out — OKAFOR FAMILY TRUST — First Coastal Bank ****5528 95,000.00 86,250.00", doc: payeeBank),
            Self.rec("60,000.00", "BLUEWATER MARINE CONSULTING LLC", "DEEPLINE DREDGING INC", "20 Mar", ref: "CN-01",
                     quote: "20 Mar Wire out — DEEPLINE DREDGING INC — ****7731 — CN-01 60,000.00 26,250.00", doc: payeeBank)]
        let kept = try #require(CaseAIUnderstanding.partyFlows(out).first { $0.names.contains("BLUEWATER MARINE CONSULTING LLC") })
        #expect(kept.keptTotals.count == 1 && kept.keptTotals.values.first == 25_000, "\(kept.keptTotals)")
        // Different codes stay two payments, and a posting further apart than the ledger's posting window stays apart.
        let other = [records[1], Self.rec("180000.00", "6420 Consulting fees", "Bluewater Marine Consulting LLC", "2026-03-04", ref: "BMC-0312",
                                          quote: "2026-03-04,AP-0519,6420 Consulting fees,Bluewater,BMC-0312,180000.00", doc: ledger)]
        #expect(try #require(CaseAIUnderstanding.partyFlows(other).first { $0.names.contains("BLUEWATER MARINE CONSULTING LLC") }).inTotals.values.reduce(0, +) == 360_000)
        let far = [records[1], Self.rec("180000.00", "6420 Consulting fees", "Bluewater Marine Consulting LLC", "2026-02-20", ref: "BMC-0311",
                                        quote: "2026-02-20,AP-0519,6420 Consulting fees,Bluewater,BMC-0311,180000.00", doc: ledger)]
        #expect(try #require(CaseAIUnderstanding.partyFlows(far).first { $0.names.contains("BLUEWATER MARINE CONSULTING LLC") }).inTotals.values.reduce(0, +) == 360_000)
    }

    static let statement = "Client account statement\n03/09/2026 Transfer OUT ARDMORE PROJECT SERVICES LTD 600,000.00\n"
    static var passages: [C.Passage] { [C.Passage(objectID: UUID(), text: statement)] }

    @Test("E21: the question's date is stripped only when the claim states its own date on the stated side")
    func questionDateNeedsOwnDate() {
        let question = "Was the deposit released after 30 September 2026?"
        // No date of the claim's own: "after 30 September" must be in the quote — dropped (was verified: an unsupported yes).
        #expect(C.strippingQuestionReferences("The deposit was released after 30 September", question: question)
                == "The deposit was released after 30 September")
        let bare = #"{"status":"answered","claims":[{"text":"The 600,000.00 was released to Ardmore after 30 September.","quote":"Transfer OUT ARDMORE PROJECT SERVICES LTD 600,000.00","passage":1}]}"#
        #expect(C.verify(C.parse(bare)!, passages: Self.passages, question: question, person: nil).dropped == ["the date not in the quote"])
        // Its own date on the wrong side: not stripped, dropped.
        let wrong = #"{"status":"answered","claims":[{"text":"The 600,000.00 left on 03/09/2026, after 30 September.","quote":"03/09/2026 Transfer OUT ARDMORE PROJECT SERVICES LTD 600,000.00","passage":1}]}"#
        #expect(C.verify(C.parse(wrong)!, passages: Self.passages, question: question, person: nil).dropped == ["the date not in the quote"])
        // Its own date on the stated side: the question's date is the reference point (E21, unchanged).
        #expect(C.strippingQuestionReferences("The 600,000.00 left on 02/10/2026, after 30 September", question: question) == "The 600,000.00 left on 02/10/2026, ")
        #expect(C.strippingQuestionReferences("released on 3 September, before 30 September", question: question) == "released on 3 September, ")
        let right = #"{"status":"answered","claims":[{"text":"The 600,000.00 left on 03/09/2026, before 30 September.","quote":"03/09/2026 Transfer OUT ARDMORE PROJECT SERVICES LTD 600,000.00","passage":1}]}"#
        #expect(C.verify(C.parse(right)!, passages: Self.passages, question: question, person: nil).dropped.isEmpty)
    }

    @Test("E21: 'more than £1.6 million' and 'no later than' are bounds, not comparisons with another document")
    func boundsAreNotComparisons() {
        #expect(!C.comparesDocuments("Dylan received more than £1.675 million from the account."))
        #expect(!C.comparesDocuments("Payments of more than 11.7 million were made."))
        #expect(!C.comparesDocuments("The certificate was due no later than 30 September 2026."))
        #expect(C.comparesDocuments("The bank's 600,000.00 is more than the 500,000 the email states."))
        #expect(C.comparesDocuments("The ledger date is later than the 13 March bank date."))
        // A bound does not let a claim take its amount from another document's verified quote.
        let other = "Release\nDylan received £1.675 million from the account.\n"
        let passages = [C.Passage(objectID: UUID(), text: Self.statement), C.Passage(objectID: UUID(), text: other)]
        let reply = #"""
        {"status":"answered","claims":[
          {"text":"Dylan received £1.675 million.","quote":"Dylan received £1.675 million from the account.","passage":2},
          {"text":"Ardmore received 600,000.00, more than £1.675 million.","quote":"Transfer OUT ARDMORE PROJECT SERVICES LTD 600,000.00","passage":1}]}
        """#
        #expect(C.verify(C.parse(reply)!, passages: passages, question: "Who received money?", person: nil).dropped.count == 1)
    }

    @Test("E21 two-date drops: 'before the 9 July payment' takes that date from another verified quote, its order checked")
    func datedRelation() {
        let agreement = "Sale agreement\nThis agreement is signed on 8 July 2026 between Kiln Street and Pemberton.\n"
        let bank = "Kiln Street bank\n9 July Credit PEMBERTON TRADING 410,000.00\n"
        let passages = [C.Passage(objectID: UUID(), text: agreement), C.Passage(objectID: UUID(), text: bank)]
        let paid = #"{"text":"Pemberton paid 410,000.00 on 9 July.","quote":"9 July Credit PEMBERTON TRADING 410,000.00","passage":2}"#
        func dropped(_ claim: String) -> [String] {
            C.verify(C.parse(#"{"status":"answered","claims":["# + paid + "," + claim + "]}")!, passages: passages, question: "When was the stock sold?", person: nil).dropped
        }
        let quote = #""quote":"This agreement is signed on 8 July 2026 between Kiln Street and Pemberton.","passage":1"#
        #expect(dropped(#"{"text":"The signed agreement is dated 8 July 2026, before the 9 July payment.","# + quote + "}").isEmpty)
        #expect(dropped(#"{"text":"The signed agreement is dated 8 July 2026, after the 9 July payment.","# + quote + "}") == ["the stated order of the dates is not theirs"])
        // The other record's date must be in a verified quote of another document.
        #expect(dropped(#"{"text":"The signed agreement is dated 8 July 2026, before the 12 July payment.","# + quote + "}") == ["the date not in the quote"])
        // Without a day of the claim's own, "after the 8 July agreement" is no comparison: its date needs its own quote, even
        // when another document's verified quote carries it.
        let signed = #"{"text":"The agreement was signed on 8 July 2026.","# + quote + "}"
        let noDay = #"{"text":"Pemberton paid 410,000.00 after the 8 July agreement.","quote":"9 July Credit PEMBERTON TRADING 410,000.00","passage":2}"#
        let v = C.verify(C.parse(#"{"status":"answered","claims":["# + signed + "," + noDay + "]}")!, passages: passages, question: "When was the stock sold?", person: nil)
        #expect(v.dropped == ["the date not in the quote"], "\(v.dropped)")
    }

    @Test("Page re-send loop: a page sent twice in a launch without coming back marked is left out until relaunch")
    func pageResendCap() {
        let version = UUID(), other = UUID()
        #expect(AIPageReadingPlan.exhausted(version: version, pages: [1, 2, 3]).isEmpty)
        AIPageReadingPlan.noteSent(version: version, pages: [1, 2])
        #expect(AIPageReadingPlan.exhausted(version: version, pages: [1, 2, 3]).isEmpty)
        AIPageReadingPlan.noteSent(version: version, pages: [2])
        #expect(AIPageReadingPlan.exhausted(version: version, pages: [1, 2, 3]) == [2])
        #expect(AIPageReadingPlan.exhausted(version: other, pages: [2]).isEmpty)
    }
}
