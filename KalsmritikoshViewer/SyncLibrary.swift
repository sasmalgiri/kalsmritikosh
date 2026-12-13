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

    /// C01 — drafts kept on this device, and draft folders that could not be read.
    private(set) var drafts: [CompanionDraft] = []
    private(set) var unreadableDrafts: [String] = []
    /// C08 — this device's operations and their states.
    private(set) var operations = CompanionOperationLog()
    /// C05/C09 — indexing progress of the folder's files, and the pause switch.
    private(set) var indexed = 0
    private(set) var indexable = 0
    var indexingPaused = false
    let textIndex = CompanionTextIndex()
    let previews = CompanionPreviewStore.standard()
    private var draftStore: CompanionDraftStore?

    static let folderKey = "kalsmritikosh.viewer.sync.folder"
    static let operationsFile = "CompanionOperations.json"

    var isOpen: Bool { store != nil }

    enum OpenProblem: Equatable {
        case folderMissing, notASyncFolder, wrongPassphrase(attempts: Int), notDownloaded(Int), newerFormat, other(String)
    }
    private var wrongAttempts = 0

    init() {
        draftStore = try? CompanionDraftStore.standard()
        loadOperations()
        reloadDrafts()
    }

    // MARK: - Opening

    /// Re-open the folder chosen earlier, with the key saved earlier.
    func restore() async {
        guard store == nil, let data = UserDefaults.standard.data(forKey: Self.folderKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) else {
            openProblem = .folderMissing
            return
        }
        folder = url
        folderName = url.lastPathComponent
        if stale, url.startAccessingSecurityScopedResource(), let fresh = try? url.bookmarkData() {
            UserDefaults.standard.set(fresh, forKey: Self.folderKey)
        }
        guard let key = ViewerKeychain.load(ViewerKeychain.storeKey).map({ SymmetricKey(data: $0) }) else {
            needsPassphrase = true; return
        }
        await open(url, with: .key(key))
    }

    enum Credential { case passphrase(String), key(SymmetricKey) }

    func choose(_ url: URL) {
        folder = url
        folderName = url.lastPathComponent
        openProblem = nil
        wrongAttempts = 0
        _ = url.startAccessingSecurityScopedResource()
        if let bookmark = try? url.bookmarkData() { UserDefaults.standard.set(bookmark, forKey: Self.folderKey) }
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
            store = opened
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
        guard let store else { return }
        busy = true
        defer { busy = false }
        let (r, acks, pending) = await Task.detached { (SyncReplay.replay(store), store.acks(), store.root) }.value
        replay = r
        let notDownloaded = await Task.detached { Self.notDownloaded(in: pending) }.value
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

    /// C04 — disconnecting removes the key, the bookmark, every preview, and (after the person confirmed) the drafts.
    func disconnect(discardDrafts: Bool) {
        store = nil
        replay = SyncReplay()
        textIndex.clear()
        previews.removeAll()
        ViewerKeychain.delete(ViewerKeychain.storeKey)
        UserDefaults.standard.removeObject(forKey: Self.folderKey)
        folder?.stopAccessingSecurityScopedResource()
        folder = nil; folderName = nil
        if discardDrafts { for d in drafts { try? draftStore?.remove(d.id) } }
        reloadDrafts()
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

    /// Write one batch carrying `operation`. Returns the batch number, or why it was not written (nothing is lost: the
    /// caller keeps its draft; the operation records the state).
    private func send(_ operation: CompanionOperation, ops: [SyncOp] = [], files: [SyncFileOp] = []) async -> Result<Int, CompanionFailure> {
        guard let store else { return .failure(.notOpen) }
        operations.upsert(operation)
        do {
            let storeID = store.info.storeID
            let d = UserDefaults.standard
            let lamport = max(Int64(d.integer(forKey: "sync.lamport.\(storeID)")), replay.maxLamport) + 1
            let seq = max(d.integer(forKey: "sync.seq.\(storeID)"), store.batchNumbers(of: Self.deviceID).last ?? 0) + 1
            let me = Self.deviceID
            var batch = SyncBatch(device: me, seq: seq, createdAt: Date(),
                                  ops: ops.map { var o = $0; o.lamport = lamport; o.device = me; return o },
                                  files: files.map { var f = $0; f.lamport = lamport; f.device = me; return f })
            batch.operations = [operation.id.uuidString]
            let key = try Self.signingKey()
            try await Task.detached { _ = try store.write(batch, signingKey: key) }.value
            d.set(Int(lamport), forKey: "sync.lamport.\(storeID)")
            d.set(seq, forKey: "sync.seq.\(storeID)")
            operations.markWritten(operation.id, seq: seq)
            saveOperations()
            await refresh()
            return .success(seq)
        } catch {
            let f = CompanionFailure.classify(error)
            operations.markKept(operation.id, failure: f, draft: operation.draft)
            saveOperations()
            problem = Self.describe(f)
            return .failure(f)
        }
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

    /// Keep the text being written as a draft on this device (called as the person types).
    func keepDraft(_ draft: CompanionDraft) {
        var d = draft
        d.updatedAt = Date()
        do { try draftStore?.save(d) } catch { problem = Self.describe(CompanionFailure.classify(error)) }
        reloadDrafts()
    }

    func discardDraft(_ id: UUID) {
        try? draftStore?.remove(id)
        reloadDrafts()
    }

    /// Save a Markdown note (new or edited) from its draft. The draft is removed only after the folder holds the note.
    func saveNote(_ draft: CompanionDraft) async -> CompanionSaveResult {
        guard let store else { return .keptOnDevice(operation: draft.operation, draft: draft.id, failure: .notOpen) }
        var name = draft.noteName ?? draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .unchanged }
        name = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if draft.noteName == nil, !name.lowercased().hasSuffix(".md") { name += ".md" }
        keepDraft(draft)
        let op = operations.operation(draft.operation) ?? newOperation(.note, name, draft: draft.id, id: draft.operation)
        do {
            let text = draft.text
            let sha = try await Task.detached { try store.putBlob(Data(text.utf8)) }.value
            if sha == draft.baseSHA256 { discardDraft(draft.id); return .unchanged }
            let r = await send(op, files: [SyncFileOp(kind: .note, name: name, sha256: sha, origin: nil, trashed: false,
                                                      baseSHA256: draft.baseSHA256, lamport: 0, device: "")])
            switch r {
            case .success(let seq):
                discardDraft(draft.id)
                return .written(operation: op.id, seq: seq)
            case .failure(let f):
                var kept = draft; kept.lastFailure = f; keepDraft(kept)
                return .keptOnDevice(operation: op.id, draft: draft.id, failure: f)
            }
        } catch {
            let f = CompanionFailure.classify(error)
            var kept = draft; kept.lastFailure = f; keepDraft(kept)
            operations.upsert(op); operations.markKept(op.id, failure: f, draft: draft.id); saveOperations()
            problem = Self.describe(f)
            return .keptOnDevice(operation: op.id, draft: draft.id, failure: f)
        }
    }

    /// Stage scanned pages on this device as soon as the camera hands them over (before anything else can fail).
    func stageScan(_ images: [UIImage]) -> CompanionDraft? {
        guard let draftStore, !images.isEmpty else { return nil }
        var draft = CompanionDraft.scan(title: Self.scanName())
        do {
            try draftStore.save(draft)
            for image in images {
                guard let jpeg = image.jpegData(compressionQuality: 0.85) else { continue }
                try draftStore.addPage(jpeg, to: &draft)
            }
        } catch {
            problem = Self.describe(CompanionFailure.classify(error))
        }
        reloadDrafts()
        return draft
    }

    /// Make the staged pages into one PDF and add it to the archive. The pages stay on the device until that succeeds.
    func saveScan(_ draft: CompanionDraft) async -> CompanionSaveResult {
        guard let store, let draftStore else { return .keptOnDevice(operation: draft.operation, draft: draft.id, failure: .notOpen) }
        let pdf = PDFDocument()
        for name in draft.pages {
            if let data = try? draftStore.page(name, of: draft), let image = UIImage(data: data), let page = PDFPage(image: image) {
                pdf.insert(page, at: pdf.pageCount)
            }
        }
        guard pdf.pageCount == draft.pages.count, pdf.pageCount > 0, let data = pdf.dataRepresentation() else {
            return .keptOnDevice(operation: draft.operation, draft: draft.id, failure: .unreadable)
        }
        let op = operations.operation(draft.operation) ?? newOperation(.scan, draft.title, draft: draft.id, id: draft.operation)
        do {
            let sha = try await Task.detached { try store.putBlob(data) }.value
            let device = UIDevice.current.name
            let r = await send(op, files: [SyncFileOp(kind: .intake, name: draft.title, sha256: sha,
                                                      origin: "scanned on \(device)", trashed: false, baseSHA256: nil, lamport: 0, device: "")])
            switch r {
            case .success(let seq): discardDraft(draft.id); return .written(operation: op.id, seq: seq)
            case .failure(let f):
                var kept = draft; kept.lastFailure = f; keepDraft(kept)
                return .keptOnDevice(operation: op.id, draft: draft.id, failure: f)
            }
        } catch {
            let f = CompanionFailure.classify(error)
            var kept = draft; kept.lastFailure = f; keepDraft(kept)
            operations.upsert(op); operations.markKept(op.id, failure: f, draft: draft.id); saveOperations()
            return .keptOnDevice(operation: op.id, draft: draft.id, failure: f)
        }
    }

    /// C08 — resolve competing note versions: keep one (written on top of it, so every device sees the conflict closed),
    /// or keep both (the other is saved as a second note).
    func resolveConflict(_ name: String, keep chosen: SyncFileOp, alsoKeep other: SyncFileOp?) async -> CompanionSaveResult {
        guard case .success = noteText(chosen) else { return .keptOnDevice(operation: UUID(), draft: nil, failure: .unreadable) }
        if let other, case .success(let otherText) = noteText(other) {
            let stem = (name as NSString).deletingPathExtension
            let second = CompanionDraft.note(title: stem + " (" + ViewerText.text("note.otherVersion", "other version") + ").md", text: otherText, editing: nil, base: nil)
            let r = await saveNote(second)
            guard r.isWritten else { return r }
        }
        // The chosen version again, on top of itself: a new version whose base closes the conflict on every device.
        let op = newOperation(.resolveConflict, name)
        let r = await send(op, files: [SyncFileOp(kind: .note, name: name, sha256: chosen.sha256, origin: nil, trashed: false,
                                                  baseSHA256: chosen.sha256, lamport: 0, device: "")])
        switch r {
        case .success(let seq): return .written(operation: op.id, seq: seq)
        case .failure(let f): return .keptOnDevice(operation: op.id, draft: nil, failure: f)
        }
    }

    // MARK: - Drafts and operations on disk

    func reloadDrafts() {
        let all = draftStore?.all()
        drafts = all?.drafts ?? []
        unreadableDrafts = all?.unreadable ?? []
    }

    private var operationsURL: URL? { draftStore?.root.deletingLastPathComponent().appendingPathComponent(Self.operationsFile) }

    private func loadOperations() {
        guard let url = operationsURL, let data = try? Data(contentsOf: url),
              let log = try? SyncStore.decoder.decode(CompanionOperationLog.self, from: data) else { return }
        operations = log
    }

    private func saveOperations() {
        guard let url = operationsURL, let data = try? SyncStore.encoder.encode(operations) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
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
