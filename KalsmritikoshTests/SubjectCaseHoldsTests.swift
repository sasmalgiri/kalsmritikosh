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

    @Test("Recommendation (owner 2026-12-23): a count or product the APP computed backs a conclusion; one the AI made does not")
    func appCountsAndProducts() throws {
        let x = try #require(CaseAgent.factor("1,560 units")), y = try #require(CaseAgent.factor("USD 780.00"))
        #expect(x.currency == nil && y.currency == "USD")
        let line = CaseAgent.productLine(a: "1,560 units", b: "USD 780.00", x: x, y: y)
        #expect(line == "1,560 units × USD 780.00 = USD 1,216,800.00 (the app's exact product)")
        #expect(C.valueMissing(claim: "The missing laptops were invoiced at USD 1,216,800.", quote: line, passage: line) == nil)
        #expect(C.valueMissing(claim: "The missing laptops were invoiced at USD 1,216,800.", quote: "2,400 units at USD 780.00", passage: "") != nil,
                "without the app's product the figure is still held back")
        let count = "Count (exact, by the app): 9 distinct of 9 — 18 Jan; 15 Feb; 14 Mar; 11 Apr; 16 May; 13 Jun; 11 Jul; 15 Aug; 12 Sep"
        #expect(C.valueMissing(claim: "He was paid for 9 programmes.", quote: count, passage: count) == nil)
        #expect(CaseAgent.factor("no number here") == nil)
    }

    @Test("Shapes that already matched: a leading zero, a time with seconds, a year range")
    func alreadyMatched() {
        #expect(C.valueMissing(claim: "manifest sheet 212, line 11", quote: "cites manifest sheet 0212 line 11", passage: "") == nil)
        #expect(C.valueMissing(claim: "paid at 23:52:08", quote: "Time 23:52:08 Total $14.37", passage: "") == nil)
        #expect(C.valueMissing(claim: "payments in 2023-24 totalled 58,700", quote: "Payments 2023-24 total 58,700", passage: "") == nil)
    }
}
