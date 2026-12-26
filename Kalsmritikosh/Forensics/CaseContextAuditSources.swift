//
//  CaseContextAuditSources.swift
//  Kalsmritikosh
//
//  CS2 (owner 2026-12-10) — each revision of a case's professional context sealed in the audit chain as its own
//  'caseContext' event (v234), so an edit or a removal of any of them breaks verify(): the case, the revision number, its
//  origin, the profession, assignment, country, a digest of the jurisdictions, the procedure pack and version, the
//  terminology, a digest of what suggested it, the SHA-256 of the reason as recorded (a person erasure clears the reason's
//  text but never this digest, so the seal still verifies), who and when. "caseID=" names the case, so the case's own record
//  check counts it. A case erasure leaves a content-free tombstone for it (v234's trigger).
//

import Foundation

nonisolated extension CaseAuditSources {

    /// The case context revisions' events (no particular order; the chain orders them).
    public static func contextEvents(_ database: Database) async throws -> [AuditChainEvent] {
        guard try await hasTable(database, "case_context_revisions") else { return [] }
        var out: [AuditChainEvent] = []
        for r in try await database.query("""
            SELECT id, case_id, revision, origin, persona_id, assignment_id, country, jurisdictions_json, pack_id, pack_version,
                   terminology_id, provenance, reason_sha256, actor, recorded_at
            FROM case_context_revisions;
            """, []) {
            guard let id = r.uuid(0), let c = r.string(1), let at = r.date(14) else { continue }
            let payload = "actor=\(r.string(13) ?? "");assignment=\(r.string(5) ?? "");caseID=\(c.lowercased());country=\(r.string(6) ?? "");"
                + "jurisdictionsDigest=\(digest(r.string(7)));origin=\(r.string(3) ?? "");pack=\(r.string(8) ?? ""):\(r.string(9) ?? "");"
                + "persona=\(r.string(4) ?? "");provenanceDigest=\(digest(r.string(11)));reasonSHA256=\(r.string(12) ?? "");recordedAt=\(t(at));"
                + "revision=\(r.int(2) ?? 0);terminology=\(r.string(10) ?? "")"
            out.append(AuditChainEvent(source: .caseContext, eventID: id, occurredAt: at, canonicalPayload: payload))
        }
        return out
    }
}
