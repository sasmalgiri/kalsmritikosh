//
//  CompanionWork.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS gap analysis 2026-12-13, companion gaps C01, C04, C05, C06, C08, C09 — the pure logic behind the iPhone/iPad
//  companion's work, kept here so it is tested on the Mac (KalsmritikoshTests) and used unchanged by the viewer:
//    • C01 explicit save results and a protected local draft store (notes and scans survive a failed write or a relaunch);
//    • C04 a preview file per presentation (unique, protected, returned only after a verified write, removed after);
//    • C05 search pages with stable order, totals and coverage, and the four outcomes told apart;
//    • C06 quote anchors: a citation is a selected occurrence in a named source revision; typed text stays a note;
//    • C08 durable operation records and their delivery states (no "applied" without the peer's signed acknowledgement);
//    • C09 a query sequencer: only the newest query may fill the view.
//  Foundation and CryptoKit only. No network.
//

import Foundation
import CryptoKit

// MARK: - C01 · Explicit results

/// Why a write did not reach the folder. The draft is kept on the device in every case.
nonisolated enum CompanionFailure: Error, Hashable, Sendable, Codable {
    case diskFull
    case folderUnavailable
    case unreadable
    case notOpen
    case other(String)

    /// Classify a file-system error so the person sees the cause and the right next step.
    static func classify(_ error: Error) -> CompanionFailure {
        if let f = error as? CompanionFailure { return f }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain {
            switch ns.code {
            case NSFileWriteOutOfSpaceError: return .diskFull
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError, NSFileWriteNoPermissionError, NSFileReadNoPermissionError,
                 NSFileWriteVolumeReadOnlyError, NSFileReadUnknownError:
                return .folderUnavailable
            case NSFileReadCorruptFileError: return .unreadable
            default: break
            }
        }
        if ns.domain == NSPOSIXErrorDomain {
            if ns.code == Int(ENOSPC) || ns.code == Int(EDQUOT) { return .diskFull }
            if ns.code == Int(ENOENT) || ns.code == Int(EACCES) || ns.code == Int(EPERM) || ns.code == Int(EROFS) { return .folderUnavailable }
        }
        if let u = ns.userInfo[NSUnderlyingErrorKey] as? Error { return classify(u) }
        return .other(error.localizedDescription)
    }
}

/// The result of one save from the companion: in the folder, kept on this device (with the reason), or nothing to save.
nonisolated enum CompanionSaveResult: Equatable, Sendable {
    /// Written to the sync folder as this device's batch `seq` (not yet seen by another device).
    case written(operation: UUID, seq: Int)
    /// Not written; the work is kept as a protected draft on this device and can be retried.
    case keptOnDevice(operation: UUID, draft: UUID?, failure: CompanionFailure)
    /// The text was unchanged (or empty): nothing was written.
    case unchanged
    /// P0-01 — not in the folder AND not kept on this device (the draft could not be written): the screen must keep
    /// the work and warn before leaving. Never shown as "kept on device".
    case notSaved(operation: UUID, failure: CompanionFailure)
    /// P0-01 — a scan whose pages are not all staged: never published; the draft says which pages need attention.
    case incompleteScan(draft: UUID, completeness: ScanCompleteness)

    var isWritten: Bool { if case .written = self { return true }; return false }
}

// MARK: - C01 · Protected drafts

/// A note being written or a scan being stored, kept on this device until the folder holds it.
nonisolated struct CompanionDraft: Codable, Hashable, Sendable, Identifiable {
    enum Kind: String, Codable, Sendable { case note, scan }
    var id: UUID
    var kind: Kind
    /// The operation this draft belongs to (C08): the same id when the save is retried, so it is never written twice.
    var operation: UUID
    /// Note: the note's file name when editing an existing note (nil for a new one); scan: nil.
    var noteName: String?
    var title: String
    var text: String
    /// Note: the version the edit was made on top of.
    var baseSHA256: String?
    /// Scan: the page files kept in the draft's folder, in order.
    var pages: [String]
    var createdAt: Date
    var updatedAt: Date
    var lastFailure: CompanionFailure?
    /// P0-02 — the archive (`SyncStoreInfo.storeID`) this draft belongs to. Nil only on drafts kept before archives were
    /// kept apart: those are never shown in an archive until the person recovers them into one on purpose.
    var archiveID: String? = nil
    /// P0-01 — a scan's page count as the camera delivered it, before any conversion (nil on drafts from earlier versions:
    /// those need review before they can be published).
    var expectedPages: Int? = nil
    /// P0-01 — one slot per camera page, in camera order, with its own state.
    var slots: [ScanPageSlot]? = nil

    static func note(title: String, text: String, editing name: String?, base: String?, now: Date = Date()) -> CompanionDraft {
        CompanionDraft(id: UUID(), kind: .note, operation: UUID(), noteName: name, title: title, text: text, baseSHA256: base,
                       pages: [], createdAt: now, updatedAt: now, lastFailure: nil)
    }

    static func scan(title: String, now: Date = Date()) -> CompanionDraft {
        CompanionDraft(id: UUID(), kind: .scan, operation: UUID(), noteName: nil, title: title, text: "", baseSHA256: nil,
                       pages: [], createdAt: now, updatedAt: now, lastFailure: nil)
    }
}

/// The drafts folder: one sub-folder per draft (`draft.json` and, for a scan, its page images). Every file is written
/// atomically with complete file protection (unreadable while the device is locked). Nothing here leaves the device.
nonisolated struct CompanionDraftStore: Sendable {
    let root: URL
    /// P0-01 — every file write goes through this (tests inject failures; the app writes atomically with protection).
    let writer: any CompanionFileWriting
    static let draftFile = "draft.json"

    init(root: URL, writer: any CompanionFileWriting = ProtectedFileWriter()) { self.root = root; self.writer = writer }

    /// Application Support/CompanionDrafts — excluded from backups (the folder copy is the durable one).
    static func standard() throws -> CompanionDraftStore {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var root = base.appendingPathComponent("CompanionDrafts", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? root.setResourceValues(values)
        return CompanionDraftStore(root: root)
    }

    func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }

    func save(_ draft: CompanionDraft) throws {
        try FileManager.default.createDirectory(at: folder(draft.id), withIntermediateDirectories: true)
        let data = try SyncStore.encoder.encode(draft)
        try writer.write(data, to: folder(draft.id).appendingPathComponent(Self.draftFile), role: .metadata)
    }

    /// Keep one scanned page (in order) as soon as the camera hands it over; returns its file name.
    @discardableResult
    func addPage(_ data: Data, to draft: inout CompanionDraft) throws -> String {
        let name = String(format: "page-%03d.jpg", draft.pages.count + 1)
        try FileManager.default.createDirectory(at: folder(draft.id), withIntermediateDirectories: true)
        try writer.write(data, to: folder(draft.id).appendingPathComponent(name), role: .page)
        draft.pages.append(name)
        draft.updatedAt = Date()
        try save(draft)
        return name
    }

    func page(_ name: String, of draft: CompanionDraft) throws -> Data {
        try Data(contentsOf: folder(draft.id).appendingPathComponent(name))
    }

    /// Every draft kept, oldest first, and the names of draft folders that could not be read (shown, never deleted).
    func all() -> (drafts: [CompanionDraft], unreadable: [String]) {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        var drafts: [CompanionDraft] = [], unreadable: [String] = []
        for d in dirs {
            let file = d.appendingPathComponent(Self.draftFile)
            guard fm.fileExists(atPath: file.path) else { continue }
            if let data = try? Data(contentsOf: file), let draft = try? SyncStore.decoder.decode(CompanionDraft.self, from: data) {
                // P0-01 — a slot-based scan is reconciled slot by slot (each page file checked), never by appending files.
                if draft.slots != nil { drafts.append(reconciled(draft)); continue }
                // Pages written before an interruption but not yet listed are recovered in order.
                var recovered = draft
                let listed = Set(draft.pages)
                let extra = ((try? fm.contentsOfDirectory(atPath: d.path)) ?? []).filter { $0.hasPrefix("page-") && !listed.contains($0) }.sorted()
                recovered.pages += extra
                drafts.append(recovered)
            } else {
                unreadable.append(d.lastPathComponent)
            }
        }
        return (drafts.sorted { $0.createdAt < $1.createdAt }, unreadable.sorted())
    }

    /// Remove a draft once the folder holds its work (the only time a draft is deleted, apart from the person's choice).
    func remove(_ id: UUID) throws {
        let f = folder(id)
        if FileManager.default.fileExists(atPath: f.path) { try FileManager.default.removeItem(at: f) }
    }
}

// MARK: - C04 · Preview files

/// Decrypted bytes for Quick Look: a unique folder per presentation, named by the source revision, written with complete
/// protection and read back before its URL is handed out. Removed when the preview closes, on disconnect and at launch.
nonisolated struct CompanionPreviewStore: Sendable {
    let root: URL

    enum Failure: Error, Equatable, LocalizedError {
        case writeFailed, verifyFailed
        var errorDescription: String? {
            switch self {
            case .writeFailed: return "The preview could not be written on this device."
            case .verifyFailed: return "The preview did not match its source and was not shown."
            }
        }
    }

    init(root: URL) { self.root = root }

    static func standard() -> CompanionPreviewStore {
        CompanionPreviewStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("CompanionPreviews", isDirectory: true))
    }

    /// A safe file name: no path separators or control characters, never empty, at most 120 characters, extension kept.
    static func safeName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:").union(.controlCharacters).union(.newlines)
        var s = title.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst() }
        if s.isEmpty { s = "Document" }
        if s.count > 120 {
            let ext = (s as NSString).pathExtension
            let stem = String((s as NSString).deletingPathExtension.prefix(110))
            s = ext.isEmpty ? stem : stem + "." + ext
        }
        return s
    }

    /// Write `data` for one presentation. `sourceDigest` is the SHA-256 of the source revision: the folder carries it,
    /// and the written file must hash to it (when given) — so a failed or stale write never shows other bytes.
    func write(_ data: Data, title: String, sourceDigest: String?) throws -> URL {
        let fm = FileManager.default
        let digest = SyncCrypto.sha256Hex(data)
        if let sourceDigest, sourceDigest.lowercased() != digest { throw Failure.verifyFailed }
        let dir = root.appendingPathComponent(UUID().uuidString + "-" + digest.prefix(16), isDirectory: true)
        let url = dir.appendingPathComponent(Self.safeName(title))
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            try? fm.removeItem(at: dir)
            throw Failure.writeFailed
        }
        guard let back = try? Data(contentsOf: url), SyncCrypto.sha256Hex(back) == digest else {
            try? fm.removeItem(at: dir)
            throw Failure.verifyFailed
        }
        return url
    }

    /// Remove one presentation's file (and its folder).
    func remove(_ url: URL) {
        let dir = url.deletingLastPathComponent()
        guard dir.deletingLastPathComponent().standardizedFileURL == root.standardizedFileURL else { return }
        try? FileManager.default.removeItem(at: dir)
    }

    /// Remove every preview (launch, disconnect, close, lock).
    func removeAll() { try? FileManager.default.removeItem(at: root) }

    var count: Int { ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).count }
}

// MARK: - C05 · Pages, totals, coverage and the four outcomes

/// One page of results, in a stable order, with the total and where the next page starts.
nonisolated struct CompanionPage<Item: Sendable & Hashable>: Sendable, Hashable {
    var items: [Item]
    var offset: Int
    var total: Int
    var nextOffset: Int? { offset + items.count < total ? offset + items.count : nil }
    var isComplete: Bool { nextOffset == nil }
}

/// What a search covered: how many documents it read text from, how many it could not (originals that live on the Mac,
/// files without text) and which revision of the archive it searched.
nonisolated struct CompanionCoverage: Sendable, Hashable, Codable {
    var documentsSearched: Int
    var documentsTotal: Int
    /// Documents whose text was not searched (only titles, tags and highlights were).
    var documentsNotSearchable: Int
    /// The archive revision searched: a snapshot's creation time, or the folder's latest change clock.
    var revision: String

    var isComplete: Bool { documentsNotSearchable == 0 && documentsSearched == documentsTotal }
}

/// The outcome of a search, told apart: nothing matched in everything searched; results (complete or a page of more);
/// matches only in part of the archive; the search failed (with the last good results, marked as earlier); or it cannot
/// be run here.
nonisolated enum CompanionSearchOutcome<Item: Sendable & Hashable>: Sendable, Hashable {
    case zero(CompanionCoverage)
    case results(CompanionPage<Item>, CompanionCoverage)
    case partial(CompanionPage<Item>, CompanionCoverage)
    case failed(String, earlier: CompanionPage<Item>?)
    case unavailable(String)

    /// Build the outcome from a page and its coverage — a zero is only "no matches" when the whole archive was read;
    /// otherwise it is partial (no matches in what could be read).
    static func from(_ page: CompanionPage<Item>, coverage: CompanionCoverage) -> CompanionSearchOutcome<Item> {
        if !coverage.isComplete { return .partial(page, coverage) }
        return page.total == 0 ? .zero(coverage) : .results(page, coverage)
    }

    var page: CompanionPage<Item>? {
        switch self {
        case .results(let p, _), .partial(let p, _): return p
        case .failed(_, let earlier): return earlier
        default: return nil
        }
    }
}

// MARK: - C06 · Quotes are selected occurrences in a named revision

/// One place a phrase occurs in a source's text.
nonisolated struct QuoteOccurrence: Hashable, Sendable, Identifiable, Codable {
    /// 0-based index among the phrase's occurrences in the source.
    var index: Int
    /// 1-based page (PDF) or nil.
    var page: Int?
    /// Character offset in the page's (or the whole text's) normalised text.
    var offset: Int
    var before: String
    var match: String
    var after: String
    var id: Int { index }
}

/// A citation: the exact words, the source revision's SHA-256, and which occurrence (page, index, offset) was chosen.
nonisolated struct QuoteAnchor: Hashable, Sendable, Codable {
    var quote: String
    var sourceSHA256: String
    var page: Int?
    var occurrence: Int
    var offset: Int

    /// The sync fields the anchor travels in (extra fields on an `annotations` row: a Mac applies the columns it knows and
    /// ignores these; every phone replays them).
    var fields: [String: SyncValue] {
        ["anchor_sha256": .text(sourceSHA256), "anchor_occurrence": .int(Int64(occurrence)), "anchor_offset": .int(Int64(offset)),
         "anchor_page": page.map { .int(Int64($0)) } ?? .null]
    }

    init(quote: String, sourceSHA256: String, page: Int?, occurrence: Int, offset: Int) {
        self.quote = quote; self.sourceSHA256 = sourceSHA256; self.page = page; self.occurrence = occurrence; self.offset = offset
    }

    init?(quote: String, fields: [String: SyncValue]) {
        guard let sha = fields["anchor_sha256"]?.text, case .int(let occ)? = fields["anchor_occurrence"],
              case .int(let off)? = fields["anchor_offset"] else { return nil }
        var page: Int?
        if case .int(let p)? = fields["anchor_page"] { page = Int(p) }
        self.init(quote: quote, sourceSHA256: sha, page: page, occurrence: Int(occ), offset: Int(off))
    }
}

/// How a highlight stands when it is shown or reused.
nonisolated enum QuoteStatus: Equatable, Sendable {
    /// The anchored words are at the anchored place in the same revision.
    case verified
    /// Typed by the person and never matched to the source: a note, not a quote.
    case unverifiedNote
    /// The source has changed since the passage was selected: review before reusing it.
    case sourceChanged
    /// The same revision no longer has the words at that place (or the source cannot be read here to check).
    case notFound
    case cannotCheck
}

nonisolated enum QuoteFinder {
    /// Whitespace runs folded to one space, so a line break in the source does not stop a match. Case is kept: a quote is
    /// the exact words.
    static func normalise(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Every occurrence of `phrase` in the pages (one string per page; a non-paged text is one page with `paged` false).
    static func occurrences(of phrase: String, in pages: [String], paged: Bool, context: Int = 40) -> [QuoteOccurrence] {
        let needle = normalise(phrase)
        guard needle.count >= 3 else { return [] }
        var out: [QuoteOccurrence] = []
        for (p, raw) in pages.enumerated() {
            let text = normalise(raw)
            var searchStart = text.startIndex
            while let r = text.range(of: needle, range: searchStart..<text.endIndex) {
                let offset = text.distance(from: text.startIndex, to: r.lowerBound)
                let b = text.index(r.lowerBound, offsetBy: -context, limitedBy: text.startIndex) ?? text.startIndex
                let a = text.index(r.upperBound, offsetBy: context, limitedBy: text.endIndex) ?? text.endIndex
                out.append(QuoteOccurrence(index: out.count, page: paged ? p + 1 : nil, offset: offset,
                                           before: String(text[b..<r.lowerBound]), match: String(text[r]), after: String(text[r.upperBound..<a])))
                searchStart = r.upperBound
            }
        }
        return out
    }

    /// An anchor for the chosen occurrence of `phrase` in the revision `sha`.
    static func anchor(_ o: QuoteOccurrence, sourceSHA256 sha: String) -> QuoteAnchor {
        QuoteAnchor(quote: o.match, sourceSHA256: sha, page: o.page, occurrence: o.index, offset: o.offset)
    }

    /// Check a highlight against the source as it is now. `currentSHA256` nil: the source cannot be read on this device.
    static func status(anchor: QuoteAnchor?, currentSHA256: String?, pages: [String]?, paged: Bool) -> QuoteStatus {
        guard let anchor else { return .unverifiedNote }
        guard let currentSHA256 else { return .cannotCheck }
        guard currentSHA256.lowercased() == anchor.sourceSHA256.lowercased() else { return .sourceChanged }
        guard let pages else { return .cannotCheck }
        let found = occurrences(of: anchor.quote, in: pages, paged: paged)
        return found.contains { $0.index == anchor.occurrence && $0.offset == anchor.offset && $0.page == anchor.page } ? .verified : .notFound
    }
}

// MARK: - C08 · Durable operations and delivery states

/// One change made on this device, by its durable id, and how far it has got. Never "applied" without the peer's signed
/// acknowledgement (`SyncAck`).
nonisolated struct CompanionOperation: Codable, Hashable, Sendable, Identifiable {
    enum State: String, Codable, Sendable, CaseIterable {
        /// Kept on this device only (a draft) — not in the folder.
        case savedOnDevice
        /// A write to the folder is pending or failed and will be retried.
        case awaitingFolder
        /// In the folder as this device's batch; no other device has acknowledged it.
        case written
        /// A Mac acknowledged applying the batch (signed by that Mac).
        case appliedByPeer
        /// A competing edit was made elsewhere; both versions are kept for review.
        case conflict
        /// Refused by the peer (the batch could not be read there) or given up by the person.
        case failed
    }
    enum Kind: String, Codable, Sendable { case note, scan, tag, untag, group, highlight, resolveConflict }

    var id: UUID
    var kind: Kind
    var summary: String
    var createdAt: Date
    var state: State
    var seq: Int?
    var appliedBy: String?
    var failure: CompanionFailure?
    var draft: UUID?
}

/// The device's operation log (kept as JSON beside the drafts; ids are UUIDs, so a retry never makes a second record).
nonisolated struct CompanionOperationLog: Codable, Hashable, Sendable {
    private(set) var operations: [CompanionOperation] = []

    mutating func upsert(_ op: CompanionOperation) {
        if let i = operations.firstIndex(where: { $0.id == op.id }) { operations[i] = op } else { operations.append(op) }
    }

    func operation(_ id: UUID) -> CompanionOperation? { operations.first { $0.id == id } }

    mutating func markWritten(_ id: UUID, seq: Int) {
        guard let i = operations.firstIndex(where: { $0.id == id }) else { return }
        operations[i].state = .written; operations[i].seq = seq; operations[i].failure = nil
    }

    mutating func markKept(_ id: UUID, failure: CompanionFailure, draft: UUID?) {
        guard let i = operations.firstIndex(where: { $0.id == id }) else { return }
        operations[i].state = draft == nil ? .awaitingFolder : .savedOnDevice
        operations[i].failure = failure; operations[i].draft = draft
    }

    /// Move written operations to applied (or failed) from the peers' signed acknowledgements of `device`'s batches.
    mutating func reconcile(acks: [SyncAck], device: String, names: [String: String] = [:]) {
        for i in operations.indices where operations[i].state == .written {
            guard let seq = operations[i].seq else { continue }
            if let refused = acks.first(where: { ($0.refused[device] ?? []).contains(seq) }) {
                operations[i].state = .failed
                operations[i].appliedBy = names[refused.device] ?? refused.device
                operations[i].failure = .other("refused")
            } else if let ack = acks.first(where: { ($0.appliedThrough[device] ?? 0) >= seq }) {
                operations[i].state = .appliedByPeer
                operations[i].appliedBy = names[ack.device] ?? ack.device
            }
        }
    }

    /// Mark operations on notes that now have competing versions.
    mutating func markConflicts(noteNames: Set<String>, summaries: (CompanionOperation) -> String?) {
        for i in operations.indices where operations[i].kind == .note && operations[i].state != .appliedByPeer {
            if let name = summaries(operations[i]), noteNames.contains(name) { operations[i].state = .conflict }
        }
    }

    /// Operations not yet acknowledged (shown as "not yet on your Mac"), newest first.
    var pending: [CompanionOperation] { operations.filter { $0.state != .appliedByPeer }.sorted { $0.createdAt > $1.createdAt } }

    /// Keep the log small: acknowledged operations older than `days` are dropped.
    mutating func prune(now: Date = Date(), days: Double = 30) {
        operations.removeAll { $0.state == .appliedByPeer && now.timeIntervalSince($0.createdAt) > days * 86_400 }
    }
}

// MARK: - C09 · Only the newest query fills the view

/// A generation counter: each query takes a number; a result is used only if its number is still the newest.
nonisolated final class CompanionQuerySequencer: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0

    func begin() -> Int { lock.lock(); defer { lock.unlock() }; current += 1; return current }
    func isCurrent(_ generation: Int) -> Bool { lock.lock(); defer { lock.unlock() }; return generation == current }
    /// Invalidate every query in flight (the archive closed or changed).
    func cancelAll() { _ = begin() }
}

/// Text of the folder's files, read once per file revision (by SHA-256) and searched off the main actor.
nonisolated final class CompanionTextIndex: @unchecked Sendable {
    private let lock = NSLock()
    private var texts: [String: String] = [:]
    private var unreadable: Set<String> = []

    var indexedCount: Int { lock.lock(); defer { lock.unlock() }; return texts.count }

    func text(_ sha: String) -> String? { lock.lock(); defer { lock.unlock() }; return texts[sha] }
    func hasEntry(_ sha: String) -> Bool { lock.lock(); defer { lock.unlock() }; return texts[sha] != nil || unreadable.contains(sha) }

    func store(_ text: String?, for sha: String) {
        lock.lock(); defer { lock.unlock() }
        if let text { texts[sha] = text } else { unreadable.insert(sha) }
    }

    func forget(keeping shas: Set<String>) {
        lock.lock(); defer { lock.unlock() }
        texts = texts.filter { shas.contains($0.key) }
        unreadable = unreadable.intersection(shas)
    }

    func clear() { lock.lock(); defer { lock.unlock() }; texts = [:]; unreadable = [] }
}
