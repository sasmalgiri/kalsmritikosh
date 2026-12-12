//
//  AccuracyD7Tests.swift
//  KalsmritikoshTests
//
//  Accuracy D7 (FAIR6 §6 item 1, 2026-11-26): a year RANGE or list naming documents ("the 2016–2017 Lusk releases", "the
//  2018–2019 releases", "the 2014 and 2016 filings", "the 2016-17 reports") is a label, confirmed against the sent
//  documents' own dates and headers — blanked only when every year it names is a sent document's own year. Property-style
//  over generated years and separators, the FAIR6 examples, and negatives (a year no document has, a wrong amount beside the
//  label, a count hidden after a list joiner).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy D7 — year ranges naming documents are labels")
struct AccuracyD7Tests {
    typealias C = VerifiedAnswerComposer

    static func releases(_ years: [Int]) -> [C.Passage] {
        years.enumerated().map { i, y in
            C.Passage(objectID: UUID(), text: "Press release\nMarch \(i + 3), \(y)\n\nThe defendant admitted the scheme involved about $230,000 in releases.",
                      fileName: "lusk-release-\(y)-03-0\(i + 3).txt")
        }
    }
    static let quote = "The defendant admitted the scheme involved about $230,000"
    static func withheld(_ conclusion: String, _ p: [C.Passage], quote: String = quote, passage: Int = 1) -> String? {
        C.conclusionWithheld(conclusion, claims: [C.VerifiedClaim(text: "About $230,000.", quote: quote, passage: passage)], arithmetic: [], passages: p)
    }

    @Test("FAIR6 archcoal q6 / leondi q7 / newark q6: a year range naming the releases is shown")
    func fair6() {
        let p = Self.releases([2016, 2017])
        #expect(Self.withheld("The 2016–2017 Lusk releases put the scheme at about $230,000; consistent, not a conflict.", p) == nil)
        let q = Self.releases([2018, 2019])
        #expect(Self.withheld("The 2018–2019 releases agree on about $230,000.", q) == nil)
        #expect(Self.withheld("The 2016–2017 releases give about $230,000.", p) == nil)
    }

    @Test("Generated: every range separator, short ends, lists; any two document years")
    func generated() {
        for (a, b) in [(2009, 2010), (2014, 2016), (1998, 2003), (2021, 2026)] {
            let p = Self.releases([a, b])
            let short = String(format: "%02d", b % 100)
            for label in ["\(a)–\(b)", "\(a)—\(b)", "\(a)-\(b)", "\(a) to \(b)", "\(a) through \(b)", "\(a) and \(b)", "\(a), \(b)",
                          "\(a)–\(short)", "\(a)-\(short)"] {
                #expect(Self.withheld("The \(label) releases give about $230,000.", p) == nil, "\(label)")
                #expect(Self.withheld("The \(label) releases give about $231,000.", p) != nil, "wrong amount beside \(label)")
                // A claim naming the range is checked the same way.
                #expect(C.whyNot(C.Claim(text: "The \(label) releases give about $230,000.", quote: Self.quote, passage: 1, about: nil), passages: p) == nil, "\(label)")
            }
        }
    }

    @Test("Negatives: a year no document is dated, a backwards range, a count after a list joiner")
    func negatives() {
        let p = Self.releases([2018, 2019])
        #expect(Self.withheld("The 2018–2021 releases give about $230,000.", p) != nil, "no 2021 document")
        #expect(Self.withheld("The 2017–2019 releases give about $230,000.", p) != nil, "no 2017 document")
        #expect(Self.withheld("The 2018–22 releases give about $230,000.", p) != nil, "no 2022 document")
        // "and 16" is never a short year: the 16 is a count the quote must carry.
        #expect(Self.withheld("The 2018 and 16 other releases give about $230,000.", p) != nil)
        #expect(C.labelYears("2018-03-04") == [])
        #expect(C.labelYears("2019–2018") == nil)
        #expect(C.labelYears("2016–17") == [2016, 2017])
        #expect(C.labelYears("2016 through 2018") == [2016, 2018])
        // A year range as an event is not a label (no document noun): still checked.
        #expect(Self.withheld("Between 2018 and 2021 about $230,000 moved.", p) != nil)
    }
}
