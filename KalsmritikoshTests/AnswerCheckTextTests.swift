//
//  AnswerCheckTextTests.swift
//  KalsmritikoshTests
//
//  GUI walk 2026-12-12 follow-up: the second AI check's line under an answer was English in every interface language.
//  It is shown translated (AnswerCheckText); the status and its summary stay recorded in English; figures, names and an
//  AI's failure text inside stay as recorded; English is exactly AnswerCheck.Status.line.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("The second AI check's line in the interface language")
struct AnswerCheckTextTests {

    static func status(_ step: AnswerCheck.Step, reason: String = "the question compares figures") -> AnswerCheck.Status {
        AnswerCheck.Status(answerID: UUID(), caseID: nil, question: "How much was paid in total?", step: step, level: .standard, reason: reason)
    }

    static let steps: [AnswerCheck.Step] = [
        .queued(reason: "the question compares figures"), .secondReading, .comparing, .deciding,
        .finished(.agrees, summary: "Both readings give the same dates and amounts. The text-only reading (the documents' own text, without page readings) agrees too.", decided: nil),
        .finished(.decided, summary: "The readings differ on INR 12,34,567.50, 3 March 2026. The AI chose: second.", decided: "The documents do not state the answer (the AI decision after two readings)."),
        .finished(.differs, summary: "One reading says yes, the other no. The decision could not finish: the relay timed out.", decided: nil),
        .finished(.failed, summary: "stopped", decided: nil),
    ]

    @Test("English is exactly the recorded line; German, Hindi and Chinese show every fixed sentence translated, figures and failure text as recorded")
    func lineInEveryLanguage() {
        for step in Self.steps {
            let s = Self.status(step)
            #expect(L10n.withLanguage(.en) { AnswerCheckText.line(s) } == s.line, "English unchanged")
            for lang in [AppLanguage.de, .hi, .zhHans] {
                let shown = L10n.withLanguage(lang) { AnswerCheckText.line(s) }
                #expect(!shown.contains("Second AI check") && !shown.contains("readings") && !shown.contains("compares figures")
                        && !shown.contains("The AI chose") && !shown.contains("could not finish") && !shown.contains("stopped"),
                        "\(lang.rawValue): \(shown)")
            }
        }
        let decided = Self.status(Self.steps[5])
        let de = L10n.withLanguage(.de) { AnswerCheckText.line(decided) }
        #expect(de.contains("INR 12,34,567.50, 3 March 2026"), "the figures as the readings write them: \(de)")
        let failed = L10n.withLanguage(.hi) { AnswerCheckText.line(Self.status(Self.steps[6])) }
        #expect(failed.contains("the relay timed out"), "an AI's failure text stays as recorded: \(failed)")
        let zh = L10n.withLanguage(.zhHans) { AnswerCheckText.line(Self.status(Self.steps[4])) }
        #expect(!zh.contains("。 "), "Chinese sentences follow one another without a space: \(zh)")
        // The decided answer's fixed text, and an unknown summary or reason passes through as recorded.
        #expect(L10n.withLanguage(.de) { AnswerCheckText.decided("The documents do not state the answer (the AI decision after two readings).") }
                != "The documents do not state the answer (the AI decision after two readings).")
        #expect(L10n.withLanguage(.de) { AnswerCheckText.decided("Paid on 3 March.") } == "Paid on 3 March.")
        let unknown = Self.status(.finished(.agrees, summary: "Something new.", decided: nil), reason: "a new reason")
        #expect(L10n.withLanguage(.de) { AnswerCheckText.line(unknown) }.contains("Something new."))
        #expect(L10n.withLanguage(.de) { AnswerCheckText.reason("a new reason") } == "a new reason")
        // The record keeps its English.
        #expect(decided.line.hasPrefix("Second AI check: the two readings differed"))
    }

    @Test("The view shows the translated line, also in the VoiceOver announcement and the decided answer")
    func viewUsesTheTranslation() throws {
        let src = try String(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("Kalsmritikosh/UI/AnswerCheckLine.swift"), encoding: .utf8)
        #expect(src.contains("Text(AnswerCheckText.line(status))") && src.contains("Announcement(AnswerCheckText.line(status))")
                && src.contains("Text(AnswerCheckText.decided(decided))"))
        #expect(!src.contains("Text(status.line)"))
    }
}
