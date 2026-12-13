//
//  CompanionPackageExport.swift
//  Kalsmritikosh
//
//  iOS gap analysis 2026-12-13, C02 and C03 (Mac side) — what travels to a phone:
//    • a personal full archive (the person's own transfer — an explicit choice), or
//    • a case package for a named recipient, built from ONE case's permitted records only: its in-scope documents
//      (CaseRetrievalScopeResolver), less privileged, coded-privileged and restricted ones. The package's ledger is a NEW
//      database holding only those documents, their file names and their passages (with their search index) — no other
//      case, entity, summary, history or report exists in it, so nothing else can be found by list, text or original.
//  Either way the originals (when included) and their names are encrypted inside the package (CompanionPackage, format 2)
//  and the package names its sender (the signing key's full fingerprint) for the recipient to confirm.
//

import Foundation
import CryptoKit
import os

/// What a companion export contains.
nonisolated enum CompanionExportScope: Sendable, Equatable {
    case personalArchive
    case casePackage(caseID: UUID, recipient: String)
}

/// The preview shown before a case package is written: the case, the recipient, what goes and what does not (and why).
nonisolated struct CompanionPackagePreview: Sendable, Equatable {
    struct Item: Sendable, Equatable, Hashable { let objectID: UUID; let title: String }
    struct Excluded: Sendable, Equatable, Hashable { let title: String; let reason: Reason }
    enum Reason: String, Sendable, Equatable { case privileged, codedPrivileged, restricted }
    let caseID: UUID
    let caseTitle: String
    let included: [Item]
    let excluded: [Excluded]
    let passages: Int
}

extension AppState {
    /// C03 — the documents a case package for `caseID` would hold, and those left out with the reason. Throws when the case
    /// cannot be read by this person (CaseAccessPolicy) or its scope cannot be resolved; never wider than the case.
    func companionCasePreview(caseID: UUID) async throws -> CompanionPackagePreview {
        guard let database, let answers = investigationAnswers, let objects else { throw BackupService.BackupError.notADatabaseBackup }
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let context = try await answers.scopeContext(caseID: caseID)
        let inScope = try await objects.currentVersionObjectIDs(inSourceVersionIDs: Set(context.scope.authorizedSourceVersionIDs))
        let title = try await database.query("SELECT title FROM investigation_cases WHERE id = ? LIMIT 1;", [.uuid(caseID)]).first?.string(0) ?? ""
        var titles: [UUID: String] = [:]
        var privileged: Set<UUID> = []
        for id in inScope {
            let r = try await database.query("""
                SELECT f.url, COALESCE(ko.privileged, 0), COALESCE(f.privileged, 0)
                FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id WHERE ko.id = ? LIMIT 1;
                """, [.uuid(id)]).first
            titles[id] = Self.companionTitle(r?.string(0) ?? "")
            if (r?.int(1) ?? 0) != 0 || (r?.int(2) ?? 0) != 0 { privileged.insert(id) }
        }
        let coded = try await JobResultRepository(database: database).codedPrivilegedObjectIDs(caseID: caseID).intersection(inScope)
        // A recipient's package is read at "confidential" at most, never privileged material: a restricted label, or a
        // label that does not resolve, is left out.
        let access = SensitiveScope(workspaceID: context.workspaceID, maximumSensitivity: .confidential, permitsPrivilegedMaterial: false, purpose: .export)
        var permitted: Set<UUID> = []
        let candidates = inScope.subtracting(privileged).subtracting(coded)
        if let repository = sensitiveScopes, !candidates.isEmpty {
            let targets = candidates.map { SensitiveScopeTarget(kind: .knowledgeObject, id: $0) }
            let resolutions = try await repository.batchResolution(targets)
            permitted = Set(candidates.filter { id in
                if case .resolved(let label)? = resolutions[SensitiveScopeTarget(kind: .knowledgeObject, id: id)] { return access.permits(label) }
                return false
            })
        }
        var excluded: [CompanionPackagePreview.Excluded] = []
        for id in inScope.subtracting(permitted) {
            let reason: CompanionPackagePreview.Reason = privileged.contains(id) ? .privileged : coded.contains(id) ? .codedPrivileged : .restricted
            excluded.append(.init(title: titles[id] ?? "", reason: reason))
        }
        var passages = 0
        for id in permitted {
            passages += Int(try await database.query("SELECT COUNT(*) FROM chunks WHERE object_id = ? AND superseded_by_run IS NULL;", [.uuid(id)]).first?.int(0) ?? 0)
        }
        let included = permitted.map { CompanionPackagePreview.Item(objectID: $0, title: titles[$0] ?? "") }
            .sorted { ($0.title, $0.objectID.uuidString) < ($1.title, $1.objectID.uuidString) }
        return CompanionPackagePreview(caseID: caseID, caseTitle: title, included: included,
                                       excluded: excluded.sorted { ($0.title, $0.reason.rawValue) < ($1.title, $1.reason.rawValue) }, passages: passages)
    }

    nonisolated static func companionTitle(_ url: String) -> String {
        let name = URL(string: url)?.lastPathComponent ?? (url as NSString).lastPathComponent
        return name.removingPercentEncoding ?? name
    }

    /// C03 — write the case package's ledger: a new database (keyed with a throwaway key, then re-keyed to the passphrase
    /// by `LedgerCipher.exportCopy`) holding only the permitted documents, their file names (never a path), their current
    /// passages and the passages' search index. Returns the file ids written, for the originals.
    func writeCompanionCaseLedger(_ preview: CompanionPackagePreview, to url: URL, key: LedgerKey) async throws -> [(fileID: UUID, url: URL?, contentHash: String?)] {
        guard let database else { throw BackupService.BackupError.notADatabaseBackup }
        try LedgerCipher.createKeyed(at: url, key: key)
        var statements: [(String, [LedgerCipher.Bind])] = [
            ("CREATE TABLE files (id TEXT PRIMARY KEY NOT NULL, url TEXT NOT NULL, privileged INTEGER NOT NULL DEFAULT 0);", []),
            ("""
             CREATE TABLE knowledge_objects (id TEXT PRIMARY KEY NOT NULL, file_id TEXT NOT NULL, source_type TEXT NOT NULL,
             privileged INTEGER NOT NULL DEFAULT 0, created_at REAL NOT NULL);
             """, []),
            ("""
             CREATE TABLE chunks (id TEXT PRIMARY KEY NOT NULL, object_id TEXT NOT NULL, ordinal INTEGER NOT NULL, text TEXT NOT NULL,
             page_number INTEGER, superseded_by_run TEXT);
             """, []),
            ("CREATE VIRTUAL TABLE chunks_fts USING fts5(text, content='chunks', content_rowid='rowid', tokenize='porter unicode61');", []),
        ]
        var files: [(UUID, URL?, String?)] = []
        var seenFiles = Set<UUID>()
        for item in preview.included {
            guard let ko = try await database.query("""
                SELECT ko.file_id, ko.source_type, ko.created_at, f.url, f.content_hash
                FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id WHERE ko.id = ? LIMIT 1;
                """, [.uuid(item.objectID)]).first, let fileID = ko.uuid(0) else { continue }
            let created = ko.double(2) ?? 0
            if seenFiles.insert(fileID).inserted {
                // Only the file's name travels — never the folder it lives in on this Mac.
                let name = Self.companionTitle(ko.string(3) ?? "")
                statements.append(("INSERT INTO files (id, url) VALUES (?, ?);", [.text(fileID.uuidString), .text("file:///" + (name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name))]))
                files.append((fileID, ko.string(3).flatMap(URL.init(string:)), ko.string(4)))
            }
            statements.append(("INSERT INTO knowledge_objects (id, file_id, source_type, created_at) VALUES (?, ?, ?, ?);",
                               [.text(item.objectID.uuidString), .text(fileID.uuidString), .text(ko.string(1) ?? ""), .real(created)]))
            for c in try await database.query("""
                SELECT id, ordinal, text, page_number FROM chunks WHERE object_id = ? AND superseded_by_run IS NULL ORDER BY ordinal;
                """, [.uuid(item.objectID)]) {
                guard let cid = c.string(0) else { continue }
                let page: LedgerCipher.Bind = c.int(3).map { .integer($0) } ?? .text("")
                statements.append(("INSERT INTO chunks (id, object_id, ordinal, text, page_number) VALUES (?, ?, ?, ?, NULLIF(?, ''));",
                                   [.text(cid), .text(item.objectID.uuidString), .integer(c.int(1) ?? 0), .text(c.string(2) ?? ""), page]))
            }
        }
        statements.append(("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild');", []))
        try LedgerCipher.execute(on: url, key: key, statements)
        return files
    }

    /// Write a signed companion package into `parent` (C02, C03). `scope` is the explicit choice between the personal full
    /// archive and one case's package for a recipient. Returns a plain summary, with the sender fingerprint to give the
    /// recipient separately (C07).
    func exportCompanionPackage(to parent: URL, scope: CompanionExportScope, includeOriginals: Bool, passphrase: String) async throws -> String {
        guard let database else { throw BackupService.BackupError.notADatabaseBackup }
        guard passphrase.count >= Self.minimumSnapshotPassphrase else {
            throw LedgerEncryptionError.conversionFailed("the passphrase must be at least \(Self.minimumSnapshotPassphrase) characters")
        }
        guard let signer = ConformanceSigningKey.loadOrGenerateBackend() else { throw CocoaError(.featureUnsupported) }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dest = parent.appendingPathComponent("Kalsmritikosh-\(stamp).kalsnapshot", isDirectory: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kalsnap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try await StudioStorage.requireAllSaved()   // review R5: no pending studio change left out
        let snapshot = scratch.appendingPathComponent(DatabaseLocations.defaultDatabaseURL.lastPathComponent)

        // 1. The ledger copy: the whole library, or only the case's permitted records.
        var fileRows: [(fileID: UUID, url: URL?, contentHash: String?)] = []
        let kind: CompanionPackage.Kind
        var caseLine = ""
        switch scope {
        case .personalArchive:
            kind = .personalArchive
            let consistent = scratch.appendingPathComponent("consistent.sqlite")
            try await database.backupSnapshot(to: consistent)
            let ledgerKey = database.key
            try await Task.detached { try LedgerCipher.exportCopy(from: consistent, key: ledgerKey, to: snapshot, passphrase: passphrase) }.value
            try? FileManager.default.removeItem(at: consistent)
            if includeOriginals {
                for r in try await database.query("SELECT id, url, content_hash FROM files;", []) {
                    guard let id = r.uuid(0) else { continue }
                    fileRows.append((id, r.string(1).flatMap(URL.init(string:)), r.string(2)))
                }
            }
        case .casePackage(let caseID, let recipient):
            kind = .casePackage
            let preview = try await companionCasePreview(caseID: caseID)
            let temp = scratch.appendingPathComponent("case.sqlite")
            let tempKey = LedgerKey.random()
            let rows = try await writeCompanionCaseLedger(preview, to: temp, key: tempKey)
            try await Task.detached { try LedgerCipher.exportCopy(from: temp, key: tempKey, to: snapshot, passphrase: passphrase) }.value
            try? FileManager.default.removeItem(at: temp)
            if includeOriginals { fileRows = rows }
            caseLine = " Case “\(preview.caseTitle)” for \(recipient): \(preview.included.count) document(s), \(preview.excluded.count) left out."
        }

        // 2. Originals: encrypted with the package key, under random names; their names only in the sealed map.
        let (info, packageKey) = try CompanionPackage.newInfo(kind: kind, passphrase: passphrase, originalsEncrypted: true)
        var sources: [String: CompanionPackage.Source] = [:]
        var encrypted: [URL] = []
        var unreadable = 0
        var opened: [URL] = []
        for root in bookmarks.roots { if let u = try? bookmarks.resolve(root) { opened.append(u) } }
        defer { for u in opened { bookmarks.stopAccessing(u) } }
        for row in fileRows {
            guard let url = row.url, let readableURL = await companionReadableOriginal(url, contentHash: row.contentHash) else { unreadable += 1; continue }
            let name = UUID().uuidString.lowercased() + "." + CompanionPackage.encryptedExtension
            let out = scratch.appendingPathComponent(name)
            do {
                try CompanionPackage.encryptFile(readableURL, to: out, key: packageKey)
            } catch {
                KalsmritikoshLog.storage.error("Companion package: an original was not encrypted: \(error.localizedDescription, privacy: .public)")
                unreadable += 1; continue
            }
            let size = Int64((try? readableURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            sources[row.fileID.uuidString] = CompanionPackage.Source(file: name, name: url.lastPathComponent, byteSize: size)
            encrypted.append(out)
        }
        let sealedMap = scratch.appendingPathComponent(CompanionPackage.sealedSourcesFile)
        try CompanionPackage.sealSources(sources, key: packageKey).write(to: sealedMap)
        let infoURL = scratch.appendingPathComponent(CompanionPackage.packageFile)
        try SyncStore.encoder.encode(info).write(to: infoURL)
        // 3. The sender (C07): this Mac's name and the full fingerprint of the key that signs the manifest.
        let fingerprint = CompanionPackage.fingerprint(publicKey: signer.publicKey.x963Representation)
        let senderURL = scratch.appendingPathComponent(CompanionPackage.senderFile)
        try SyncStore.encoder.encode(CompanionPackage.Sender(name: Host.current().localizedName ?? "Mac", fingerprint: fingerprint)).write(to: senderURL)

        let manifest = try BackupService().createBackup(
            databaseURL: snapshot, originalURLs: encrypted + [sealedMap, infoURL, senderURL], destination: dest,
            schemaVersion: SchemaMigrations.latestVersion, nowEpoch: Date().timeIntervalSince1970)
        try CompanionSnapshot.sign(folder: dest)
        let unlisted = recordBackup(folder: dest, kind: .snapshot, createdAt: manifest.createdAtEpoch).map { " " + $0 } ?? ""
        let what = kind == .personalArchive ? "your whole library (personal archive)" : "one case's permitted records"
        return "Signed snapshot “\(dest.lastPathComponent)”: \(what), encrypted with your passphrase"
            + (includeOriginals ? ", with \(sources.count) original file(s) encrypted inside (names included)" : ", without original files")
            + (unreadable > 0 ? "; \(unreadable) original(s) were not readable and are not included" : "") + "."
            + caseLine + " Sender fingerprint: \(CompanionPackage.grouped(fingerprint)) — give it to the recipient separately so they can confirm it came from you." + unlisted
    }

    /// The bytes to package for an original: the file itself, or the evidence vault's copy of the same bytes when the
    /// original is on a slow or unplugged disk (used only when it matches the recorded fingerprint).
    private func companionReadableOriginal(_ url: URL, contentHash: String?) async -> URL? {
        let readable = FileManager.default.isReadableFile(atPath: url.path)
        if let hash = contentHash, let vault = evidenceVault, !readable || VolumeReadLanes.profile(for: url).kind.isSlowOrOffline,
           let fast = await FastestCopy.verifiedURL(expectedSHA256: hash, original: readable ? url : nil, vault: vault,
                                                    address: hash, filename: url.lastPathComponent, preferOriginalOnTie: true) {
            return fast.url
        }
        return readable ? url : nil
    }
}
