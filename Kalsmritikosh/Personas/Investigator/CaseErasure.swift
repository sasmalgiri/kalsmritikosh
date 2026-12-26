//
//  CaseErasure.swift
//  Kalsmritikosh
//
//  Final completion instructions K10 — erasing one case, or one person's derived record, on the
//  person's deliberate act. Fail-closed throughout:
//   • A legal hold on any of the case's (or the person's) documents, an unreleased hold notice for
//     the case, or a hold check that cannot be read refuses the erase — nothing is deleted.
//   • Every case-scoped row (every table carrying `case_id`, their child rows, the case itself) is
//     removed in ONE savepoint, and counted back inside it: any row left rolls the whole erase back.
//   • The case's documents are kept unless the person also asks to erase the ones no other case or
//     workspace uses; a shared document is never removed, only reported.
//   • A content-free record is kept (`case_erasures`): who, when, why, how many rows — never the
//     content. A person is recorded by a SHA-256 of the name, not the name.
//   • Candidate review LB1/PB2 — the text the case sent to the AI ("What was sent", `outbound_log`:
//     whole-case copies and the passages and questions of sends cleared for the case, and — LN1 — the
//     question-only sends made while asking in the case, CaseSendScope) is replaced by an erasure line; each entry keeps its time, destination, size and SHA-256 (the audit value), never
//     the content.
//

import Foundation
import os

public nonisolated enum CaseErasureError: Error, Equatable, LocalizedError {
    case blankActor, blankReason, caseNotFound, entityNotFound
    /// B1 — a step that must succeed before anything is deleted did not (nothing was erased).
    case preparationFailed(String)
    public var errorDescription: String? {
        switch self {
        case .preparationFailed(let why): return "Nothing was erased: \(why)."
        case .blankActor: return "An erasure needs the name of the person making it."
        case .blankReason: return "An erasure needs a reason."
        case .caseNotFound: return "That case no longer exists."
        case .entityNotFound: return "That person is not in the ledger."
        }
    }
}

public nonisolated struct CaseErasureReport: Sendable, Equatable {
    /// The kept erasure record, or nil when the erase was refused or rolled back.
    public let erasureID: UUID?
    /// Why nothing was erased (a hold, an unreadable check, a row that would not go).
    public let refused: String?
    public let rowsErased: [String: Int]
    public let sourcesErased: Int
    /// The case's documents kept because another case or workspace uses them.
    public let sourcesKeptShared: Int
    /// The case's documents kept because the person did not ask to erase them.
    public let sourcesKeptInLibrary: Int
    /// For a person: the documents whose text still names them (their originals are not edited).
    public let documentsStillNaming: Int
    /// A5 — for a person: everything else that still names them and is not erased by this act
    /// (studio drafts, saved answers, topics, conversation turns), by kind → count.
    public var stillNamedIn: [String: Int] = [:]
    /// A3 — facts carrying the name that could not be tied to this person alone (a same-name person
    /// is mentioned in their documents, or their sources cannot be resolved): kept, not erased.
    public var ambiguousFactsKept: Int = 0
    /// A5 — saved answers removed because they cited erased documents.
    public var answersRemoved: Int = 0
    /// The content addresses of vault copies that belonged only to the erased documents.
    public let vaultAddresses: [String]
    /// SEC-07 — the recorded releases (the output door's log) of the erased case, or of the cases the erased person is
    /// part of: files already written outside the app, which an erasure cannot reach. Listed, never deleted.
    public var exportsOutside: [ErasedExportRecord] = []
    /// SEC-07 — other cases' references to the erased case (cross-case references, history-set entries, review links)
    /// whose wording now reads only that the case was erased.
    public var otherCaseReferences: Int = 0
    /// SEC-07 — other cases' review findings about the erased case's records: kept (they are that case's own
    /// conclusions), counted for the person.
    public var otherCaseFindingsKept: Int = 0

    static func refusal(_ why: String) -> CaseErasureReport {
        CaseErasureReport(erasureID: nil, refused: why, rowsErased: [:], sourcesErased: 0, sourcesKeptShared: 0,
                          sourcesKeptInLibrary: 0, documentsStillNaming: 0, vaultAddresses: [])
    }
}

/// SEC-07 — one release the output door recorded for an erased case (or a case the erased person is part of).
public nonisolated struct ErasedExportRecord: Sendable, Equatable {
    public let fileName: String?
    /// The folder and name it was written to (recorded from schema v191; nil for older records and for copy, print
    /// and share, which write no file the app can name).
    public let path: String?
    public let route: String
    public let status: String
    public let releasedAt: Date
    /// SHA-256 of the bytes written (or of the released text).
    public let sha256: String?

    /// The line the erasure receipt shows for it.
    public var line: String {
        let when = BackupLog.stamp(releasedAt.timeIntervalSince1970)
        let digest = sha256.map { "SHA-256 \($0.prefix(16))…" } ?? "no digest recorded"
        if let path { return "\(path) (\(route), \(when), \(digest))" }
        if let fileName { return "\(fileName) (\(route), \(when), \(digest); the folder was not recorded)" }
        return "a \(route) release (\(when), \(digest); no file the app can name)"
    }
}

public actor CaseEraser {
    private let database: Database
    public init(database: Database) { self.database = database }

    /// Tables that are records of erasure itself, never erased by a case or person erasure.
    nonisolated static let keptTables: Set<String> = ["case_erasures", "studio_erasures", "ledger_case_erase", "ledger_full_erase", "ledger_person_erase",
                                                     "erasure_generations", "erasure_tombstones"]

    /// Child tables that point at a case table without a declared foreign key: (child, column, parent).
    nonisolated static let undeclaredChildren: [(String, String, String)] = [
        ("case_allegation_evidence", "allegation_id", "case_allegations"),
        ("case_contacts", "person_id", "case_people"),
        ("case_credibility", "interview_id", "case_interviews"),
        ("ach_hypotheses", "analysis_id", "ach_analyses"),
        ("ach_evidence", "analysis_id", "ach_analyses"),
        ("ach_cells", "analysis_id", "ach_analyses"),
        ("investigation_hypothesis_decisions", "hypothesis_id", "investigation_hypotheses"),
        ("investigation_hypothesis_evidence", "hypothesis_id", "investigation_hypotheses"),
        ("studio_record_revisions", "record_id", "studio_records"),
        ("studio_record_exports", "record_id", "studio_records"),
    ]

    struct Refused: Error { let why: String }

    /// A5 — the vault addresses of the case's documents (read before the erase, so the file step can be
    /// recorded before the ledger commits; the file step itself re-checks that no remaining version uses one).
    public func vaultCandidates(sourceVersionIDs: Set<UUID>) async throws -> [String] {
        guard !sourceVersionIDs.isEmpty else { return [] }
        let ids = Array(sourceVersionIDs)
        return try await database.query("""
            SELECT DISTINCT lower(content_hash) FROM source_versions WHERE logical_source_id IN
              (SELECT logical_source_id FROM source_versions WHERE id IN (\(ids.map { _ in "?" }.joined(separator: ","))));
            """, ids.map { .uuid($0) }).compactMap { $0.string(0) }
    }

    // MARK: - Case

    /// Erase one case. `sourceVersionIDs` are the case's authorised source versions (from its scope).
    public func erase(caseID: UUID, sourceVersionIDs: Set<UUID>, eraseExclusiveSources: Bool,
                      reason: String, legalBasis: String?, actor: String, at date: Date = Date()) async throws -> CaseErasureReport {
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseErasureError.blankActor }
        guard !why.isEmpty else { throw CaseErasureError.blankReason }
        guard let ws = try await database.query("SELECT workspace_id FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) else {
            throw CaseErasureError.caseNotFound
        }
        let versions = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
        let caseRef = caseID
        let erasureID = UUID()
        do {
            return try await database.withSavepoint("case_erase_\(erasureID.uuidString.prefix(8))") { db in
                try Self.eraseCase(db, caseID: caseRef, workspaceID: ws, versions: versions, eraseExclusive: eraseExclusiveSources,
                                   reason: why, legalBasis: legalBasis, actor: who, at: date, erasureID: erasureID)
            }
        } catch let r as Refused {
            KalsmritikoshLog.app.notice("Case erasure refused: \(r.why, privacy: .public)")
            return .refusal(r.why)
        } catch {
            KalsmritikoshLog.app.error("Case erasure rolled back: \(error.localizedDescription, privacy: .public)")
            return .refusal("Not erased: \(error.localizedDescription). Nothing was deleted.")
        }
    }

    static func eraseCase(_ db: isolated Database, caseID: UUID, workspaceID: String, versions: [UUID], eraseExclusive: Bool,
                          reason: String, legalBasis: String?, actor: String, at date: Date, erasureID: UUID) throws -> CaseErasureReport {
        // S9 (SEC-08) — this erasure's generation: while it runs, the synchronised user-layer rows it removes leave content-free
        // tombstones (v185 triggers); afterwards a late writer holding the case's id is refused. Rolled back with a refusal.
        try ErasureGenerations.begin(db, kind: "case", scopeHash: ErasureGenerations.scopeHash(caseID), erasureID: erasureID, at: date)
        let vBinds = versions.map { SQLValue.uuid($0) }
        let vMarks = versions.isEmpty ? "NULL" : versions.map { _ in "?" }.joined(separator: ",")
        let logical: [String] = versions.isEmpty ? [] : try db.query(
            "SELECT DISTINCT logical_source_id FROM source_versions WHERE id IN (\(vMarks));", vBinds).compactMap { $0.string(0) }

        // 1. Holds — inside the destructive boundary, so a hold placed meanwhile refuses the erase.
        //    A4: every supported hold target — the case itself, its studio drafts, its source versions,
        //    its files and their knowledge objects — plus unreleased hold notices for the case.
        let held: Int
        let notices: Int
        do {
            var targets = [caseID.uuidString] + versions.map(\.uuidString) + logical
            targets += try db.query("SELECT id FROM studio_records WHERE case_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0) }
            held = try heldCount(db, targets: targets, logical: logical)
            notices = Int(try db.query("SELECT COUNT(*) FROM case_hold_notices WHERE case_id = ? AND released_at IS NULL;", [.uuid(caseID)]).first?.int(0) ?? 0)
        } catch { throw Refused(why: "Not erased: the legal-hold check could not be read (\(error.localizedDescription)). Nothing was deleted.") }
        if held > 0 { throw Refused(why: "Not erased: the case, one of its drafts or \(held == 1 ? "one of its documents" : "its documents") is under a legal hold. Release the hold first. Nothing was deleted.") }
        if notices > 0 { throw Refused(why: "Not erased: the case has \(notices) unreleased legal-hold notice(s). Release them first. Nothing was deleted.") }

        // 2. Which of the case's documents another case or workspace uses.
        var shared: [String] = [], exclusive: [String] = []
        for l in logical {
            let inOtherWorkspace = try db.query("SELECT 1 FROM workspace_sources WHERE file_id = ? AND workspace_id <> ? LIMIT 1;",
                                                [.text(l), .text(workspaceID)]).first != nil
            // Deep dive 2 (#12) — source_ref is compared as the scope resolver reads it (a UUID, any letter case).
            let inOtherCase = try db.query("""
                SELECT 1 FROM investigation_case_sources s WHERE s.case_id <> ? AND (upper(s.source_ref) = upper(?)
                   OR upper(s.source_ref) IN (SELECT upper(id) FROM source_versions WHERE logical_source_id = ?)) LIMIT 1;
                """, [.uuid(caseID), .text(l), .text(l)]).first != nil
            if inOtherWorkspace || inOtherCase { shared.append(l) } else { exclusive.append(l) }
        }

        // 3. Every case-scoped row, children first; the append-only guards stand aside for this case only.
        try db.exec("INSERT INTO ledger_case_erase (case_id) VALUES (?);", [.uuid(caseID)])
        let tables = try userTables(db)
        // SEC-07 — what already left the app through the output door: read before the records go, listed for the person.
        let exports = try exportRecords(db, caseIDs: [caseID.uuidString], tables: Set(tables))
        var caseTables: [String] = []
        // S16 (SEC-07) — a store that names the case only as its ORIGIN (a Data Lab dataset made from the case keeps
        // origin_case_id and no case_id; its title names the case's matter) goes with the case too; its rows cascade.
        var originTables: [String] = []
        for t in tables where !keptTables.contains(t) {
            let cols = try columns(db, t)
            if cols.contains("case_id") { caseTables.append(t) } else if cols.contains("origin_case_id") { originTables.append(t) }
        }
        var counts: [String: Int] = [:]
        // A5 — each of the case's studio drafts is erased the way a single draft is: recorded in
        // studio_erasures (kept, content-free), its quarantined copy and the captured pre-ledger store
        // that held it cleared (the store's guard allows that only after a recorded erasure).
        for row in try db.query("SELECT id, payload_sha256 FROM studio_records WHERE case_id = ?;", [.uuid(caseID)]) {
            guard let rid = row.string(0) else { continue }
            try db.exec("""
                INSERT INTO studio_erasures (id, record_id, case_id, reason, legal_basis, payload_sha256, revisions_cleared,
                    exports_cleared, quarantine_cleared, legacy_originals, erased_by, erased_at)
                VALUES (?, ?, ?, ?, ?, ?, 0, 0, 0, 0, ?, ?);
                """, [.uuid(UUID()), .text(rid), .uuid(caseID), .text("case erasure: \(reason)"),
                      legalBasis.map { .text($0) } ?? .null, .text(row.string(1) ?? ""), .text(actor), .date(date)])
            try db.exec("""
                UPDATE studio_legacy_quarantine SET raw_json = '' WHERE EXISTS (
                  SELECT 1 FROM studio_legacy_outcomes o WHERE o.record_id = ?
                    AND o.source_key = studio_legacy_quarantine.source_key AND o.element_index = studio_legacy_quarantine.element_index);
                """, [.text(rid)])
            let legacy = try count(db, """
                SELECT COUNT(*) FROM studio_legacy_blobs WHERE raw_blob <> ''
                  AND source_key IN (SELECT DISTINCT source_key FROM studio_legacy_outcomes WHERE record_id = ?);
                """, [.text(rid)])
            try db.exec("""
                UPDATE studio_legacy_blobs SET raw_blob = '', cleared_reason = ?, cleared_at = ?
                WHERE raw_blob <> '' AND source_key IN (SELECT DISTINCT source_key FROM studio_legacy_outcomes WHERE record_id = ?);
                """, [.text("case erasure \(erasureID.uuidString): \(reason)"), .date(date), .text(rid)])
            if legacy > 0 { counts["studio_legacy_blobs", default: 0] += legacy }
        }
        // LS24 — what was asked in the case: its Ask conversations' turns and every answer made in the case
        // (refused, not found, or citing documents other cases share), before the conversations themselves go
        // with the other case tables below. Questions asked in the library or in another case are not touched.
        let ask = try eraseCaseAsk(db, caseID: caseID, tables: Set(tables), counts: &counts)
        // Smart-map DATA-08 — the case's tasks live in the workspace's task engine (professional_tasks, linked through
        // case_task_links). A task linked to this case only goes with it (its reviews, dependencies, evidence links and
        // deadlines cascade); a task another case also links to stays. Before, only the link went and the task — its
        // title and detail naming the case's matter — survived the erasure.
        var erasedTaskIDs: [String] = []
        if tables.contains("professional_tasks") && tables.contains("case_task_links") {
            let only = """
                SELECT t.id FROM professional_tasks t WHERE EXISTS (SELECT 1 FROM case_task_links l WHERE l.case_id = ? AND upper(l.task_id) = upper(t.id))
                  AND NOT EXISTS (SELECT 1 FROM case_task_links l WHERE l.case_id <> ? AND upper(l.task_id) = upper(t.id))
                """
            let ids = try db.query(only + ";", [.uuid(caseID), .uuid(caseID)]).compactMap { $0.string(0) }
            for chunk in chunked(ids) {
                try db.exec("DELETE FROM professional_tasks WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));", chunk.map { .text($0) })
            }
            if !ids.isEmpty { counts["professional_tasks", default: 0] += ids.count }
            erasedTaskIDs = ids
        }
        // Smart-map S8 (AUTO) — the automation engine's receipts for this case's runs are workspace rows whose request names
        // the work (its title); they go with the case (the outbox rows naming them carry case_id and go below).
        if tables.contains("workflow_automation_executions") && tables.contains("case_automation_outbox") {
            let n = try count(db, "SELECT COUNT(*) FROM workflow_automation_executions WHERE id IN (SELECT execution_id FROM case_automation_outbox WHERE case_id = ? AND execution_id IS NOT NULL);",
                              [.uuid(caseID)])
            try db.exec("DELETE FROM workflow_automation_executions WHERE id IN (SELECT execution_id FROM case_automation_outbox WHERE case_id = ? AND execution_id IS NOT NULL);",
                        [.uuid(caseID)])
            if n > 0 { counts["workflow_automation_executions", default: 0] += n }
        }
        // Deep dive 2 (#11) — the parents' ids are read first, so the count-back below can still find a child left behind
        // after its parent rows are gone.
        var parentIDs: [String: [String]] = [:]
        for (_, _, parent) in undeclaredChildren where tables.contains(parent) && parentIDs[parent] == nil {
            parentIDs[parent] = try db.query("SELECT id FROM \"\(parent)\" WHERE case_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0) }
        }
        for (child, col, parent) in undeclaredChildren where tables.contains(child) && tables.contains(parent) {
            let n = try count(db, "SELECT COUNT(*) FROM \"\(child)\" WHERE \"\(col)\" IN (SELECT id FROM \"\(parent)\" WHERE case_id = ?);", [.uuid(caseID)])
            try db.exec("DELETE FROM \"\(child)\" WHERE \"\(col)\" IN (SELECT id FROM \"\(parent)\" WHERE case_id = ?);", [.uuid(caseID)])
            if n > 0 { counts[child, default: 0] += n }
        }
        // Speed PERF-29 (owner 2026-11-23) — not tested yet. One delete per table, its count read from changes() (was a
        // COUNT scan then a DELETE scan); the origin-case delete compares the stored id in its two canonical letter cases
        // (an index can serve it) instead of upper() over every row. The count-back below still uses the case-blind
        // upper() test, so a row in any other letter case rolls the erasure back instead of being left silently.
        for t in caseTables {
            try db.exec("DELETE FROM \"\(t)\" WHERE case_id = ?;", [.uuid(caseID)])
            let n = try count(db, "SELECT changes();", [])
            if n > 0 { counts[t, default: 0] += n }
        }
        for t in originTables {
            try db.exec("DELETE FROM \"\(t)\" WHERE origin_case_id IN (upper(?), lower(?));", [.uuid(caseID), .uuid(caseID)])
            let n = try count(db, "SELECT changes();", [])
            if n > 0 { counts[t, default: 0] += n }
        }
        // Unified path SEARCH-17 (owner 2026-11-22, round 2) — not tested yet. Shelf documents naming the case's title (four
        // characters or more, read before the case row goes) or carrying its marker lose what was read from them.
        let caseTitle = (try db.query("SELECT title FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let shelfTerms = (caseTitle.count >= 4 ? [caseTitle] : []) + [caseMarker(caseID)]
        let shelf = try scrubReferenceShelf(db, tables: Set(tables), terms: shelfTerms,
                                            why: "Removed by case erasure \(erasureID.uuidString): it named the erased case.")
        if shelf > 0 { counts["reference shelf documents (passages removed)"] = shelf }
        try db.exec("DELETE FROM investigation_cases WHERE id = ?;", [.uuid(caseID)])
        counts["investigation_cases"] = 1
        // SEC-07 — other cases' references to this case read only that it was erased (no title, no wording).
        let refs = try blankReferences(db, toErasedCase: caseID, tables: Set(tables), at: date)
        if refs.blanked > 0 { counts["other cases' references (wording replaced)"] = refs.blanked }
        // LB1 — what the case sent to the AI, kept in the outbound record: the text goes, the audit line stays.
        if tables.contains("outbound_log") {
            let n = try eraseOutboundText(db, caseID: caseID, erasureID: erasureID, at: date)
            if n > 0 { counts["outbound_log (text removed)"] = n }
        }

        // 4. The documents only this case used, when asked: every row derived from them.
        var vault: [String] = []
        var answersRemoved = ask.answers.count
        if eraseExclusive && !exclusive.isEmpty {
            vault = try vaultAddressesOnlyUsedBy(db, logical: exclusive)
            answersRemoved += try eraseDerivedProse(db, logical: exclusive, tables: Set(tables), counts: &counts)
            // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: the content cache's results derived from (or reused
            // by) these documents, and the kept vectors of their chunks' text, go before the documents do.
            let cached = try scrubContentCache(db, logical: exclusive, tables: Set(tables))
            if cached.results > 0 { counts["content_result_cache", default: 0] += cached.results }
            if cached.vectors > 0 { counts["embedding_cache", default: 0] += cached.vectors }
            for (t, n) in try eraseSources(db, logical: exclusive, tables: tables) { counts[t, default: 0] += n }
        }

        // 5. Count back inside the boundary: anything left rolls everything back.
        var left: [String] = []
        for t in caseTables {
            if try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE case_id = ?;", [.uuid(caseID)]) > 0 { left.append(t) }
        }
        for t in originTables {
            if try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE upper(origin_case_id) = upper(?);", [.uuid(caseID)]) > 0 { left.append(t) }
        }
        // S16 (SEC-07) — the explicit count-back also covers the stores erased by name above: the case's undeclared
        // children, the tasks linked to this case only, and the automation receipts of its outbox.
        for (child, col, parent) in undeclaredChildren where tables.contains(child) && tables.contains(parent) {
            let ids = parentIDs[parent] ?? []
            guard !ids.isEmpty else { continue }
            if try count(db, "SELECT COUNT(*) FROM \"\(child)\" WHERE \"\(col)\" IN (SELECT value FROM json_each(?));", [.text(try jsonList(ids))]) > 0 {
                left.append(child)
            }
        }
        for chunk in chunked(erasedTaskIDs) where tables.contains("professional_tasks") {
            if try count(db, "SELECT COUNT(*) FROM professional_tasks WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));", chunk.map { .text($0) }) > 0 {
                left.append("professional_tasks"); break
            }
        }
        if try count(db, "SELECT COUNT(*) FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]) > 0 { left.append("investigation_cases") }
        if tables.contains("outbound_log"), try count(db, "SELECT COUNT(*) FROM outbound_log WHERE (instr(detail, ?) > 0 OR instr(payload_text, ?) > 0) AND payload_text NOT LIKE ?;",
                                                      [.text(caseMarker(caseID)), .text(caseMarker(caseID)), .text(erasedOutboundPrefix + "%")]) > 0 {
            left.append("outbound_log")
        }
        if eraseExclusive, !exclusive.isEmpty {
            let marks = exclusive.map { _ in "?" }.joined(separator: ",")
            if try count(db, "SELECT COUNT(*) FROM files WHERE id IN (\(marks));", exclusive.map { .text($0) }) > 0 { left.append("files") }
            if try count(db, "SELECT COUNT(*) FROM source_versions WHERE logical_source_id IN (\(marks));", exclusive.map { .text($0) }) > 0 { left.append("source_versions") }
        }
        left += try askLeft(db, ask, tables: Set(tables))
        left += try referencesLeft(db, toErasedCase: caseID, tables: Set(tables))
        if !left.isEmpty { throw Refused(why: "Not erased: rows in \(left.joined(separator: ", ")) could not be removed. Nothing was deleted.") }

        try db.exec("DELETE FROM ledger_case_erase WHERE case_id = ?;", [.uuid(caseID)])
        // S18 (SEC-07) — the sync side tables keep no value of a row this erasure removed.
        let syncScrubbed = try scrubSyncSideTables(db, tables: Set(tables), terms: [])
        if syncScrubbed > 0 { counts["sync side tables", default: 0] += syncScrubbed }
        try ErasureGenerations.finish(db, erasureID: erasureID)
        // ALCOA fix — the seals of the sealed rows this erasure removed, bound to its (sealed) register row.
        let tombstones = try AuditChainTombstones.seal(db, erasureID: erasureID, at: date)
        try record(db, id: erasureID, scope: "case", caseID: caseID, subject: nil, reason: reason, legalBasis: legalBasis,
                   counts: counts, erased: eraseExclusive ? exclusive.count : 0, kept: shared.count, actor: actor, at: date,
                   sealTombstones: tombstones)
        var report = CaseErasureReport(erasureID: erasureID, refused: nil, rowsErased: counts,
                                       sourcesErased: eraseExclusive ? exclusive.count : 0, sourcesKeptShared: shared.count,
                                       sourcesKeptInLibrary: eraseExclusive ? 0 : exclusive.count, documentsStillNaming: 0, vaultAddresses: vault)
        report.answersRemoved = answersRemoved
        report.exportsOutside = exports
        report.otherCaseReferences = refs.blanked
        report.otherCaseFindingsKept = refs.findingsKept
        return report
    }

    // MARK: - SEC-07 — exports outside the app, and other cases' references to an erased case

    /// The line that replaces the purpose (and withdrawal reason) of another case's reference to an erased case.
    nonisolated static let erasedCaseReferenceText = "Reference to an erased case (its wording was removed by the erasure)"

    /// The output door's recorded releases of `caseIDs` that may have left a file or text outside the app (refused
    /// releases and writes that left nothing are not listed). Oldest first.
    static func exportRecords(_ db: isolated Database, caseIDs: [String], tables: Set<String>) throws -> [ErasedExportRecord] {
        guard !caseIDs.isEmpty else { return [] }
        let ids = Array(Set(caseIDs.flatMap { [$0, $0.uppercased(), $0.lowercased()] })).sorted()
        let marks = ids.map { _ in "?" }.joined(separator: ",")
        let binds: [SQLValue] = ids.map { .text($0) }
        var out: [ErasedExportRecord] = []
        if tables.contains("case_document_outputs") {
            let hasPath = try columns(db, "case_document_outputs").contains("file_path")
            let pathColumn = hasPath ? "file_path" : "NULL"
            let rows = try db.query("""
                SELECT file_name, \(pathColumn), route, status, released_at, coalesce(file_sha256, snapshot_sha256) FROM case_document_outputs
                WHERE case_id IN (\(marks))
                  AND (status IN ('written','released','recordPending') OR (status = 'failed' AND file_sha256 IS NOT NULL))
                ORDER BY released_at, id;
                """, binds)
            out += rows.compactMap { r in
                guard let route = r.string(2), let status = r.string(3), let at = r.date(4) else { return nil }
                let digest = r.string(5).flatMap { $0.isEmpty ? nil : $0 }
                return ErasedExportRecord(fileName: r.string(0), path: r.string(1), route: route, status: status, releasedAt: at, sha256: digest)
            }
        }
        // A job result saved to a file (its own fixed export record: file name and digest, no folder).
        if tables.contains("job_result_exports") {
            let rows = try db.query("""
                SELECT file_name, exported_at, file_sha256 FROM job_result_exports WHERE case_id IN (\(marks)) ORDER BY exported_at, id;
                """, binds)
            out += rows.compactMap { r in
                guard let at = r.date(1) else { return nil }
                return ErasedExportRecord(fileName: r.string(0), path: nil, route: "job result file", status: "written", releasedAt: at, sha256: r.string(2))
            }
        }
        // A studio draft of the case exported (its export record: format and digest; the app does not know the file).
        if tables.contains("studio_record_exports"), tables.contains("studio_records") {
            let rows = try db.query("""
                SELECT x.format, x.exported_at, x.artifact_sha256 FROM studio_record_exports x JOIN studio_records s ON s.id = x.record_id
                WHERE s.case_id IN (\(marks)) ORDER BY x.exported_at, x.id;
                """, binds)
            out += rows.compactMap { r in
                guard let format = r.string(0), let at = r.date(1) else { return nil }
                return ErasedExportRecord(fileName: nil, path: nil, route: "studio \(format) export", status: "exported", releasedAt: at, sha256: r.string(2))
            }
        }
        return out.sorted { $0.releasedAt < $1.releasedAt }
    }

    /// The tables holding other cases' references to a case, each with its "still has wording" condition.
    nonisolated static let referenceTables: [(table: String, wording: String)] = [
        ("case_cross_references", "purpose <> ? OR withdrawn_at IS NULL OR coalesce(withdrawn_reason, '') <> ?"),
        ("case_history_sources", "purpose <> ? OR withdrawn_at IS NULL OR coalesce(withdrawn_reason, '') <> ?"),
        ("case_review_of", "purpose <> ? OR coalesce(ended_reason, ?) <> ?"),
    ]

    /// Other cases' cross-case references, history-set entries and review links pointing at the erased case lose their
    /// wording (replaced with `erasedCaseReferenceText`); references and history entries are withdrawn, the review link
    /// stays (the review's own export names "a case no longer on this Mac (erased)"). Their review findings are kept and
    /// counted. Runs while `ledger_case_erase` holds the case (v191 lets the reference guard stand aside for that only).
    static func blankReferences(_ db: isolated Database, toErasedCase caseID: UUID, tables: Set<String>,
                                at date: Date) throws -> (blanked: Int, findingsKept: Int) {
        let label = SQLValue.text(erasedCaseReferenceText)
        let id = SQLValue.uuid(caseID)
        let by = SQLValue.text("Erasure")
        var blanked = 0
        var findings = 0
        if tables.contains("case_cross_references"), tables.contains("case_review_findings") {
            findings = try count(db, """
                SELECT COUNT(*) FROM case_review_findings WHERE reference_id IN
                  (SELECT id FROM case_cross_references WHERE upper(origin_case_id) = upper(?));
                """, [id])
        }
        for (table, wording) in referenceTables where tables.contains(table) {
            let filter = "upper(origin_case_id) = upper(?) AND (\(wording))"
            let binds: [SQLValue] = table == "case_review_of" ? [id, label, label, label] : [id, label, label]
            let n = try count(db, "SELECT COUNT(*) FROM \(table) WHERE \(filter);", binds)
            guard n > 0 else { continue }
            blanked += n
            if table == "case_review_of" {
                try db.exec("UPDATE case_review_of SET purpose = ?, ended_reason = CASE WHEN ended_reason IS NULL THEN NULL ELSE ? END WHERE \(filter);",
                            [label, label] + binds)
            } else {
                try db.exec("""
                    UPDATE \(table) SET purpose = ?, withdrawn_by = coalesce(withdrawn_by, ?), withdrawn_at = coalesce(withdrawn_at, ?),
                        withdrawn_reason = ? WHERE \(filter);
                    """, [label, by, .date(date), label] + binds)
            }
        }
        return (blanked, findings)
    }

    /// The references to the erased case still carrying wording (counted back inside the savepoint).
    static func referencesLeft(_ db: isolated Database, toErasedCase caseID: UUID, tables: Set<String>) throws -> [String] {
        let label = SQLValue.text(erasedCaseReferenceText)
        let id = SQLValue.uuid(caseID)
        var left: [String] = []
        for (table, wording) in referenceTables where tables.contains(table) {
            let binds: [SQLValue] = table == "case_review_of" ? [id, label, label, label] : [id, label, label]
            if try count(db, "SELECT COUNT(*) FROM \(table) WHERE upper(origin_case_id) = upper(?) AND (\(wording));", binds) > 0 { left.append(table) }
        }
        return left
    }

    // MARK: - The outbound record (LB1)

    /// The start of the line that replaces an erased case's text in the outbound record.
    nonisolated static let erasedOutboundPrefix = "[Erased with case "

    nonisolated static func caseMarker(_ caseID: UUID) -> String { OnlineCloudProvider.caseMarker(caseID) }

    /// The line kept in place of the text (no content): which case, which erasure, when.
    nonisolated static func erasedOutboundText(caseID: UUID, erasureID: UUID, at date: Date) -> String {
        "\(erasedOutboundPrefix)\(caseID.uuidString) (erasure \(erasureID.uuidString), \(ISO8601DateFormatter().string(from: date))): the text sent was removed. The time, destination, size and SHA-256 of what was sent are kept.]"
    }

    /// Replace the text of every outbound entry of this case: entries carrying its marker (whole-case
    /// reads, their references, and sends whose passages were cleared for the case) and the full copies
    /// of the case texts its references point to. Returns how many entries lost their text.
    static func eraseOutboundText(_ db: isolated Database, caseID: UUID, erasureID: UUID, at date: Date) throws -> Int {
        let marker = caseMarker(caseID)
        var digests = Set<String>()
        let digest = try NSRegularExpression(pattern: #"case text (?:SHA-256 )?([0-9a-f]{64})"#)
        for row in try db.query("SELECT detail, payload_text FROM outbound_log WHERE instr(detail, ?) > 0 OR instr(payload_text, ?) > 0;",
                                [.text(marker), .text(marker)]) {
            for text in [row.string(0), row.string(1)].compactMap({ $0 }) {
                let ns = text as NSString
                for m in digest.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                    digests.insert(ns.substring(with: m.range(at: 1)))
                }
            }
        }
        var conditions = ["instr(detail, ?) > 0", "instr(payload_text, ?) > 0"]
        var binds: [SQLValue] = [.text(marker), .text(marker)]
        for d in digests.sorted() {
            conditions.append("instr(detail, ?) > 0")
            binds.append(.text(OnlineCloudProvider.caseTextFullTag(d)))
        }
        let filter = "(\(conditions.joined(separator: " OR "))) AND payload_text NOT LIKE ?"
        binds.append(.text(erasedOutboundPrefix + "%"))
        let n = try count(db, "SELECT COUNT(*) FROM outbound_log WHERE \(filter);", binds)
        if n > 0 {
            try db.exec("UPDATE outbound_log SET payload_text = ? WHERE \(filter);",
                        [.text(erasedOutboundText(caseID: caseID, erasureID: erasureID, at: date))] + binds)
        }
        return n
    }

    // MARK: - Person

    /// Erase one person's derived record: the canonical entity (and the entities merged into it),
    /// its aliases, mentions, links, communities, workspace and case subject rows, and the field facts
    /// whose value is the name. Original documents are not edited; those that still name the person
    /// are counted so the person can erase or redact them.
    public func erasePerson(entityID: UUID, reason: String, legalBasis: String?, actor: String,
                            at date: Date = Date()) async throws -> CaseErasureReport {
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseErasureError.blankActor }
        guard !why.isEmpty else { throw CaseErasureError.blankReason }
        guard let name = try await database.query("SELECT value FROM entities WHERE id = ?;", [.uuid(entityID)]).first?.string(0) else {
            throw CaseErasureError.entityNotFound
        }
        let erasureID = UUID()
        do {
            return try await database.withSavepoint("person_erase_\(erasureID.uuidString.prefix(8))") { db in
                try Self.erasePerson(db, entityID: entityID, name: name, reason: why, legalBasis: legalBasis, actor: who, at: date, erasureID: erasureID)
            }
        } catch let r as Refused {
            return .refusal(r.why)
        } catch {
            KalsmritikoshLog.app.error("Person erasure rolled back: \(error.localizedDescription, privacy: .public)")
            return .refusal("Not erased: \(error.localizedDescription). Nothing was deleted.")
        }
    }

    static func erasePerson(_ db: isolated Database, entityID: UUID, name: String, reason: String, legalBasis: String?,
                            actor: String, at date: Date, erasureID: UUID) throws -> CaseErasureReport {
        // S9 (SEC-08) — this erasure's generation (the person by a hash of their id, never the name); see eraseCase.
        try ErasureGenerations.begin(db, kind: "person", scopeHash: ErasureGenerations.scopeHash(entityID), erasureID: erasureID, at: date)
        // Deep dive 2 (#3) — every entity merged into this one, along a chain (C → B → A), bounded at 8 levels as
        // `EntitiesRepository.resolveCanonical` is.
        let merged = try db.query("""
            WITH RECURSIVE chain(id, depth) AS (
                SELECT id, 1 FROM entities WHERE merged_into = ?
                UNION
                SELECT e.id, c.depth + 1 FROM entities e JOIN chain c ON e.merged_into = c.id WHERE c.depth < \(mergeChainLimit)
            ) SELECT DISTINCT id FROM chain WHERE id <> ?;
            """, [.uuid(entityID), .uuid(entityID)]).compactMap { $0.string(0) }
        let ids = [entityID.uuidString] + merged
        let marks = ids.map { _ in "?" }.joined(separator: ",")
        let binds = ids.map { SQLValue.text($0) }
        let held: Int
        do {
            // A4 — the person's documents (by object, file and version) and the cases they are a subject of.
            let objects = try db.query("SELECT DISTINCT source_object_id FROM entity_mentions WHERE entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
            var targets = objects
            if !objects.isEmpty {
                let om = objects.map { _ in "?" }.joined(separator: ",")
                let ob = objects.map { SQLValue.text($0) }
                let files = try db.query("SELECT DISTINCT file_id FROM knowledge_objects WHERE id IN (\(om));", ob).compactMap { $0.string(0) }
                targets += files
                if !files.isEmpty {
                    let fm = files.map { _ in "?" }.joined(separator: ",")
                    targets += try db.query("SELECT id FROM source_versions WHERE logical_source_id IN (\(fm));", files.map { .text($0) }).compactMap { $0.string(0) }
                }
            }
            targets += try db.query("SELECT DISTINCT case_id FROM investigation_subjects WHERE canonical_entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
            targets += try db.query("SELECT DISTINCT case_id FROM case_people WHERE entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
            held = try heldCount(db, targets: targets, logical: [])
        } catch { throw Refused(why: "Not erased: the legal-hold check could not be read (\(error.localizedDescription)). Nothing was deleted.") }
        if held > 0 { throw Refused(why: "Not erased: a document naming this person, or a case they are part of, is under a legal hold. Nothing was deleted.") }

        // A3 — facts are erased only when they are provably this person's: linked by subject, or naming
        // them in documents where only this person (no same-name person) is mentioned. Anything else
        // carrying the name is kept and reported as ambiguous.
        let (theirFacts, ambiguous) = try personFacts(db, ids: ids, name: name)
        let tables = Set(try userTables(db))
        // SEC-07 — files and text already released from the cases this person is part of (they may name them): read
        // before the person's case rows go, listed for the person, never deleted.
        var theirCases = try db.query("SELECT DISTINCT case_id FROM investigation_subjects WHERE canonical_entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
        theirCases += try db.query("SELECT DISTINCT case_id FROM case_people WHERE entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
        let exports = try exportRecords(db, caseIDs: Array(Set(theirCases)), tables: tables)
        var counts: [String: Int] = [:]
        // LS19 — the words that name the person in free text: their name and every alias (read before the
        // aliases go below). Matched with `names(_:_:)`: case- and diacritic-insensitive in any script, so
        // "Zoë Müller" is found as "zoe muller" or "ZOË MÜLLER" (SQLite's lower() folds ASCII only).
        let personIDs = try db.query("SELECT lower(id) FROM case_people WHERE entity_id IN (\(marks));", binds).compactMap { $0.string(0) }
        // Deep dive 2 (#1) — terms match as whole words (`names`), and an alias counts only from three characters (the full
        // name always counts): "ed", "al" or "ian" no longer match "created_at", "allegation" or "Brian". The full name and
        // the person's case-person ids reach every case; an alias — weaker evidence that it is this person — reaches only
        // the cases they are part of (`aliasScope`) in the history steps below.
        let fullName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let aliasTerms = Array(Set(try db.query("SELECT alias_normalized FROM entity_aliases WHERE entity_id IN (\(marks));", binds)
            .compactMap { $0.string(0)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= minimumAliasLength && $0.compare(fullName, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame })).sorted()
        let strongTerms = fullName.isEmpty ? [] : [fullName]
        let nameTerms = Array(Set(strongTerms + aliasTerms)).sorted()
        let historyStrong = Array(Set(strongTerms + personIDs)).sorted()
        let caseList = Array(Set(theirCases.map { $0.uppercased() })).sorted()
        let aliasScope = caseList.isEmpty ? nil : "upper(case_id) IN (\(caseList.map(sqlLiteral).joined(separator: ",")))"
        /// The ids of `table`'s rows naming the person: by the strong terms anywhere, by an alias only in their cases.
        func naming(_ table: String, _ cols: [String], where filter: String?, strong: [String]) throws -> [String] {
            var found = Set(try matchingIDs(db, table: table, columns: cols, where: filter, terms: strong))
            if let aliasScope, !aliasTerms.isEmpty {
                let scoped = filter.map { "(\($0)) AND \(aliasScope)" } ?? aliasScope
                found.formUnion(try matchingIDs(db, table: table, columns: cols, where: scoped, terms: aliasTerms))
            }
            return found.sorted()
        }
        // v173 — the case history: recorded map states that name the person (by name, alias or case-person row, in
        // their content or their milestone name) keep a stub marked erased and lose their content and their name;
        // before/after copies of their case-person rows or naming them go. The guards on both stand aside for this
        // act only (ledger_person_erase, removed again below).
        if tables.contains("ledger_person_erase") {
            try db.exec("INSERT INTO ledger_person_erase (erasure_id) VALUES (?);", [.uuid(erasureID)])
            if tables.contains("case_checkpoints") {
                let ids = try naming("case_checkpoints", ["name", "payload_json", "manifest_json"], where: "erased_at IS NULL", strong: historyStrong)
                for chunk in chunked(ids) {
                    try db.exec("""
                        UPDATE case_checkpoints SET payload_json = '{}', manifest_json = '{}', content_digest = 'erased',
                            name = CASE WHEN name IS NULL THEN NULL ELSE ? END, erased_at = ?, erased_reason = ?
                        WHERE erased_at IS NULL AND id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));
                        """, [.text(erasedCheckpointName), .date(date), .text("person erasure \(erasureID.uuidString)")] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_checkpoints (content cleared)"] = ids.count }
            }
            if tables.contains("case_record_revisions") {
                var ids = Set(try naming("case_record_revisions", ["before_json", "after_json"], where: nil, strong: historyStrong))
                if !personIDs.isEmpty {
                    ids.formUnion(try db.query("SELECT id FROM case_record_revisions WHERE record_kind = 'person' AND record_id IN (\(personIDs.map { _ in "?" }.joined(separator: ",")));",
                                               personIDs.map { .text($0) }).compactMap { $0.string(0) })
                }
                for chunk in chunked(ids.sorted()) {
                    try db.exec("DELETE FROM case_record_revisions WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));", chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_record_revisions"] = ids.count }
            }
            // v234 (CS2) — a professional-context reason that names the person is cleared (the revision, its context and the
            // reason's SHA-256 — which the seal uses — stay; only this marker lets the reason change).
            if tables.contains("case_context_revisions") {
                let ids = try naming("case_context_revisions", ["reason"], where: "reason_erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE case_context_revisions SET reason = '', reason_erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_context_revisions (reason cleared)"] = ids.count }
            }
            // v235 (CS4) — a procedure record (a party name as given, an enquiry's question, a reason) or a date's words that
            // name the person are cleared; the record, its kind, pack and time stay (only this marker lets the words change).
            if tables.contains("case_procedure_records") {
                let ids = try naming("case_procedure_records", ["fields_json", "reason"], where: "erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE case_procedure_records SET fields_json = '{}', reason = CASE WHEN reason IS NULL THEN NULL ELSE '' END, erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_procedure_records (words cleared)"] = ids.count }
            }
            if tables.contains("case_procedure_dates") {
                let ids = try naming("case_procedure_dates", ["date_text", "source_ref", "basis", "reason", "authority"], where: "erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("""
                        UPDATE case_procedure_dates SET date_text = NULL, source_ref = CASE WHEN source_ref IS NULL THEN NULL ELSE '(erased)' END,
                            basis = CASE WHEN basis IS NULL THEN NULL ELSE '(erased)' END, reason = CASE WHEN reason IS NULL THEN NULL ELSE '(erased)' END,
                            authority = NULL, erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));
                        """, [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_procedure_dates (words cleared)"] = ids.count }
            }
            // v236 (iOS C03) — a disclosure's recipient or purpose that names the person is cleared; the issue, its state,
            // items, digests and time stay (their SHA-256, which the seal uses, too).
            if tables.contains("case_disclosure_events") {
                let ids = try naming("case_disclosure_events", ["recipient", "purpose"], where: "words_erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE case_disclosure_events SET recipient = '(erased)', purpose = '(erased)', words_erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["case_disclosure_events (recipient and purpose cleared)"] = ids.count }
            }
            // v237 (evidence reading W2) — a transcription that names the person loses its text (its SHA-256 stays, so an
            // approval of it no longer resolves: the resolver re-checks the digest); a decision's reason naming them is
            // cleared. Machine readings carry no case: the strong terms only, like the AI page readings.
            if tables.contains("transcription_revisions") {
                // v238 (W7): the reviewer's region marks hold words of the page too — cleared with the text.
                let ids = try naming("transcription_revisions", ["text", "regions_json"], where: "text_erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE transcription_revisions SET text = '', regions_json = '[]', text_erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["transcription_revisions (text cleared)"] = ids.count }
            }
            if tables.contains("transcription_decisions") {
                let ids = try naming("transcription_decisions", ["reason"], where: "reason_erased_at IS NULL", strong: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE transcription_decisions SET reason = '(erased)', reason_erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["transcription_decisions (reason cleared)"] = ids.count }
            }
            if tables.contains("transcription_raw_readings") {
                let ids = try matchingIDs(db, table: "transcription_raw_readings", columns: ["text"], where: "text_erased_at IS NULL", terms: strongTerms)
                for chunk in chunked(ids) {
                    try db.exec("UPDATE transcription_raw_readings SET text = '', text_erased_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                                [.date(date)] + chunk.map { .text($0) })
                }
                if !ids.isEmpty { counts["transcription_raw_readings (text cleared)"] = ids.count }
            }
            try db.exec("DELETE FROM ledger_person_erase WHERE erasure_id = ?;", [.uuid(erasureID)])
        }
        // v171 / v172 — saved map views whose name or filters (the person's search words) name the person, and saved
        // case searches whose name, words or saved results name them, go whole (a view or a search is the person's
        // own working aid, not evidence; nothing else refers to it).
        for (table, cols) in [("case_map_views", ["name", "filters_json"]), ("case_saved_searches", ["name", "query_text", "result_json"])]
        where tables.contains(table) && !nameTerms.isEmpty {
            let ids = try naming(table, cols, where: nil, strong: strongTerms)
            for chunk in chunked(ids) {
                try db.exec("DELETE FROM \"\(table)\" WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));", chunk.map { .text($0) })
            }
            if !ids.isEmpty { counts[table, default: 0] += ids.count }
        }
        // v171 — the case map's positions and links that point at the person's case-person rows go first
        // (map identities keep record ids lower-case).
        let personRows = "SELECT lower(id) FROM case_people WHERE entity_id IN (\(marks))"
        var steps: [(String, String, [SQLValue])] = [
            // v176 — and every position inside a frame anchored on one of those rows (frame_key "person:<id>").
            ("case_map_layout", "(record_kind = 'person' AND record_id IN (\(personRows))) OR frame_key IN (SELECT 'person:' || lower(id) FROM case_people WHERE entity_id IN (\(marks)))", binds + binds),
            ("case_map_links", "(from_kind = 'person' AND from_id IN (\(personRows))) OR (to_kind = 'person' AND to_id IN (\(personRows)))", binds + binds),
            // v177 — branch placements whose frame or member is one of those rows, and the actor ids that stand for them.
            ("case_frame_members", "(frame_kind = 'person' AND lower(frame_id) IN (\(personRows))) OR (member_kind = 'person' AND lower(member_id) IN (\(personRows)))", binds + binds),
            ("case_actors", "case_person_id IN (SELECT id FROM case_people WHERE entity_id IN (\(marks)))", binds),
            // v179 — identity decisions about those rows, brief set-asides of them, and briefing steps that point at them.
            ("case_person_identity_decisions", "person_a IN (\(personRows)) OR person_b IN (\(personRows))", binds + binds),
            ("case_brief_relevance", "record_kind = 'person' AND lower(record_id) IN (\(personRows))", binds),
            ("case_briefing_items", "record_kind = 'person' AND lower(record_id) IN (\(personRows))", binds),
            // v180 — uses of a report point in the person's branch.
            ("case_report_point_uses", "context_kind = 'person' AND lower(context_id) IN (\(personRows))", binds),
            // v181 — attributions that name one of those rows as the speaker, and typed times about them.
            ("case_assertion_attributions", "lower(case_person_id) IN (\(personRows))", binds),
            ("case_time_assertions", "record_kind = 'person' AND lower(record_id) IN (\(personRows))", binds),
            ("case_time_interpretations", "record_kind = 'person' AND lower(record_id) IN (\(personRows))", binds),
            // v182 — the person's roles, sourced profile attributes, location observations, same-person assessments and
            // profile restrictions.
            ("case_person_roles", "lower(case_person_id) IN (\(personRows))", binds),
            ("case_person_attributes", "lower(case_person_id) IN (\(personRows))", binds),
            ("case_person_locations", "lower(case_person_id) IN (\(personRows))", binds),
            ("case_person_match_assessments", "person_a IN (\(personRows)) OR person_b IN (\(personRows))", binds + binds),
            ("case_person_restrictions", "lower(case_person_id) IN (\(personRows))", binds),
            // v183 — account holder / owner / controller assertions that name one of those rows.
            ("case_money_ownership", "lower(holder_person_id) IN (\(personRows))", binds),
            ("case_contacts", "person_id IN (SELECT id FROM case_people WHERE entity_id IN (\(marks)))", binds),
            ("case_people", "entity_id IN (\(marks))", binds),
            ("investigation_subjects", "canonical_entity_id IN (\(marks))", binds),
        ]
        for (t, c) in [("entity_aliases", "entity_id"), ("entity_mentions", "entity_id"), ("event_entities", "entity_id"),
                       ("entity_communities", "entity_id"), ("workspace_entities", "entity_id"), ("workspace_derived_entities", "entity_id"),
                       ("email_participant_occurrences", "entity_id"), ("claim_evidence", "entity_id")] {
            steps.append((t, "\(c) IN (\(marks))", binds))
        }
        steps.append(("entity_cooccurrences", "entity_a IN (\(marks)) OR entity_b IN (\(marks))", binds + binds))
        if !theirFacts.isEmpty {
            steps.append(("generic_facts", "id IN (\(theirFacts.map { _ in "?" }.joined(separator: ",")))", theirFacts.map { .text($0) }))
        }
        steps.append(("entities", "id IN (\(marks))", binds))
        // v229 — dismissals of automatic map lines that end at one of the person's case rows (map keys "person:<id>"): the
        // append-only guard stands aside only while this erasure's marker is held, so the marker is set around this one delete.
        if tables.contains("case_map_link_dismissals"), tables.contains("ledger_person_erase") {
            let rows = "SELECT 'person:' || lower(id) FROM case_people WHERE entity_id IN (\(marks))"
            let w = "from_key IN (\(rows)) OR to_key IN (\(rows))"
            let n = try count(db, "SELECT COUNT(*) FROM case_map_link_dismissals WHERE \(w);", binds + binds)
            if n > 0 {
                let marker = UUID()
                try db.exec("INSERT INTO ledger_person_erase (erasure_id) VALUES (?);", [.uuid(marker)])
                try db.exec("DELETE FROM case_map_link_dismissals WHERE \(w);", binds + binds)
                try db.exec("DELETE FROM ledger_person_erase WHERE erasure_id = ?;", [.uuid(marker)])
                counts["case_map_link_dismissals", default: 0] += n
            }
        }
        // v231 (map history) — the layout log of the person's own cards (and of every card inside a frame anchored on one of
        // their rows) goes with their places in case_map_layout; the log's guard stands aside only while this marker is held.
        if tables.contains("case_map_layout_events"), tables.contains("ledger_person_erase") {
            let w = "(record_kind = 'person' AND lower(record_id) IN (\(personRows))) OR frame_key IN (SELECT 'person:' || lower(id) FROM case_people WHERE entity_id IN (\(marks)))"
            let n = try count(db, "SELECT COUNT(*) FROM case_map_layout_events WHERE \(w);", binds + binds)
            if n > 0 {
                let marker = UUID()
                try db.exec("INSERT INTO ledger_person_erase (erasure_id) VALUES (?);", [.uuid(marker)])
                try db.exec("DELETE FROM case_map_layout_events WHERE \(w);", binds + binds)
                try db.exec("DELETE FROM ledger_person_erase WHERE erasure_id = ?;", [.uuid(marker)])
                counts["case_map_layout_events", default: 0] += n
            }
        }
        for (t, w, b) in steps where tables.contains(t) {
            let n = try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(w);", b)
            try db.exec("DELETE FROM \"\(t)\" WHERE \(w);", b)
            if n > 0 { counts[t, default: 0] += n }
        }
        if try count(db, "SELECT COUNT(*) FROM entities WHERE id IN (\(marks));", binds) > 0 {
            throw Refused(why: "Not erased: the person's record could not be removed. Nothing was deleted.")
        }
        // Unified path SEARCH-17 / AI-37 / AI-39 (owner 2026-11-22, round 2) — not tested yet. The reference shelf (full name
        // only: the shelf belongs to no case), the kept AI suggestions and the background batch reads' name mapping and reply.
        let why = "person erasure \(erasureID.uuidString)"
        let shelf = try scrubReferenceShelf(db, tables: tables, terms: strongTerms, why: "Removed by a \(why): it named the erased person.")
        if shelf > 0 { counts["reference shelf documents (passages removed)"] = shelf }
        let ai = try scrubAICaches(db, tables: tables, strong: strongTerms, aliases: aliasTerms, caseScope: aliasScope, why: why, at: date)
        if ai.suggestions > 0 { counts["case_briefing_ai_suggestions"] = ai.suggestions }
        if ai.batches > 0 { counts["ai_batch_jobs (mapping and reply removed)"] = ai.batches }
        if ai.parts > 0 { counts["case_ai_part_replies"] = ai.parts }   // Speed PERF-22 (owner 2026-11-23) — not tested yet.
        if ai.records > 0 { counts["case_ai_records"] = ai.records }   // AI split AI-44 (owner 2026-11-23).
        // ALCOA ALC-14 — the kept AI replies and tool steps that name the person.
        let exchanges = try scrubRunExchanges(db, tables: tables, strong: strongTerms, aliases: aliasTerms, caseScope: aliasScope)
        if exchanges > 0 { counts["case_ai_run_exchanges"] = exchanges }
        let refused = try scrubRejectedWrites(db, tables: tables, strong: strongTerms, aliases: aliasTerms, caseScope: aliasScope)
        if refused > 0 { counts["case_ai_rejected_writes"] = refused }
        // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: kept results (OCR text, typed fields, AI replies) naming them.
        let keptNaming = try scrubContentCacheNaming(db, tables: tables, strong: strongTerms, aliases: aliasTerms, caseScope: aliasScope)
        if keptNaming > 0 { counts["content_result_cache"] = keptNaming }
        // Owner decision 2026-11-30 — the AI's readings of page images (v224) that name the person, like the kept OCR text.
        let pagesNaming = try scrubPageReadingsNaming(db, tables: tables, strong: strongTerms)
        if pagesNaming > 0 { counts["ai_page_readings"] = pagesNaming }
        // LS23 — the documents and other free text that still name them are counted with the same Unicode
        // matcher (case-, diacritic- and width-insensitive), read a page at a time. No SQL prefilter: lower()/LIKE
        // fold ASCII only and would miss "zoe muller" for "Zoë Müller".
        let naming = try matchingCount(db, table: "knowledge_objects", columns: ["content"], where: nil, terms: [name])
        let subject = StudioRecordRepository.sha256(Data(name.lowercased().utf8))
        // S18 (SEC-07) — the sync side tables keep no value of a removed row, nor any value naming the person.
        let syncScrubbed = try scrubSyncSideTables(db, tables: tables, terms: nameTerms)
        if syncScrubbed > 0 { counts["sync side tables", default: 0] += syncScrubbed }
        try ErasureGenerations.finish(db, erasureID: erasureID)
        let tombstones = try AuditChainTombstones.seal(db, erasureID: erasureID, at: date)   // ALCOA fix (as for a case)
        try record(db, id: erasureID, scope: "person", caseID: nil, subject: subject, reason: reason, legalBasis: legalBasis,
                   counts: counts, erased: 0, kept: 0, actor: actor, at: date, sealTombstones: tombstones)
        var report = CaseErasureReport(erasureID: erasureID, refused: nil, rowsErased: counts, sourcesErased: 0, sourcesKeptShared: 0,
                                       sourcesKeptInLibrary: 0, documentsStillNaming: naming, vaultAddresses: [])
        report.ambiguousFactsKept = ambiguous
        report.exportsOutside = exports
        // A5 — the complete inventory of what still names them.
        // Deep-dive fix (2026-12-02): the second AI checks (v223 — their summary and decided answer) are listed too.
        for (kind, table, columns) in [("studio drafts", "studio_records", ["payload_json"]), ("saved answers", "answers", ["body"]),
                                       ("topics", "memory_objects", ["narrative"]), ("conversation turns", "conversation_turns", ["body"]),
                                       ("second AI checks", "answer_checks", ["summary", "decided_body"])]
        where tables.contains(table) {
            do {
                let n = try matchingCount(db, table: table, columns: columns, where: nil, terms: [name])
                if n > 0 { report.stillNamedIn[kind] = n }
            } catch {
                KalsmritikoshLog.app.error("Person erasure: the \(table, privacy: .public) inventory could not be read: \(error.localizedDescription, privacy: .public)")
            }
        }
        if ambiguous > 0 { report.stillNamedIn["facts kept as ambiguous"] = ambiguous }
        // LS19 — free text the erasure keeps by design and reports: the reasons on map links between other
        // records (a link is withdrawn with a reason, never edited), and the names of recorded states already
        // erased before (a stub is never edited again).
        for (kind, table, cols, filter) in [("case map link reasons", "case_map_links", ["rationale", "withdrawn_reason", "quote", "label"], nil as String?),
                                            // v229 — reasons given for dismissing an automatic line, and the line's words.
                                            ("dismissed automatic lines", "case_map_link_dismissals", ["reason", "described"], nil),
                                            ("erased recorded-state names", "case_checkpoints", ["name"], "erased_at IS NOT NULL"),
                                            // LS25 — derived contradictions quote both documents; a rescan rebuilds them.
                                            ("contradiction quotes", "contradictions", ["claim_a", "claim_b", "description"], nil),
                                            // v176 — case records the investigator made from reports: kept (a point is a case
                                            // record, like a chronology entry) and listed so the person can decide on each.
                                            ("report points", "case_report_points", ["statement", "quote", "locator_note"], nil),
                                            ("report qualifications", "case_report_qualifications", ["text", "quote"], nil),
                                            ("supplied reports", "case_reports", ["title", "producer", "author", "examined_material"], nil),
                                            // v177 — the purpose written on a branch placement, and actor names (who did the work).
                                            ("branch placement purposes", "case_frame_members", ["purpose", "withdrawn_reason"], nil),
                                            ("case actor names", "case_actors", ["display_name"], nil),
                                            // v178 — who supplied, entered or claims to have written an intake item, its label
                                            // and provenance. Kept (a record of what was received) and listed for the person.
                                            // v179 — the investigator's own briefs and briefings (a frozen briefing keeps the
                                            // titles and states of its steps as they were). Kept and listed for the person.
                                            ("case briefs", "case_briefs", ["purpose", "position", "unresolved", "alternatives", "next_work"], nil),
                                            ("briefings", "case_briefings", ["title", "purpose", "frozen_json"], nil),
                                            ("briefing notes", "case_briefing_items", ["note"], nil),
                                            ("identity decision reasons", "case_person_identity_decisions", ["rationale", "withdrawn_reason"], nil),
                                            // v180 — report sections, suggested points (their quoted words), point-use notes and
                                            // supplied specialist items. Kept and listed for the person.
                                            ("report sections", "case_report_sections", ["heading", "locator_note"], nil),
                                            ("suggested points", "case_report_point_proposals", ["quote", "statement", "decision_note"], nil),
                                            ("point uses", "case_report_point_uses", ["note"], nil),
                                            ("supplied report items", "case_report_artifacts", ["label", "description", "supplied_by", "locator"], nil),
                                            // v181 — attributed statements (speaker named as text), time wordings, contradiction
                                            // follow-ups (both accounts as quoted), proposal decisions and decision inputs. Kept and
                                            // listed for the person.
                                            ("attributed statements", "case_assertion_attributions", ["quote", "claim", "speaker", "reported_from", "basis_detail"], nil),
                                            ("time wordings", "case_time_assertions", ["original_text", "relative_text", "asserted_by"], nil),
                                            ("contradiction follow-ups", "case_conflict_followups", ["question", "needed_result", "side_a_quote", "side_b_quote", "outcome_note"], nil),
                                            ("proposal decisions", "case_proposal_decisions", ["content_text", "reason"], nil),
                                            ("decision inputs", "case_decision_inputs", ["rationale", "inputs_json", "alternatives_json", "contrary_json"], nil),
                                            // v182 — interview questions and responses (an interview record; kept and listed),
                                            // late contributions and impact paths naming the person.
                                            ("interview questions and responses", "case_interview_items", ["question", "response", "correction_reason"], nil),
                                            ("late contributions", "case_late_contributions", ["description", "contributed_by", "decision_reason"], nil),
                                            ("impact paths", "case_impact_notifications", ["path_text"], nil),
                                            // v183 — money records and account assertions naming the person as text, the review's
                                            // findings and cross-case reference purposes. Kept and listed for the person.
                                            ("money records", "case_money_records", ["payer_name", "payee_name", "description", "quote", "dispute_note", "amend_reason"], nil),
                                            ("account relations", "case_money_ownership", ["holder_name", "via_text", "quote", "supplied_by"], nil),
                                            // v228 — who approved a payment or a decision (kept and listed for the person).
                                            ("approvals", "case_approvals", ["subject", "approver", "approver_role", "quote", "withdraw_reason"], nil),
                                            ("review findings", "case_review_findings", ["finding_text"], nil),
                                            ("cross-case references", "case_cross_references", ["purpose"], nil),
                                            ("intake records", "case_intake_items", ["label", "provenance", "supplied_by", "entered_by", "claimed_author", "captured_text"], nil)]
        where tables.contains(table) && !nameTerms.isEmpty {
            do {
                let n = try matchingIDs(db, table: table, columns: cols, where: filter, terms: nameTerms).count
                if n > 0 { report.stillNamedIn[kind] = n }
            } catch {
                KalsmritikoshLog.app.error("Person erasure: the \(table, privacy: .public) inventory could not be read: \(error.localizedDescription, privacy: .public)")
            }
        }
        return report
    }

    // MARK: - Unified path SEARCH-17 / AI-37 / AI-39 (owner 2026-11-22, round 2) — the reference shelf and the AI caches

    /// The line a shelf document's title becomes when an erasure removes what was read from it.
    nonisolated static let erasedShelfTitle = "Removed by an erasure"

    /// Unified path SEARCH-17 (owner 2026-11-22, round 2) — not tested yet. Reference-shelf documents whose title, path or
    /// passages name any of `terms` lose every passage (the FTS trigger removes them from the shelf's search index) and keep
    /// a content-free row (title replaced, status 'unreadable'), so the shelf reader's content-hash skip does not read them
    /// back in; a path that itself names the term goes whole. Returns the documents cleared.
    static func scrubReferenceShelf(_ db: isolated Database, tables: Set<String>, terms: [String], why: String) throws -> Int {
        let terms = terms.filter { !$0.isEmpty }
        guard !terms.isEmpty, tables.contains("reference_shelf_documents"), tables.contains("reference_shelf_passages") else { return 0 }
        var docs = Set(try matchingIDs(db, table: "reference_shelf_documents", columns: ["title", "path", "detail"],
                                       where: "title <> '\(erasedShelfTitle)'", terms: terms))
        var passageDocs = Set<String>()
        var after: Int64 = Int64.min
        while true {
            let rows = try db.query("SELECT rowid, document_id, coalesce(text, ''), coalesce(section, '') FROM reference_shelf_passages WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                    [.integer(after), .integer(Int64(namingPageSize))])
            for row in rows where names(row.string(2), terms) || names(row.string(3), terms) {
                if let d = row.string(1) { passageDocs.insert(d) }
            }
            guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
            after = last
        }
        docs.formUnion(passageDocs)
        guard !docs.isEmpty else { return 0 }
        for id in docs.sorted() {
            try db.exec("DELETE FROM reference_shelf_passages WHERE document_id = ?;", [.text(id)])
            let path = try db.query("SELECT path FROM reference_shelf_documents WHERE id = ?;", [.text(id)]).first?.string(0)
            if names(path, terms) {
                try db.exec("DELETE FROM reference_shelf_documents WHERE id = ?;", [.text(id)])
            } else {
                try db.exec("UPDATE reference_shelf_documents SET title = ?, status = 'unreadable', detail = ? WHERE id = ?;",
                            [.text(erasedShelfTitle), .text(why), .text(id)])
            }
        }
        return docs.count
    }

    /// Unified path AI-37 / AI-39 (owner 2026-11-22, round 2) — not tested yet. A person erasure clears the kept AI
    /// suggestions of a case whose text names the person (the row goes; the next AI-read answer asks again) and every
    /// background batch read whose saved name mapping (`mask_mapping_json`, real names) or kept reply names them: the mapping
    /// and the reply go, the job is marked 'abandoned' (never reused, no longer polled). `caseScope` limits alias matches to
    /// the person's cases, as the history steps do. Returns (suggestion rows, batch jobs) cleared.
    static func scrubAICaches(_ db: isolated Database, tables: Set<String>, strong: [String], aliases: [String],
                              caseScope: String?, why: String, at date: Date) throws -> (suggestions: Int, batches: Int, parts: Int, records: Int) {
        var suggestions = 0, batches = 0, parts = 0, records = 0
        if tables.contains("case_briefing_ai_suggestions") {
            var rowids: [Int64] = []
            var after: Int64 = Int64.min
            while true {
                let rows = try db.query("SELECT rowid, upper(case_id), body FROM case_briefing_ai_suggestions WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                        [.integer(after), .integer(Int64(namingPageSize))])
                for row in rows {
                    let inScope = caseScope.map { $0.contains("'\(row.string(1) ?? "")'") } ?? false
                    if names(row.string(2), strong) || (inScope && names(row.string(2), aliases)), let r = row.int(0) { rowids.append(r) }
                }
                guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
                after = last
            }
            for r in rowids { try db.exec("DELETE FROM case_briefing_ai_suggestions WHERE rowid = ?;", [.integer(r)]) }
            suggestions = rowids.count
        }
        if tables.contains("ai_batch_jobs") {
            let cols = ["mask_mapping_json", "result_text", "detail"]
            var ids = Set(try matchingIDs(db, table: "ai_batch_jobs", columns: cols, where: nil, terms: strong))
            if let caseScope, !aliases.isEmpty {
                ids.formUnion(try matchingIDs(db, table: "ai_batch_jobs", columns: cols, where: caseScope, terms: aliases))
            }
            for chunk in chunked(ids.sorted()) {
                try db.exec("""
                    UPDATE ai_batch_jobs SET mask_mapping_json = '{}', result_text = NULL, usage_json = NULL, state = 'abandoned',
                        detail = ?, updated_at = ? WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));
                    """, [.text(why), .date(date)] + chunk.map { .text($0) })
            }
            batches = ids.count
        }
        // Speed PERF-22 (owner 2026-11-23) — not tested yet. A kept part reply (v204) naming the person goes (the next read
        // of that part asks the AI again).
        if tables.contains("case_ai_part_replies") {
            var rowids: [Int64] = []
            var after: Int64 = Int64.min
            while true {
                let rows = try db.query("SELECT rowid, upper(case_id), reply_text FROM case_ai_part_replies WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                        [.integer(after), .integer(Int64(namingPageSize))])
                for row in rows {
                    let inScope = caseScope.map { $0.contains("'\(row.string(1) ?? "")'") } ?? false
                    if names(row.string(2), strong) || (inScope && names(row.string(2), aliases)), let r = row.int(0) { rowids.append(r) }
                }
                guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
                after = last
            }
            for r in rowids { try db.exec("DELETE FROM case_ai_part_replies WHERE rowid = ?;", [.integer(r)]) }
            parts = rowids.count
        }
        // AI split AI-44 (owner 2026-11-23). The AI's own case records (v209) that name the person — in the statement, the
        // names, the quotes or a hypothesis's quotes — go; the case picture reads those documents again on its next run.
        if tables.contains("case_ai_records") {
            var rowids: [Int64] = [], cases: [String: Set<String>] = [:]
            var after: Int64 = Int64.min
            while true {
                let rows = try db.query("""
                    SELECT rowid, upper(case_id), text, coalesce(from_name, '') || ' ' || coalesce(to_name, '') || ' ' || coalesce(role, ''),
                           coalesce(quote, '') || ' ' || coalesce(quote_b, ''), support_json, upper(coalesce(document_id, '')), upper(coalesce(document_b_id, ''))
                    FROM case_ai_records WHERE rowid > ? ORDER BY rowid LIMIT ?;
                    """, [.integer(after), .integer(Int64(namingPageSize))])
                for row in rows {
                    let inScope = caseScope.map { $0.contains("'\(row.string(1) ?? "")'") } ?? false
                    let fields = [row.string(2), row.string(3), row.string(4), row.string(5)]
                    if fields.contains(where: { names($0, strong) || (inScope && names($0, aliases)) }), let r = row.int(0) {
                        rowids.append(r)
                        let c = row.string(1) ?? ""
                        for d in [row.string(6), row.string(7)] where !(d ?? "").isEmpty { cases[c, default: []].insert(d ?? "") }
                    }
                }
                guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
                after = last
            }
            for r in rowids { try db.exec("DELETE FROM case_ai_records WHERE rowid = ?;", [.integer(r)]) }
            // ALCOA ALC-02 — the person's decisions on the removed records go with them (a correction's wording may name the
            // person). The append-only guard stands aside only while this erasure's marker row exists.
            if !rowids.isEmpty, tables.contains("case_ai_record_decisions"), tables.contains("ledger_person_erase") {
                let marker = UUID()
                try db.exec("INSERT INTO ledger_person_erase (erasure_id) VALUES (?);", [.uuid(marker)])
                try db.exec("""
                    DELETE FROM case_ai_record_decisions
                    WHERE NOT EXISTS (SELECT 1 FROM case_ai_records r WHERE upper(r.id) = upper(case_ai_record_decisions.record_id));
                    """, [])
                try db.exec("DELETE FROM ledger_person_erase WHERE erasure_id = ?;", [.uuid(marker)])
            }
            if tables.contains("case_ai_picture_documents") {
                for (c, docs) in cases {
                    for d in docs { try db.exec("DELETE FROM case_ai_picture_documents WHERE upper(case_id) = ? AND upper(document_id) = ?;", [.text(c), .text(d)]) }
                }
            }
            records = rowids.count
        }
        return (suggestions, batches, parts, records)
    }

    /// ALCOA ALC-14 — a person erasure removes every kept AI reply / tool step whose body names the person (the full name
    /// anywhere; an alias only within the person's cases). The append-only guard stands aside for its marker only.
    static func scrubRunExchanges(_ db: isolated Database, tables: Set<String>, strong: [String], aliases: [String], caseScope: String?) throws -> Int {
        try scrubNamingRows(db, table: "case_ai_run_exchanges", text: "body", tables: tables, strong: strong, aliases: aliases, caseScope: caseScope)
    }

    /// ALCOA ALC-18 — the refused AI writes (wording, quote, reason) that name the person.
    static func scrubRejectedWrites(_ db: isolated Database, tables: Set<String>, strong: [String], aliases: [String], caseScope: String?) throws -> Int {
        try scrubNamingRows(db, table: "case_ai_rejected_writes", text: "coalesce(text,'') || ' ' || coalesce(quote,'') || ' ' || reason",
                            tables: tables, strong: strong, aliases: aliases, caseScope: caseScope)
    }

    /// Rows of an append-only, case-bound table whose `text` expression names the person (strong names anywhere, aliases
    /// inside the person's cases), removed under the person-erasure marker. Read a page at a time.
    static func scrubNamingRows(_ db: isolated Database, table: String, text: String, tables: Set<String>, strong: [String], aliases: [String],
                                caseScope: String?) throws -> Int {
        guard tables.contains(table), tables.contains("ledger_person_erase") else { return 0 }
        var rowids: [Int64] = []
        var after: Int64 = Int64.min
        while true {
            let rows = try db.query("SELECT rowid, upper(case_id), \(text) FROM \(table) WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                    [.integer(after), .integer(Int64(namingPageSize))])
            for row in rows {
                let inScope = caseScope.map { $0.contains("'\(row.string(1) ?? "")'") } ?? false
                if names(row.string(2), strong) || (inScope && names(row.string(2), aliases)), let r = row.int(0) { rowids.append(r) }
            }
            guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
            after = last
        }
        guard !rowids.isEmpty else { return 0 }
        let marker = UUID()
        try db.exec("INSERT INTO ledger_person_erase (erasure_id) VALUES (?);", [.uuid(marker)])
        for r in rowids { try db.exec("DELETE FROM \(table) WHERE rowid = ?;", [.integer(r)]) }
        try db.exec("DELETE FROM ledger_person_erase WHERE erasure_id = ?;", [.uuid(marker)])
        return rowids.count
    }

    // MARK: - Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: the content-addressed result cache

    /// The results derived from (or reused by) the documents `logical` (their files or any of their source versions, through
    /// `content_result_origins`), and the kept vectors of their chunks' text (`embedding_cache`, every model: a vector keyed by
    /// text hash names no document, so it is found from the chunks before they go). Returns (results, vectors) removed.
    static func scrubContentCache(_ db: isolated Database, logical: [String], tables: Set<String>) throws -> (results: Int, vectors: Int) {
        guard !logical.isEmpty else { return (0, 0) }
        let lMarks = logical.map { _ in "?" }.joined(separator: ",")
        let lBinds = logical.map { SQLValue.text($0) }
        var results = 0, vectors = 0
        if tables.contains("content_result_cache"), tables.contains("content_result_origins") {
            let versions = try db.query("SELECT id FROM source_versions WHERE logical_source_id IN (\(lMarks));", lBinds).compactMap { $0.string(0) }
            let vJSON = sqlLiteral(try jsonList(versions))
            let derived = """
                EXISTS (SELECT 1 FROM content_result_origins o WHERE o.digest = content_result_cache.digest AND o.kind = content_result_cache.kind
                        AND (o.file_id IN (\(lMarks)) OR o.source_version_id IN (SELECT value FROM json_each(\(vJSON)))))
                """
            results = try count(db, "SELECT COUNT(*) FROM content_result_cache WHERE \(derived);", lBinds)
            if results > 0 { try db.exec("DELETE FROM content_result_cache WHERE \(derived);", lBinds) }
        }
        if tables.contains("embedding_cache"), tables.contains("chunks") {
            var hashes = Set<String>()
            var after: Int64 = Int64.min
            while true {
                let rows = try db.query("""
                    SELECT c.rowid, c.text, c.context_prefix FROM chunks c
                    WHERE c.object_id IN (SELECT id FROM knowledge_objects WHERE file_id IN (\(lMarks))) AND c.rowid > ?
                    ORDER BY c.rowid LIMIT ?;
                    """, lBinds + [.integer(after), .integer(Int64(namingPageSize))])
                for row in rows {
                    hashes.formUnion(EmbeddingCacheRepository.hashes(chunkText: row.string(1) ?? "", contextPrefix: row.string(2)))
                }
                guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
                after = last
            }
            for part in chunked(hashes.sorted()) {
                let json = sqlLiteral(try jsonList(part))
                vectors += try count(db, "SELECT COUNT(*) FROM embedding_cache WHERE text_hash IN (SELECT value FROM json_each(\(json)));", [])
                try db.exec("DELETE FROM embedding_cache WHERE text_hash IN (SELECT value FROM json_each(\(json)));", [])
            }
        }
        return (results, vectors)
    }

    /// A person erasure: every kept result whose text names the person (full name anywhere; an alias only in the person's
    /// cases, for a reply kept in a case) goes. Returns the entries removed.
    static func scrubContentCacheNaming(_ db: isolated Database, tables: Set<String>, strong: [String], aliases: [String],
                                        caseScope: String?) throws -> Int {
        guard tables.contains("content_result_cache") else { return 0 }
        var rowids: [Int64] = []
        var after: Int64 = Int64.min
        while true {
            let rows = try db.query("SELECT rowid, upper(case_id), payload FROM content_result_cache WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                    [.integer(after), .integer(Int64(namingPageSize))])
            for row in rows {
                let inScope = caseScope.map { $0.contains("'\(row.string(1) ?? "")'") } ?? false
                if names(row.string(2), strong) || (inScope && names(row.string(2), aliases)), let r = row.int(0) { rowids.append(r) }
            }
            guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
            after = last
        }
        for r in rowids { try db.exec("DELETE FROM content_result_cache WHERE rowid = ?;", [.integer(r)]) }
        return rowids.count
    }

    /// Owner decision 2026-11-30 — the AI page readings (v224) naming the person, read a page at a time with the same Unicode
    /// matcher (no SQL prefilter). They carry no case, so only the strong terms (the full name and its writings) apply.
    static func scrubPageReadingsNaming(_ db: isolated Database, tables: Set<String>, strong: [String]) throws -> Int {
        guard tables.contains("ai_page_readings") else { return 0 }
        var rowids: [Int64] = []
        var after: Int64 = Int64.min
        while true {
            let rows = try db.query("SELECT rowid, text FROM ai_page_readings WHERE rowid > ? ORDER BY rowid LIMIT ?;",
                                    [.integer(after), .integer(Int64(namingPageSize))])
            for row in rows where names(row.string(1), strong) { if let r = row.int(0) { rowids.append(r) } }
            guard rows.count == namingPageSize, let last = rows.last?.int(0) else { break }
            after = last
        }
        for r in rowids { try db.exec("DELETE FROM ai_page_readings WHERE rowid = ?;", [.integer(r)]) }
        return rowids.count
    }

    // MARK: - S18 (SEC-07) — the sync side tables

    /// Folder sync keeps, per synchronised row, the last value sent (`sync_field_clocks.synced_value`), conflicts with both
    /// values (`sync_conflicts`), rows waiting to be sent (`sync_dirty`) and incoming changes waiting for their document
    /// (`sync_pending.op_json`). A row an erasure removed (it has a tombstone) keeps its clock — so an older copy from
    /// another device still loses — but no value; its conflicts and its waiting mark go. With `terms` (a person erasure),
    /// any synced value, conflict or waiting change naming the person goes too. Returns the values cleared.
    static func scrubSyncSideTables(_ db: isolated Database, tables: Set<String>, terms: [String]) throws -> Int {
        var n = 0
        let gone = "EXISTS (SELECT 1 FROM erasure_tombstones t WHERE t.tbl = %@.tbl AND t.row_key = %@.row_key)"
        func goneIn(_ table: String) -> String { gone.replacingOccurrences(of: "%@", with: table) }
        if tables.contains("sync_field_clocks"), tables.contains("erasure_tombstones") {
            n += try count(db, "SELECT COUNT(*) FROM sync_field_clocks WHERE synced_value IS NOT NULL AND \(goneIn("sync_field_clocks"));", [])
            try db.exec("UPDATE sync_field_clocks SET synced_value = NULL WHERE synced_value IS NOT NULL AND \(goneIn("sync_field_clocks"));", [])
        }
        for table in ["sync_conflicts", "sync_dirty"] where tables.contains(table) && tables.contains("erasure_tombstones") {
            n += try count(db, "SELECT COUNT(*) FROM \(table) WHERE \(goneIn(table));", [])
            try db.exec("DELETE FROM \(table) WHERE \(goneIn(table));", [])
        }
        let terms = terms.filter { !$0.isEmpty }
        guard !terms.isEmpty else { return n }
        if tables.contains("sync_field_clocks") {
            for row in try db.query("SELECT rowid, synced_value FROM sync_field_clocks WHERE synced_value IS NOT NULL;", []) where names(row.string(1), terms) {
                try db.exec("UPDATE sync_field_clocks SET synced_value = NULL WHERE rowid = ?;", [.integer(row.int(0) ?? -1)])
                n += 1
            }
        }
        if tables.contains("sync_conflicts") {
            for row in try db.query("SELECT id, kept_value, other_value FROM sync_conflicts;", []) where names(row.string(1), terms) || names(row.string(2), terms) {
                try db.exec("DELETE FROM sync_conflicts WHERE id = ?;", [.text(row.string(0) ?? "")])
                n += 1
            }
        }
        if tables.contains("sync_pending") {
            for row in try db.query("SELECT id, op_json FROM sync_pending;", []) where names(row.string(1), terms) {
                try db.exec("DELETE FROM sync_pending WHERE id = ?;", [.text(row.string(0) ?? "")])
                n += 1
            }
        }
        return n
    }

    // MARK: - LS19 name matching (inside the savepoint)

    /// The label a recorded state's name is replaced with when a person erasure clears it.
    nonisolated static let erasedCheckpointName = "Recorded state (content erased)"

    /// Deep dive 2 (#1) — the shortest alias a person erasure matches (the full name is always matched).
    nonisolated static let minimumAliasLength = 3
    /// Deep dive 2 (#3) — how many merge steps a person erasure follows (as `EntitiesRepository.resolveCanonical`).
    nonisolated static let mergeChainLimit = 8

    /// Whether `text` contains any of `terms` as a whole word, ignoring case and diacritics in any script (so "zoe muller"
    /// and "ZOË MÜLLER" both name "Zoë Müller"); composed and decomposed forms compare equal. Deep dive 2 (#1): a term
    /// counts only where it is bounded by non-letters, so "ed" does not name "created_at" and "Al" does not name "allegation".
    nonisolated static func names(_ text: String?, _ terms: [String]) -> Bool {
        guard let text, !text.isEmpty else { return false }
        return terms.contains { !$0.isEmpty && containsWord(text, $0) }
    }

    /// Whether `term` occurs in `text` with no letter right before or right after it.
    nonisolated static func containsWord(_ text: String, _ term: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        var from = text.startIndex
        while from < text.endIndex, let r = text.range(of: term, options: options, range: from..<text.endIndex) {
            let startsWord = r.lowerBound == text.startIndex || !text[text.index(before: r.lowerBound)].isLetter
            let endsWord = r.upperBound == text.endIndex || !text[r.upperBound].isLetter
            if startsWord && endsWord { return true }
            from = text.index(after: r.lowerBound)
        }
        return false
    }

    /// The ids of `table`'s rows (optionally narrowed by `filter`) whose `columns` name any of `terms`.
    /// LN7 — rows are read a page at a time (keyset on rowid), so only the matching ids, not every row's
    /// text, are held in memory.
    static func matchingIDs(_ db: isolated Database, table: String, columns: [String], where filter: String?, terms: [String]) throws -> [String] {
        var ids: [String] = []
        try scanNaming(db, table: table, columns: columns, where: filter, terms: terms) { ids.append($0) }
        return ids
    }

    /// LS23 — how many of `table`'s rows (optionally narrowed by `filter`) have `columns` naming any of `terms`.
    static func matchingCount(_ db: isolated Database, table: String, columns: [String], where filter: String?, terms: [String]) throws -> Int {
        var n = 0
        try scanNaming(db, table: table, columns: columns, where: filter, terms: terms) { _ in n += 1 }
        return n
    }

    /// Rows read per page by `scanNaming` (bounded memory on a large ledger).
    nonisolated static let namingPageSize = 256

    /// Calls `found` with the id of every row whose `columns` name any of `terms`, reading `namingPageSize`
    /// rows at a time in rowid order.
    static func scanNaming(_ db: isolated Database, table: String, columns: [String], where filter: String?, terms: [String],
                           found: (String) -> Void) throws {
        let terms = terms.filter { !$0.isEmpty }
        guard !terms.isEmpty, !columns.isEmpty else { return }
        let cols = columns.map { "coalesce(\"\($0)\", '')" }.joined(separator: ", ")
        let narrowed = filter.map { " AND (\($0))" } ?? ""
        var after: Int64 = Int64.min
        while true {
            let rows = try db.query("SELECT rowid, id, \(cols) FROM \"\(table)\" WHERE rowid > ?\(narrowed) ORDER BY rowid LIMIT ?;",
                                    [.integer(after), .integer(Int64(namingPageSize))])
            for row in rows {
                guard let id = row.string(1) else { continue }
                if (2...(columns.count + 1)).contains(where: { names(row.string($0), terms) }) { found(id) }
            }
            guard rows.count == namingPageSize, let last = rows.last?.int(0) else { return }
            after = last
        }
    }

    /// A JSON array of `ids` (bound or inlined for `json_each`, so a long id list needs one parameter, not one each).
    nonisolated static func jsonList(_ ids: [String]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: ids), as: UTF8.self)
    }

    /// `text` as an SQL string literal (single quotes doubled).
    nonisolated static func sqlLiteral(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "''") + "'"
    }

    nonisolated static func chunked(_ ids: [String], size: Int = 400) -> [[String]] {
        stride(from: 0, to: ids.count, by: size).map { Array(ids[$0..<min($0 + size, ids.count)]) }
    }

    // MARK: - Helpers (inside the savepoint)

    static func userTables(_ db: isolated Database) throws -> [String] {
        // S16 (SEC-07) — `_` is a LIKE wildcard: unescaped, '%_fts%' also skipped any table whose name merely contains "fts"
        // after its first letter (a "…drafts…" or "…shifts…" table would have escaped the erasure and its count-back).
        try db.query("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite\\_%' ESCAPE '\\' AND name NOT LIKE '%\\_fts%' ESCAPE '\\';", [])
            .compactMap { $0.string(0) }
    }

    static func columns(_ db: isolated Database, _ table: String) throws -> [String] {
        try db.query("PRAGMA table_info(\"\(table)\");", []).compactMap { $0.string(1) }
    }

    static func count(_ db: isolated Database, _ sql: String, _ binds: [SQLValue]) throws -> Int {
        Int(try db.query(sql, binds).first?.int(0) ?? 0)
    }

    /// Active hold items on any of `targets` (ids of cases, drafts, source versions, files or knowledge
    /// objects), or on a knowledge object of the `logical` files.
    static func heldCount(_ db: isolated Database, targets: [String], logical: [String]) throws -> Int {
        let all = Array(Set(targets + targets.map { $0.uppercased() } + targets.map { $0.lowercased() }))
        var clauses: [String] = []
        var binds: [SQLValue] = []
        if !all.isEmpty { clauses.append("i.object_id IN (\(all.map { _ in "?" }.joined(separator: ",")))"); binds += all.map { .text($0) } }
        if !logical.isEmpty {
            clauses.append("i.object_id IN (SELECT id FROM knowledge_objects WHERE file_id IN (\(logical.map { _ in "?" }.joined(separator: ","))))")
            binds += logical.map { .text($0) }
        }
        guard !clauses.isEmpty else { return 0 }
        return try count(db, """
            SELECT COUNT(*) FROM legal_hold_items i JOIN legal_holds h ON h.id = i.hold_id
            WHERE h.released_at IS NULL AND i.removed_at IS NULL AND (\(clauses.joined(separator: " OR ")));
            """, binds)
    }

    /// A3 — the ids of the name-carrying facts that are provably this person's, and how many others
    /// carry the name but are kept (a same-name person is mentioned in their documents, or their source
    /// cannot be resolved).
    static func personFacts(_ db: isolated Database, ids: [String], name: String) throws -> ([String], Int) {
        let marks = ids.map { _ in "?" }.joined(separator: ",")
        let binds = ids.map { SQLValue.text($0) }
        var theirs = try db.query("SELECT id FROM generic_facts WHERE subject_id IN (\(marks));", binds).compactMap { $0.string(0) }
        let mine = Set(try db.query("SELECT DISTINCT source_object_id FROM entity_mentions WHERE entity_id IN (\(marks));", binds).compactMap { $0.string(0) })
        // Documents where another person with the same name is mentioned.
        let namesakes = Set(try db.query("""
            SELECT DISTINCT m.source_object_id FROM entity_mentions m JOIN entities e ON e.id = m.entity_id
            WHERE e.id NOT IN (\(marks)) AND (e.merged_into IS NULL OR e.merged_into NOT IN (\(marks)))
              AND lower(e.value) = lower(?);
            """, binds + binds + [.text(name)]).compactMap { $0.string(0) })
        var ambiguous = 0
        let candidates = try db.query("SELECT id, source_blocks_json FROM generic_facts WHERE lower(value) = lower(?) AND (subject_id IS NULL OR subject_id NOT IN (\(marks)));",
                                      [.text(name)] + binds)
        for row in candidates {
            guard let id = row.string(0) else { continue }
            let blocks = (row.string(1).flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) }) ?? []
            var objects = Set<String>()
            for b in blocks {
                objects.formUnion(try db.query("""
                    SELECT ko.id FROM evidence_blocks eb JOIN source_versions sv ON sv.id = eb.source_version_id
                    JOIN knowledge_objects ko ON ko.file_id = sv.logical_source_id WHERE eb.id = ? OR eb.id = ?;
                    """, [.text(b), .text(b.uppercased())]).compactMap { $0.string(0) })
            }
            if !objects.isEmpty, objects.isSubset(of: mine), objects.isDisjoint(with: namesakes) { theirs.append(id) } else { ambiguous += 1 }
        }
        return (Array(Set(theirs)), ambiguous)
    }

    /// A5 — saved answers that cite the documents (their prose quotes them) and topics distilled from
    /// them: removed with the documents. Returns the number of answers removed.
    static func eraseDerivedProse(_ db: isolated Database, logical: [String], tables: Set<String>, counts: inout [String: Int]) throws -> Int {
        let lMarks = logical.map { _ in "?" }.joined(separator: ",")
        let lBinds = logical.map { SQLValue.text($0) }
        let objects = try db.query("SELECT id FROM knowledge_objects WHERE file_id IN (\(lMarks));", lBinds).compactMap { $0.string(0) }
        guard !objects.isEmpty else { return 0 }
        let oMarks = objects.map { _ in "?" }.joined(separator: ",")
        let oBinds = objects.map { SQLValue.text($0) }
        var answers: [String] = []
        if tables.contains("answer_claims") && tables.contains("claim_evidence") {
            answers = try db.query("""
                SELECT DISTINCT c.answer_id FROM answer_claims c JOIN claim_evidence e ON e.claim_id = c.id WHERE e.object_id IN (\(oMarks));
                """, oBinds).compactMap { $0.string(0) }
        }
        try eraseAnswers(db, ids: answers, tables: tables, counts: &counts)
        if tables.contains("memory_objects") {
            var topics = Set<String>()
            for o in objects {
                topics.formUnion(try db.query("SELECT id FROM memory_objects WHERE instr(upper(source_object_ids_json), upper(?)) > 0;", [.text(o)]).compactMap { $0.string(0) })
            }
            if !topics.isEmpty {
                let tm = topics.map { _ in "?" }.joined(separator: ",")
                let tb = topics.map { SQLValue.text($0) }
                for (t, c) in [("memory_changes", "memory_object_id"), ("memory_objects", "id")] where tables.contains(t) {
                    if t != "memory_objects", !(try columns(db, t)).contains(c) { continue }
                    let n = try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(c) IN (\(tm));", tb)
                    try db.exec("DELETE FROM \"\(t)\" WHERE \(c) IN (\(tm));", tb)
                    if n > 0 { counts[t, default: 0] += n }
                }
            }
        }
        return answers.count
    }

    /// The answer tables, children first: (table, column holding the answer id).
    nonisolated static let answerTables: [(String, String)] = [
        ("conversation_turns", "answer_ledger_id"), ("answer_revision_events", "answer_id"), ("answer_revisions", "answer_id"),
        ("answer_claims", "answer_id"), ("answers", "id")]

    /// Remove saved answers (their revisions, claims and the conversation turns linked to them), 400 ids at a time.
    static func eraseAnswers(_ db: isolated Database, ids: [String], tables: Set<String>, counts: inout [String: Int]) throws {
        for chunk in chunked(ids) {
            let aMarks = chunk.map { _ in "?" }.joined(separator: ",")
            let aBinds = chunk.map { SQLValue.text($0) }
            for (t, c) in answerTables where tables.contains(t) {
                let n = try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(c) IN (\(aMarks));", aBinds)
                try db.exec("DELETE FROM \"\(t)\" WHERE \(c) IN (\(aMarks));", aBinds)
                if n > 0 { counts[t, default: 0] += n }
            }
        }
    }

    /// What a case erasure removed from Ask (LS24): the case's conversations and the answers made in it.
    struct CaseAsk { var conversations: [String] = []; var answers: [String] = [] }

    /// LS24 — the case's Ask conversations (v174 `conversations.case_id`) lose their turns, and every answer
    /// made in the case goes: stamped with the case (`answers.origin_scope_id`) or linked from one of its
    /// turns — refused and not-found answers and answers citing shared documents included. The conversation
    /// rows themselves go with the other case tables.
    static func eraseCaseAsk(_ db: isolated Database, caseID: UUID, tables: Set<String>, counts: inout [String: Int]) throws -> CaseAsk {
        var ask = CaseAsk()
        guard tables.contains("conversations"), tables.contains("conversation_turns"), tables.contains("answers") else { return ask }
        ask.conversations = try db.query("SELECT id FROM conversations WHERE case_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0) }
        var answers = Set(try db.query("SELECT id FROM answers WHERE origin_scope_id = ?;", [.uuid(caseID)]).compactMap { $0.string(0) })
        for chunk in chunked(ask.conversations) {
            // Only links to answers still saved (a turn's link may point at an answer removed earlier).
            answers.formUnion(try db.query("""
                SELECT DISTINCT a.id FROM conversation_turns t JOIN answers a ON a.id = t.answer_ledger_id
                WHERE t.conversation_id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));
                """, chunk.map { .text($0) }).compactMap { $0.string(0) })
        }
        ask.answers = answers.sorted()
        try eraseAnswers(db, ids: ask.answers, tables: tables, counts: &counts)
        for chunk in chunked(ask.conversations) {
            let marks = chunk.map { _ in "?" }.joined(separator: ",")
            let binds = chunk.map { SQLValue.text($0) }
            let n = try count(db, "SELECT COUNT(*) FROM conversation_turns WHERE conversation_id IN (\(marks));", binds)
            try db.exec("DELETE FROM conversation_turns WHERE conversation_id IN (\(marks));", binds)
            if n > 0 { counts["conversation_turns", default: 0] += n }
        }
        return ask
    }

    /// The Ask rows a case erasure must have removed and did not (counted back inside the savepoint).
    static func askLeft(_ db: isolated Database, _ ask: CaseAsk, tables: Set<String>) throws -> [String] {
        var left: [String] = []
        for chunk in chunked(ask.conversations) {
            if try count(db, "SELECT COUNT(*) FROM conversation_turns WHERE conversation_id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                         chunk.map { .text($0) }) > 0 { left.append("conversation_turns"); break }
        }
        for chunk in chunked(ask.answers) {
            if try count(db, "SELECT COUNT(*) FROM answers WHERE id IN (\(chunk.map { _ in "?" }.joined(separator: ",")));",
                         chunk.map { .text($0) }) > 0 { left.append("answers"); break }
        }
        return left
    }

    /// Content addresses of the documents' versions that no remaining version shares.
    static func vaultAddressesOnlyUsedBy(_ db: isolated Database, logical: [String]) throws -> [String] {
        let marks = logical.map { _ in "?" }.joined(separator: ",")
        let binds = logical.map { SQLValue.text($0) }
        return try db.query("""
            SELECT DISTINCT lower(content_hash) FROM source_versions WHERE logical_source_id IN (\(marks))
              AND lower(content_hash) NOT IN (SELECT lower(content_hash) FROM source_versions WHERE logical_source_id NOT IN (\(marks)));
            """, binds + binds).compactMap { $0.string(0) }
    }

    /// Every row derived from the documents: by source version, by logical source / file, and by
    /// their knowledge objects. Repeated because AFTER DELETE triggers can write revision rows.
    static func eraseSources(_ db: isolated Database, logical: [String], tables: [String]) throws -> [String: Int] {
        let lMarks = logical.map { _ in "?" }.joined(separator: ",")
        let lBinds = logical.map { SQLValue.text($0) }
        // Deep dive 2 (#11) — the documents' version and object ids are read BEFORE anything is deleted: the count-back
        // below runs after knowledge_objects and source_versions are gone, so a subquery on them would find nothing.
        let versionIDs = try db.query("SELECT id FROM source_versions WHERE logical_source_id IN (\(lMarks));", lBinds).compactMap { $0.string(0) }
        let objectIDs = try db.query("SELECT id FROM knowledge_objects WHERE file_id IN (\(lMarks));", lBinds).compactMap { $0.string(0) }
        // (Inlined as SQL string literals, quotes doubled, so the bind counting below is unchanged.)
        let versionSQL = "SELECT value FROM json_each(\(sqlLiteral(try jsonList(versionIDs))))"
        let objectSQL = "SELECT value FROM json_each(\(sqlLiteral(try jsonList(objectIDs))))"
        var counts: [String: Int] = [:]
        var plan: [(String, String)] = []   // (table, where)
        for t in tables where !keptTables.contains(t) && t != "source_versions" && t != "files" && t != "knowledge_objects" {
            let cols = Set(try columns(db, t))
            var clauses: [String] = []
            if cols.contains("source_version_id") { clauses.append("source_version_id IN (\(versionSQL))") }
            if cols.contains("logical_source_id") { clauses.append("logical_source_id IN (\(lMarks))") }
            if cols.contains("file_id") { clauses.append("file_id IN (\(lMarks))") }
            // LS25: contradictions name their two documents in evidence_a / evidence_b and quote both sides.
            for c in ["source_object_id", "knowledge_object_id", "object_id", "source_ko_id", "evidence_a", "evidence_b"] where cols.contains(c) {
                clauses.append("\(c) IN (\(objectSQL))")
            }
            if !clauses.isEmpty { plan.append((t, clauses.joined(separator: " OR "))) }
        }
        func binds(for clause: String) -> [SQLValue] {
            // Each clause form above uses the logical-id list exactly once.
            let uses = clause.components(separatedBy: "IN (\(lMarks))").count - 1
            return Array(repeating: lBinds, count: uses).flatMap { $0 }
        }
        for _ in 0..<3 {
            for (t, w) in plan {
                let n = try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(w);", binds(for: w))
                if n > 0 { try db.exec("DELETE FROM \"\(t)\" WHERE \(w);", binds(for: w)); counts[t, default: 0] += n }
            }
        }
        for (t, w) in [("knowledge_objects", "file_id IN (\(lMarks))"), ("source_versions", "logical_source_id IN (\(lMarks))"), ("files", "id IN (\(lMarks))")] {
            let n = try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(w);", lBinds)
            try db.exec("DELETE FROM \"\(t)\" WHERE \(w);", lBinds)
            if n > 0 { counts[t, default: 0] += n }
        }
        for (t, w) in plan {
            if try count(db, "SELECT COUNT(*) FROM \"\(t)\" WHERE \(w);", binds(for: w)) > 0 {
                throw Refused(why: "Not erased: rows derived from the documents remain in \(t). Nothing was deleted.")
            }
        }
        return counts
    }

    static func record(_ db: isolated Database, id: UUID, scope: String, caseID: UUID?, subject: String?, reason: String,
                       legalBasis: String?, counts: [String: Int], erased: Int, kept: Int, actor: String, at date: Date,
                       sealTombstones: String? = nil) throws {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        let json = String(decoding: try enc.encode(counts), as: UTF8.self)
        // ALCOA fix — the tombstone digest is written only when this erasure removed sealed rows (the column exists from v215).
        let tomb = sealTombstones.map { (", seal_tombstones_sha256", ",?", [SQLValue.text($0)]) } ?? ("", "", [])
        try db.exec("""
            INSERT INTO case_erasures (id, scope, case_id, subject_sha256, reason, legal_basis, rows_json, sources_erased, sources_kept, erased_by, erased_at\(tomb.0))
            VALUES (?,?,?,?,?,?,?,?,?,?,?\(tomb.1));
            """, [.uuid(id), .text(scope), caseID.map { .uuid($0) } ?? .null, subject.map { .text($0) } ?? .null, .text(reason),
                  legalBasis.map { .text($0) } ?? .null, .text(json), .integer(Int64(erased)), .integer(Int64(kept)), .text(actor), .date(date)] + tomb.2)
    }
}
