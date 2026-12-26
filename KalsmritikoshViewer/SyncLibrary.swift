//
//  SyncLibrary.swift
//  KalsmritikoshViewer
//
//  X-6 — the iPhone/iPad side of "Sync through a folder". Open the same sync folder your Mac
//  uses (iCloud Drive, Dropbox… through the Files app) with the same passphrase; read your
//  documents, notes, tags, groups and highlights; write notes, tag, file into groups,
//  highlight and scan. Each edit is written into the folder as this device's own signed,
//  encrypted batch; the Mac applies it on its next sync. No network: the folder's service
//  moves the files. Questions are answered on the Mac (this app keeps no ledger).
//
//  iOS gap analysis 2026-12-13:
//    C01 every write returns an explicit result; a note or scan is kept as a protected draft on this device until the
//        folder holds it (relaunch, full disk, lost folder access), unreadable notes are never edited, Retry is offered;
//    C04 previews are unique protected files removed after use; C05/C09 search runs off the main actor over an index
//        of the folder's files, with coverage (originals on the Mac are not searched) and only the newest query shown;
//    C06 a quote is a selected occurrence with the source's digest; typed text is a note;
//    C08 every change has a durable operation id and a state; "applied on your Mac" only from the Mac's signed ack;
//    C10 the folder, passphrase and offline problems each say what to do next.
//

import Foundation
import CryptoKit
import Security
import PDFKit
import UIKit

@MainActor
@Observable
final class SyncLibrary {
    private(set) var store: SyncStore?
    private(set) var replay = SyncReplay()
    var problem: String?
    /// C10 — what went wrong opening, with its own next step.
    var openProblem: OpenProblem?
    var busy = false
    var needsPassphrase = false
    private(set) var folderName: String?
    private var folder: URL?

    /// C01 — drafts kept on this device for the OPEN archive only (P0-02), and draft folders that could not be read.
    private(set) var drafts: [CompanionDraft] = []
    private(set) var unreadableDrafts: [String] = []
    /// P0-02 — drafts kept before archives were kept apart: no provable origin, so they are offered for an explicit,
    /// confirmed recovery into the open archive and never shown inside one automatically.
    private(set) var legacyDrafts: [CompanionDraft] = []
    /// P0-02 — the open archive's session: changes on every open, switch, lock and disconnect. Work captures it at its
    /// start and re-checks it after each suspension before it changes what is shown.
    private(set) var generation = 0
    /// Test-only boundary (never set by the app): called after a scan's or note's bytes reach the folder and before the
    /// batch is written, so a test can switch archives at exactly that point.
    var afterBlobWrite: (@MainActor () async -> Void)?
    /// C08 — this device's operations and their states.
    private(set) var operations = CompanionOperationLog()
    /// C05/C09 — indexing progress of the folder's files, and the pause switch.
    private(set) var indexed = 0
    private(set) var indexable = 0
    var indexingPaused = false
    let textIndex = CompanionTextIndex()
    let previews: CompanionPreviewStore
    /// The root of every archive's drafts (each archive has its own folder under it, by store ID).
    private let draftRoot: CompanionDraftStore?
    private let defaults: UserDefaults
    /// One write at a time per archive (sequence numbers are allocated and written in order).
    private var writeTails: [String: Task<Void, Never>] = [:]

    static let folderKey = "kalsmritikosh.viewer.sync.folder"

    var isOpen: Bool { store != nil }
    /// The open archive's drafts folder (nil when no archive is open).
    private var draftStore: CompanionDraftStore? { store.flatMap { s in draftRoot?.scoped(to: s.info.storeID) } }
    /// A folder and key are saved on this device (the archive would open by itself at launch).
    var hasSavedArchive: Bool { defaults.data(forKey: Self.folderKey) != nil }

    enum OpenProblem: Equatable {
        case folderMissing, notASyncFolder, wrongPassphrase(attempts: Int), notDownloaded(Int), newerFormat, other(String)
    }
    private var wrongAttempts = 0

    /// The app passes nothing; tests pass a temporary drafts root, defaults and preview folder.
    init(draftRoot: CompanionDraftStore? = try? CompanionDraftStore.standard(), defaults: UserDefaults = .standard,
         previews: CompanionPreviewStore = .standard()) {
        self.draftRoot = draftRoot
        self.defaults = defaults
        self.previews = previews
        reloadDrafts()
    }

    /// P0-02 — is `session` still the open archive's session?
    func isCurrent(_ session: ArchiveSession) -> Bool {
        store?.info.storeID == session.storeID && generation == session.generation
    }

    var session: ArchiveSession? { store.map { ArchiveSession(storeID: $0.info.storeID, generation: generation) } }

    /// P0-02 — leave the open archive: stale work is invalidated, and nothing of it stays on screen (drafts, previews,
    /// the search index, operation details). Its drafts stay on the device under its own store ID.
    private func closeSession() {
        generation += 1
        store = nil
        replay = SyncReplay()
        textIndex.clear()
        previews.removeAll()
        operations = CompanionOperationLog()
        indexed = 0; indexable = 0
        reloadDrafts()
    }

    /// P0-03 — the app locked: the open archive's session ends on screen (it re-opens after unlocking).
    func lockScreen() {
        generation += 1
        textIndex.clear()
        previews.removeAll()
    }

    /// P0-03 — the alternate unlock when device authentication is unavailable: the person re-enters the archive's own
    /// sync passphrase; it must open the same archive (same store ID) as the one saved on this device.
    func verifyOwner(passphrase: String) async -> Bool {
        guard let data = defaults.data(forKey: Self.folderKey) else { return false }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else { return false }
        let saved = ViewerKeychain.load(ViewerKeychain.storeKey).map { SymmetricKey(data: $0) }
        _ = url.startAccessingSecurityScopedResource()
        return await Task.detached {
            guard let opened = try? SyncStore.open(at: url, passphrase: passphrase) else { return false }
            guard let saved else { return true }
            return opened.key.withUnsafeBytes { Data($0) } == saved.withUnsafeBytes { Data($0) }
        }.value
    }

    // MARK: - Opening

    /// Re-open the folder chosen earlier, with the key saved earlier.
    func restore() async {
        guard store == nil, let data = defaults.data(forKey: Self.folderKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else {
            openProblem = .folderMissing
            return
        }
        folder = url
        folderName = url.lastPathComponent
        if stale, url.startAccessingSecurityScopedResource(), let fresh = try? url.bookmarkData() {
            defaults.set(fresh, forKey: Self.folderKey)
        }
        guard let key = ViewerKeychain.load(ViewerKeychain.storeKey).map({ SymmetricKey(data: $0) }) else {
            needsPassphrase = true; return
        }
        await open(url, with: .key(key))
    }

    enum Credential { case passphrase(String), key(SymmetricKey) }

    func choose(_ url: URL) {
        closeSession()      // P0-02 — nothing of the previous archive stays on screen while another is chosen
        folder = url
        folderName = url.lastPathComponent
        openProblem = nil
        wrongAttempts = 0
        _ = url.startAccessingSecurityScopedResource()
        if let bookmark = try? url.bookmarkData() { defaults.set(bookmark, forKey: Self.folderKey) }
        needsPassphrase = true
    }

    func unlock(_ passphrase: String) async {
        guard let folder else { return }
        await open(folder, with: .passphrase(passphrase))
    }

    private func open(_ url: URL, with credential: Credential) async {
        busy = true
        defer { busy = false }
        _ = url.startAccessingSecurityScopedResource()
        guard FileManager.default.fileExists(atPath: url.path) else { openProblem = .folderMissing; return }
        do {
            let opened: SyncStore = try await Task.detached {
                switch credential {
                case .passphrase(let p): return try SyncStore.open(at: url, passphrase: p)
                case .key(let k): return try SyncStore.open(at: url, key: k)
                }
            }.value
            try ViewerKeychain.save(opened.key.withUnsafeBytes { Data($0) }, ViewerKeychain.storeKey)
            try opened.register(SyncDeviceInfo(id: Self.deviceID, name: UIDevice.current.name,
                                               publicKey: try Self.signingKey().publicKey.rawRepresentation.base64EncodedString(),
                                               platform: UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS"))
            if store?.info.storeID != opened.info.storeID { closeSession() }
            generation += 1
            store = opened
            loadOperations()
            reloadDrafts()
            needsPassphrase = false
            problem = nil; openProblem = nil; wrongAttempts = 0
            await refresh()
        } catch {
            needsPassphrase = true
            switch error {
            case SyncCrypto.Failure.wrongPassphrase:
                wrongAttempts += 1; openProblem = .wrongPassphrase(attempts: wrongAttempts)
            case SyncStore.Failure.notAStore:
                let pending = Self.notDownloaded(in: url)
                openProblem = pending > 0 ? .notDownloaded(pending) : .notASyncFolder
            case SyncStore.Failure.newerFormat: openProblem = .newerFormat
            default:
                let c = CompanionFailure.classify(error)
                openProblem = c == .folderUnavailable ? .folderMissing : .other(error.localizedDescription)
            }
        }
    }

    /// C10 — files the folder's service has not downloaded yet (iCloud keeps them as ".name.icloud" placeholders).
    nonisolated static func notDownloaded(in root: URL) -> Int {
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return 0 }
        var n = 0
        for case let u as URL in en where u.lastPathComponent.hasPrefix(".") && u.pathExtension == "icloud" { n += 1 }
        return n
    }

    func refresh() async {
        guard let store, let session else { return }
        busy = true
        defer { busy = false }
        let (r, acks, pending) = await Task.detached { (SyncReplay.replay(store), store.acks(), store.root) }.value
        guard isCurrent(session) else { return }      // P0-02 — another archive opened meanwhile
        replay = r
        let notDownloaded = await Task.detached { Self.notDownloaded(in: pending) }.value
        guard isCurrent(session) else { return }
        if !replay.problems.isEmpty {
            problem = ViewerText.format("sync.problem.unreadable", "Some changes could not be read: %1$@", replay.problems.prefix(3).joined(separator: "; "))
        } else if notDownloaded > 0 {
            problem = ViewerText.format("sync.problem.notDownloaded", "%1$@ file(s) in the folder have not downloaded to this device yet. Open the Files app with a connection, then refresh.", String(notDownloaded))
        } else {
            problem = nil
        }
        // C08 — written operations become "applied" only from a Mac's signed acknowledgement.
        let names = Dictionary(store.devices().map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        operations.reconcile(acks: acks, device: Self.deviceID, names: names)
        operations.markConflicts(noteNames: Set(replay.noteConflicts.keys)) { $0.summary }
        operations.prune()
        saveOperations()
        await indexFiles()
    }

    /// C04/P0-02 — disconnecting removes the key, the bookmark and every preview. Unsaved work stays on this device under
    /// its archive's own ID (it shows again when that archive is opened) unless the person confirmed discarding it.
    /// Returns the drafts that could not be removed (reported, never hidden).
    @discardableResult
    func disconnect(discardDrafts: Bool) -> [UUID] {
        var notRemoved: [UUID] = []
        if discardDrafts, let draftStore {
            for d in drafts { do { try draftStore.remove(d.id) } catch { notRemoved.append(d.id) } }
        }
        closeSession()
        ViewerKeychain.delete(ViewerKeychain.storeKey)
        defaults.removeObject(forKey: Self.folderKey)
        folder?.stopAccessingSecurityScopedResource()
        folder = nil; folderName = nil
        return notRemoved
    }

    // MARK: - Reading

    func data(of doc: SyncReplay.Document) throws -> Data? {
        guard let sha = doc.blobSHA, let store else { return nil }
        return try store.blob(sha)
    }

    /// C01 — a note's text, or why it cannot be read (then it is never opened for editing).
    func noteText(_ note: SyncFileOp) -> Result<String, CompanionFailure> {
        guard let store else { return .failure(.notOpen) }
        do {
            let data = try store.blob(note.sha256)
            return .success(Self.decodeNote(data, name: note.name))
        } catch {
            return .failure(CompanionFailure.classify(error) == .folderUnavailable ? .folderUnavailable : .unreadable)
        }
    }

    nonisolated static func decodeNote(_ data: Data, name: String) -> String {
        if name.lowercased().hasSuffix(".rtf"),
           let a = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            return a.string
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// C04 — a unique, protected preview file for this presentation of `doc` (checked against the document's digest), or
    /// the reason it could not be made. The caller removes it when the preview closes.
    func previewFile(for doc: SyncReplay.Document) -> Result<URL, CompanionFailure> {
        do {
            guard let data = try data(of: doc) else { return .failure(.unreadable) }
            return .success(try previews.write(data, title: doc.title, sourceDigest: doc.blobSHA))
        } catch {
            return .failure(CompanionFailure.classify(error))
        }
    }

    /// The pages of a document's text (PDF pages, or one page of plain text); nil when it has none to read here.
    nonisolated static func pages(of data: Data) -> (pages: [String], paged: Bool)? {
        if let pdf = PDFDocument(data: data) {
            let pages = (0..<pdf.pageCount).map { pdf.page(at: $0)?.string ?? "" }
            return pages.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ? nil : (pages, true)
        }
        if let s = String(data: data, encoding: .utf8), !s.isEmpty { return ([s], false) }
        return nil
    }

    // MARK: - C05/C09 · Search off the main actor

    /// Read the text of every file in the folder once per revision (off the main actor, pausable).
    func indexFiles() async {
        guard let store else { return }
        let docs = replay.documents.compactMap(\.blobSHA)
        indexable = docs.count
        textIndex.forget(keeping: Set(docs))
        for sha in docs where !textIndex.hasEntry(sha) {
            if indexingPaused || self.store == nil { break }
            let index = textIndex
            await Task.detached(priority: .utility) {
                let text = (try? store.blob(sha)).flatMap { Self.pages(of: $0)?.pages.joined(separator: "\n") }
                index.store(text, for: sha)
            }.value
            indexed = docs.filter { textIndex.hasEntry($0) }.count
        }
        indexed = docs.filter { textIndex.hasEntry($0) }.count
    }

    /// Search titles, note text, highlights and the indexed text of the folder's files. Runs detached; the result says
    /// what was searched (files still being read and originals on the Mac are counted as not searched).
    nonisolated static func search(_ query: String, replay: SyncReplay, index: CompanionTextIndex, notes: [SyncFileOp: String])
        -> (docs: [SyncReplay.Document], notes: [SyncFileOp], coverage: CompanionCoverage) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = replay.documents
        var notSearched = 0
        let docs = all.filter { d in
            if d.title.localizedCaseInsensitiveContains(q) { return true }
            if replay.highlights(of: d).contains(where: { $0.quote.localizedCaseInsensitiveContains(q) || ($0.note ?? "").localizedCaseInsensitiveContains(q) }) { return true }
            guard let sha = d.blobSHA, let text = index.text(sha) else { notSearched += 1; return false }
            return text.localizedCaseInsensitiveContains(q)
        }
        let found = replay.liveNotes.filter { $0.name.localizedCaseInsensitiveContains(q) || (notes[$0] ?? "").localizedCaseInsensitiveContains(q) }
        let coverage = CompanionCoverage(documentsSearched: all.count - notSearched, documentsTotal: all.count,
                                         documentsNotSearchable: notSearched, revision: String(replay.maxLamport))
        return (docs, found, coverage)
    }

    /// The notes' text for searching (read off the main actor; an unreadable note is searched by name only).
    func noteTexts() async -> [SyncFileOp: String] {
        guard let store else { return [:] }
        let notes = replay.liveNotes
        return await Task.detached {
            var out: [SyncFileOp: String] = [:]
            for n in notes { if let d = try? store.blob(n.sha256) { out[n] = Self.decodeNote(d, name: n.name) } }
            return out
        }.value
    }

    // MARK: - Writing (each edit = one batch from this device)

    /// Write one batch carrying `operation` into the OPEN archive. Returns the batch number, or why it was not written
    /// (nothing is lost: the caller keeps its draft; the operation records the state).
    private func send(_ operation: CompanionOperation, ops: [SyncOp] = [], files: [SyncFileOp] = []) async -> Result<Int, CompanionFailure> {
        guard let store, let session else { return .failure(.notOpen) }
        return await send(operation, ops: ops, files: files, to: store, session: session, maxLamport: replay.maxLamport)
    }

    /// P0-02 — write into the archive captured when the work started (`store`/`session`), whatever is open by the time
    /// the write completes. The operation is recorded in THAT archive's log; the screen changes only if it is still open.
    /// P0-01/P0-04 — a retry reuses the operation id; if a batch carrying it already reached the folder (a crash after the
    /// write), that batch is used and no second one is written.
    private func send(_ operation: CompanionOperation, ops: [SyncOp], files: [SyncFileOp], to store: SyncStore,
                      session: ArchiveSession, maxLamport: Int64) async -> Result<Int, CompanionFailure> {
        let sid = session.storeID
        let isRetry = log(of: sid).operation(operation.id) != nil
        updateLog(sid) { $0.upsert(operation) }
        let me = Self.deviceID
        if isRetry, let seq = await Task.detached(operation: { store.seq(ofOperation: operation.id, device: me) }).value {
            updateLog(sid) { $0.markWritten(operation.id, seq: seq) }
            if isCurrent(session) { await refresh() }
            return .success(seq)
        }
        do {
            let seq = try await serialized(sid) { [defaults] in
                let lamport = max(Int64(defaults.integer(forKey: "sync.lamport.\(sid)")), maxLamport) + 1
                let seq = max(defaults.integer(forKey: "sync.seq.\(sid)"), store.batchNumbers(of: me).last ?? 0) + 1
                var batch = SyncBatch(device: me, seq: seq, createdAt: Date(),
                                      ops: ops.map { var o = $0; o.lamport = lamport; o.device = me; return o },
                                      files: files.map { var f = $0; f.lamport = lamport; f.device = me; return f })
                batch.operations = [operation.id.uuidString]
                let key = try Self.signingKey()
                try await Task.detached { _ = try store.write(batch, signingKey: key) }.value
                defaults.set(Int(lamport), forKey: "sync.lamport.\(sid)")
                defaults.set(seq, forKey: "sync.seq.\(sid)")
                return seq
            }
            updateLog(sid) { $0.markWritten(operation.id, seq: seq) }
            if isCurrent(session) { await refresh() }
            return .success(seq)
        } catch {
            let f = CompanionFailure.classify(error)
            updateLog(sid) { $0.markKept(operation.id, failure: f, draft: operation.draft) }
            if isCurrent(session) { problem = Self.describe(f) }
            return .failure(f)
        }
    }

    /// P0-02 — one write at a time per archive: each waits for the previous one (sequence numbers never collide).
    private func serialized<T: Sendable>(_ storeID: String, _ body: @escaping @MainActor () async throws -> T) async throws -> T {
        let previous = writeTails[storeID]
        let task = Task { @MainActor () async throws -> T in
            await previous?.value
            return try await body()
        }
        writeTails[storeID] = Task { _ = try? await task.value }
        return try await task.value
    }

    private func newOperation(_ kind: CompanionOperation.Kind, _ summary: String, draft: UUID? = nil, id: UUID = UUID()) -> CompanionOperation {
        CompanionOperation(id: id, kind: kind, summary: summary, createdAt: Date(), state: .awaitingFolder, seq: nil, appliedBy: nil, failure: nil, draft: draft)
    }

    private static func now() -> SyncValue { .real(Date().timeIntervalSince1970) }

    @discardableResult
    func tag(_ doc: SyncReplay.Document, with rawName: String) async -> CompanionSaveResult {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .unchanged }
        var ops: [SyncOp] = []
        let tagID: String
        if let existing = replay.liveTags.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            tagID = existing.id
        } else {
            tagID = UUID().uuidString
            ops.append(SyncOp(table: "user_tags", key: tagID, fields: [
                "id": .text(tagID), "name": .text(name), "color": .null, "created_at": Self.now(),
                "retired_at": .null, "merged_into": .null], lamport: 0, device: ""))
        }
        let ref = SyncReplay.reference(for: doc)
        ops.append(SyncOp(table: "user_tag_links", key: "\(tagID)|object|\(ref)", fields: [
            "tag_id": .text(tagID), "subject_kind": .text("object"), "subject_id": .text(ref),
            "created_at": Self.now(), "removed_at": .null], lamport: 0, device: ""))
        return result(await send(newOperation(.tag, name), ops: ops))
    }

    @discardableResult
    func untag(_ doc: SyncReplay.Document, _ tagName: String) async -> CompanionSaveResult {
        guard let tag = replay.liveTags.first(where: { $0.name == tagName }) else { return .unchanged }
        let links = replay.rows("user_tag_links").filter { _, r in
            r.text("tag_id") == tag.id && SyncReplay.refers(r.text("subject_id"), to: doc) && !r.isRemoved
        }
        let ops = links.map { key, r in
            SyncOp(table: "user_tag_links", key: key, fields: ["tag_id": .text(tag.id), "subject_kind": .text("object"),
                "subject_id": r.fields["subject_id"] ?? .null, "created_at": r.fields["created_at"] ?? Self.now(),
                "removed_at": Self.now()], lamport: 0, device: "")
        }
        return result(await send(newOperation(.untag, tagName), ops: ops))
    }

    @discardableResult
    func file(_ doc: SyncReplay.Document, into groupID: String) async -> CompanionSaveResult {
        let ref = SyncReplay.reference(for: doc)
        let name = replay.liveGroups.first { $0.id == groupID }?.name ?? groupID
        return result(await send(newOperation(.group, name), ops: [SyncOp(table: "user_group_members", key: "\(groupID)|\(ref)", fields: [
            "group_id": .text(groupID), "object_id": .text(ref), "added_at": Self.now(), "removed_at": .null],
            lamport: 0, device: "")]))
    }

    /// C06 — a citation: the selected occurrence, anchored to the source's digest. Only a selected occurrence is a quote.
    @discardableResult
    func cite(_ doc: SyncReplay.Document, anchor: QuoteAnchor, note: String) async -> CompanionSaveResult {
        let id = UUID().uuidString
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var fields: [String: SyncValue] = [
            "id": .text(id), "object_id": .text(SyncReplay.reference(for: doc)), "quote": .text(anchor.quote),
            "note": n.isEmpty ? .null : .text(n), "color": .text("yellow"), "stance": .text("note"),
            "created_at": Self.now(), "removed_at": .null]
        for (k, v) in anchor.fields { fields[k] = v }
        return result(await send(newOperation(.highlight, String(anchor.quote.prefix(60))), ops: [SyncOp(table: "annotations", key: id, fields: fields, lamport: 0, device: "")]))
    }

    /// C06 — typed text is kept as a note on the document (no quote): it is never shown as words from the source.
    @discardableResult
    func addNote(_ doc: SyncReplay.Document, text: String) async -> CompanionSaveResult {
        let n = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return .unchanged }
        let id = UUID().uuidString
        return result(await send(newOperation(.highlight, String(n.prefix(60))), ops: [SyncOp(table: "annotations", key: id, fields: [
            "id": .text(id), "object_id": .text(SyncReplay.reference(for: doc)), "quote": .text(""),
            "note": .text(n), "color": .text("yellow"), "stance": .text("note"),
            "created_at": Self.now(), "removed_at": .null], lamport: 0, device: "")]))
    }

    private func result(_ r: Result<Int, CompanionFailure>) -> CompanionSaveResult {
        switch r {
        case .success(let seq): return .written(operation: operations.operations.last?.id ?? UUID(), seq: seq)
        case .failure(let f): return .keptOnDevice(operation: operations.operations.last?.id ?? UUID(), draft: nil, failure: f)
        }
    }

    // MARK: - C01 · Notes and scans through protected drafts

    /// Keep the text being written as a draft on this device (called as the person types), in its own archive's folder.
    /// Returns false when it could not be kept (the editor then keeps the text and warns before leaving — P0-01).
    @discardableResult
    func keepDraft(_ draft: CompanionDraft) -> Bool {
        var d = draft
        d.updatedAt = Date()
        if d.archiveID == nil { d.archiveID = store?.info.storeID }
        guard let sid = d.archiveID, let target = draftRoot?.scoped(to: sid) else {
            problem = Self.describe(.notOpen); return false
        }
        do { try target.save(d) } catch {
            problem = Self.describe(CompanionFailure.classify(error)); reloadDrafts(); return false
        }
        reloadDrafts()
        return true
    }

    func discardDraft(_ id: UUID) {
        try? draftStore?.remove(id)
        reloadDrafts()
    }

    /// Save a Markdown note (new or edited) from its draft. The draft is removed only after the folder holds the note.
    /// P0-01 — when neither the folder nor this device holds it, the result says so (`notSaved`), never "kept".
    func saveNote(_ draft: CompanionDraft) async -> CompanionSaveResult {
        guard let store, let session else {
            return keepDraft(draft) ? .keptOnDevice(operation: draft.operation, draft: draft.id, failure: .notOpen)
                                    : .notSaved(operation: draft.operation, failure: .notOpen)
        }
        if let owner = draft.archiveID, owner != session.storeID {
            return .notSaved(operation: draft.operation, failure: .other("belongs to another archive"))
        }
        var name = draft.noteName ?? draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .unchanged }
        name = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if draft.noteName == nil, !name.lowercased().hasSuffix(".md") { name += ".md" }
        var mine = draft; mine.archiveID = session.storeID
        let kept = keepDraft(mine)
        let target = draftRoot?.scoped(to: session.storeID)
        let op = log(of: session.storeID).operation(draft.operation) ?? newOperation(.note, name, draft: draft.id, id: draft.operation)
        let maxLamport = replay.maxLamport
        do {
            let text = draft.text
            let sha = try await Task.detached { try store.putBlob(Data(text.utf8)) }.value
            if sha == draft.baseSHA256 { try? target?.remove(draft.id); if isCurrent(session) { reloadDrafts() }; return .unchanged }
            await afterBlobWrite?()
            let r = await send(op, ops: [], files: [SyncFileOp(kind: .note, name: name, sha256: sha, origin: nil, trashed: false,
                                                               baseSHA256: draft.baseSHA256, lamport: 0, device: "")],
                               to: store, session: session, maxLamport: maxLamport)
            switch r {
            case .success(let seq):
                try? target?.remove(draft.id)
                if isCurrent(session) { reloadDrafts() }
                return .written(operation: op.id, seq: seq)
            case .failure(let f):
                return keptOrNot(mine, op: op.id, failure: f, kept: kept)
            }
        } catch {
            let f = CompanionFailure.classify(error)
            updateLog(session.storeID) { $0.upsert(op); $0.markKept(op.id, failure: f, draft: draft.id) }
            if isCurrent(session) { problem = Self.describe(f) }
            return keptOrNot(mine, op: op.id, failure: f, kept: kept)
        }
    }

    private func keptOrNot(_ draft: CompanionDraft, op: UUID, failure f: CompanionFailure, kept: Bool) -> CompanionSaveResult {
        var d = draft; d.lastFailure = f
        guard kept, keepDraft(d) else { return .notSaved(operation: op, failure: f) }
        return .keptOnDevice(operation: op, draft: draft.id, failure: f)
    }

    /// P0-01 — stage the camera's pages in the open archive. The page count is recorded before any conversion; a page
    /// that cannot be converted or written is marked, never skipped. Returns the draft (nil when nothing reached storage)
    /// and whether it is complete; only a complete scan may be saved automatically.
    func stageScan(_ images: [UIImage]) -> (draft: CompanionDraft?, completeness: ScanCompleteness) {
        guard let draftStore, let sid = store?.info.storeID else {
            problem = Self.describe(.notOpen)
            return (nil, images.isEmpty ? .cancelled : .incomplete(saved: 0, expected: images.count, needsAttention: Array(1...images.count)))
        }
        let r = draftStore.stageScan(title: Self.scanName(), archiveID: sid, count: images.count) { i in
            guard let jpeg = autoreleasepool(invoking: { images[i].jpegData(compressionQuality: 0.85) }) else {
                throw CompanionFailure.unreadable
            }
            return jpeg
        }
        if let f = r.failure { problem = Self.describe(f) }
        reloadDrafts()
        return (r.draft, r.completeness)
    }

    /// P0-01 — scan one page again into its camera position (a page that never reached storage, or a damaged one).
    func replacePage(_ ordinal: Int, of draft: CompanionDraft, with image: UIImage) -> ScanCompleteness {
        guard let draftStore else { return draft.scanCompleteness }
        var d = draftStore.reconciled(draft)
        let f = draftStore.stagePage(ordinal: ordinal, in: &d) {
            guard let jpeg = image.jpegData(compressionQuality: 0.85) else { throw CompanionFailure.unreadable }
            return jpeg
        }
        if let f { problem = Self.describe(f) }
        reloadDrafts()
        return d.scanCompleteness
    }

    /// Make the staged pages into one PDF and add it to the archive. Only a complete scan is published: every camera page
    /// once, each digest checked, and the PDF read back with the camera's page count. The pages stay on the device until
    /// the folder holds the PDF.
    func saveScan(_ draft: CompanionDraft) async -> CompanionSaveResult {
        guard let store, let session, let draftStore else { return .keptOnDevice(operation: draft.operation, draft: draft.id, failure: .notOpen) }
        if let owner = draft.archiveID, owner != session.storeID {
            return .notSaved(operation: draft.operation, failure: .other("belongs to another archive"))
        }
        let current = draftStore.retryScan(draft)
        reloadDrafts()
        guard current.scanCompleteness.isComplete, let pages = try? draftStore.verifiedPages(of: current) else {
            return .incompleteScan(draft: current.id, completeness: current.scanCompleteness)
        }
        let pdf = Self.makePDF(pages)
        if ScanVerifier.verify(current, pdf: pdf, store: draftStore) != nil || pdf == nil {
            return .incompleteScan(draft: current.id, completeness: current.scanCompleteness)
        }
        let op = log(of: session.storeID).operation(current.operation) ?? newOperation(.scan, current.title, draft: current.id, id: current.operation)
        let maxLamport = replay.maxLamport
        do {
            let data = pdf ?? Data()
            let sha = try await Task.detached { try store.putBlob(data) }.value
            await afterBlobWrite?()
            let device = UIDevice.current.name
            let r = await send(op, ops: [], files: [SyncFileOp(kind: .intake, name: current.title, sha256: sha,
                                                               origin: "scanned on \(device)", trashed: false, baseSHA256: nil, lamport: 0, device: "")],
                               to: store, session: session, maxLamport: maxLamport)
            switch r {
            case .success(let seq):
                try? draftStore.remove(current.id)
                if isCurrent(session) { reloadDrafts() }
                return .written(operation: op.id, seq: seq)
            case .failure(let f):
                return keptOrNot(current, op: op.id, failure: f, kept: true)
            }
        } catch {
            let f = CompanionFailure.classify(error)
            updateLog(session.storeID) { $0.upsert(op); $0.markKept(op.id, failure: f, draft: current.id) }
            return keptOrNot(current, op: op.id, failure: f, kept: true)
        }
    }

    /// The pages as one PDF, in order (nil when a page cannot be drawn).
    nonisolated static func makePDF(_ pages: [Data]) -> Data? {
        let pdf = PDFDocument()
        for data in pages {
            guard let image = UIImage(data: data), let page = PDFPage(image: image) else { return nil }
            pdf.insert(page, at: pdf.pageCount)
        }
        return pdf.pageCount == pages.count ? pdf.dataRepresentation() : nil
    }

    // MARK: - P0-04 · Resolving competing note versions

    enum ConflictOutcome: Equatable {
        case resolved(seq: Int)
        /// A version could not be read: the conflict stays open; Retry when it is available.
        case versionUnavailable(sha256: String)
        /// A newer edit arrived since the choice: reload and choose again.
        case versionsChanged
        case notWritten(CompanionFailure)
    }

    /// P0-04 — Keep this version, or Keep both. `versions` is the set the person saw (frozen when the choice was shown).
    /// Every version is read and checked first; the latest set is re-checked just before writing; the resolution is one
    /// batch (the other version as a new note with its exact bytes, and the chosen one on top of itself), carrying the
    /// hashes it resolves. Nothing closes unless that batch is in the folder.
    func resolveConflict(_ name: String, versions: [SyncFileOp], keep chosen: SyncFileOp, keepBoth: Bool) async -> ConflictOutcome {
        guard let store, let session else { return .notWritten(.notOpen) }
        let label = ViewerText.text("note.otherVersion", "other version")
        let latest = replay.noteConflicts[name]
        let existing = Set(replay.notes.keys)
        let files: [SyncFileOp]
        do {
            files = try await Task.detached {
                try NoteConflictResolver.plan(name: name, versions: versions, current: latest, keep: chosen, keepOthers: keepBoth,
                                              label: label, existingNames: existing, read: { try store.blob($0) })
            }.value
        } catch NoteConflictFailure.versionUnavailable(let sha) {
            return .versionUnavailable(sha256: sha)
        } catch {
            return .versionsChanged
        }
        guard isCurrent(session) else { return .notWritten(.other("the archive changed")) }
        if replay.noteConflicts[name].map({ Set($0.map(\.sha256)) }) != latest.map({ Set($0.map(\.sha256)) }) { return .versionsChanged }
        let id = NoteConflictResolver.resolutionID(name: name, versions: versions, keep: chosen, both: keepBoth)
        let op = log(of: session.storeID).operation(id) ?? newOperation(.resolveConflict, name, id: id)
        switch await send(op, ops: [], files: files, to: store, session: session, maxLamport: replay.maxLamport) {
        case .success(let seq): return .resolved(seq: seq)
        case .failure(let f): return .notWritten(f)
        }
    }

    // MARK: - Drafts and operations on disk

    func reloadDrafts() {
        guard let sid = store?.info.storeID, let draftRoot else {
            drafts = []; unreadableDrafts = []
            legacyDrafts = draftRoot?.legacyDrafts().drafts ?? []
            return
        }
        let all = draftRoot.all(archive: sid)
        drafts = all.drafts
        unreadableDrafts = all.unreadable
        legacyDrafts = draftRoot.legacyDrafts().drafts
    }

    /// P0-02 — the person confirmed: move a draft kept before archives were kept apart into the open archive.
    func recoverLegacyDraft(_ id: UUID) -> Bool {
        guard let sid = store?.info.storeID, let draftRoot else { return false }
        defer { reloadDrafts() }
        do { _ = try draftRoot.recoverLegacy(id, into: sid); return true } catch {
            problem = Self.describe(CompanionFailure.classify(error)); return false
        }
    }

    /// One archive's operation log: the open archive's in memory, any other read from its own file.
    private func log(of storeID: String) -> CompanionOperationLog {
        if store?.info.storeID == storeID { return operations }
        return storedLog(storeID)
    }

    private func storedLog(_ storeID: String) -> CompanionOperationLog {
        guard let url = draftRoot?.operationsURL(archive: storeID), let data = try? Data(contentsOf: url),
              let log = try? SyncStore.decoder.decode(CompanionOperationLog.self, from: data) else { return CompanionOperationLog() }
        return log
    }

    /// Change one archive's operation log and save it (P0-02: a late answer for archive A changes A's log, never B's).
    private func updateLog(_ storeID: String, _ change: (inout CompanionOperationLog) -> Void) {
        var l = log(of: storeID)
        change(&l)
        if store?.info.storeID == storeID { operations = l }
        guard let url = draftRoot?.operationsURL(archive: storeID), let data = try? SyncStore.encoder.encode(l) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    private func loadOperations() {
        guard let sid = store?.info.storeID else { operations = CompanionOperationLog(); return }
        operations = storedLog(sid)
    }

    private func saveOperations() {
        guard let sid = store?.info.storeID else { return }
        updateLog(sid) { _ in }
    }

    // MARK: - Words

    static func describe(_ f: CompanionFailure) -> String {
        switch f {
        case .diskFull: return ViewerText.text("failure.diskFull", "There is not enough space. Your work is kept on this device; free some space, then choose Retry.")
        case .folderUnavailable: return ViewerText.text("failure.folder", "The sync folder cannot be reached. Your work is kept on this device; reconnect the folder or go online, then choose Retry.")
        case .unreadable: return ViewerText.text("failure.unreadable", "This could not be read. Nothing was changed.")
        case .notOpen: return ViewerText.text("failure.notOpen", "No sync folder is open. Your work is kept on this device.")
        case .other(let m): return ViewerText.format("failure.other", "Not saved to the folder: %1$@. Your work is kept on this device; choose Retry.", m)
        }
    }

    /// P0-01 — the work is in neither place: never described as kept on this device.
    static func describeNotSaved(_ f: CompanionFailure) -> String {
        ViewerText.format("failure.notSaved", "Not saved: %1$@. This device could not keep a copy either. Keep this screen open and try again, or copy the text.", describe(f))
    }

    static func scanName() -> String {
        let stamp = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash).time(includingFractionalSeconds: false).timeSeparator(.omitted))
        return "Scan from \(UIDevice.current.name) \(stamp).pdf"
    }

    // MARK: - This device

    static var deviceID: String {
        let d = UserDefaults.standard
        if let id = d.string(forKey: "kalsmritikosh.viewer.deviceID") { return id }
        let id = UUID().uuidString
        d.set(id, forKey: "kalsmritikosh.viewer.deviceID")
        return id
    }

    static func signingKey() throws -> Curve25519.Signing.PrivateKey {
        if let raw = ViewerKeychain.load(ViewerKeychain.deviceKey), let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            return k
        }
        let k = Curve25519.Signing.PrivateKey()
        try ViewerKeychain.save(k.rawRepresentation, ViewerKeychain.deviceKey)
        return k
    }
}

enum ViewerKeychain {
    static let storeKey = "ecosanskritiinnovation.Kalsmritikosh.viewer.sync-store-key"
    static let deviceKey = "ecosanskritiinnovation.Kalsmritikosh.viewer.sync-device-key"

    struct Failure: Error, LocalizedError {
        let status: OSStatus
        var errorDescription: String? { "The sync key could not be saved on this device (error \(status))." }
    }

    static func load(_ service: String) -> Data? {
        var out: CFTypeRef?
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: "sync", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func save(_ data: Data, _ service: String) throws {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: "sync"]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let rc = SecItemAdd(add as CFDictionary, nil)
        guard rc == errSecSuccess else { throw Failure(status: rc) }
    }

    static func delete(_ service: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                       kSecAttrAccount as String: "sync"] as CFDictionary)
    }
}
