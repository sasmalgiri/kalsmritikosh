//
//  CaseStoreSchemaV6.swift
//  KalsmritikoshViewer
//
//  Evidence-reading programme W1 (owner 2026-12-18; Human Review brief §1, §2 rows 4–6, §4 B–D; OCR brief §2 rows 1–2) —
//  the case store's sixth schema version: text is known by its exact place, and only a person's approval makes a
//  transcription case text.
//
//  text_versions gains (added in place; every earlier row reads as before — NULL means "not recorded"):
//    pages_json          the pages of the part this reading speaks for (NULL: the whole part)
//    unread_pages_json   pages of the part this reading did not read (no text, a page that could not be rendered)
//    part_pages          the part's page count as the reader knew it (a PDF's pages; 1 for a picture)
//    incomplete          1: the reading leaves part of its place unread (a typed time range shorter than the recording)
//    review              'approved': a transcription published by a person's decision (reading_decisions); NULL: a reading
//                        that needs no approval (a file's own text)
//    text_digest         SHA-256 of the exact text and places read
//  citations gains text_version_id and text_digest: the exact approved text a citation quotes, so a correction of that
//  text (the scan unchanged, byte for byte) makes every result resting on it stale.
//
//  reading_revisions   the review area: every machine reading that needs a person (a rendered PDF page read on this
//                      device, a reading that was unsure of some lines) and every typed transcription, each a separate
//                      immutable revision of one source occurrence (case, evidence, version, part, pages or time range),
//                      with its parent revision, method, uncertain lines and digest. Never searched, cited or reported.
//  reading_decisions   append-only decisions on one revision (approved / withdrawn), with an operation ID (a repeated
//                      request returns the first outcome), the generation of the place it decides, the text version it
//                      published and the digests it was bound to.
//  reading_current     the current pointer: for each place (evidence, version, part, pages), its newest decision.
//
//  Applied like the others: a rollback copy, one transaction, a savepoint.
//

import Foundation

nonisolated extension CaseStoreSchema {
    static let v6 = """
    ALTER TABLE text_versions ADD COLUMN pages_json TEXT;
    ALTER TABLE text_versions ADD COLUMN unread_pages_json TEXT;
    ALTER TABLE text_versions ADD COLUMN part_pages INTEGER;
    ALTER TABLE text_versions ADD COLUMN incomplete INTEGER;
    ALTER TABLE text_versions ADD COLUMN review TEXT;
    ALTER TABLE text_versions ADD COLUMN text_digest TEXT;
    ALTER TABLE citations ADD COLUMN text_version_id TEXT;
    ALTER TABLE citations ADD COLUMN text_digest TEXT;
    CREATE INDEX text_versions_place ON text_versions (evidence_id, version, part, at);
    CREATE TABLE reading_revisions (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id),
        evidence_id TEXT NOT NULL REFERENCES evidence(id), version INTEGER NOT NULL, part INTEGER NOT NULL,
        source_sha TEXT NOT NULL, object_file TEXT NOT NULL, parent_id TEXT, pages_key TEXT NOT NULL, pages_json TEXT,
        part_pages INTEGER, locator TEXT NOT NULL CHECK (locator IN ('page','time','row')), start REAL NOT NULL, end REAL NOT NULL,
        method TEXT NOT NULL CHECK (method IN ('ocr','speech','manual')), language TEXT NOT NULL, segments_json TEXT NOT NULL,
        text_digest TEXT NOT NULL CHECK (length(text_digest) = 64), uncertain_json TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('read','partlyRead')), reason TEXT, incomplete INTEGER NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE INDEX reading_revisions_place ON reading_revisions (evidence_id, version, part, at);
    CREATE TABLE reading_decisions (id TEXT PRIMARY KEY NOT NULL, op_id TEXT NOT NULL UNIQUE, case_id TEXT NOT NULL REFERENCES cases(id),
        evidence_id TEXT NOT NULL REFERENCES evidence(id), version INTEGER NOT NULL, part INTEGER NOT NULL, pages_key TEXT NOT NULL,
        generation INTEGER NOT NULL CHECK (generation >= 1), revision_id TEXT NOT NULL REFERENCES reading_revisions(id),
        decision TEXT NOT NULL CHECK (decision IN ('approved','withdrawn')), text_version_id TEXT REFERENCES text_versions(id),
        text_digest TEXT NOT NULL, source_sha TEXT NOT NULL, prior_decision TEXT, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE INDEX reading_decisions_place ON reading_decisions (evidence_id, version, part, pages_key, generation);
    CREATE VIEW reading_current AS SELECT d.* FROM reading_decisions d WHERE NOT EXISTS (
        SELECT 1 FROM reading_decisions n WHERE n.evidence_id = d.evidence_id AND n.version = d.version AND n.part = d.part
        AND n.pages_key = d.pages_key AND (n.generation > d.generation OR (n.generation = d.generation AND (n.at > d.at
        OR (n.at = d.at AND n.rowid > d.rowid)))));
    CREATE TRIGGER reading_revisions_kept BEFORE UPDATE ON reading_revisions BEGIN SELECT RAISE(ABORT, 'reading_revisions is append-only'); END;
    CREATE TRIGGER reading_revisions_nodelete BEFORE DELETE ON reading_revisions BEGIN SELECT RAISE(ABORT, 'reading_revisions is append-only'); END;
    CREATE TRIGGER reading_decisions_kept BEFORE UPDATE ON reading_decisions BEGIN SELECT RAISE(ABORT, 'reading_decisions is append-only'); END;
    CREATE TRIGGER reading_decisions_nodelete BEFORE DELETE ON reading_decisions BEGIN SELECT RAISE(ABORT, 'reading_decisions is append-only'); END;
    """
}
