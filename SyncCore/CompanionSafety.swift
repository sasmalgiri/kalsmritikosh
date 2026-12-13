//
//  CompanionSafety.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13, §3 — the four critical fixes, as pure logic both apps compile (so the Mac
//  test target and the iOS test target run the same acceptance tests):
//    P0-01 a scan is a set of ordered page slots counted before any conversion; it is complete only when every camera
//          page is staged once with a checked digest, and publication re-checks the pages and the PDF's page count;
//    P0-02 unsaved work lives in a folder per archive (by the store's own ID); work with no provable origin goes to
//          recovery, never to the next archive opened;
//    P0-04 "Keep both" reads and checks both versions first and is written as one batch that names what it resolves;
//          replay closes a conflict only on such a resolution, and keeps third versions.
//  Foundation, CryptoKit, ImageIO and PDFKit only. No network.
//

import Foundation
import CryptoKit
import ImageIO
import PDFKit

// MARK: - File writes (injectable)

/// What a write is for, so a test can fail one kind of write and not another.
nonisolated enum CompanionWriteRole: String, Sendable { case page, metadata, other }

/// Every draft-store write goes through this. The app's writer is atomic with complete file protection.
nonisolated protocol CompanionFileWriting: Sendable {
    func write(_ data: Data, to url: URL, role: CompanionWriteRole) throws
}

nonisolated struct ProtectedFileWriter: CompanionFileWriting {
    func write(_ data: Data, to url: URL, role: CompanionWriteRole) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}

// MARK: - P0-01 · Scan page slots

/// One camera page, by its original position.
nonisolated struct ScanPageSlot: Codable, Hashable, Sendable {
    enum Status: String, Codable, Sendable { case pending, staged, failed }
    /// Where a page failed: turning the camera image into bytes, writing the page, or recording it.
    enum Stage: String, Codable, Sendable { case encoding, pageWrite, metadataWrite, damaged }
    /// 1-based camera order.
    var ordinal: Int
    var file: String
    var sha256: String?
    var status: Status
    var stage: Stage?
    var failure: CompanionFailure?

    static func fileName(_ ordinal: Int) -> String { String(format: "page-%03d.jpg", ordinal) }
}

/// Whether a scan draft can be published, told apart.
nonisolated enum ScanCompleteness: Equatable, Sendable {
    /// Every camera page is staged once, with its digest.
    case complete
    /// Some pages are kept; the listed camera pages need attention.
    case incomplete(saved: Int, expected: Int, needsAttention: [Int])
    /// The camera delivered no pages (cancelled or failed before any page arrived).
    case cancelled
    /// A scan kept by an earlier version, with no page count from the camera: it is shown, and must be reviewed first.
    case legacyNeedsReview

    var isComplete: Bool { self == .complete }
}

/// Why a scan could not be made into its PDF, or published.
nonisolated enum ScanVerifyFailure: Error, Equatable, Sendable {
    case notComplete(ScanCompleteness)
    case pageDamaged(Int)
    case pdfNotMade
    case pdfPageCount(expected: Int, found: Int)
}

nonisolated extension CompanionDraft {
    /// P0-01 — a new scan whose camera page count is fixed before any page is converted.
    static func scan(title: String, archiveID: String?, expectedPages: Int, now: Date = Date()) -> CompanionDraft {
        var d = CompanionDraft.scan(title: title, now: now)
        d.archiveID = archiveID
        d.expectedPages = expectedPages
        d.slots = (0..<max(expectedPages, 0)).map { $0 + 1 }.map {
            ScanPageSlot(ordinal: $0, file: ScanPageSlot.fileName($0), sha256: nil, status: .pending, stage: nil, failure: nil)
        }
        return d
    }

    /// P0-01 — complete only when every camera page is staged exactly once.
    var scanCompleteness: ScanCompleteness {
        guard kind == .scan else { return .complete }
        guard let expected = expectedPages, let slots else { return pages.isEmpty ? .cancelled : .legacyNeedsReview }
        if expected == 0 { return .cancelled }
        let staged = Set(slots.filter { $0.status == .staged && $0.sha256 != nil }.map(\.ordinal))
        let wanted = Set(1...expected)
        let once = slots.count == expected && Set(slots.map(\.ordinal)) == wanted
        if once && staged == wanted { return .complete }
        let attention = wanted.subtracting(staged).sorted()
        return .incomplete(saved: staged.intersection(wanted).count, expected: expected, needsAttention: attention)
    }

    /// The staged page files in camera order (kept in step with `slots` for older readers of `pages`).
    fileprivate mutating func syncPages() {
        pages = (slots ?? []).filter { $0.status == .staged }.sorted { $0.ordinal < $1.ordinal }.map(\.file)
    }
}

nonisolated extension CompanionDraftStore {
    /// Does `data` decode as an image (a page the PDF can be made from)?
    static func decodesAsImage(_ data: Data) -> Bool {
        guard !data.isEmpty, let src = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(src) > 0 && CGImageSourceCreateImageAtIndex(src, 0, nil) != nil
    }

    /// P0-01 — stage the camera's pages. The page count is recorded before any page is converted; each page is encoded
    /// (one at a time, so only one page image is held), checked to decode, written, then committed to its slot. A
    /// failure at any step marks that page's slot and continues with the next page — it is never skipped silently.
    /// Returns nil (and `.cancelled`) when the camera delivered nothing, and nil with the failure when not even the
    /// draft's record could be written (then nothing reached storage, and the caller must say so).
    func stageScan(title: String, archiveID: String?, count: Int, encode: (Int) throws -> Data)
        -> (draft: CompanionDraft?, completeness: ScanCompleteness, failure: CompanionFailure?) {
        guard count > 0 else { return (nil, .cancelled, nil) }
        var draft = CompanionDraft.scan(title: title, archiveID: archiveID, expectedPages: count)
        do { try save(draft) } catch { return (nil, .incomplete(saved: 0, expected: count, needsAttention: Array(1...count)), CompanionFailure.classify(error)) }
        var lastFailure: CompanionFailure?
        for i in 0..<count {
            if let f = stagePage(ordinal: i + 1, in: &draft, bytes: { try encode(i) }) { lastFailure = f }
        }
        draft.lastFailure = draft.scanCompleteness.isComplete ? nil : lastFailure
        // One last attempt to record the final state (a page whose record failed is found again on disk by `reconciled`).
        try? save(draft)
        return (draft, draft.scanCompleteness, lastFailure)
    }

    /// Stage (or re-stage) one camera page into its slot. Returns the failure, or nil when the page is staged.
    @discardableResult
    func stagePage(ordinal: Int, in draft: inout CompanionDraft, bytes: () throws -> Data) -> CompanionFailure? {
        guard var slots = draft.slots, let i = slots.firstIndex(where: { $0.ordinal == ordinal }) else { return .unreadable }
        func fail(_ stage: ScanPageSlot.Stage, _ f: CompanionFailure) -> CompanionFailure {
            slots[i].status = .failed; slots[i].stage = stage; slots[i].failure = f; slots[i].sha256 = nil
            draft.slots = slots; draft.syncPages()
            return f
        }
        let data: Data
        do { data = try bytes() } catch { return fail(.encoding, CompanionFailure.classify(error)) }
        guard Self.decodesAsImage(data) else { return fail(.encoding, .unreadable) }
        do {
            try FileManager.default.createDirectory(at: folder(draft.id), withIntermediateDirectories: true)
            try writer.write(data, to: folder(draft.id).appendingPathComponent(slots[i].file), role: .page)
        } catch { return fail(.pageWrite, CompanionFailure.classify(error)) }
        var next = draft
        slots[i].status = .staged; slots[i].stage = nil; slots[i].failure = nil
        slots[i].sha256 = SyncCrypto.sha256Hex(data)
        next.slots = slots; next.syncPages(); next.updatedAt = Date()
        do { try save(next) } catch {
            // The bytes are on disk but not recorded: the slot says so; Retry recovers it from the file (`reconciled`).
            return fail(.metadataWrite, CompanionFailure.classify(error))
        }
        draft = next
        return nil
    }

    /// P0-01 — check every slot against the files on disk: a staged page whose file is missing or changed is damaged; a
    /// page that reached disk before its record (an interruption or a failed record write) is recovered once, in place.
    func reconciled(_ draft: CompanionDraft) -> CompanionDraft {
        guard var slots = draft.slots else { return draft }
        var d = draft
        for i in slots.indices {
            let data = try? Data(contentsOf: folder(draft.id).appendingPathComponent(slots[i].file))
            switch slots[i].status {
            case .staged:
                if data.map(SyncCrypto.sha256Hex) != slots[i].sha256 {
                    slots[i].status = .failed; slots[i].stage = .damaged; slots[i].failure = .unreadable; slots[i].sha256 = nil
                }
            case .pending, .failed:
                if let data, Self.decodesAsImage(data) {
                    slots[i].status = .staged; slots[i].stage = nil; slots[i].failure = nil
                    slots[i].sha256 = SyncCrypto.sha256Hex(data)
                }
            }
        }
        d.slots = slots; d.syncPages()
        return d
    }

    /// Retry: reconcile with the disk and record the result. Bytes that never reached storage are not recovered here
    /// (the page must be scanned again with `stagePage`).
    func retryScan(_ draft: CompanionDraft) -> CompanionDraft {
        let d = reconciled(draft)
        try? save(d)
        return d
    }

    /// P0-01 — the staged pages in camera order, each checked against its digest. Throws unless the scan is complete.
    func verifiedPages(of draft: CompanionDraft) throws -> [Data] {
        let c = draft.scanCompleteness
        guard c.isComplete, let slots = draft.slots else { throw ScanVerifyFailure.notComplete(c) }
        return try slots.sorted { $0.ordinal < $1.ordinal }.map { slot in
            guard let data = try? Data(contentsOf: folder(draft.id).appendingPathComponent(slot.file)),
                  SyncCrypto.sha256Hex(data) == slot.sha256 else { throw ScanVerifyFailure.pageDamaged(slot.ordinal) }
            return data
        }
    }
}

nonisolated enum ScanVerifier {
    /// P0-01 — before publication: the scan is complete, its pages check, and the PDF reads back with exactly the
    /// camera's page count.
    static func verify(_ draft: CompanionDraft, pdf: Data?, store: CompanionDraftStore) -> ScanVerifyFailure? {
        do { _ = try store.verifiedPages(of: draft) } catch let f as ScanVerifyFailure { return f } catch { return .pdfNotMade }
        guard let pdf, let doc = PDFDocument(data: pdf) else { return .pdfNotMade }
        let expected = draft.expectedPages ?? -1
        return doc.pageCount == expected ? nil : .pdfPageCount(expected: expected, found: doc.pageCount)
    }
}

// MARK: - P0-02 · Unsaved work kept per archive

nonisolated extension CompanionDraftStore {
    static let archivesFolder = "archives"

    /// A file-system-safe folder name for a store ID (the ID is a UUID string; anything else is hashed).
    static func archiveFolderName(_ storeID: String) -> String {
        let ok = storeID.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } && !storeID.isEmpty && storeID.count <= 64
        return ok ? storeID : SyncCrypto.sha256Hex(Data(storeID.utf8))
    }

    /// The draft store of one archive, under its authenticated store ID (never its folder name or path).
    func scoped(to storeID: String) -> CompanionDraftStore {
        let r = root.appendingPathComponent(Self.archivesFolder, isDirectory: true)
            .appendingPathComponent(Self.archiveFolderName(storeID), isDirectory: true)
        return CompanionDraftStore(root: r, writer: writer)
    }

    /// The drafts of this archive only: a draft recorded for another archive is left in place and not shown.
    func all(archive storeID: String) -> (drafts: [CompanionDraft], unreadable: [String]) {
        let mine = scoped(to: storeID).all()
        return (mine.drafts.filter { $0.archiveID == storeID }, mine.unreadable)
    }

    /// Drafts kept before archives were kept apart (directly in the root, no archive): recovery only.
    func legacyDrafts() -> (drafts: [CompanionDraft], unreadable: [String]) { all() }

    /// Recover one legacy draft into `storeID`, after the person confirmed the destination. It is moved (with its pages)
    /// and stamped with the archive; it is never assigned automatically.
    func recoverLegacy(_ id: UUID, into storeID: String) throws -> CompanionDraft {
        let fm = FileManager.default
        let target = scoped(to: storeID)
        let from = folder(id)
        let data = try Data(contentsOf: from.appendingPathComponent(Self.draftFile))
        var draft = try SyncStore.decoder.decode(CompanionDraft.self, from: data)
        guard draft.archiveID == nil else { throw CompanionFailure.other("belongs to another archive") }
        try fm.createDirectory(at: target.root, withIntermediateDirectories: true)
        try fm.moveItem(at: from, to: target.folder(id))
        draft.archiveID = storeID
        try target.save(draft)
        return draft
    }

    /// The operation log file of one archive (beside its drafts).
    func operationsURL(archive storeID: String) -> URL {
        scoped(to: storeID).root.appendingPathComponent("operations.json")
    }
}

/// P0-02 — one archive session: the store ID and a generation that changes on every open, switch, lock and disconnect.
/// Work captures it at its start and re-checks it after every suspension before touching what is shown.
nonisolated struct ArchiveSession: Equatable, Sendable {
    var storeID: String
    var generation: Int
}

// MARK: - P0-04 · Resolving competing note versions

nonisolated enum NoteConflictFailure: Error, Equatable, Sendable {
    /// A version could not be read (missing, offline, corrupt): the conflict stays open; the version is named.
    case versionUnavailable(sha256: String)
    /// The set of versions changed since the person chose (a newer edit arrived): reload and choose again.
    case versionsChanged
}

nonisolated enum NoteConflictResolver {
    /// The operation id of one resolution: the same conflict and choice always give the same id, so a Retry resumes it
    /// (and `SyncStore.seq(ofOperation:)` finds the batch if it already reached the folder).
    static func resolutionID(name: String, versions: [SyncFileOp], keep: SyncFileOp, both: Bool) -> UUID {
        let key = ([name, keep.sha256, both ? "both" : "one"] + versions.map(\.sha256).sorted()).joined(separator: "|")
        var b = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50; b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// A name for the other version that does not collide with any existing note (an existing "other version" note is
    /// never overwritten). The original extension is kept, so the bytes keep their format.
    static func otherVersionName(for name: String, label: String, existing: Set<String>) -> String {
        let ext = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        func make(_ n: Int) -> String {
            let base = n == 1 ? "\(stem) (\(label))" : "\(stem) (\(label) \(n))"
            return ext.isEmpty ? base : base + "." + ext
        }
        var n = 1
        while existing.contains(make(n)) { n += 1 }
        return make(n)
    }

    /// The file ops of one resolution, written as ONE batch: the chosen version on top of itself and (Keep both) every
    /// other version as its own note under a new name — the same blob, so the exact bytes and format are kept. Both
    /// ops carry `resolves` (every competing hash), so replay closes the conflict only when this whole batch is read.
    /// `read` must return the bytes of a version or throw; every version is read and checked against its hash first.
    static func plan(name: String, versions: [SyncFileOp], current: [SyncFileOp]?, keep chosen: SyncFileOp, keepOthers: Bool,
                     label: String, existingNames: Set<String>, read: (String) throws -> Data) throws -> [SyncFileOp] {
        if let current, Set(current.map(\.sha256)) != Set(versions.map(\.sha256)) { throw NoteConflictFailure.versionsChanged }
        guard versions.contains(where: { $0.sha256 == chosen.sha256 }) else { throw NoteConflictFailure.versionsChanged }
        for v in versions {
            guard let data = try? read(v.sha256), SyncCrypto.sha256Hex(data) == v.sha256 else {
                throw NoteConflictFailure.versionUnavailable(sha256: v.sha256)
            }
        }
        let resolves = versions.map(\.sha256).sorted()
        var names = existingNames
        var ops: [SyncFileOp] = []
        if keepOthers {
            for v in versions where v.sha256 != chosen.sha256 {
                let n = otherVersionName(for: name, label: label, existing: names)
                names.insert(n)
                var op = SyncFileOp(kind: .note, name: n, sha256: v.sha256, origin: nil, trashed: false, baseSHA256: nil, lamport: 0, device: "")
                op.resolves = resolves
                ops.append(op)
            }
        }
        var top = SyncFileOp(kind: .note, name: name, sha256: chosen.sha256, origin: nil, trashed: false, baseSHA256: chosen.sha256, lamport: 0, device: "")
        top.resolves = resolves
        ops.append(top)
        return ops
    }
}

// MARK: - Operation reconciliation (P0-01 step 5, P0-04 step 3)

nonisolated extension SyncStore {
    /// The batch number of `device`'s batch that already carries `operation`, if one reached the folder (a crash after
    /// the folder write and before the device recorded it): the retry reuses it instead of writing a second batch.
    func seq(ofOperation operation: UUID, device: String, lookBack: Int = 200) -> Int? {
        let id = operation.uuidString
        for seq in batchNumbers(of: device).suffix(lookBack).reversed() {
            if let b = try? readBatch(device: device, seq: seq), (b.operations ?? []).contains(id) { return seq }
        }
        return nil
    }
}
