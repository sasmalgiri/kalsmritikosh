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
