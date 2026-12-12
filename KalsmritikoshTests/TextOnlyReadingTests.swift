//
//  TextOnlyReadingTests.swift
//  KalsmritikoshTests
//
//  Owner decision 2026-12-12 — on Highest Precision the second AI check also reads the case from the documents' own text
//  only, without the AI page readings (text read from page pictures), so the readings compared have different inputs.
//  Offline: the reader is a stub; no request leaves the test.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Highest Precision — a text-only reading beside the second reading (owner 2026-12-12)", .serialized)
struct TextOnlyReadingTests {
    typealias U = UnifiedPathCaseTests

    nonisolated final class Statuses: @unchecked Sendable {
        private let lock = NSLock(); private var all: [AnswerCheck.Status] = []
        func add(_ s: AnswerCheck.Status) { lock.withLock { all.append(s) } }
        var last: AnswerCheck.Status? { lock.withLock { all.last } }
    }

    /// The case's first document with one AI page reading attached, as AppState+CaseReading attaches it.
    static func docsWithPageReading() -> [U.Doc] {
        let d = U.docs()
        let read = AIPageReadingPlan.attaching([1: "Page 1 as read from its picture: sentenced on March 3, 2021."], to: d[0].text)
        return [U.Doc(version: d[0].version, object: d[0].object, name: d[0].name, text: read), d[1]]
    }

    private func run(_ docs: [U.Doc], level: PrecisionChecks.Level) async throws -> (U.Recorder, AnswerCheck.Status?) {
        let f = try await U.fixture(docs, checks: true)
        let statuses = Statuses()
        await f.service.setCheckSink { statuses.add($0) }
        try await PrecisionChecks.$override.withValue(level) {
            _ = try await f.service.answer(caseID: f.caseID, question: "When was John Smith sentenced?", access: .testUnrestricted())
            await f.service.waitForBackgroundWork(caseID: f.caseID)
        }
        return (f.recorder, statuses.last)
    }

    @Test("The document's own text is what remains when its page readings are taken off")
    func ownText() {
        let own = "Line one.\n\nLine two."
        let read = AIPageReadingPlan.attaching([2: "two", 1: "one"], to: own)
        #expect(read != own)
        #expect(AIPageReadingPlan.ownText(read) == own)
        #expect(AIPageReadingPlan.ownText(own) == own)
        #expect(AIPageReadingPlan.ownText(AIPageReadingPlan.attaching([1: "only"], to: "")) == "")
    }

    @Test("Highest Precision: a text-only reading runs with no page reading in its input, is recorded as its own run, and agrees")
    func textOnlyRuns() async throws {
        let (recorder, status) = try await run(Self.docsWithPageReading(), level: .full)
        let purposes = recorder.requests.map(\.purpose)
        #expect(purposes.contains("case.second"), "\(purposes)")
        #expect(purposes.contains("case.textOnly"), "\(purposes)")
        let marker = "[AI page reading —"
        let second = recorder.requests.filter { $0.purpose == "case.second" }
        let plain = recorder.requests.filter { $0.purpose == "case.textOnly" }
        #expect(second.contains { $0.prefix.joined().contains(marker) }, "the second reading has the page readings")
        #expect(!plain.isEmpty && plain.allSatisfy { !$0.prefix.joined().contains(marker) }, "the text-only reading has none")
        #expect(plain.allSatisfy { $0.suffix.contains("Text-only reading") })
        guard case .finished(let outcome, let summary, _)? = status?.step else {
            Issue.record("the check did not finish: \(String(describing: status))"); return
        }
        #expect(outcome == .agrees, "\(summary)")
        #expect(summary.contains("The text-only reading (the documents' own text, without page readings) agrees too."), "\(summary)")
    }

    @Test("Highest Precision with no page read from its picture: no repeated reading, and the summary says why")
    func noPageReadingsNoRepeat() async throws {
        let (recorder, status) = try await run(U.docs(), level: .full)
        #expect(!recorder.requests.contains { $0.purpose == "case.textOnly" })
        guard case .finished(_, let summary, _)? = status?.step else {
            Issue.record("the check did not finish: \(String(describing: status))"); return
        }
        #expect(summary.contains("No separate text-only reading"), "\(summary)")
    }

    @Test("Below Highest Precision no text-only reading is sent")
    func standardHasNone() async throws {
        let (recorder, _) = try await run(Self.docsWithPageReading(), level: .standard)
        #expect(!recorder.requests.contains { $0.purpose == "case.textOnly" })
    }

    @Test("The three-reading decision note names the text-only reading; without it the two-reading note is unchanged")
    func decisionNotes() {
        let two = AnswerCheck.decisionNote(first: "A", second: "B")
        #expect(AnswerCheck.decisionNote(first: "A", second: "B", textOnly: nil) == two)
        let three = AnswerCheck.decisionNote(first: "A", second: "B", textOnly: "C")
        #expect(three.contains("Third reading (documents' own text only): C"))
        #expect(three.contains("without the AI page readings"))
        #expect(AnswerCheck.decision(in: #"{"decision": "third"}"#) == "third")
        let differs = AnswerCheck.textOnlySummary(.differs(note: "The second reading found no statement of the answer."))
        #expect(differs.contains("The text-only reading found no statement"))
        #expect(!AnswerCheck.textOnlyReadingNote.contains("Independent"))
    }
}
