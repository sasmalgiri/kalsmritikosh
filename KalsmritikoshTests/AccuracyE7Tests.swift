//
//  AccuracyE7Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E7 + E9 (FAIR8 §6, 2026-11-28).
//  E7: "22 in Documents 1 and 2 and 24 in Document 3" — a list of sent documents ends at the last number that is one; a
//  later number joined by "and" is text, checked as a value (new8-ransom q7: the conclusion was withheld for the reference
//  "Documents 1 and 2 and 24"). A label whose first number is no sent document is unchanged (still unknown unless a document
//  writes it).
//  E9: the question's money-by-party lines (the app's exact sums over quote-checked records) back a conclusion's "kept"
//  figure like a sum tool's result (hard-meridian q1 / hard-solace q1: "Larkfield kept 20,000" withheld as unbacked).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E7 + E9 — document lists with a trailing value; money lines as arithmetic")
struct AccuracyE7Tests {
    typealias C = VerifiedAnswerComposer

    static let p = [C.Passage(objectID: UUID(), text: "Release one\nNovember 8, 2021\n\nYaroslav Vasinskyi, 22, a Ukrainian national, was charged.", fileName: "ransom-2021-11-08.txt"),
                    C.Passage(objectID: UUID(), text: "Release two\nMarch 9, 2022\n\nYaroslav Vasinskyi, 22, was arraigned today.", fileName: "ransom-2022-03-09.txt"),
                    C.Passage(objectID: UUID(), text: "Release three\nMay 1, 2024\n\nYaroslav Vasinskyi, also known as Rabotnik, 24, was sentenced.", fileName: "ransom-2024-05-01.txt")]

    @Test("FAIR8 ransom q7: 'His age is 22 in Documents 1 and 2 and 24 in Document 3' is shown")
    func fair8Ransom() {
        let claims = [C.VerifiedClaim(text: "Document 1 gives his age as 22.", quote: "Yaroslav Vasinskyi, 22, a Ukrainian national", passage: 1),
                      C.VerifiedClaim(text: "Document 2 gives his age as 22.", quote: "Yaroslav Vasinskyi, 22, was arraigned today", passage: 2),
                      C.VerifiedClaim(text: "Document 3 gives his age as 24.", quote: "Yaroslav Vasinskyi, also known as Rabotnik, 24, was sentenced", passage: 3)]
        let c = "His age is 22 in Documents 1 and 2 and 24 in Document 3 — a scope difference, not a conflict."
        #expect(C.conclusionWithheld(c, claims: claims, arithmetic: [], passages: Self.p) == nil)
        // The trailing number is still a value: a wrong one is withheld.
        #expect(C.conclusionWithheld("His age is 22 in Documents 1 and 2 and 25 in Document 3.", claims: claims, arithmetic: [], passages: Self.p) != nil)
        // A list that starts with a document no one sent is still an unknown reference.
        #expect(C.conclusionWithheld("Documents 7 and 8 agree on 22.", claims: claims, arithmetic: [], passages: Self.p)?.contains("reference") == true)
        // A list wholly in range is a label as before.
        #expect(C.conclusionWithheld("Documents 1, 2 and 3 all name him.", claims: claims, arithmetic: [], passages: Self.p) == nil)
    }

    @Test("Generated: any in-range prefix followed by an out-of-range number keeps the number as a value")
    func generated() {
        for sent in 2...6 {
            let passages = (1...sent).map { C.Passage(objectID: UUID(), text: "Doc \($0)\n\nThe figure is 40 here and 41 there.", fileName: "d\($0).txt") }
            let claims = [C.VerifiedClaim(text: "The figure is 40.", quote: "The figure is 40 here and 41 there", passage: 1)]
            for prefixLen in 1...sent {
                let list = (1...prefixLen).map(String.init).joined(separator: " and ")
                let ok = "It is 40 in Documents \(list) and 41 elsewhere."
                #expect(C.conclusionWithheld(ok, claims: claims, arithmetic: [], passages: passages) == nil, Comment(rawValue: ok))
                let bad = "It is 40 in Documents \(list) and 99 elsewhere."
                #expect(C.conclusionWithheld(bad, claims: claims, arithmetic: [], passages: passages) != nil, Comment(rawValue: bad))
            }
        }
    }

    @Test("E9: a money-by-party line backs the conclusion's kept figure; without it the figure is withheld")
    func moneyLines() {
        let text = "Bank statement\n28 Apr 2026\n\nLARKFIELD EDUCATIONAL SUPPLIES LTD ****3307 received 310,000.00 on 28 Apr and paid 150,000.00, 40,000.00 and 100,000.00."
        let p = [C.Passage(objectID: UUID(), text: text, fileName: "meridian-bank.txt")]
        let claims = [C.VerifiedClaim(text: "Larkfield received 310,000.00 and paid out 150,000.00, 40,000.00 and 100,000.00.", quote: "received 310,000.00 on 28 Apr and paid 150,000.00, 40,000.00 and 100,000.00", passage: 1)]
        let line = "- LARKFIELD EDUCATIONAL SUPPLIES LTD (also written: LARKFIELD EDUCATIONAL SUPPLIES LTD ****3307): kept (in − out) 310,000 − 290,000 = 20,000; money in 310,000 (2026-04-28, recorded in [D3] [D4]); money out 100,000 + 150,000 + 40,000 = 290,000"
        let c = "By the app's exact money work Larkfield kept 20,000 (310,000 in minus 290,000 out)."
        #expect(C.conclusionWithheld(c, claims: claims, arithmetic: [], passages: p) != nil, "without the line 20,000 and 290,000 are unbacked")
        #expect(C.conclusionWithheld(c, claims: claims, arithmetic: [line], passages: p) == nil)
        #expect(C.conclusionWithheld("Larkfield kept 25,000.", claims: claims, arithmetic: [line], passages: p) != nil, "a figure the line does not give is still withheld")
        // The money lines are what the question task carries (F2) and what the verdict now receives (E9).
        #expect(CaseReader.taskNotesLead.contains("exact money work"))
    }
}
