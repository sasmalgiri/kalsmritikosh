//
//  AnswerCheckTests.swift
//  KalsmritikoshTests
//
//  Owner decision 2026-11-30 — the second AI check: when it runs (every answer on Highest Precision, risky answers
//  otherwise), how two checked readings are compared (values and yes/no, never meaning), the decider's choice, what the
//  person sees, the v223 record beside the answer, and the activity list the background work reports into.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Second AI check — when it runs, the comparison, the decision, the status, the record", .serialized)
struct AnswerCheckTests {
    typealias C = AnswerCheck

    static func answer(_ conclusion: String, _ statements: String = "") -> VerifiedAnswer {
        VerifiedAnswer(body: VerifiedAnswerComposer.conclusionLabel + " " + conclusion + "\n\nChecked statements:\n" + statements,
                       answerText: statements.isEmpty ? conclusion : statements, citations: [], confidence: Confidence(0.7))
    }

    @Test("Full: every answer. Standard: only a risky one — not stated, withheld, conflict, corrected, dropped, figures compared")
    func whenItRuns() {
        let plain = C.FirstAnswer()
        #expect(C.reason(level: .full, question: "Who signed the lease?", first: plain) != nil)
        #expect(C.reason(level: .standard, question: "Who signed the lease?", first: plain) == nil)
        #expect(C.reason(level: .standard, question: "Who signed?", first: C.FirstAnswer(notStated: true)) == "the first reading found no statement")
        #expect(C.reason(level: .standard, question: "Who signed?", first: C.FirstAnswer(conclusionWithheld: true)) != nil)
        #expect(C.reason(level: .standard, question: "Who signed?", first: C.FirstAnswer(conflicts: true)) != nil)
        #expect(C.reason(level: .standard, question: "Who signed?", first: C.FirstAnswer(secondLookCorrected: true)) != nil)
        #expect(C.reason(level: .standard, question: "Who signed?", first: C.FirstAnswer(droppedStatements: true)) != nil)
        for q in ["Does what he paid back match the refund?", "How much was kept?", "What is the total?", "Do the two figures agree?"] {
            #expect(C.reason(level: .standard, question: q, first: plain) == "the question compares figures", Comment(rawValue: q))
        }
        // Read from the shown answer.
        let shown = VerifiedAnswer(body: "(The AI's conclusion is not shown: x.)\n\n… 2 statements the AI proposed did not check out and are not shown.",
                                   citations: [], confidence: Confidence(0.7))
        let read = C.FirstAnswer(shown: shown, notStated: false)
        #expect(read.conclusionWithheld && read.droppedStatements && !read.notStated)
    }

    @Test("Comparison: same values in any writing agree; a different amount or date, yes vs no, or found vs not stated differ")
    func comparison() {
        let a = Self.answer("Stoddard repaid $31,000 on 21 February 1990.", "He sent $22,500 and $8,500 (total $31,000) on February 21, 1990.")
        let b = Self.answer("He paid back 31,000.00 dollars on 1990-02-21.", "Two checks: $22,500 and $8,500; $31,000 in all; 21/02/1990.")
        #expect(C.compare(.answered(a), .answered(b)).agree)
        let other = Self.answer("He repaid $32,180.91 on 21 February 1990.", "a refund totalling $32,180.91")
        let differ = C.compare(.answered(a), .answered(other))
        #expect(!differ.agree && differ.note.contains("31000"), Comment(rawValue: differ.note))
        let date = Self.answer("Stoddard repaid $31,000 on 28 February 1990.", "$31,000 on 28 February 1990")
        #expect(!C.compare(.answered(a), .answered(date)).agree)
        #expect(!C.compare(.answered(Self.answer("Yes — paid once.")), .answered(Self.answer("No — paid twice."))).agree)
        #expect(C.compare(.notStated, .notStated).agree)
        #expect(!C.compare(.answered(a), .notStated).agree && !C.compare(.notStated, .answered(a)).agree)
        #expect(!C.compare(.answered(a), .none).agree)
    }

    @Test("The decider's choice is read from its reply (fenced or not); anything else is no choice")
    func decision() {
        #expect(C.decision(in: #"{"status":"answered","decision":"second","why":"x","claims":[]}"#) == "second")
        #expect(C.decision(in: "```json\n{\"decision\": \"Both\", \"claims\": []}\n```") == "both")
        #expect(C.decision(in: #"{"decision":"maybe"}"#) == nil)
        #expect(C.decision(in: "not json") == nil)
        let note = C.decisionNote(first: "First: $31,000.", second: "Second: $32,180.91.")
        #expect(note.contains("First reading: First: $31,000.") && note.contains("Second reading: Second: $32,180.91.") && note.contains("\"decision\""))
        #expect(C.secondReadingNote.contains("Independent second reading") && !C.secondReadingNote.contains("First reading"))
    }

    @Test("What the person sees: a running line with progress, then what it found; a decided answer can be opened")
    func statusLines() {
        var s = C.Status(answerID: UUID(), caseID: UUID(), question: "Q", step: .secondReading, level: .standard, reason: "the question compares figures")
        #expect(s.line.contains("separate AI reading of the case") && s.line.contains("compares figures") && !s.isFinished && s.progress == (0, 3))
        s.step = .deciding
        #expect(s.line.contains("deciding") && s.progress == (2, 3))
        s.step = .finished(.agrees, summary: "Both readings give the same dates and amounts.", decided: nil)
        #expect(s.isFinished && s.line.contains("agrees"))
        s.step = .finished(.decided, summary: "The AI chose: second.", decided: "AI's conclusion: …")
        #expect(s.line.contains("an AI decided from the documents"))
        s.step = .finished(.differs, summary: "x", decided: nil)
        #expect(s.line.contains("check both against the sources"))
    }

    @Test("v223: a finished check is recorded beside its answer, read back in order, fixed once written, removed with the answer")
    func recorded() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ledger = AnswerLedgerRepository(database: db)
        let answerID = UUID()
        try await db.exec("INSERT INTO answers (id, question, answer_state, body, created_at) VALUES (?, 'How much?', 'verified', 'x', 1);", [.uuid(answerID)])
        try await ledger.recordCheck(answerID: answerID, outcome: .differs, level: .standard, reason: "r", summary: "s1", decidedBody: nil,
                                     at: Date(timeIntervalSince1970: 10))
        try await ledger.recordCheck(answerID: answerID, outcome: .decided, level: .full, reason: "Highest Precision checks every answer",
                                     summary: "s2", decidedBody: "AI's conclusion: decided.", at: Date(timeIntervalSince1970: 20))
        let checks = try await ledger.checks(answerID: answerID)
        #expect(checks.map(\.outcome) == [.differs, .decided] && checks.last?.decidedBody == "AI's conclusion: decided." && checks.last?.level == .full)
        let shown = AnswerCheck.Status(record: try #require(checks.last), question: "How much?")
        #expect(shown.isFinished && shown.line.contains("an AI decided"))
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE answer_checks SET summary = 'changed';") }
        try await db.exec("DELETE FROM answers WHERE id = ?;", [.uuid(answerID)])
        #expect(try await ledger.checks(answerID: answerID).isEmpty, "removed with its answer")
    }

    @Test("Ask: a reopened conversation shows the same check line the answer had when its check finished")
    func reopenedAnswerKeepsItsCheckLine() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ledger = AnswerLedgerRepository(database: db)
        let checked = UUID(), unchecked = UUID()
        for id in [checked, unchecked] {
            try await db.exec("INSERT INTO answers (id, question, answer_state, body, created_at) VALUES (?, 'How much was paid?', 'verified', 'x', 1);", [.uuid(id)])
        }
        // What Ask showed live when the check finished…
        let live = C.Status(answerID: checked, caseID: UUID(), question: "How much was paid?",
                            step: .finished(.differs, summary: "The readings give different totals.", decided: nil),
                            level: .standard, reason: "the question compares figures")
        guard case .finished(let outcome, let summary, let decided) = live.step else { Issue.record("not finished"); return }
        try await ledger.recordCheck(answerID: checked, outcome: outcome, level: live.level, reason: live.reason, summary: summary, decidedBody: decided)
        // …and the conversation as it is read back later (a relaunch: nothing live).
        let conversation = UUID()
        let turns = [
            ConversationTurn(conversationID: conversation, ordinal: 0, role: .user, body: "How much was paid?"),
            ConversationTurn(conversationID: conversation, ordinal: 1, role: .assistant, body: "x", answerLedgerID: checked),
            ConversationTurn(conversationID: conversation, ordinal: 2, role: .user, body: "Who paid?"),
            ConversationTurn(conversationID: conversation, ordinal: 3, role: .assistant, body: "x", answerLedgerID: unchecked),
        ]
        let stored = await ledger.storedCheckLines(for: turns)
        let restored = try #require(stored[turns[1].id])
        #expect(restored.line == live.line && restored.isFinished && restored.step == live.step && restored.question == "How much was paid?")
        #expect(stored[turns[3].id] == nil && stored.count == 1, "an answer with no recorded check shows no line")
    }

    @Test("The activity hub: events reach the handler in order; run() always finishes; no handler, nothing happens")
    func activityHub() async throws {
        let seen = Box()
        BackgroundActivity.install { seen.append($0) }
        defer { BackgroundActivity.install(nil) }
        let id = BackgroundActivity.begin("AI reading the case picture — 3 documents", total: 3)
        BackgroundActivity.update(id, done: 1)
        BackgroundActivity.finish(id)
        struct Stop: Error {}
        _ = try? await BackgroundActivity.run("job") { _ in throw Stop() }
        let events = seen.events
        #expect(events.prefix(3) == [.begin(id: id, title: "AI reading the case picture — 3 documents", total: 3), .update(id: id, done: 1, total: nil), .finish(id: id)])
        #expect(events.count == 5)
        if case .begin(let a, _, _) = events[3], case .finish(let b) = events[4] { #expect(a == b) } else { Issue.record("run() must begin and finish") }
        BackgroundActivity.install(nil)
        BackgroundActivity.finish(UUID())
        #expect(seen.events.count == 5)
    }

    final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [BackgroundActivity.Event] = []
        func append(_ e: BackgroundActivity.Event) { lock.lock(); list.append(e); lock.unlock() }
        var events: [BackgroundActivity.Event] { lock.lock(); defer { lock.unlock() }; return list }
    }
}
