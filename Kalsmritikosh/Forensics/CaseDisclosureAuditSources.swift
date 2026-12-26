//
//  CaseDisclosureAuditSources.swift
//  Kalsmritikosh
//
//  iOS completion C03 (owner 2026-12-13) — each disclosure state of a case package (prepared, exported, failed, sent,
//  received) sealed in the audit chain under the existing 'caseAction' source (v236 adds no source, so the chain is not
//  rebuilt). The payload is fixed fields plus the stored digests of the recipient and purpose (a person erasure clears
//  the words but keeps the digests, so the seal still verifies); "caseID=" names the case. A case erasure leaves
//  content-free tombstones (v236's trigger).
//

import Foundation

nonisolated extension CaseAuditSources {

    public static func disclosureEvents(_ database: Database) async throws -> [AuditChainEvent] {
        guard try await hasTable(database, "case_disclosure_events") else { return [] }
        var out: [AuditChainEvent] = []
        for r in try await database.query("""
            SELECT id, issue_id, case_id, state, package_format, approval_revision, manifest_sha256, includes_originals, items_json,
                   omissions_json, recipient_sha256, purpose_sha256, outcome, actor, occurred_at
            FROM case_disclosure_events;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(2), let at = r.date(14) else { continue }
            let payload = "actor=\(r.string(13) ?? "");approval=\(r.string(5) ?? "");caseID=\(c.lowercased());"
                + "issue=\((r.string(1) ?? "").lowercased());itemsSHA256=\(digest(r.string(8)));kind=disclosure.\(r.string(3) ?? "");"
                + "manifestSHA256=\(r.string(6) ?? "");omissionsSHA256=\(digest(r.string(9)));originals=\(r.int(7) ?? 0);"
                + "outcomeSHA256=\(digest(r.string(12)));packageFormat=\(r.string(4) ?? "");purposeSHA256=\(r.string(11) ?? "");"
                + "recipientSHA256=\(r.string(10) ?? "");recordedAt=\(t(at))"
            out.append(AuditChainEvent(source: .caseAction, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        return out
    }
}
