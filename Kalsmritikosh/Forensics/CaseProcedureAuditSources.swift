//
//  CaseProcedureAuditSources.swift
//  Kalsmritikosh
//
//  CS4 (owner 2026-12-10) — each procedure-pack record and each supplied, calculated or confirmed date sealed in the audit
//  chain under the existing 'caseAction' source (v235 adds no source, so the chain is not rebuilt). The payload is fixed
//  fields plus the stored digests of the words (a person erasure clears the words but keeps the digests, so the seal still
//  verifies); "caseID=" names the case, so the case's own record check counts it. A case erasure leaves content-free
//  tombstones (v235's triggers).
//

import Foundation

nonisolated extension CaseAuditSources {

    public static func procedureEvents(_ database: Database) async throws -> [AuditChainEvent] {
        guard try await hasTable(database, "case_procedure_records") else { return [] }
        var out: [AuditChainEvent] = []
        for r in try await database.query("""
            SELECT id, case_id, pack_id, pack_version, context_revision, record_kind, subject_id, supersedes_id, fields_sha256, reason_sha256,
                   decided_by, decision_source, actor, recorded_at
            FROM case_procedure_records;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let at = r.date(13) else { continue }
            let payload = "actor=\(r.string(12) ?? "");caseID=\(c.lowercased());contextRevision=\(r.int(4) ?? 0);decidedBy=\(r.string(10) ?? "");"
                + "decisionSourceDigest=\(digest(r.string(11)));fieldsSHA256=\(r.string(8) ?? "");kind=procedure.\(r.string(5) ?? "");"
                + "pack=\(r.string(2) ?? ""):\(r.string(3) ?? "");reasonSHA256=\(r.string(9) ?? "");recordedAt=\(t(at));"
                + "subject=\((r.string(6) ?? "").lowercased());supersedes=\((r.string(7) ?? "").lowercased())"
            out.append(AuditChainEvent(source: .caseAction, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        for r in try await database.query("""
            SELECT id, case_id, pack_id, pack_version, date_kind, subject_id, purpose, date_value, rule_id, rule_version, corrects_id, confirmed_by,
                   words_sha256, time_zone, actor, recorded_at
            FROM case_procedure_dates;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let d = r.date(7), let at = r.date(15) else { continue }
            let payload = "actor=\(r.string(14) ?? "");caseID=\(c.lowercased());confirmedBy=\(r.string(11) ?? "");corrects=\((r.string(10) ?? "").lowercased());"
                + "date=\(t(d));kind=procedureDate.\(r.string(4) ?? "");pack=\(r.string(2) ?? ""):\(r.string(3) ?? "");purpose=\(r.string(6) ?? "");"
                + "recordedAt=\(t(at));rule=\(r.string(8) ?? ""):\(r.string(9) ?? "");subject=\((r.string(5) ?? "").lowercased());"
                + "timeZone=\(r.string(13) ?? "");wordsSHA256=\(r.string(12) ?? "")"
            out.append(AuditChainEvent(source: .caseAction, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        return out
    }
}
