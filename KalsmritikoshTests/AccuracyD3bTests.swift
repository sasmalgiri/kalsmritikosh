//
//  AccuracyD3bTests.swift
//  KalsmritikoshTests
//
//  Accuracy D3b (FAIR6 §6 item 4, 2026-11-26): money by party counts ONCE a payment recorded dated in one document and
//  undated (or dated by month only) in another, when amount, currency, payer and payee match, the references do not
//  contradict (two different codes) and the month fits; with two or more dated candidates both stay, the undated one says
//  "may be the same as …". An account label written as one word and a tail ("Larkfield ****3307") is the one party whose
//  full name starts with that word. Tests both ways: FAIR6 meridian / solace, generated variants, and separate payments
//  that must stay separate.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy D3b — one payment dated in one document and undated in another is counted once")
struct AccuracyD3bTests {
    static func rec(_ amount: String, _ from: String, _ to: String, _ date: String?, ref: String?, doc: UUID, kind: String = "payment") -> CaseAIRecord {
        let text = "\(from) → \(to): \(amount) (\(kind))" + (ref.map { ", ref " + $0 } ?? "")
        return CaseAIRecord(kind: .fact, text: text, entityType: CaseAIRecord.moneyType, role: kind, dateText: date, from: from, to: to,
                            relation: amount, quote: "\(to) \(amount) \(ref ?? "")", document: doc, origin: "picture")
    }
    static func flow(_ records: [CaseAIRecord], _ name: String) -> CaseAIUnderstanding.PartyFlow? {
        CaseAIUnderstanding.partyFlows(records).first { $0.names.contains(name) }
    }

    @Test("FAIR6 meridian: the Hollins grant (dated bank line, undated award letter) is one receipt; Larkfield's account is Larkfield")
    func meridian() throws {
        let bank = UUID(), letter = UUID(), statement = UUID()
        let records = [
            Self.rec("2400000.00", "HOLLINS FOUNDATION", "MERIDIAN CHILDRENS LITERACY TRUST ****6620", "2026-03-20", ref: "HF/2026/118", doc: bank, kind: "receipt"),
            Self.rec("£2.4 million", "The Hollins Foundation", "Meridian Childrens Literacy Trust", nil, ref: "restricted grant award", doc: letter, kind: "receipt"),
            Self.rec("310000.00", "MERIDIAN CHILDRENS LITERACY TRUST ****6620", "LARKFIELD EDUCATIONAL SUPPLIES LTD", "2026-04-28", ref: "LES-221", doc: bank),
            Self.rec("150,000.00", "Larkfield ****3307", "S MCGILLAN ****8812", "2026-05-02", ref: "Faster payment out", doc: statement, kind: "transfer"),
        ]
        let trust = try #require(Self.flow(records, "Meridian Childrens Literacy Trust"))
        #expect(trust.inTotals == ["GBP": 2_400_000], "\(trust.inTotals)")
        let larkfield = try #require(Self.flow(records, "LARKFIELD EDUCATIONAL SUPPLIES LTD"))
        #expect(larkfield.names.contains("Larkfield ****3307"), "\(larkfield.names)")
        #expect(larkfield.keptTotals.values.first == 160_000, "\(larkfield.keptTotals)")
    }

    @Test("FAIR6 solace: a dated debit (open day/month order) and 'released in June' are one payment")
    func solace() throws {
        let d2 = UUID(), d5 = UUID()
        let records = [
            Self.rec("2400000.00", "Solace Multispeciality Hospital HDFC XXXX2201", "VITALAIR MEDISYSTEMS PVT LTD", "08/06/2026", ref: "SMH PO 0612, RT2606080041", doc: d2),
            Self.rec("INR 2.4 million", "Solace Multispeciality Hospital", "Vitalair Medisystems Pvt Ltd", "June", ref: "advance released in June per board note", doc: d5),
        ]
        let hospital = try #require(Self.flow(records, "Solace Multispeciality Hospital"))
        #expect(hospital.outTotals == ["INR": 2_400_000], "\(hospital.outTotals)")
    }

    @Test("Generated: any currency, amount style, undated or month-only — merged; a second dated candidate keeps both and says so")
    func generated() throws {
        for (dated, undated, value) in [("50000.00", "USD 50,000", Decimal(50_000)), ("1,25,000.00", "Rs 1.25 lakh", Decimal(125_000)),
                                        ("EUR 7.500,00", "€7,500", Decimal(7_500)), ("980000", "£980,000", Decimal(980_000))] {
            for when in [nil, "March 2026", "March", "in March"] as [String?] {
                let a = UUID(), b = UUID(), c = UUID()
                let one = [Self.rec(dated, "Alpha Ltd", "Beta Holdings", "2026-03-11", ref: "INV-4410", doc: a),
                           Self.rec(undated, "Alpha Limited", "Beta Holdings", when, ref: nil, doc: b)]
                let f = try #require(Self.flow(one, "Beta Holdings"))
                #expect(f.inTotals.values.reduce(0, +) == value, "\(dated) / \(undated) \(when ?? "undated"): \(f.inTotals)")
                // Two dated payments of the same amount elsewhere: the undated one is kept, and says it may be one of them.
                let two = one + [Self.rec(dated, "Alpha Ltd", "Beta Holdings", "2026-03-25", ref: "INV-4411", doc: c)]
                let g = try #require(Self.flow(two, "Beta Holdings"))
                // Accuracy E15 (FAIR9): the undated one is listed but NOT counted (it may be either dated payment).
                #expect(g.inTotals.values.reduce(0, +) == value * 2, "\(g.inTotals)")
                let line = CaseAIUnderstanding.flowLine(g, number: [a: 1, b: 2, c: 3])
                #expect(line.contains("not counted: ") && line.contains("may be the same as the movement dated"), "\(line)")
            }
        }
    }

    @Test("Never merged: another month, a contradicting reference, one document, another payer, two undated lines of one document")
    func separate() throws {
        let a = UUID(), b = UUID()
        func total(_ r: [CaseAIRecord]) throws -> Decimal { try #require(Self.flow(r, "Beta Holdings")).inTotals.values.reduce(0, +) }
        let dated = Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", "2026-03-11", ref: "INV-1", doc: a)
        #expect(try total([dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", "April 2026", ref: nil, doc: b)]) == 10_000)
        #expect(try total([dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", "March 2025", ref: nil, doc: b)]) == 10_000)
        #expect(try total([dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", nil, ref: "INV-2", doc: b)]) == 10_000)
        #expect(try total([dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", nil, ref: nil, doc: a)]) == 10_000, "same document: two lines")
        #expect(try total([dated, Self.rec("5,000.00", "Gamma Ltd", "Beta Holdings", nil, ref: nil, doc: b)]) == 10_000)
        #expect(try total([dated, Self.rec("5,001.00", "Alpha Ltd", "Beta Holdings", nil, ref: nil, doc: b)]) == 10_001)
        let euro = Self.rec("EUR 5,000", "Alpha Ltd", "Beta Holdings", "2026-03-11", ref: nil, doc: a)
        let dollars = try #require(Self.flow([euro, Self.rec("USD 5,000", "Alpha Ltd", "Beta Holdings", nil, ref: nil, doc: b)], "Beta Holdings"))
        #expect(dollars.inTotals == ["EUR": 5_000, "USD": 5_000], "another currency is another payment: \(dollars.inTotals)")
        // Accuracy E15 (FAIR9): two undated lines of one document are one restatement unless one carries a reference CODE
        // (a ledger line); "CHQ-0002" keeps the second line its own payment.
        let twoUndated = [dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", nil, ref: nil, doc: b),
                          Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", nil, ref: "CHQ-0002", doc: b)]
        #expect(try total(twoUndated) == 10_000, "one of the two undated lines is the dated payment; the coded other stays")
        let twoProse = [dated, Self.rec("5,000.00", "Alpha Ltd", "Beta Holdings", nil, ref: nil, doc: b),
                        Self.rec("5,000.00", "Alpha Limited", "Beta Holdings", nil, ref: "the payment described above", doc: b)]
        #expect(try total(twoProse) == 5_000, "two code-less undated sentences of one document are one payment, which is the dated one")
    }

    @Test("Account labels: joined only when one full name starts with the word and the label has one tail")
    func accountLabels() {
        let a = UUID(), b = UUID()
        let base = [Self.rec("1,000.00", "Larkfield ****3307", "Garside ****1174", "2026-05-01", ref: nil, doc: a),
                    Self.rec("2,000.00", "Meridian Trust", "Larkfield Educational Supplies Ltd", "2026-04-28", ref: nil, doc: b)]
        #expect(Self.flow(base, "Larkfield Educational Supplies Ltd")?.names.contains("Larkfield ****3307") == true)
        let twoCompanies = base + [Self.rec("3,000.00", "Meridian Trust", "Larkfield Garden Centre", "2026-04-29", ref: nil, doc: b)]
        #expect(Self.flow(twoCompanies, "Larkfield Educational Supplies Ltd")?.names.contains("Larkfield ****3307") == false)
        let twoTails = base + [Self.rec("4,000.00", "Larkfield ****9911", "Garside ****1174", "2026-05-03", ref: nil, doc: a)]
        #expect(Self.flow(twoTails, "Larkfield Educational Supplies Ltd")?.names.contains("Larkfield ****3307") == false)
        let otherWord = [Self.rec("1,000.00", "Kerr ****3307", "Garside ****1174", "2026-05-01", ref: nil, doc: a),
                         Self.rec("2,000.00", "Meridian Trust", "Larkfield Educational Supplies Ltd", "2026-04-28", ref: nil, doc: b)]
        #expect(Self.flow(otherWord, "Larkfield Educational Supplies Ltd")?.names.contains("Kerr ****3307") == false)
    }
}
