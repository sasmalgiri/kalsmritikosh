//
//  AccuracyE20Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E20–E21 (FAIR10 §2, 2026-11-30), the app-side defects of fair run 10:
//  E20 money by party: one transfer dated by the sender (01-10) and the receiver (02/10) is one movement when a reference code
//      joins it to one record and the rest could be the same (hard-vantage q1); a stated total and its itemised parts are not
//      both counted (intl5-barclays q1); a group name ("other connected companies") never joins another party by shared words
//      (intl5-barclays q1);
//  E21 the claim check: a comparison claim may take its other value from another document's verified quote when its own quote
//      anchors it; a date the question names after a comparison word is the question's reference point (hard-vantage q3).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E20–E21 — sender/receiver dates, totals with parts, group names, comparison claims")
struct AccuracyE20Tests {
    typealias C = VerifiedAnswerComposer

    static func rec(_ amount: String, _ from: String?, _ to: String, _ date: String?, ref: String?, doc: UUID, kind: String = "payment") -> CaseAIRecord {
        let text = "\(from ?? "?") → \(to): \(amount) (\(kind))" + (ref.map { ", ref " + $0 } ?? "")
        return CaseAIRecord(kind: .fact, text: text, entityType: CaseAIRecord.moneyType, role: kind, dateText: date, from: from, to: to,
                            relation: amount, quote: "\(to) \(amount) \(ref ?? "") \(date ?? "")", document: doc, origin: "picture")
    }
    static func flow(_ records: [CaseAIRecord], _ name: String) -> CaseAIUnderstanding.PartyFlow? {
        CaseAIUnderstanding.partyFlows(records).first { $0.names.contains(name) }
    }

    @Test("E20 (vantage q1): the ledger, the receiver's line and the coded sender's line a day earlier are one €500,000")
    func senderAndReceiverDays() throws {
        let ledger = UUID(), client = UUID(), ing = UUID(), ardmore = UUID()
        let records = [
            Self.rec("550000.00", "ARDMORE PROJECT SERVICES LTD ****2218", "TIDEWELL HOLDINGS BV", "2026-09-08", ref: "consultancy", doc: ardmore),
            Self.rec("500000.00", "Tidewell Holdings BV", "Hanley & Moore client account", "2026-10-02", ref: "VQ-TOP-01 deposit top-up from purchaser", doc: ledger, kind: "receipt"),
            Self.rec("500,000.00", "TIDEWELL HOLDINGS BV", "HANLEY & MOORE SOLICITORS CLIENT ACCOUNT", "02/10/2026", ref: "SEPA credit transfer IN", doc: client, kind: "receipt"),
            Self.rec("€ 500.000,00", "TIDEWELL HOLDINGS B.V.", "HANLEY & MOORE SOLICITORS CLIENT", "01-10-2026", ref: "VQ-TOP-01", doc: ing),
        ]
        let tidewell = try #require(Self.flow(records, "TIDEWELL HOLDINGS BV"))
        #expect(tidewell.outTotals == ["EUR": 500_000], "\(tidewell.outTotals)")
        #expect(tidewell.keptTotals == ["EUR": 50_000], "\(tidewell.keptTotals)")
        let line = CaseAIUnderstanding.flowLine(tidewell, number: [ardmore: 2, ledger: 5, client: 3, ing: 4])
        #expect(line.contains("recorded in [D3] [D4] [D5]"), Comment(rawValue: line))
    }

    @Test("E20 generated: any date style and order of records; a code within the clearing window joins")
    func senderAndReceiverGenerated() throws {
        let styles: [(String, String, String)] = [("2026-10-02", "02/10/2026", "01-10-2026"), ("2 October 2026", "02.10.2026", "1 Oct 2026"),
                                                 ("2026-10-05", "05/10/2026", "03-10-2026")]
        for (l, c, s) in styles {
            let ledger = UUID(), client = UUID(), sender = UUID()
            let records = [
                Self.rec("EUR 75,000.00", "Acme Trading GmbH", "Brook Ltd", l, ref: "INV-7781 goods", doc: ledger, kind: "receipt"),
                Self.rec("75,000.00", "ACME TRADING GMBH", "BROOK LTD", c, ref: "credit transfer", doc: client, kind: "receipt"),
                Self.rec("€ 75.000,00", "ACME TRADING GMBH", "BROOK LTD", s, ref: "INV-7781", doc: sender),
            ]
            for order in [records, records.reversed(), [records[2], records[0], records[1]]] {
                let brook = try #require(Self.flow(order, "Brook Ltd"))
                #expect(brook.inTotals == ["EUR": 75_000], "\(l) \(c) \(s): \(brook.inTotals)")
            }
        }
    }

    @Test("E20 negatives: a code outside the window, a contradicting code, another amount or payer, one document — kept apart")
    func senderAndReceiverNegatives() throws {
        let ledger = UUID(), client = UUID(), sender = UUID()
        func brookIn(_ last: CaseAIRecord) throws -> Decimal? {
            let records = [
                Self.rec("EUR 75,000.00", "Acme Trading GmbH", "Brook Ltd", "2026-10-02", ref: "INV-7781 goods", doc: ledger, kind: "receipt"),
                Self.rec("75,000.00", "ACME TRADING GMBH", "BROOK LTD", "02/10/2026", ref: "credit transfer", doc: client, kind: "receipt"),
                last,
            ]
            return try #require(Self.flow(records, "Brook Ltd")).inTotals["EUR"]
        }
        // Eight days before the receiver's credit: beyond the settlement window for the uncoded line.
        #expect(try brookIn(Self.rec("€ 75.000,00", "ACME TRADING GMBH", "BROOK LTD", "24-09-2026", ref: "INV-7781", doc: sender)) == 150_000)
        // Another invoice code is another payment.
        #expect(try brookIn(Self.rec("€ 75.000,00", "ACME TRADING GMBH", "BROOK LTD", "01-10-2026", ref: "INV-7782", doc: sender)) == 150_000)
        // Another amount, another payer.
        #expect(try brookIn(Self.rec("€ 75.500,00", "ACME TRADING GMBH", "BROOK LTD", "01-10-2026", ref: "INV-7781", doc: sender)) == 150_500)
        #expect(try brookIn(Self.rec("€ 75.000,00", "ZENITH METALS SA", "BROOK LTD", "01-10-2026", ref: "INV-7781", doc: sender)) == 150_000)
        // A second line of the ledger itself (same document) is a second payment.
        #expect(try brookIn(Self.rec("EUR 75,000.00", "Acme Trading GmbH", "Brook Ltd", "2026-10-01", ref: "INV-7781 goods", doc: ledger, kind: "receipt")) == 150_000)
    }

    @Test("E20 (barclays q1): the stated £11.7m total counts once; its three itemised parts are listed, not counted again")
    func totalWithParts() throws {
        let release = UUID()
        let records = [
            Self.rec("more than £13.9 million", "10 connected companies", "Oldcoft Ltd current account", nil, ref: "Funded through unarranged overdrafts", doc: release, kind: "transfer"),
            Self.rec("more than £11.7 million", "Oldcoft Ltd’s current account", "various recipients", nil, ref: "Payments out during the same period", doc: release),
            Self.rec("£1.675 million", "Oldcoft Ltd’s current account", "Dylan", nil, ref: "Received personally by Scott Dylan", doc: release, kind: "receipt"),
            Self.rec("more than £7.4 million", "Oldcoft Ltd’s current account", "Old3 Ltd’s account", nil, ref: "Transfer to Old3 Ltd", doc: release, kind: "transfer"),
            Self.rec("at least £1.545 million", "Oldcoft Ltd’s current account", "other connected companies", nil, ref: "Transfers to other connected companies", doc: release, kind: "transfer"),
        ]
        let account = try #require(Self.flow(records, "Oldcoft Ltd current account"))
        #expect(account.outTotals == ["GBP": 11_700_000], "\(account.outTotals)")
        // L4 (2026-12-12): "more than £13.9 million" in and "more than £11.7 million" out are bounds — no exact kept figure
        // (was GBP 2,200,000, a precision the release does not give).
        #expect(account.keptTotals.isEmpty, "\(account.keptTotals)")
        let line = CaseAIUnderstanding.flowLine(account, number: [release: 1])
        #expect(line.contains("GBP 13,900,000 − GBP 11,700,000 — not an exact figure"), Comment(rawValue: line))
        #expect(line.contains("not counted:"), Comment(rawValue: line))
        #expect(line.contains("part of the stated total GBP 11,700,000"), Comment(rawValue: line))
        // The payees "other connected companies" are not the 10 connected companies that paid in.
        let payers = try #require(Self.flow(records, "10 connected companies"))
        #expect(payers.inTotals.isEmpty, "\(payers.inTotals)")
        #expect(!payers.names.contains("other connected companies"))
    }

    @Test("E20 negatives: parts that exceed the total, a named counterparty, two documents, dated lines — all counted")
    func totalWithPartsNegatives() throws {
        let a = UUID(), b = UUID()
        func out(_ records: [CaseAIRecord]) throws -> Decimal? { try #require(Self.flow(records, "Kestrova Ltd")).outTotals["GBP"] }
        // The parts sum above the "total": not a breakdown, all counted.
        #expect(try out([Self.rec("£100,000", "Kestrova Ltd", "various recipients", nil, ref: nil, doc: a),
                         Self.rec("£60,000", "Kestrova Ltd", "Hale Ltd", nil, ref: nil, doc: a),
                         Self.rec("£50,000", "Kestrova Ltd", "Moss Ltd", nil, ref: nil, doc: a)]) == 210_000)
        // The big payment names a real payee: three payments.
        #expect(try out([Self.rec("£100,000", "Kestrova Ltd", "Brandt Holdings Ltd", nil, ref: nil, doc: a),
                         Self.rec("£30,000", "Kestrova Ltd", "Hale Ltd", nil, ref: nil, doc: a),
                         Self.rec("£20,000", "Kestrova Ltd", "Moss Ltd", nil, ref: nil, doc: a)]) == 150_000)
        // The parts are in another document: not this statement's breakdown.
        #expect(try out([Self.rec("£100,000", "Kestrova Ltd", "various recipients", nil, ref: nil, doc: a),
                         Self.rec("£30,000", "Kestrova Ltd", "Hale Ltd", nil, ref: nil, doc: b),
                         Self.rec("£20,000", "Kestrova Ltd", "Moss Ltd", nil, ref: nil, doc: b)]) == 150_000)
        // One part only: no breakdown.
        #expect(try out([Self.rec("£100,000", "Kestrova Ltd", "various recipients", nil, ref: nil, doc: a),
                         Self.rec("£30,000", "Kestrova Ltd", "Hale Ltd", nil, ref: nil, doc: a)]) == 130_000)
        // Dated statement lines are transactions, not a narrative's breakdown.
        #expect(try out([Self.rec("£100,000", "Kestrova Ltd", "various recipients", "2026-01-04", ref: nil, doc: a),
                         Self.rec("£30,000", "Kestrova Ltd", "Hale Ltd", "2026-01-05", ref: nil, doc: a),
                         Self.rec("£20,000", "Kestrova Ltd", "Moss Ltd", "2026-01-06", ref: nil, doc: a)]) == 150_000)
    }

    @Test("E20 group names: only words like 'connected companies' never join; a real name with such a word still does")
    func groupNames() {
        for g in ["10 connected companies", "other connected companies", "connected companies", "various recipients", "a family member",
                  "Oldcoft Ltd and other connected companies", "the other investors", "several related entities"] {
            #expect(CaseAIUnderstanding.isGroupName(g), Comment(rawValue: g))
        }
        for n in ["Okafor Family Trust", "Connected Logistics Ltd", "Hanley & Moore Solicitors client account", "Old3 Ltd’s account",
                  "Associated British Foods plc", "Dylan"] {
            #expect(!CaseAIUnderstanding.isGroupName(n), Comment(rawValue: n))
        }
        let d = UUID()
        // A real company name written two ways is still one party.
        let flows = CaseAIUnderstanding.partyFlows([
            Self.rec("£5,000", "Connected Logistics Ltd", "Hale Ltd", "2026-01-04", ref: nil, doc: d),
            Self.rec("£7,000", "Hale Ltd", "Connected Logistics", "2026-01-09", ref: nil, doc: d),
        ])
        #expect(flows.first { $0.names.contains("Connected Logistics Ltd") }?.names.contains("Connected Logistics") == true)
    }

    static let ing = "01-10-2026 SEPA overboeking naar HANLEY & MOORE SOLICITORS CLIENT € 500.000,00 € 52.500,00"
    static let client = "02/10/2026 SEPA credit transfer IN TIDEWELL HOLDINGS BV 500,000.00 2,300,000.00"
    static var passages: [C.Passage] { [C.Passage(objectID: UUID(), text: "Statement\n" + client + "\n"), C.Passage(objectID: UUID(), text: "ING\n" + ing + "\n")] }

    @Test("E21 (vantage q3): a comparison claim takes the other document's verified date; 'after 30 September' is the question's")
    func comparisonClaims() {
        let question = "Were all the deposits intact on 30 September 2026, as Declan Hanley told the Law Society?"
        let reply = #"""
        {"status":"answered","claims":[
          {"text":"The client account statement credits the 500,000.00 from TIDEWELL HOLDINGS BV on 02/10/2026.","quote":"02/10/2026 SEPA credit transfer IN TIDEWELL HOLDINGS BV 500,000.00","passage":1},
          {"text":"Tidewell's ING statement dates the € 500.000,00 transfer 01-10-2026, a conflict with the 02/10/2026 date on the client account statement; both are after 30 September.","quote":"01-10-2026 SEPA overboeking naar HANLEY & MOORE SOLICITORS CLIENT € 500.000,00","passage":2}]}
        """#
        let v = C.verify(C.parse(reply)!, passages: Self.passages, question: question, person: nil)
        #expect(v.dropped.isEmpty, "\(v.dropped)")
        let kept = v.verified.first { $0.text.hasPrefix("Tidewell") }
        #expect(kept?.support.contains { $0.hasPrefix("another document says: ") && $0.contains("02/10/2026") } == true, "\(kept?.support ?? [])")
    }

    @Test("E21 negatives: no comparison word, no anchor, an unverified other quote, a question date as a plain fact — dropped")
    func comparisonNegatives() {
        let question = "Were all the deposits intact on 30 September 2026?"
        let first = #"{"text":"The client account statement credits the 500,000.00 from TIDEWELL HOLDINGS BV on 02/10/2026.","quote":"02/10/2026 SEPA credit transfer IN TIDEWELL HOLDINGS BV 500,000.00","passage":1}"#
        func dropped(_ claim: String, withFirst: Bool = true) -> [String] {
            let reply = #"{"status":"answered","claims":["# + (withFirst ? first + "," : "") + claim + "]}"
            return C.verify(C.parse(reply)!, passages: Self.passages, question: question, person: nil).dropped
        }
        let quote = #""quote":"01-10-2026 SEPA overboeking naar HANLEY & MOORE SOLICITORS CLIENT € 500.000,00","passage":2"#
        // Misattribution: the ING statement does not write 02/10/2026, and nothing compares.
        #expect(dropped(#"{"text":"Tidewell's ING statement dates the € 500.000,00 transfer 02/10/2026.","# + quote + "}") == ["the date not in the quote"])
        // A comparison whose own quote holds none of its values is not anchored.
        #expect(dropped(#"{"text":"The client statement's 02/10/2026 differs from the 03/10/2026 date.","# + quote + "}") == ["the date not in the quote"])
        // The other date's quote was never verified.
        #expect(dropped(#"{"text":"The ING statement dates it 01-10-2026, a conflict with the 02/10/2026 date.","# + quote + "}", withFirst: false) == ["the date not in the quote"])
        // A question date stated as the document's fact still needs its quote.
        #expect(dropped(#"{"text":"Tidewell sent € 500.000,00 on 30 September.","# + quote + "}") == ["the date not in the quote"])
        // The question's date after a comparison word is the question's reference, but another date there is not.
        // L4 (2026-12-07): only when the claim states its own date on that side (L4CheckerFixesTests.questionDateNeedsOwnDate).
        #expect(C.strippingQuestionReferences("both are on 01-10-2026, after 30 September", question: question) == "both are on 01-10-2026, ")
        #expect(C.strippingQuestionReferences("both are after 29 September", question: question) == "both are after 29 September")
    }
}
