//
//  SecondReviewFixesTests.swift
//  KalsmritikoshTests
//
//  Second review (owner 2026-12-02, "yes" to a second debug pass) of the deep-dive fixes:
//  • background AI work never asks the person anything — a send its case permission does not cover is declined at once;
//  • a cancelled task stops waiting for a send dialog (an erasure can no longer hang on it);
//  • a page the AI reply does not mark is not stored as read (retried), a marked blank page is;
//  • a receipt booked twice under one reference code joins the payer's one-line record (one transfer, counted once).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Second review 2026-12-02 — background asks, cancellable dialogs, page markers, coded receipts")
struct SecondReviewFixesTests {
    static func preview() -> OutboundPreview {
        OutboundPreview(provider: "Test", model: "m", host: "example.invalid", text: "t", bytes: 1, maskedCount: 0)
    }

    @Test("Background work is never asked: the send dialog is declined at once and nothing is shown")
    @MainActor func backgroundNeverAsks() async {
        let consent = OutboundConsent()
        let allowed = await BackgroundAIWork.$active.withValue(true) { await consent.request(Self.preview()) }
        #expect(!allowed)
        #expect(consent.pending == nil)
    }

    @Test("A cancelled task stops waiting for the send dialog: declined, and its dialog withdrawn")
    @MainActor func cancelledAskIsWithdrawn() async {
        let consent = OutboundConsent()
        let asking = Task { @MainActor in await consent.request(Self.preview()) }
        for _ in 0..<100 where consent.pending == nil { try? await Task.sleep(nanoseconds: 10_000_000) }
        #expect(consent.pending != nil)
        asking.cancel()
        #expect(await asking.value == false)
        for _ in 0..<100 where consent.pending != nil { try? await Task.sleep(nanoseconds: 10_000_000) }
        #expect(consent.pending == nil)
    }

    @Test("Page markers: a marked blank page is read as blank; a page the reply never marks is absent (retried)")
    func pageMarkers() {
        let reply = "=== page 1 ===\nInvoice 7741\n=== page 2 ===\n\n"
        let byPage = AIPageReadingPlan.split(reply, pages: [1, 2, 3])
        #expect(byPage[1] == "Invoice 7741")
        #expect(byPage[2] == "")
        #expect(byPage[3] == nil, "a page cut off from the reply is not stored as read")
        #expect(AIPageReadingPlan.attaching(byPage, to: "Own") == "Own\n\n" + AIPageReadingPlan.heading(page: 1) + "\nInvoice 7741")
    }

    @Test("Live run: a ledger naming its own account as payee is the same coded payment — vantage €500,000 and harbor $60,000 once")
    func ledgerAccountAsPayee() throws {
        let ing = UUID(), bank = UUID(), ledger = UUID(), ardmore = UUID()
        let vantage = [
            Self.rec("550000.00", "ARDMORE PROJECT SERVICES LTD", "TIDEWELL HOLDINGS BV", "2026-09-08", quote: "TIDEWELL 550000.00", doc: ardmore),
            Self.rec("€ 500.000,00", "TIDEWELL HOLDINGS B.V.", "HANLEY & MOORE SOLICITORS CLIENT", "01-10-2026", ref: "VQ-TOP-01", quote: "01-10-2026 € 500.000,00 Kenmerk: VQ-TOP-01", doc: ing),
            Self.rec("500,000.00", "TIDEWELL HOLDINGS BV", "HANLEY & MOORE SOLICITORS CLIENT ACCOUNT", "02/10/2026", ref: "VQ-TOP-01", quote: "02/10/2026 SEPA credit transfer IN TIDEWELL HOLDINGS BV 500,000.00 Ref VQ-TOP-01", doc: bank),
            Self.rec("500000.00", "Tidewell Holdings BV", "VQ-ESCROW client account", "2026-10-02", ref: "VQ-TOP-01 deposit top-up from purchaser", quote: "VQ-ESCROW,2026-10-02,Receipt,Tidewell Holdings BV,VQ-TOP-01 deposit top-up from purchaser,500000.00", doc: ledger)]
        let tidewell = try #require(CaseAIUnderstanding.partyFlows(vantage).first { $0.names.contains("TIDEWELL HOLDINGS BV") || $0.names.contains("Tidewell Holdings BV") })
        #expect(tidewell.outTotals.values.reduce(0, +) == 500_000, "\(tidewell.outTotals)")
        let b = UUID(), l = UUID()
        let harbor = [
            Self.rec("60,000.00", "BLUEWATER MARINE CONSULTING LLC", "Deepline Dredging Inc.", "2026-03-20", ref: "CN-01", quote: "2026-03-20 CN-01 60000.00", doc: b),
            Self.rec("60000.00", "Bluewater Marine Consulting LLC", "6420 Consulting fees", "2026-03-20", ref: "BMC-CN-01", quote: "2026-03-20,6420 Consulting fees,BMC-CN-01 credit note,60000.00", doc: l)]
        let bluewater = try #require(CaseAIUnderstanding.partyFlows(harbor).first { $0.names.contains("Bluewater Marine Consulting LLC") || $0.names.contains("BLUEWATER MARINE CONSULTING LLC") })
        #expect(bluewater.outTotals.values.reduce(0, +) == 60_000, "\(bluewater.outTotals)")
        // Two payments of the same amount with DIFFERENT codes stay two, whatever the payee wording.
        let two = [Self.rec("60,000.00", "Bluewater", "Deepline", "2026-03-20", ref: "CN-01", quote: "CN-01 60000", doc: b),
                   Self.rec("60000.00", "Bluewater", "6420 Consulting fees", "2026-03-21", ref: "CN-02", quote: "CN-02 60000", doc: l)]
        #expect(try #require(CaseAIUnderstanding.partyFlows(two).first { $0.names.contains("Bluewater") }).outTotals.values.reduce(0, +) == 120_000)
        #expect(CaseAIUnderstanding.sameReference("BMC-CN-01", "CN-01") && !CaseAIUnderstanding.sameReference("BMC-CN-01", "CN-02"))
    }

    @Test("Cost: the second check's conflict risk is the answer's own conflict, not a picture conflict about a cited document")
    func checkTriggerOwnConflicts() {
        let picture = VerifiedAnswer.Contradiction(description: "Two dates for the hearing (found by AI, quote checked)", claimA: "a", claimB: "b")
        let shown = VerifiedAnswer(body: "The lease was signed on 3 March.", answerText: "x", citations: [], confidence: Confidence(0.7),
                                   contradictions: [picture])
        let unrelated = AnswerCheck.FirstAnswer(shown: shown, notStated: false, ownConflicts: false)
        #expect(AnswerCheck.reason(level: .standard, question: "Who signed the lease?", first: unrelated) == nil)
        let own = AnswerCheck.FirstAnswer(shown: shown, notStated: false, ownConflicts: true)
        #expect(AnswerCheck.reason(level: .standard, question: "Who signed the lease?", first: own) == "the answer carries a conflict")
        // Without the flag (callers that do not know) the shown conflicts count, as before; Highest Precision checks everything.
        #expect(AnswerCheck.reason(level: .standard, question: "Who signed the lease?", first: AnswerCheck.FirstAnswer(shown: shown, notStated: false)) != nil)
        #expect(AnswerCheck.reason(level: .full, question: "Who signed the lease?", first: unrelated) != nil)
    }

    @Test("Second look by plan: Highest Precision every answer, AI Pro risky answers only, the rest none")
    func secondLookByPlan() {
        #expect(SecondLookPolicy.policy(for: .precision) == .always)
        #expect(SecondLookPolicy.policy(for: .aiPro) == .risky)
        #expect(SecondLookPolicy.policy(for: .aiIncluded) == .none && SecondLookPolicy.policy(for: .workbench) == .none)
        #expect(SecondLookPolicy.isRisky(question: "What was the total paid?", dropped: 0, differences: 0))
        #expect(SecondLookPolicy.isRisky(question: "Who signed the lease?", dropped: 1, differences: 0))
        #expect(SecondLookPolicy.isRisky(question: "Who signed the lease?", dropped: 0, differences: 2))
        #expect(!SecondLookPolicy.isRisky(question: "Who signed the lease?", dropped: 0, differences: 0))
        #expect(SecondLookPolicy.$override.withValue(.risky) { SecondLookPolicy.current } == .risky)
    }

    @Test("Checker: 'seven-and-a-half' in a quote backs 7.5; a dated comparison to another verified record is kept")
    func checkerLiveRunDrops() {
        typealias V = VerifiedAnswerComposer
        // Number words joined by hyphens: the quote's "seven-and-a-half year ban" is 7.5; "one and a half" is 1.5.
        #expect(V.values(in: "his seven-and-a-half year ban comes into effect").numbers.contains(7.5))
        #expect(V.values(in: "for one and a half years").numbers.contains(1.5))
        #expect(V.values(in: "a 2-and-a-half day hearing").numbers.contains(2.5))
        #expect(!V.values(in: "seven years and a half-day hearing").numbers.contains(7.5))
        // A dated relation to another document's VERIFIED record (hard-harbor q3): kept, the other quote shown.
        let ledger = "Posting date 2026-03-04 Bluewater Marine Consulting LLC consulting fee BMC-0311 180000.00"
        let bank = "13 Mar 2026 WIRE OUT BLUEWATER MARINE CONSULTING LLC BMC-0311 180,000.00"
        let passages = [V.Passage(objectID: UUID(), text: "General ledger\n" + ledger + "\n"), V.Passage(objectID: UUID(), text: "Bank statement\n" + bank + "\n")]
        let reply = #"""
        {"status":"answered","claims":[
          {"text":"The bank statement records the 180,000.00 wire to Bluewater on 13 Mar 2026.","quote":"13 Mar 2026 WIRE OUT BLUEWATER MARINE CONSULTING LLC BMC-0311 180,000.00","passage":2},
          {"text":"The ledger posts the 180000.00 fee BMC-0311 on 2026-03-04, nine days before the bank entry of 2026-03-13.","quote":"Posting date 2026-03-04 Bluewater Marine Consulting LLC consulting fee BMC-0311 180000.00","passage":1}]}
        """#
        let v = V.verify(V.parse(reply)!, passages: passages, question: "When was the fee paid?", person: nil)
        #expect(v.dropped.isEmpty, "\(v.dropped)")
        // Negatives: without the verified bank record, or with no comparison word, the other date is still not backed.
        let alone = #"{"status":"answered","claims":[{"text":"The ledger posts the 180000.00 fee BMC-0311 on 2026-03-04, nine days before the bank entry of 2026-03-13.","quote":"Posting date 2026-03-04 Bluewater Marine Consulting LLC consulting fee BMC-0311 180000.00","passage":1}]}"#
        #expect(V.verify(V.parse(alone)!, passages: passages, question: "When?", person: nil).dropped == ["the date not in the quote"])
        let plain = #"{"status":"answered","claims":[{"text":"The bank statement records the 180,000.00 wire to Bluewater on 13 Mar 2026.","quote":"13 Mar 2026 WIRE OUT BLUEWATER MARINE CONSULTING LLC BMC-0311 180,000.00","passage":2},{"text":"The ledger posts the 180000.00 fee BMC-0311 on 2026-03-13.","quote":"Posting date 2026-03-04 Bluewater Marine Consulting LLC consulting fee BMC-0311 180000.00","passage":1}]}"#
        #expect(V.verify(V.parse(plain)!, passages: passages, question: "When?", person: nil).dropped == ["the date not in the quote"])
    }

    @Test("Context check: two questions send byte-identical standing rules (cached); only the question part differs")
    func standingRulesCached() {
        func split(_ s: String) -> (String, String) {
            let parts = s.components(separatedBy: CaseReader.standingRulesEnd)
            return (parts.first ?? "", parts.count > 1 ? parts[1] : "")
        }
        for agent in [true, false] {
            let a = CaseReader.partSuffix("Who signed the lease?", related: [2], toolsAllowed: true, toolResults: nil, agent: agent)
            let b = CaseReader.partSuffix("How much was paid in March?", related: [], toolsAllowed: true, toolResults: "r1", agent: agent,
                                          notes: ["- Acme: in $5"])
            #expect(split(a).0 == split(b).0, "the standing part never depends on the question")
            #expect(!split(a).0.contains("Who signed") && split(a).1.contains("Who signed the lease?"))
            #expect(split(b).1.contains("r1") && split(b).1.contains("Acme"))
        }
        let content = OnlineRequestBuilder.caseReadContent(prefix: ["case"], suffix: CaseReader.questionSuffix("When?"), ttl: .oneHour)
        #expect(content.count == 3 && content[1]["cache_control"] != nil && content[2]["cache_control"] == nil)
        #expect((content[2]["text"] as? String)?.contains("When?") == true)
    }

    static func rec(_ amount: String, _ from: String, _ to: String, _ date: String, ref: String? = nil, quote: String, doc: UUID) -> CaseAIRecord {
        CaseAIRecord(kind: .fact, text: "\(from) → \(to): \(amount) (transfer)" + (ref.map { ", ref \($0)" } ?? ""), entityType: CaseAIRecord.moneyType, role: "transfer",
                     dateText: date, from: from, to: to, relation: amount, quote: quote, document: doc, origin: "picture")
    }

    @Test("Money: the payer's uncoded line joins a receipt both the bank and the ledger record under one code — counted once")
    func codedReceiptBookedTwice() throws {
        let payer = UUID(), bank = UUID(), ledger = UUID()
        let r = [Self.rec("€ 500.000,00", "Tidewell Holdings BV", "Hanley Client Account", "01-10-2026", quote: "01-10-2026 € 500.000,00", doc: payer),
                 Self.rec("500000.00", "Tidewell Holdings BV", "Hanley Client Account", "2026-10-02", ref: "VQ-TOP-01", quote: "SEPA IN 500,000.00 Ref VQ-TOP-01", doc: bank),
                 Self.rec("500000.00", "Tidewell Holdings BV", "Hanley Client Account", "2026-10-02", ref: "VQ-TOP-01 deposit top-up", quote: "VQ-TOP-01 deposit top-up 500000.00", doc: ledger)]
        let flow = try #require(CaseAIUnderstanding.partyFlows(r).first { $0.names.contains("Tidewell Holdings BV") })
        #expect(flow.outTotals["EUR"] == 500_000, "\(flow.outTotals)")
        // Without the shared code the two receiver-side records are not one booked receipt: nothing joins, as before.
        let plain = [r[0], Self.rec("500000.00", "Tidewell Holdings BV", "Hanley Client Account", "2026-10-02", quote: "SEPA IN 500,000.00", doc: bank),
                     Self.rec("500000.00", "Tidewell Holdings BV", "Hanley Client Account", "2026-10-02", quote: "deposit top-up 500000.00", doc: ledger)]
        let apart = try #require(CaseAIUnderstanding.partyFlows(plain).first { $0.names.contains("Tidewell Holdings BV") })
        #expect(apart.outTotals["EUR"] == 1_000_000, "\(apart.outTotals)")
    }

    @Test("Review 2026-12-05: only the comparison clause takes another document's value; a stated day gap must be the dates' gap")
    func comparisonClauseOnly() {
        typealias V = VerifiedAnswerComposer
        let passages = [V.Passage(objectID: UUID(), text: "Bank\n04/03/2026 Transfer Lakeside Ltd £48,000\n"),
                        V.Passage(objectID: UUID(), text: "Purchase order\nPO-9 total £52,000\n")]
        let po = #"{"text":"Purchase order PO-9 totals £52,000.","quote":"PO-9 total £52,000","passage":2}"#
        func dropped(_ claim: String) -> [String] {
            V.verify(V.parse(#"{"status":"answered","claims":["# + po + "," + claim + "]}")!, passages: passages, question: "What was paid?", person: nil).dropped
        }
        let bank = #""quote":"04/03/2026 Transfer Lakeside Ltd £48,000","passage":1"#
        // The other document's £52,000 is not the bank's payment, whatever the comparison words around it.
        #expect(dropped(#"{"text":"Lakeside was paid £52,000 on 04/03/2026, consistent with the purchase order.","# + bank + "}") == ["the number 52000 not in the quote"])
        #expect(dropped(#"{"text":"Two years after the merger, Lakeside was paid £52,000 on 04/03/2026.","# + bank + "}") == ["the number 52000 not in the quote"])
        // The other document's value inside the comparison clause is still taken (and shown).
        #expect(dropped(#"{"text":"Lakeside was paid £48,000 on 04/03/2026, against the purchase order total of £52,000.","# + bank + "}").isEmpty)
        // hard-harbor: nine days is right; two days between the same dates is not.
        let ledger = "Posting date 2026-03-04 Bluewater Marine Consulting LLC consulting fee BMC-0311 180000.00"
        let wire = "13 Mar 2026 WIRE OUT BLUEWATER MARINE CONSULTING LLC BMC-0311 180,000.00"
        let harbor = [V.Passage(objectID: UUID(), text: "General ledger\n" + ledger + "\n"), V.Passage(objectID: UUID(), text: "Bank statement\n" + wire + "\n")]
        func gap(_ words: String) -> [String] {
            let reply = #"{"status":"answered","claims":[{"text":"The bank statement records the 180,000.00 wire to Bluewater on 13 Mar 2026.","quote":""# + wire + #"","passage":2},{"text":"The ledger posts the 180000.00 fee BMC-0311 on 2026-03-04, "# + words + #" the bank entry of 2026-03-13.","quote":""# + ledger + #"","passage":1}]}"#
            return V.verify(V.parse(reply)!, passages: harbor, question: "When was the fee paid?", person: nil).dropped
        }
        #expect(gap("nine days before").isEmpty)
        #expect(gap("two days before") == ["the stated gap between the dates is not theirs"])
        #expect(gap("a week before") == ["the stated gap between the dates is not theirs"])
        // "N and a half": not after a decimal point; a scale word keeps its scale.
        #expect(!V.values(in: "clause 4.7 and a half").numbers.contains(7.5))
        let million = V.values(in: "a fee of one and a half million pounds").numbers
        #expect(million.contains(1_500_000) && !million.contains(1.5), "\(million)")
    }

    @Test("Review 2026-12-05: equal payments to two named payees under one batch code stay two; a credit-note prefix is not the code")
    func batchCodeTwoPayees() throws {
        let x = UUID(), y = UUID()
        let r = [Self.rec("10,000.00", "Acme Plc", "Priya Raman", "2026-04-01", ref: "DIV-Q1-26", quote: "DIV-Q1-26 10,000.00", doc: x),
                 Self.rec("10000.00", "Acme Plc", "Tomas Weller", "2026-04-01", ref: "DIV-Q1-26", quote: "DIV-Q1-26 10000.00", doc: y)]
        let acme = try #require(CaseAIUnderstanding.partyFlows(r).first { $0.names.contains("Acme Plc") })
        #expect(acme.outTotals.values.reduce(0, +) == 20_000, "\(acme.outTotals)")
        #expect(!CaseAIUnderstanding.sameReference("CN-INV-0042", "INV-0042"))
        #expect(!CaseAIUnderstanding.sameReference("REV-TX-1001", "TX-1001"))
        #expect(CaseAIUnderstanding.sameReference("BMC-CN-01", "CN-01"))
        #expect(CaseAIUnderstanding.bookAccount("6420 Consulting fees") && CaseAIUnderstanding.bookAccount("VQ-ESCROW client account"))
        #expect(!CaseAIUnderstanding.bookAccount("Priya Raman"))
    }
}
