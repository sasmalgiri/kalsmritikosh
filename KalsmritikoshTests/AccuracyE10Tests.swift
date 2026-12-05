//
//  AccuracyE10Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E10 (FAIR8 §6, 2026-11-28): a conclusion's figure that no quote writes but that is EXACTLY the sum or
//  difference of two or three figures both quoted and named in the conclusion is derived by the app and shown as its own
//  arithmetic line, instead of the whole conclusion being withheld (real4-stoddard q3 "$19,780 + $107,416 = $127,196" and q4
//  "$22,500 + $8,500 = $31,000", where the reader wrote "the app sums" without asking the sum tool; the hard set's "kept"
//  figures "closing 26,250 including the 1,250 opening = 25,000"). Negatives: a figure the conclusion does not name is never
//  an operand; an ambiguous figure (two different pairs give it) and a figure no combination gives stay withheld; years
//  and small counts are never derived.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E10 — the app derives a conclusion's sum or difference from quoted figures it names")
struct AccuracyE10Tests {
    typealias C = VerifiedAnswerComposer

    static let opinion = "United States v. Stoddard\n\nStoddard resold the Laguna Estates property in November 1990 at a profit of $19,780 and the Foxboro Gardens property in October 1990 at a profit of $107,416. The district court ordered restitution of $116,223. On February 20, 1990 he sent Harling a check for $22,500 for escrow account 902314 and one day later a check for $8,500. The refund with interest was $32,180.91."
    static let p = [C.Passage(objectID: UUID(), text: opinion, fileName: "stoddard-opinion.txt")]
    static let claims = [C.VerifiedClaim(text: "Laguna Estates was resold at a profit of $19,780 and Foxboro Gardens at a profit of $107,416.", quote: "a profit of $19,780 and the Foxboro Gardens property in October 1990 at a profit of $107,416", passage: 1),
                         C.VerifiedClaim(text: "The district court ordered restitution of $116,223.", quote: "The district court ordered restitution of $116,223", passage: 1),
                         C.VerifiedClaim(text: "He sent checks of $22,500 and $8,500.", quote: "a check for $22,500 for escrow account 902314 and one day later a check for $8,500", passage: 1),
                         C.VerifiedClaim(text: "The refund with interest was $32,180.91.", quote: "The refund with interest was $32,180.91", passage: 1)]

    @Test("FAIR8 stoddard q3: the two profits summed in the conclusion are derived and the conclusion shown")
    func stoddardQ3() {
        let c = "No — the opinion gives resale profits of $19,780 on Laguna Estates and $107,416 on Foxboro Gardens, together $127,196, while the district court ordered restitution of $116,223; the opinion never reconciles the two figures."
        let derived = C.derivedArithmetic(c, claims: Self.claims, arithmetic: [], passages: Self.p)
        #expect(derived == ["19,780 + 107,416 = 127,196 (figures from the checked quotes, added up by the app)"])
        #expect(C.conclusionWithheld(c, claims: Self.claims, arithmetic: [], passages: Self.p) != nil)
        #expect(C.conclusionWithheld(c, claims: Self.claims, arithmetic: derived, passages: Self.p) == nil)
        // The whole answer shows the conclusion and the derived line under the app's arithmetic.
        let a = C.answered(Self.claims, passages: Self.p, dropped: 0, conclusion: c)
        #expect(a.body.contains(C.conclusionLabel + " No — the opinion"))
        #expect(a.body.contains(C.arithmeticLabel + "\n• 19,780 + 107,416 = 127,196"))
    }

    @Test("FAIR8 stoddard q4: a sum and the difference to a quoted figure, in one conclusion")
    func stoddardQ4() {
        let c = "Stoddard sent two checks — $22,500 and $8,500, $31,000 in total — which is $1,180.91 less than the $32,180.91 refund he asked for."
        let derived = C.derivedArithmetic(c, claims: Self.claims, arithmetic: [], passages: Self.p)
        #expect(derived.count == 2, Comment(rawValue: derived.joined(separator: " | ")))
        #expect(derived.first?.hasPrefix("22,500 + 8,500 = 31,000") == true)
        // The second figure rests on the first: 32,180.91 − 31,000 = 1,180.91 (one derived figure feeds the next).
        #expect(derived.last?.hasPrefix("32,180.91 \u{2212} 31,000 = 1,180.91") == true, Comment(rawValue: derived.last ?? ""))
        #expect(C.conclusionWithheld(c, claims: Self.claims, arithmetic: derived, passages: Self.p) == nil)
    }

    @Test("Hard set 'kept' figure: closing minus opening")
    func keptFigure() {
        let stmt = "Bluewater statement\n\n01 Mar Opening balance 1,250.00\n13 Mar Faster payment in DEEPLINE 25,000.00 26,250.00\n31 Mar Closing balance 26,250.00"
        let p = [C.Passage(objectID: UUID(), text: stmt, fileName: "bluewater.txt")]
        let claims = [C.VerifiedClaim(text: "The account opened at 1,250.00 and closed at 26,250.00.", quote: "01 Mar Opening balance 1,250.00", passage: 1),
                      C.VerifiedClaim(text: "It closed at 26,250.00.", quote: "31 Mar Closing balance 26,250.00", passage: 1)]
        let c = "The account closed at 26,250.00 including the 1,250.00 opening balance, so 25,000 of the payment stayed with Bluewater."
        let derived = C.derivedArithmetic(c, claims: claims, arithmetic: [], passages: p)
        #expect(derived == ["26,250 \u{2212} 1,250 = 25,000 (figures from the checked quotes, added up by the app)"])
        #expect(C.conclusionWithheld(c, claims: claims, arithmetic: derived, passages: p) == nil)
    }

    @Test("Negatives: operands the conclusion does not name, an ambiguous figure, no combination, years, small counts")
    func negatives() {
        // The quotes hold 19,780 and 107,416 but the conclusion names only the total: nothing is derived, still withheld.
        let bare = "Together the profits came to $127,196, more than the restitution of $116,223."
        #expect(C.derivedArithmetic(bare, claims: Self.claims, arithmetic: [], passages: Self.p).isEmpty)
        #expect(C.conclusionWithheld(bare, claims: Self.claims, arithmetic: [], passages: Self.p) != nil)
        // No combination of the named figures gives the total: withheld.
        let wrong = "The profits of $19,780 and $107,416 come to $127,296, more than the restitution of $116,223."
        #expect(C.derivedArithmetic(wrong, claims: Self.claims, arithmetic: [], passages: Self.p).isEmpty)
        #expect(C.conclusionWithheld(wrong, claims: Self.claims, arithmetic: [], passages: Self.p) != nil)
        // Ambiguous: 1,200 + 1,800 and 2,500 + 500 both give 3,000 — nothing is derived (2,000 would be skipped as a year).
        let text = "Ledger\n\nA was paid $1,200 and then $1,800; B was paid $2,500 and then $500."
        let p = [C.Passage(objectID: UUID(), text: text, fileName: "ledger.txt")]
        let claims = [C.VerifiedClaim(text: "A was paid $1,200 and then $1,800; B was paid $2,500 and then $500.", quote: "A was paid $1,200 and then $1,800; B was paid $2,500 and then $500", passage: 1)]
        let amb = "A was paid $1,200 and then $1,800; B was paid $2,500 and then $500; one of them received $3,000 in all."
        let parsed = C.values(in: amb, role: .claim)
        #expect(parsed.money.union(parsed.numbers).isSuperset(of: [1200, 1800, 2500, 500, 3000]), Comment(rawValue: "\(parsed.money) \(parsed.numbers)"))
        #expect(C.derivedArithmetic(amb, claims: claims, arithmetic: [], passages: p).isEmpty)
        // Unambiguous once one pair is gone: B's two payments alone give 3,000.
        let one = "B was paid $2,500 and then $500, $3,000 in all."
        #expect(C.derivedArithmetic(one, claims: claims, arithmetic: [], passages: p).first?.hasPrefix("2,500 + 500 = 3,000") == true)
        // Years are never operands or results; a count under 100 is never derived.
        let yrs = "Between 2019 and 2021 — two years — the enterprise moved 10 shipments and 15 more, 25 in all."
        let yp = [C.Passage(objectID: UUID(), text: "Release\n\nBetween 2019 and 2021 the enterprise moved 10 shipments and 15 more.", fileName: "r.txt")]
        let yc = [C.VerifiedClaim(text: "Between 2019 and 2021 it moved 10 shipments and 15 more.", quote: "Between 2019 and 2021 the enterprise moved 10 shipments and 15 more", passage: 1)]
        #expect(C.derivedArithmetic(yrs, claims: yc, arithmetic: [], passages: yp).isEmpty)
    }

    @Test("Generated: any two or three quoted amounts named in the conclusion back their exact sum; an off-by-one total never")
    func generated() {
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<40 {
            let k = Int.random(in: 2...3, using: &rng)
            let amounts = (0..<k).map { _ in Double(Int.random(in: 101...9_000_000, using: &rng)) }
            guard Set(amounts).count == k else { continue }
            let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US_POSIX")
            let words = amounts.map { "$" + (f.string(from: NSNumber(value: $0)) ?? "") }
            let total = amounts.reduce(0, +)
            let doc = "Release\n\nThe payments were " + words.joined(separator: ", ") + "."
            let p = [C.Passage(objectID: UUID(), text: doc, fileName: "d.txt")]
            let claims = [C.VerifiedClaim(text: "The payments were " + words.joined(separator: ", ") + ".", quote: "The payments were " + words.joined(separator: ", "), passage: 1)]
            let ok = "The payments of " + words.joined(separator: " and ") + " total $" + (f.string(from: NSNumber(value: total)) ?? "") + "."
            let derived = C.derivedArithmetic(ok, claims: claims, arithmetic: [], passages: p)
            // Ambiguity (two different subsets giving the same total) is possible but vanishingly rare with random amounts.
            #expect(derived.count == 1, Comment(rawValue: ok))
            #expect(C.conclusionWithheld(ok, claims: claims, arithmetic: derived, passages: p) == nil, Comment(rawValue: ok))
            let bad = "The payments of " + words.joined(separator: " and ") + " total $" + (f.string(from: NSNumber(value: total + 1)) ?? "") + "."
            #expect(C.derivedArithmetic(bad, claims: claims, arithmetic: [], passages: p).isEmpty, Comment(rawValue: bad))
            #expect(C.conclusionWithheld(bad, claims: claims, arithmetic: [], passages: p) != nil, Comment(rawValue: bad))
        }
    }
}
