//
//  ReviewerFixtureTests.swift
//  KalsmritikoshTests
//
//  iOS completion instructions 2026-12-13 §6 — App Review fixtures: a fictional SIGNED snapshot (the bundled sample, as a
//  version-2 personal-archive package with its originals encrypted inside) and a disposable SYNC folder (two fictional
//  notes in two signed batches), both signed with THROWAWAY keys made at generation time — never this Mac's device key
//  (ConformanceSigningKey) or a sync device key from the keychain. The reviewer passphrase is the owner's choice at
//  submission: the generator takes it as input (a file the script deletes) and never writes it anywhere.
//
//  • `generatorEndToEnd` always runs: it generates into a temporary folder with a random passphrase and checks every
//    expected result the reviewer is told about (release/ios-review/README.md §3).
//  • `generateForSubmission` runs only when scripts/ios-review/make-reviewer-fixtures.sh sets KALS_REVIEW_OUT and
//    KALS_REVIEW_PASSPHRASE_FILE: it writes the fixtures and `fixture-record.json` (fingerprints, expected results, no
//    passphrase) into KALS_REVIEW_OUT; the script copies the record to release/ios-review/.
//

import CryptoKit
import Foundation
import Testing
@testable import Kalsmritikosh

nonisolated enum ReviewerFixtureGenerator {
    struct Record: Codable, Equatable {
        let generatedAt: String
        let snapshotFolder: String
        let snapshotFingerprint: String
        let snapshotDocuments: [String]
        let snapshotSearch: String
        let snapshotSearchHits: Int
        let syncFolder: String
        let syncDeviceName: String
        let syncDeviceKeyFingerprint: String
        let syncNotes: [String]
        let passphrase: String   // always the literal text below — the passphrase itself is never recorded
        static let passphraseNote = "chosen by the owner at submission; given only in App Store Connect's review notes"
    }

    static let snapshotName = "Kalsmritikosh-Review-Sample.kalsnapshot"
    static let syncName = "Kalsmritikosh-Review-Sync"
    static let syncDevice = "REVIEW-MAC"
    static let syncDeviceName = "Review Mac (fictional)"
    static let notes: [(String, String)] = [
        ("Next steps.md", "Ask Harbour Lane Supplies whether invoice HLS-2041 was paid once or twice. (Fictional review note.)"),
        ("Missing page.md", "Request page 2 of the March 2026 bank statement. (Fictional review note.)"),
    ]
    static let search = "HLS-2041"

    /// Generate both fixtures into `out` (created; must not hold either fixture yet). Returns the record.
    static func generate(sample: ViewerSample, passphrase: String, into out: URL, rounds: Int = SyncCrypto.defaultRounds) throws -> Record {
        let fm = FileManager.default
        try fm.createDirectory(at: out, withIntermediateDirectories: true)
        let snapshot = out.appendingPathComponent(snapshotName, isDirectory: true)
        let sync = out.appendingPathComponent(syncName, isDirectory: true)
        guard !fm.fileExists(atPath: snapshot.path), !fm.fileExists(atPath: sync.path) else { throw CocoaError(.fileWriteFileExists) }
        let scratch = fm.temporaryDirectory.appendingPathComponent("review-fixture-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }

        // 1. The snapshot's ledger: the sample's documents, one passage per page, the search index — keyed with a throwaway
        //    key, then re-keyed to the passphrase.
        let temp = scratch.appendingPathComponent("ledger.sqlite")
        let tempKey = LedgerKey.random()
        try LedgerCipher.createKeyed(at: temp, key: tempKey)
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
        var originals: [(fileID: UUID, name: String, url: URL)] = []
        let created = Date(timeIntervalSince1970: 1_772_323_200).timeIntervalSince1970   // 2026-03-01, fixed
        for doc in sample.documents {
            let fileID = UUID(), objectID = UUID()
            let name = doc.title
            let original = scratch.appendingPathComponent("original-\(fileID.uuidString)")
            try Data(doc.pages.joined(separator: "\n\n").utf8).write(to: original)
            originals.append((fileID, name, original))
            statements.append(("INSERT INTO files (id, url) VALUES (?, ?);",
                               [.text(fileID.uuidString), .text("file:///" + (name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name))]))
            statements.append(("INSERT INTO knowledge_objects (id, file_id, source_type, created_at) VALUES (?, ?, ?, ?);",
                               [.text(objectID.uuidString), .text(fileID.uuidString), .text("text"), .real(created)]))
            for (i, page) in doc.pages.enumerated() {
                statements.append(("INSERT INTO chunks (id, object_id, ordinal, text, page_number) VALUES (?, ?, ?, ?, ?);",
                                   [.text(UUID().uuidString), .text(objectID.uuidString), .integer(Int64(i)), .text(page), .integer(Int64(i + 1))]))
            }
        }
        statements.append(("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild');", []))
        try LedgerCipher.execute(on: temp, key: tempKey, statements)
        let ledger = scratch.appendingPathComponent("review.sqlite")
        try LedgerCipher.exportCopy(from: temp, key: tempKey, to: ledger, passphrase: passphrase)

        // 2. Originals encrypted with the package key under random names; the names only in the sealed map.
        let (info, packageKey) = try CompanionPackage.newInfo(kind: .personalArchive, passphrase: passphrase, originalsEncrypted: true, rounds: rounds)
        var sources: [String: CompanionPackage.Source] = [:]
        var inputs: [URL] = []
        for o in originals {
            let file = UUID().uuidString.lowercased() + "." + CompanionPackage.encryptedExtension
            let enc = scratch.appendingPathComponent(file)
            try CompanionPackage.encryptFile(o.url, to: enc, key: packageKey)
            let size = Int64((try? o.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            sources[o.fileID.uuidString] = CompanionPackage.Source(file: file, name: o.name, byteSize: size)
            inputs.append(enc)
        }
        let sealedMap = scratch.appendingPathComponent(CompanionPackage.sealedSourcesFile)
        try CompanionPackage.sealSources(sources, key: packageKey).write(to: sealedMap)
        let infoURL = scratch.appendingPathComponent(CompanionPackage.packageFile)
        try SyncStore.encoder.encode(info).write(to: infoURL)

        // 3. The throwaway signing key, made now and never stored: its fingerprint is the one the reviewer compares.
        let signer = P256.Signing.PrivateKey()
        let fingerprint = CompanionPackage.fingerprint(publicKey: signer.publicKey.x963Representation)
        let senderURL = scratch.appendingPathComponent(CompanionPackage.senderFile)
        try SyncStore.encoder.encode(CompanionPackage.Sender(name: "App Review sample (fictional)", fingerprint: fingerprint)).write(to: senderURL)
        _ = try BackupService().createBackup(databaseURL: ledger, originalURLs: inputs + [sealedMap, infoURL, senderURL], destination: snapshot,
                                             schemaVersion: SchemaMigrations.latestVersion, nowEpoch: Date().timeIntervalSince1970)
        let manifest = try Data(contentsOf: snapshot.appendingPathComponent(BackupService.manifestName))
        let digest = Data(SHA256.hash(data: manifest))
        let signature: [String: String] = [
            "algorithm": CompanionSnapshot.algorithm,
            "manifestSHA256": digest.map { String(format: "%02x", $0) }.joined(),
            "publicKey": signer.publicKey.x963Representation.base64EncodedString(),
            "value": try signer.signature(for: digest).derRepresentation.base64EncodedString(),
            "signedAt": ISO8601DateFormatter().string(from: Date()),
            "keyStore": "disposable review key",
        ]
        try JSONSerialization.data(withJSONObject: signature, options: [.sortedKeys, .prettyPrinted])
            .write(to: snapshot.appendingPathComponent(CompanionSnapshot.signatureName))

        // 4. The disposable sync folder: the same passphrase, a throwaway device key, two fictional notes in two batches.
        let store = try SyncStore.create(at: sync, passphrase: passphrase, rounds: rounds)
        let deviceKey = Curve25519.Signing.PrivateKey()
        try store.register(SyncDeviceInfo(id: syncDevice, name: syncDeviceName, publicKey: deviceKey.publicKey.rawRepresentation.base64EncodedString(), platform: "macOS"))
        for (i, note) in notes.enumerated() {
            let sha = try store.putBlob(Data(note.1.utf8))
            var batch = SyncBatch(device: syncDevice, seq: i + 1, createdAt: Date(), ops: [],
                                  files: [SyncFileOp(kind: .note, name: note.0, sha256: sha, origin: nil, trashed: false, baseSHA256: nil,
                                                     lamport: Int64(i + 1), device: syncDevice)])
            batch.operations = [UUID().uuidString]
            _ = try store.write(batch, signingKey: deviceKey)
        }
        let hits = sample.documents.reduce(0) { $0 + $1.pages.filter { $0.contains(search) }.count }
        return Record(generatedAt: ISO8601DateFormatter().string(from: Date()), snapshotFolder: snapshotName, snapshotFingerprint: fingerprint,
                      snapshotDocuments: sample.documents.map(\.title).sorted(), snapshotSearch: search, snapshotSearchHits: hits,
                      syncFolder: syncName, syncDeviceName: syncDeviceName,
                      syncDeviceKeyFingerprint: SyncCrypto.sha256Hex(deviceKey.publicKey.rawRepresentation),
                      syncNotes: notes.map(\.0).sorted(), passphrase: Record.passphraseNote)
    }
}

@Suite("iOS §6 — App Review fixtures (throwaway keys; the passphrase is an input, never stored)", .serialized)
struct ReviewerFixtureTests {

    static func sample() throws -> ViewerSample {
        try ViewerSample.load(from: Data(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("KalsmritikoshViewer/SampleArchive.json")))
    }

    /// Every result the reviewer is told to expect, checked on generated fixtures.
    static func check(_ record: ReviewerFixtureGenerator.Record, in out: URL, passphrase: String) throws {
        let snap = out.appendingPathComponent(record.snapshotFolder)
        let (verdict, entries) = SnapshotVerifier.verify(snap)
        guard case .verified(_, _, let fingerprint, let sender) = verdict else { Issue.record("snapshot not verified: \(verdict)"); return }
        #expect(fingerprint == record.snapshotFingerprint)
        #expect(sender == "App Review sample (fictional)")
        // Never this Mac's device key.
        if let device = ConformanceSigningKey.loadOrGenerateBackend() {
            #expect(CompanionPackage.fingerprint(publicKey: device.publicKey.x963Representation) != fingerprint)
        }
        #expect(throws: (any Error).self) { _ = try SnapshotLedger(folder: snap, entries: entries, passphrase: passphrase + "x") }
        let l = try SnapshotLedger(folder: snap, entries: entries, passphrase: passphrase)
        #expect(l.package?.kind == .personalArchive && l.package?.originalsEncrypted == true)
        #expect(try l.documents().items.map(\.title).sorted() == record.snapshotDocuments)
        #expect(try l.search(record.snapshotSearch).items.count == record.snapshotSearchHits && record.snapshotSearchHits >= 2)
        let docs = try l.documents().items
        let preview = try l.previewOriginal(fileID: try #require(docs.first).fileID,
                                            store: CompanionPreviewStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("rf-\(UUID().uuidString)")))
        #expect(preview.lastPathComponent == docs.first?.title)
        // The passphrase is in no file of either fixture.
        for root in [snap, out.appendingPathComponent(record.syncFolder)] {
            let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
            while let u = en?.nextObject() as? URL {
                if let d = try? Data(contentsOf: u) { #expect(d.range(of: Data(passphrase.utf8)) == nil, "\(u.lastPathComponent)") }
            }
        }
        // The sync folder opens with the passphrase only, and lists the two fictional notes from the throwaway device.
        let syncURL = out.appendingPathComponent(record.syncFolder)
        #expect(throws: (any Error).self) { _ = try SyncStore.open(at: syncURL, passphrase: passphrase + "x") }
        let store = try SyncStore.open(at: syncURL, passphrase: passphrase)
        #expect(store.devices().map(\.name) == [record.syncDeviceName])
        var replay = SyncReplay()
        for seq in store.batchNumbers(of: ReviewerFixtureGenerator.syncDevice) {
            replay.apply(try store.readBatch(device: ReviewerFixtureGenerator.syncDevice, seq: seq))
        }
        #expect(replay.notes.keys.sorted() == record.syncNotes)
        for (name, text) in ReviewerFixtureGenerator.notes {
            #expect(try store.blob(try #require(replay.notes[name]).sha256) == Data(text.utf8))
        }
    }

    @Test("§6: the generator makes a fictional signed snapshot and a disposable sync folder with throwaway keys; each expected result holds; a wrong passphrase is refused; the passphrase is in no file", .timeLimit(.minutes(3)))
    func generatorEndToEnd() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("review-out-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: out) }
        let passphrase = "test-" + UUID().uuidString   // random per run; never the reviewer's
        let record = try ReviewerFixtureGenerator.generate(sample: try Self.sample(), passphrase: passphrase, into: out, rounds: 1_000)
        try Self.check(record, in: out, passphrase: passphrase)
        // Two generations never share a key.
        let again = try ReviewerFixtureGenerator.generate(sample: try Self.sample(), passphrase: passphrase,
                                                          into: out.appendingPathComponent("second"), rounds: 1_000)
        #expect(again.snapshotFingerprint != record.snapshotFingerprint && again.syncDeviceKeyFingerprint != record.syncDeviceKeyFingerprint)
        #expect(record.passphrase == ReviewerFixtureGenerator.Record.passphraseNote)
    }

    @Test("§6 (submission only): generate the reviewer fixtures with the owner's passphrase into KALS_REVIEW_OUT",
          .enabled(if: ProcessInfo.processInfo.environment["KALS_REVIEW_OUT"] != nil), .timeLimit(.minutes(5)))
    func generateForSubmission() throws {
        let env = ProcessInfo.processInfo.environment
        let out = URL(fileURLWithPath: try #require(env["KALS_REVIEW_OUT"]), isDirectory: true)
        let file = URL(fileURLWithPath: try #require(env["KALS_REVIEW_PASSPHRASE_FILE"]))
        let passphrase = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .newlines)
        #expect(passphrase.count >= AppState.minimumSnapshotPassphrase)
        let record = try ReviewerFixtureGenerator.generate(sample: try Self.sample(), passphrase: passphrase, into: out)
        try Self.check(record, in: out, passphrase: passphrase)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(record).write(to: out.appendingPathComponent("fixture-record.json"))
    }
}
