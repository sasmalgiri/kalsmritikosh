//
//  CaseMapAuditSources.swift
//  Kalsmritikosh
//
//  Map history (owner 2026-12-10: "also check if audit trail is working or not") — the case map's own history sealed in the
//  audit chain as events of their own, so an edit or a removal of any of them breaks verify():
//  • a map link's withdrawal (and so a revision, which withdraws the link it revises with "Revised: …" and draws a new one —
//    the new link is sealed as drawn), as its own 'mapLink' event with an id derived from the link's (the pattern of an AI
//    record's withdrawal, AuditChainLedgerSources);
//  • each recorded version of the case map ('mapVersion'): kind, when, who, its revision fence and scope, and — from v231 —
//    its parent, the digest of its trigger and the content digest it was recorded with (version_digest, which a person erasure
//    leaves in place, so the seal still verifies after the content is cleared). A version recorded before v231 is sealed
//    without a digest: its content was never fixed apart from what an erasure may clear;
//  • each card's layout change ('mapLayout'), every automatic line dismissed or shown again ('mapLineDismissal');
//  • each finished Auto-fill run ('autofillRun') and, as its own event, its undo.
//  Only fields that never change after the row is written enter a payload; free text enters as a SHA-256 digest. Rows a
//  recorded erasure removes leave content-free tombstones (v231 adds the triggers; AuditChainTombstones adds the derived ones).
//

import Foundation

nonisolated extension CaseAuditSources {

    static func t(_ d: Date?) -> String { d.map { "\($0.timeIntervalSince1970)" } ?? "" }
    static func digest(_ s: String?) -> String { CaseFileHash.sha256(s ?? "") }
    static func extra(_ key: String, _ value: String?) -> String { value.map { ";\(key)=\($0)" } ?? "" }
    static func place(_ r: SQLRow, _ i: Int) -> String {
        guard let x = r.double(i), let y = r.double(i + 1) else { return "" }
        return "\(x),\(y),\(r.int(i + 2) ?? 0)"
    }

    static func hasTable(_ db: Database, _ name: String) async throws -> Bool {
        !(try await db.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?;", [.text(name)]).isEmpty)
    }

    /// The map's history as audit-chain events (no particular order; the chain orders them).
    public static func mapEvents(_ database: Database) async throws -> [AuditChainEvent] {
        var out: [AuditChainEvent] = []
        // A link's withdrawal (a revision withdraws the link it revises).
        for r in try await database.query("""
            SELECT id, case_id, withdrawn_by, withdrawn_at, withdrawn_reason FROM case_map_links WHERE withdrawn_at IS NOT NULL;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let at = r.date(3) else { continue }
            let payload = "caseID=\(c.lowercased());link=\(id.uuidString.lowercased());reasonDigest=\(digest(r.string(4)));withdrawnAt=\(t(at));withdrawnBy=\(r.string(2) ?? "")"
            out.append(AuditChainEvent(source: .mapLink, eventID: AuditChainLedgerSources.derivedID(id, "withdrawn"), occurredAt: at, canonicalPayload: payload))
        }
        // Recorded versions.
        let v231 = try await database.query("SELECT 1 FROM pragma_table_info('case_checkpoints') WHERE name = 'parent_id';", []).isEmpty == false
        for r in try await database.query("""
            SELECT id, case_id, kind, fence, scope_fingerprint, format_version, recorded_by, recorded_at\(v231 ? ", parent_id, trigger_json, version_digest, layout_mark" : "")
            FROM case_checkpoints;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let at = r.date(7) else { continue }
            var payload = "caseID=\(c.lowercased());fence=\(r.string(3) ?? "");format=\(r.int(5) ?? 0);kind=\(r.string(2) ?? "");recordedAt=\(t(at));"
                + "recordedBy=\(r.string(6) ?? "");scope=\(r.string(4) ?? "")"
            if v231, let digest = r.string(10) {
                payload += ";digest=\(digest);layout=\(r.string(11) ?? "");parent=\(r.string(8)?.lowercased() ?? "");triggerDigest=\(Self.digest(r.string(9)))"
            }
            out.append(AuditChainEvent(source: .mapVersion, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        if try await hasTable(database, "case_map_layout_events") {
            for r in try await database.query("""
                SELECT id, case_id, batch_id, frame_key, record_kind, record_id, kind, x, y, pinned, before_x, before_y, before_pinned, recorded_by, recorded_at
                FROM case_map_layout_events;
                """, []) {
                guard let id = r.uuid(0), let c = r.string(1), let at = r.date(14) else { continue }
                let payload = "after=\(place(r, 7));batch=\((r.string(2) ?? "").lowercased());before=\(place(r, 10));caseID=\(c.lowercased());"
                    + "frame=\(r.string(3) ?? "");kind=\(r.string(6) ?? "");record=\(r.string(4) ?? ""):\(r.string(5) ?? "");recordedAt=\(t(at));recordedBy=\(r.string(13) ?? "")"
                out.append(AuditChainEvent(source: .mapLayout, eventID: id, occurredAt: at, canonicalPayload: payload))
            }
        }
        if try await hasTable(database, "case_map_link_dismissals") {
            for r in try await database.query("""
                SELECT id, case_id, link_id, action, link_type, from_key, to_key, described, reason, recorded_by, recorded_at FROM case_map_link_dismissals;
                """, []) {
                guard let id = r.uuid(0), let c = r.string(1), let at = r.date(10) else { continue }
                let payload = "action=\(r.string(3) ?? "");caseID=\(c.lowercased());describedDigest=\(digest(r.string(7)));from=\(r.string(5) ?? "");"
                    + "line=\(r.string(2) ?? "");reasonDigest=\(digest(r.string(8)));recordedAt=\(t(at));recordedBy=\(r.string(9) ?? "");to=\(r.string(6) ?? "");type=\(r.string(4) ?? "")"
                out.append(AuditChainEvent(source: .mapLineDismissal, eventID: id, occurredAt: at, canonicalPayload: payload))
            }
        }
        if try await hasTable(database, "case_autofill_runs") {
            // Only finished runs: a running row still changes (its finish); a finished one never does (case_autofill_runs_fixed_v225).
            for r in try await database.query("""
                SELECT id, case_id, trigger, actor, started_at, finished_at, summary, undone_at, undone_by FROM case_autofill_runs WHERE finished_at IS NOT NULL;
                """, []) {
                guard let id = r.uuid(0), let c = r.string(1), let at = r.date(4) else { continue }
                let payload = "actor=\(r.string(3) ?? "");caseID=\(c.lowercased());finishedAt=\(t(r.date(5)));startedAt=\(t(at));"
                    + "summaryDigest=\(digest(r.string(6)));trigger=\(r.string(2) ?? "")"
                out.append(AuditChainEvent(source: .autofillRun, eventID: id, occurredAt: at, canonicalPayload: payload))
                if let undone = r.date(7) {
                    out.append(AuditChainEvent(source: .autofillRun, eventID: AuditChainLedgerSources.derivedID(id, "undone"), occurredAt: undone,
                                               canonicalPayload: "caseID=\(c.lowercased());run=\(id.uuidString.lowercased());undoneAt=\(t(undone));undoneBy=\(r.string(8) ?? "")"))
                }
            }
        }
        return out
    }
}
