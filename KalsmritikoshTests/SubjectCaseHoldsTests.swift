//
//  SubjectCaseHoldsTests.swift
//  KalsmritikoshTests
//
//  Subject-case run (owner 2026-12-22/23, 36 live cases): conclusions held back because "the number/date in it is not in any
//  checked quote". The shapes seen there, checked against the value check: a date written in words was a real gap (fixed);
//  a leading zero, a time with seconds and a year range already matched (those holds were numbers truly not quoted).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Subject-case holds: shapes the value check must match")
struct SubjectCaseHoldsTests {
    typealias C = VerifiedAnswerComposer

    @Test("A certificate's date in words backs the same date in digits; another day or year does not")
    func wordDates() {
        #expect(C.valueMissing(claim: "born on 14 June 1931", quote: "Date of birth: Fourteenth June 1931", passage: "") == nil)
        #expect(C.valueMissing(claim: "born on 14 June 1931", quote: "born on the fourteenth of June 1931", passage: "") == nil)
        #expect(C.valueMissing(claim: "died 21 March 1944", quote: "died March the twenty-first, 1944", passage: "") == nil)
        #expect(C.valueMissing(claim: "born on 15 June 1931", quote: "Date of birth: Fourteenth June 1931", passage: "") != nil)
        #expect(C.valueMissing(claim: "born on 14 June 1930", quote: "Date of birth: Fourteenth June 1931", passage: "") != nil)
        #expect(C.ordinalDayDates("the second witness") == "the second witness", "an ordinal without a month stays a word")
    }

    @Test("The handwritten notes' figures match their quotes in any form (so the unconfirmed note answers were not a value slip)")
    func noteFigures() {
        let q1 = "D.H. -> my acct  K.A. -> Lyn's  L.B. + P.R. -> Tom  keep each under 2,100/mo  NO overtime on these  G"
        let q2 = "Rowan -> H before Sept  trucks to Pete @ 9k each  cash to Jersey a/c (Ruth)  creditors mtg - say  NOTHING re Rowan  V."
        for (claim, quote) in [("The note says to keep each under 2,100 a month.", q1), ("keep each under £2,100 a month", q1),
                               ("keep each under 2,100/mo", q1), ("The note says to send the cash to a Jersey account (Ruth).", q2),
                               ("trucks to Pete at 9k each", q2), ("trucks to Pete at £9,000 each", q2)] {
            #expect(C.valueMissing(claim: claim, quote: quote, passage: quote) == nil, "\(claim)")
        }
    }

    @Test("Shapes that already matched: a leading zero, a time with seconds, a year range")
    func alreadyMatched() {
        #expect(C.valueMissing(claim: "manifest sheet 212, line 11", quote: "cites manifest sheet 0212 line 11", passage: "") == nil)
        #expect(C.valueMissing(claim: "paid at 23:52:08", quote: "Time 23:52:08 Total $14.37", passage: "") == nil)
        #expect(C.valueMissing(claim: "payments in 2023-24 totalled 58,700", quote: "Payments 2023-24 total 58,700", passage: "") == nil)
    }
}
