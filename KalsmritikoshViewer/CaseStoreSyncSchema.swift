//
//  CaseStoreSyncSchema.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S7 — the case store's third schema version and the table register that turns
//  a case's rows into versioned case events (SyncCore/CaseTransfer.swift) and back.
//
//  v3 adds what this device knows about the others, never about the case's content:
//    sync_peers        devices met through a package or a receipt: own (the same person) or a colleague's; revoked ones
//                      (lost, replaced) stay listed and their later packages are refused
//    sync_packages     every package made or received, with its outcome (sent / applied / refused, with the reason)
//    sync_package_ops  the operation IDs each package carried (what a peer is known to hold)
//    sync_receipts     the signed receipts that came back (the only basis for "delivered")
//    sync_conflicts    competing decisions found on arrival, by a key both devices compute alike
//    sync_held         rows kept aside, never applied silently and never dropped: the other side of a competing
//                      revision, work that depends on it, and rows whose author had no role for them
//    case_sync_resolutions  a person's choice on a conflict — a case row like any other, so it travels to every copy
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated extension CaseStoreSchema {
    static let v3 = """
    CREATE TABLE sync_peers (device_id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, public_key TEXT NOT NULL, platform TEXT NOT NULL,
        kind TEXT NOT NULL CHECK (kind IN ('own','colleague')), person TEXT NOT NULL, first_seen REAL NOT NULL,
        revoked_at REAL, revoked_reason TEXT);
    CREATE TABLE sync_packages (id TEXT PRIMARY KEY NOT NULL, direction TEXT NOT NULL CHECK (direction IN ('sent','received')),
        peer_device TEXT, purpose TEXT NOT NULL, person TEXT NOT NULL, actor TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('sent','applied','refused')), detail TEXT NOT NULL,
        applied INTEGER NOT NULL, duplicates INTEGER NOT NULL, held INTEGER NOT NULL, refused INTEGER NOT NULL, at REAL NOT NULL);
    CREATE TABLE sync_package_cases (package_id TEXT NOT NULL REFERENCES sync_packages(id), case_id TEXT NOT NULL, PRIMARY KEY (package_id, case_id));
    CREATE TABLE sync_package_ops (package_id TEXT NOT NULL REFERENCES sync_packages(id), case_id TEXT NOT NULL, op TEXT NOT NULL,
        PRIMARY KEY (package_id, op));
    CREATE INDEX sync_package_ops_case ON sync_package_ops (case_id, op);
    CREATE TABLE sync_receipts (package_id TEXT PRIMARY KEY NOT NULL REFERENCES sync_packages(id), receiver_device TEXT NOT NULL,
        outcome TEXT NOT NULL CHECK (outcome IN ('applied','refused')), applied INTEGER NOT NULL, duplicates INTEGER NOT NULL,
        held INTEGER NOT NULL, refused INTEGER NOT NULL, reason TEXT, receipt_at REAL NOT NULL, recorded_at REAL NOT NULL);
    CREATE TABLE sync_conflicts (case_id TEXT NOT NULL REFERENCES cases(id), conflict_key TEXT NOT NULL, package_id TEXT NOT NULL,
        tbl TEXT NOT NULL, subject TEXT NOT NULL, local_ops TEXT NOT NULL, incoming_ops TEXT NOT NULL, opened_at REAL NOT NULL,
        PRIMARY KEY (case_id, conflict_key));
    CREATE TABLE sync_held (op TEXT NOT NULL, case_id TEXT NOT NULL, package_id TEXT NOT NULL, tbl TEXT NOT NULL, row_json TEXT NOT NULL,
        reason TEXT NOT NULL CHECK (reason IN ('competing','dependent','role','replaced')), conflict_key TEXT, at REAL NOT NULL,
        PRIMARY KEY (op, package_id));
    CREATE TABLE case_sync_resolutions (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), conflict_key TEXT NOT NULL,
        tbl TEXT NOT NULL, kept_op TEXT NOT NULL, kept_side TEXT NOT NULL CHECK (kept_side IN ('local','incoming')), note TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL);
    CREATE TRIGGER sync_package_ops_kept BEFORE UPDATE ON sync_package_ops BEGIN SELECT RAISE(ABORT, 'sync_package_ops is append-only'); END;
    CREATE TRIGGER sync_package_ops_nodelete BEFORE DELETE ON sync_package_ops BEGIN SELECT RAISE(ABORT, 'sync_package_ops is append-only'); END;
    CREATE TRIGGER sync_receipts_kept BEFORE UPDATE ON sync_receipts BEGIN SELECT RAISE(ABORT, 'a receipt is never changed'); END;
    CREATE TRIGGER sync_receipts_nodelete BEFORE DELETE ON sync_receipts BEGIN SELECT RAISE(ABORT, 'a receipt is never deleted'); END;
    CREATE TRIGGER sync_conflicts_kept BEFORE UPDATE ON sync_conflicts BEGIN SELECT RAISE(ABORT, 'sync_conflicts is append-only'); END;
    CREATE TRIGGER sync_conflicts_nodelete BEFORE DELETE ON sync_conflicts BEGIN SELECT RAISE(ABORT, 'sync_conflicts is append-only'); END;
    CREATE TRIGGER sync_held_kept BEFORE UPDATE ON sync_held BEGIN SELECT RAISE(ABORT, 'sync_held is append-only'); END;
    CREATE TRIGGER sync_held_nodelete BEFORE DELETE ON sync_held BEGIN SELECT RAISE(ABORT, 'sync_held is append-only'); END;
    CREATE TRIGGER case_sync_resolutions_kept BEFORE UPDATE ON case_sync_resolutions BEGIN SELECT RAISE(ABORT, 'case_sync_resolutions is append-only'); END;
    CREATE TRIGGER case_sync_resolutions_nodelete BEFORE DELETE ON case_sync_resolutions BEGIN SELECT RAISE(ABORT, 'case_sync_resolutions is append-only'); END;
    """
}

/// How one table's rows become case events and come back.
nonisolated struct CaseSyncTable: Sendable {
    enum Identity: Sendable {
        /// The row's own UUID column; `seq` (column, scope column) is renumbered when the number is taken here.
        case uuid(String, seq: (String, String)?)
        /// Ordered by a local sequence: identity is the content without the sequence; appended after the rows here.
        case sequenced(String, scope: String)
        /// A fixed key (a revision number, one closure per flag): the same key with other content is a competing decision.
        case keyed([String])
        /// case_members: a role given, unless a later recorded removal took it away.
        case member
        /// coverage_index with its coverage_records, renumbered together.
        case coverage
    }

    let name: String
    /// WHERE clause selecting the case's rows (one `?` = the case ID).
    let filter: String
    let identity: Identity
    /// The column naming who did it (nil: written with a row that names its author).
    let actor: String?
    /// The column with when it was done (for the role check at that time).
    let time: String?
    /// What the author needed (the shared rule, CaseAccessRole.operations).
    let operation: @Sendable ([String: SyncValue]) -> CaseAccessOperation?
    /// For decisions whose newest row is in force: the subject two devices may decide differently while apart.
    let subject: (@Sendable ([String: SyncValue]) -> String?)?
    /// An encrypted file the row refers to: (file column, SHA-256 column).
    let object: (String, String)?

    static let inEvidence = "evidence_id IN (SELECT id FROM evidence WHERE case_id = ?)"

    static func t(_ r: [String: SyncValue], _ k: String) -> String { r[k]?.text ?? "" }
    static func n(_ r: [String: SyncValue], _ k: String) -> Int64 { if case .int(let v) = r[k] { return v }; return 0 }

    static func op(_ o: CaseAccessOperation) -> @Sendable ([String: SyncValue]) -> CaseAccessOperation? { { _ in o } }

    static func make(_ name: String, _ filter: String, _ identity: Identity, actor: String? = "actor", time: String? = "at",
                     _ operation: @escaping @Sendable ([String: SyncValue]) -> CaseAccessOperation?,
                     subject: (@Sendable ([String: SyncValue]) -> String?)? = nil, object: (String, String)? = nil) -> CaseSyncTable {
        CaseSyncTable(name: name, filter: filter, identity: identity, actor: actor, time: time, operation: operation, subject: subject, object: object)
    }

    /// In the order rows are inserted (a row's parents first).
    static let all: [CaseSyncTable] = caseTables + evidenceTables + workTables + decisionTables

    static let caseTables: [CaseSyncTable] = [
        make("cases", "id = ?", .uuid("id", seq: nil), actor: nil, time: nil, op(.administer)),
        make("case_revisions", "case_id = ?", .keyed(["case_id", "revision"]), op(.administer)),
        make("case_members", "case_id = ?", .member, actor: "granted_by", time: "granted_at", op(.administer)),
        make("case_events", "case_id = ?", .uuid("id", seq: ("seq", "case_id")), op(.read)),
        make("case_tasks", "case_id = ?", .uuid("id", seq: nil), op(.work)),
    ]

    static let evidenceTables: [CaseSyncTable] = [
        // The collector is a label typed at capture; the person who admitted the item is the "received" custody event's actor.
        make("evidence", "case_id = ?", .uuid("id", seq: nil), actor: nil, time: nil, { _ in .contribute }),
        make("source_versions", inEvidence, .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }, object: ("object_file", "sha256")),
        make("derivatives", inEvidence, .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }, object: ("object_file", "sha256")),
        make("custody_events", inEvidence, .uuid("id", seq: ("seq", "evidence_id")), op(.contribute)),
        make("text_versions", inEvidence, .uuid("id", seq: nil), op(.contribute)),
        make("passages", inEvidence, .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }),
        // v6 (W1): transcriptions waiting for a person and the decisions that made one case text — after the text versions
        // a decision points at. Two devices deciding the same place while apart is a competing decision.
        make("reading_revisions", inEvidence, .uuid("id", seq: nil), op(.work)),
        make("reading_decisions", inEvidence, .uuid("id", seq: nil), op(.work),
             subject: { r in t(r, "evidence_id") + "/v" + String(n(r, "version")) + "/p" + String(n(r, "part")) + "/" + t(r, "pages_key") }),
        make("evidence_settings", inEvidence, .sequenced("seq", scope: "evidence_id"), op(.work),
             subject: { r in t(r, "evidence_id") + "/" + t(r, "setting") }),
        make("coverage_index", "case_id = ?", .coverage, actor: nil, time: nil, { _ in nil }),
    ]

    static let workTables: [CaseSyncTable] = [
        make("people", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("chronology", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("requests", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("request_items", "request_id IN (SELECT id FROM requests WHERE case_id = ?)", .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }),
        // v7 (W7): a draft closed without approving text — no readable text, or a better copy requested — after the
        // requests it names.
        make("reading_outcomes", inEvidence, .uuid("id", seq: nil), op(.work),
             subject: { r in t(r, "evidence_id") + "/v" + String(n(r, "version")) + "/p" + String(n(r, "part")) + "/" + t(r, "pages_key") }),
        make("request_events", "request_id IN (SELECT id FROM requests WHERE case_id = ?)", .uuid("id", seq: ("seq", "request_id")),
             { r in t(r, "action") == "itemReceived" ? .contribute : .work },
             subject: { r in t(r, "action") == "itemReceived" ? nil : t(r, "request_id") }),
        make("conflicts", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("conflict_events", "conflict_id IN (SELECT id FROM conflicts WHERE case_id = ?)", .uuid("id", seq: ("seq", "conflict_id")), op(.work),
             subject: { r in ["resolved", "reopened"].contains(t(r, "action")) ? t(r, "conflict_id") : nil }),
        make("enquiries", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("enquiry_events", "enquiry_id IN (SELECT id FROM enquiries WHERE case_id = ?)", .uuid("id", seq: ("seq", "enquiry_id")), op(.work),
             subject: { r in t(r, "enquiry_id") }),
        make("findings", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("finding_revisions", "finding_id IN (SELECT id FROM findings WHERE case_id = ?)", .keyed(["finding_id", "revision"]), op(.work)),
        // Professional job records (v4): the record, its revisions (a fixed revision number: competing ones are kept).
        make("job_records", "case_id = ?", .uuid("id", seq: nil), op(.work)),
        make("job_record_revisions", "record_id IN (SELECT id FROM job_records WHERE case_id = ?)", .keyed(["record_id", "revision"]), op(.work)),
        make("citations", "case_id = ?", .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }),
        make("review_flags", "case_id = ?", .uuid("id", seq: nil), actor: nil, time: nil, { _ in nil }),
        make("review_flag_closures", "flag_id IN (SELECT id FROM review_flags WHERE case_id = ?)", .keyed(["flag_id"]), op(.work)),
    ]

    static let decisionTables: [CaseSyncTable] = [
        make("identity_decisions", "case_id = ?", .uuid("id", seq: nil), op(.review),
             subject: { r in [t(r, "person_a"), t(r, "person_b")].sorted().joined(separator: "/") }),
        make("finding_decisions", "finding_id IN (SELECT id FROM findings WHERE case_id = ?)", .uuid("id", seq: nil), op(.review),
             subject: { r in t(r, "finding_id") + "/r" + String(n(r, "revision")) }),
        make("work_products", "case_id = ?", .sequenced("seq", scope: "case_id"), { r in t(r, "state") == "reviewed" ? .review : .work },
             subject: { r in t(r, "job_id") }),
        make("job_record_decisions", "record_id IN (SELECT id FROM job_records WHERE case_id = ?)", .uuid("id", seq: nil), op(.review),
             subject: { r in t(r, "record_id") + "/r" + String(n(r, "revision")) }),
        make("case_stages", "case_id = ?", .sequenced("seq", scope: "case_id"), op(.administer), subject: { r in t(r, "case_id") }),
        make("custody_holders", inEvidence, .sequenced("seq", scope: "evidence_id"), op(.work), subject: { r in t(r, "evidence_id") }),
        make("report_issues", "case_id = ?", .uuid("id", seq: nil), op(.export),
             subject: { r in "v" + String(n(r, "version")) }, object: ("object_file", "sha256")),
        make("case_sync_resolutions", "case_id = ?", .uuid("id", seq: nil), op(.read)),
    ]

    static func named(_ name: String) -> CaseSyncTable? { all.first { $0.name == name } }
}
