//
//  SyncLibraryView.swift
//  KalsmritikoshViewer
//
//  X-6 — browse, search and edit the archive in your sync folder on iPhone or iPad.
//  iOS gap analysis 2026-12-13: C01 (drafts, Retry, unreadable notes blocked, scans recovered), C04 (previews), C05/C09
//  (search outcome with coverage, off the main actor, newest query only), C06 (select an occurrence to quote; typed text
//  is a note), C08 (changes and their delivery state, competing note versions), C10 (recovery), C11 (catalogue words,
//  labels, no drag-only actions).
//

import SwiftUI
import UniformTypeIdentifiers
import QuickLook
import VisionKit

struct SyncLibraryView: View {
    @Environment(PrivacyGuard.self) private var privacy
    let library: SyncLibrary
    @State private var choosing = false
    /// P0-01 — a camera page to scan again: the draft and its camera position.
    @State private var replacing: ReplacePage?
    @State private var scanNotice: String?
    @State private var confirmDiscardAll = false
    @State private var passphrase = ""
    @State private var query = ""
    @State private var scanning = false
    @State private var scanFailure: String?
    @State private var newNote = false
    @State private var confirmDisconnect = false
    @State private var results: (docs: [SyncReplay.Document], notes: [SyncFileOp], coverage: CompanionCoverage)?
    @State private var searching = false
    @State private var shown = 200
    private let sequencer = CompanionQuerySequencer()
    /// Pushed from the More tab (UI review 2026-12-18 I2): that stack's bar, not a second one.
    var embedded = false

    var body: some View {
        TabStack(embedded: embedded) {
            Group {
                if library.isOpen { content } else { setup }
            }
            .navigationTitle(ViewerText.text("archive.title", "Your archive"))
            .toolbar {
                if library.isOpen {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if VNDocumentCameraViewController.isSupported {
                            Button(ViewerText.text("archive.scan", "Scan"), systemImage: "doc.viewfinder") { scanning = true }
                        }
                        Button(ViewerText.text("archive.newNote", "New note"), systemImage: "square.and.pencil") { newNote = true }
                        Button(ViewerText.text("archive.refresh", "Refresh"), systemImage: "arrow.clockwise") { Task { await library.refresh() } }
                    }
                    ToolbarItem(placement: .secondaryAction) {
                        Button(ViewerText.text("archive.disconnect", "Disconnect this device"), role: .destructive) { confirmDisconnect = true }
                    }
                    if !library.drafts.isEmpty {
                        ToolbarItem(placement: .secondaryAction) {
                            Button(ViewerText.text("archive.disconnect.discard", "Disconnect and discard unsaved work"), role: .destructive) { confirmDiscardAll = true }
                        }
                    }
                }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result { library.choose(url) }
            }
            .sheet(isPresented: $scanning) {
                DocumentScanner(onScan: { images in
                    // C01/P0-01 — the pages are kept on this device before the camera closes. Only a complete scan is
                    // made into its PDF and saved; otherwise the draft says which pages need attention.
                    let staged = library.stageScan(images)
                    if let draft = staged.draft, staged.completeness.isComplete {
                        Task { report(await library.saveScan(draft)) }
                    } else {
                        scanNotice = ScanWords.notice(staged.completeness, stored: staged.draft != nil)
                    }
                }, onFailure: { error in
                    scanFailure = ViewerText.format("scan.failed", "The camera stopped: %1$@. Pages already saved on this device are listed under Unsaved work.", error.localizedDescription)
                })
                .ignoresSafeArea()
            }
            .sheet(item: $replacing) { r in
                DocumentScanner(onScan: { images in
                    guard let image = images.first else { return }
                    let c = library.replacePage(r.ordinal, of: r.draft, with: image)
                    scanNotice = c.isComplete ? nil : ScanWords.notice(c, stored: true)
                }, onFailure: { error in
                    scanFailure = ViewerText.format("scan.failed", "The camera stopped: %1$@. Pages already saved on this device are listed under Unsaved work.", error.localizedDescription)
                })
                .ignoresSafeArea()
            }
            .sheet(isPresented: $newNote) {
                NoteEditor(library: library, note: nil, draft: nil)
            }
            .confirmationDialog(ViewerText.text("archive.disconnect.title", "Disconnect this device?"), isPresented: $confirmDisconnect, titleVisibility: .visible) {
                Button(ViewerText.text("archive.disconnect.confirm", "Disconnect"), role: .destructive) { library.disconnect(discardDrafts: false) }
            } message: {
                Text(library.drafts.isEmpty
                     ? ViewerText.text("archive.disconnect.message", "The sync key and the folder link are removed from this device. Your archive stays in the folder and on your Mac.")
                     : ViewerText.format("archive.disconnect.keeps", "%1$@ unsaved item(s) stay on this device, kept for this archive. They show again when you open it.", String(library.drafts.count)))
            }
            .confirmationDialog(ViewerText.text("archive.discard.title", "Discard unsaved work and disconnect?"), isPresented: $confirmDiscardAll, titleVisibility: .visible) {
                Button(ViewerText.text("archive.discard.confirm", "Discard and disconnect"), role: .destructive) {
                    let left = library.disconnect(discardDrafts: true)
                    if !left.isEmpty { scanNotice = ViewerText.format("archive.discard.left", "%1$@ item(s) could not be removed and are still on this device.", String(left.count)) }
                }
            } message: {
                Text(ViewerText.format("archive.disconnect.drafts", "%1$@ unsaved item(s) on this device have not reached the folder and will be deleted.", String(library.drafts.count)))
            }
            .alert(ViewerText.text("scan.attention.title", "Scan needs attention"), isPresented: Binding(get: { scanNotice != nil }, set: { if !$0 { scanNotice = nil } })) {
                Button(ViewerText.text("common.ok", "OK")) { scanNotice = nil }
            } message: { Text(scanNotice ?? "") }
            .alert(ViewerText.text("scan.failed.title", "Scan stopped"), isPresented: Binding(get: { scanFailure != nil }, set: { if !$0 { scanFailure = nil } })) {
                Button(ViewerText.text("common.ok", "OK")) { scanFailure = nil }
            } message: { Text(scanFailure ?? "") }
        }
        .task { if !library.isOpen { await library.restore() } }
        .onChange(of: query) { _, q in runSearch(q) }
        .onChange(of: library.replay.maxLamport) { _, _ in runSearch(query) }
        .onChange(of: privacy.epoch) { _, _ in library.previews.removeAll() }
    }

    /// What a save came to, shown to the person (P0-01: an incomplete scan or unsaved work is never shown as done).
    private func report(_ r: CompanionSaveResult) {
        switch r {
        case .written, .unchanged: break
        case .keptOnDevice(_, _, let f): library.problem = SyncLibrary.describe(f)
        case .notSaved(_, let f): scanNotice = SyncLibrary.describeNotSaved(f)
        case .incompleteScan(_, let c): scanNotice = ScanWords.notice(c, stored: true)
        }
    }

    // MARK: Setup and recovery (C10)

    private var setup: some View {
        Form {
            Section {
                Text(ViewerText.text("archive.setup.intro", "Open the sync folder your Mac uses (in iCloud Drive, Dropbox or another Files location), then enter the same sync passphrase. Nothing is sent anywhere by this app: the folder's own service moves the files."))
                    .font(.callout).foregroundStyle(.secondary)
                Button(ViewerText.text("archive.choose", "Choose sync folder…")) { choosing = true }
            }
            if let p = library.openProblem { Section { recovery(p) } }
            if library.needsPassphrase {
                Section(ViewerText.text("archive.passphrase", "Passphrase")) {
                    if let name = library.folderName { LabeledContent(ViewerText.text("archive.folder", "Folder"), value: name) }
                    SecureField(ViewerText.text("archive.passphrase.field", "Sync passphrase"), text: $passphrase)
                        .textContentType(.password)
                    Button(ViewerText.text("archive.open", "Open")) { Task { await library.unlock(passphrase); passphrase = "" } }
                        .disabled(passphrase.isEmpty || library.busy)
                }
            }
        }
    }

    @ViewBuilder private func recovery(_ p: SyncLibrary.OpenProblem) -> some View {
        switch p {
        case .folderMissing:
            Label(ViewerText.text("recover.folder", "The sync folder chosen earlier cannot be found — it may have been moved, renamed or removed from Files. Choose it again."), systemImage: "folder.badge.questionmark")
            Button(ViewerText.text("archive.chooseAgain", "Choose the folder again…")) { choosing = true }
        case .notASyncFolder:
            Label(ViewerText.text("recover.notSync", "This folder is not a sync folder. Choose the folder your Mac set up in Settings ▸ Your data ▸ Sync through a folder (it holds store.json)."), systemImage: "exclamationmark.triangle")
        case .notDownloaded(let n):
            Label(ViewerText.format("recover.offline", "%1$@ file(s) of this folder have not downloaded yet. Connect to the internet, open the folder once in the Files app, then try again.", String(n)), systemImage: "icloud.and.arrow.down")
        case .wrongPassphrase(let attempts):
            Label(ViewerText.text("recover.passphrase", "That passphrase does not open this folder. Use the sync passphrase you set on your Mac (Settings ▸ Your data ▸ Sync through a folder) — not this device's passcode."), systemImage: "key")
            if attempts >= 3 {
                Text(ViewerText.text("recover.passphrase.forgot", "If it is forgotten, it cannot be recovered: on your Mac, start a new sync folder with a new passphrase, then choose that folder here.")).font(.caption)
            }
        case .newerFormat:
            Label(ViewerText.text("recover.newer", "This folder was written by a newer version of the app. Update this app from the App Store."), systemImage: "arrow.up.circle")
        case .other(let m):
            Label(m, systemImage: "exclamationmark.triangle")
        }
    }

    // MARK: Content

    private var content: some View {
        let shownNotes = results?.notes ?? library.replay.liveNotes
        let shownDocs = results?.docs ?? library.replay.documents
        return List {
            if let p = library.problem { Section { Label(p, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) } }
            if !library.drafts.isEmpty || !library.unreadableDrafts.isEmpty || !library.legacyDrafts.isEmpty { draftsSection }
            if library.indexable > 0, library.indexed < library.indexable { indexingSection }
            if !query.isEmpty, let r = results { coverageSection(r.coverage, matches: r.docs.count + r.notes.count) }
            Section(ViewerText.text("archive.notes", "Notes")) {
                ForEach(shownNotes, id: \.self) { note in
                    NavigationLink {
                        NoteEditor(library: library, note: note, draft: nil)
                    } label: {
                        HStack {
                            Text((note.name as NSString).deletingPathExtension)
                            if library.replay.noteConflicts[note.name] != nil {
                                Image(systemName: "exclamationmark.2").foregroundStyle(.orange)
                                    .accessibilityLabel(ViewerText.text("note.conflict.short", "Two versions to review"))
                            }
                        }
                    }
                }
                if shownNotes.isEmpty { Text(ViewerText.text("archive.noNotes", "No notes")).foregroundStyle(.secondary) }
            }
            Section(ViewerText.text("archive.documents", "Documents")) {
                ForEach(shownDocs.prefix(shown)) { doc in
                    NavigationLink {
                        DocumentDetail(library: library, doc: doc)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(doc.title).lineLimit(3)
                            if doc.blobSHA == nil {
                                Text(ViewerText.text("archive.onMac", "On your Mac — its marks and tags show here")).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if shownDocs.count > shown {
                    Button(ViewerText.format("archive.more", "Show more (%1$@ of %2$@ shown)", String(shown), String(shownDocs.count))) { shown += 200 }
                }
                if shownDocs.isEmpty { Text(ViewerText.text("archive.nothing", "Nothing yet")).foregroundStyle(.secondary) }
            }
            if !library.operations.pending.isEmpty { operationsSection }
            Section {
                Text(ViewerText.text("archive.macNote", "Questions are answered on your Mac, where the full archive is.")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .searchable(text: $query, prompt: ViewerText.text("archive.search", "Search notes, titles, highlights"))
        .refreshable { await library.refresh() }
        .overlay { if library.busy || searching { ProgressView().accessibilityLabel(ViewerText.text("common.working", "Working")) } }
    }

    /// C09 — off the main actor; a newer query or a changed archive makes an older result stale, and it is dropped.
    private func runSearch(_ q: String) {
        let generation = sequencer.begin()
        shown = 200
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { results = nil; searching = false; return }
        searching = true
        let replay = library.replay, index = library.textIndex
        Task {
            let notes = await library.noteTexts()
            let r = await Task.detached { SyncLibrary.search(q, replay: replay, index: index, notes: notes) }.value
            guard sequencer.isCurrent(generation) else { return }
            results = r
            searching = false
        }
    }

    @ViewBuilder private func coverageSection(_ c: CompanionCoverage, matches: Int) -> some View {
        Section {
            if matches == 0 && c.isComplete {
                Label(ViewerText.format("search.zero", "No match in all %1$@ documents and notes searched.", String(c.documentsTotal)), systemImage: "checkmark.circle")
            } else {
                Label(ViewerText.format("search.count", "%1$@ match(es).", String(matches)), systemImage: "magnifyingglass")
            }
            if !c.isComplete {
                Label(ViewerText.format("search.partial", "Not a complete search: the text of %1$@ of %2$@ documents was not searched (originals on your Mac, or files still being read). Their titles, tags and highlights were.", String(c.documentsNotSearchable), String(c.documentsTotal)), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
        }
        .font(.callout)
    }

    private var indexingSection: some View {
        Section {
            ProgressView(value: Double(library.indexed), total: Double(max(1, library.indexable))) {
                Text(ViewerText.format("index.progress", "Reading files for search: %1$@ of %2$@", String(library.indexed), String(library.indexable)))
            }
            Toggle(ViewerText.text("index.pause", "Pause reading"), isOn: Binding(get: { library.indexingPaused }, set: { p in
                library.indexingPaused = p
                if !p { Task { await library.indexFiles() } }
            }))
        }
        .font(.callout)
    }

    // MARK: C01 — unsaved work on this device

    private var draftsSection: some View {
        Section {
            ForEach(library.drafts) { d in
                VStack(alignment: .leading, spacing: 4) {
                    Label(d.title.isEmpty ? ViewerText.text("draft.untitled", "Untitled note") : d.title,
                          systemImage: d.kind == .scan ? "doc.viewfinder" : "note.text")
                    if d.kind == .scan {
                        Text(ScanWords.status(d.scanCompleteness, kept: d.pages.count)).font(.caption)
                    }
                    if let f = d.lastFailure { Text(SyncLibrary.describe(f)).font(.caption).foregroundStyle(.orange) }
                    HStack {
                        if d.kind == .note {
                            NavigationLink(ViewerText.text("draft.open", "Open")) { NoteEditor(library: library, note: nil, draft: d) }
                        }
                        Button(ViewerText.text("draft.retry", "Retry")) {
                            Task { report(d.kind == .scan ? await library.saveScan(d) : await library.saveNote(d)) }
                        }
                        .disabled(!library.isOpen || d.scanCompleteness == .legacyNeedsReview)
                        .buttonStyle(.bordered)
                        if case .incomplete(_, _, let missing) = d.scanCompleteness, let first = missing.first {
                            Button(ViewerText.format("scan.replace", "Scan page %1$@ again", String(first))) {
                                replacing = ReplacePage(draft: d, ordinal: first)
                            }
                            .buttonStyle(.bordered)
                        }
                        Spacer()
                        DiscardDraftButton(library: library, draft: d)
                    }
                }
            }
            ForEach(library.legacyDrafts) { d in
                LegacyDraftRow(library: library, draft: d)
            }
            ForEach(library.unreadableDrafts, id: \.self) { name in
                Label(ViewerText.format("draft.unreadable", "A kept draft (%1$@) cannot be read on this device. It is left in place.", String(name.prefix(8))), systemImage: "exclamationmark.triangle")
                    .font(.caption)
            }
        } header: {
            Text(ViewerText.text("draft.header", "Unsaved work on this device"))
        } footer: {
            Text(ViewerText.text("draft.footer", "Kept here, protected while the device is locked, until the sync folder holds it."))
        }
    }

    // MARK: C08 — changes from this device

    private var operationsSection: some View {
        Section(ViewerText.text("ops.header", "Changes from this device")) {
            ForEach(library.operations.pending.prefix(30)) { op in
                VStack(alignment: .leading, spacing: 2) {
                    Text(op.summary).lineLimit(2)
                    Label(OperationWords.state(op), systemImage: OperationWords.icon(op.state)).font(.caption).foregroundStyle(OperationWords.color(op.state))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

enum OperationWords {
    static func state(_ op: CompanionOperation) -> String {
        switch op.state {
        case .savedOnDevice: return ViewerText.text("ops.saved", "Saved on this device only — not in the folder yet")
        case .awaitingFolder: return ViewerText.text("ops.awaiting", "Waiting for the sync folder — will be retried")
        case .written: return ViewerText.text("ops.written", "In the sync folder — not yet confirmed by your Mac")
        case .appliedByPeer: return ViewerText.format("ops.applied", "Applied on %1$@", op.appliedBy ?? "")
        case .conflict: return ViewerText.text("ops.conflict", "Edited elsewhere at the same time — both versions kept for review")
        case .failed: return ViewerText.format("ops.failed", "Refused by %1$@ — open it there", op.appliedBy ?? "")
        }
    }
    static func icon(_ s: CompanionOperation.State) -> String {
        switch s {
        case .savedOnDevice: return "iphone"
        case .awaitingFolder: return "clock.arrow.circlepath"
        case .written: return "folder"
        case .appliedByPeer: return "checkmark.circle"
        case .conflict: return "exclamationmark.2"
        case .failed: return "xmark.octagon"
        }
    }
    static func color(_ s: CompanionOperation.State) -> Color {
        switch s {
        case .appliedByPeer: return .green
        case .conflict, .awaitingFolder, .savedOnDevice: return .orange
        case .failed: return .red
        case .written: return .secondary
        }
    }
}

struct DiscardDraftButton: View {
    let library: SyncLibrary
    let draft: CompanionDraft
    @State private var confirm = false
    var body: some View {
        Button(ViewerText.text("draft.discard", "Discard"), role: .destructive) { confirm = true }
            .confirmationDialog(ViewerText.text("draft.discard.title", "Discard this unsaved work?"), isPresented: $confirm, titleVisibility: .visible) {
                Button(ViewerText.text("draft.discard", "Discard"), role: .destructive) { library.discardDraft(draft.id) }
            }
    }
}

// MARK: - A document

struct DocumentDetail: View {
    @Environment(PrivacyGuard.self) private var privacy
    let library: SyncLibrary
    let doc: SyncReplay.Document
    @State private var newTag = ""
    @State private var preview: URL?
    @State private var problem: String?
    @State private var noteText = ""
    @State private var choosing = false

    var body: some View {
        Form {
            Section {
                Text(doc.title).font(.headline)
                if doc.blobSHA != nil {
                    Button(ViewerText.text("doc.open", "Open"), systemImage: "eye") {
                        switch library.previewFile(for: doc) {
                        case .success(let url): preview = url
                        case .failure(let f): problem = SyncLibrary.describe(f)
                        }
                    }
                } else {
                    Text(ViewerText.text("doc.onMac", "This file lives on your Mac; open it there.")).font(.caption).foregroundStyle(.secondary)
                }
                if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
            }
            Section(ViewerText.text("doc.tags", "Tags")) {
                ForEach(library.replay.tags(of: doc), id: \.self) { t in
                    HStack {
                        Text(t)
                        Spacer()
                        Button(ViewerText.text("doc.removeTag", "Remove"), role: .destructive) { Task { await report(library.untag(doc, t)) } }
                            .font(.caption)
                            .accessibilityLabel(ViewerText.format("doc.removeTag.label", "Remove tag %1$@", t))
                    }
                }
                HStack {
                    TextField(ViewerText.text("doc.addTag", "Add a tag"), text: $newTag)
                    Button(ViewerText.text("doc.add", "Add")) { Task { await report(library.tag(doc, with: newTag)); newTag = "" } }
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            Section(ViewerText.text("doc.groups", "Groups")) {
                ForEach(library.replay.groups(of: doc), id: \.self) { Text($0) }
                Menu(ViewerText.text("doc.putInGroup", "Put in a group")) {
                    ForEach(library.replay.liveGroups, id: \.id) { g in
                        Button(g.name) { Task { await report(library.file(doc, into: g.id)) } }
                    }
                }
                .disabled(library.replay.liveGroups.isEmpty)
            }
            highlights
        }
        .navigationTitle(ViewerText.text("doc.title", "Document"))
        .quickLookPreview($preview)
        .onChange(of: preview) { old, new in if new == nil, let old { library.previews.remove(old) } }
        .onChange(of: privacy.epoch) { _, _ in preview = nil }
        .onDisappear { if let p = preview { library.previews.remove(p) } }
        .sheet(isPresented: $choosing) { PassagePicker(library: library, doc: doc) }
    }

    private func report(_ r: CompanionSaveResult) {
        switch r {
        case .keptOnDevice(_, _, let f): problem = SyncLibrary.describe(f)
        case .notSaved(_, let f): problem = SyncLibrary.describeNotSaved(f)
        default: problem = nil
        }
    }

    /// C06 — each highlight with its standing; "Select a passage" picks an occurrence in this revision; typed text is a note.
    @ViewBuilder private var highlights: some View {
        Section {
            ForEach(library.replay.anchoredHighlights(of: doc), id: \.id) { h in
                HighlightRow(library: library, doc: doc, quote: h.quote, note: h.note, anchor: h.anchor)
            }
            if doc.blobSHA != nil {
                Button(ViewerText.text("quote.select", "Select a passage to quote…"), systemImage: "text.quote") { choosing = true }
            }
            TextField(ViewerText.text("quote.noteField", "A note on this document (not a quote)"), text: $noteText, axis: .vertical)
            Button(ViewerText.text("quote.saveNote", "Save note")) { Task { await report(library.addNote(doc, text: noteText)); noteText = "" } }
                .disabled(noteText.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text(ViewerText.text("doc.highlights", "Highlights and notes"))
        } footer: {
            Text(ViewerText.text("quote.footer", "A quote is words you select in this version of the document. What you type is kept as your note, never as words from the source."))
        }
    }
}

struct HighlightRow: View {
    let library: SyncLibrary
    let doc: SyncReplay.Document
    let quote: String
    let note: String?
    let anchor: QuoteAnchor?
    @State private var status: QuoteStatus = .cannotCheck

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !quote.isEmpty { Text(verbatim: "\u{201C}\(quote)\u{201D}") }
            if let note { Text(note).font(quote.isEmpty ? .body : .caption).foregroundStyle(quote.isEmpty ? .primary : .secondary) }
            Label(Self.words(status, quoteEmpty: quote.isEmpty), systemImage: Self.icon(status)).font(.caption2).foregroundStyle(Self.color(status))
        }
        .accessibilityElement(children: .combine)
        .task(id: anchor) { status = await check() }
    }

    private func check() async -> QuoteStatus {
        if quote.isEmpty { return .unverifiedNote }
        guard let anchor else { return doc.blobSHA == nil ? .cannotCheck : .unverifiedNote }
        let data = try? library.data(of: doc)
        let current = doc.blobSHA ?? SyncObjectRef(encoded: doc.id)?.contentHash
        return await Task.detached {
            let pages = data.flatMap { SyncLibrary.pages(of: $0) }
            return QuoteFinder.status(anchor: anchor, currentSHA256: data == nil ? nil : current, pages: pages?.pages, paged: pages?.paged ?? false)
        }.value
    }

    static func words(_ s: QuoteStatus, quoteEmpty: Bool) -> String {
        switch s {
        case .verified: return ViewerText.text("quote.verified", "Quoted from this version of the document")
        case .unverifiedNote: return quoteEmpty ? ViewerText.text("quote.note", "Your note — not a quote")
            : ViewerText.text("quote.typed", "Typed, not selected in the source — treat as a note until checked")
        case .sourceChanged: return ViewerText.text("quote.changed", "The document has changed since this was selected — check it before reusing it")
        case .notFound: return ViewerText.text("quote.notFound", "These words are no longer at the selected place — check before reusing")
        case .cannotCheck: return ViewerText.text("quote.cannotCheck", "Selected on your Mac — check it there")
        }
    }
    static func icon(_ s: QuoteStatus) -> String {
        switch s {
        case .verified: return "checkmark.seal"
        case .unverifiedNote: return "pencil"
        case .sourceChanged, .notFound: return "exclamationmark.triangle"
        case .cannotCheck: return "desktopcomputer"
        }
    }
    static func color(_ s: QuoteStatus) -> Color {
        switch s {
        case .verified: return .green
        case .sourceChanged, .notFound: return .orange
        default: return .secondary
        }
    }
}

/// C06 — find the words in this revision and choose WHICH occurrence is meant; only then is it saved as a quote.
struct PassagePicker: View {
    let library: SyncLibrary
    let doc: SyncReplay.Document
    @Environment(\.dismiss) private var dismiss
    @State private var words = ""
    @State private var found: [QuoteOccurrence] = []
    @State private var chosen: QuoteOccurrence?
    @State private var note = ""
    @State private var problem: String?
    @State private var pages: (pages: [String], paged: Bool)?
    private let sequencer = CompanionQuerySequencer()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(ViewerText.text("quote.find", "Words to find in this document"), text: $words, axis: .vertical)
                    if pages == nil { Text(ViewerText.text("quote.noText", "This document has no text to select here (a picture or a scan without text). Add a note instead.")).font(.caption) }
                }
                if !found.isEmpty {
                    Section(ViewerText.format("quote.occurrences", "Found %1$@ time(s) — choose the one you mean", String(found.count))) {
                        ForEach(found) { o in
                            Button {
                                chosen = o
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    if let p = o.page { Text(ViewerText.format("quote.page", "Page %1$@", String(p))).font(.caption2).foregroundStyle(.secondary) }
                                    (Text(verbatim: "…" + o.before) + Text(o.match).bold() + Text(o.after + "…")).font(.callout)
                                }
                            }
                            .foregroundStyle(.primary)
                            .listRowBackground(chosen == o ? Color.accentColor.opacity(0.15) : nil)
                            .accessibilityAddTraits(chosen == o ? .isSelected : [])
                        }
                    }
                } else if words.count >= 3, pages != nil {
                    Text(ViewerText.text("quote.none", "These exact words are not in this version of the document. Check the wording, or save your text as a note.")).foregroundStyle(.orange)
                }
                if chosen != nil {
                    Section { TextField(ViewerText.text("quote.yourNote", "Your note (optional)"), text: $note) }
                }
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            .navigationTitle(ViewerText.text("quote.title", "Select a passage"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("quote.save", "Save quote")) {
                        guard let o = chosen, let sha = doc.blobSHA else { return }
                        Task {
                            let r = await library.cite(doc, anchor: QuoteFinder.anchor(o, sourceSHA256: sha), note: note)
                            switch r {
                            case .keptOnDevice(_, _, let f): problem = SyncLibrary.describe(f)
                            case .notSaved(_, let f): problem = SyncLibrary.describeNotSaved(f)
                            default: dismiss()
                            }
                        }
                    }
                    .disabled(chosen == nil)
                }
            }
        }
        .task {
            let data = try? library.data(of: doc)
            pages = await Task.detached { data.flatMap { SyncLibrary.pages(of: $0) } }.value
        }
        .onChange(of: words) { _, w in
            chosen = nil
            let generation = sequencer.begin()
            guard let p = pages else { return }
            Task {
                let r = await Task.detached { QuoteFinder.occurrences(of: w, in: p.pages, paged: p.paged) }.value
                if sequencer.isCurrent(generation) { found = r }
            }
        }
    }
}

// MARK: - Notes (C01, C08)

struct NoteEditor: View {
    @Environment(\.scenePhase) private var phase
    let library: SyncLibrary
    let note: SyncFileOp?
    let draft: CompanionDraft?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var text = ""
    @State private var loaded = false
    @State private var unreadable: CompanionFailure?
    @State private var current: CompanionDraft?
    @State private var saving = false
    @State private var failure: CompanionFailure?
    /// P0-01 — the text is neither in the folder nor kept on this device: leaving would lose it.
    @State private var notKept = false
    @State private var confirmLeave = false
    /// P0-02 — the archive this editor was opened in (its draft belongs to it, whatever opens later).
    @State private var archiveID: String?
    /// P0-04 — the versions shown when the choice was offered (frozen), and what happened to the last choice.
    @State private var frozen: [SyncFileOp]?
    @State private var resolving = false
    @State private var conflictProblem: String?

    private var conflict: [SyncFileOp]? { note.flatMap { library.replay.noteConflicts[$0.name] } }

    var body: some View {
        NavigationStack {
            Form {
                if let unreadable {
                    Section {
                        Label(ViewerText.text("note.unreadable", "This note could not be read, so it is not opened for editing — nothing will be overwritten."), systemImage: "lock.trianglebadge.exclamationmark")
                        Text(SyncLibrary.describe(unreadable)).font(.caption)
                        Button(ViewerText.text("draft.retry", "Retry")) { load() }
                    }
                } else {
                    if let conflict { conflictSection(conflict) }
                    if note == nil && draft?.noteName == nil {
                        TextField(ViewerText.text("note.titleField", "Title"), text: $name)
                    }
                    TextEditor(text: $text).frame(minHeight: 300).font(.body.monospaced())
                        .accessibilityLabel(ViewerText.text("note.text", "Note text"))
                    if let failure {
                        Section {
                            Label(notKept ? SyncLibrary.describeNotSaved(failure) : SyncLibrary.describe(failure), systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                            Button(ViewerText.text("draft.retry", "Retry")) { Task { await save() } }
                        }
                    }
                }
            }
            .navigationTitle(note.map { ($0.name as NSString).deletingPathExtension } ?? draft?.title ?? ViewerText.text("note.new", "New note"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("note.save", "Save")) { Task { await save() } }
                        .disabled(unreadable != nil || saving || (note == nil && draft?.noteName == nil && name.trimmingCharacters(in: .whitespaces).isEmpty))
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(ViewerText.text("common.close", "Close")) { if notKept { confirmLeave = true } else { dismiss() } }
                }
            }
            .confirmationDialog(ViewerText.text("note.leave.title", "Leave without saving?"), isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(ViewerText.text("note.leave.confirm", "Leave and lose this text"), role: .destructive) { dismiss() }
            } message: {
                Text(ViewerText.text("note.leave.message", "This text is not in the sync folder and could not be kept on this device."))
            }
        }
        .interactiveDismissDisabled(notKept)
        .task { if !loaded { loaded = true; load() } }
        .onChange(of: text) { _, _ in keep() }
        .onChange(of: name) { _, _ in keep() }
        .onChange(of: phase) { _, p in if p != .active { keep() } }
    }

    private func load() {
        if archiveID == nil { archiveID = draft?.archiveID ?? library.store?.info.storeID }
        frozen = conflict
        if let draft {
            current = draft; text = draft.text; name = draft.title; unreadable = nil
            return
        }
        guard let note else { return }
        switch library.noteText(note) {
        case .success(let t): text = t; unreadable = nil
        case .failure(let f): unreadable = f
        }
    }

    /// C01 — every change is kept as a protected draft on this device (only once the person has typed something).
    private func keep() {
        guard loaded, unreadable == nil else { return }
        var d = current ?? CompanionDraft.note(title: note?.name ?? name, text: text, editing: note?.name ?? draft?.noteName, base: note?.sha256 ?? draft?.baseSHA256)
        if current == nil, note != nil, case .success(let original) = library.noteText(note!), original == text { return }
        d.text = text
        if note == nil && d.noteName == nil { d.title = name }
        d.archiveID = archiveID
        current = d
        notKept = !library.keepDraft(d)
        if notKept { failure = .other(ViewerText.text("note.notKept", "this device could not keep a copy")) }
    }

    private func save() async {
        saving = true; defer { saving = false }
        var d = current ?? CompanionDraft.note(title: note?.name ?? name, text: text, editing: note?.name, base: note?.sha256)
        d.archiveID = archiveID
        switch await library.saveNote(d) {
        case .written, .unchanged: failure = nil; notKept = false; dismiss()
        case .keptOnDevice(_, _, let f): failure = f; notKept = false; current = d
        case .notSaved(_, let f): failure = f; notKept = true; current = d
        case .incompleteScan: break
        }
    }

    /// P0-04 — the versions are frozen when shown; a version that cannot be read says so (never empty text) and blocks
    /// both choices; the result of a choice is checked, and the editor reloads only after it was written.
    @ViewBuilder private func conflictSection(_ live: [SyncFileOp]) -> some View {
        let versions = frozen ?? live
        let texts = versions.map { library.noteText($0) }
        let allReadable = texts.allSatisfy { if case .success = $0 { return true }; return false }
        Section {
            Text(ViewerText.text("note.conflict", "This note was edited on two devices at the same time. Both versions are kept. Choose which to keep, or keep both as separate notes.")).font(.callout)
            ForEach(Array(zip(versions, texts)), id: \.0) { v, t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(library.store?.devices().first { $0.id == v.device }?.name ?? v.device).font(.caption.bold())
                    switch t {
                    case .success(let body): Text(body).font(.caption).lineLimit(6)
                    case .failure(let f):
                        Label(ViewerText.format("note.version.unavailable", "This version cannot be read on this device (%1$@). Nothing can be resolved until it can.", SyncLibrary.describe(f)), systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    HStack {
                        Button(ViewerText.text("note.keepOnlyThis", "Keep only this version")) { Task { await choose(v, in: versions, both: false) } }
                        Button(ViewerText.text("note.keepBothSeparate", "Keep both as separate notes")) { Task { await choose(v, in: versions, both: true) } }
                    }
                    .buttonStyle(.bordered)
                    .disabled(!allReadable || resolving)
                }
            }
            if let conflictProblem {
                Label(conflictProblem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                Button(ViewerText.text("draft.retry", "Retry")) { self.conflictProblem = nil; frozen = conflict }
            }
        } header: { Text(ViewerText.text("note.conflict.header", "Two versions")) }
    }

    private func choose(_ v: SyncFileOp, in versions: [SyncFileOp], both: Bool) async {
        resolving = true; defer { resolving = false }
        switch await library.resolveConflict(v.name, versions: versions, keep: v, keepBoth: both) {
        case .resolved: conflictProblem = nil; frozen = nil; load()
        case .versionUnavailable:
            conflictProblem = ViewerText.text("note.conflict.unavailable", "One version could not be read, so nothing was changed. Both versions are still kept. Try again when the folder is reachable.")
        case .versionsChanged:
            conflictProblem = ViewerText.text("note.conflict.changed", "Another edit arrived. Nothing was changed; look at the versions again and choose.")
        case .notWritten(let f): conflictProblem = SyncLibrary.describe(f)
        }
    }
}

/// VisionKit's document camera: the pages come back as images. A failure is reported (never a silent close).
struct DocumentScanner: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void
    let onFailure: (Error) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan, onFailure: onFailure) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onScan: ([UIImage]) -> Void
        let onFailure: (Error) -> Void
        init(onScan: @escaping ([UIImage]) -> Void, onFailure: @escaping (Error) -> Void) { self.onScan = onScan; self.onFailure = onFailure }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            // The pages are handed over (and kept on the device) before the camera is dismissed.
            onScan((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
            controller.dismiss(animated: true)
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { controller.dismiss(animated: true) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFailure(error)
            controller.dismiss(animated: true)
        }
    }
}

/// P0-01 — one camera page to scan again.
struct ReplacePage: Identifiable {
    let draft: CompanionDraft
    let ordinal: Int
    var id: String { "\(draft.id.uuidString)-\(ordinal)" }
}

/// P0-01 — the words for a scan's state. A partial scan is never described as saved.
enum ScanWords {
    static func status(_ c: ScanCompleteness, kept: Int) -> String {
        switch c {
        case .complete: return ViewerText.format("draft.pages", "%1$@ page(s) kept on this device", String(kept))
        case .incomplete(let saved, let expected, let missing):
            return ViewerText.format("scan.partial", "%1$@ of %2$@ pages saved. Page %3$@ needs attention.", String(saved), String(expected),
                                     missing.map(String.init).joined(separator: ", "))
        case .cancelled: return ViewerText.text("scan.none", "No pages were received from the camera.")
        case .legacyNeedsReview:
            return ViewerText.format("scan.legacy", "%1$@ page(s) kept by an earlier version, without the camera's page count. Check them before saving.", String(kept))
        }
    }

    static func notice(_ c: ScanCompleteness, stored: Bool) -> String {
        guard stored else {
            return ViewerText.text("scan.notStored", "The pages could not be stored on this device, so they cannot be recovered. Free some space and scan again.")
        }
        switch c {
        case .incomplete:
            return status(c, kept: 0) + " " + ViewerText.text("scan.partial.next", "The good pages are kept. Retry, scan the missing page again, or discard the scan. Pages the camera never handed over cannot be recovered.")
        default: return status(c, kept: 0)
        }
    }
}

/// P0-02 — a draft kept before archives were kept apart: recovered into this archive only on a confirmed choice.
struct LegacyDraftRow: View {
    let library: SyncLibrary
    let draft: CompanionDraft
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(draft.title.isEmpty ? ViewerText.text("draft.untitled", "Untitled note") : draft.title, systemImage: "tray.and.arrow.down")
            Text(ViewerText.text("draft.legacy", "Kept by an earlier version, before work was kept per archive. It is not known which archive it came from.")).font(.caption)
            Button(ViewerText.text("draft.legacy.recover", "Recover into this archive…")) { confirm = true }.buttonStyle(.bordered)
        }
        .confirmationDialog(ViewerText.text("draft.legacy.title", "Recover into this archive?"), isPresented: $confirm, titleVisibility: .visible) {
            Button(ViewerText.format("draft.legacy.confirm", "Recover into “%1$@”", library.folderName ?? "")) { _ = library.recoverLegacyDraft(draft.id) }
        } message: {
            Text(ViewerText.text("draft.legacy.message", "Only do this if this work belongs to this archive. It will then be saved into this archive's folder."))
        }
    }
}
