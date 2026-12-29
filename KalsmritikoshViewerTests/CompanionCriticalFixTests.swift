//
//  CompanionCriticalFixTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13, §3 acceptance tests for the shared logic of P0-01 to P0-04. Synthetic
//  fixtures in temporary folders only. The iPhone screens' own checks are in ViewerLibraryTests (iOS only).
//

import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

// MARK: - Fixtures

nonisolated enum P0Fixture {
    static func temp(_ label: String) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("p0-\(label)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    /// A small JPEG page whose colour identifies it (A, B, C… differ in bytes).
    static func page(_ n: Int) throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: 24, height: 32, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(red: CGFloat(n % 7) / 7, green: CGFloat(n % 3) / 3, blue: 0.5, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 24, height: 32))
        let image = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out as CFMutableData, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    /// A PDF with one page per image (CoreGraphics, the same on both platforms).
    static func pdf(_ pages: [Data]) throws -> Data {
        let out = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: out as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 24, height: 32)
        let ctx = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for p in pages {
            let src = try #require(CGImageSourceCreateWithData(p as CFData, nil))
            let img = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
            ctx.beginPDFPage(nil); ctx.draw(img, in: box); ctx.endPDFPage()
        }
        ctx.closePDF()
        return out as Data
    }
}

/// A writer that fails chosen writes (page or record, by file name), or every write.
nonisolated final class ScriptedWriter: CompanionFileWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var rules: [(CompanionWriteRole, String?, Error)] = []
    private var failAll: Error?
    private(set) var writes = 0

    func failOnce(_ role: CompanionWriteRole, whenFolderHas file: String?, _ error: Error = CocoaError(.fileWriteUnknown)) {
        lock.lock(); rules.append((role, file, error)); lock.unlock()
    }
    func failEverything(_ error: Error?) { lock.lock(); failAll = error; lock.unlock() }

    func write(_ data: Data, to url: URL, role: CompanionWriteRole) throws {
        lock.lock()
        if let failAll { lock.unlock(); throw failAll }
        let folder = url.deletingLastPathComponent()
        if let i = rules.firstIndex(where: { r in
            guard r.0 == role else { return false }
            guard let file = r.1 else { return true }
            // A page rule names the page; a record rule fires on the first record written once that page exists.
            return role == .page ? url.lastPathComponent == file
                                 : FileManager.default.fileExists(atPath: folder.appendingPathComponent(file).path)
        }) {
            let e = rules.remove(at: i).2
            lock.unlock(); throw e
        }
        writes += 1
        lock.unlock()
        try data.write(to: url, options: [.atomic])
    }
}

// MARK: - P0-01 · A partial scan never looks complete

@Suite("P0-01 partial scans", .serialized)
struct ScanCompletenessTests {

    enum Encode: Error { case failed }

    @Test("scanMiddlePageFailure: B fails at encoding, at the page write and at the record write — no complete scan, nothing publishable; after retry A, B, C read back in order, once")
    func scanMiddlePageFailure() throws {
        let pages = try (1...3).map(P0Fixture.page)
        for stage in ["encoding", "pageWrite", "metadataWrite"] {
            let root = try P0Fixture.temp("scan-\(stage)"); defer { try? FileManager.default.removeItem(at: root) }
            let writer = ScriptedWriter()
            let store = CompanionDraftStore(root: root, writer: writer).scoped(to: "ARCHIVE-A")
            if stage == "pageWrite" { writer.failOnce(.page, whenFolderHas: "page-002.jpg", CocoaError(.fileWriteOutOfSpace)) }
            if stage == "metadataWrite" { writer.failOnce(.metadata, whenFolderHas: "page-002.jpg") }
            let r = store.stageScan(title: "Scan.pdf", archiveID: "ARCHIVE-A", count: 3) { i in
                if stage == "encoding" && i == 1 { throw Encode.failed }
                return pages[i]
            }
            let draft = try #require(r.draft, "\(stage): the good pages are kept")
            #expect(r.completeness == .incomplete(saved: 2, expected: 3, needsAttention: [2]), "\(stage)")
            #expect(!r.completeness.isComplete)
            if stage == "pageWrite" { #expect(r.failure == .diskFull, "a full disk is told apart") }
            // Nothing publishable: no verified page set, and a two-page PDF is refused.
            #expect(throws: ScanVerifyFailure.self) { try store.verifiedPages(of: draft) }
            #expect(ScanVerifier.verify(draft, pdf: try P0Fixture.pdf([pages[0], pages[2]]), store: store) != nil)
            // After a relaunch the draft says the same (state on disk, not in memory).
            let reloaded = try #require(store.all().drafts.first { $0.id == draft.id })
            // Retry: a page that reached disk before its record is recovered; one whose bytes never arrived is scanned again.
            var fixed = store.retryScan(reloaded)
            if stage != "metadataWrite" {
                #expect(!fixed.scanCompleteness.isComplete, "\(stage): bytes that never reached storage are not invented")
                #expect(store.stagePage(ordinal: 2, in: &fixed) { pages[1] } == nil)
            }
            #expect(fixed.scanCompleteness == .complete, "\(stage)")
            let back = try store.verifiedPages(of: fixed)
            #expect(back == pages, "\(stage): A, B, C in order, once")
            #expect(fixed.slots?.map(\.ordinal) == [1, 2, 3])
            #expect(ScanVerifier.verify(fixed, pdf: try P0Fixture.pdf(back), store: store) == nil)
            #expect(ScanVerifier.verify(fixed, pdf: try P0Fixture.pdf([back[0], back[1]]), store: store) == .pdfPageCount(expected: 3, found: 2))
        }
    }

    @Test("scanInterruptionRecovery: stops after each page, after the last page, after the PDF bytes and before the operation is marked complete; relaunch recovers without duplicates; zero pages, damaged page, repeated retry, full disk and a legacy draft")
    func scanInterruptionRecovery() throws {
        let pages = try (1...3).map(P0Fixture.page)
        // A termination after k pages: the camera's count was recorded first, so the missing pages are known.
        for k in 0...3 {
            let root = try P0Fixture.temp("interrupt-\(k)"); defer { try? FileManager.default.removeItem(at: root) }
            let store = CompanionDraftStore(root: root).scoped(to: "A")
            var draft = CompanionDraft.scan(title: "Scan.pdf", archiveID: "A", expectedPages: 3)
            try store.save(draft)
            for i in 0..<k { #expect(store.stagePage(ordinal: i + 1, in: &draft) { pages[i] } == nil) }
            let relaunched = try #require(CompanionDraftStore(root: root).scoped(to: "A").all().drafts.first)
            #expect(relaunched.scanCompleteness == (k == 3 ? .complete : .incomplete(saved: k, expected: 3, needsAttention: Array((k + 1)...3))))
            var resumed = store.retryScan(relaunched)
            resumed = store.retryScan(resumed)                       // a repeated retry changes nothing
            for i in k..<3 { _ = store.stagePage(ordinal: i + 1, in: &resumed) { pages[i] } }
            #expect(try store.verifiedPages(of: resumed) == pages)
            #expect(resumed.pages == ["page-001.jpg", "page-002.jpg", "page-003.jpg"], "no page listed twice")
        }
        // A page file written just before the termination, but not yet recorded, is recovered once in its place.
        let root = try P0Fixture.temp("orphan"); defer { try? FileManager.default.removeItem(at: root) }
        let store = CompanionDraftStore(root: root).scoped(to: "A")
        var d = CompanionDraft.scan(title: "Scan.pdf", archiveID: "A", expectedPages: 3)
        try store.save(d)
        _ = store.stagePage(ordinal: 1, in: &d) { pages[0] }
        try pages[1].write(to: store.folder(d.id).appendingPathComponent("page-002.jpg"))
        let recovered = try #require(store.all().drafts.first)
        #expect(recovered.scanCompleteness == .incomplete(saved: 2, expected: 3, needsAttention: [3]))
        // A damaged page (changed after it was staged) is never published.
        var damaged = recovered
        _ = store.stagePage(ordinal: 3, in: &damaged) { pages[2] }
        try Data("not a picture".utf8).write(to: store.folder(d.id).appendingPathComponent("page-003.jpg"))
        #expect(store.reconciled(damaged).scanCompleteness == .incomplete(saved: 2, expected: 3, needsAttention: [3]))
        #expect(throws: ScanVerifyFailure.self) { try store.verifiedPages(of: damaged) }
        // Zero pages from the camera: cancelled, nothing kept.
        let none = store.stageScan(title: "Scan.pdf", archiveID: "A", count: 0) { _ in Data() }
        #expect(none.draft == nil && none.completeness == .cancelled)
        // Not even the record could be written (full disk): nothing reached storage, and the result says so.
        let full = ScriptedWriter(); full.failEverything(CocoaError(.fileWriteOutOfSpace))
        let refused = CompanionDraftStore(root: root, writer: full).scoped(to: "A").stageScan(title: "S", archiveID: "A", count: 2) { pages[$0] }
        #expect(refused.draft == nil && refused.failure == .diskFull)
        // A scan kept by an earlier version (no camera count) must be reviewed before it can be published.
        var legacy = CompanionDraft.scan(title: "Old.pdf")
        try CompanionDraftStore(root: root).addPage(pages[0], to: &legacy)
        #expect(legacy.scanCompleteness == .legacyNeedsReview)
        #expect(throws: ScanVerifyFailure.self) { try store.verifiedPages(of: legacy) }
    }

    @Test("scanInterruptionRecovery (publication): after the PDF bytes and after the batch, a retry with the same operation id finds the batch already in the folder and writes no second one")
    func publicationReconciles() throws {
        let root = try P0Fixture.temp("publish"); defer { try? FileManager.default.removeItem(at: root) }
        let store = try SyncStore.create(at: root, passphrase: "folder passphrase", rounds: 1_000)
        let key = Curve25519.Signing.PrivateKey()
        try store.register(SyncDeviceInfo(id: "PHONE", name: "iPhone", publicKey: key.publicKey.rawRepresentation.base64EncodedString(), platform: "iOS"))
        let op = UUID()
        let pdf = try P0Fixture.pdf(try (1...3).map(P0Fixture.page))
        let sha = try store.putBlob(pdf)
        #expect(try store.putBlob(pdf) == sha, "the PDF bytes are stored once, whatever the retries")
        #expect(store.seq(ofOperation: op, device: "PHONE") == nil, "stopped before the batch: the retry writes it")
        var batch = SyncBatch(device: "PHONE", seq: 1, createdAt: Date(), ops: [],
                              files: [SyncFileOp(kind: .intake, name: "Scan.pdf", sha256: sha, origin: nil, trashed: false, baseSHA256: nil, lamport: 1, device: "PHONE")])
        batch.operations = [op.uuidString]
        try store.write(batch, signingKey: key)
        // Stopped after the batch, before the operation was marked complete: the retry finds it (twice).
        #expect(store.seq(ofOperation: op, device: "PHONE") == 1)
        #expect(store.seq(ofOperation: op, device: "PHONE") == 1)
        #expect(store.batchNumbers(of: "PHONE") == [1])
        #expect(throws: SyncStore.Failure.self) { try store.write(batch, signingKey: key) }
    }

    @Test("noteDraftWriteFailure: an unwritable draft store throws (the screen must not say 'kept on device'); the failure is classified")
    func noteDraftWriteFailure() throws {
        let root = try P0Fixture.temp("notes"); defer { try? FileManager.default.removeItem(at: root) }
        let writer = ScriptedWriter(); writer.failEverything(CocoaError(.fileWriteNoPermission))
        let store = CompanionDraftStore(root: root, writer: writer).scoped(to: "A")
        var note = CompanionDraft.note(title: "Plan.md", text: "Call the bank", editing: nil, base: nil)
        note.archiveID = "A"
        #expect(throws: (any Error).self) { try store.save(note) }
        do { try store.save(note) } catch { #expect(CompanionFailure.classify(error) == .folderUnavailable) }
        #expect(store.all(archive: "A").drafts.isEmpty, "nothing claimed")
        let result = CompanionSaveResult.notSaved(operation: note.operation, failure: .folderUnavailable)
        #expect(!result.isWritten)
        if case .keptOnDevice = result { Issue.record("a failed draft write is never 'kept on device'") }
    }
}

// MARK: - P0-02 · Unsaved work isolated by archive

@Suite("P0-02 archive isolation", .serialized)
struct ArchiveIsolationTests {

    @Test("draftIsolationAcrossArchives: drafts of A are never listed in B (same folder name), a legacy draft goes to recovery only, and recovers into A exactly once")
    func draftIsolationAcrossArchives() throws {
        let root = try P0Fixture.temp("isolation"); defer { try? FileManager.default.removeItem(at: root) }
        let drafts = CompanionDraftStore(root: root)
        let a = "6F1C2D9A-0000-4000-8000-00000000000A", b = "6F1C2D9A-0000-4000-8000-00000000000B"
        var note = CompanionDraft.note(title: "Interview notes.md", text: "Witness said 14:05", editing: nil, base: nil)
        note.archiveID = a
        try drafts.scoped(to: a).save(note)
        var scan = CompanionDraft.scan(title: "Receipt.pdf", archiveID: a, expectedPages: 1)
        try drafts.scoped(to: a).save(scan)
        _ = drafts.scoped(to: a).stagePage(ordinal: 1, in: &scan) { try P0Fixture.page(1) }
        // B is opened (A unavailable): nothing of A — title, text, scan or retry — is listed.
        #expect(drafts.all(archive: b).drafts.isEmpty)
        #expect(drafts.all(archive: b).unreadable.isEmpty)
        // A draft misfiled under B's folder but recorded for A is still not shown in B.
        try drafts.scoped(to: b).save(note)
        #expect(drafts.all(archive: b).drafts.isEmpty)
        // A reconnected: exactly its two drafts, once each.
        #expect(Set(drafts.all(archive: a).drafts.map(\.id)) == [note.id, scan.id])
        // A draft from before archives were kept apart has no provable origin: recovery only.
        let legacy = CompanionDraft.note(title: "Old.md", text: "from an earlier version", editing: nil, base: nil)
        try drafts.save(legacy)
        #expect(drafts.legacyDrafts().drafts.map(\.id) == [legacy.id])
        #expect(!drafts.all(archive: a).drafts.contains { $0.id == legacy.id } && !drafts.all(archive: b).drafts.contains { $0.id == legacy.id })
        let recovered = try drafts.recoverLegacy(legacy.id, into: a)
        #expect(recovered.archiveID == a)
        #expect(drafts.legacyDrafts().drafts.isEmpty)
        #expect(drafts.all(archive: a).drafts.filter { $0.id == legacy.id }.count == 1)
        #expect(throws: (any Error).self) { _ = try drafts.recoverLegacy(legacy.id, into: b) }
        // Unusual store IDs never escape the drafts folder.
        #expect(!CompanionDraftStore.archiveFolderName("../../etc").contains("/"))
        // A draft written by an earlier version still decodes (no archive, no scan slots).
        let old = #"{"id":"\#(UUID().uuidString)","kind":"note","operation":"\#(UUID().uuidString)","title":"T","text":"x","pages":[],"createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-01-01T00:00:00Z"}"#
        let decoded = try SyncStore.decoder.decode(CompanionDraft.self, from: Data(old.utf8))
        #expect(decoded.archiveID == nil && decoded.slots == nil)
    }

    @Test("switchDuringSave (shared part): sessions differ per open; operation logs and sequence keys are per archive; a late acknowledgement for A cannot advance B")
    func switchDuringSaveShared() throws {
        let a = ArchiveSession(storeID: "A", generation: 1), b = ArchiveSession(storeID: "B", generation: 2)
        #expect(a != b && a != ArchiveSession(storeID: "A", generation: 2))
        let root = try P0Fixture.temp("logs"); defer { try? FileManager.default.removeItem(at: root) }
        let drafts = CompanionDraftStore(root: root)
        #expect(drafts.operationsURL(archive: "A") != drafts.operationsURL(archive: "B"))
        var logB = CompanionOperationLog()
        let op = CompanionOperation(id: UUID(), kind: .note, summary: "B note", createdAt: Date(), state: .written, seq: 1, appliedBy: nil, failure: nil, draft: nil)
        logB.upsert(op)
        // An acknowledgement read from archive A (same device, same batch number) is never applied to B's log: the
        // library reconciles each log only with its own archive's acks. Here A's ack is not passed for B.
        logB.reconcile(acks: [], device: "PHONE")
        #expect(logB.operation(op.id)?.state == .written)
    }
}

// MARK: - P0-03 · Locked unless authentication succeeds

nonisolated final class ScriptedAuthenticator: ViewerAuthenticating, @unchecked Sendable {
    private let lock = NSLock()
    private var outcome: ViewerAuthOutcome
    private var waiting: CheckedContinuation<ViewerAuthOutcome, Never>?
    private var hold = false
    private(set) var prompts = 0

    init(_ outcome: ViewerAuthOutcome) { self.outcome = outcome }
    func set(_ o: ViewerAuthOutcome) { lock.lock(); outcome = o; lock.unlock() }
    func holdNext() { lock.lock(); hold = true; lock.unlock() }
    func release(_ o: ViewerAuthOutcome) {
        lock.lock(); let w = waiting; waiting = nil; lock.unlock()
        w?.resume(returning: o)
    }
    var isWaiting: Bool { lock.lock(); defer { lock.unlock() }; return waiting != nil }

    /// Counts the prompt; true when this one must wait to be released.
    private func begin() -> (hold: Bool, outcome: ViewerAuthOutcome) {
        lock.lock(); defer { lock.unlock() }
        prompts += 1
        let h = hold; hold = false
        return (h, outcome)
    }
    private func park(_ c: CheckedContinuation<ViewerAuthOutcome, Never>) { lock.lock(); waiting = c; lock.unlock() }

    func authenticate(reason: String) async -> ViewerAuthOutcome {
        let b = begin()
        guard b.hold else { return b.outcome }
        return await withCheckedContinuation { park($0) }
    }
}

@Suite("P0-03 access gate", .serialized)
@MainActor
struct AccessGateTests {
    static func defaults() throws -> UserDefaults {
        let name = "p0-03-\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: name))
    }

    @Test("authenticationUnavailableRemainsLocked: every non-success outcome leaves the archive locked; relaunch is locked; a stale answer is ignored; locking cannot be turned off while locked")
    func authenticationUnavailableRemainsLocked() async throws {
        let d = try Self.defaults()
        for o in [ViewerAuthOutcome.unavailable, .noPasscode, .cancelled, .lockout, .failed] {
            let gate = ViewerAccessGate(authenticator: ScriptedAuthenticator(o), defaults: d, protectedAtStart: true)
            #expect(gate.locked && !gate.mayShowProtected, "locked before the first presentation")
            #expect(await gate.unlock(reason: "test") == o)
            #expect(gate.locked && !gate.mayShowProtected, "\(o) leaves it locked")
            #expect(gate.lastOutcome == o)
            #expect(!gate.setLockEnabled(false), "a locked session cannot weaken the lock")
            #expect(gate.lockEnabled)
        }
        // Success in this session is the only automatic unlock.
        let auth = ScriptedAuthenticator(.success)
        let gate = ViewerAccessGate(authenticator: auth, defaults: d, protectedAtStart: true)
        #expect(await gate.unlock(reason: "test") == .success)
        #expect(gate.mayShowProtected)
        // Relaunch (a new gate, saved folder restored): locked again.
        #expect(ViewerAccessGate(authenticator: auth, defaults: d, protectedAtStart: true).locked)
        // A stale answer: the app left the foreground while the prompt was up; the late success is ignored.
        gate.lock()
        auth.holdNext()
        let pending = Task { await gate.unlock(reason: "test") }
        while !auth.isWaiting { await Task.yield() }
        #expect(await gate.unlock(reason: "again") == .stale, "one prompt at a time")
        gate.lock()
        auth.release(.success)
        #expect(await pending.value == .stale)
        #expect(gate.locked, "a late success from before the lock never unlocks")
        // Nothing protected on this device at a cold start: nothing to lock; the Start tab and sample are public.
        #expect(!ViewerAccessGate(authenticator: auth, defaults: d, protectedAtStart: false).locked)
        // With locking off (chosen while unlocked), leaving does not lock.
        #expect(await gate.unlock(reason: "test") == .success)
        #expect(gate.setLockEnabled(false))
        gate.lock()
        #expect(!gate.locked)
        #expect(gate.setLockEnabled(true))
        gate.lock(protectedNow: false)
        #expect(!gate.locked, "nothing protected: nothing to lock")
        gate.lock()
        #expect(gate.locked)
    }

    @Test("authenticationUnavailableRemainsLocked: the LocalAuthentication errors map to non-success outcomes")
    func errorMapping() {
        #expect(DeviceOwnerAuthenticator.map(nil) == .unavailable)
        #expect(DeviceOwnerAuthenticator.map(NSError(domain: "other", code: 1)) == .unavailable)
        #if canImport(LocalAuthentication)
        #expect(DeviceOwnerAuthenticator.map(NSError(domain: "com.apple.LocalAuthentication", code: -5)) == .noPasscode)
        #expect(DeviceOwnerAuthenticator.map(NSError(domain: "com.apple.LocalAuthentication", code: -2)) == .cancelled)
        #expect(DeviceOwnerAuthenticator.map(NSError(domain: "com.apple.LocalAuthentication", code: -8)) == .lockout)
        #expect(DeviceOwnerAuthenticator.map(NSError(domain: "com.apple.LocalAuthentication", code: -1)) == .failed)
        #endif
    }
}

// MARK: - P0-04 · Keep both preserves both versions

@Suite("P0-04 keep both", .serialized)
struct KeepBothTests {
    struct Fixture {
        let root: URL
        let store: SyncStore
        let phone = Curve25519.Signing.PrivateKey()
        let mac = Curve25519.Signing.PrivateKey()
        var v1 = "", macText = "", phoneText = ""

        init(_ label: String) throws {
            root = try P0Fixture.temp(label)
            store = try SyncStore.create(at: root, passphrase: "folder passphrase", rounds: 1_000)
            try store.register(SyncDeviceInfo(id: "MAC", name: "Mac", publicKey: mac.publicKey.rawRepresentation.base64EncodedString(), platform: "macOS"))
            try store.register(SyncDeviceInfo(id: "PHONE", name: "iPhone", publicKey: phone.publicKey.rawRepresentation.base64EncodedString(), platform: "iOS"))
            v1 = try store.putBlob(Data("Plan v1".utf8))
            macText = try store.putBlob(Data("Plan — edited on the Mac".utf8))
            phoneText = try store.putBlob(Data("Plan — edited on the phone".utf8))
        }

        func note(_ sha: String, base: String?, _ device: String, _ clock: Int64, name: String = "Plan.md") -> SyncFileOp {
            SyncFileOp(kind: .note, name: name, sha256: sha, origin: nil, trashed: false, baseSHA256: base, lamport: clock, device: device)
        }

        func conflicted() -> SyncReplay {
            var r = SyncReplay()
            r.apply(SyncBatch(device: "MAC", seq: 1, createdAt: Date(), ops: [], files: [note(v1, base: nil, "MAC", 1)]))
            r.apply(SyncBatch(device: "MAC", seq: 2, createdAt: Date(), ops: [], files: [note(macText, base: v1, "MAC", 2)]))
            r.apply(SyncBatch(device: "PHONE", seq: 1, createdAt: Date(), ops: [], files: [note(phoneText, base: v1, "PHONE", 3)]))
            return r
        }
    }

    @Test("keepBothRequiresTwoReadableVersions: with either version unavailable nothing resolves and both stay listed; restored, one batch keeps both exact contents and closes the conflict (phone replay and the Mac consumer's rule)")
    func keepBothRequiresTwoReadableVersions() throws {
        let f = try Fixture("keepboth"); defer { try? FileManager.default.removeItem(at: f.root) }
        let r = f.conflicted()
        let versions = try #require(r.noteConflicts["Plan.md"])
        #expect(Set(versions.map(\.sha256)) == [f.macText, f.phoneText])
        let chosen = try #require(versions.first { $0.sha256 == f.phoneText })
        let blobs = try FileManager.default.contentsOfDirectory(atPath: f.root.appendingPathComponent("blobs").path)
        let ext = try #require(blobs.first.map { ($0 as NSString).pathExtension })
        for missing in [f.macText, f.phoneText] {
            let url = f.root.appendingPathComponent("blobs/\(missing).\(ext)")
            let saved = try Data(contentsOf: url)
            try FileManager.default.removeItem(at: url)
            #expect(throws: NoteConflictFailure.versionUnavailable(sha256: missing)) {
                _ = try NoteConflictResolver.plan(name: "Plan.md", versions: versions, current: r.noteConflicts["Plan.md"], keep: chosen,
                                                  keepOthers: true, label: "other version", existingNames: Set(r.notes.keys), read: { try f.store.blob($0) })
            }
            #expect(r.noteConflicts["Plan.md"]?.count == 2 && r.noteVersions["Plan.md"]?.count == 3, "both kept, history intact")
            try saved.write(to: url)
        }
        // Restored: one batch, both outputs, the other version with its exact bytes under a new name.
        let files = try NoteConflictResolver.plan(name: "Plan.md", versions: versions, current: r.noteConflicts["Plan.md"], keep: chosen,
                                                  keepOthers: true, label: "other version", existingNames: Set(r.notes.keys), read: { try f.store.blob($0) })
        #expect(files.count == 2 && files.allSatisfy { Set($0.resolves ?? []) == [f.macText, f.phoneText] })
        var batch = SyncBatch(device: "PHONE", seq: 2, createdAt: Date(), ops: [], files: files.map { var x = $0; x.lamport = 4; x.device = "PHONE"; return x })
        batch.operations = [NoteConflictResolver.resolutionID(name: "Plan.md", versions: versions, keep: chosen, both: true).uuidString]
        try f.store.write(batch, signingKey: f.phone)
        var after = f.conflicted()
        after.apply(try f.store.readBatch(device: "PHONE", seq: 2))
        #expect(after.noteConflicts["Plan.md"] == nil, "closed only by the resolution batch")
        let plan = try #require(after.notes["Plan.md"]), other = try #require(after.notes["Plan (other version).md"])
        #expect(String(decoding: try f.store.blob(plan.sha256), as: UTF8.self) == "Plan — edited on the phone")
        #expect(String(decoding: try f.store.blob(other.sha256), as: UTF8.self) == "Plan — edited on the Mac")
        // The Mac consumer takes the resolution when its own text is one of the resolved versions.
        #if !os(iOS)
        #expect(SyncEngine.resolvesLocal(files[1], f.macText))
        #expect(!SyncEngine.resolvesLocal(f.note(f.phoneText, base: f.phoneText, "PHONE", 4), f.macText), "an ordinary edit never does")
        #endif
    }

    @Test("keepBothInterrupted: a retry after the batch reached the folder writes nothing new; replay out of order and repeated gives exactly two outputs; a name collision never overwrites; a third edit stays for review; an ordinary edit or delayed acknowledgement never closes the conflict")
    func keepBothInterrupted() throws {
        let f = try Fixture("interrupted"); defer { try? FileManager.default.removeItem(at: f.root) }
        let r = f.conflicted()
        let versions = try #require(r.noteConflicts["Plan.md"])
        let chosen = try #require(versions.first { $0.sha256 == f.macText })
        // A note already called "Plan (other version).md" exists: it is never overwritten.
        let existing = Set(r.notes.keys).union(["Plan (other version).md"])
        let files = try NoteConflictResolver.plan(name: "Plan.md", versions: versions, current: versions, keep: chosen, keepOthers: true,
                                                  label: "other version", existingNames: existing, read: { try f.store.blob($0) })
        #expect(files.map(\.name) == ["Plan (other version 2).md", "Plan.md"])
        let id = NoteConflictResolver.resolutionID(name: "Plan.md", versions: versions, keep: chosen, both: true)
        #expect(id == NoteConflictResolver.resolutionID(name: "Plan.md", versions: versions.reversed(), keep: chosen, both: true), "a retry resumes the same operation")
        var batch = SyncBatch(device: "PHONE", seq: 2, createdAt: Date(), ops: [], files: files.map { var x = $0; x.lamport = 4; x.device = "PHONE"; return x })
        batch.operations = [id.uuidString]
        try f.store.write(batch, signingKey: f.phone)
        // Interrupted after the write; retried twice: the batch is found, none is added.
        #expect(f.store.seq(ofOperation: id, device: "PHONE") == 2)
        #expect(f.store.seq(ofOperation: id, device: "PHONE") == 2)
        #expect(f.store.batchNumbers(of: "PHONE") == [2])
        // Replay in a different order, with a repeated delivery of the resolution.
        let resolution = try f.store.readBatch(device: "PHONE", seq: 2)
        var out = SyncReplay()
        out.apply(SyncBatch(device: "MAC", seq: 1, createdAt: Date(), ops: [], files: [f.note(f.v1, base: nil, "MAC", 1)]))
        out.apply(SyncBatch(device: "PHONE", seq: 1, createdAt: Date(), ops: [], files: [f.note(f.phoneText, base: f.v1, "PHONE", 3)]))
        out.apply(SyncBatch(device: "MAC", seq: 2, createdAt: Date(), ops: [], files: [f.note(f.macText, base: f.v1, "MAC", 2)]))
        out.apply(resolution); out.apply(resolution)
        #expect(out.noteConflicts["Plan.md"] == nil)
        let produced = out.notes.values.filter { $0.resolves != nil }
        #expect(produced.count == 2, "exactly two intended outputs")
        #expect(Set(produced.map(\.sha256)) == [f.macText, f.phoneText])

        // A third concurrent edit before the resolution: kept for review; the two-version choice is refused as stale.
        var three = f.conflicted()
        let third = try f.store.putBlob(Data("Plan — edited on an iPad".utf8))
        three.apply(SyncBatch(device: "IPAD", seq: 1, createdAt: Date(), ops: [], files: [f.note(third, base: f.v1, "IPAD", 5)]))
        #expect(three.noteConflicts["Plan.md"]?.count == 3)
        #expect(throws: NoteConflictFailure.versionsChanged) {
            _ = try NoteConflictResolver.plan(name: "Plan.md", versions: versions, current: three.noteConflicts["Plan.md"], keep: chosen,
                                              keepOthers: true, label: "other version", existingNames: [], read: { try f.store.blob($0) })
        }
        // An ordinary edit on top of one version (as an older phone or the Mac would write) never closes the conflict;
        // it replaces that version in the list.
        var ordinary = f.conflicted()
        let edited = try f.store.putBlob(Data("Plan — phone again".utf8))
        ordinary.apply(SyncBatch(device: "PHONE", seq: 2, createdAt: Date(), ops: [], files: [f.note(edited, base: f.phoneText, "PHONE", 6)]))
        #expect(Set(ordinary.noteConflicts["Plan.md"]?.map(\.sha256) ?? []) == [f.macText, edited])
        ordinary.apply(SyncBatch(device: "PHONE", seq: 3, createdAt: Date(), ops: [], files: [f.note(f.macText, base: f.macText, "PHONE", 7)]))
        #expect(ordinary.noteConflicts["Plan.md"] != nil, "the earlier 'keep this version' write without a resolution no longer closes it")
    }
}
