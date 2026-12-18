//
//  ContentView.swift
//  KalsmritikoshViewer
//
//  W4-6 — the read-only iPhone/iPad companion. Open a `.kalsnapshot` folder exported
//  from the Mac (Settings ▸ Your data ▸ Export signed snapshot…, copied over with Finder,
//  AirDrop or the Files app). It is checked first; only a verified snapshot opens. Then
//  browse documents, search passages, and open any passage's original file from the
//  snapshot. Nothing is synced and nothing goes online; the snapshot is never changed.
//
//  iOS gap analysis 2026-12-13: C02 (version-2 packages decrypt originals only into a preview; version 1 opens with a
//  warning), C03 (the package says whether it is a case package or a personal archive), C04 (unique preview files,
//  removed after; Close Snapshot), C05 (pages with totals, coverage, failed vs zero vs partial, the last good results
//  kept and marked), C07 (who signed it: recognised, unknown or changed key — before the passphrase), C09 (searches off
//  the main actor; only the newest fills the list).
//

import SwiftUI
import UniformTypeIdentifiers
import QuickLook

@MainActor
@Observable
final class ViewerModel {
    var ledger: SnapshotLedger?
    var verdict: SnapshotVerdict?
    var documents: CompanionPage<SnapshotDocument>?
    var documentsProblem: String?
    var opening = false
    /// Set once the snapshot verifies and its sender is accepted: its ledger waits for the passphrase.
    var awaitingPassphrase = false
    var passphraseProblem: String?
    /// C07 — the sender check shown before anything is opened.
    var senderCheck: CompanionSenderTrust?
    var senders = ViewerModel.loadSenders()
    let previews = CompanionPreviewStore.standard()
    private var scoped: URL?
    private var verified: (folder: URL, entries: [SnapshotVerifier.Entry])?

    static let sendersKey = "kalsmritikosh.viewer.senders"

    func open(_ folder: URL) async {
        close()
        opening = true
        defer { opening = false }
        let access = folder.startAccessingSecurityScopedResource()
        if access { scoped = folder }
        let (verdict, entries) = await Task.detached { SnapshotVerifier.verify(folder) }.value
        self.verdict = verdict
        guard case .verified(_, _, let fingerprint, let sender) = verdict else { return }
        verified = (folder, entries)
        let trust = senders.trust(fingerprint: fingerprint, claimedName: sender)
        if trust.isRecognised { awaitingPassphrase = true } else { senderCheck = trust }
    }

    /// C07 — the person confirmed the sender (compared, or chose to trust): remember it, then ask for the passphrase.
    func acceptSender(name: String, fingerprint: String, how: CompanionSender.How) {
        senders.enrol(name: name, fingerprint: fingerprint, how: how)
        Self.saveSenders(senders)
        senderCheck = nil
        awaitingPassphrase = true
    }

    /// Open this once without remembering the sender (the screen keeps saying it is not recognised).
    func openOnce() { senderCheck = nil; awaitingPassphrase = true }

    func unlock(_ passphrase: String) async {
        guard let v = verified else { return }
        opening = true
        defer { opening = false }
        do {
            let l = try await Task.detached { try SnapshotLedger(folder: v.folder, entries: v.entries, passphrase: passphrase) }.value
            ledger = l
            awaitingPassphrase = false
            passphraseProblem = nil
            await loadMore(reset: true)
        } catch {
            passphraseProblem = error.localizedDescription
            awaitingPassphrase = true
        }
    }

    /// C05 — the next page of documents (stable order, with the total); a failure is shown, never an empty list.
    func loadMore(reset: Bool = false) async {
        guard let l = ledger else { return }
        let offset = reset ? 0 : (documents?.nextOffset ?? 0)
        do {
            let page = try await Task.detached { try l.documents(offset: offset, limit: 200) }.value
            if reset || documents == nil { documents = page } else {
                documents = CompanionPage(items: (documents?.items ?? []) + page.items, offset: 0, total: page.total)
            }
            documentsProblem = nil
        } catch {
            documentsProblem = error.localizedDescription
        }
    }

    var isVerified: Bool { verdict?.isVerified ?? false }
    var recognisedSender: CompanionSender? {
        guard case .verified(_, _, let fp, let name) = verdict, case .recognised(let s) = senders.trust(fingerprint: fp, claimedName: name) else { return nil }
        return s
    }

    /// C04 — Close Snapshot: forget the ledger, the folder access and every preview file.
    func close() {
        ledger = nil; documents = nil; verified = nil; verdict = nil; senderCheck = nil
        awaitingPassphrase = false; passphraseProblem = nil; documentsProblem = nil
        previews.removeAll()
        scoped?.stopAccessingSecurityScopedResource(); scoped = nil
    }

    static func loadSenders() -> CompanionSenderBook {
        UserDefaults.standard.data(forKey: sendersKey).flatMap { try? JSONDecoder().decode(CompanionSenderBook.self, from: $0) } ?? CompanionSenderBook()
    }
    static func saveSenders(_ b: CompanionSenderBook) {
        if let d = try? JSONEncoder().encode(b) { UserDefaults.standard.set(d, forKey: sendersKey) }
    }
}

struct ContentView: View {
    @Environment(PrivacyGuard.self) private var privacy
    @State private var model: ViewerModel
    @State private var importing = false
    @State private var selection: SnapshotDocument?
    @State private var query = ""
    @State private var outcome: CompanionSearchOutcome<SnapshotPassage>?
    @State private var lastGood: (query: String, page: CompanionPage<SnapshotPassage>)?
    @State private var searching = false
    @State private var focusPassage: String?
    @State private var passphrase = ""
    private let sequencer = CompanionQuerySequencer()
    /// Pushed from the More tab (UI review 2026-12-18 I2): the list and the document are pushed in that stack instead of
    /// a split view of its own (which put a second navigation bar under the More bar).
    private let embedded: Bool

    /// `model` — the More tab keeps the open snapshot while the person goes back to its list; the tab keeps its own.
    init(embedded: Bool = false, model: ViewerModel? = nil) {
        self.embedded = embedded
        _model = State(initialValue: model ?? ViewerModel())
    }

    var body: some View {
        Group {
            if embedded {
                sidebarWithToolbar
                    .navigationDestination(for: SnapshotDocument.self) { documentDetail($0) }
                    .navigationDestination(item: $selection) { documentDetail($0) }
            } else {
                NavigationSplitView {
                    sidebarWithToolbar
                } detail: {
                    if let doc = selection {
                        documentDetail(doc)
                    } else {
                        ContentUnavailableView(ViewerText.text("snapshot.noDoc", "No document selected"), systemImage: "doc.text",
                                               description: Text(model.ledger == nil
                                                                 ? ViewerText.text("snapshot.noDoc.open", "Open a signed snapshot exported from Investigations Made Easy on your Mac.")
                                                                 : ViewerText.text("snapshot.noDoc.choose", "Choose a document or search.")))
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { Task { sequencer.cancelAll(); await model.open(url); selection = nil; outcome = nil; lastGood = nil } }
        }
        .overlay {
            if model.opening {
                ProgressView(ViewerText.text("snapshot.checking", "Checking the snapshot…")).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .sheet(item: Binding(get: { model.senderCheck.map(SenderCheckItem.init) }, set: { if $0 == nil && model.senderCheck != nil { model.close() } })) { item in
            SenderCheckSheet(trust: item.trust, model: model)
        }
        .alert(ViewerText.text("snapshot.passphrase.title", "Snapshot passphrase"), isPresented: Binding(get: { model.awaitingPassphrase }, set: { if !$0 { model.awaitingPassphrase = false } })) {
            SecureField(ViewerText.text("snapshot.passphrase", "Passphrase"), text: $passphrase)
            Button(ViewerText.text("archive.open", "Open")) { let p = passphrase; passphrase = ""; Task { await model.unlock(p) } }
            Button(ViewerText.text("common.cancel", "Cancel"), role: .cancel) { passphrase = ""; model.close() }
        } message: {
            Text(model.passphraseProblem ?? ViewerText.text("snapshot.passphrase.message", "Enter the passphrase set when this snapshot was exported on the Mac."))
        }
        .onChange(of: query) { _, q in search(q, offset: 0) }
        .onChange(of: privacy.epoch) { _, _ in model.previews.removeAll() }
        .onChange(of: model.ledger != nil) { _, open in privacy.snapshotOpen = open }   // P0-03
        .onAppear { privacy.snapshotOpen = model.ledger != nil }
    }

    /// C09 — off the main actor; superseded queries are dropped. C05 — a failure keeps the last good results, marked.
    private func search(_ q: String, offset: Int) {
        let generation = sequencer.begin()
        guard let ledger = model.ledger, !q.trimmingCharacters(in: .whitespaces).isEmpty else { outcome = nil; searching = false; return }
        searching = true
        let previous = offset > 0 ? outcome?.page : nil
        Task {
            let r = await Task.detached { ledger.searchOutcome(q, offset: offset, limit: 200) }.value
            guard sequencer.isCurrent(generation) else { return }
            searching = false
            switch r {
            case .failed(let m, _):
                outcome = .failed(m, earlier: lastGood?.page)
            case .results(let p, let c), .partial(let p, let c):
                let merged = previous.map { CompanionPage(items: $0.items + p.items, offset: 0, total: p.total) } ?? p
                outcome = c.isComplete ? .results(merged, c) : .partial(merged, c)
                lastGood = (q, merged)
            default:
                outcome = r
            }
        }
    }

    @ViewBuilder private func documentDetail(_ doc: SnapshotDocument) -> some View {
        if let ledger = model.ledger {
            DocumentView(document: doc, ledger: ledger, previews: model.previews, focus: focusPassage)
        } else {
            ContentUnavailableView(ViewerText.text("snapshot.noDoc", "No document selected"), systemImage: "doc.text",
                                   description: Text(ViewerText.text("snapshot.noDoc.open", "Open a signed snapshot exported from Investigations Made Easy on your Mac.")))
        }
    }

    private var sidebarWithToolbar: some View {
        sidebar
            .navigationTitle(ViewerText.text("snapshot.title", "Snapshot"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(ViewerText.text("snapshot.open", "Open Snapshot"), systemImage: "folder") { importing = true }
                }
                if model.verdict != nil {
                    ToolbarItem(placement: .secondaryAction) {
                        Button(ViewerText.text("snapshot.close", "Close Snapshot"), systemImage: "xmark.circle") {
                            sequencer.cancelAll(); model.close(); selection = nil; outcome = nil; lastGood = nil; query = ""
                        }
                    }
                }
            }
    }

    /// In the split view the list drives the detail by selection; pushed (More tab), a row is a link and a passage
    /// sets the pushed document.
    private var listSelection: Binding<SnapshotDocument?>? { embedded ? nil : $selection }

    @ViewBuilder private var sidebar: some View {
        List(selection: listSelection) {
            if let v = model.verdict { verdictSection(v) }
            if let l = model.ledger { packageSection(l) }
            if model.ledger != nil {
                if !query.isEmpty { searchSection } else { documentsSection }
            }
        }
        .searchable(text: $query, prompt: ViewerText.text("snapshot.search", "Search passages"))
        .overlay {
            // UI review 2026-12-18 I1: nothing open is said, not shown as a blank list.
            if model.ledger == nil, model.verdict == nil, !model.opening {
                ContentUnavailableView {
                    Label(ViewerText.text("snapshot.empty.title", "No snapshot open"), systemImage: "archivebox")
                } description: {
                    Text(ViewerText.text("snapshot.noDoc.open", "Open a signed snapshot exported from Investigations Made Easy on your Mac."))
                } actions: {
                    Button(ViewerText.text("snapshot.open", "Open Snapshot")) { importing = true }
                }
            }
        }
    }

    @ViewBuilder private func verdictSection(_ v: SnapshotVerdict) -> some View {
        Section {
            Label(SnapshotWords.verdict(v), systemImage: v.isVerified ? "checkmark.seal" : "exclamationmark.triangle")
                .font(.footnote).foregroundStyle(v.isVerified ? Color.green : Color.red)
            if v.isVerified {
                if let s = model.recognisedSender {
                    Label(ViewerText.format("sender.recognised.line", "From %1$@ (a sender you confirmed)", s.name), systemImage: "person.badge.shield.checkmark").font(.footnote)
                } else {
                    Label(ViewerText.text("sender.unrecognised.line", "Sender not confirmed: the signature is valid, but nothing says whose key it is."), systemImage: "person.crop.circle.badge.questionmark")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }
        }
    }

    @ViewBuilder private func packageSection(_ l: SnapshotLedger) -> some View {
        Section {
            if l.isLegacy {
                Label(ViewerText.text("snapshot.legacy", "Made by an earlier version: if it includes original files, they and their names are stored unencrypted in the folder — anyone with the folder can read them without the passphrase. Ask the sender for a new export."), systemImage: "exclamationmark.shield")
                    .font(.footnote).foregroundStyle(.orange)
            } else if l.package?.kind == .casePackage {
                Label(ViewerText.text("snapshot.case", "A case package: only the documents of one case that the sender chose to give you."), systemImage: "briefcase").font(.footnote)
            } else {
                Label(ViewerText.text("snapshot.personal", "A personal archive: everything in the sender's library."), systemImage: "books.vertical").font(.footnote)
            }
        }
    }

    @ViewBuilder private var documentsSection: some View {
        Section(ViewerText.format("snapshot.documents", "Documents (%1$@)", String(model.documents?.total ?? 0))) {
            if let p = model.documentsProblem { Label(p, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.caption) }
            ForEach(model.documents?.items ?? []) { d in
                NavigationLink(value: d) {
                    HStack {
                        Text(d.title).lineLimit(3)
                        if d.privileged {
                            Image(systemName: "lock.fill").foregroundStyle(.orange).accessibilityLabel(ViewerText.text("snapshot.privileged", "Privileged"))
                        }
                    }
                }
            }
            if let d = model.documents, d.nextOffset != nil {
                Button(ViewerText.format("snapshot.more", "Show more (%1$@ of %2$@ shown)", String(d.items.count), String(d.total))) { Task { await model.loadMore() } }
            }
        }
    }

    @ViewBuilder private var searchSection: some View {
        if searching && outcome == nil { Section { ProgressView() } }
        switch outcome {
        case .zero(let c)?:
            Section { Label(SnapshotWords.zero(c), systemImage: "checkmark.circle").font(.callout) }
        case .results(let p, let c)?, .partial(let p, let c)?:
            Section {
                Label(ViewerText.format("snapshot.passages.count", "%1$@ of %2$@ matching passages shown", String(p.items.count), String(p.total)), systemImage: "magnifyingglass").font(.callout)
                Text(SnapshotWords.coverage(c)).font(.caption).foregroundStyle(c.isComplete ? Color.secondary : Color.orange)
            }
            hitsSection(p, title: nil)
        case .failed(let m, let earlier)?:
            Section { Label(ViewerText.format("snapshot.search.failed", "The search failed: %1$@", m), systemImage: "xmark.octagon").foregroundStyle(.red).font(.callout) }
            if let earlier, let q = lastGood?.query {
                hitsSection(earlier, title: ViewerText.format("snapshot.search.earlier", "Earlier results for “%1$@” (not for this search)", q))
            }
        case .unavailable(let m)?:
            Section { Label(m, systemImage: "nosign") }
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder private func hitsSection(_ p: CompanionPage<SnapshotPassage>, title: String?) -> some View {
        Section(title ?? "") {
            ForEach(p.items) { hit in
                Button {
                    focusPassage = hit.id
                    selection = model.documents?.items.first { $0.id == hit.documentID } ?? (try? model.ledger?.document(id: hit.documentID)) ?? nil
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text((try? model.ledger?.document(id: hit.documentID))??.title ?? ViewerText.text("snapshot.document", "Document")).font(.caption.bold())
                        Text(hit.text).font(.caption).lineLimit(4)
                    }
                }
            }
            if title == nil, p.nextOffset != nil {
                Button(ViewerText.text("snapshot.more.passages", "Show more passages")) { search(query, offset: p.items.count) }
            }
        }
    }
}

private struct SenderCheckItem: Identifiable {
    let trust: CompanionSenderTrust
    var id: String {
        switch trust {
        case .recognised(let s): return s.fingerprint
        case .unknown(let fp, _), .changed(_, let fp, _): return fp
        }
    }
}

enum SnapshotWords {
    static func verdict(_ v: SnapshotVerdict) -> String {
        switch v {
        case .verified(let signer, let files, _, _): return ViewerText.format("verdict.valid", "Signature valid (key %1$@); all %2$@ files match.", signer, String(files))
        case .unsigned: return ViewerText.text("verdict.unsigned", "This snapshot is not signed, so it cannot be trusted and is not opened.")
        case .badSignature: return ViewerText.text("verdict.bad", "The signature does not match: the snapshot was changed after it was made. Not opened.")
        case .damaged(let why): return ViewerText.format("verdict.damaged", "The snapshot is damaged: %1$@. Not opened.", why)
        }
    }

    static func made(_ c: CompanionCoverage) -> String {
        guard let d = ISO8601DateFormatter().date(from: c.revision) else { return "" }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    static func zero(_ c: CompanionCoverage) -> String {
        ViewerText.format("snapshot.zero", "No passage matches in any of the %1$@ documents of this snapshot (made %2$@).", String(c.documentsTotal), made(c))
    }

    static func coverage(_ c: CompanionCoverage) -> String {
        c.isComplete
            ? ViewerText.format("snapshot.coverage.all", "Searched all %1$@ documents of this snapshot (made %2$@).", String(c.documentsTotal), made(c))
            : ViewerText.format("snapshot.coverage.part", "Searched %1$@ of %2$@ documents (made %3$@); %4$@ have no text to search.", String(c.documentsSearched), String(c.documentsTotal), made(c), String(c.documentsNotSearchable))
    }
}

/// C07 — who signed this package. Shown before the passphrase; cancelling never opens it.
struct SenderCheckSheet: View {
    let trust: CompanionSenderTrust
    let model: ViewerModel
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var name = ""

    private var fingerprint: String {
        switch trust {
        case .recognised(let s): return s.fingerprint
        case .unknown(let fp, _), .changed(_, let fp, _): return fp
        }
    }
    private var claimed: String? {
        switch trust {
        case .unknown(_, let n): return n
        case .changed(_, _, let n): return n
        case .recognised(let s): return s.name
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    switch trust {
                    case .changed(let previous, _, let n):
                        Label(ViewerText.format("sender.changed", "This snapshot says it is from %1$@, but it is signed with a different key from the one you confirmed for %2$@. It may be a new Mac or a replaced key — or someone else. Check with the sender before you rely on it.", n, previous.name), systemImage: "exclamationmark.shield")
                            .foregroundStyle(.orange)
                    default:
                        Label(ViewerText.text("sender.unknown", "The signature is valid, so the snapshot was not changed after it was signed. But this device has not seen this sender's key before, so it cannot say who signed it."), systemImage: "person.crop.circle.badge.questionmark")
                    }
                    if let claimed { LabeledContent(ViewerText.text("sender.claims", "Says it is from"), value: claimed) }
                }
                Section {
                    Text(CompanionPackage.grouped(fingerprint)).font(.body.monospaced()).textSelection(.enabled)
                        .accessibilityLabel(ViewerText.text("sender.fingerprint", "Key fingerprint"))
                } header: { Text(ViewerText.text("sender.fingerprint", "Key fingerprint")) }
                footer: { Text(ViewerText.text("sender.fingerprint.footer", "The sender's Mac shows this fingerprint when it exports. Ask them for it by phone or in person — not in the same message as the snapshot.")) }
                Section {
                    TextField(ViewerText.text("sender.compare", "Paste or type the fingerprint the sender gave you"), text: $typed, axis: .vertical)
                        .font(.body.monospaced()).autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !typed.isEmpty {
                        let ok = CompanionSenderBook.matches(typed: typed, fingerprint: fingerprint)
                        Label(ok ? ViewerText.text("sender.match", "The fingerprints match.") : ViewerText.text("sender.noMatch", "The fingerprints do not match. Do not open this snapshot."),
                              systemImage: ok ? "checkmark.seal" : "xmark.octagon").foregroundStyle(ok ? .green : .red)
                    }
                    TextField(ViewerText.text("sender.name", "Name for this sender"), text: $name)
                    Button(ViewerText.text("sender.trustCompared", "Fingerprints match — remember this sender")) {
                        model.acceptSender(name: name.isEmpty ? (claimed ?? "") : name, fingerprint: fingerprint, how: .compared); dismiss()
                    }
                    .disabled(!CompanionSenderBook.matches(typed: typed, fingerprint: fingerprint))
                }
                Section {
                    Button(ViewerText.text("sender.trustAnyway", "Remember this key without comparing")) {
                        model.acceptSender(name: name.isEmpty ? (claimed ?? "") : name, fingerprint: fingerprint, how: .trusted); dismiss()
                    }
                    Button(ViewerText.text("sender.once", "Open once without remembering")) { model.openOnce(); dismiss() }
                    Button(ViewerText.text("sender.cancel", "Don't open"), role: .cancel) { model.close(); dismiss() }
                }
            }
            .navigationTitle(ViewerText.text("sender.title", "Who sent this?"))
            .onAppear { name = claimed ?? "" }
        }
        .interactiveDismissDisabled()
    }
}

struct DocumentView: View {
    @Environment(PrivacyGuard.self) private var privacy
    let document: SnapshotDocument
    let ledger: SnapshotLedger
    let previews: CompanionPreviewStore
    let focus: String?
    @State private var passages: [SnapshotPassage] = []
    @State private var problem: String?
    @State private var preview: URL?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    LabeledContent(ViewerText.text("doc.type", "Type"), value: document.sourceType)
                    if document.privileged {
                        Label(ViewerText.text("doc.privileged", "Marked privileged on the Mac"), systemImage: "lock.fill").foregroundStyle(.orange)
                    }
                    if ledger.original(fileID: document.fileID) != nil {
                        Button(ViewerText.text("doc.openOriginal", "Open original"), systemImage: "doc.viewfinder") { openOriginal() }
                    } else {
                        Text(ViewerText.text("doc.noOriginal", "The original file is not in this snapshot (it was exported without originals)."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
                }
                Section(ViewerText.format("doc.passages", "Passages (%1$@)", String(passages.count))) {
                    ForEach(passages) { p in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.page.map { ViewerText.format("doc.passage.page", "Passage %1$@ · page %2$@", String(p.ordinal + 1), String($0)) }
                                 ?? ViewerText.format("doc.passage", "Passage %1$@", String(p.ordinal + 1)))
                                .font(.caption2).foregroundStyle(.secondary)
                            Text(p.text).font(.callout).textSelection(.enabled)
                        }
                        .id(p.id)
                        .listRowBackground(p.id == focus ? Color.accentColor.opacity(0.12) : nil)
                    }
                }
            }
            .navigationTitle(document.title)
            .quickLookPreview($preview)
            .onChange(of: preview) { old, new in if new == nil, let old { previews.remove(old) } }
            .onChange(of: privacy.epoch) { _, _ in preview = nil }
            .onDisappear { if let p = preview { previews.remove(p) } }
            .task(id: document.id) {
                let l = ledger, id = document.id
                do {
                    passages = try await Task.detached { try l.passages(of: id) }.value
                    problem = nil
                } catch { problem = error.localizedDescription }
                if let focus { proxy.scrollTo(focus, anchor: .center) }
            }
        }
    }

    /// C02/C04 — decrypted (or copied) into a unique protected preview file only now; removed when the preview closes.
    private func openOriginal() {
        let l = ledger, id = document.fileID, store = previews
        Task {
            do { preview = try await Task.detached { try l.previewOriginal(fileID: id, store: store) }.value; problem = nil }
            catch { problem = error.localizedDescription }
        }
    }
}
