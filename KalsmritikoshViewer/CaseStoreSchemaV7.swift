//
//  CaseStoreSchemaV7.swift
//  KalsmritikoshViewer
//
//  Evidence-reading programme W7 (owner 2026-12-20; Human Review brief §3.4) — the case store's seventh schema version:
//  a page waiting for a person's check can be closed without approving any text.
//
//  reading_outcomes   append-only: one draft (a revision in the review area) checked by a person and found to have
//                     "no readable text" (no text approved, no passage made; coverage keeps the page unread), or put aside
//                     with "a better copy requested" (the case request it made, `request_id`) — with an operation ID (a
//                     repeated request returns the first outcome), the reason, the actor and role.
//
//  Applied like the others: a rollback copy, one transaction, a savepoint.
//

import Foundation

nonisolated extension CaseStoreSchema {
    static let v7 = """
    CREATE TABLE reading_outcomes (id TEXT PRIMARY KEY NOT NULL, op_id TEXT NOT NULL UNIQUE, case_id TEXT NOT NULL REFERENCES cases(id),
        evidence_id TEXT NOT NULL REFERENCES evidence(id), version INTEGER NOT NULL, part INTEGER NOT NULL, pages_key TEXT NOT NULL,
        revision_id TEXT NOT NULL REFERENCES reading_revisions(id),
        outcome TEXT NOT NULL CHECK (outcome IN ('noReadableText','betterCopyRequested')), request_id TEXT REFERENCES requests(id),
        reason TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL,
        CHECK ((outcome = 'betterCopyRequested') = (request_id IS NOT NULL)));
    CREATE INDEX reading_outcomes_place ON reading_outcomes (evidence_id, version, part, pages_key);
    CREATE TRIGGER reading_outcomes_kept BEFORE UPDATE ON reading_outcomes BEGIN SELECT RAISE(ABORT, 'reading_outcomes is append-only'); END;
    CREATE TRIGGER reading_outcomes_nodelete BEFORE DELETE ON reading_outcomes BEGIN SELECT RAISE(ABORT, 'reading_outcomes is append-only'); END;
    """
}
