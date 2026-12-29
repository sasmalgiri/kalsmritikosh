//
//  IOSCompanionTests.swift
//  KalsmritikoshTests
//
//  iOS gap analysis 2026-12-13, companion gaps C01–C10. The viewer target has no iOS unit-test target; its logic lives
//  in SyncCore (compiled into the Mac app, so tested here) and in the viewer files this target compiles too
//  (SnapshotLedger, SnapshotVerifier, ViewerSample, ViewerText). The SwiftUI/UIKit screens are compiled by the viewer
//  build (CI: simulator Debug and generic-device Release).
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import CryptoKit
import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("iOS companion — C01 to C10", .serialized)
struct IOSCompanionTests {

    static func temp(_ label: String) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("ioscomp-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    // MARK: C01

    @Test("C01: a draft survives a relaunch; scan pages written before an interruption are recovered in order; an unreadable draft is listed, never deleted; failures are classified")
    func drafts() throws {
        let root = try Self.temp("drafts"); defer { try? FileManager.default.removeItem(at: root) }
        let store = CompanionDraftStore(root: root)
        var note = CompanionDraft.note(title: "Plan.md", text: "Call the bank", editing: "Plan.md", base: "abc")
        try store.save(note)
        note.text = "Call the bank on Monday"
        try store.save(note)
        var scan = CompanionDraft.scan(title: "Scan.pdf")
        try store.save(scan)
        for i in 1...3 { try store.addPage(Data("page \(i)".utf8), to: &scan) }
        // An interruption after a page file was written but before the draft listed it.
        try Data("page 4".utf8).write(to: root.appendingPathComponent(scan.id.uuidString).appendingPathComponent("page-004.jpg"))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("broken"), withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: root.appendingPathComponent("broken/draft.json"))
        // A new store on the same folder (a relaunch) sees everything.
        let again = CompanionDraftStore(root: root).all()
        #expect(again.unreadable == ["broken"])
        let n = try #require(again.drafts.first { $0.kind == .note })
        #expect(n.text == "Call the bank on Monday" && n.operation == note.operation && n.baseSHA256 == "abc")
        let s = try #require(again.drafts.first { $0.kind == .scan })
        #expect(s.pages == ["page-001.jpg", "page-002.jpg", "page-003.jpg", "page-004.jpg"])
        #expect(try store.page("page-004.jpg", of: s) == Data("page 4".utf8))
        try store.remove(note.id)
        #expect(CompanionDraftStore(root: root).all().drafts.count == 1)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("broken").path), "an unreadable draft is never deleted")
        // Failures: a full disk, lost folder access, anything else — each with its own next step.
        #expect(CompanionFailure.classify(CocoaError(.fileWriteOutOfSpace)) == .diskFull)
        #expect(CompanionFailure.classify(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))) == .diskFull)
        #expect(CompanionFailure.classify(CocoaError(.fileNoSuchFile)) == .folderUnavailable)
        #expect(CompanionFailure.classify(CocoaError(.fileWriteNoPermission)) == .folderUnavailable)
        #expect(CompanionFailure.classify(NSError(domain: "x", code: 1, userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))])) == .folderUnavailable)
        if case .other = CompanionFailure.classify(NSError(domain: "x", code: 9)) {} else { Issue.record("an unknown error is .other") }
    }

    // MARK: C04

    @Test("C04: two presentations of claim.pdf get unique files; a write whose bytes do not match the source revision returns no URL and leaves nothing; removal and clean-up")
    func previews() throws {
        let root = try Self.temp("previews"); defer { try? FileManager.default.removeItem(at: root) }
        let store = CompanionPreviewStore(root: root)
        let a = Data("first claim".utf8), b = Data("second claim".utf8)
        let ua = try store.write(a, title: "claim.pdf", sourceDigest: SyncCrypto.sha256Hex(a))
        let ub = try store.write(b, title: "claim.pdf", sourceDigest: SyncCrypto.sha256Hex(b))
        #expect(ua != ub && ua.lastPathComponent == "claim.pdf")
        #expect(try Data(contentsOf: ua) == a && Data(contentsOf: ub) == b)
        // The second write "fails" (its bytes are not the source's): no URL, and the first file is never shown in its place.
        #expect(throws: CompanionPreviewStore.Failure.verifyFailed) { _ = try store.write(Data("stale".utf8), title: "claim.pdf", sourceDigest: SyncCrypto.sha256Hex(b)) }
        #expect(store.count == 2)
        store.remove(ua)
        #expect(!FileManager.default.fileExists(atPath: ua.path) && store.count == 1)
        store.remove(URL(fileURLWithPath: "/etc/hosts"))   // outside the store: ignored
        store.removeAll()
        #expect(store.count == 0)
        #expect(CompanionPreviewStore.safeName("../../a/b:c") == "-..-a-b-c" || !CompanionPreviewStore.safeName("../../a/b:c").contains("/"))
        #expect(CompanionPreviewStore.safeName("") == "Document" && CompanionPreviewStore.safeName(".hidden") == "hidden")
        #expect(CompanionPreviewStore.safeName(String(repeating: "x", count: 300) + ".pdf").count <= 120)
    }

    // MARK: C05

    /// A snapshot-shaped encrypted ledger with `docs` documents and `matching` passages containing "invoice".
    static func ledgerFolder(docs: Int, matching: Int, fts: Bool = true) throws -> (URL, [SnapshotVerifier.Entry]) {
        let folder = try temp("ledger")
        let plain = folder.appendingPathComponent("build.sqlite")
        let key = LedgerKey.random()
        try LedgerCipher.createKeyed(at: plain, key: key)
        var st: [(String, [LedgerCipher.Bind])] = [
            ("CREATE TABLE files (id TEXT PRIMARY KEY, url TEXT, privileged INTEGER DEFAULT 0);", []),
            ("CREATE TABLE knowledge_objects (id TEXT PRIMARY KEY, file_id TEXT, source_type TEXT, privileged INTEGER DEFAULT 0, created_at REAL);", []),
            ("CREATE TABLE chunks (id TEXT PRIMARY KEY, object_id TEXT, ordinal INTEGER, text TEXT, page_number INTEGER, superseded_by_run TEXT);", []),
        ]
        if fts { st.append(("CREATE VIRTUAL TABLE chunks_fts USING fts5(text, content='chunks', content_rowid='rowid', tokenize='porter unicode61');", [])) }
        for i in 0..<docs {
            let f = UUID().uuidString, k = UUID().uuidString
            st.append(("INSERT INTO files (id, url) VALUES (?, ?);", [.text(f), .text(String(format: "file:///doc-%05d.txt", i))]))
            st.append(("INSERT INTO knowledge_objects (id, file_id, source_type, created_at) VALUES (?, ?, 'text', ?);", [.text(k), .text(f), .real(Double(i))]))
            if i < matching { st.append(("INSERT INTO chunks (id, object_id, ordinal, text) VALUES (?, ?, 0, ?);", [.text(UUID().uuidString), .text(k), .text("The invoice \(i) was paid.")])) }
        }
        if fts { st.append(("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild');", [])) }
        try LedgerCipher.execute(on: plain, key: key, st)
        let db = folder.appendingPathComponent("ledger.sqlite")
        try LedgerCipher.exportCopy(from: plain, key: key, to: db, passphrase: "pass phrase 1")
        try FileManager.default.removeItem(at: plain)
        return (folder, [SnapshotVerifier.Entry(relativePath: "ledger.sqlite", byteSize: 0, sha256: "", kind: "database")])
    }

    @Test("C05: 5,001 documents and 201 matching passages are paged to the last result with totals in a stable order; a failed query is an error, never an empty list; zero, partial and results told apart")
    func pagingAndOutcomes() throws {
        let (folder, entries) = try Self.ledgerFolder(docs: 5_001, matching: 201)
        defer { try? FileManager.default.removeItem(at: folder) }
        let l = try SnapshotLedger(folder: folder, entries: entries, passphrase: "pass phrase 1")
        #expect(l.isLegacy, "no package description: opened as a version-1 snapshot")
        var seen: [String] = [], page = try l.documents(offset: 0, limit: 1_000)
        #expect(page.total == 5_001)
        seen += page.items.map(\.id)
        while let next = page.nextOffset { page = try l.documents(offset: next, limit: 1_000); seen += page.items.map(\.id) }
        #expect(seen.count == 5_001 && Set(seen).count == 5_001, "every document reached once")
        #expect(try l.documents(offset: 0, limit: 3).items.map(\.title) == ["doc-00000.txt", "doc-00001.txt", "doc-00002.txt"])
        var hits: [String] = [], s = try l.search("invoice", offset: 0, limit: 200)
        #expect(s.total == 201 && s.items.count == 200 && s.nextOffset == 200)
        hits += s.items.map(\.id)
        s = try l.search("invoice", offset: 200, limit: 200)
        hits += s.items.map(\.id)
        #expect(s.isComplete && Set(hits).count == 201)
        #expect(try l.search("invoice", offset: 0, limit: 200).items.map(\.id) == Array(hits.prefix(200)), "stable order")
        // 4,800 documents have no text: a search is partial, never "complete".
        if case .partial(let p, let c) = l.searchOutcome("invoice") { #expect(p.total == 201 && c.documentsNotSearchable == 4_800) } else { Issue.record("partial expected") }
        if case .partial(let p, _) = l.searchOutcome("zebra") { #expect(p.total == 0) } else { Issue.record("no matches in part of the archive is partial, not zero") }
        // The pure classifier: zero only when everything was searched.
        let all = CompanionCoverage(documentsSearched: 3, documentsTotal: 3, documentsNotSearchable: 0, revision: "r")
        let empty = CompanionPage<String>(items: [], offset: 0, total: 0)
        #expect(CompanionSearchOutcome.from(empty, coverage: all) == .zero(all))
        let one = CompanionPage(items: ["a"], offset: 0, total: 1)
        #expect(CompanionSearchOutcome.from(one, coverage: all) == .results(one, all))
        // A query that cannot run (no search index) throws — and the outcome is "failed", not zero.
        let (bad, badEntries) = try Self.ledgerFolder(docs: 2, matching: 2, fts: false)
        defer { try? FileManager.default.removeItem(at: bad) }
        let lb = try SnapshotLedger(folder: bad, entries: badEntries, passphrase: "pass phrase 1")
        #expect(throws: SnapshotLedger.QueryError.self) { _ = try lb.search("invoice") }
        if case .failed = lb.searchOutcome("invoice") {} else { Issue.record("a failed query must be reported as failed") }
        #expect(throws: SnapshotLedger.OpenError.wrongPassphrase) { _ = try SnapshotLedger(folder: folder, entries: entries, passphrase: "wrong") }
    }

    // MARK: C06

    @Test("C06: an invented quote is not found; a repeated sentence needs its occurrence chosen; a changed source is flagged; typed text stays a note; the anchor travels in sync fields")
    func quotes() throws {
        let page1 = "The supplier was paid.\nThe supplier was paid. Then a refund?"
        let page2 = "Nothing else. The supplier   was paid."
        let found = QuoteFinder.occurrences(of: "The supplier was paid", in: [page1, page2], paged: true)
        #expect(found.count == 3 && found.map(\.page) == [1, 1, 2] && found.map(\.index) == [0, 1, 2])
        #expect(QuoteFinder.occurrences(of: "The supplier was refunded", in: [page1, page2], paged: true).isEmpty, "an invented quote")
        let sha = SyncCrypto.sha256Hex(Data((page1 + page2).utf8))
        let anchor = QuoteFinder.anchor(found[1], sourceSHA256: sha)
        #expect(QuoteFinder.status(anchor: anchor, currentSHA256: sha, pages: [page1, page2], paged: true) == .verified)
        #expect(QuoteFinder.status(anchor: anchor, currentSHA256: "0000", pages: [page1, page2], paged: true) == .sourceChanged)
        #expect(QuoteFinder.status(anchor: anchor, currentSHA256: sha, pages: ["The supplier was paid.", ""], paged: true) == .notFound)
        #expect(QuoteFinder.status(anchor: anchor, currentSHA256: nil, pages: nil, paged: true) == .cannotCheck)
        #expect(QuoteFinder.status(anchor: nil, currentSHA256: sha, pages: [page1], paged: true) == .unverifiedNote)
        // The anchor's sync fields round-trip; a Mac ignores them (it applies only the columns it knows).
        let back = QuoteAnchor(quote: anchor.quote, fields: anchor.fields)
        #expect(back == anchor)
        #expect(SyncTable.named("annotations")?.columns.contains("anchor_sha256") == false)
        var r = SyncReplay()
        var fields: [String: SyncValue] = ["id": .text("h1"), "object_id": .text("doc:abc:"), "quote": .text(anchor.quote), "note": .null,
                                           "created_at": .real(1), "removed_at": .null]
        for (k, v) in anchor.fields { fields[k] = v }
        r.apply(SyncBatch(device: "phone", seq: 1, createdAt: Date(), ops: [SyncOp(table: "annotations", key: "h1", fields: fields, lamport: 1, device: "phone"),
            SyncOp(table: "annotations", key: "n1", fields: ["id": .text("n1"), "object_id": .text("doc:abc:"), "quote": .text(""), "note": .text("my guess"),
                                                            "created_at": .real(1), "removed_at": .null], lamport: 1, device: "phone")], files: []))
        let doc = SyncReplay.Document(id: "doc:abc:", title: "t", blobSHA: nil, fileHash: "abc")
        let hs = r.anchoredHighlights(of: doc)
        #expect(hs.first { $0.id == "h1" }?.anchor == anchor)
        #expect(hs.first { $0.id == "n1" }?.anchor == nil && hs.first { $0.id == "n1" }?.quote == "", "typed text is a note, never a quote")
    }

    // MARK: C07

    @Test("C07: a recognised sender is matched by full fingerprint only; an unknown key and a changed key are never shown as the confirmed sender; a typed fingerprint is compared")
    func senders() {
        let mac1 = String(repeating: "ab", count: 32), mac2 = String(repeating: "cd", count: 32), rogue = String(repeating: "ef", count: 32)
        var book = CompanionSenderBook()
        #expect(book.trust(fingerprint: mac1, claimedName: "Asha's MacBook") == .unknown(fingerprint: mac1, claimedName: "Asha's MacBook"))
        #expect(CompanionSenderBook.matches(typed: CompanionPackage.grouped(mac1).uppercased(), fingerprint: mac1))
        #expect(!CompanionSenderBook.matches(typed: String(mac1.prefix(16)), fingerprint: mac1), "a short prefix is not a comparison")
        book.enrol(name: "Asha's MacBook", fingerprint: mac1, how: .compared)
        if case .recognised(let s) = book.trust(fingerprint: mac1, claimedName: nil) { #expect(s.name == "Asha's MacBook") } else { Issue.record("recognised") }
        // A rotated key / a second Mac / someone else using the same name: changed, never recognised.
        if case .changed(let prev, let fp, _) = book.trust(fingerprint: rogue, claimedName: "asha's macbook") { #expect(prev.fingerprint == mac1 && fp == rogue) } else { Issue.record("changed") }
        #expect(!book.trust(fingerprint: rogue, claimedName: "Asha's MacBook").isRecognised)
        // A second legitimate Mac, confirmed: both recognised.
        book.enrol(name: "Asha's MacBook", fingerprint: mac2, how: .compared)
        #expect(book.trust(fingerprint: mac1, claimedName: nil).isRecognised && book.trust(fingerprint: mac2, claimedName: nil).isRecognised)
        book.forget(mac1)
        #expect(!book.trust(fingerprint: mac1, claimedName: nil).isRecognised)
        #expect(CompanionPackage.grouped("0123456789abcdef") == "0123 4567 89ab cdef")
    }

    // MARK: C08

    @Test("C08: acknowledgements are sealed and signed by a registered device; a forged one is ignored; operations reach 'applied' only from an ack; refused batches fail; competing note edits keep both")
    func acksAndConflicts() throws {
        let root = try Self.temp("sync"); defer { try? FileManager.default.removeItem(at: root) }
        let store = try SyncStore.create(at: root, passphrase: "folder passphrase", rounds: 1_000)
        let mac = Curve25519.Signing.PrivateKey(), phone = Curve25519.Signing.PrivateKey(), rogue = Curve25519.Signing.PrivateKey()
        try store.register(SyncDeviceInfo(id: "MAC", name: "Asha's Mac", publicKey: mac.publicKey.rawRepresentation.base64EncodedString(), platform: "macOS"))
        try store.register(SyncDeviceInfo(id: "PHONE", name: "iPhone", publicKey: phone.publicKey.rawRepresentation.base64EncodedString(), platform: "iOS"))
        var log = CompanionOperationLog()
        let a = CompanionOperation(id: UUID(), kind: .note, summary: "Plan.md", createdAt: Date(), state: .awaitingFolder, seq: nil, appliedBy: nil, failure: nil, draft: nil)
        let b = CompanionOperation(id: UUID(), kind: .tag, summary: "urgent", createdAt: Date(), state: .awaitingFolder, seq: nil, appliedBy: nil, failure: nil, draft: nil)
        let c = CompanionOperation(id: UUID(), kind: .scan, summary: "Scan", createdAt: Date(), state: .awaitingFolder, seq: nil, appliedBy: nil, failure: nil, draft: nil)
        for op in [a, b, c] { log.upsert(op) }
        log.upsert(a)   // a retry never makes a second record
        #expect(log.operations.count == 3)
        log.markWritten(a.id, seq: 1); log.markWritten(b.id, seq: 2); log.markKept(c.id, failure: .diskFull, draft: UUID())
        log.reconcile(acks: store.acks(), device: "PHONE")
        #expect(log.operation(a.id)?.state == .written, "no ack: never 'applied'")
        // A forged acknowledgement (signed by a key the folder does not list for MAC) is ignored.
        try store.writeAck(SyncAck(device: "MAC", appliedThrough: ["PHONE": 9], refused: [:], at: Date()), signingKey: rogue)
        #expect(store.acks().isEmpty)
        try store.writeAck(SyncAck(device: "MAC", appliedThrough: ["PHONE": 2], refused: ["PHONE": [2]], at: Date()), signingKey: mac)
        let acks = store.acks()
        #expect(acks.count == 1 && acks[0].appliedThrough["PHONE"] == 2)
        log.reconcile(acks: acks, device: "PHONE", names: ["MAC": "Asha's Mac"])
        #expect(log.operation(a.id)?.state == .appliedByPeer && log.operation(a.id)?.appliedBy == "Asha's Mac")
        #expect(log.operation(b.id)?.state == .failed, "refused by the Mac")
        #expect(log.operation(c.id)?.state == .savedOnDevice && log.operation(c.id)?.failure == .diskFull)
        #expect(log.pending.count == 2)
        // A tampered ack file is ignored.
        let ackURL = root.appendingPathComponent("acks/MAC.json")
        var bytes = try Data(contentsOf: ackURL); bytes[bytes.count / 2] ^= 0x01; try bytes.write(to: ackURL)
        #expect(store.acks().isEmpty)

        // Competing note edits: both kept and listed. P0-04 (2026-12-13): only a resolution op (`resolves` naming every
        // competing version) closes the conflict; an ordinary edit on top of one version no longer does.
        func note(_ sha: String, base: String?, _ device: String, _ clock: Int64) -> SyncFileOp {
            SyncFileOp(kind: .note, name: "Plan.md", sha256: sha, origin: nil, trashed: false, baseSHA256: base, lamport: clock, device: device)
        }
        var r = SyncReplay()
        r.apply(SyncBatch(device: "MAC", seq: 1, createdAt: Date(), ops: [], files: [note("v1", base: nil, "MAC", 1)]))
        r.apply(SyncBatch(device: "MAC", seq: 2, createdAt: Date(), ops: [], files: [note("mac2", base: "v1", "MAC", 2)]))
        r.apply(SyncBatch(device: "PHONE", seq: 1, createdAt: Date(), ops: [], files: [note("phone2", base: "v1", "PHONE", 3)]))
        #expect(Set(r.noteConflicts["Plan.md"]?.map(\.sha256) ?? []) == ["mac2", "phone2"])
        #expect(r.noteVersions["Plan.md"]?.count == 3, "every version kept")
        r.apply(SyncBatch(device: "PHONE", seq: 2, createdAt: Date(), ops: [], files: [note("mac2", base: "mac2", "PHONE", 4)]))
        #expect(r.noteConflicts["Plan.md"] != nil, "an ordinary save on top of one version leaves the conflict open")
        var resolution = note("mac2", base: "mac2", "PHONE", 5)
        resolution.resolves = ["mac2", "phone2"]
        r.apply(SyncBatch(device: "PHONE", seq: 3, createdAt: Date(), ops: [], files: [resolution]))
        #expect(r.noteConflicts["Plan.md"] == nil && r.liveNotes.first?.sha256 == "mac2")
        // A sequential edit (on top of the current version) is not a conflict.
        r.apply(SyncBatch(device: "MAC", seq: 3, createdAt: Date(), ops: [], files: [note("mac3", base: "mac2", "MAC", 6)]))
        #expect(r.noteConflicts.isEmpty)
        // An older batch carries no operation ids and still decodes; a new one carries its operation.
        var batch = SyncBatch(device: "PHONE", seq: 3, createdAt: Date(), ops: [], files: [])
        batch.operations = [a.id.uuidString]
        try store.write(batch, signingKey: phone)
        #expect(try store.readBatch(device: "PHONE", seq: 3).operations == [a.id.uuidString])
        let legacy = try JSONDecoder().decode(SyncBatch.self, from: Data(#"{"format":1,"device":"X","seq":1,"createdAt":0,"ops":[],"files":[]}"#.utf8))
        #expect(legacy.operations == nil)
    }

    // MARK: C09

    @Test("C09: only the newest query may fill the view; cancelling invalidates every query in flight; the text index is read once per revision")
    func sequencer() {
        let s = CompanionQuerySequencer()
        let first = s.begin(), second = s.begin()
        #expect(!s.isCurrent(first) && s.isCurrent(second))
        s.cancelAll()
        #expect(!s.isCurrent(second))
        let index = CompanionTextIndex()
        index.store("hello", for: "a"); index.store(nil, for: "b")
        #expect(index.hasEntry("a") && index.hasEntry("b") && index.text("b") == nil && index.indexedCount == 1)
        index.forget(keeping: ["a"])
        #expect(!index.hasEntry("b") && index.text("a") == "hello")
    }

    // MARK: C02

    @Test("C02: originals are encrypted in bound chunks — round trip, wrong passphrase, a changed, dropped or reordered chunk and a cut file all fail and leave nothing")
    func packageCrypto() throws {
        let root = try Self.temp("pkg"); defer { try? FileManager.default.removeItem(at: root) }
        let (info, key) = try CompanionPackage.newInfo(kind: .casePackage, passphrase: "correct horse battery", originalsEncrypted: true, rounds: 1_000)
        #expect(throws: CompanionPackage.Failure.wrongPassphrase) { _ = try CompanionPackage.key(for: info, passphrase: "wrong horse") }
        let again = try CompanionPackage.key(for: info, passphrase: "correct horse battery")
        #expect(again.withUnsafeBytes { Data($0) } == key.withUnsafeBytes { Data($0) })
        var newer = info; newer.format = 3
        #expect(throws: CompanionPackage.Failure.newerFormat(3)) { _ = try CompanionPackage.key(for: newer, passphrase: "correct horse battery") }
        var bytes = Data(count: 2_500_000)
        for i in bytes.indices { bytes[i] = UInt8(truncatingIfNeeded: i &* 31) }
        let src = root.appendingPathComponent("claim.pdf"); try bytes.write(to: src)
        let enc = root.appendingPathComponent("x.kenc"), out = root.appendingPathComponent("out")
        try CompanionPackage.encryptFile(src, to: enc, key: key)
        let sealed = try Data(contentsOf: enc)
        #expect(sealed.range(of: Data("claim".utf8)) == nil && sealed.range(of: bytes.prefix(64)) == nil)
        try CompanionPackage.decryptFile(enc, to: out, key: key)
        #expect(try Data(contentsOf: out) == bytes)
        try? FileManager.default.removeItem(at: out)
        let other = SymmetricKey(size: .bits256)
        #expect(throws: (any Error).self) { try CompanionPackage.decryptFile(enc, to: out, key: other) }
        #expect(!FileManager.default.fileExists(atPath: out.path), "no partial output")
        var flipped = sealed; flipped[flipped.count - 10] ^= 1; try flipped.write(to: enc)
        #expect(throws: (any Error).self) { try CompanionPackage.decryptFile(enc, to: out, key: key) }
        try sealed.prefix(sealed.count - 100).write(to: enc)
        #expect(throws: (any Error).self) { try CompanionPackage.decryptFile(enc, to: out, key: key) }
        // Drop the last chunk: the file ends without its final chunk.
        let header = 8 + 1 + 36
        let firstLen = sealed[header..<(header + 4)].reduce(0) { ($0 << 8) | Int($1) }
        let firstEnd = header + 4 + firstLen
        let secondLen = sealed[firstEnd..<(firstEnd + 4)].reduce(0) { ($0 << 8) | Int($1) }
        let secondEnd = firstEnd + 4 + secondLen
        try sealed.prefix(secondEnd).write(to: enc)
        #expect(throws: (any Error).self) { try CompanionPackage.decryptFile(enc, to: out, key: key) }
        // Swap the first two chunks.
        var swapped = sealed.prefix(header)
        swapped.append(sealed[firstEnd..<secondEnd]); swapped.append(sealed[header..<firstEnd]); swapped.append(sealed[secondEnd...])
        try swapped.write(to: enc)
        #expect(throws: (any Error).self) { try CompanionPackage.decryptFile(enc, to: out, key: key) }
        // The sealed map of names.
        let map = ["F1": CompanionPackage.Source(file: "a.kenc", name: "Secret witness list.pdf", byteSize: 3)]
        let m = try CompanionPackage.sealSources(map, key: key)
        #expect(m.range(of: Data("witness".utf8)) == nil)
        #expect(try CompanionPackage.openSources(m, key: key) == map)
        #expect(throws: CompanionPackage.Failure.self) { _ = try CompanionPackage.openSources(m, key: other) }
    }

    // MARK: C03

    @Test("C03: a case package holds only that case's permitted documents — another case's, a privileged one and everything else in the library are absent from the list, the text, the originals and the tables", .timeLimit(.minutes(5)))
    func casePackage() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        // Case A holds both documents; the press release is marked privileged. Case B holds only the decision.
        try await f.db.exec("UPDATE knowledge_objects SET privileged = 1 WHERE file_id = ?;", [.uuid(f.exclusiveFile)])
        let a = try await f.state.companionCasePreview(caseID: f.caseA)
        #expect(a.caseTitle == "Case A — secret title")
        #expect(a.included.map(\.title) == ["lawyer-decision.txt"], "included: \(a.included.map(\.title))")
        #expect(a.excluded.map(\.title) == ["investigator-press-release.txt"] && a.excluded.first?.reason == .privileged)
        let out = f.temp.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let review = try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Mays & Kerr", purpose: "Pre-action disclosure", includeOriginals: true)
        let summary = try await f.state.exportCompanionPackage(to: out, scope: .casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: review), includeOriginals: true,
                                                               passphrase: "correct horse battery")
        #expect(summary.contains("Sender fingerprint"))
        let snap = try #require(try FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil).first { $0.pathExtension == "kalsnapshot" })
        let (verdict, entries) = SnapshotVerifier.verify(snap)
        #expect(verdict.isVerified)
        let l = try SnapshotLedger(folder: snap, entries: entries, passphrase: "correct horse battery")
        #expect(l.package?.kind == .casePackage)
        let docs = try l.documents().items
        #expect(docs.map(\.title) == ["lawyer-decision.txt"])
        // Only the four tables the viewer reads (and the search index's own) exist: no other case, entity, history or report.
        let dbURL = snap.appendingPathComponent(try #require(entries.first { $0.kind == "database" }).relativePath)
        let tables = try Self.tables(dbURL, passphrase: "correct horse battery")
        #expect(tables.subtracting(["files", "knowledge_objects", "chunks", "package_info"]).allSatisfy { $0.hasPrefix("chunks_fts") }, "\(tables)")
        // The original travels encrypted and opens as the decision only.
        let previews = CompanionPreviewStore(root: f.temp.appendingPathComponent("previews"))
        let opened = try l.previewOriginal(fileID: docs[0].fileID, store: previews)
        #expect(opened.lastPathComponent == "lawyer-decision.txt")
        for name in try FileManager.default.contentsOfDirectory(atPath: snap.path) { #expect(!name.contains("press") && !name.contains("decision")) }
        #expect(try l.counts().documents == 1)
    }

    @Test("C03 (2026-12-13): a case package exports only the approved review — no review, another case's or recipient's review, a privilege change after the preview and a file replaced at the same path are all refused with nothing written", .timeLimit(.minutes(5)))
    func disclosureBoundToReview() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let out = f.temp.appendingPathComponent("out-review", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        func export(_ scope: CompanionExportScope, originals: Bool = true) async throws {
            _ = try await f.state.exportCompanionPackage(to: out, scope: scope, includeOriginals: originals, passphrase: "correct horse battery")
        }
        func written() throws -> Int { try FileManager.default.contentsOfDirectory(atPath: out.path).count }
        let review = try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Mays & Kerr", purpose: "Pre-action disclosure", includeOriginals: true)
        #expect(review.items.map(\.title) == ["lawyer-decision.txt"] && review.items.allSatisfy { $0.contentSHA256 != nil })
        // The revision changes with the recipient and the originals choice; who reviewed does not change it.
        let other = try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Someone else", purpose: "Pre-action disclosure", includeOriginals: true)
        #expect(other.revision != review.revision)
        #expect(try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Mays & Kerr", purpose: "Pre-action disclosure", includeOriginals: false).revision != review.revision)
        await #expect(throws: CompanionDisclosureError.notApproved) { try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: nil)) }
        await #expect(throws: CompanionDisclosureError.notApproved) { try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: other)) }
        await #expect(throws: CompanionDisclosureError.notApproved) { try await export(.casePackage(caseID: f.caseA, recipient: "Mays & Kerr", approved: review)) }
        await #expect(throws: CompanionDisclosureError.notApproved) { try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: review), originals: false) }
        // A file replaced at the same path after the review: the bytes no longer match the approved digest.
        let url = try #require(try await f.db.query("SELECT url FROM files WHERE url LIKE '%lawyer-decision%' LIMIT 1;", []).first?.string(0).flatMap(URL.init(string:)))
        let original = try Data(contentsOf: url)
        try Data("a different decision".utf8).write(to: url)
        await #expect(throws: CompanionDisclosureError.originalChanged("lawyer-decision.txt")) {
            try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: review))
        }
        try original.write(to: url)
        // Privilege changed after the preview: the review no longer describes the case.
        try await f.db.exec("UPDATE files SET privileged = 1 WHERE url LIKE '%lawyer-decision%';", [])
        await #expect(throws: CompanionDisclosureError.reviewChanged) { try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: review)) }
        #expect(try written() == 0, "no package from any refused export")
        try await f.db.exec("UPDATE files SET privileged = 0 WHERE url LIKE '%lawyer-decision%';", [])
        try await export(.casePackage(caseID: f.caseB, recipient: "Mays & Kerr", approved: review))
        #expect(try written() == 1, "the approved package, once")
    }

    // MARK: C03 — the disclosure history (2026-12-13)

    static func disclosureRows(_ db: Database, _ caseID: UUID) async throws -> [(issue: String, state: String)] {
        try await db.query("SELECT issue_id, state FROM case_disclosure_events WHERE upper(case_id) = upper(?) ORDER BY occurred_at, state;",
                           [.text(caseID.uuidString)]).map { ($0.string(0) ?? "", $0.string(1) ?? "") }
    }

    @Test("C03 (2026-12-13): every case package is a recorded disclosure — prepared before it is made available, then exported; two cases kept apart; a restricted document is an omission; the approved items, the package and the final event agree; a failed encryption, an interrupted write and a failed case-log insert leave no package and no issue; a failed final record shows 'Exported, record pending' and a crash before or after publication is reconciled once; replay adds nothing; sent and received are recorded in order", .timeLimit(.minutes(5)))
    func disclosureHistory() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let out = f.temp.appendingPathComponent("out-disclosure", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let pass = "correct horse battery"
        func everything() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: out.path).sorted() }   // hidden names too
        func packages() throws -> [URL] {
            try FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil).filter { $0.pathExtension == "kalsnapshot" }
        }
        func export(_ c: UUID, _ r: CompanionDisclosureReview, _ faults: CompanionDisclosureFaults? = nil) async throws -> String {
            try await CompanionDisclosureFaults.$current.withValue(faults) {
                try await f.state.exportCompanionPackage(to: out, scope: .casePackage(caseID: c, recipient: r.recipient, approved: r),
                                                         includeOriginals: r.includeOriginals, passphrase: pass)
            }
        }
        let ledger = await f.db.url
        // Case A: the press release is privileged — an omission with its reason, never in the package.
        try await f.db.exec("UPDATE knowledge_objects SET privileged = 1 WHERE file_id = ?;", [.uuid(f.exclusiveFile)])
        let reviewA = try await f.state.companionDisclosureReview(caseID: f.caseA, recipient: "Counsel for the claimant", purpose: "Disclosure under the order of 3 May", includeOriginals: true)
        let reviewB = try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Mays & Kerr", purpose: "Pre-action disclosure", includeOriginals: true)
        #expect(reviewA.omissions.map(\.title) == ["investigator-press-release.txt"] && reviewA.omissions.first?.reason == "privileged")
        #expect(reviewA.items.allSatisfy { $0.sourceVersionID != nil }, "each approved item names its exact source version")
        // A purpose is required.
        let noPurpose = try await f.state.companionDisclosureReview(caseID: f.caseB, recipient: "Mays & Kerr", purpose: "  ", includeOriginals: true)
        await #expect(throws: CompanionDisclosureError.noPurpose) { _ = try await export(f.caseB, noPurpose) }

        // Failure paths first (written before the code existed they did not compile; now each must leave nothing).
        await #expect(throws: (any Error).self) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.encryption)) }
        await #expect(throws: (any Error).self) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.packageWrite)) }
        await #expect(throws: CompanionDisclosureError.caseLogUnavailable) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.preparedRecord)) }
        await #expect(throws: (any Error).self) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.publish)) }
        let leftovers = try everything()
        #expect(leftovers == [], "no package, staged copy or partial folder after a failed encryption, write, case-log insert or publication: \(leftovers)")
        var rowsB = try await Self.disclosureRows(f.db, f.caseB)
        #expect(rowsB.map(\.state) == ["prepared", "failed"], "only the failed publication was prepared (and recorded as failed): \(rowsB)")
        #expect(CompanionDisclosureJournal.all(besideLedgerAt: ledger).isEmpty)

        // The ordinary path, for two cases.
        let summaryA = try await export(f.caseA, reviewA)
        let summaryB = try await export(f.caseB, reviewB)
        #expect(summaryA.contains("Disclosure recorded") && summaryB.contains("Disclosure recorded"))
        #expect(try packages().count == 2)
        let historyA = try await f.state.companionDisclosureHistory(caseID: f.caseA)
        let historyB = try await f.state.companionDisclosureHistory(caseID: f.caseB)
        #expect(historyA.count == 1 && historyB.count == 2, "each case sees only its own issues")
        let issueA = try #require(historyA.first)
        #expect(issueA.status == .exported && issueA.record.steps.map(\.state) == [.prepared, .exported])
        #expect(issueA.record.recipient == "Counsel for the claimant" && issueA.record.purpose == "Disclosure under the order of 3 May")
        #expect(issueA.record.approvalRevision == reviewA.revision && issueA.record.items == reviewA.items && issueA.record.omissions == reviewA.omissions)
        #expect(issueA.record.packageFormat == "kalsnapshot.casePackage.v2" && issueA.record.includesOriginals)
        // The package that left is the one recorded: its manifest digest, its documents, its originals; nothing unapproved.
        let packA = try #require(try packages().first { $0.lastPathComponent == issueA.record.packageName })
        #expect(CompanionDisclosureLog.sha(try Data(contentsOf: packA.appendingPathComponent(BackupService.manifestName))) == issueA.record.manifestSHA256)
        let (verdict, entries) = SnapshotVerifier.verify(packA)
        #expect(verdict.isVerified)
        let l = try SnapshotLedger(folder: packA, entries: entries, passphrase: pass)
        let docs = try l.documents().items
        #expect(Set(docs.map(\.title)) == Set(reviewA.items.map(\.title)))
        for name in try FileManager.default.contentsOfDirectory(atPath: packA.path) { #expect(!name.contains("press") && !name.contains("decision")) }
        for d in docs {
            let opened = try l.previewOriginal(fileID: d.fileID, store: CompanionPreviewStore(root: f.temp.appendingPathComponent("prev-\(d.fileID)")))
            #expect(CompanionDisclosureLog.sha(try Data(contentsOf: opened)) == reviewA.items.first { $0.fileID?.uuidString.lowercased() == d.fileID.lowercased() }?.contentSHA256)
        }
        // Nothing in the case log holds the passphrase.
        let words = try await f.db.query("SELECT group_concat(items_json || omissions_json || outcome || purpose || recipient) FROM case_disclosure_events;", []).first?.string(0) ?? ""
        #expect(!words.contains(pass))

        // A failed final record: the package is there; the history says "Exported, record pending"; reconciliation finishes it once.
        let pendingSummary = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.finalRecord))
        #expect(pendingSummary.contains("Exported, record pending"))
        let pendingIssue = try #require(CompanionDisclosureJournal.all(besideLedgerAt: ledger).first?.issueID)
        let pendingRecord = try #require(try await CompanionDisclosureLog(database: f.db).history(caseID: f.caseB).first { $0.issueID == pendingIssue })
        #expect(CompanionDisclosureLog.status(of: pendingRecord, journals: CompanionDisclosureJournal.all(besideLedgerAt: ledger)) == .exportedRecordPending)
        #expect(await CompanionDisclosureReconciler.reconcile(log: CompanionDisclosureLog(database: f.db), ledgerURL: ledger) == 1)
        #expect(await CompanionDisclosureReconciler.reconcile(log: CompanionDisclosureLog(database: f.db), ledgerURL: ledger) == 0)
        rowsB = try await Self.disclosureRows(f.db, f.caseB)
        #expect(rowsB.filter { $0.issue.lowercased() == pendingIssue.uuidString.lowercased() }.map(\.state) == ["prepared", "exported"])

        // A crash after publication: exported once on reconcile. A crash before publication: the staged copy goes, failed once.
        await #expect(throws: CompanionDisclosureSimulatedCrash.self) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.crashAfterPublish)) }
        let afterPublish = try #require(CompanionDisclosureJournal.all(besideLedgerAt: ledger).first)
        #expect(FileManager.default.fileExists(atPath: afterPublish.destination))
        // The next export starts by finishing the earlier interrupted issue (once), then crashes before its own publication.
        await #expect(throws: CompanionDisclosureSimulatedCrash.self) { _ = try await export(f.caseB, reviewB, CompanionDisclosureFaults(.crashBeforePublish)) }
        let beforePublish = try #require(CompanionDisclosureJournal.all(besideLedgerAt: ledger).first)
        #expect(beforePublish.issueID != afterPublish.issueID && CompanionDisclosureJournal.all(besideLedgerAt: ledger).count == 1)
        #expect(try everything().contains { $0.hasSuffix(".issuing") }, "the crash left its staged copy")
        let history = try await f.state.companionDisclosureHistory(caseID: f.caseB)   // reconciles first
        #expect(CompanionDisclosureJournal.all(besideLedgerAt: ledger).isEmpty)
        #expect(!(try everything().contains { $0.hasSuffix(".issuing") }), "the staged copy of the unpublished issue is removed")
        for (j, expected) in [(afterPublish, CompanionDisclosureState.exported), (beforePublish, .failed)] {
            let r = try #require(history.first { $0.record.issueID == j.issueID })
            #expect(r.record.state == expected && r.record.steps.count == 2, "\(r.record.steps.map(\.state))")
        }
        #expect(try packages().count == 4, "A, B, the pending one and the one published before the crash")

        // Replay adds nothing; sent and received follow export in order; a refused order changes nothing.
        let log = CompanionDisclosureLog(database: f.db)
        #expect(try await log.record(.exported, issueID: issueA.record.issueID, caseID: f.caseA, actor: "Tester", outcome: "replayed") == false)
        let failedIssue = try #require(history.first { $0.record.state == .failed }).record.issueID
        await #expect(throws: (any Error).self) { try await log.record(.sent, issueID: failedIssue, caseID: f.caseB, actor: "Tester", outcome: "x") }
        await #expect(throws: (any Error).self) { try await log.record(.received, issueID: issueA.record.issueID, caseID: f.caseA, actor: "Tester", outcome: "x") }
        try await f.state.recordCompanionDisclosure(.sent, issueID: issueA.record.issueID, caseID: f.caseA, note: "Handed over on a USB stick")
        try await f.state.recordCompanionDisclosure(.received, issueID: issueA.record.issueID, caseID: f.caseA, note: "")
        let finalA = try #require(try await f.state.companionDisclosureHistory(caseID: f.caseA).first)
        #expect(finalA.status == .received && finalA.record.steps.map(\.state) == [.prepared, .exported, .sent, .received])
        // Append-only: an edit or a delete outside an erasure is refused.
        await #expect(throws: (any Error).self) { try await f.db.exec("UPDATE case_disclosure_events SET recipient = 'x';", []) }
        await #expect(throws: (any Error).self) { try await f.db.exec("DELETE FROM case_disclosure_events;", []) }
        // Sealed under caseAction: the chain seals and verifies.
        let chain = AuditChainService(database: f.db, secret: Data("c03-seal".utf8), eventProvider: { try await CaseAuditSources.events(f.db) })
        #expect(try await chain.seal() > 0)
        let verification = try await chain.verify()
        #expect(verification.isIntact, "\(verification)")
        let sealed = try await f.db.query("SELECT COUNT(*) FROM audit_chain a JOIN case_disclosure_events d ON a.event_id IN (d.id, upper(d.id)) WHERE a.source = 'caseAction';", []).first?.int(0) ?? 0
        let all = try await f.db.query("SELECT COUNT(*) FROM case_disclosure_events;", []).first?.int(0) ?? 0
        #expect(sealed == all && all > 0)
    }

    static func tables(_ url: URL, passphrase: String) throws -> Set<String> {
        let copy = url.deletingLastPathComponent().appendingPathComponent("check-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: url, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let l = try SnapshotLedger(folder: url.deletingLastPathComponent(), entries: [SnapshotVerifier.Entry(relativePath: copy.lastPathComponent, byteSize: 0, sha256: "", kind: "database")],
                                   passphrase: passphrase)
        return Set(try l.tableNames())
    }

    // MARK: C10 / C11

    @Test("C10/C11: the bundled sample is fictional, opens without a Mac, and finds the repeated invoice number in each occurrence; every viewer string is in the catalogue")
    func sampleAndStrings() throws {
        let root = SmartMapS9Tests.repoRoot
        let sample = try ViewerSample.load(from: Data(contentsOf: root.appendingPathComponent("KalsmritikoshViewer/SampleArchive.json")))
        #expect(sample.notice.contains("invented") && sample.documents.count == 4)
        let hits = sample.search("HLS-2041")
        // Two in the first copy, one in the emailed copy, one on the statement's page 1 — page 3 writes "HLS2041" (exact words).
        #expect(hits.count == 4 && Set(hits.map(\.document.id)).count == 3)
        #expect(sample.search("refunded the second payment").count == 1 && sample.search("paid twice twice").isEmpty)
        #expect(sample.digest(sample.documents[0]).count == 64)
        // C11 — every ViewerText literal has its key in Viewer.xcstrings with all ten translations.
        let cat = try L10nTestSupport.strings("KalsmritikoshViewer/Viewer.xcstrings")
        let rx = try NSRegularExpression(pattern: #"ViewerText\.(?:text|format)\(\s*"([^"]+)""#)
        var keys = Set<String>()
        for f in try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("KalsmritikoshViewer").path) where f.hasSuffix(".swift") {
            let s = try String(contentsOf: root.appendingPathComponent("KalsmritikoshViewer").appendingPathComponent(f), encoding: .utf8)
            let ns = s as NSString
            for m in rx.matches(in: s, range: NSRange(location: 0, length: ns.length)) { keys.insert(ns.substring(with: m.range(at: 1))) }
            // No English literal handed straight to a SwiftUI label in the viewer's own screens.
            for bad in [#"Text(""#, #"Button(""#, #"Label(""#, #"Section(""#, #"TextField(""#, #"Toggle(""#] where f != "ViewerText.swift" {
                #expect(!s.contains(bad), "\(f) shows an English literal (\(bad)…); use ViewerText")
            }
        }
        #expect(keys.count > 150)
        for k in keys {
            let entry: [String: Any] = cat[k] ?? [:]
            let locs: [String: Any] = entry["localizations"] as? [String: Any] ?? [:]
            let missing = L10nTestSupport.targets.filter { locs[$0] == nil }
            #expect(missing.isEmpty, "\(k) has no translation in \(missing)")
        }
    }
}
#endif
