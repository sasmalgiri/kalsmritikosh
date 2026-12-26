//
//  AccuracyE4Tests.swift
//  KalsmritikoshTests
//
//  Accuracy E4 (FAIR7 §6 item 6, 2026-11-27): a not-stated reply may carry the nearest statements the documents DO make;
//  the checked ones are shown as context under "The case's documents don't say." (never as the answer, nothing inferred).
//  FAIR7: 14 strict misses were this context missing from the bare not-stated form the request prescribed. Parts: the
//  context is kept only when every part said not stated.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Accuracy E4 — a not-stated answer shows what the documents do say")
struct AccuracyE4Tests {
    static let question = "What sentence did Jackie Aguilar receive?"
    static let text = "U.S. Attorney's Office, Southern District of New York\nMarch 8, 2023\n\nJACKIE AGUILAR pled guilty on February 22, 2023, and is scheduled to be sentenced on June 27, 2023."
    static let doc = CaseReader.Document(objectID: UUID(), fileName: "airbit-2023-03-08-doj-press-release-23-093.txt", text: text)

    static func reply(_ claims: String, conclusion: String? = nil) -> String {
        #"{"status": "not_stated", "answers_question": "\#(question)", "claims": [\#(claims)], "answer": ""\#(conclusion.map { #", "conclusion": "\#($0)""# } ?? "")}"#
    }
    static let contextClaim = #"{"text": "Aguilar pled guilty on February 22, 2023 and was scheduled to be sentenced on June 27, 2023.", "quote": "JACKIE AGUILAR pled guilty on February 22, 2023, and is scheduled to be sentenced on June 27, 2023.", "passage": 1}"#

    @Test("FAIR7 airbit q7: the plea and the scheduled sentencing are shown under 'don't say'; the answer stays not stated")
    func fair7Airbit() {
        guard case .notStated(let a) = CaseReader.verdict(reply: Self.reply(Self.contextClaim), question: Self.question, documents: [Self.doc], rules: nil) else {
            Issue.record("expected a not-stated answer"); return
        }
        #expect(a.body.hasPrefix("The case's documents don't say."))
        #expect(a.body.contains(VerifiedAnswerComposer.contextLabel))
        #expect(a.body.contains("scheduled to be sentenced on June 27, 2023"))
        #expect(a.body.contains("airbit-2023-03-08-doj-press-release-23-093.txt"))
        #expect(a.refused && a.answerText == "The case's documents don't say.")
        #expect(a.citations.count == 1 && a.citations.first?.snippet.contains("June 27, 2023") == true)
        #expect(a.intentKind == VerifiedAnswerComposer.notStatedKind)
    }

    @Test("A bare not-stated reply shows no context; a context claim that fails the check is not shown")
    func bareAndFailing() {
        guard case .notStated(let bare) = CaseReader.verdict(reply: Self.reply(""), question: Self.question, documents: [Self.doc], rules: nil) else {
            Issue.record("expected not stated"); return
        }
        #expect(!bare.body.contains(VerifiedAnswerComposer.contextLabel) && bare.citations.isEmpty)
        let wrong = #"{"text": "Aguilar was sentenced on June 27, 2023 to 5 years.", "quote": "JACKIE AGUILAR pled guilty on February 22, 2023", "passage": 1}"#
        guard case .notStated(let failing) = CaseReader.verdict(reply: Self.reply(wrong), question: Self.question, documents: [Self.doc], rules: nil) else {
            Issue.record("expected not stated"); return
        }
        #expect(!failing.body.contains(VerifiedAnswerComposer.contextLabel), Comment(rawValue: failing.body))
        // A not-stated reply with checked context is never promoted to an answer.
        if case .answered = VerifiedAnswerComposer.decide(reply: Self.reply(Self.contextClaim), question: Self.question,
                                                           passages: CaseReader.passages([Self.doc]), person: nil, rules: nil) {
            Issue.record("a not-stated reply must not become an answer")
        }
    }

    @Test("Parts: context kept when every part said not stated; dropped when a part answered")
    func parts() {
        let other = #"{"status": "not_stated", "answers_question": "\#(Self.question)", "claims": [{"text": "The plea was on February 22, 2023.", "quote": "pled guilty on February 22, 2023", "passage": 1}], "answer": ""}"#
        let merged = CaseReader.merge([Self.reply(Self.contextClaim), other], question: Self.question)
        let p = VerifiedAnswerComposer.parse(merged)
        #expect(p?.status == "not_stated" && p?.claims?.count == 2, Comment(rawValue: merged))
        let answered = #"{"status": "answered", "answers_question": "\#(Self.question)", "claims": [{"text": "She was sentenced to time served.", "quote": "time served", "passage": 2}], "answer": "Time served."}"#
        let mixed = VerifiedAnswerComposer.parse(CaseReader.merge([Self.reply(Self.contextClaim), answered], question: Self.question))
        #expect(mixed?.status == "answered" && mixed?.claims?.count == 1)
        // The question task tells the reader the form.
        #expect(CaseReader.questionSuffix("x").contains("nearest statements the documents DO make"))
    }
}
