//
//  AccuracyE5Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E5 (FAIR7 §6 item 4, 2026-11-27): a C0 / C1 control character inside a word of a document ("ASDE\u{1E}X", a PDF
//  extraction's hyphen artefact; a soft hyphen; a zero-width space) no longer defeats the quote check — both sides of the
//  match drop them, whitespace characters stay. FAIR7 real3-jfk: five quotes "not in passage" and the q5 conclusion withheld.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E5 — control characters inside a word do not defeat the quote check")
struct AccuracyE5Tests {
    typealias C = VerifiedAnswerComposer

    @Test("FAIR7 jfk: 'ASDE\\u{1E}X' in the document matches the reader's 'ASDEX' and the reverse")
    func fair7JFK() {
        let text = "NTSB Aviation Investigation Final Report\n\nASDE\u{1E}X data indicated the airplane reached 50 knots and was positioned between taxiways K3 and K4 before rejecting its takeoff."
        let p = [C.Passage(objectID: UUID(), text: text, fileName: "jfk-analysis.txt")]
        let quote = "ASDEX data indicated the airplane reached 50 knots and was positioned between taxiways K3 and K4 before rejecting its takeoff."
        #expect(C.whyNot(C.Claim(text: "The airplane reached 50 knots before rejecting the takeoff.", quote: quote, passage: 1, about: nil), passages: p) == nil)
        #expect(C.whyNot(C.Claim(text: "The airplane reached 50 knots before rejecting the takeoff.", quote: "ASDE\u{1E}X data indicated the airplane reached 50 knots", passage: 1, about: nil), passages: p) == nil)
        #expect(C.conclusionWithheld("The airplane had reached 50 knots.", claims: [C.VerifiedClaim(text: "It reached 50 knots.", quote: quote, passage: 1)], arithmetic: [], passages: p) == nil)
    }

    @Test("Generated: every C0 / C1 control, soft hyphen and zero-width character is dropped; tab, newline and CR are spaces")
    func generated() {
        var controls: [Character] = []
        for v in Array(0x00...0x08) + [0x0B, 0x0C] + Array(0x0E...0x1F) + Array(0x7F...0x9F) + [0xAD, 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF] {
            if let s = UnicodeScalar(v) { controls.append(Character(s)) }
        }
        for c in controls {
            #expect(VerifiedRecordExtractor.normalized("ASDE\(c)X data") == "asdex data", "U+\(String(c.unicodeScalars.first!.value, radix: 16))")
            #expect(VerifiedRecordExtractor.normalized("taxi\(c)way") == VerifiedRecordExtractor.normalized("taxiway"))
        }
        for ws in ["\t", "\n", "\r", "\r\n", "\u{00A0}"] {
            #expect(VerifiedRecordExtractor.normalized("ASDE\(ws)X") == "asde x", "whitespace stays a separator")
        }
    }

    @Test("Negatives: a different word, a missing letter and a digit change still fail")
    func negatives() {
        let text = "Report\n\nASDE\u{1E}X data indicated the airplane reached 50 knots."
        let p = [C.Passage(objectID: UUID(), text: text)]
        #expect(C.whyNot(C.Claim(text: "It reached 50 knots.", quote: "ASDE data indicated the airplane reached 50 knots.", passage: 1, about: nil), passages: p) != nil)
        #expect(C.whyNot(C.Claim(text: "It reached 50 knots.", quote: "ASDEX data indicated the airplane reached 55 knots.", passage: 1, about: nil), passages: p) != nil)
        #expect(VerifiedRecordExtractor.normalized("ASDE-X") != VerifiedRecordExtractor.normalized("ASDEX"), "a visible hyphen is a character")
    }
}
