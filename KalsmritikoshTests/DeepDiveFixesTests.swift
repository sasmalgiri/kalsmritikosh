//
//  DeepDiveFixesTests.swift
//  KalsmritikoshTests
//
//  Deep-dive review (owner 2026-12-02, "check deep dive and all edge cases and fix the bugs") — the wrong-result and edge-case
//  defects found in the 2026-11-30 → 12-01 work and fixed:
//  • the second AI check: the conclusion found after a warning; different people are a difference; computed totals with a
//    currency code; "who left" / "how many times" are not figure questions;
//  • money by party: identical restated totals counted once, "in total" sentences are ordinary payments, an unknown payee is
//    no group total, a two-document movement never swallows a second payment;
//  • the compare tool refuses any side holding two figures; mixed currencies are never added;
//  • a page the AI read as empty adds nothing to the document text.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Deep dive 2026-12-02 — second check, money by party, compare, currencies, page readings")
struct DeepDiveFixesTests {
    typealias C = AnswerCheck

    static func answer(_ conclusion: String, prefix: String = "", _ statements: String = "") -> VerifiedAnswer {
        VerifiedAnswer(body: prefix + VerifiedAnswerComposer.conclusionLabel + " " + conclusion + "\n\nChecked statements:\n" + statements,
                       answerText: statements.isEmpty ? conclusion : statements, citations: [], confidence: Confidence(0.7))
    }

    @Test("Check: a warning before the conclusion does not hide a yes/no difference")
    func conclusionAfterWarning() {
        let first = Self.answer("No — the deposits were not intact.", prefix: "(The reading stopped early: the step limit.)\n\n",
                                "The ledger shows a release.")
        let second = Self.answer("Yes — the deposits were intact.")
        #expect(!C.compare(.answered(first), .answered(second)).agree)
        #expect(C.lead(first).trimmingCharacters(in: .whitespaces).hasPrefix("No"))
    }

    @Test("Check: a who-question answered with different people differs; the same person agrees")
    func differentPeople() {
        let q = "Who signed the lease?"
        let a = Self.answer("Alice Grant signed the lease."), b = Self.answer("Bob Hale signed the lease.")
        let r = C.compare(.answered(a), .answered(b), question: q)
        #expect(!r.agree && r.note.contains("different people"), Comment(rawValue: r.note))
        #expect(C.compare(.answered(a), .answered(Self.answer("The lease was signed by Ms Alice Grant.")), question: q).agree)
    }

    @Test("Check: an app total written with a currency code is not a reading; words like 'this' are not 'is'")
    func computedTotalsWithCode() {
        let body = """
        \(VerifiedAnswerComposer.conclusionLabel) The profits total USD 127,196.

        \(VerifiedAnswerComposer.arithmeticLabel)
        • USD 19,780 + USD 107,416 = USD 127,196
        """
        let lead = "The profits of USD 19,780 and USD 107,416 total USD 127,196."
        #expect(C.missingValues(of: lead, in: "Profits of USD 19,780 and USD 107,416.", computed: C.arithmetic(body)).isEmpty)
        // A read input after "this" is never taken for a result.
        let noise = "\(VerifiedAnswerComposer.arithmeticLabel)\n• this 5,000 was quoted"
        #expect(!C.arithmetic(noise).contains("5,000"), Comment(rawValue: C.arithmetic(noise)))
    }

    @Test("Check: 'who left the company' and 'how many times' are not figure questions; a total still is")
    func riskWords() {
        let plain = C.FirstAnswer()
        #expect(C.reason(level: .standard, question: "Who left the company in 2021?", first: plain) == nil)
        #expect(C.reason(level: .standard, question: "How many times did he call her?", first: plain) == nil)
        #expect(C.reason(level: .standard, question: "What was the total paid?", first: plain) != nil)
    }

    static func rec(_ amount: String, _ from: String, _ to: String?, _ date: String?, quote: String, doc: UUID) -> CaseAIRecord {
        CaseAIRecord(kind: .fact, text: "\(from) → \(to ?? "?"): \(amount) (transfer)", entityType: CaseAIRecord.moneyType, role: "transfer",
                     dateText: date, from: from, to: to, relation: amount, quote: quote, document: doc, origin: "picture")
    }
    static func flow(_ r: [CaseAIRecord], _ name: String) -> CaseAIUnderstanding.PartyFlow? {
        CaseAIUnderstanding.partyFlows(r).first { $0.names.contains(name) }
    }

    @Test("Money: the same total stated in two documents counts once")
    func identicalRestatedTotals() throws {
        let a = UUID(), b = UUID()
        let r = [Self.rec("over $100 million", "Victim Companies", "Company-2", nil, quote: "transfer a total of over $100 million", doc: a),
                 Self.rec("over $100 million", "Victim Companies", "Company-2", nil, quote: "transfer a total of over $100 million", doc: b)]
        let c2 = try #require(Self.flow(r, "Company-2"))
        #expect(c2.inTotals.values.reduce(0, +) == 100_000_000, "\(c2.inTotals)")
    }

    @Test("Money: two documents' 'in total' payments are two payments, both counted")
    func inTotalIsAPayment() throws {
        let a = UUID(), b = UUID()
        let r = [Self.rec("$4,000", "Acme Inc", "Brook Ltd", nil, quote: "Acme paid Brook $4,000 in total for the March invoices", doc: a),
                 Self.rec("$2,500", "Acme Inc", "Brook Ltd", nil, quote: "Acme paid Brook $2,500 in total for April", doc: b)]
        #expect(try #require(Self.flow(r, "Brook Ltd")).inTotals.values.reduce(0, +) == 6_500)
    }

    @Test("Money: a withdrawal with no payee is not a total its parts belong to")
    func unknownPayeeIsNoGroup() throws {
        let d = UUID()
        let r = [Self.rec("£100,000", "Acme Ltd", nil, nil, quote: "Acme withdrew £100,000 in cash", doc: d),
                 Self.rec("£20,000", "Acme Ltd", "Brook Ltd", nil, quote: "Acme paid Brook £20,000", doc: d),
                 Self.rec("£30,000", "Acme Ltd", "Cole Ltd", nil, quote: "Acme paid Cole £30,000", doc: d)]
        #expect(try #require(Self.flow(r, "Brook Ltd")).inTotals["GBP"] == 20_000)
    }

    @Test("Money: a payment both banks recorded never swallows a second same-amount payment a day later")
    func twoDocumentMovementStaysWhole() throws {
        let a = UUID(), b = UUID(), c = UUID()
        let r = [Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-01", quote: "EUR 5,000 out", doc: a),
                 Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-01", quote: "EUR 5,000 in", doc: b),
                 Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-02", quote: "EUR 5,000 ledger", doc: c)]
        #expect(try #require(Self.flow(r, "Acme Inc")).outTotals["EUR"] == 10_000)
    }

    @Test("Compare tool: any side holding two figures is refused, never compared by its first figure")
    func multiFigureSides() {
        for other in ["$2 million and $1 million", "between $2 million and $3 million", "$2 million – $1 million"] {
            let r = CaseAgent.compareFigures("$3 million", other)
            #expect(r.contains("not compared") && !r.contains("differ by"), Comment(rawValue: r))
        }
        #expect(CaseAgent.compareFigures("$3 million", "$3,000,000").contains("same figure"))
    }

    @Test("Mixed currencies are never added together")
    func mixedCurrencies() {
        #expect(VerifiedAnswerComposer.mixesCurrencies("£22,500 and €8,500 against $32,180.91"))
        #expect(!VerifiedAnswerComposer.mixesCurrencies("$22,500 and $8,500 against $32,180.91"))
        let claims = ["Stoddard sent a £22,500 check", "and a €8,500 check", "a refund totalling $32,180.91"].map {
            VerifiedAnswerComposer.VerifiedClaim(text: $0, quote: $0, passage: 1)
        }
        let lines = VerifiedAnswerComposer.partsAgainstWhole(
            question: "Does what he paid back match the refund?",
            conclusion: "He sent £22,500 and €8,500 against the $32,180.91 refund; the documents do not state a total.",
            claims: claims, known: [])
        #expect(lines.isEmpty, "\(lines)")
    }

    @Test("Page readings: a page read as empty adds nothing; the others are attached in order")
    func emptyPageReadings() {
        #expect(AIPageReadingPlan.attaching([3: "", 4: "  \n"], to: "Own text") == "Own text")
        let t = AIPageReadingPlan.attaching([5: "Five", 2: ""], to: "Own")
        #expect(t.contains(AIPageReadingPlan.heading(page: 5)) && !t.contains(AIPageReadingPlan.heading(page: 2)))
    }
}
