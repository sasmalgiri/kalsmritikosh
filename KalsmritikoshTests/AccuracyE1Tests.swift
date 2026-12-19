//
//  AccuracyE1Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E1 (FAIR7 §6 item 2, 2026-11-27): a figure with a hedge word ("approximately $2.8 million") and an EXACT figure
//  ("$2,745,226") within 5 % of it are one amount written approximately and exactly — the hedge word is looser than the
//  digits' rounding band (2.75–2.85 M), which G5 alone called "more than rounding" and the difference classifier "a genuine
//  difference" (FAIR7 real4-4x q3, the fourth run with that miss). Two exact figures, two hedged figures, bounds, other
//  currencies or units, and gaps over 5 % are unchanged. Property-style over several magnitudes and gaps, plus negatives.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E1 — a hedged figure and an exact one within 5 % are one amount")
struct AccuracyE1Tests {
    typealias DC = DifferenceClassifier

    @Test("FAIR7 4x q3: “approximately $2.8 million” vs “$2,745,226” is rounding (approximate and exact), not genuine")
    func fair7FourX() {
        let note = CaseAgent.roundingNote("approximately $2.8 million", "$2,745,226")
        #expect(note?.contains("approximate figure") == true, Comment(rawValue: note ?? "nil"))
        #expect(note?.contains("2.0 % apart") == true, Comment(rawValue: note ?? "nil"))
        #expect(CaseAgent.compareFigures("approximately $2.8 million", "$2,745,226").contains("one amount written approximately and exactly"))
        let r = DC.classify(DC.Statement(text: "The SEC alleged he misappropriated approximately $2.8 million from investors."),
                            DC.Statement(text: "The court found misappropriation of $2,745,226."))
        #expect(r.kind == .rounding, Comment(rawValue: r.line))
        // The same pair the other way round, and the earlier "approximately $2 million" vs $1,985,754 (G5 band) still rounding.
        #expect(DC.classify(DC.Statement(text: "$2,745,226"), DC.Statement(text: "approximately $2.8 million")).kind == .rounding)
        #expect(CaseAgent.roundingNote("approximately $2 million", "$1,985,754")?.contains("stated precision") == true)
    }

    @Test("Generated: hedge words, magnitudes and gaps up to 5 % give the note; gaps over 5 % do not")
    func generated() {
        let hedges = ["approximately", "about", "around", "roughly", "an estimated", "nearly", "just over", "some"]
        let bases: [(String, Decimal)] = [("$2.8 million", 2_800_000), ("€4.6 million", 4_600_000), ("£730,000", 730_000), ("₹9.4 crore", 94_000_000), ("3.2 billion dollars", 3_200_000_000)]
        let fmt = NumberFormatter(); fmt.numberStyle = .decimal; fmt.locale = Locale(identifier: "en_US_POSIX"); fmt.maximumFractionDigits = 0
        for h in hedges {
            for (written, value) in bases {
                let symbol = written.first.map { "$€£₹".contains($0) ? String($0) : "" } ?? ""
                for pct in [2.1, 3.0, 4.5] {
                    let exact = value * (1 - Decimal(pct) / 100)
                    let text = symbol + (fmt.string(from: exact as NSDecimalNumber) ?? "") + (symbol.isEmpty ? " dollars" : "")
                    let note = CaseAgent.roundingNote(h + " " + written, text)
                    #expect(note?.contains("approximate figure") == true, Comment(rawValue: "\(h) \(written) vs \(text): \(note ?? "nil")"))
                }
                for pct in [5.5, 8.0, 12.5, 30.0] {
                    let exact = value * (1 - Decimal(pct) / 100)
                    let text = symbol + (fmt.string(from: exact as NSDecimalNumber) ?? "") + (symbol.isEmpty ? " dollars" : "")
                    #expect(CaseAgent.roundingNote(h + " " + written, text) == nil, Comment(rawValue: "\(h) \(written) vs \(text) must not be rounding"))
                }
            }
        }
    }

    @Test("Negatives: two exact figures, two hedged figures, a bound, other currencies, D10's 12.5 % gap, units")
    func negatives() {
        #expect(CaseAgent.roundingNote("$2.8 million", "$2,745,226") == nil, "no hedge word: the digits' band decides")
        #expect(CaseAgent.compareFigures("$2.8 million", "$2,745,226").contains("more than rounding"))
        #expect(CaseAgent.roundingNote("more than $2.8 million", "$2,745,226") == nil, "a bound is not a rounded figure")
        #expect(CaseAgent.roundingNote("approximately €2.8 million", "$2,745,226") == nil, "different currencies")
        // These sit at the edge of G5's digit band (the pre-existing rounding note); the approximation rule itself says no.
        #expect(CaseAgent.approximationNote(CaseAgent.statedFigure("approximately $400,000")!, CaseAgent.statedFigure("$350,000")!) == nil, "D10: 12.5 % apart")
        #expect(CaseAgent.sameQuantityRounding("approximately $400,000", "$350,000") == nil, "D10: 12.5 % apart")
        #expect(CaseAgent.approximationNote(CaseAgent.statedFigure("about 3 years")!, CaseAgent.statedFigure("33 months")!) == nil, "3 years = 36 months, 8.3 % apart")
        #expect(CaseAgent.roundingNote("about 170 knots", "163 knots")?.contains("approximate figure") == true, "4.1 % apart, outside the ±5 band")
        #expect(CaseAgent.roundingNote("about 170 knots", "155 knots") == nil)
        // Two hedged figures stay on G5's band alone ("about $2 million" vs "approximately $2.1 million" is rounding by band).
        #expect(CaseAgent.roundingNote("about $2 million", "approximately $2.1 million")?.contains("stated precision") == true)
        #expect(CaseAgent.approximationNote(CaseAgent.statedFigure("about $2 million")!, CaseAgent.statedFigure("approximately $2.1 million")!) == nil, "two hedged figures: no approximation note")
        // The classifier: a hedged figure vs an exact one far apart is genuine.
        #expect(DC.classify(DC.Statement(text: "approximately $400,000"), DC.Statement(text: "$350,000")).kind == .genuine)
    }
}
