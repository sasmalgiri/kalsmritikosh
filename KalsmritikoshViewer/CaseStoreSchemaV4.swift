//
//  CaseStoreSchemaV4.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §8 and Appendix A — the case store's fourth schema version: the professions'
//  job records (CaseJobCatalog). A record belongs to one case and one job; every change is a new revision with its field
//  values by stable field ID, who made it, in which role, when and in which time zone; a reviewer accepts or returns a
//  revision. Passages a record rests on are citations of the exact source part (owner kind `jobRecord`), so changing a
//  source marks the record for review like a finding. Applied like the others: a rollback copy, one transaction.
//
//  The citations table is rebuilt to admit the new owner kind (SQLite cannot change a CHECK in place): copied row for
//  row, the old table dropped, the copy renamed, its indexes and append-only triggers made again; foreign keys are checked
//  once before the commit (CaseStore.migrate).
//

import Foundation

nonisolated extension CaseStoreSchema {
    static let v4 = """
    CREATE TABLE job_records (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), job_id TEXT NOT NULL,
        actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE INDEX job_records_case ON job_records (case_id, job_id);
    CREATE TABLE job_record_revisions (record_id TEXT NOT NULL REFERENCES job_records(id), revision INTEGER NOT NULL CHECK (revision >= 1),
        fields_json TEXT NOT NULL, restricted INTEGER NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL,
        PRIMARY KEY (record_id, revision));
    CREATE TABLE job_record_decisions (id TEXT PRIMARY KEY NOT NULL, record_id TEXT NOT NULL REFERENCES job_records(id),
        revision INTEGER NOT NULL, decision TEXT NOT NULL CHECK (decision IN ('accepted','returned')), solo INTEGER NOT NULL,
        note TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE TRIGGER job_records_kept BEFORE UPDATE ON job_records BEGIN SELECT RAISE(ABORT, 'job_records is append-only'); END;
    CREATE TRIGGER job_records_nodelete BEFORE DELETE ON job_records BEGIN SELECT RAISE(ABORT, 'job_records is append-only'); END;
    CREATE TRIGGER job_record_revisions_kept BEFORE UPDATE ON job_record_revisions BEGIN SELECT RAISE(ABORT, 'job_record_revisions is append-only'); END;
    CREATE TRIGGER job_record_revisions_nodelete BEFORE DELETE ON job_record_revisions BEGIN SELECT RAISE(ABORT, 'job_record_revisions is append-only'); END;
    CREATE TRIGGER job_record_decisions_kept BEFORE UPDATE ON job_record_decisions BEGIN SELECT RAISE(ABORT, 'job_record_decisions is append-only'); END;
    CREATE TRIGGER job_record_decisions_nodelete BEFORE DELETE ON job_record_decisions BEGIN SELECT RAISE(ABORT, 'job_record_decisions is append-only'); END;
    CREATE TABLE citations_v4 (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id),
        owner_kind TEXT NOT NULL CHECK (owner_kind IN ('finding','conflict','chronology','jobRecord')), owner_id TEXT NOT NULL,
        owner_revision INTEGER NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id), version INTEGER NOT NULL,
        part INTEGER NOT NULL, part_sha TEXT NOT NULL, passage_id TEXT, locator TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL,
        quote TEXT NOT NULL, stance TEXT NOT NULL CHECK (stance IN ('supports','contradicts','context','accountA','accountB')), at REAL NOT NULL);
    INSERT INTO citations_v4 (id, case_id, owner_kind, owner_id, owner_revision, evidence_id, version, part, part_sha, passage_id, locator, start, end, quote, stance, at)
        SELECT id, case_id, owner_kind, owner_id, owner_revision, evidence_id, version, part, part_sha, passage_id, locator, start, end, quote, stance, at FROM citations;
    DROP TABLE citations;
    ALTER TABLE citations_v4 RENAME TO citations;
    CREATE INDEX citations_owner ON citations (owner_kind, owner_id, owner_revision);
    CREATE INDEX citations_evidence ON citations (evidence_id);
    CREATE TRIGGER citations_kept BEFORE UPDATE ON citations BEGIN SELECT RAISE(ABORT, 'citations is append-only'); END;
    CREATE TRIGGER citations_nodelete BEFORE DELETE ON citations BEGIN SELECT RAISE(ABORT, 'citations is append-only'); END;
    """
}
