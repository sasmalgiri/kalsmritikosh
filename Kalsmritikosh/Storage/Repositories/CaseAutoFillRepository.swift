//
//  CaseAutoFillRepository.swift
//  Kalsmritikosh
//
//  Owner 2026-12-06 ("auto flow … no manual labour if user click the auto flow button") — the record of each "Auto-fill this
//  case" run (v225): the run, every record it added, a person's acceptance of an item (set once) and the run's undo (set
//  once). The records themselves live in their own tables (chronology, people, money, exhibits) and are withdrawn through
//  their own withdraw/retract when a run is undone; nothing here deletes a case record.
//

import Foundation
import os

/// What an auto-fill run added, by kind.
public nonisolated enum CaseAutoFillKind: String, Sendable, CaseIterable {
    case chronology, person, money, exhibit, task, issueLink, statement
    public var label: String {
        switch self {
        case .chronology: return "chronology entry"
        case .person: return "person"
        case .money: return "money record"
        case .exhibit: return "exhibit"
        case .task: return "task"
        case .issueLink: return "evidence link to an issue"
        case .statement: return "bank statement"
        }
    }
}

public nonisolated struct CaseAutoFillItem: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let runID: UUID
    public let kind: CaseAutoFillKind
    public let recordID: UUID
    public let label: String
    public let acceptedAt: Date?
    public let acceptedBy: String?
    public var isAccepted: Bool { acceptedAt != nil }
}

public nonisolated struct CaseAutoFillRun: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let trigger: String
    public let actor: String
    public let startedAt: Date
    public let finishedAt: Date?
    public let summary: String?
    public let undoneAt: Date?
    public let undoneBy: String?
    public var isUndone: Bool { undoneAt != nil }
}

/// The mark printed beside an auto-filled record until a person accepts it.
public nonisolated enum CaseAutoFillMark {
    public static let pending = "Auto-filled · quote checked · not reviewed"
    public static let accepted = "Auto-filled · accepted on review"
}

public actor CaseAutoFillRepository {
    private let database: Database
    public init(database: Database) { self.database = database }

    private func hasTables() async throws -> Bool {
        !(try await database.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'case_autofill_items';", []).isEmpty)
    }

    public func startRun(caseID: UUID, trigger: String, actor: String, at date: Date = Date()) async throws -> UUID {
        let id = UUID()
        try await database.withSavepoint("af_run_\(id.uuidString.prefix(8))") { db in
            try CaseAccessPolicy.require(db, caseID: caseID, actor: nil, .work)
            try db.exec("INSERT INTO case_autofill_runs (id, case_id, trigger, actor, started_at) VALUES (?,?,?,?,?);",
                        [.uuid(id), .uuid(caseID), .text(trigger), .text(actor), .date(date)])
        }
        return id
    }

    public func recordItem(runID: UUID, caseID: UUID, kind: CaseAutoFillKind, recordID: UUID, label: String, at date: Date = Date()) async throws {
        try await database.exec("""
            INSERT INTO case_autofill_items (id, run_id, case_id, kind, record_id, label, created_at) VALUES (?,?,?,?,?,?,?);
            """, [.uuid(UUID()), .uuid(runID), .uuid(caseID), .text(kind.rawValue), .uuid(recordID), .text(label), .date(date)])
    }

    public func finishRun(_ runID: UUID, summary: String, at date: Date = Date()) async throws {
        try await database.exec("UPDATE case_autofill_runs SET finished_at = ?, summary = ? WHERE id = ? AND finished_at IS NULL;",
                                [.date(date), .text(summary), .uuid(runID)])
    }

    public func runs(caseID: UUID) async throws -> [CaseAutoFillRun] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await hasTables() else { return [] }
        return try await database.query("""
            SELECT id, trigger, actor, started_at, finished_at, summary, undone_at, undone_by FROM case_autofill_runs
            WHERE upper(case_id) = upper(?) ORDER BY started_at DESC;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let started = r.date(3) else { return nil }
            return CaseAutoFillRun(id: id, trigger: r.string(1) ?? "", actor: r.string(2) ?? "", startedAt: started, finishedAt: r.date(4),
                                   summary: r.string(5), undoneAt: r.date(6), undoneBy: r.string(7))
        }
    }

    /// Every item of the case's runs that were not undone, newest first.
    public func items(caseID: UUID) async throws -> [CaseAutoFillItem] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await hasTables() else { return [] }
        return try await database.query("""
            SELECT i.id, i.run_id, i.kind, i.record_id, i.label, i.accepted_at, i.accepted_by FROM case_autofill_items i
            JOIN case_autofill_runs r ON r.id = i.run_id
            WHERE upper(i.case_id) = upper(?) AND r.undone_at IS NULL ORDER BY i.created_at DESC;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let run = r.uuid(1), let kind = r.string(2).flatMap(CaseAutoFillKind.init(rawValue:)), let record = r.uuid(3)
            else { return nil }
            return CaseAutoFillItem(id: id, runID: run, kind: kind, recordID: record, label: r.string(4) ?? "", acceptedAt: r.date(5), acceptedBy: r.string(6))
        }
    }

    /// The records still marked "not reviewed" (in a run not undone, not accepted).
    public func pendingRecords(caseID: UUID) async throws -> Set<UUID> {
        Set(try await items(caseID: caseID).filter { !$0.isAccepted }.map(\.recordID))
    }

    /// A person accepts auto-filled items (set once; an accepted item stays accepted).
    public func accept(caseID: UUID, itemIDs: [UUID], by person: String, at date: Date = Date()) async throws {
        let who = person.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseFileError.blank("Who accepts") }
        guard !itemIDs.isEmpty else { return }
        try await database.withSavepoint("af_acc_\(UUID().uuidString.prefix(8))") { db in
            try CaseAccessPolicy.require(db, caseID: caseID, actor: who, .work)
            for id in itemIDs {
                try db.exec("UPDATE case_autofill_items SET accepted_at = ?, accepted_by = ? WHERE id = ? AND upper(case_id) = upper(?) AND accepted_at IS NULL;",
                            [.date(date), .text(who), .uuid(id), .uuid(caseID)])
            }
        }
    }

    /// The items of one run (for its undo).
    public func items(runID: UUID) async throws -> [CaseAutoFillItem] {
        try await database.query("""
            SELECT id, run_id, kind, record_id, label, accepted_at, accepted_by FROM case_autofill_items WHERE run_id = ? ORDER BY created_at;
            """, [.uuid(runID)]).compactMap { r in
            guard let id = r.uuid(0), let run = r.uuid(1), let kind = r.string(2).flatMap(CaseAutoFillKind.init(rawValue:)), let record = r.uuid(3)
            else { return nil }
            return CaseAutoFillItem(id: id, runID: run, kind: kind, recordID: record, label: r.string(4) ?? "", acceptedAt: r.date(5), acceptedBy: r.string(6))
        }
    }

    public func markUndone(caseID: UUID, runID: UUID, by person: String, at date: Date = Date()) async throws {
        try await database.withSavepoint("af_undo_\(UUID().uuidString.prefix(8))") { db in
            try CaseAccessPolicy.require(db, caseID: caseID, actor: person, .work)
            try db.exec("UPDATE case_autofill_runs SET undone_at = ?, undone_by = ?, finished_at = COALESCE(finished_at, ?) WHERE id = ? AND upper(case_id) = upper(?) AND undone_at IS NULL;",
                        [.date(date), .text(person), .date(date), .uuid(runID), .uuid(caseID)])
        }
    }
}
