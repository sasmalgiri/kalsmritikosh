//
//  CaseStore.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 "Minimum shared data contract" — the phone's own WRITABLE, ENCRYPTED case
//  store (standalone S1–S2). It is a separate place from everything the companion keeps:
//    • personal sync      — the chosen folder + CompanionDrafts/archives/<store ID>/ (SyncLibrary)
//    • recipient packages — read-only snapshots opened in place (SnapshotLedger), never imported here
//    • the demo           — the bundled fictional sample, in memory (ViewerSample)
//    • this store         — Application Support/StandaloneCases/: cases.sqlite (SQLCipher, a random 256-bit key kept in
//                            this device's keychain) and objects/*.kenc (every received original and derivative,
//                            AES-GCM in bound chunks with a key derived from the same key).
//  Every read and write names a case (or the safe inbox) and an actor; the actor's role in that case is checked here
//  with the SHARED rule (CaseAccessRole.operations, SyncCore/CaseDomain). A missing or unreadable case is an explicit
//  unavailable result that keeps the intended query; a search never widens to other cases. Records carry the immutable
//  case id, record id, source version, actor, scope, role, revision and time (`CaseRecordContext`).
//
//  Recovery is deliberate: a missing key never recreates the store or deletes it (the store says "key missing" and
//  waits for the person's recovery kit — the key sealed with a passphrase they chose); a migration copies the file first
//  and runs in one transaction; a write interrupted by a crash is finished or rolled back once at the next open.
//

import Foundation
import CryptoKit
import Security
import SQLCipher
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh   // the Mac test target compiles this file too; SyncCore's types come from the app module there
#endif

// MARK: - Contract types

/// Who is acting (a name on this device; the role comes from the case's members).
nonisolated struct CaseActor: Sendable, Equatable, Hashable, Codable {
    let name: String
}

/// The immutable context every record carries through reads, writes and export (§7).
nonisolated struct CaseRecordContext: Sendable, Equatable, Codable {
    let caseID: UUID?          // nil = the safe inbox (not yet assigned to a case)
    let recordID: UUID
    let sourceVersionID: UUID?
    let actor: String
    let scope: String
    let role: String
    let revision: Int
    let timestamp: Date
}

/// Why something is unavailable — always said, never an empty list.
nonisolated enum CaseUnavailableReason: String, Sendable, Equatable, Codable {
    case caseMissing, recordMissing, notPermitted, keyMissing, storeUnreadable, migrationFailed, lowStorage, interrupted
    /// The case is closed: its work, material and reports wait until someone who administers it reopens it.
    case caseClosed
    /// Something required is not given (a reason, a statement, an approval) — `intended` names it.
    case incomplete
}

nonisolated struct CaseUnavailable: Error, Sendable, Equatable {
    let reason: CaseUnavailableReason
    /// What the person asked for (a search, a case, a record), kept so it can be retried as it was.
    let intended: String?
}

/// The result of every store call: available, or unavailable with the reason and the intended query.
nonisolated enum CaseOutcome<T: Sendable>: Sendable {
    case available(T)
    case unavailable(CaseUnavailable)

    var value: T? { if case .available(let v) = self { return v }; return nil }
    var unavailable: CaseUnavailable? { if case .unavailable(let u) = self { return u }; return nil }
}

/// A case's context, as chosen at creation (S1) — kept with the case, one revision per change.
nonisolated struct CaseSetup: Sendable, Equatable, Codable {
    var title: String
    var question: String
    var personaID: String
    var assignmentID: String?
    /// Explicit — never the device's region (CaseCountry.normalized; "unspecified" until the person says).
    var country: String
    var jurisdictions: [CaseJurisdictionRef]
    var templateID: String?
    var owner: String
    var scope: String
    var recipients: [String]
    var exclusions: String
}

nonisolated struct StandaloneCase: Sendable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    let createdBy: String
    let revision: Int
    let setup: CaseSetup
    let role: CaseAccessRole
}

nonisolated struct CaseLogEntry: Sendable, Equatable {
    let seq: Int
    let action: String
    let actor: String
    let role: String
    let at: Date
    let timeZone: String
    let detail: String
}

// MARK: - Key storage (injectable)

nonisolated protocol CaseStoreKeyring: Sendable {
    func load() throws -> Data?
    func save(_ key: Data) throws
}

/// The device keychain: this device only, after first unlock (the store is opened in the background for recovery).
nonisolated struct KeychainCaseKeyring: CaseStoreKeyring {
    let service: String
    init(service: String = "kalsmritikosh.standalone.caseStore.key") { self.service = service }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "store"]
    }
    func load() throws -> Data? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let rc = SecItemCopyMatching(q as CFDictionary, &out)
        if rc == errSecItemNotFound { return nil }
        guard rc == errSecSuccess else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        return out as? Data
    }
    func save(_ key: Data) throws {
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = key
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
    }
}

/// A test keyring (and a clean profile: empty).
nonisolated final class MemoryCaseKeyring: CaseStoreKeyring, @unchecked Sendable {
    private let lock = NSLock()
    private var key: Data?
    init(_ key: Data? = nil) { self.key = key }
    func load() throws -> Data? { lock.withLock { key } }
    func save(_ key: Data) throws { lock.withLock { self.key = key } }
}

/// The deliberate recovery path: the store key sealed with a passphrase the person chooses, saved where they choose.
nonisolated struct CaseStoreRecoveryKit: Codable, Sendable, Equatable {
    var format = 1
    let salt: String
    let rounds: Int
    let sealedKey: String
    static let info = "kalsmritikosh.standalone.caseStore.recovery"

    static func make(key: Data, passphrase: String, rounds: Int = SyncCrypto.defaultRounds) throws -> CaseStoreRecoveryKit {
        let salt = SyncCrypto.randomSalt()
        let wrap = try SyncCrypto.derivedKey(passphrase: passphrase, salt: salt, rounds: rounds, info: info)
        return CaseStoreRecoveryKit(salt: salt.base64EncodedString(), rounds: rounds,
                                    sealedKey: try SyncCrypto.seal(key, key: wrap).base64EncodedString())
    }

    func open(passphrase: String) throws -> Data {
        guard let salt = Data(base64Encoded: salt), let sealed = Data(base64Encoded: sealedKey) else {
            throw CaseUnavailable(reason: .storeUnreadable, intended: nil)
        }
        let wrap = try SyncCrypto.derivedKey(passphrase: passphrase, salt: salt, rounds: rounds, info: Self.info)
        return try SyncCrypto.open(sealed, key: wrap)
    }
}

/// Test-only failure points (a task-local: no launch argument or setting reaches it).
nonisolated struct CaseStoreFaults: Sendable {
    enum Point: Sendable, Hashable { case migrationStep, afterStaging, afterObjectCommit, lowStorage, reportWrite
        /// S7: a transfer stopped after its originals were stored and before its rows; a key rotation stopped part-way.
        case transferAfterObjects, rotationAfterObjects, rotationAfterRekey, rotationAfterKeySaved
        /// W1: a reading draft's save, or an approval, stopped before its commit (out of space, a crash).
        case draftWrite, approvalWrite }
    let points: Set<Point>
    init(_ p: Point...) { points = Set(p) }
    @TaskLocal static var current: CaseStoreFaults?
    static func hit(_ p: Point) -> Bool { current?.points.contains(p) == true }
}

/// What a simulated crash throws: the call stops where it is, as the process would.
nonisolated struct CaseStoreSimulatedCrash: Error, Equatable {}

/// S1 — the template suggested for a new case: the profession's first pilot job (Appendix A, §8 order). It is a general
/// workflow, never a validated local procedure; the person confirms it. Writers (no Appendix A journey) get none.
nonisolated enum CaseTemplateSuggestion {
    static let intakeJobs: [String: String] = [
        WorkPersona.investigator.rawValue: "inv.case-intake", WorkPersona.lawyer.rawValue: "law.matter-intake",
        WorkPersona.compliance.rawValue: "hr.complaint-intake", WorkPersona.forensicAccountant.rawValue: "fa.engagement",
        WorkPersona.siu.rawValue: "siu.claim-intake", WorkPersona.journalist.rawValue: "jrn.story-intake",
        WorkPersona.researcher.rawValue: "res.protocol", WorkPersona.genealogist.rawValue: "gen.research-plan",
        WorkPersona.individual.rawValue: "ind.personal-records",
    ]
    static func suggested(forPersona personaID: String) -> String? { intakeJobs[personaID] }
}

// MARK: - SQL (raw sqlite3, as the rest of the project)

/// One connection (SQLITE_OPEN_FULLMUTEX), used by the CaseStore actor; tests read it for the append-only checks.
nonisolated final class CaseSQL: @unchecked Sendable {
    enum Value: Sendable, Equatable { case null, int(Int64), real(Double), text(String) }
    private(set) var db: OpaquePointer?

    init(path: String, key: Data) throws {
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(db); db = nil
            throw CaseUnavailable(reason: .storeUnreadable, intended: nil)
        }
        let hex = key.map { String(format: "%02x", $0) }.joined()
        guard sqlite3_exec(db, "PRAGMA key = \"x'\(hex)'\";", nil, nil, nil) == SQLITE_OK,
              (try? query("SELECT count(*) FROM sqlite_master;")) != nil else {
            sqlite3_close(db); db = nil
            throw CaseUnavailable(reason: .storeUnreadable, intended: nil)
        }
        try exec("PRAGMA foreign_keys = ON;")
        try exec("PRAGMA journal_mode = DELETE;")
    }

    deinit { sqlite3_close(db) }

    func exec(_ sql: String, _ binds: [Value] = []) throws {
        if binds.isEmpty, !sql.contains("?") {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
            return
        }
        _ = try run(sql, binds, collect: false)
    }

    func query(_ sql: String, _ binds: [Value] = []) throws -> [[Value]] { try run(sql, binds, collect: true) }

    private func failure() -> CaseUnavailable {
        CaseUnavailable(reason: .storeUnreadable, intended: db.map { String(cString: sqlite3_errmsg($0)) })
    }

    private func run(_ sql: String, _ binds: [Value], collect: Bool) throws -> [[Value]] {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK, let stmt = st else { sqlite3_finalize(st); throw failure() }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, b) in binds.enumerated() {
            let idx = Int32(i + 1)
            switch b {
            case .null: sqlite3_bind_null(stmt, idx)
            case .int(let n): sqlite3_bind_int64(stmt, idx, n)
            case .real(let r): sqlite3_bind_double(stmt, idx, r)
            case .text(let t): sqlite3_bind_text(stmt, idx, t, -1, transient)
            }
        }
        var rows: [[Value]] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw failure() }
            guard collect else { continue }
            var row: [Value] = []
            for c in 0..<sqlite3_column_count(stmt) {
                switch sqlite3_column_type(stmt, c) {
                case SQLITE_NULL: row.append(.null)
                case SQLITE_INTEGER: row.append(.int(sqlite3_column_int64(stmt, c)))
                case SQLITE_FLOAT: row.append(.real(sqlite3_column_double(stmt, c)))
                default: row.append(.text(sqlite3_column_text(stmt, c).map { String(cString: $0) } ?? ""))
                }
            }
            rows.append(row)
        }
        return rows
    }
}

nonisolated extension Array where Element == CaseSQL.Value {
    func s(_ i: Int) -> String? { if case .text(let t) = self[i] { return t }; return nil }
    func i(_ i: Int) -> Int? { if case .int(let n) = self[i] { return Int(n) }; return nil }
    func d(_ i: Int) -> Double? {
        switch self[i] { case .real(let r): return r; case .int(let n): return Double(n); default: return nil }
    }
    func date(_ i: Int) -> Date? { d(i).map { Date(timeIntervalSince1970: $0) } }
}

// MARK: - Schema (versioned; each version in one transaction after a rollback copy)

nonisolated enum CaseStoreSchema {
    static let migrations: [(Int, String)] = [(1, v1), (2, v2), (3, v3), (4, v4), (5, v5), (6, v6), (7, v7)]
    static var latest: Int { migrations.last?.0 ?? 0 }

    static let v1 = """
    CREATE TABLE store_info (k TEXT PRIMARY KEY NOT NULL, v TEXT NOT NULL);
    CREATE TABLE cases (id TEXT PRIMARY KEY NOT NULL, created_at REAL NOT NULL, created_by TEXT NOT NULL, created_tz TEXT NOT NULL);
    CREATE TABLE case_revisions (
        case_id TEXT NOT NULL REFERENCES cases(id), revision INTEGER NOT NULL CHECK (revision >= 1),
        title TEXT NOT NULL, question TEXT NOT NULL, persona_id TEXT NOT NULL, assignment_id TEXT,
        country TEXT NOT NULL CHECK (length(trim(country)) > 0), jurisdictions_json TEXT NOT NULL, template_id TEXT,
        owner TEXT NOT NULL, scope TEXT NOT NULL, recipients_json TEXT NOT NULL, exclusions TEXT NOT NULL,
        actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL, PRIMARY KEY (case_id, revision));
    CREATE TABLE case_members (case_id TEXT NOT NULL REFERENCES cases(id), actor TEXT NOT NULL, role TEXT NOT NULL,
        granted_at REAL NOT NULL, granted_by TEXT NOT NULL, PRIMARY KEY (case_id, actor, role));
    CREATE TABLE case_events (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), seq INTEGER NOT NULL,
        revision INTEGER NOT NULL, action TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, detail TEXT NOT NULL,
        at REAL NOT NULL, tz TEXT NOT NULL, UNIQUE (case_id, seq));
    CREATE TABLE case_workspace (case_id TEXT NOT NULL REFERENCES cases(id), k TEXT NOT NULL, v TEXT NOT NULL,
        PRIMARY KEY (case_id, k));
    CREATE TABLE case_tasks (id TEXT PRIMARY KEY NOT NULL, case_id TEXT NOT NULL REFERENCES cases(id), text TEXT NOT NULL,
        actor TEXT NOT NULL, at REAL NOT NULL);
    CREATE TABLE evidence (id TEXT PRIMARY KEY NOT NULL, case_id TEXT REFERENCES cases(id), kind TEXT NOT NULL
        CHECK (kind IN ('scan','file','photo','video','audio')), title TEXT NOT NULL, origin TEXT NOT NULL, collector TEXT NOT NULL,
        acquired_at REAL NOT NULL, acquired_tz TEXT NOT NULL, location_json TEXT, raw_camera_original INTEGER NOT NULL,
        capture_note TEXT NOT NULL, page_count INTEGER, duration_seconds REAL, consent TEXT, created_at REAL NOT NULL);
    CREATE TABLE source_versions (id TEXT PRIMARY KEY NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id),
        version INTEGER NOT NULL, part INTEGER NOT NULL, object_file TEXT NOT NULL, sha256 TEXT NOT NULL CHECK (length(sha256) = 64),
        byte_size INTEGER NOT NULL, created_at REAL NOT NULL, UNIQUE (evidence_id, version, part));
    CREATE TABLE derivatives (id TEXT PRIMARY KEY NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id),
        source_version_id TEXT NOT NULL, kind TEXT NOT NULL CHECK (kind IN ('scanPDF','ocrText','transcript')),
        object_file TEXT NOT NULL, sha256 TEXT NOT NULL, byte_size INTEGER NOT NULL, created_at REAL NOT NULL);
    CREATE TABLE custody_events (id TEXT PRIMARY KEY NOT NULL, evidence_id TEXT NOT NULL REFERENCES evidence(id), case_id TEXT,
        seq INTEGER NOT NULL, action TEXT NOT NULL, actor TEXT NOT NULL, role TEXT NOT NULL, at REAL NOT NULL, tz TEXT NOT NULL,
        detail TEXT NOT NULL, UNIQUE (evidence_id, seq));
    CREATE TRIGGER case_revisions_kept BEFORE UPDATE ON case_revisions BEGIN SELECT RAISE(ABORT, 'case_revisions is append-only'); END;
    CREATE TRIGGER case_revisions_nodelete BEFORE DELETE ON case_revisions BEGIN SELECT RAISE(ABORT, 'case_revisions is append-only'); END;
    CREATE TRIGGER case_events_kept BEFORE UPDATE ON case_events BEGIN SELECT RAISE(ABORT, 'case_events is append-only'); END;
    CREATE TRIGGER case_events_nodelete BEFORE DELETE ON case_events BEGIN SELECT RAISE(ABORT, 'case_events is append-only'); END;
    CREATE TRIGGER cases_fixed BEFORE UPDATE ON cases BEGIN SELECT RAISE(ABORT, 'a case id is never changed'); END;
    CREATE TRIGGER source_versions_kept BEFORE UPDATE ON source_versions BEGIN SELECT RAISE(ABORT, 'source_versions is append-only'); END;
    CREATE TRIGGER source_versions_nodelete BEFORE DELETE ON source_versions BEGIN SELECT RAISE(ABORT, 'source_versions is append-only'); END;
    CREATE TRIGGER custody_kept BEFORE UPDATE ON custody_events BEGIN SELECT RAISE(ABORT, 'custody_events is append-only'); END;
    CREATE TRIGGER custody_nodelete BEFORE DELETE ON custody_events BEGIN SELECT RAISE(ABORT, 'custody_events is append-only'); END;
    CREATE TRIGGER evidence_fixed BEFORE UPDATE OF id, kind, origin, collector, acquired_at, acquired_tz, raw_camera_original, created_at ON evidence
    BEGIN SELECT RAISE(ABORT, 'a received item is never edited'); END;
    CREATE TRIGGER evidence_assign_once BEFORE UPDATE OF case_id ON evidence WHEN OLD.case_id IS NOT NULL
    BEGIN SELECT RAISE(ABORT, 'an item leaves the inbox once; it is never moved between cases'); END;
    """
}

// MARK: - The store

nonisolated enum CaseStoreState: Sendable, Equatable {
    case ready
    case unavailable(CaseUnavailableReason)
}

actor CaseStore {
    let root: URL
    let keyring: any CaseStoreKeyring
    private var sql: CaseSQL?
    private var fileKey: SymmetricKey?
    private(set) var state: CaseStoreState = .unavailable(.keyMissing)
    /// The rollback copy kept from the last migration (nil when none was needed).
    private(set) var lastRollbackCopy: URL?
    /// What the last open's recovery did: admissions finished after an interruption, staged parts removed.
    var lastRecovery: (finished: Int, discarded: Int) = (0, 0)
    /// Restricted items left out of what is being written for one person (a report preview, a record's notes): set and
    /// cleared inside one synchronous call (CaseStoreRestricted.swift), so no other call ever sees it.
    var hidingEvidence: Set<String> = []

    static let databaseName = "cases.sqlite"
    var databaseURL: URL { root.appendingPathComponent(Self.databaseName) }
    var objectsURL: URL { root.appendingPathComponent("objects", isDirectory: true) }
    var stagingURL: URL { root.appendingPathComponent("staging", isDirectory: true) }
    var scansURL: URL { root.appendingPathComponent("scans", isDirectory: true) }
    /// The scans folder, readable from the screens without a hop (the root never changes).
    nonisolated var scansFolder: URL { root.appendingPathComponent("scans", isDirectory: true) }

    init(root: URL, keyring: any CaseStoreKeyring) {
        self.root = root
        self.keyring = keyring
    }

    /// Application Support/StandaloneCases — apart from CompanionDrafts (personal sync) and every snapshot.
    static func standardRoot() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return base.appendingPathComponent("StandaloneCases", isDirectory: true)
    }

    /// Open (and create on first use). A missing key with an existing store is `keyMissing` — nothing is recreated or
    /// deleted; `installRecoveryKit` is the way back.
    @discardableResult
    func open() -> CaseStoreState {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            for d in [objectsURL, stagingURL, scansURL] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
            #if os(iOS)
            try? (root as NSURL).setResourceValue(URLFileProtection.complete, forKey: .fileProtectionKey)
            #endif
        } catch {
            state = .unavailable(.storeUnreadable); return state
        }
        let exists = fm.fileExists(atPath: databaseURL.path)
        var key: Data?
        do { key = try keyring.load() } catch { state = .unavailable(.keyMissing); return state }
        if key == nil {
            guard !exists else { state = .unavailable(.keyMissing); return state }
            var bytes = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { state = .unavailable(.keyMissing); return state }
            let fresh = Data(bytes)
            do { try keyring.save(fresh) } catch { state = .unavailable(.keyMissing); return state }
            key = fresh
        }
        guard let loaded = key else { state = .unavailable(.keyMissing); return state }
        // S7: a key rotation stopped part-way is finished or abandoned here, once, before the store is opened.
        let storeKey = exists ? finishKeyRotation(loaded) : loaded
        do {
            let db = try CaseSQL(path: databaseURL.path, key: storeKey)
            try migrate(db)
            sql = db
            fileKey = Self.filesKey(for: storeKey)
            state = .ready
            recoverInterruptedWrites()
        } catch let u as CaseUnavailable {
            sql = nil; state = .unavailable(u.reason)
        } catch {
            sql = nil; state = .unavailable(.storeUnreadable)
        }
        return state
    }

    func close() { sql = nil; fileKey = nil; state = .unavailable(.keyMissing) }

    /// The key for objects/ and staging plans, derived from the store key.
    nonisolated static func filesKey(for storeKey: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: storeKey), info: Data("kalsmritikosh.caseStore.files".utf8), outputByteCount: 32)
    }

    /// The recovery kit for the open store's key (the person saves it somewhere of their choosing).
    func recoveryKit(passphrase: String) throws -> CaseStoreRecoveryKit {
        guard state == .ready, let key = try keyring.load() else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        let kit = try CaseStoreRecoveryKit.make(key: key, passphrase: passphrase)
        // S7: a kit made after the last key rotation is current (an earlier one no longer opens the store).
        if let db = sql { try? db.exec("INSERT INTO store_info (k, v) VALUES ('recovery_kit_at', ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v;",
                                       [.text(String(Date().timeIntervalSince1970))]) }
        return kit
    }

    /// Restore the key from a recovery kit (a clean profile, a replacement device). The key is checked against the
    /// store before it is kept; a wrong passphrase or another store's kit changes nothing.
    func installRecoveryKit(_ kit: CaseStoreRecoveryKit, passphrase: String) -> CaseStoreState {
        guard let key = try? kit.open(passphrase: passphrase) else { return .unavailable(.keyMissing) }
        guard (try? CaseSQL(path: databaseURL.path, key: key)) != nil else { return .unavailable(.keyMissing) }
        do { try keyring.save(key) } catch { return .unavailable(.keyMissing) }
        return open()
    }

    // MARK: Migration

    private func migrate(_ db: CaseSQL) throws {
        let current = try db.query("PRAGMA user_version;").first?.i(0) ?? 0
        guard current < CaseStoreSchema.latest else { return }
        // A rollback copy before any change (a store with tables only; a brand-new file needs none).
        if current > 0 {
            let copy = root.appendingPathComponent("\(Self.databaseName).before-v\(CaseStoreSchema.latest)")
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: databaseURL, to: copy)
            lastRollbackCopy = copy
        }
        // Foreign keys are checked once at the end instead of per statement (v4 rebuilds a table other rows refer to —
        // SQLite's documented table-rebuild procedure); any dangling reference then refuses the whole migration.
        try db.exec("PRAGMA foreign_keys = OFF;")
        defer { try? db.exec("PRAGMA foreign_keys = ON;") }
        try db.exec("BEGIN IMMEDIATE;")
        do {
            for (version, script) in CaseStoreSchema.migrations where version > current {
                try db.exec("SAVEPOINT m\(version);")
                try db.exec(script)
                if CaseStoreFaults.hit(.migrationStep) { throw CaseUnavailable(reason: .migrationFailed, intended: nil) }
                try db.exec("RELEASE m\(version);")
                try db.exec("PRAGMA user_version = \(version);")
            }
            guard try db.query("PRAGMA foreign_key_check;").isEmpty else { throw CaseUnavailable(reason: .migrationFailed, intended: "foreign keys") }
            try db.exec("COMMIT;")
        } catch {
            try? db.exec("ROLLBACK;")
            throw CaseUnavailable(reason: .migrationFailed, intended: nil)
        }
    }

    // MARK: Access (the shared rule)

    private func ready() throws -> CaseSQL {
        guard let sql, state == .ready else {
            if case .unavailable(let r) = state { throw CaseUnavailable(reason: r, intended: nil) }
            throw CaseUnavailable(reason: .storeUnreadable, intended: nil)
        }
        return sql
    }

    /// The actor's strongest role in the case, or nil (no access). A case that does not exist is `caseMissing`.
    func role(of actor: CaseActor, in caseID: UUID) throws -> CaseAccessRole? {
        let db = try ready()
        guard try !db.query("SELECT 1 FROM cases WHERE id = ?;", [.text(caseID.uuidString)]).isEmpty else {
            throw CaseUnavailable(reason: .caseMissing, intended: caseID.uuidString)
        }
        let roles = try db.query("SELECT role FROM case_members WHERE case_id = ? AND actor = ?;", [.text(caseID.uuidString), .text(actor.name)])
            .compactMap { $0.s(0).flatMap(CaseAccessRole.init(rawValue:)) }
        return roles.max { $0.operations.count < $1.operations.count }
    }

    /// Checked at every entry point: the actor may do `operation` in the case now (CaseAccessRole.operations, shared).
    func require(_ operation: CaseAccessOperation, _ actor: CaseActor, _ caseID: UUID, intended: String? = nil) throws -> CaseAccessRole {
        do {
            guard let r = try role(of: actor, in: caseID), r.operations.contains(operation) else {
                throw CaseUnavailable(reason: .notPermitted, intended: intended)
            }
            // inv.closure — a closed case keeps its record; changing its work or issuing from it waits for a reopening.
            if [.contribute, .work, .export].contains(operation), try isClosed(caseID) {
                throw CaseUnavailable(reason: .caseClosed, intended: intended)
            }
            return r
        } catch let u as CaseUnavailable {
            throw CaseUnavailable(reason: u.reason, intended: intended ?? u.intended)
        }
    }

    static func zone() -> String { TimeZone.current.identifier }

    // MARK: Cases (S1)

    static func encode<T: Encodable>(_ v: T) -> String {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        return (try? e.encode(v)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    /// Create a case: identity, first context revision, the owner's membership and the opening log line — one transaction.
    func createCase(_ setup: CaseSetup, by actor: CaseActor, at date: Date = Date()) -> CaseOutcome<StandaloneCase> {
        do {
            let db = try ready()
            let title = setup.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let question = setup.question.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !(title.isEmpty && question.isEmpty), !setup.personaID.isEmpty else {
                return .unavailable(CaseUnavailable(reason: .recordMissing, intended: "title or question"))
            }
            var s = setup
            s.title = title.isEmpty ? question : title
            s.question = question
            s.country = CaseCountry.normalized(setup.country)
            s.owner = setup.owner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? actor.name : setup.owner
            let id = UUID()
            let tz = Self.zone()
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try db.exec("INSERT INTO cases (id, created_at, created_by, created_tz) VALUES (?,?,?,?);",
                            [.text(id.uuidString), .real(date.timeIntervalSince1970), .text(actor.name), .text(tz)])
                try insertRevision(db, id, 1, s, actor, s.owner == actor.name ? .owner : .investigator, date)
                // The named owner owns the case; a creator who named someone else works in it as an investigator.
                var members = [(s.owner, CaseAccessRole.owner)]
                if s.owner != actor.name { members.append((actor.name, .investigator)) }
                for (who, role) in members {
                    try db.exec("INSERT INTO case_members (case_id, actor, role, granted_at, granted_by) VALUES (?,?,?,?,?);",
                                [.text(id.uuidString), .text(who), .text(role.rawValue), .real(date.timeIntervalSince1970), .text(actor.name)])
                }
                let creatorRole: CaseAccessRole = s.owner == actor.name ? .owner : .investigator
                try appendEvent(db, id, revision: 1, action: "created", actor: actor, role: creatorRole,
                                detail: "profession \(s.personaID); assignment \(s.assignmentID ?? "-"); country \(s.country)", at: date)
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); throw error }
            return .available(StandaloneCase(id: id, createdAt: date, createdBy: actor.name, revision: 1, setup: s,
                                             role: s.owner == actor.name ? .owner : .investigator))
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    private func insertRevision(_ db: CaseSQL, _ id: UUID, _ revision: Int, _ s: CaseSetup, _ actor: CaseActor, _ role: CaseAccessRole, _ date: Date) throws {
        try db.exec("""
            INSERT INTO case_revisions (case_id, revision, title, question, persona_id, assignment_id, country, jurisdictions_json, template_id,
                owner, scope, recipients_json, exclusions, actor, role, at, tz) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.text(id.uuidString), .int(Int64(revision)), .text(s.title), .text(s.question), .text(s.personaID),
                  s.assignmentID.map { .text($0) } ?? .null, .text(s.country), .text(CaseJurisdictionRef.encodeList(s.jurisdictions)),
                  s.templateID.map { .text($0) } ?? .null, .text(s.owner), .text(s.scope), .text(Self.encode(s.recipients)),
                  .text(s.exclusions), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970), .text(Self.zone())])
    }

    func appendEvent(_ db: CaseSQL, _ caseID: UUID, revision: Int, action: String, actor: CaseActor, role: CaseAccessRole,
                             detail: String, at date: Date) throws {
        let seq = (try db.query("SELECT COALESCE(MAX(seq), 0) FROM case_events WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0) + 1
        try db.exec("INSERT INTO case_events (id, case_id, seq, revision, action, actor, role, detail, at, tz) VALUES (?,?,?,?,?,?,?,?,?,?);",
                    [.text(UUID().uuidString), .text(caseID.uuidString), .int(Int64(seq)), .int(Int64(revision)), .text(action),
                     .text(actor.name), .text(role.rawValue), .text(detail), .real(date.timeIntervalSince1970), .text(Self.zone())])
    }

    /// Change a case's context: a new revision (the earlier ones stay), only for someone who administers the case.
    func reviseCase(_ caseID: UUID, _ setup: CaseSetup, by actor: CaseActor, reason: String, at date: Date = Date()) -> CaseOutcome<StandaloneCase> {
        do {
            let role = try require(.administer, actor, caseID)
            let db = try ready()
            var s = setup
            s.country = CaseCountry.normalized(setup.country)
            let next = (try db.query("SELECT MAX(revision) FROM case_revisions WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0) + 1
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try insertRevision(db, caseID, next, s, actor, role, date)
                try appendEvent(db, caseID, revision: next, action: "contextChanged", actor: actor, role: role, detail: reason, at: date)
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); throw error }
            return openCase(caseID, as: actor)
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    /// The cases this actor may open (each with its newest revision and the actor's role). Never another person's.
    func cases(for actor: CaseActor) -> CaseOutcome<[StandaloneCase]> {
        do {
            let db = try ready()
            let ids = try db.query("SELECT DISTINCT case_id FROM case_members WHERE actor = ? ORDER BY case_id;", [.text(actor.name)])
                .compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }
            var out: [StandaloneCase] = []
            for id in ids { if let c = openCase(id, as: actor).value { out.append(c) } }
            return .available(out.sorted { $0.createdAt > $1.createdAt })
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    /// One case as this actor may see it — or why not (missing, not permitted), with the case asked for kept.
    func openCase(_ caseID: UUID, as actor: CaseActor) -> CaseOutcome<StandaloneCase> {
        do {
            let role = try require(.read, actor, caseID, intended: caseID.uuidString)
            let db = try ready()
            guard let head = try db.query("SELECT created_at, created_by FROM cases WHERE id = ?;", [.text(caseID.uuidString)]).first,
                  let r = try db.query("""
                    SELECT revision, title, question, persona_id, assignment_id, country, jurisdictions_json, template_id, owner, scope,
                           recipients_json, exclusions FROM case_revisions WHERE case_id = ? ORDER BY revision DESC LIMIT 1;
                    """, [.text(caseID.uuidString)]).first else {
                return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: caseID.uuidString))
            }
            let recipients = (try? JSONDecoder().decode([String].self, from: Data((r.s(10) ?? "[]").utf8))) ?? []
            let setup = CaseSetup(title: r.s(1) ?? "", question: r.s(2) ?? "", personaID: r.s(3) ?? "", assignmentID: r.s(4),
                                  country: r.s(5) ?? CaseCountry.unspecified, jurisdictions: CaseJurisdictionRef.decodeList(r.s(6)),
                                  templateID: r.s(7), owner: r.s(8) ?? "", scope: r.s(9) ?? "", recipients: recipients, exclusions: r.s(11) ?? "")
            return .available(StandaloneCase(id: caseID, createdAt: head.date(0) ?? Date(), createdBy: head.s(1) ?? "",
                                             revision: r.i(0) ?? 1, setup: setup, role: role))
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: caseID.uuidString))
        }
    }

    /// The case log (every revision and capture, in order).
    func log(_ caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseLogEntry]> {
        do {
            _ = try require(.read, actor, caseID)
            let rows = try ready().query("SELECT seq, action, actor, role, at, tz, detail FROM case_events WHERE case_id = ? ORDER BY seq;",
                                         [.text(caseID.uuidString)])
            return .available(rows.map { CaseLogEntry(seq: $0.i(0) ?? 0, action: $0.s(1) ?? "", actor: $0.s(2) ?? "", role: $0.s(3) ?? "",
                                                      at: $0.date(4) ?? Date(), timeZone: $0.s(5) ?? "", detail: $0.s(6) ?? "") })
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    // MARK: Per-case working context (tasks, search terms) — kept per case, never shared between cases

    func setWorkspaceValue(_ value: String, for key: String, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<Void> {
        do {
            _ = try require(.read, actor, caseID)
            try ready().exec("INSERT INTO case_workspace (case_id, k, v) VALUES (?,?,?) ON CONFLICT(case_id, k) DO UPDATE SET v = excluded.v;",
                             [.text(caseID.uuidString), .text(key), .text(value)])
            return .available(())
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    func workspaceValue(_ key: String, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<String?> {
        do {
            _ = try require(.read, actor, caseID)
            return .available(try ready().query("SELECT v FROM case_workspace WHERE case_id = ? AND k = ?;",
                                                [.text(caseID.uuidString), .text(key)]).first?.s(0))
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    func addTask(_ text: String, to caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<UUID> {
        do {
            let role = try require(.work, actor, caseID)
            let db = try ready()
            let id = UUID()
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try db.exec("INSERT INTO case_tasks (id, case_id, text, actor, at) VALUES (?,?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), .text(text), .text(actor.name), .real(date.timeIntervalSince1970)])
                let rev = try currentRevision(db, caseID)
                try appendEvent(db, caseID, revision: rev, action: "taskAdded", actor: actor, role: role, detail: id.uuidString, at: date)
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); throw error }
            return .available(id)
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    func tasks(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[String]> {
        do {
            _ = try require(.read, actor, caseID)
            return .available(try ready().query("SELECT text FROM case_tasks WHERE case_id = ? ORDER BY at, id;", [.text(caseID.uuidString)])
                .compactMap { $0.s(0) })
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    func currentRevision(_ db: CaseSQL, _ caseID: UUID) throws -> Int {
        try db.query("SELECT MAX(revision) FROM case_revisions WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 1
    }

    /// A search inside ONE case: titles of its evidence and its tasks. A missing or forbidden case is unavailable with
    /// the words kept; it never falls back to other cases or the inbox.
    func search(_ words: String, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[String]> {
        do {
            _ = try require(.read, actor, caseID, intended: words)
            let db = try ready()
            let like = "%" + words.replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_") + "%"
            // A restricted item the person may not open is not found by its title either.
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let ev = try db.query("SELECT id, title FROM evidence WHERE case_id = ? AND title LIKE ? ESCAPE '\\' ORDER BY created_at;",
                                  [.text(caseID.uuidString), .text(like)]).filter { !hidden.contains($0.s(0) ?? "") }.compactMap { $0.s(1) }
            let tk = try db.query("SELECT text FROM case_tasks WHERE case_id = ? AND text LIKE ? ESCAPE '\\' ORDER BY at;",
                                  [.text(caseID.uuidString), .text(like)]).compactMap { $0.s(0) }
            return .available(ev + tk)
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: words))
        }
    }

    // MARK: Encrypted objects

    func encryptedObject(from plain: URL, name: String) throws -> URL {
        guard let fileKey else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        let out = objectsURL.appendingPathComponent(name)
        try CompanionPackage.encryptFile(plain, to: out, key: fileKey)
        return out
    }

    /// Decrypt an object into `destination` (a private preview or a check).
    func decryptObject(_ name: String, to destination: URL) throws {
        guard let fileKey else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        try CompanionPackage.decryptFile(objectsURL.appendingPathComponent(name), to: destination, key: fileKey)
    }

    var database: CaseSQL? { sql }
    var filesKey: SymmetricKey? { fileKey }
}
