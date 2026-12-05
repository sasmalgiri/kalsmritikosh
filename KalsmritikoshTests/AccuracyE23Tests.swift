//
//  AccuracyE23Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E23–E26 (FAIR11 §2, 2026-12-01), the app-side defects of fair run 11:
//  E23 money by party: two documents' differing statements of ONE total ("a total of over $100 million", "a total of over
//      $120,000,000") are listed, not added together (mix6-bec q2);
//  E24 money by party: the sender's bank line (01-10, no code) and the receiver's (02-10, ref) are one transfer when each is
//      the other's only candidate (hard-vantage q1);
//  E25 the compare tool never compares a written sum ("$2 million + $1 million") by its first figure (us7-evridiki q5);
//  E26 the second check: totals the app computed are not readings — they never make two readings "differ" (real4-stoddard q3).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E23–E26 — restated totals, sender/receiver pair, compare of a sum, computed totals in the check")
struct AccuracyE23Tests {
    static func rec(_ amount: String, _ from: String, _ to: String, _ date: String?, quote: String, doc: UUID) -> CaseAIRecord {
        CaseAIRecord(kind: .fact, text: "\(from) → \(to): \(amount) (transfer)", entityType: CaseAIRecord.moneyType, role: "transfer",
                     dateText: date, from: from, to: to, relation: amount, quote: quote, document: doc, origin: "picture")
    }
    static func flow(_ records: [CaseAIRecord], _ name: String) -> CaseAIUnderstanding.PartyFlow? {
        CaseAIUnderstanding.partyFlows(records).first { $0.names.contains(name) }
    }

    @Test("E23 (bec q2): two releases' 'a total of' the same transfers are one total stated twice, never $220 million")
    func restatedTotals() throws {
        let plea = UUID(), sentence = UUID()
        let records = [
            Self.rec("over $100 million", "Victim Companies", "Company-2", nil,
                     quote: "caused the Victim Companies to transfer a total of over $100 million in U.S. currency", doc: plea),
            Self.rec("over $120,000,000", "Victim Companies", "Company-2", nil,
                     quote: "caused the Victim Companies to transfer a total of over $120,000,000 in U.S. currency", doc: sentence),
        ]
        let c2 = try #require(Self.flow(records, "Company-2"))
        #expect(c2.inTotals.isEmpty, "\(c2.inTotals)")
        let line = CaseAIUnderstanding.flowLine(c2, number: [plea: 2, sentence: 3])
        #expect(line.contains("not counted:") && line.contains("the documents state this total differently"), Comment(rawValue: line))
        #expect(!line.contains("220,000,000"), Comment(rawValue: line))
    }

    @Test("E23 negatives: no 'total' wording, one document, dated lines, the same figure — counted as before")
    func restatedTotalsNegatives() throws {
        let a = UUID(), b = UUID()
        // "$" alone is an unclear symbol: the one total, whatever its currency key.
        func inT(_ r: [CaseAIRecord]) throws -> Decimal? { try #require(Self.flow(r, "Brook Ltd")).inTotals.values.reduce(0, +) }
        // Two payments, no total wording.
        #expect(try inT([Self.rec("$100,000", "Acme Inc", "Brook Ltd", nil, quote: "Acme paid Brook $100,000", doc: a),
                         Self.rec("$120,000", "Acme Inc", "Brook Ltd", nil, quote: "Acme paid Brook $120,000", doc: b)]) == 220_000)
        // One document stating two totals: two transactions.
        #expect(try inT([Self.rec("$100,000", "Acme Inc", "Brook Ltd", nil, quote: "a total of $100,000 in 2019", doc: a),
                         Self.rec("$120,000", "Acme Inc", "Brook Ltd", nil, quote: "a total of $120,000 in 2020", doc: a)]) == 220_000)
        // Dated statement lines are transactions.
        #expect(try inT([Self.rec("$100,000", "Acme Inc", "Brook Ltd", "2026-01-04", quote: "a total of $100,000", doc: a),
                         Self.rec("$120,000", "Acme Inc", "Brook Ltd", "2026-03-04", quote: "a total of $120,000", doc: b)]) == 220_000)
    }

    @Test("E24 (vantage q1): the sender's 01-10 line and the receiver's coded 02-10 line are one €500,000")
    func senderReceiverPair() throws {
        let ing = UUID(), client = UUID(), ardmore = UUID()
        let records = [
            Self.rec("550000.00", "ARDMORE PROJECT SERVICES LTD", "TIDEWELL HOLDINGS BV", "2026-09-08", quote: "TIDEWELL 550000.00", doc: ardmore),
            Self.rec("€ 500.000,00", "TIDEWELL HOLDINGS B.V.", "HANLEY & MOORE SOLICITORS CLIENT", "01-10-2026", quote: "01-10-2026 € 500.000,00", doc: ing),
            Self.rec("500000.00", "Tidewell Holdings BV", "Hanley & Moore Solicitors client account", "2026-10-02",
                     quote: "Tidewell 500000.00 VQ-TOP-01", doc: client),
        ]
        let tidewell = try #require(Self.flow(records, "TIDEWELL HOLDINGS BV"))
        #expect(tidewell.outTotals == ["EUR": 500_000], "\(tidewell.outTotals)")
        #expect(tidewell.keptTotals == ["EUR": 50_000], "\(tidewell.keptTotals)")
    }

    @Test("E24 negatives: two candidates, outside the window, the same document — kept apart")
    func senderReceiverNegatives() throws {
        let a = UUID(), b = UUID(), c = UUID()
        func out(_ r: [CaseAIRecord]) throws -> Decimal? { try #require(Self.flow(r, "Acme Inc")).outTotals["EUR"] }
        // A third same-amount line in another document: no single partner, all counted.
        #expect(try out([Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-01", quote: "x", doc: a),
                         Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-02", quote: "y", doc: b),
                         Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-03", quote: "z", doc: c)]) == 15_000)
        // Twenty days apart: two payments.
        #expect(try out([Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-01", quote: "x", doc: a),
                         Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-21", quote: "y", doc: b)]) == 10_000)
        // One statement, two lines a day apart: two payments.
        #expect(try out([Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-01", quote: "x", doc: a),
                         Self.rec("EUR 5,000", "Acme Inc", "Brook Ltd", "2026-10-02", quote: "y", doc: a)]) == 10_000)
    }

    @Test("E25 (evridiki q5): a written sum is never compared by its first figure")
    func compareOfSum() {
        let r = CaseAgent.compareFigures("$3 million", "$2 million + $1 million")
        #expect(r.contains("not compared") && !r.contains("differ by"), Comment(rawValue: r))
        #expect(CaseAgent.compareFigures("$3 million", "$3,000,000").contains("same figure"))
        #expect(CaseAgent.compareFigures("$3 million", "$2 million").contains("differ by"))
        #expect(!CaseAgent.isArithmetic("between 2006 and 2008"))
        #expect(!CaseAgent.isArithmetic("36 months"))
    }

    @Test("E26 (stoddard q3): the app's computed total in the first answer is not a reading the second lacks")
    func computedTotalsInCheck() {
        let body = """
        AI's conclusion: The profits of $19,780 and $107,416 total $127,196, which is $10,973 more than the $116,223 ordered.

        \(VerifiedAnswerComposer.arithmeticLabel)
        • $19,780 + $107,416 = $127,196
        • $127,196 − $116,223 = $10,973
        """
        let lead = "The profits of $19,780 and $107,416 total $127,196, which is $10,973 more than the $116,223 ordered."
        let second = "The opinion gives profits of $19,780 and $107,416 and restitution of $116,223."
        #expect(AnswerCheck.missingValues(of: lead, in: second, computed: AnswerCheck.arithmetic(body)).isEmpty)
        // A figure the reading itself READ and the other lacks still differs.
        #expect(AnswerCheck.missingValues(of: lead, in: "The opinion gives profits of $19,780 and restitution of $116,223.",
                                          computed: AnswerCheck.arithmetic(body)) == ["107416"])
        #expect(AnswerCheck.arithmetic("no arithmetic here").isEmpty)
    }
}
