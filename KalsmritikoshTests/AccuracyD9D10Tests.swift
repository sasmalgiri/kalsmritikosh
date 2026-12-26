//
//  AccuracyD9D10Tests.swift
//  KalsmritikoshTests
//
//  Accuracy D9 (FAIR6 §6 item 3, 2026-11-26): a sum with minus terms shows the gross subtotal(s) and the net, each term
//  with its document, so a conclusion's "INR 100,000 went out … net INR 50,000" rests on the app's arithmetic.
//  Accuracy D10 (FAIR6 §6 item 5): the "differ only by rounding" note on a subtraction is given only when the two figures
//  could be one amount written twice — never when subtracting two different amounts.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy D9/D10 — gross subtotals of a net sum; rounding notes only for the same quantity")
struct AccuracyD9D10Tests {
    typealias C = VerifiedAnswerComposer

    static func call(_ plus: [String], _ minus: [String]) -> CaseAgent.Call {
        CaseAgent.Call(tool: "sum", fields: ["items": .array(plus.map { .string($0) }), "minus": .array(minus.map { .string($0) })])
    }

    @Test("FAIR6 inv104 q2: 'INR 100,000 went out … net INR 50,000' is shown with the gross subtotal")
    func inv104() async {
        let docs = [CaseReader.Document(objectID: UUID(), text: "12/03 Debit INR 60,000 to Mehta Traders"),
                    CaseReader.Document(objectID: UUID(), text: "15/03 Debit INR 40,000 to Mehta Traders"),
                    CaseReader.Document(objectID: UUID(), text: "20/03 Credit INR 50,000 from Mehta Traders (refund)")]
        let tools = CaseAgentTools(documents: docs)
        let out = await tools.run([Self.call(["INR 60,000", "INR 40,000"], ["INR 50,000"])])
        #expect(out.contains("INR 60,000 + INR 40,000 = INR 100,000 (gross of the added terms; terms from [D1], [D2])"), "\(out)")
        let arithmetic = tools.arithmetic
        #expect(arithmetic.contains("INR 60,000 + INR 40,000 − INR 50,000 = INR 50,000"), "\(arithmetic)")
        let claims = [C.VerifiedClaim(text: "INR 60,000 went out.", quote: "Debit INR 60,000 to Mehta Traders", passage: 1),
                      C.VerifiedClaim(text: "INR 40,000 went out.", quote: "Debit INR 40,000 to Mehta Traders", passage: 2),
                      C.VerifiedClaim(text: "INR 50,000 came back.", quote: "Credit INR 50,000 from Mehta Traders", passage: 3)]
        let passages = docs.map { C.Passage(objectID: $0.objectID, text: $0.text) }
        #expect(C.conclusionWithheld("INR 100,000 went out and INR 50,000 came back: net INR 50,000.", claims: claims, arithmetic: arithmetic, passages: passages) == nil)
        // Negatives: without the subtotal the gross is unbacked; a wrong gross is never backed.
        #expect(C.conclusionWithheld("INR 100,000 went out; net INR 50,000.", claims: claims, arithmetic: ["INR 60,000 + INR 40,000 − INR 50,000 = INR 50,000"], passages: passages) != nil)
        #expect(C.conclusionWithheld("INR 110,000 went out; net INR 50,000.", claims: claims, arithmetic: arithmetic, passages: passages) != nil)
    }

    @Test("Generated: any number of terms and currencies; subtracted subtotal with two or more minus terms; none without minus")
    func generated() {
        for cur in ["USD", "EUR", "INR", "GBP"] {
            for n in 2...5 {
                let plus = (1...n).map { "\(cur) \($0 * 1_000)" }
                let tags = (1...n).map { (term: plus[$0 - 1], tag: "[D\($0)]") }
                let gross = (1...n).reduce(0) { $0 + $1 * 1_000 }
                let lines = CaseAgent.subtotalLines(plus: tags, minus: [("\(cur) 500", "[D9]"), ("\(cur) 250", "[D8]")])
                #expect(lines.count == 2, "\(lines)")
                #expect(lines.first?.contains("= " + CaseAgent.format(Decimal(gross), cur) + " (gross of the added terms; terms from "
                                              + tags.map(\.tag).joined(separator: ", ") + ")") ?? false, "\(lines)")
                #expect(lines.last?.contains("= \(cur) 750 (subtotal of the subtracted terms; terms from [D9], [D8])") ?? false, "\(lines)")
                #expect(CaseAgent.subtotalLines(plus: tags, minus: []).isEmpty)
            }
        }
        #expect(CaseAgent.subtotalLines(plus: [("USD 5", "[D1]")], minus: [("USD 2", "[D2]")]).isEmpty, "one term each side: the net line is all")
    }

    @Test("D10: the rounding note only for one amount written twice")
    func d10() async {
        #expect(CaseAgent.sameQuantityRounding("about $2 million", "$1,985,754") != nil)
        #expect(CaseAgent.sameQuantityRounding("$1.6 million", "$1,575,000") != nil)
        #expect(CaseAgent.sameQuantityRounding("nearly 3 years", "2 years 11 months") != nil)
        // FAIR6 sharma q6 and other subtractions of different amounts.
        #expect(CaseAgent.sameQuantityRounding("just over $2.1 million", "$680,000") == nil)
        #expect(CaseAgent.sameQuantityRounding("about $2 million", "$1,600,000") == nil, "20 % apart inside the coarse band")
        #expect(CaseAgent.sameQuantityRounding("$2.1 million", "$1.4 million") == nil)
        for (big, small) in [(1_000_000, 650_000), (50_000, 20_000), (9_000, 1_000)] {
            #expect(CaseAgent.sameQuantityRounding("about $\(big)", "$\(small)") == nil, "\(big) − \(small)")
        }
        let tools = CaseAgentTools(documents: [CaseReader.Document(objectID: UUID(), text: "just over $2.1 million; around $680,000")])
        let out = await tools.run([Self.call(["just over $2.1 million"], ["around $680,000"])])
        #expect(!out.contains("only by rounding"), "\(out)")
        let same = await tools.run([Self.call(["$1.6 million"], ["$1,575,000"])])
        #expect(same.contains("these differ only by rounding at the stated precision"), "\(same)")
    }
}
