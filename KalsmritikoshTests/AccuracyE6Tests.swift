//
//  AccuracyE6Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E6 (FAIR7 §6 item 1, 2026-11-27): the second look's kept lines are ranked by what they share with the question
//  and the shown answer and up to ten are shown, instead of the first six in reply order — FAIR7 hard-solace q5's "ticked No
//  … relatives deal with the hospital" was the 11th of 15 kept look claims and fell under the cap, behind an OCR note, a page
//  count, a PAN and a CIN. Mechanical ordering only; no claim is judged.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E6 — the second look's lines are ranked by relevance, not reply order")
struct AccuracyE6Tests {
    static let question = "Is Rajesh Kumar Iyer the same person as R. K. Ayyar, and is he related to anyone at Solace Hospital?"
    static let answer = "The same director is named in more than one way; Dr. Menon's declaration lists a brother-in-law Rajesh Ayyar in medical equipment business."

    static let filler: [(String, String)] = [
        ("The scan's OCR note says vv was read for w.", "[OCR note: \"vv\" read for \"w\"; \"O\" for \"0\" in places]"),
        ("Only page 3 of 6 of the form was obtained.", "Page 3 of 6."),
        ("The signatory's PAN is recorded as AXXPA 4l92 K.", "PAN: AXXPA 4l92 K"),
        ("Vitalair's CIN is U33110KL2026PTC0871234.", "CIN: U33110KL2026PTC0871234"),
        ("Authorised and paid-up capital are each 1,00,000.", "Authorised capital (₹): 1,00,000 Paid-up capital (₹): 1,00,000"),
        ("The main activity is wholesale of medical and surgical equipment.", "Main activity: Wholesale of medical and surgical equipment"),
        ("No charges are registered.", "Charges registered: none"),
        ("The GSTIN on the invoice is 32AAKCV4471M1Z9.", "GSTIN: 32AAKCV4471M1Z9"),
        ("The declaration is dated 02/01/2026.", "Date: 02/01/2026"),
        ("The purchase order gives the vendor's address as Flat 7B.", "Vendor address: Flat 7B, Lakeview Residency"),
    ]
    static let relevant = ("On that declaration Dr. Menon ticked No to whether any of the listed relatives deal with the hospital.",
                           "Do any of the relatives listed above deal with the hospital? [X] No")

    @Test("FAIR7 solace q5: the relatives line ranks first although it was the 11th kept claim")
    func fair7Solace() {
        let claims = Self.filler + [Self.relevant]
        let ranked = CaseReader.rankedLookClaims(claims, question: Self.question, answer: Self.answer)
        #expect(ranked.first?.text == Self.relevant.0, Comment(rawValue: ranked.map(\.text).joined(separator: " | ")))
        // The note shows it: all quotes are in one document, so every claim verifies.
        let text = "Solace Hospital — HR declaration (scan)\n\n" + claims.map(\.1).joined(separator: "\n")
        let doc = CaseReader.Document(objectID: UUID(), fileName: "solace-hr-declaration-menon-scan.txt", text: text)
        let reply = Self.lookReply(claims)
        let note = CaseReader.secondLookNote(reply: reply, question: Self.question, documents: [doc], answer: Self.answer)
        #expect(note?.contains("[X] No") == true, Comment(rawValue: note ?? "nil"))
        #expect(note.map { $0.split(separator: "\n").filter { $0.hasPrefix("•") }.count } == CaseReader.maxLookLines)
        // Without the answer the question alone still lifts it (hospital, relatives share nothing — but "Hospital" does).
        #expect(CaseReader.rankedLookClaims(claims, question: Self.question, answer: "").first?.text == Self.relevant.0)
    }

    @Test("Generated: a claim sharing more of the question's words never ranks below one sharing fewer; ties keep reply order")
    func generated() {
        let words = ["Pemberton", "refund", "Harbor", "insurance", "ledger", "instalment", "Northgate", "Bluewater"]
        for n in 2...words.count {
            let question = "Did " + words.prefix(n).joined(separator: " and ") + " agree?"
            let strong = (text: "Note on " + words.prefix(n).joined(separator: ", ") + ".", quote: "q1")
            let weak = (text: "Note on " + words.prefix(max(1, n - 1)).joined(separator: ", ") + ".", quote: "q2")
            let none = (text: "An unrelated remark about the weather today.", quote: "q3")
            let ranked = CaseReader.rankedLookClaims([none, weak, strong], question: question, answer: "")
            #expect(ranked.first?.quote == "q1", Comment(rawValue: question))
            #expect(ranked.last?.quote == "q3", Comment(rawValue: question))
            let ties = CaseReader.rankedLookClaims([("same words Harbor", "a"), ("same words Harbor", "b"), ("same words Harbor", "c")], question: "Harbor?", answer: "")
            #expect(ties.map(\.quote) == ["a", "b", "c"], "ties keep reply order")
        }
    }

    @Test("Negatives: no question words at all keeps reply order; stop words and short words do not count")
    func negatives() {
        let claims = [("Alpha one.", "a"), ("Beta two.", "b")]
        #expect(CaseReader.rankedLookClaims(claims, question: "?", answer: "").map(\.quote) == ["a", "b"])
        #expect(CaseReader.relevanceTokens("Which of these documents states the answer about them?").isEmpty)
        #expect(CaseReader.relevanceTokens("Dr. Menon ticked No on 3 March 2026 for 50,000") == ["menon", "ticked", "3", "march", "2026", "50", "000"])
    }

    static func lookReply(_ claims: [(String, String)]) -> String {
        let items = claims.map { c in
            #"{"text": "\#(escape(c.0))", "quote": "\#(escape(c.1))", "passage": 1}"#
        }.joined(separator: ", ")
        return #"{"status": "answered", "addresses_question": "yes", "why": "it does", "claims": [\#(items)], "answer": "see claims"}"#
    }
    static func escape(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
}
