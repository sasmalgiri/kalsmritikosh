//
//  DifferenceClassifierTests.swift
//  KalsmritikoshTests
//
//  Difference classifier (FAIR6 design gap, 2026-11-26): for any comparison the agent makes, the app states mechanically
//  which kind of difference two statements show — rounding, scope (period, date range, items, currency, units, per-unit vs
//  total, cumulative vs per-period, as of its own date), corrected / superseded (a later document from the same source),
//  or a genuine difference. Property-style over generated variants, the FAIR6 reader-error examples (sharma q1, archcoal
//  q6, midway q2, glencore $ vs £), and negatives (a real difference is never called rounding or scope). Wiring: the
//  compare tool, the briefing's conflicts and discrepancies, the second look, the question task.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Difference classifier — rounding, scope, corrected, genuine")
struct DifferenceClassifierTests {
    typealias D = DifferenceClassifier
    static func kind(_ a: String, _ b: String) -> D.Kind { D.classify(D.Statement(text: a), D.Statement(text: b)).kind }

    @Test("FAIR6 examples: sharma q1 rounding, archcoal bound, glencore currencies, midway sets, bec later release")
    func fair6() {
        #expect(Self.kind("the scheme took just over $2 million", "the scheme took just over $2.1 million") == .rounding)
        #expect(Self.kind("more than $35,000 from the Known Person", "a total of $35,170.60 from the Known Person") == .rounding)
        #expect(Self.kind("more than $100 million in losses", "more than $120 million in losses") != .rounding, "two bounds are never rounding")
        #expect(Self.kind("more than $35,000 was taken", "$30,000 was taken") == .genuine, "outside the bound")
        let cook = D.classify(D.Statement(text: "kickbacks of more than £70,000"), D.Statement(text: "a confiscation order of £123,000"))
        #expect(cook.kind == .genuine && cook.reason.contains("consistent with the bound, not the same amount"), "\(cook)")
        #expect(Self.kind("bribes of $25 million", "an order of £280 million") == .scope)
        let march = "Robert Dagnesses and Luis Ortega pleaded guilty"
        let june = "Robert Dagnesses, Luis Ortega, Ana Rodriguez and Luis Perez pleaded guilty"
        #expect(Self.kind(march, june) == .scope)
        let a = D.Statement(text: "losses of more than $100 million", document: 1, documentText: "U.S. Attorney's Office SDNY\nMarch 5, 2019\n\nText.",
                            fileName: "bec-sdny-2019-03-05-release.txt")
        let b = D.Statement(text: "losses of more than $120 million", document: 3, documentText: "U.S. Attorney's Office SDNY\nDecember 19, 2019\n\nText.",
                            fileName: "bec-sdny-2019-12-19-release.txt")
        let r = D.classify(a, b)
        // A later release of the same office with another figure and no correction word: a genuine difference, the later
        // restatement named.
        #expect(r.kind == .genuine && r.reason.contains("the later document [D3]"), "\(r)")
        // FAIR6 rerun findings: "each of which carries a maximum" is no per-unit figure; a 12.5 % gap is not rounding; the
        // same figure hedged and exact is no correction.
        #expect(Self.kind("each of which carries a maximum sentence of 20 years", "which carries a maximum sentence of 30 years") == .genuine)
        #expect(Self.kind("he paid approximately $400,000 in kickbacks", "he agreed to forfeit $350,000") != .rounding)
        let c1 = D.Statement(text: "solicited approximately $4.8 million", document: 1, documentText: "SEC\nMarch 5, 2015\n\nText.", fileName: "4x-sec-2015-03-05.txt")
        let c2 = D.Statement(text: "found that they solicited $4.8 million", document: 2, documentText: "SEC\nFebruary 8, 2016\n\nText.", fileName: "4x-sec-2016-02-08.txt")
        #expect(D.classify(c1, c2).kind != .corrected, "\(D.classify(c1, c2))")
        // Two running totals in releases of different dates: each as of its own date.
        let t1 = D.Statement(text: "Since strike force operations began in March 2007, 107 cases have been filed", document: 1, documentText: "DOJ\nFebruary 18, 2009\n\nText.")
        let t2 = D.Statement(text: "Since strike force operations began in March 2007, 106 cases have been filed", document: 2, documentText: "DOJ\nMarch 23, 2009\n\nText.")
        #expect(D.classify(t1, t2).kind == .scope, "\(D.classify(t1, t2))")
        // 4x q3 — Accuracy E1 (FAIR7 §6 item 2): a hedged figure and an exact one 2 % apart are one amount, approximate
        // and exact (rounding); without the hedge word the digits' band decides and it is not.
        #expect(Self.kind("approximately $2.8 million", "$2,745,226") == .rounding)
        #expect(Self.kind("$2.8 million", "$2,745,226") != .rounding)
    }

    @Test("Generated rounding vs genuine: any currency, scale and hedge; a gap beyond the stated precision is never rounding")
    func generatedRounding() {
        for cur in ["$", "€", "£", "₹", "USD ", "EUR "] {
            for (stated, exact, rounded) in [("about \(cur)2 million", "\(cur)1,985,754", true), ("\(cur)1.6 million", "\(cur)1,575,000", true),
                                             ("approximately \(cur)3 million", "\(cur)3,150,000", true), ("approximately \(cur)3 million", "\(cur)3,400,000", false), ("\(cur)1.6 million", "\(cur)1,250,000", false),
                                             ("\(cur)730,000", "\(cur)956,948", false), ("\(cur)500,000", "\(cur)500,001", false)] {
                let k = Self.kind("the firm received \(stated) in fees", "the firm received \(exact) in fees")
                #expect((k == .rounding) == rounded, "\(stated) vs \(exact): \(k)")
                if !rounded { #expect(k == .genuine, "\(stated) vs \(exact): \(k)") }
            }
        }
        // A date that differs is never rounding.
        #expect(Self.kind("paid about $5,000 on 3 March 2026", "paid $5,010 on 13 March 2026") == .genuine)
    }

    @Test("Generated scope: periods, ranges, per-unit vs total, cumulative vs per-period, units, as of own date")
    func generatedScope() {
        for (y1, y2) in [(2015, 2016), (2018, 2021), (1999, 2004)] {
            #expect(Self.kind("For \(y1) revenue was $5.2 million", "For \(y2) revenue was $6.9 million") == .scope)
            #expect(Self.kind("between \(y1) and \(y2) the scheme took $35,170", "between \(y2 + 1) and \(y2 + 3) the scheme took $230,000") == .scope)
            // The same period, another figure: not scope.
            #expect(Self.kind("For \(y1) revenue was $5.2 million", "For \(y1) revenue was $6.9 million") == .genuine)
        }
        #expect(Self.kind("the kits cost $155 each", "the invoice total was $310,000") == .scope)
        #expect(Self.kind("rent of INR 40,000 per month", "rent of INR 4,80,000") == .scope)
        #expect(Self.kind("257 defendants have been charged to date", "115 defendants were charged") == .scope)
        #expect(Self.kind("4,000 boxes were seized", "4,600 units were seized") == .scope)
        let x = D.Statement(text: "four defendants pleaded guilty today", document: 1, documentText: "Release\nMarch 23, 2009\n\nText.")
        let y = D.Statement(text: "six defendants pleaded guilty in the scheme", document: 2, documentText: "Other office\nJune 5, 2009\n\nText.")
        #expect(D.classify(x, y).kind == .scope, "\(D.classify(x, y))")
    }

    @Test("Corrected: a later document of the same source with a correction word; another source is genuine")
    func corrected() {
        let early = D.Statement(text: "a fine of $4.5 million", document: 1, documentText: "Competition Bureau\nFebruary 6, 2025\n\nText.", fileName: "bureau-2025-02-06.txt")
        let later = D.Statement(text: "a corrected fine of $3.5 million", document: 2, documentText: "Competition Bureau\nMay 9, 2025\n\nText.", fileName: "bureau-2025-05-09.txt")
        let r = D.classify(early, later)
        #expect(r.kind == .corrected && r.reason.contains("correct"), "\(r)")
        let other = D.Statement(text: "a fine of $3.5 million", document: 2, documentText: "Daily Ledger newspaper\nMay 9, 2025\n\nText.", fileName: "newspaper-article.txt")
        #expect(D.classify(early, other).kind == .genuine)
        #expect(D.classify(early, other).line.hasPrefix(D.Result.lead))
    }

    @Test("Wiring: compare tool, question task, second look, briefing conflicts")
    func wiring() async {
        let docs = [CaseReader.Document(objectID: UUID(), fileName: "sfo-2024-01-10.txt", text: "Serious Fraud Office\n10 January 2024\n\nThe scheme took just over $2 million."),
                    CaseReader.Document(objectID: UUID(), fileName: "sfo-case-page.txt", text: "Case page\n\nThe fraud was worth just over $2.1 million.")]
        let tools = CaseAgentTools(documents: docs)
        let out = await tools.run([CaseAgent.Call(tool: "compare", fields: ["a": .string("just over $2 million"), "b": .string("just over $2.1 million")])])
        #expect(out.contains(D.Result.lead + " rounding"), "\(out)")
        #expect(!tools.arithmetic.contains { $0.contains(D.Result.lead) }, "the kind is told to the AI, not added to the arithmetic")
        #expect(CaseReader.questionSuffix("Q?").contains(D.instruction))
        let look = CaseReader.secondLookSuffix("Q?", answer: "A", differences: ["- x vs y: " + D.Result.lead + " scope — z"])
        #expect(look.contains(D.instruction) && look.contains("- x vs y"))
        #expect(!CaseReader.secondLookSuffix("Q?", answer: "A").contains("Statements of the answer that differ"))
        // The second look's differing statements, from a reply whose claims check out.
        let reply = #"{"status": "answered", "claims": [{"text": "The Serious Fraud Office says just over $2 million.", "quote": "The scheme took just over $2 million", "passage": 1}, {"text": "The case page says just over $2.1 million for the Serious Fraud Office case.", "quote": "The fraud was worth just over $2.1 million", "passage": 2}], "answer": "x"}"#
        let lines = CaseReader.differenceChecklist(reply: reply, documents: docs)
        #expect(lines.isEmpty || lines.allSatisfy { $0.contains(D.Result.lead) }, "\(lines)")
        // Briefing: a conflict line carries its kind on its own line.
        var m = CaseLedgerBriefing.Material()
        let d1 = docs[0].objectID, d2 = docs[1].objectID
        m.documentTexts = [d1: docs[0].text, d2: docs[1].text]
        m.aiRecords = [CaseAIRecord(kind: .conflict, text: "The two documents give different totals", quote: "The scheme took just over $2 million",
                                    document: d1, quoteB: "The fraud was worth just over $2.1 million", documentB: d2, origin: "picture")]
        let b = CaseLedgerBriefing.build(m, number: [d1: 1, d2: 2]).text
        #expect(b.contains("\n  " + D.Result.lead + " rounding"), "\(b)")
    }
}
