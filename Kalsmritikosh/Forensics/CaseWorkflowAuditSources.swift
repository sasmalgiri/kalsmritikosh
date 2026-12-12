//
//  CaseWorkflowAuditSources.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10) — the person's templates and a case's use of them sealed in the audit chain as their own
//  'workflowTemplate' events (v232), so an edit or a removal of any of them breaks verify():
//  • each template version (its template, number, name, origin, parent, who and when, and the SHA-256 of its body — the body
//    itself never enters a payload);
//  • each withdrawal or return of a template, with a digest of its reason;
//  • each use of a template by a case (which template and version, how, the start date, a digest of what it added and
//    skipped, who and when) — "caseID=" names the case, so the case's own record check counts it. A case erasure leaves a
//    content-free tombstone for it (v232's trigger).
//  Only fields fixed once written enter a payload.
//

import Foundation

nonisolated extension CaseAuditSources {

    /// The workflow templates' events (no particular order; the chain orders them).
    public static func workflowEvents(_ database: Database) async throws -> [AuditChainEvent] {
        guard try await hasTable(database, "workflow_templates") else { return [] }
        var out: [AuditChainEvent] = []
        for r in try await database.query("""
            SELECT id, template_id, version, name, origin, parent_id, body_sha256, created_by, created_at FROM workflow_templates;
            """, []) {
            guard let id = r.uuid(0), let at = r.date(8) else { continue }
            let payload = "bodySHA256=\(r.string(6) ?? "");createdAt=\(t(at));createdBy=\(r.string(7) ?? "");nameDigest=\(digest(r.string(3)));origin=\(r.string(4) ?? "");"
                + "parent=\(r.string(5)?.lowercased() ?? "");template=\((r.string(1) ?? "").lowercased());version=\(r.int(2) ?? 0)"
            out.append(AuditChainEvent(source: .workflowTemplate, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        for r in try await database.query("SELECT id, template_id, action, reason, recorded_by, recorded_at FROM workflow_template_states;", []) {
            guard let id = r.uuid(0), let at = r.date(5) else { continue }
            let payload = "action=\(r.string(2) ?? "");reasonDigest=\(digest(r.string(3)));recordedAt=\(t(at));recordedBy=\(r.string(4) ?? "");template=\((r.string(1) ?? "").lowercased())"
            out.append(AuditChainEvent(source: .workflowTemplate, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        for r in try await database.query("""
            SELECT id, case_id, template_id, template_version, version_id, mode, start_date, report_json, applied_by, applied_at FROM case_workflow_template_uses;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let at = r.date(9) else { continue }
            let payload = "appliedAt=\(t(at));appliedBy=\(r.string(8) ?? "");caseID=\(c.lowercased());mode=\(r.string(5) ?? "");reportDigest=\(digest(r.string(7)));"
                + "start=\(t(r.date(6)));template=\((r.string(2) ?? "").lowercased());version=\(r.int(3) ?? 0);versionID=\(r.string(4)?.lowercased() ?? "")"
            out.append(AuditChainEvent(source: .workflowTemplate, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        return out
    }
}
