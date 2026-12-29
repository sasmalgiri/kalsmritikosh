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

/// What a companion export contains. A case package carries the review the person approved (C03, 2026-12-13).
nonisolated enum CompanionExportScope: Sendable, Equatable {
    case personalArchive
    case casePackage(caseID: UUID, recipient: String, approved: CompanionDisclosureReview?)
}

/// iOS completion 2026-12-13, C03 — the versioned review a disclosure is bound to: the case, the recipient, who approved,
/// whether originals go, every item with the exact digest of the original approved, and every omission with its reason.
/// `revision` is the SHA-256 of what goes (not who looked): any change of case, recipient, source set, digest, omission or
/// options is a new revision, so an approval never carries over to a different package.
nonisolated struct CompanionDisclosureReview: Sendable, Equatable, Codable {
    /// One approved item: the document, its file, the exact source version and the SHA-256 of the original approved.
    struct Item: Sendable, Equatable, Codable, Hashable {
        let objectID: UUID; let fileID: UUID?; let sourceVersionID: UUID?; let title: String; let contentSHA256: String?
    }
    struct Omission: Sendable, Equatable, Codable, Hashable { let title: String; let reason: String }
    let caseID: UUID
    let recipient: String
    /// Why it is given (C03 §3: kept in the case's disclosure history).
    let purpose: String
    let actor: String
    let includeOriginals: Bool
    let items: [Item]
    let omissions: [Omission]
    let revision: String

    init(caseID: UUID, recipient: String, purpose: String, actor: String, includeOriginals: Bool, items: [Item], omissions: [Omission]) {
        self.caseID = caseID; self.recipient = recipient; self.purpose = purpose; self.actor = actor; self.includeOriginals = includeOriginals
        self.items = items.sorted { $0.objectID.uuidString < $1.objectID.uuidString }
        self.omissions = omissions.sorted { ($0.title, $0.reason) < ($1.title, $1.reason) }
        var parts = [caseID.uuidString, recipient, "purpose:" + purpose, includeOriginals ? "originals" : "no-originals"]
        parts += self.items.map { "+\($0.objectID.uuidString)|\($0.fileID?.uuidString ?? "")|\($0.sourceVersionID?.uuidString ?? "")|\($0.contentSHA256 ?? "")" }
        parts += self.omissions.map { "-\($0.title)|\($0.reason)" }
        revision = SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The same disclosure (case, recipient, items, digests, omissions, options).
    func sameDisclosure(as other: CompanionDisclosureReview) -> Bool { revision == other.revision }
}

/// C03 — why a case package was not written. Nothing is substituted: the person reviews again.
nonisolated enum CompanionDisclosureError: Error, Equatable, LocalizedError {
    case notApproved
    case reviewChanged
    case originalChanged(String)
    case originalMissing(String)
    /// No purpose was given for the disclosure.
    case noPurpose
    /// The staged package's manifest or signature did not verify.
    case notVerified(String)
    /// The case log could not record the issue; nothing was made available.
    case caseLogUnavailable

    var errorDescription: String? {
        switch self {
        case .notApproved: return "This case package has no approved review. Review what goes, then export."
        case .noPurpose: return "Say why this case package is given (its purpose). Nothing was exported."
        case .notVerified(let why): return "The package did not verify after it was written (\(why)). Nothing was made available."
        case .caseLogUnavailable: return "The case log could not record this disclosure. Nothing was made available; try again."
        case .reviewChanged: return "The case changed since the review (access, privilege, restrictions or its documents). Nothing was exported; review it again."
        case .originalChanged(let t): return "“\(t)” is not the version that was reviewed. Nothing was exported; review it again."
        case .originalMissing(let t): return "“\(t)” cannot be read to check it against the review. Nothing was exported; review it again."
        }
    }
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

    /// C03 — the review to approve for a case package: the preview (access checked) plus the exact digest of every
    /// original that would travel. The export re-builds it and refuses if anything differs.
    func companionDisclosureReview(caseID: UUID, recipient: String, purpose: String, includeOriginals: Bool) async throws -> CompanionDisclosureReview {
        guard let database else { throw BackupService.BackupError.notADatabaseBackup }
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let preview = try await companionCasePreview(caseID: caseID)
        var items: [CompanionDisclosureReview.Item] = []
        for i in preview.included {
            let r = try await database.query("""
                SELECT ko.file_id, f.content_hash,
                       (SELECT sv.id FROM source_versions sv WHERE sv.logical_source_id = ko.file_id AND sv.is_current = 1 LIMIT 1)
                FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id WHERE ko.id = ? LIMIT 1;
                """, [.uuid(i.objectID)]).first
            items.append(.init(objectID: i.objectID, fileID: r?.uuid(0), sourceVersionID: r?.uuid(2), title: i.title,
                               contentSHA256: r?.string(1)?.lowercased()))
        }
        let omissions = preview.excluded.map { CompanionDisclosureReview.Omission(title: $0.title, reason: $0.reason.rawValue) }
        return CompanionDisclosureReview(caseID: caseID, recipient: recipient, purpose: purpose.trimmingCharacters(in: .whitespacesAndNewlines),
                                         actor: PlatformAccount.fullName, includeOriginals: includeOriginals,
                                         items: items, omissions: omissions)
    }

    /// C03 — a private copy of an original, checked to be the approved bytes (the digest of the same bytes that are then
    /// encrypted). Throws when it changed or cannot be read; never substitutes a newer file.
    nonisolated static func verifiedCopy(of source: URL, expected: String?, title: String, into scratch: URL) throws -> URL {
        let copy = scratch.appendingPathComponent("verify-\(UUID().uuidString)")
        do { try FileManager.default.copyItem(at: source, to: copy) } catch { throw CompanionDisclosureError.originalMissing(title) }
        guard let expected, let data = try? Data(contentsOf: copy, options: .mappedIfSafe),
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == expected.lowercased() else {
            try? FileManager.default.removeItem(at: copy)
            throw CompanionDisclosureError.originalChanged(title)
        }
        return copy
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
        // C03 — a case package's stable issue id (its name carries the first part, so two issues never share a folder).
        let issueID = UUID()
        let isCase: Bool = { if case .casePackage = scope { return true }; return false }()
        let suffix = isCase ? "-" + issueID.uuidString.prefix(8).lowercased() : ""
        let dest = parent.appendingPathComponent("Kalsmritikosh-\(stamp)\(suffix).kalsnapshot", isDirectory: true)
        if isCase {
            // C03 §4 — an earlier interrupted issue is finished (once) before a new one starts.
            await CompanionDisclosureReconciler.reconcile(log: CompanionDisclosureLog(database: database), ledgerURL: database.url)
        }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("kalsnap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try await StudioStorage.requireAllSaved()   // review R5: no pending studio change left out
        let snapshot = scratch.appendingPathComponent(DatabaseLocations.defaultDatabaseURL.lastPathComponent)

        // 1. The ledger copy: the whole library, or only the case's permitted records.
        var fileRows: [(fileID: UUID, url: URL?, contentHash: String?)] = []
        var approvedTitles: [UUID: String]?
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
        case .casePackage(let caseID, let recipient, let approved):
            kind = .casePackage
            // C03 — export only what was approved: access, privilege, restrictions and membership are checked again now.
            guard let approved, approved.caseID == caseID, approved.recipient == recipient, approved.includeOriginals == includeOriginals else {
                throw CompanionDisclosureError.notApproved
            }
            guard !approved.purpose.isEmpty else { throw CompanionDisclosureError.noPurpose }
            try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .export)
            let current = try await companionDisclosureReview(caseID: caseID, recipient: recipient, purpose: approved.purpose,
                                                              includeOriginals: includeOriginals)
            guard current.sameDisclosure(as: approved) else { throw CompanionDisclosureError.reviewChanged }
            let preview = try await companionCasePreview(caseID: caseID)
            let temp = scratch.appendingPathComponent("case.sqlite")
            let tempKey = LedgerKey.random()
            let rows = try await writeCompanionCaseLedger(preview, to: temp, key: tempKey)
            try await Task.detached { try LedgerCipher.exportCopy(from: temp, key: tempKey, to: snapshot, passphrase: passphrase) }.value
            try? FileManager.default.removeItem(at: temp)
            if includeOriginals {
                // C03 — every original that goes is checked against the digest approved for it (below, on a private copy).
                let digests = Dictionary(approved.items.compactMap { i in i.fileID.map { ($0, i) } }, uniquingKeysWith: { a, _ in a })
                fileRows = rows.map { (fileID: $0.fileID, url: $0.url, contentHash: digests[$0.fileID]?.contentSHA256) }
                approvedTitles = digests.mapValues(\.title)
            }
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
            let title = approvedTitles?[row.fileID] ?? row.url?.lastPathComponent ?? ""
            guard let url = row.url, let readableURL = await companionReadableOriginal(url, contentHash: row.contentHash) else {
                if approvedTitles != nil { throw CompanionDisclosureError.originalMissing(title) }   // C03: never silently left out
                unreadable += 1; continue
            }
            let name = UUID().uuidString.lowercased() + "." + CompanionPackage.encryptedExtension
            let out = scratch.appendingPathComponent(name)
            // C03 — a case package encrypts a private copy whose digest is the approved one (the same bytes).
            let bytes = approvedTitles != nil ? try Self.verifiedCopy(of: readableURL, expected: row.contentHash, title: title, into: scratch) : readableURL
            do {
                if approvedTitles != nil, CompanionDisclosureFaults.hit(.encryption) { throw CocoaError(.fileWriteUnknown) }
                try CompanionPackage.encryptFile(bytes, to: out, key: packageKey)
                if bytes != readableURL { try? FileManager.default.removeItem(at: bytes) }
            } catch {
                if approvedTitles != nil { throw error }
                KalsmritikoshLog.storage.error("Companion package: an original was not encrypted: \(error.localizedDescription, privacy: .private)")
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
        try SyncStore.encoder.encode(CompanionPackage.Sender(name: PlatformDevice.name, fingerprint: fingerprint)).write(to: senderURL)

        let inputs = encrypted + [sealedMap, infoURL, senderURL]
        let manifest: BackupManifest
        var recordNote = ""
        if case .casePackage(let caseID, _, let approved?) = scope {
            let issued = try await issueCasePackage(issueID: issueID, caseID: caseID, review: approved, snapshot: snapshot, inputs: inputs,
                                                    parent: parent, dest: dest)
            manifest = issued.manifest
            recordNote = issued.note
        } else {
            manifest = try BackupService().createBackup(
                databaseURL: snapshot, originalURLs: inputs, destination: dest,
                schemaVersion: SchemaMigrations.latestVersion, nowEpoch: Date().timeIntervalSince1970)
            try CompanionSnapshot.sign(folder: dest)
        }
        let unlisted = recordBackup(folder: dest, kind: .snapshot, createdAt: manifest.createdAtEpoch).map { " " + $0 } ?? ""
        let what = kind == .personalArchive ? "your whole library (personal archive)" : "one case's permitted records"
        return "Signed snapshot “\(dest.lastPathComponent)”: \(what), encrypted with your passphrase"
            + (includeOriginals ? ", with \(sources.count) original file(s) encrypted inside (names included)" : ", without original files")
            + (unreadable > 0 ? "; \(unreadable) original(s) were not readable and are not included" : "") + "."
            + caseLine + " Sender fingerprint: \(CompanionPackage.grouped(fingerprint)) — give it to the recipient separately so they can confirm it came from you." + unlisted
            + recordNote
    }

    /// C03 §3–§4 — stage the case package privately, verify its manifest and signature, record `prepared` (with the stable
    /// issue id) BEFORE making it available, make it available by one rename in the chosen folder, then record `exported`.
    /// Nothing is made available without the `prepared` row; a failure after it records `failed`; a crash or a failed final
    /// write is finished later from the journal (CompanionDisclosureReconciler), once. Returns the manifest and a note for
    /// the person when the final record is still pending.
    private func issueCasePackage(issueID: UUID, caseID: UUID, review: CompanionDisclosureReview, snapshot: URL, inputs: [URL],
                                  parent: URL, dest: URL) async throws -> (manifest: BackupManifest, note: String) {
        guard let database else { throw BackupService.BackupError.notADatabaseBackup }
        let fm = FileManager.default
        let ledgerURL = database.url
        let log = CompanionDisclosureLog(database: database)
        let staged = parent.appendingPathComponent(".\(dest.lastPathComponent).issuing", isDirectory: true)
        let manifest: BackupManifest
        let manifestSHA: String
        do {
            manifest = try BackupService().createBackup(databaseURL: snapshot, originalURLs: inputs, destination: staged,
                                                        schemaVersion: SchemaMigrations.latestVersion, nowEpoch: Date().timeIntervalSince1970)
            if CompanionDisclosureFaults.hit(.packageWrite) { throw CocoaError(.fileWriteOutOfSpace) }
            try CompanionSnapshot.sign(folder: staged)
            guard case .valid = CompanionSnapshot.verify(folder: staged) else { throw CompanionDisclosureError.notVerified("manifest or signature") }
            manifestSHA = CompanionDisclosureLog.sha(try Data(contentsOf: staged.appendingPathComponent(BackupService.manifestName)))
        } catch {
            Self.removeStaged(staged)
            KalsmritikoshLog.storage.error("Case package not written: \(error.localizedDescription, privacy: .private)")
            throw error
        }
        let actor = PlatformAccount.fullName.isEmpty ? review.actor : PlatformAccount.fullName
        let issue = CompanionDisclosureIssue(issueID: issueID, caseID: caseID, review: review, packageName: dest.lastPathComponent,
                                             manifestSHA256: manifestSHA, actor: actor)
        #if os(macOS)
        let bookmark = try? parent.bookmarkData(options: .securityScoped, includingResourceValuesForKeys: nil, relativeTo: nil)
        #else
        let bookmark: Data? = nil
        #endif
        let journal = CompanionDisclosureJournal(issueID: issueID, caseID: caseID, staged: staged.path, destination: dest.path,
                                                 manifestSHA256: manifestSHA, actor: actor, parentBookmark: bookmark)
        do {
            try journal.write(besideLedgerAt: ledgerURL)
            try await log.recordPrepared(issue)
        } catch {
            Self.removeStaged(staged)
            CompanionDisclosureJournal.remove(issueID, besideLedgerAt: ledgerURL)
            KalsmritikoshLog.storage.error("Case package not issued (case log): \(error.localizedDescription, privacy: .private)")
            if error is CaseAccessError { throw error }
            throw CompanionDisclosureError.caseLogUnavailable
        }
        if CompanionDisclosureFaults.hit(.crashBeforePublish) { throw CompanionDisclosureSimulatedCrash() }
        do {
            if CompanionDisclosureFaults.hit(.publish) { throw CocoaError(.fileWriteNoPermission) }
            try fm.moveItem(at: staged, to: dest)
        } catch {
            Self.removeStaged(staged)
            KalsmritikoshLog.storage.error("Case package not made available: \(error.localizedDescription, privacy: .private)")
            do {
                try await log.record(.failed, issueID: issueID, caseID: caseID, actor: actor,
                                     outcome: "not made available: " + error.localizedDescription)
                CompanionDisclosureJournal.remove(issueID, besideLedgerAt: ledgerURL)
            } catch {
                KalsmritikoshLog.storage.error("Disclosure failure not recorded yet: \(error.localizedDescription, privacy: .private)")
            }
            throw error
        }
        if CompanionDisclosureFaults.hit(.crashAfterPublish) { throw CompanionDisclosureSimulatedCrash() }
        do {
            try await log.record(.exported, issueID: issueID, caseID: caseID, actor: actor, outcome: "written to the chosen folder")
            CompanionDisclosureJournal.remove(issueID, besideLedgerAt: ledgerURL)
            return (manifest, " Disclosure recorded in the case history (issue \(issueID.uuidString.prefix(8).lowercased())).")
        } catch {
            KalsmritikoshLog.storage.error("Disclosure export not recorded yet: \(error.localizedDescription, privacy: .private)")
            return (manifest, " Exported, record pending: the case history will record it when the case log is available again.")
        }
    }

    nonisolated private static func removeStaged(_ staged: URL) {
        guard FileManager.default.fileExists(atPath: staged.path) else { return }
        do { try FileManager.default.removeItem(at: staged) } catch {
            KalsmritikoshLog.storage.error("Staged package not removed: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// C03 §4 — the case's disclosure history with what each issue's state means now (interrupted issues reconciled first).
    func companionDisclosureHistory(caseID: UUID) async throws -> [(record: CompanionDisclosureRecord, status: CompanionDisclosureStatus)] {
        guard let database else { throw BackupService.BackupError.notADatabaseBackup }
        let log = CompanionDisclosureLog(database: database)
        await CompanionDisclosureReconciler.reconcile(log: log, ledgerURL: database.url)
        let journals = CompanionDisclosureJournal.all(besideLedgerAt: database.url)
        return try await log.history(caseID: caseID).map { ($0, CompanionDisclosureLog.status(of: $0, journals: journals)) }
    }

    /// C03 §4 — a person records that an exported package was sent, or that the recipient received it (the app cannot know).
    func recordCompanionDisclosure(_ state: CompanionDisclosureState, issueID: UUID, caseID: UUID, note: String) async throws {
        guard let database, state == .sent || state == .received else { throw CompanionDisclosureError.notApproved }
        let what = note.trimmingCharacters(in: .whitespacesAndNewlines)
        try await CompanionDisclosureLog(database: database).record(state, issueID: issueID, caseID: caseID, actor: PlatformAccount.fullName,
                                                                     outcome: what.isEmpty ? "recorded by a person" : what)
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
