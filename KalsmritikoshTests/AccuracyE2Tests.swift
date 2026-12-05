//
//  AccuracyE2Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E2 (FAIR7 §6 item 3, 2026-11-27): the months of a list that shares ONE year each take that year — "declared
//  bankrupt in October and August 2025" states October 2025 and August 2025, so a claim's "October 2025" is backed by that
//  quote and a conclusion naming it is shown (FAIR7 intl5-barclays q4: the claim was dropped as "the date not in the quote"
//  and the conclusion withheld). Property-style over months, joiners and years, plus negatives.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E2 — a month list sharing one year dates every month")
struct AccuracyE2Tests {
    typealias C = VerifiedAnswerComposer

    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    @Test("FAIR7 barclays q4: 'October and August 2025' backs 'October 2025' in a claim and in the conclusion")
    func fair7Barclays() {
        let text = "Insolvency Service\n12 November 2025\n\nAntrobus, 39, and Mason, 36, were also declared bankrupt in October and August 2025 respectively."
        let q = "Antrobus, 39, and Mason, 36, were also declared bankrupt in October and August 2025"
        let p = [C.Passage(objectID: UUID(), text: text, fileName: "insolvency-service-release.txt")]
        #expect(C.whyNot(C.Claim(text: "Antrobus was declared bankrupt in October 2025 and Mason in August 2025.", quote: q, passage: 1, about: nil), passages: p) == nil)
        #expect(C.whyNot(C.Claim(text: "Antrobus was declared bankrupt in September 2025.", quote: q, passage: 1, about: nil), passages: p) != nil)
        let withheld = C.conclusionWithheld("The releases do not agree: this one pairs Antrobus with October 2025.",
                                            claims: [C.VerifiedClaim(text: "Antrobus was declared bankrupt in October 2025.", quote: q, passage: 1)],
                                            arithmetic: [], passages: p)
        #expect(withheld == nil, Comment(rawValue: withheld ?? ""))
        #expect(C.listedMonthYears(quote: q).map(\.month) == [10, 8])
        #expect(C.listedMonthYears(quote: q).allSatisfy { $0.year == 2025 && $0.day == nil })
    }

    @Test("Generated: two or three months, every joiner, several years")
    func generated() {
        let joiners = [" and ", ", ", " or ", "/", " & ", ", and "]
        for year in [1998, 2017, 2025] {
            for (i, first) in Self.months.enumerated() {
                let second = Self.months[(i + 5) % 12], third = Self.months[(i + 9) % 12]
                for j in joiners {
                    let two = "the hearings were held in \(first)\(j)\(second) \(year) at the court"
                    let got = C.listedMonthYears(quote: two)
                    #expect(got == [C.Day(year: year, month: i + 1, day: nil), C.Day(year: year, month: (i + 5) % 12 + 1, day: nil)], Comment(rawValue: two))
                    let three = "in \(first), \(second)\(j)\(third) \(year)"
                    #expect(C.listedMonthYears(quote: three).count == 3, Comment(rawValue: three))
                    #expect(C.listedMonthYears(quote: three).allSatisfy { $0.year == year }, Comment(rawValue: three))
                }
            }
        }
    }

    @Test("Negatives: one month, no year, full dates, the verb 'may', a day before the list, a year not after the list")
    func negatives() {
        #expect(C.listedMonthYears(quote: "declared bankrupt in August 2025").isEmpty)
        #expect(C.listedMonthYears(quote: "in October and August").isEmpty)
        #expect(C.listedMonthYears(quote: "on 3 October and 5 August 2025").isEmpty, "two full dates, read by the date readers")
        #expect(C.listedMonthYears(quote: "on October 3 and August 2025").isEmpty)
        #expect(C.listedMonthYears(quote: "it may and June 2025 showed").isEmpty, "the verb may is not a month")
        #expect(C.listedMonthYears(quote: "October and August; in 2025 they").isEmpty)
        // Without the list the claim's earlier month is still unbacked.
        let text = "Report\n\nThey were declared bankrupt in August 2025."
        let p = [C.Passage(objectID: UUID(), text: text)]
        #expect(C.whyNot(C.Claim(text: "Declared bankrupt in October 2025.", quote: "declared bankrupt in August 2025", passage: 1, about: nil), passages: p) != nil)
    }
}
