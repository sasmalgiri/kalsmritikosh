//
//  AccuracyE17Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E17–E19 (FAIR9 root causes behind the "reader" misses, 2026-11-29):
//  E17 the difference classifier — a difference in WORDS alone is said as "wording", never "a genuine difference"
//      (new9-counterfeit q1: one charge written three ways; new8-campaign q4: "another individual" vs "Fruman's brother" is
//      more detail, scope); tax years vs the filing years one later are one period (us7-primetime q2).
//  E18 the question task's rules — one person written in more than one way is one person when the records tie the writings
//      (hard-harbor q5, meridian q5, vantage q6 hedges); an anonymised party matched by description is a stated match, not
//      "not stated" (real4-leondi q4); two records dating one payment differently are a conflict to report (hard-harbor q3).
//  E19 the second look may correct a statement of the answer ("Correction: …"), checked like any claim and shown first
//      (real3-jfk q7: the look's "once, not twice" never reached the shown answer).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E17–E19 — wording is not a genuine difference; name variants, anonymised parties, dated conflicts; look corrections")
struct AccuracyE17Tests {
    typealias D = DifferenceClassifier
    static func kind(_ a: String, _ b: String) -> D.Result { D.classify(D.Statement(text: a), D.Statement(text: b)) }

    @Test("E17: one charge written three ways is wording; figures, dates or different people still make a genuine difference")
    func wording() {
        let r = Self.kind("one count of causing the criminal transportation of hazardous materials by air carrier",
                          "causing a dangerous good or forbidden explosive to be placed onto a commercial aircraft")
        #expect(r.kind == .wording && r.line.contains("kind of difference (app, mechanical): wording"), Comment(rawValue: r.line))
        #expect(!r.line.contains("genuine"))
        #expect(Self.kind("he wore corrective lenses", "he was not wearing corrective lenses and did not need them").kind == .wording)
        // Figures that differ are not wording.
        #expect(Self.kind("a maximum sentence of 20 years", "a maximum sentence of 30 years").kind == .genuine)
        // Different people are not wording.
        let names = Self.kind("Brock Taylor was sentenced", "Jonathan Taylor was sentenced")
        #expect(names.kind == .genuine && names.reason.contains("different names"), Comment(rawValue: names.reason))
        // Generated: any two sentences with the same figures and dates and no names differ only in wording.
        for (a, b) in [("The hearing was held on 3 March 2026 before the judge.", "On 3 March 2026 the court sat for the hearing."),
                       ("Sentenced to 36 months.", "A 36-month term was imposed."), ("Pled guilty to the count.", "Entered a plea of guilty on that count.")] {
            #expect(Self.kind(a, b).kind == .wording, Comment(rawValue: a + " | " + b))
        }
        #expect(D.instruction.contains("wording") && D.Kind.allCases.contains(.wording))
    }

    @Test("E17: tax years vs the filing years one later are one period (scope); another offset or no filing word is not")
    func taxYears() {
        let r = Self.kind("From 2007 to 2009, Primetime filed over 2,000 customer federal income tax returns",
                          "more than 2,000 federal returns for tax years 2006, 2007 and 2008")
        #expect(r.kind == .scope && r.reason.contains("tax years vs filing years"), Comment(rawValue: r.line))
        #expect(Self.kind("filed returns in 2008 and 2009", "returns for tax years 2007 and 2008").kind == .scope)
        // A two-year gap, or no word of filing, is never read as tax years vs filing years.
        #expect(!Self.kind("filed returns from 2008 to 2010", "returns for tax years 2006, 2007 and 2008").reason.contains("tax years vs"))
        #expect(Self.kind("filed returns from 2009 to 2011", "returns for tax years 2006, 2007 and 2008").kind == .scope, "disjoint periods stay scope")
        #expect(!Self.kind("revenue from 2007 to 2009", "revenue for tax years 2006, 2007 and 2008").reason.contains("tax years vs"))
    }

    @Test("E17: a placeholder against a name or a relation is more detail (scope); two placeholders or two names are not")
    func placeholder() {
        let r = Self.kind("wires to a U.S. corporate bank account controlled by Fruman and another individual",
                          "routed to a business bank account controlled by Fruman's brother")
        #expect(r.kind == .scope && r.reason.contains("more detail") && r.reason.contains("Fruman's brother"), Comment(rawValue: r.line))
        let named = Self.kind("Contractor No. 1 paid the bribes", "George Grassie paid the bribes")
        #expect(named.kind == .scope && named.reason.contains("George Grassie"), Comment(rawValue: named.line))
        #expect(Self.kind("another individual paid", "a co-conspirator paid").kind == .wording)
        #expect(Self.kind("Fruman's brother paid", "Parnas's partner paid").kind == .wording, "two relations, no names: words only")
        // A figure that differs beside the placeholder is still genuine.
        #expect(Self.kind("another individual received $500,000", "Fruman's brother received $600,000").kind == .genuine)
    }

    @Test("E18: the question task carries the name-variant, anonymised-party and dated-conflict rules")
    func questionRules() {
        let s = CaseReader.questionSuffix("Who is behind the company?")
        #expect(s.contains("written in more than one way") && s.contains("say they are one person or company"))
        #expect(s.contains("anonymises a party") && s.contains("match by description"))
        #expect(s.contains("date ONE payment differently") && s.contains("Posting date"))
        #expect(s.contains(D.instruction))
    }

    @Test("E19: a second-look claim beginning 'Correction:' is checked and shown first under its own heading")
    func lookCorrections() throws {
        let text = "Report\n\nThe paragraph about LC1 refers once to The LC2 controller. LC1 had been an FAA controller since 2015.\nLC2 joined the FAA in 1997."
        let doc = CaseReader.Document(objectID: UUID(), fileName: "jfk-report.txt", text: text)
        let claims = [("LC2 joined the FAA in 1997.", "LC2 joined the FAA in 1997."),
                      ("Correction: the LC1 paragraph refers to The LC2 controller once, not twice.", "The paragraph about LC1 refers once to The LC2 controller.")]
        let note = try #require(CaseReader.secondLookNote(reply: AccuracyE6Tests.lookReply(claims), question: "Does the report confuse LC1 and LC2?", documents: [doc], answer: ""))
        #expect(note.hasPrefix(CaseReader.correctionsLabel), Comment(rawValue: note))
        #expect(note.contains("• Correction: the LC1 paragraph refers to The LC2 controller once, not twice. — \u{201C}The paragraph about LC1 refers once"), Comment(rawValue: note))
        #expect(note.contains("Also worth checking") && note.range(of: "Also worth checking")!.lowerBound > note.range(of: CaseReader.correctionsLabel)!.lowerBound)
        // A correction whose quote is not in the document is not shown.
        let bad = [("Correction: LC1 joined in 1990.", "LC1 joined the FAA in 1990.")]
        #expect(CaseReader.secondLookNote(reply: AccuracyE6Tests.lookReply(bad), question: "Q?", documents: [doc], answer: "") == nil)
        #expect(CaseReader.secondLookSuffix("Q?", answer: "A").contains(CaseReader.correctionLead))
    }
}
