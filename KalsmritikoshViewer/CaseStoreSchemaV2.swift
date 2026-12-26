//
//  CaseStoreSchemaV2.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S3–S6 and Appendix A (inv.*) — the standalone case store's second schema
//  version, applied like the first (a rollback copy, one transaction, a savepoint). Everything a person decides is kept
//  as an appended row: text read from a source version, the passages it was cut into, each source's evidence language and
//  scope, a coverage record per index revision, citations of exact passages, review flags raised when a source changes,
//  people and identity decisions, a chronology with exact amounts, requests and their items, contradictions and lines of
//  enquiry, findings with their revisions and decisions, work-product states, the case's stage (closed / reopened),
//  custody handovers between people and every report issue (with its receipt). Nothing here is ever updated or deleted.
//

import Foundation

nonisolated extension CaseStoreSchema {
    static let v2 = """
    CREATE TABLE text_versions (id TEXT PRIMARY KEY NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id), case_id TEXT,
        version INTEGER NOT NULL, part INTEGER NOT NULL, part_sha TEXT NOT NULL, method TEXT NOT NULL
        CHECK (method IN ('plainText','pdfText','ocr','speech','manual')), language TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('read','partlyRead','notRead')), reason TEXT, derivative_id TEXT,
        actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE INDEX text_versions_sha ON text_versions (evidence_id, part_sha, at);
    CREATE TABLE passages (id TEXT PRIMARY KEY NOT NULL, text_version_id TEXT NOT NULL REFERENCES text_versions(id),
        evidence_id TEXT NOT NULL, case_id TEXT, part_sha TEXT NOT NULL, locator TEXT NOT NULL CHECK (locator IN ('page','time','row')),
        start REAL NOT NULL, end REAL NOT NULL, ordinal INTEGER NOT NULL, text TEXT NOT NULL, folded TEXT NOT NULL);
    CREATE INDEX passages_tv ON passages (text_version_id, ordinal);
    CREATE TABLE evidence_settings (evidence_id TEXT NOT NULL REFERENCES evidence(id), seq INTEGER NOT NULL,
        setting TEXT NOT NULL CHECK (setting IN ('language','scope')), value TEXT NOT NULL, reason TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, PRIMARY KEY (evidence_id, seq));
    CREATE TABLE coverage_records (case_id TEXT NOT NULL REFERENCES cases(id), index_revision INTEGER NOT NULL,
        evidence_id TEXT NOT NULL, version INTEGER NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('read','partlyRead','inaccessible','outOfScope')), reason TEXT,
        parts_read INTEGER NOT NULL, parts_total INTEGER NOT NULL, at REAL NOT NULL, PRIMARY KEY (case_id, index_revision, evidence_id));
    CREATE TABLE coverage_index (case_id TEXT NOT NULL REFERENCES cases(id), index_revision INTEGER NOT NULL, cause TEXT NOT NULL,
        at REAL NOT NULL, PRIMARY KEY (case_id, index_revision));
    CREATE TABLE citations (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id),
        owner_kind TEXT NOT NULL CHECK (owner_kind IN ('finding','conflict','chronology')), owner_id TEXT NOT NULL,
        owner_revision INTEGER NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id), version INTEGER NOT NULL,
        part INTEGER NOT NULL, part_sha TEXT NOT NULL, passage_id TEXT, locator TEXT NOT NULL, start REAL NOT NULL, end REAL NOT NULL,
        quote TEXT NOT NULL, stance TEXT NOT NULL CHECK (stance IN ('supports','contradicts','context','accountA','accountB')), at REAL NOT NULL);
    CREATE INDEX citations_owner ON citations (owner_kind, owner_id, owner_revision);
    CREATE INDEX citations_evidence ON citations (evidence_id);
    CREATE TABLE review_flags (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), owner_kind TEXT NOT NULL,
        owner_id TEXT NOT NULL, citation_id TEXT NOT NULL REFERENCES citations(id), evidence_id TEXT NOT NULL,
        old_version INTEGER NOT NULL, new_version INTEGER NOT NULL, old_text TEXT NOT NULL, raised_at REAL NOT NULL);
    CREATE TABLE review_flag_closures (flag_id TEXT PRIMARY KEY NOT NULL REFERENCES review_flags(id),
        outcome TEXT NOT NULL CHECK (outcome IN ('stillHolds','changed')), note TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE people (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), name TEXT NOT NULL,
        description TEXT NOT NULL, actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE identity_decisions (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), person_a TEXT NOT NULL,
        person_b TEXT NOT NULL, decision TEXT NOT NULL CHECK (decision IN ('same','different')), basis TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE chronology (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), day TEXT NOT NULL,
        what TEXT NOT NULL, kind TEXT NOT NULL, amount TEXT, currency TEXT, reference TEXT, actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE requests (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), description TEXT NOT NULL,
        recipient TEXT NOT NULL, owner TEXT NOT NULL, due_at REAL, enquiry_id TEXT, letter TEXT NOT NULL, actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE request_items (id TEXT PRIMARY KEY NOT NULL, request_id TEXT NOT NULL REFERENCES requests(id), ordinal INTEGER NOT NULL,
        label TEXT NOT NULL);
    CREATE TABLE request_events (id TEXT PRIMARY KEY NOT NULL, request_id TEXT NOT NULL REFERENCES requests(id), seq INTEGER NOT NULL,
        action TEXT NOT NULL CHECK (action IN ('itemReceived','fulfilled','withdrawn')), item_id TEXT, evidence_id TEXT, note TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, UNIQUE (request_id, seq));
    CREATE TABLE conflicts (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), point TEXT NOT NULL,
        actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE conflict_events (id TEXT PRIMARY KEY NOT NULL, conflict_id TEXT NOT NULL REFERENCES conflicts(id), seq INTEGER NOT NULL,
        action TEXT NOT NULL CHECK (action IN ('opened','enquiryAssigned','resolved','reopened')), detail TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, UNIQUE (conflict_id, seq));
    CREATE TABLE enquiries (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), conflict_id TEXT,
        action TEXT NOT NULL, owner TEXT NOT NULL, due_at REAL, actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE enquiry_events (id TEXT PRIMARY KEY NOT NULL, enquiry_id TEXT NOT NULL REFERENCES enquiries(id), seq INTEGER NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('done','cancelled')), disposition TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL,
        at REAL NOT NULL, UNIQUE (enquiry_id, seq));
    CREATE TABLE findings (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE finding_revisions (finding_id TEXT NOT NULL REFERENCES findings(id), revision INTEGER NOT NULL, question TEXT NOT NULL,
        text TEXT NOT NULL, limits TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, PRIMARY KEY (finding_id, revision));
    CREATE TABLE finding_decisions (id TEXT PRIMARY KEY NOT NULL, finding_id TEXT NOT NULL REFERENCES findings(id), revision INTEGER NOT NULL,
        decision TEXT NOT NULL CHECK (decision IN ('approved','returned')), solo INTEGER NOT NULL, note TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE work_products (case_id TEXT NOT NULL REFERENCES cases(id), seq INTEGER NOT NULL, job_id TEXT NOT NULL,
        state TEXT NOT NULL CHECK (state IN ('readyToPrepare','draft','needsReconciliation','reviewed')), note TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, PRIMARY KEY (case_id, seq));
    CREATE TABLE case_stages (case_id TEXT NOT NULL REFERENCES cases(id), seq INTEGER NOT NULL,
        stage TEXT NOT NULL CHECK (stage IN ('closed','reopened')), reason TEXT NOT NULL CHECK (length(trim(reason)) > 0),
        unresolved_json TEXT NOT NULL, recipient TEXT NOT NULL, reopen_conditions TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL, PRIMARY KEY (case_id, seq));
    CREATE TABLE custody_holders (evidence_id TEXT NOT NULL REFERENCES evidence(id), seq INTEGER NOT NULL, holder TEXT NOT NULL,
        from_holder TEXT NOT NULL, purpose TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL,
        PRIMARY KEY (evidence_id, seq));
    CREATE TABLE report_issues (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), version INTEGER NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('issued','failed')), failure TEXT, recipient TEXT NOT NULL, language TEXT NOT NULL,
        template TEXT NOT NULL, object_file TEXT, sha256 TEXT, byte_size INTEGER, page_count INTEGER, redactions_json TEXT NOT NULL,
        findings_json TEXT NOT NULL, references_json TEXT NOT NULL, supersedes TEXT, receipt_json TEXT,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL);
    CREATE TRIGGER text_versions_kept BEFORE UPDATE ON text_versions BEGIN SELECT RAISE(ABORT, 'text_versions is append-only'); END;
    CREATE TRIGGER text_versions_nodelete BEFORE DELETE ON text_versions BEGIN SELECT RAISE(ABORT, 'text_versions is append-only'); END;
    CREATE TRIGGER passages_kept BEFORE UPDATE ON passages BEGIN SELECT RAISE(ABORT, 'passages is append-only'); END;
    CREATE TRIGGER passages_nodelete BEFORE DELETE ON passages BEGIN SELECT RAISE(ABORT, 'passages is append-only'); END;
    CREATE TRIGGER evidence_settings_kept BEFORE UPDATE ON evidence_settings BEGIN SELECT RAISE(ABORT, 'evidence_settings is append-only'); END;
    CREATE TRIGGER evidence_settings_nodelete BEFORE DELETE ON evidence_settings BEGIN SELECT RAISE(ABORT, 'evidence_settings is append-only'); END;
    CREATE TRIGGER coverage_kept BEFORE UPDATE ON coverage_records BEGIN SELECT RAISE(ABORT, 'coverage_records is append-only'); END;
    CREATE TRIGGER coverage_nodelete BEFORE DELETE ON coverage_records BEGIN SELECT RAISE(ABORT, 'coverage_records is append-only'); END;
    CREATE TRIGGER citations_kept BEFORE UPDATE ON citations BEGIN SELECT RAISE(ABORT, 'citations is append-only'); END;
    CREATE TRIGGER citations_nodelete BEFORE DELETE ON citations BEGIN SELECT RAISE(ABORT, 'citations is append-only'); END;
    CREATE TRIGGER flags_kept BEFORE UPDATE ON review_flags BEGIN SELECT RAISE(ABORT, 'review_flags is append-only'); END;
    CREATE TRIGGER flags_nodelete BEFORE DELETE ON review_flags BEGIN SELECT RAISE(ABORT, 'review_flags is append-only'); END;
    CREATE TRIGGER identity_kept BEFORE UPDATE ON identity_decisions BEGIN SELECT RAISE(ABORT, 'identity_decisions is append-only'); END;
    CREATE TRIGGER request_events_kept BEFORE UPDATE ON request_events BEGIN SELECT RAISE(ABORT, 'request_events is append-only'); END;
    CREATE TRIGGER conflict_events_kept BEFORE UPDATE ON conflict_events BEGIN SELECT RAISE(ABORT, 'conflict_events is append-only'); END;
    CREATE TRIGGER conflict_events_nodelete BEFORE DELETE ON conflict_events BEGIN SELECT RAISE(ABORT, 'conflict_events is append-only'); END;
    CREATE TRIGGER enquiry_events_kept BEFORE UPDATE ON enquiry_events BEGIN SELECT RAISE(ABORT, 'enquiry_events is append-only'); END;
    CREATE TRIGGER finding_revisions_kept BEFORE UPDATE ON finding_revisions BEGIN SELECT RAISE(ABORT, 'finding_revisions is append-only'); END;
    CREATE TRIGGER finding_revisions_nodelete BEFORE DELETE ON finding_revisions BEGIN SELECT RAISE(ABORT, 'finding_revisions is append-only'); END;
    CREATE TRIGGER finding_decisions_kept BEFORE UPDATE ON finding_decisions BEGIN SELECT RAISE(ABORT, 'finding_decisions is append-only'); END;
    CREATE TRIGGER finding_decisions_nodelete BEFORE DELETE ON finding_decisions BEGIN SELECT RAISE(ABORT, 'finding_decisions is append-only'); END;
    CREATE TRIGGER work_products_kept BEFORE UPDATE ON work_products BEGIN SELECT RAISE(ABORT, 'work_products is append-only'); END;
    CREATE TRIGGER case_stages_kept BEFORE UPDATE ON case_stages BEGIN SELECT RAISE(ABORT, 'case_stages is append-only'); END;
    CREATE TRIGGER case_stages_nodelete BEFORE DELETE ON case_stages BEGIN SELECT RAISE(ABORT, 'case_stages is append-only'); END;
    CREATE TRIGGER custody_holders_kept BEFORE UPDATE ON custody_holders BEGIN SELECT RAISE(ABORT, 'custody_holders is append-only'); END;
    CREATE TRIGGER custody_holders_nodelete BEFORE DELETE ON custody_holders BEGIN SELECT RAISE(ABORT, 'custody_holders is append-only'); END;
    CREATE TRIGGER report_issues_kept BEFORE UPDATE ON report_issues BEGIN SELECT RAISE(ABORT, 'an issued report is never changed'); END;
    CREATE TRIGGER report_issues_nodelete BEFORE DELETE ON report_issues BEGIN SELECT RAISE(ABORT, 'an issued report is never deleted'); END;
    """
}
