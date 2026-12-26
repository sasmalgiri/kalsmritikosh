//
//  AccuracyD8Tests.swift
//  KalsmritikoshTests
//
//  Accuracy D8 (FAIR6 §6 item 2, 2026-11-26): a month written without a year in a quote ("expected to be sentenced in May")
//  supports "May 2026" when the quote's document is dated in that year (its one own year, file name or header) — or, with
//  no own date, writes that one year. Never a different year, never a day the quote does not write, never the verb "may".
//  Property-style over every month and several years, the FAIR6 ethical q3 example, and negatives.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy D8 — a yearless month takes its document's own year")
struct AccuracyD8Tests {
    typealias C = VerifiedAnswerComposer

    static func withheld(_ conclusion: String, quote: String, text: String, fileName: String? = nil) -> String? {
        let p = [C.Passage(objectID: UUID(), text: text, fileName: fileName)]
        return C.conclusionWithheld(conclusion, claims: [C.VerifiedClaim(text: "Sentencing is expected.", quote: quote, passage: 1)],
                                    arithmetic: [], passages: p)
    }

    @Test("FAIR6 ethical q3: 'sentenced in May' under a 2026 release backs 'May 2026', not 'May 2025'")
    func fair6Ethical() {
        let text = "Serious Fraud Office\n3 March 2026\n\nThe defendant pleaded guilty and is expected to be sentenced in May."
        let q = "is expected to be sentenced in May"
        #expect(Self.withheld("He is expected to be sentenced in May 2026.", quote: q, text: text) == nil)
        #expect(Self.withheld("He is expected to be sentenced in May 2025.", quote: q, text: text) != nil)
        #expect(Self.withheld("He is expected to be sentenced on 12 May 2026.", quote: q, text: text) != nil, "no day in the quote")
        // The claim check reads it the same way.
        let p = [C.Passage(objectID: UUID(), text: text)]
        #expect(C.whyNot(C.Claim(text: "Sentencing is expected in May 2026.", quote: q, passage: 1, about: nil), passages: p) == nil)
        #expect(C.whyNot(C.Claim(text: "Sentencing is expected in May 2027.", quote: q, passage: 1, about: nil), passages: p) != nil)
    }

    @Test("Generated: every month, several years, year from the header, the file name, or the one year the text writes")
    func generated() {
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        for year in [1999, 2014, 2026] {
            for (i, m) in months.enumerated() {
                let q = "the hearing was moved to \(m) at the request of the defence"
                let other = months[(i + 3) % 12]
                for (text, file) in [("Court notice\n2 \(months[(i + 6) % 12]) \(year)\n\nThe court said \(q).", nil as String?),
                                     ("Court notice\n\nThe court said \(q).", "notice-\(year).txt"),
                                     ("Court notice\n\nIn \(year) the court said \(q).", nil)] {
                    #expect(Self.withheld("The hearing moved to \(m) \(year).", quote: q, text: text, fileName: file) == nil, "\(m) \(year) \(file ?? "")")
                    #expect(Self.withheld("The hearing moved to \(m) \(year + 1).", quote: q, text: text, fileName: file) != nil, "other year")
                    #expect(Self.withheld("The hearing moved to \(other) \(year).", quote: q, text: text, fileName: file) != nil, "other month")
                }
            }
        }
    }

    @Test("Negatives: the verb 'may', a month with a day, two candidate years, an undated text with two years")
    func negatives() {
        let header = "Agency release\n3 March 2026\n\n"
        #expect(Self.withheld("Sentencing is in May 2026.", quote: "the judge may sentence him later", text: header + "Sadly the judge may sentence him later.") != nil)
        #expect(C.completedMonths(quote: "sentenced on 3 May", passage: "", documentDates: C.DocumentDates(years: [2026])).isEmpty)
        #expect(C.completedMonths(quote: "the 3rd of May hearing", passage: "", documentDates: C.DocumentDates(years: [2026])).isEmpty)
        #expect(C.completedMonths(quote: "in May 2025", passage: "", documentDates: C.DocumentDates(years: [2026])).isEmpty)
        #expect(C.completedMonths(quote: "sentenced in May", passage: "", documentDates: C.DocumentDates(years: [2025, 2026])).isEmpty)
        #expect(C.completedMonths(quote: "sentenced in May", passage: "In 2025 and 2026 …", documentDates: C.DocumentDates()).isEmpty)
        #expect(C.completedMonths(quote: "sentenced in May", passage: "", documentDates: C.DocumentDates(years: [2026])).map(\.month) == [5])
    }
}
