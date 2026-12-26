//
//  AnswerLedgerRepository+ReviewFlags.swift
//  Kalsmritikosh
//
//  Unified path AI-26 (owner 2026-11-22) — not tested yet. A shipped answer is terminal and is
//  never rewritten; when an independent AI reading of the same evidence (ComposeTwin) gives a
//  different value, a "Needs review" flag is recorded BESIDE the answer (v200
//  answer_review_flags, fixed once written) and the Answer Journal shows it.
//

import Foundation
import os

public struct AnswerReviewFlag: Sendable, Hashable {
    public let answerID: UUID
    public let origin: String
    public let detail: String
    public let createdAt: Date
}

extension AnswerLedgerRepository {

    /// Mark a committed answer "Needs review". `origin` names what raised it ("composeTwin").
    public func flagNeedsReview(answerID: UUID, origin: String, detail: String, at when: Date = Date()) async throws {
        try await database.exec("""
        INSERT INTO answer_review_flags (id, answer_id, flag, origin, detail, created_at)
        VALUES (?, ?, 'needsReview', ?, ?, ?);
        """, [.uuid(UUID()), .uuid(answerID), .text(origin), .text(detail), .real(when.timeIntervalSince1970)])
    }

    /// The review flags on one answer, oldest first.
    public func reviewFlags(answerID: UUID) async throws -> [AnswerReviewFlag] {
        try await database.query("""
        SELECT answer_id, origin, detail, created_at FROM answer_review_flags
        WHERE answer_id = ? ORDER BY created_at ASC;
        """, [.uuid(answerID)]).compactMap { row in
            guard let id = row.uuid(0), let origin = row.string(1), let detail = row.string(2) else { return nil }
            return AnswerReviewFlag(answerID: id, origin: origin, detail: detail,
                                    createdAt: Date(timeIntervalSince1970: row.double(3) ?? 0))
        }
    }

    // MARK: - The second AI check (v223, owner decision 2026-11-30)

    /// Record what the background second check found for a committed answer (fixed once written).
    public func recordCheck(answerID: UUID, outcome: AnswerCheck.Outcome, level: PrecisionChecks.Level, reason: String,
                            summary: String, decidedBody: String?, at when: Date = Date()) async throws {
        try await database.exec("""
        INSERT INTO answer_checks (id, answer_id, outcome, level, reason, summary, decided_body, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        """, [.uuid(UUID()), .uuid(answerID), .text(outcome.rawValue), .text(level.rawValue), .text(reason), .text(summary),
              decidedBody.map { .text($0) } ?? .null, .real(when.timeIntervalSince1970)])
    }

    /// The checks recorded for one answer, oldest first.
    public func checks(answerID: UUID) async throws -> [AnswerCheckRecord] {
        try await database.query("""
        SELECT outcome, level, reason, summary, decided_body, created_at FROM answer_checks
        WHERE answer_id = ? ORDER BY created_at ASC;
        """, [.uuid(answerID)]).compactMap { row in
            guard let o = row.string(0).flatMap(AnswerCheck.Outcome.init(rawValue:)),
                  let l = row.string(1).flatMap(PrecisionChecks.Level.init(rawValue:)),
                  let reason = row.string(2), let summary = row.string(3) else { return nil }
            return AnswerCheckRecord(answerID: answerID, outcome: o, level: l, reason: reason, summary: summary,
                                     decidedBody: row.string(4), createdAt: Date(timeIntervalSince1970: row.double(5) ?? 0))
        }
    }

    /// The line a reopened answer shows under it: the latest recorded check, as the finished status the person saw when
    /// it ran (nil when no check was recorded). Ask and Answers read it back after a relaunch or a reopened conversation.
    public func lastCheckStatus(answerID: UUID, question: String) async throws -> AnswerCheck.Status? {
        try await checks(answerID: answerID).last.map { AnswerCheck.Status(record: $0, question: question) }
    }

    /// The recorded check line of every assistant turn of a reopened conversation that has one, by turn id. The question
    /// of a turn is the user turn before it. A read that fails is logged and leaves that turn without a line.
    public func storedCheckLines(for turns: [ConversationTurn]) async -> [UUID: AnswerCheck.Status] {
        var out: [UUID: AnswerCheck.Status] = [:]
        var lastQuestion = ""
        for turn in turns.sorted(by: { $0.ordinal < $1.ordinal }) {
            if turn.role == .user { lastQuestion = turn.body; continue }
            guard let answerID = turn.answerLedgerID else { continue }
            do {
                if let status = try await lastCheckStatus(answerID: answerID, question: lastQuestion) { out[turn.id] = status }
            } catch {
                KalsmritikoshLog.brain.error("second AI check not read back: \(error.localizedDescription, privacy: .public)")
            }
        }
        return out
    }
}

/// One recorded second AI check (v223).
public struct AnswerCheckRecord: Sendable, Hashable {
    public let answerID: UUID
    public let outcome: AnswerCheck.Outcome
    public let level: PrecisionChecks.Level
    public let reason: String
    public let summary: String
    public let decidedBody: String?
    public let createdAt: Date
}

// MARK: - "This answer is wrong" (v226, owner decision 2026-12-07 — love programme L5)

/// A person's report that an answer is wrong, kept beside the answer on this Mac.
public struct AnswerFeedback: Sendable, Hashable {
    public let answerID: UUID
    public let question: String
    public let answer: String
    public let whatIsWrong: String
    public let shouldSay: String?
    public let reporter: String
    public let createdAt: Date
}

extension AnswerLedgerRepository {
    public func recordFeedback(answerID: UUID, question: String, answer: String, whatIsWrong: String, shouldSay: String?,
                               reporter: String, at when: Date = Date()) async throws {
        let wrong = whatIsWrong.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wrong.isEmpty else { throw CaseFileError.blank("What is wrong") }
        let should = shouldSay?.trimmingCharacters(in: .whitespacesAndNewlines)
        try await database.exec("""
        INSERT INTO answer_feedback (id, answer_id, question, answer, what_is_wrong, should_say, reporter, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        """, [.uuid(UUID()), .uuid(answerID), .text(question), .text(answer), .text(wrong),
              (should?.isEmpty == false) ? .text(should ?? "") : .null, .text(reporter), .real(when.timeIntervalSince1970)])
    }

    /// Every report, oldest first.
    public func feedback() async throws -> [AnswerFeedback] {
        try await database.query("""
        SELECT answer_id, question, answer, what_is_wrong, should_say, reporter, created_at FROM answer_feedback ORDER BY created_at ASC;
        """, []).compactMap { r in
            guard let id = r.uuid(0), let q = r.string(1), let a = r.string(2), let w = r.string(3), let who = r.string(5) else { return nil }
            return AnswerFeedback(answerID: id, question: q, answer: a, whatIsWrong: w, shouldSay: r.string(4), reporter: who,
                                  createdAt: Date(timeIntervalSince1970: r.double(6) ?? 0))
        }
    }

    /// The reports as a CSV the person can share (formula-like cells written as text).
    public nonisolated static func feedbackCSV(_ items: [AnswerFeedback]) -> String {
        let rows = [["Reported", "By", "Question", "Answer", "What is wrong", "What the documents say"]]
            + items.map { [ExportDateStyle.stamp($0.createdAt), $0.reporter, $0.question, $0.answer, $0.whatIsWrong, $0.shouldSay ?? ""] }
        return CaseFileDocuments.csv(rows)
    }
}
