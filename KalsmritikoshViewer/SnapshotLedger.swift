//
//  SnapshotLedger.swift
//  KalsmritikoshViewer
//
//  W4-6 — read-only access to the ledger copy inside a verified snapshot: documents,
//  their passages, full-text search over passages, and the snapshot file holding each
//  document's original (kalsnapshot-sources.json: file id → name in the snapshot).
//  The database is opened immutable and read-only — the viewer can never change it.
//  It is encrypted with the passphrase chosen when the snapshot was exported (W2-7).
//  Passages replaced by a later run (superseded_by_run) are not shown.
//

import Foundation
import SQLCipher
import CryptoKit
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh   // the test target compiles this file too; SyncCore's types come from the app module there
#endif

nonisolated struct SnapshotDocument: Identifiable, Hashable, Sendable {
    let id: String          // knowledge object id
    let fileID: String
    let title: String
    let sourceType: String
    let privileged: Bool
}

nonisolated struct SnapshotPassage: Identifiable, Hashable, Sendable {
    let id: String          // chunk id
    let documentID: String
    let ordinal: Int
    let text: String
    let page: Int?
}

/// iOS gap C02 — an original inside the snapshot: encrypted in a version-2 package (decrypted only into a preview file),
/// or a plain file in a version-1 snapshot.
nonisolated struct SnapshotOriginal: Sendable, Hashable {
    let name: String
    let url: URL
    let encrypted: Bool
}

nonisolated final class SnapshotLedger: @unchecked Sendable {
    private var db: OpaquePointer?
    let folder: URL
    private let sources: [String: SnapshotOriginal]
    private let lock = NSLock()
    /// iOS gap C02/C03 — the package description (nil: a version-1 snapshot, opened for compatibility with a warning).
    let package: CompanionPackage.Info?
    private let packageKey: SymmetricKey?
    /// When the snapshot was made (C05 coverage line).
    let createdAt: Date?

    /// A version-1 snapshot: its originals (when included) and their names are plain files and a readable list in the
    /// folder — anyone with the folder can read them without the passphrase.
    var isLegacy: Bool { package == nil }

    enum OpenError: Error, LocalizedError, Equatable {
        case noDatabase, cannotOpen(String), wrongPassphrase, damaged(String)
        var errorDescription: String? {
            switch self {
            case .noDatabase: return "The snapshot has no ledger database."
            case .cannotOpen(let m): return "The ledger could not be opened: \(m)"
            case .wrongPassphrase: return "That passphrase does not open this snapshot."
            case .damaged(let m): return m
            }
        }
    }

    /// iOS gap C05 — a query that failed is an error, never an empty result.
    struct QueryError: Error, LocalizedError, Equatable {
        let message: String
        var errorDescription: String? { "The search could not be run: \(message)" }
    }

    init(folder: URL, entries: [SnapshotVerifier.Entry], passphrase: String) throws {
        self.folder = folder
        guard let dbEntry = entries.first(where: { $0.kind == "database" }) else { throw OpenError.noDatabase }
        let path = folder.appendingPathComponent(dbEntry.relativePath).path
        var c = URLComponents()
        c.scheme = "file"; c.path = path
        c.queryItems = [URLQueryItem(name: "immutable", value: "1"), URLQueryItem(name: "mode", value: "ro")]
        let uri = c.string ?? path
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            let m = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(db)
            throw OpenError.cannotOpen(m)
        }
        let quoted = "'" + passphrase.replacingOccurrences(of: "'", with: "''") + "'"
        var probe: OpaquePointer?
        let keyed = sqlite3_exec(db, "PRAGMA key = \(quoted);", nil, nil, nil) == SQLITE_OK
            && sqlite3_prepare_v2(db, "SELECT count(*) FROM sqlite_master;", -1, &probe, nil) == SQLITE_OK
            && sqlite3_step(probe) == SQLITE_ROW
        sqlite3_finalize(probe)
        guard keyed else {
            sqlite3_close(db)
            throw OpenError.wrongPassphrase
        }
        createdAt = SnapshotVerifier.createdAt(folder)
        do {
            if let info = try CompanionPackage.info(in: folder) {
                // Version 2: the originals' list is sealed with the package key (a second key from the same passphrase).
                let key = try CompanionPackage.key(for: info, passphrase: passphrase)
                let sealed = (try? Data(contentsOf: folder.appendingPathComponent(CompanionPackage.sealedSourcesFile))) ?? Data()
                let map = sealed.isEmpty ? [:] : try CompanionPackage.openSources(sealed, key: key)
                package = info; packageKey = key
                sources = Dictionary(map.map { ($0.key.uppercased(), SnapshotOriginal(name: $0.value.name, url: folder.appendingPathComponent($0.value.file), encrypted: true)) },
                                     uniquingKeysWith: { a, _ in a })
            } else {
                let map = (try? Data(contentsOf: folder.appendingPathComponent(SnapshotVerifier.sourcesName)))
                    .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] } ?? [:]
                package = nil; packageKey = nil
                // The Mac writes file ids as UUID strings; match case-insensitively.
                sources = Dictionary(map.map { ($0.key.uppercased(), SnapshotOriginal(name: $0.value, url: folder.appendingPathComponent($0.value), encrypted: false)) },
                                     uniquingKeysWith: { a, _ in a })
            }
        } catch {
            sqlite3_close(db)
            if case CompanionPackage.Failure.wrongPassphrase = error { throw OpenError.wrongPassphrase }
            throw OpenError.damaged(error.localizedDescription)
        }
    }

    deinit { sqlite3_close(db) }

    /// The original file inside the snapshot, or nil when the snapshot was exported without it.
    func original(fileID: String) -> SnapshotOriginal? {
        guard let o = sources[fileID.uppercased()], FileManager.default.fileExists(atPath: o.url.path) else { return nil }
        return o
    }

    /// A version-1 original's own URL (plain file), kept for compatibility.
    func originalURL(fileID: String) -> URL? {
        guard let o = original(fileID: fileID), !o.encrypted else { return nil }
        return o.url
    }

    /// iOS gap C02/C04 — the original's bytes as a preview file: decrypted (version 2) or copied (version 1) into a unique,
    /// protected preview file that the caller removes when the preview closes.
    func previewOriginal(fileID: String, store: CompanionPreviewStore) throws -> URL {
        guard let o = original(fileID: fileID) else { throw OpenError.damaged("The original file is not in this snapshot.") }
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("kals-open-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: staging) }
        if o.encrypted {
            guard let key = packageKey else { throw OpenError.wrongPassphrase }
            try CompanionPackage.decryptFile(o.url, to: staging, key: key)
            return try store.write(try Data(contentsOf: staging), title: o.name, sourceDigest: nil)
        }
        return try store.write(try Data(contentsOf: o.url), title: o.name, sourceDigest: nil)
    }

    // MARK: - C05 · Pages with totals, stable order, errors

    /// How many documents the snapshot holds, and how many have passages to search.
    func counts() throws -> (documents: Int, searchable: Int, passages: Int) {
        let d = try rows("SELECT COUNT(*) FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id;", []) { Int(sqlite3_column_int64($0, 0)) }.first ?? 0
        let s = try rows("SELECT COUNT(DISTINCT object_id), COUNT(*) FROM chunks WHERE superseded_by_run IS NULL;", []) {
            (Int(sqlite3_column_int64($0, 0)), Int(sqlite3_column_int64($0, 1)))
        }.first ?? (0, 0)
        return (d, s.0, s.1)
    }

    /// The coverage of a search over this snapshot: every document with passages is searched; documents without text
    /// (pictures without readable text, unreadable files) are counted as not searchable.
    func coverage() throws -> CompanionCoverage {
        let c = try counts()
        let made = createdAt.map { ISO8601DateFormatter().string(from: $0) } ?? ""
        return CompanionCoverage(documentsSearched: c.searchable, documentsTotal: c.documents,
                                 documentsNotSearchable: max(0, c.documents - c.searchable), revision: made)
    }

    /// One page of documents in a stable order (name, then creation, then id), with the total.
    func documents(offset: Int = 0, limit: Int = 200) throws -> CompanionPage<SnapshotDocument> {
        let total = try counts().documents
        let items = try rows("""
            SELECT ko.id, ko.file_id, f.url, ko.source_type, COALESCE(ko.privileged, 0)
            FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id
            ORDER BY f.url, ko.created_at, ko.id LIMIT ? OFFSET ?;
            """, [.int(limit), .int(offset)], Self.document)
        return CompanionPage(items: items, offset: offset, total: total)
    }

    func passages(of documentID: String) throws -> [SnapshotPassage] {
        try rows("""
            SELECT id, object_id, ordinal, text, page_number FROM chunks
            WHERE object_id = ? AND superseded_by_run IS NULL ORDER BY ordinal;
            """, [.text(documentID)], Self.passage)
    }

    /// Full-text search over passages, one page at a time (rank, then passage id — stable), with the total number of
    /// matching passages. Each word is matched as typed (quoted for FTS5). A failed query throws.
    func search(_ query: String, offset: Int = 0, limit: Int = 200) throws -> CompanionPage<SnapshotPassage> {
        let fts = Self.ftsQuery(query)
        guard !fts.isEmpty else { return CompanionPage(items: [], offset: 0, total: 0) }
        let total = try rows("""
            SELECT COUNT(*) FROM chunks_fts JOIN chunks c ON c.rowid = chunks_fts.rowid
            WHERE chunks_fts MATCH ? AND c.superseded_by_run IS NULL;
            """, [.text(fts)]) { Int(sqlite3_column_int64($0, 0)) }.first ?? 0
        let items = try rows("""
            SELECT c.id, c.object_id, c.ordinal, c.text, c.page_number
            FROM chunks_fts JOIN chunks c ON c.rowid = chunks_fts.rowid
            WHERE chunks_fts MATCH ? AND c.superseded_by_run IS NULL
            ORDER BY rank, c.id LIMIT ? OFFSET ?;
            """, [.text(fts), .int(limit), .int(offset)], Self.passage)
        return CompanionPage(items: items, offset: offset, total: total)
    }

    /// The search as an outcome: results, zero (everything searched), partial (some documents have no text).
    func searchOutcome(_ query: String, offset: Int = 0, limit: Int = 200) -> CompanionSearchOutcome<SnapshotPassage> {
        do { return CompanionSearchOutcome.from(try search(query, offset: offset, limit: limit), coverage: try coverage()) }
        catch { return .failed(error.localizedDescription, earlier: nil) }
    }

    func document(id: String) throws -> SnapshotDocument? {
        try rows("""
            SELECT ko.id, ko.file_id, f.url, ko.source_type, COALESCE(ko.privileged, 0)
            FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id WHERE ko.id = ?;
            """, [.text(id)], Self.document).first
    }

    /// The tables in the snapshot's ledger (a check that a case package holds nothing else).
    func tableNames() throws -> [String] {
        try rows("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;", []) { Self.text($0, 0) }
    }

    private static func document(_ s: OpaquePointer) -> SnapshotDocument {
        SnapshotDocument(id: text(s, 0), fileID: text(s, 1), title: title(fromURL: text(s, 2)),
                         sourceType: text(s, 3), privileged: sqlite3_column_int(s, 4) != 0)
    }

    // MARK: - helpers

    static func ftsQuery(_ q: String) -> String {
        q.split(whereSeparator: { $0.isWhitespace })
            .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
            .joined(separator: " ")
    }

    static func title(fromURL s: String) -> String {
        let name = URL(string: s)?.lastPathComponent ?? (s as NSString).lastPathComponent
        return (name.removingPercentEncoding ?? name).isEmpty ? "Untitled" : (name.removingPercentEncoding ?? name)
    }

    private static func passage(_ s: OpaquePointer) -> SnapshotPassage {
        SnapshotPassage(id: text(s, 0), documentID: text(s, 1), ordinal: Int(sqlite3_column_int(s, 2)), text: text(s, 3),
                        page: sqlite3_column_type(s, 4) == SQLITE_NULL ? nil : Int(sqlite3_column_int(s, 4)))
    }

    private static func text(_ s: OpaquePointer, _ i: Int32) -> String {
        sqlite3_column_text(s, i).map { String(cString: $0) } ?? ""
    }

    private enum Bind { case text(String), int(Int) }

    private func rows<T>(_ sql: String, _ binds: [Bind], _ map: (OpaquePointer) -> T) throws -> [T] {
        lock.lock(); defer { lock.unlock() }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            let m = db.map { String(cString: sqlite3_errmsg($0)) } ?? "no database"
            sqlite3_finalize(stmt)
            throw QueryError(message: m)
        }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, b) in binds.enumerated() {
            switch b {
            case .text(let v): sqlite3_bind_text(stmt, Int32(i + 1), v, -1, transient)
            case .int(let v): sqlite3_bind_int64(stmt, Int32(i + 1), Int64(v))
            }
        }
        var out: [T] = []
        var rc = sqlite3_step(stmt)
        while rc == SQLITE_ROW { out.append(map(stmt)); rc = sqlite3_step(stmt) }
        guard rc == SQLITE_DONE else { throw QueryError(message: db.map { String(cString: sqlite3_errmsg($0)) } ?? "step failed") }
        return out
    }
}
