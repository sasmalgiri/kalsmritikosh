//
//  AccuracyE22Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E22 (owner 2026-11-30) — the app's own reading as a labelled fallback where the AI may be weak:
//  the rule answer composers run again only inside a cross-check scope; their on-target reading is shown NEXT TO a
//  not-stated or differing AI answer, never in its place; and the app adds up the parts the AI's conclusion names when the
//  question asks whether they match a whole and the AI gave no total (FAIR10 real4-stoddard q4).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E22 — the app's own reading as a labelled fallback; parts added up against the whole", .serialized)
struct AccuracyE22Tests {
    typealias C = VerifiedAnswerComposer

    @Test("Cross-check scope: only the rule answer composers come back, only inside the scope; the switch is off by default")
    func crossCheckScope() {
        let defaults = UserDefaults(suiteName: "e22-\(UUID().uuidString)")!
        #expect(!RetiredPaths.isOn(.ruleAnswerComposers, defaults: defaults))
        RetiredPaths.$crossCheck.withValue(true) {
            #expect(RetiredPaths.isOn(.ruleAnswerComposers, defaults: defaults))
            #expect(!RetiredPaths.isOn(.ruleQuestionInterpretation, defaults: defaults))
            #expect(!RetiredPaths.isOn(.ruleUnderstanding, defaults: defaults))
        }
        #expect(!RetiredPaths.isOn(.ruleAnswerComposers, defaults: defaults))
        // Off by default (FAIR10: the rule readings were mostly off-target headlines); the person may turn it on.
        #expect(!RetiredPaths.crossCheckEnabled(defaults: defaults))
        defaults.set(true, forKey: RetiredPaths.crossCheckKey)
        #expect(RetiredPaths.crossCheckEnabled(defaults: defaults))
    }

    static func claim(_ quote: String) -> C.VerifiedClaim { C.VerifiedClaim(text: quote, quote: quote, passage: 1) }
    static let stoddardClaims = [claim("Stoddard sent Harling a $22,500 check for deposit"), claim("One day later Stoddard sent the $8,500"),
                                 claim("returned with interest, a refund totalling $32,180.91")]

    @Test("FAIR10 stoddard q4: $22,500 and $8,500 against the $32,180.91 refund — the app adds them and gives the gap")
    func stoddard() {
        let lines = C.partsAgainstWhole(
            question: "When Daybell asked for the escrow money back, what did Stoddard pay back into escrow, and does it match the refund he asked for?",
            conclusion: "Stoddard sent two checks, $22,500 and $8,500, while the refund he asked for was $32,180.91; the documents do not state a total.",
            claims: Self.stoddardClaims, known: [])
        #expect(lines.count == 1)
        #expect(lines.first?.hasPrefix("22,500 + 8,500 = 31,000; 32,180.91 − 31,000 = 1,180.91 (the parts are 1,180.91 less)") == true, "\(lines)")
        // The real FAIR10 wording: an account number the identifier patterns do not catch is not taken as the whole.
        let real = C.partsAgainstWhole(
            question: "When Daybell asked for the escrow money back, what did Stoddard pay back into escrow, and does it match the refund he asked for?",
            conclusion: "Stoddard sent two checks, $22,500 (to a different escrow account, number 902314) and $8,500, while the refund he asked to go to Gold River Investments was $32,180.91; the documents do not state a total of what he paid back.",
            claims: Self.stoddardClaims + [Self.claim("another escrow account, number 902314")], known: [])
        #expect(real.first?.hasPrefix("22,500 + 8,500 = 31,000; 32,180.91 − 31,000 = 1,180.91") == true, "\(real)")
    }

    @Test("Generated: any currency style, parts above or equal to the whole, three parts")
    func generated() {
        let cases: [(String, [String], String)] = [
            ("€ 40.000,00 and € 9.500,00 against € 50.000,00; no total is given", ["€ 40.000,00 paid", "€ 9.500,00 paid", "owed € 50.000,00"], "40,000 + 9,500 = 49,500; 50,000 − 49,500 = 500"),
            ("£12,000, £8,000 and £5,000 against £24,000; the releases never add them up", ["£12,000 paid", "£8,000 paid", "£5,000 paid", "the £24,000 claimed"], "12,000 + 8,000 + 5,000 = 25,000; 25,000 − 24,000 = 1,000"),
            // An account number in the conclusion is a label, not an amount.
            ("$22,500 to account 902314 and $8,500 against the $32,180.91 refund; no total is stated", ["$22,500 check for deposit to another escrow account, number 902314", "the $8,500", "a refund totalling $32,180.91"],
             "22,500 + 8,500 = 31,000; 32,180.91 − 31,000 = 1,180.91"),
        ]
        for (conclusion, quotes, expected) in cases {
            let lines = C.partsAgainstWhole(question: "Do the payments match what was owed in total?", conclusion: conclusion,
                                            claims: quotes.map(Self.claim), known: [])
            #expect(lines.first?.hasPrefix(expected) == true, "\(conclusion): \(lines)")
        }
        // Parts that equal the whole: the whole already states the sum, nothing is added.
        #expect(C.partsAgainstWhole(question: "Do the payments match the price in total?", conclusion: "$60,000 and $40,000 against $100,000",
                                    claims: ["$60,000 wired", "$40,000 wired", "the $100,000 price"].map(Self.claim), known: []).isEmpty)
    }

    @Test("Negatives: no total asked, a total already written, parts far from the whole, unquoted figures, two amounts")
    func negatives() {
        // The six FAIR10 conclusions that do NOT say a total is missing: nothing is added (knots and a time of day, days and
        // dollars, a figure and its own restatement were summed before the no-total gate).
        let fair10: [(String, String, [String])] = [
            ("How high and how fast was the airplane when the Emergency Autoland activated, and do the report's figures agree?",
             "About 1,540 ft above the ground at 167 knots, when EA activated at 1247:38; the figures agree — about 170 knots differs from 167 only by rounding.",
             ["1,540 ft", "167 knots", "1247:38", "about 170 knots"]),
            ("What sentence did each defendant receive, and how does the Fraud Guarantee restitution compare with the loss described?",
             "Parnas received $2,322,500 restitution; Fruman, Kukushkin and Correia each received 366 days; the restitution is above the more than $2,000,000 loss.",
             ["$2,322,500 restitution", "366 days", "more than $2,000,000"]),
            ("How much was claimed after the crash, how much was paid, and do the releases agree?",
             "Claims totalling £33,362, of which £912 was paid; the earlier release says Dehal planned to claim £18,415 (£18,000 in its headline).",
             ["£33,362", "£912 was paid", "£18,415", "£18,000"]),
        ]
        // FAIR10 mix6-crash q2 as written: it does say "no total", but £18,000 is the headline's rounding of £18,415.
        #expect(C.partsAgainstWhole(question: "How much was claimed after the crash, how much was paid, and do the releases agree?",
                                    conclusion: "Claims totalling £33,362, of which only £912 was paid. The earlier release gives no total claimed and no amount paid: Dehal planned to claim £18,415 (£18,000 in its headline).",
                                    claims: ["£33,362", "£912 was paid", "£18,415", "£18,000"].map(Self.claim), known: []).isEmpty)
        for (question, conclusion, quotes) in fair10 {
            #expect(C.partsAgainstWhole(question: question, conclusion: conclusion, claims: quotes.map(Self.claim), known: []).isEmpty, Comment(rawValue: conclusion))
        }
        let q = "Does it match the refund he asked for?"
        let c = "Stoddard sent $22,500 and $8,500; the refund was $32,180.91; the documents do not state a total."
        #expect(C.partsAgainstWhole(question: "Who sent the checks?", conclusion: c, claims: Self.stoddardClaims, known: []).isEmpty)
        #expect(C.partsAgainstWhole(question: q, conclusion: c + " Together $31,000.", claims: Self.stoddardClaims, known: []).isEmpty)
        #expect(C.partsAgainstWhole(question: q, conclusion: c, claims: Self.stoddardClaims, known: ["22,500 + 8,500 = 31,000"]).isEmpty)
        #expect(C.partsAgainstWhole(question: q, conclusion: "He sent $2,500 and $1,500; the refund was $32,180.91; no total is stated.",
                                    claims: [Self.claim("$2,500"), Self.claim("$1,500"), Self.claim("$32,180.91")], known: []).isEmpty)
        #expect(C.partsAgainstWhole(question: q, conclusion: c, claims: [Self.claim("a $22,500 check")], known: []).isEmpty)
        #expect(C.partsAgainstWhole(question: q, conclusion: "He sent $22,500; the refund was $32,180.91; no total is stated.", claims: Self.stoddardClaims, known: []).isEmpty)
    }

    @Test("The answered path shows the parts line under the app's arithmetic, and never when the conclusion is withheld")
    func answeredPath() {
        let passage = C.Passage(objectID: UUID(), text: "On February 20, 1990, Stoddard sent Harling a $22,500 check for deposit. One day later Stoddard sent the $8,500. He asked that the deposits be returned with interest, a refund totalling $32,180.91.")
        let reply = #"""
        {"status":"answered","answers_question":"Does what he paid back match the refund?","conclusion":"He sent $22,500 and $8,500, while the refund was $32,180.91; the documents do not state a total.",
         "claims":[{"text":"Stoddard sent a $22,500 check.","quote":"Stoddard sent Harling a $22,500 check for deposit","passage":1},
                   {"text":"He sent the $8,500 a day later.","quote":"One day later Stoddard sent the $8,500","passage":1},
                   {"text":"The refund asked for was $32,180.91.","quote":"a refund totalling $32,180.91","passage":1}]}
        """#
        guard case .answered(let a) = C.decide(reply: reply, question: "Does what he paid back match the refund?", passages: [passage], person: nil, rules: nil) else {
            Issue.record("not answered"); return
        }
        #expect(a.body.contains(C.arithmeticLabel))
        #expect(a.body.contains("22,500 + 8,500 = 31,000; 32,180.91 − 31,000 = 1,180.91"), Comment(rawValue: a.body))
    }

    @Test("Rule reading: shown under a not-stated answer and when it differs; absent when it agrees, is off target or is nil")
    func ruleReadingNote() {
        let doc = CaseReader.Document(objectID: UUID(), fileName: "release.txt",
                                      text: "John Smith was sentenced on March 3, 2024 to 18 months in prison by Judge Ann Lee. The docket lists John Smith was sentenced on March 4, 2024.")
        let question = "When was John Smith sentenced?"
        let rules = VerifiedAnswer(body: "John Smith was sentenced on March 3, 2024.", answerText: "John Smith was sentenced on March 3, 2024.",
                                   citations: [VerifiedAnswer.Citation(objectID: doc.objectID, chunkID: nil, snippet: "John Smith was sentenced on March 3, 2024")],
                                   confidence: Confidence(0.6))
        let notStated = #"{"status":"not_stated","answers_question":"When was John Smith sentenced?","claims":[],"answer":""}"#
        if case .notStated(let a) = CaseReader.verdict(reply: notStated, question: question, documents: [doc], rules: nil, ruleReading: rules) {
            #expect(a.body.contains(CaseReader.ruleCrossCheckFound), Comment(rawValue: a.body))
        } else { Issue.record("expected not stated") }
        // No rule reading: unchanged.
        if case .notStated(let a) = CaseReader.verdict(reply: notStated, question: question, documents: [doc], rules: nil) {
            #expect(!a.body.contains(CaseReader.ruleCrossCheckFound))
        }
        // Agreeing values: no note.
        let agree = #"{"status":"answered","answers_question":"When was John Smith sentenced?","claims":[{"text":"John Smith was sentenced on March 3, 2024.","quote":"John Smith was sentenced on March 3, 2024","passage":1}],"answer":"March 3, 2024"}"#
        if case .answered(let a) = CaseReader.verdict(reply: agree, question: question, documents: [doc], rules: nil, ruleReading: rules) {
            #expect(!a.body.contains(CaseReader.ruleCrossCheckDiffers), Comment(rawValue: a.body))
            #expect(a.intentKind != VerifiedAnswerComposer.needsReviewKind)
        } else { Issue.record("expected answered") }
        // A differing rule value: the note, and the AI's answer stays the answer (not "Needs review").
        let other = VerifiedAnswer(body: "John Smith was sentenced on March 4, 2024.", answerText: "John Smith was sentenced on March 4, 2024.",
                                   citations: [VerifiedAnswer.Citation(objectID: doc.objectID, chunkID: nil, snippet: "John Smith was sentenced on March 4, 2024")],
                                   confidence: Confidence(0.6))
        if case .answered(let a) = CaseReader.verdict(reply: agree, question: question, documents: [doc], rules: nil, ruleReading: other) {
            #expect(a.body.contains(CaseReader.ruleCrossCheckDiffers), Comment(rawValue: a.body))
            #expect(a.intentKind != VerifiedAnswerComposer.needsReviewKind)
            #expect(a.body.hasPrefix(VerifiedAnswerComposer.conclusionLabel) || a.body.contains("John Smith was sentenced on March 3, 2024"))
        } else { Issue.record("expected answered") }
    }
}
