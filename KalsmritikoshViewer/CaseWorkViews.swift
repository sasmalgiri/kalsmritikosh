//
//  CaseWorkViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S3–S5 on the iPhone and iPad — inside a case: the question, the current
//  position, the missing proof and one precise next action first (S4), then search with passage links and the coverage
//  record (S3), findings, contradictions and lines of enquiry, requests, chronology, people, roles, work-product states
//  and closure (S5, inv pilot). On iPhone a list with a small local map; on iPad a larger map. Every action opens the
//  exact record (deep link by case, record, revision) and comes back to where the person was.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI
import Speech
import UniformTypeIdentifiers

// MARK: - Above the fold

/// S4 — the question, position, missing proof and ONE next action that opens the precise record.
struct CaseBoardSection: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let board: CaseBoard?

    var body: some View {
        Section {
            if let b = board {
                Text(b.question).font(.title3.bold()).accessibilityIdentifier("case.question")
                Text(b.position).font(.callout).foregroundStyle(.secondary)
                if let link = b.next.links.first {
                    NavigationLink { CaseLinkView(workspace: workspace, link: link) } label: { nextLabel(b.next) }
                        .accessibilityIdentifier("case.nextAction")
                } else {
                    nextLabel(b.next)
                }
                if let order = b.next.orderReason { Text(order).font(.caption).foregroundStyle(.secondary) }
                ForEach(b.missingProof.prefix(4), id: \.self) { Label($0, systemImage: "questionmark.circle").font(.caption) }
                if b.missingProof.count > 4 {
                    Text(ViewerText.format("board.missing.more", "and %1$@ more", String(b.missingProof.count - 4))).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                ProgressView()
            }
        }
    }

    private func nextLabel(_ n: CaseNextAction) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(n.headline, systemImage: "arrow.forward.circle.fill").font(.headline)
            if !n.reason.isEmpty { Text(n.reason).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// The case's work, one row per area (list on iPhone; the map is larger on iPad).
struct CaseWorkSections: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let board: CaseBoard?
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        Section(ViewerText.text("work.header", "Work")) {
            NavigationLink { CaseSearchView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.search", "Search the case"), systemImage: "magnifyingglass")
            }
            NavigationLink { CaseCoverageView(workspace: workspace, caseID: standalone.id) } label: {
                Label(coverageLine, systemImage: "doc.text.magnifyingglass")
            }
            NavigationLink { CaseFindingsView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.format("work.findings", "Findings (%1$@)", String(board?.findings.count ?? 0)), systemImage: "checkmark.seal")
            }
            NavigationLink { CaseConflictsView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.format("work.conflicts", "Contradictions and enquiries (%1$@)", String(board?.conflicts.count ?? 0)), systemImage: "arrow.left.arrow.right")
            }
            NavigationLink { CaseRequestsView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.format("work.requests", "Requests (%1$@)", String(board?.requests.count ?? 0)), systemImage: "envelope")
            }
            NavigationLink { CaseChronologyView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.chronology", "Chronology"), systemImage: "calendar")
            }
            NavigationLink { CasePeopleView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.people", "People"), systemImage: "person.2")
            }
        }
        ProfessionalJobsSection(workspace: workspace, standalone: standalone)
        if let b = board, !b.map.nodes.isEmpty {
            Section(ViewerText.text("work.map", "Map")) {
                let focus = b.next.links.first?.recordID ?? b.map.nodes[0].id
                CaseMapView(map: b.map.local(around: focus, depth: size == .regular ? 2 : 1), height: size == .regular ? 320 : 180)
                NavigationLink(ViewerText.text("work.map.list", "The same as a list")) { CaseMapList(map: b.map) }
                ViewerSpatialMapLink(workspace: workspace, caseID: standalone.id, focus: focus)
            }
        }
        Section(ViewerText.text("work.manage", "Manage")) {
            NavigationLink { CaseMembersView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.members", "People and roles"), systemImage: "person.badge.key")
            }
            NavigationLink { CaseWorkProductsView(workspace: workspace, standalone: standalone) } label: {
                Label(ViewerText.text("work.products", "Work products"), systemImage: "list.bullet.clipboard")
            }
            NavigationLink { CaseClosureView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.closure", "Close or reopen"), systemImage: "lock.doc")
            }
            NavigationLink { CaseContinuityView(workspace: workspace, caseID: standalone.id) } label: {
                Label(ViewerText.text("work.devices", "Devices and copies"), systemImage: "ipad.and.iphone")
            }
        }
    }

    private var coverageLine: String {
        guard let c = board?.coverage else { return ViewerText.text("work.coverage", "What was read") }
        return ViewerText.format("work.coverage.counts", "Read %1$@ · partly %2$@ · not read %3$@ · outside scope %4$@",
                                 String(c.count(.read)), String(c.count(.partlyRead)), String(c.count(.inaccessible)), String(c.count(.outOfScope)))
    }
}

// MARK: - S3 search and coverage

enum CasePlaceWords {
    static func place(_ locator: CaseLocatorKind, part: Int, start: Double, end: Double, kind: EvidenceKind) -> String {
        switch locator {
        case .page:
            let page = kind == .scan || kind == .photo || start <= 1 ? part : Int(start)
            return ViewerText.format("place.page", "page %1$@", String(page))
        case .time: return ViewerText.format("place.time", "part %1$@, %2$@–%3$@", String(part), CaseStore.clock(start), CaseStore.clock(end))
        case .row: return ViewerText.format("place.row", "row %1$@", String(Int(start)))
        }
    }

    static func coverage(_ s: CaseCoverageStatus) -> String {
        switch s {
        case .read: return ViewerText.text("coverage.read", "read")
        case .partlyRead: return ViewerText.text("coverage.partly", "partly read")
        case .inaccessible: return ViewerText.text("coverage.inaccessible", "not read")
        case .outOfScope: return ViewerText.text("coverage.outOfScope", "outside the case's scope")
        }
    }

    static func reason(_ raw: String?) -> String? {
        guard let raw else { return nil }
        switch CaseReadReason(rawValue: raw) {
        case .readerUnavailable?: return ViewerText.text("reason.reader", "This device has no reader for it (video, or a reader that is not available).")
        case .languageUnavailable?: return ViewerText.text("reason.language", "This device cannot read the chosen evidence language.")
        case .languageNotChosen?: return ViewerText.text("reason.languageNotChosen", "Choose the evidence language first.")
        case .noTextFound?: return ViewerText.text("reason.noText", "No text was found.")
        case .notPermitted?: return ViewerText.text("reason.permission", "Speech recognition is not allowed. Settings ▸ Privacy & Security ▸ Speech Recognition.")
        case .unsupportedType?: return ViewerText.text("reason.type", "This kind of file cannot be read here.")
        case .failed?: return ViewerText.text("reason.failed", "Reading failed.")
        case .notYetRead?: return ViewerText.text("reason.notYet", "Not read yet.")
        case .lowConfidence?: return ViewerText.text("reason.lowConfidence", "Some lines were hard to read; check them against the page.")
        case .locked?: return ViewerText.text("reason.locked", "The PDF is locked with a password. Ask for an unlocked copy, or type what it says.")
        case .awaitingReview?: return ViewerText.text("reason.awaitingReview", "A transcription waits for your check against the source; it is not case text until you approve it.")
        case .needsMac?: return ViewerText.text("reason.needsMac", "A video is read on the Mac. On this device, type what it says with its time range.")
        case .picturesNotRead?: return ViewerText.text("reason.picturesNotRead", "The file's text was read. The pictures in it were listed but not read; look at them in the original, or type what they say.")
        case .readOnMac?: return ViewerText.text("reason.readOnMac", "This kind of file is read on the Mac. It is kept here; open it on the Mac to read it, or type what it says.")
        case .encodingGuessed?: return ViewerText.text("reason.encodingGuessed", "The file does not say how its letters are stored, so this was worked out. Check the rows with accents or other scripts against the original.")
        case .attachmentsNotRead?: return ViewerText.text("reason.attachmentsNotRead", "The message and its attached files were read here, except some files this device does not read; open those on the Mac, or type what they say.")
        case .formulaResultsNotSaved?: return ViewerText.text("reason.formulaResultsNotSaved", "The sheet was read, but some formula results are not saved in the file, so their values were not read; open it in a spreadsheet app to see them.")
        case nil: return raw
        }
    }
}

struct CaseSearchView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var words = ""
    @State private var result: CaseSearchResult?
    @State private var problem: String?
    @State private var recorded: String?

    var body: some View {
        List {
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
            if let r = result {
                // Limits come BEFORE a negative answer.
                if r.hits.isEmpty, !r.coverage.limits.isEmpty {
                    Section(ViewerText.text("search.limits", "Not searched (or not fully)")) {
                        ForEach(r.coverage.limits) { e in
                            Text(verbatim: "\(e.title) — \(CasePlaceWords.coverage(e.status))").font(.callout)
                        }
                    }
                }
                Section(answer(r)) {
                    ForEach(r.hits) { h in
                        NavigationLink { CasePassageView(workspace: workspace, hit: h) } label: { hitRow(h) }
                    }
                    Button(ViewerText.text("search.record", "Record this search in the case")) { Task { await record(r) } }
                    if let recorded { Text(recorded).font(.caption) }
                }
            } else {
                Section { Text(ViewerText.text("search.help", "Search the text read from this case's sources. Exact words; nothing leaves this device and no AI is used.")).font(.callout) }
            }
        }
        .navigationTitle(ViewerText.text("work.search", "Search the case"))
        .searchable(text: $words, prompt: ViewerText.text("search.prompt", "Words in the case"))
        .onSubmit(of: .search) { Task { await run() } }
    }

    private func answer(_ r: CaseSearchResult) -> String {
        switch r.answer {
        case .found(let n): return ViewerText.format("search.found", "%1$@ passage(s)", String(n))
        case .noneWithinLimits: return ViewerText.text("search.noneLimits", "Not found in what could be searched (see above)")
        case .confirmedNone: return ViewerText.text("search.none", "Not found; every source in the case was read")
        }
    }

    private func hitRow(_ h: CasePassageHit) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(h.title) · v\(h.version) · \(CasePlaceWords.place(h.locator, part: h.part, start: h.start, end: h.end, kind: h.kind))").font(.caption.bold())
            Text(h.text).font(.callout).lineLimit(3)
        }
    }

    private func record(_ r: CaseSearchResult) async {
        if let u = await workspace.store.recordSearch(r, in: caseID, as: workspace.actor).unavailable { recorded = CaseWords.reason(u.reason) }
        else { recorded = ViewerText.text("search.recorded", "Recorded in the case log with what it covered.") }
    }

    private func run() async {
        recorded = nil
        switch await workspace.store.findPassages(words, in: caseID, as: workspace.actor) {
        case .available(let r): result = r; problem = nil
            _ = await workspace.store.setWorkspaceValue(words, for: "lastSearch", in: caseID, as: workspace.actor)
        case .unavailable(let u): result = nil; problem = CaseWords.reason(u.reason)
        }
    }
}

/// One passage with its exact place, and what can be done with it.
struct CasePassageView: View {
    let workspace: CaseWorkspace
    let hit: CasePassageHit
    var body: some View {
        List {
            Section { Text(hit.text).textSelection(.enabled) }
            Section {
                LabeledContent(ViewerText.text("passage.source", "Source"), value: hit.title)
                LabeledContent(ViewerText.text("passage.version", "Version"), value: String(hit.version))
                LabeledContent(ViewerText.text("passage.place", "Place"), value: CasePlaceWords.place(hit.locator, part: hit.part, start: hit.start, end: hit.end, kind: hit.kind))
                LabeledContent(ViewerText.text("passage.language", "Evidence language"), value: hit.language)
                LabeledContent(ViewerText.text("passage.read", "Read by"), value: CaseMethodWords.method(hit.method))
                Text(verbatim: "SHA-256 \(hit.partSHA)").font(.caption2.monospaced())
            }
            Section {
                NavigationLink(ViewerText.text("passage.openSource", "Open the source")) { EvidenceDetailView(workspace: workspace, evidenceID: hit.evidenceID) }
            }
        }
        .navigationTitle(hit.title)
    }
}

enum CaseMethodWords {
    static func method(_ m: String) -> String {
        switch m {
        case "ocr": return ViewerText.text("method.ocr", "text recognition on this device")
        case "speech": return ViewerText.text("method.speech", "speech recognition on this device")
        case "pdfText": return ViewerText.text("method.pdf", "the PDF's own text")
        case "plainText": return ViewerText.text("method.plain", "the file's own text")
        case "manual": return ViewerText.text("method.manual", "typed by a person")
        default: return m
        }
    }
}

struct CaseCoverageView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var coverage: CaseCoverage?

    var body: some View {
        List {
            if let c = coverage {
                Section { Text(ViewerText.format("coverage.revision", "Coverage record %1$@", String(c.indexRevision))).font(.caption) }
                ForEach(c.entries) { e in
                    NavigationLink { EvidenceDetailView(workspace: workspace, evidenceID: e.evidenceID) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(.callout)
                            Text(verbatim: "\(CasePlaceWords.coverage(e.status)) · \(e.partsRead)/\(e.partsTotal) · \(e.language)").font(.caption)
                            if let r = CasePlaceWords.reason(e.reason) { Text(r).font(.caption2).foregroundStyle(.secondary) }
                            if !e.awaitingReview.isEmpty {
                                Text(ViewerText.format("coverage.awaiting", "Waiting for a check: %1$@", e.awaitingReview.map(String.init).joined(separator: ", ")))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(ViewerText.text("work.coverage", "What was read"))
        .task { coverage = await workspace.store.coverage(of: caseID, as: workspace.actor).value }
    }
}

/// S3 on a source: evidence language, scope, read on this device, type a part (manual route), add or replace a page,
/// and hand it over to another person in the case.
struct EvidenceWorkSection: View {
    let workspace: CaseWorkspace
    let record: EvidenceRecord
    let onChange: () async -> Void
    @State private var language = ""
    @State private var manualPart = 1
    @State private var manualText = ""
    @State private var holder = ""
    @State private var members: [CaseMember] = []
    @State private var handTo = ""
    @State private var purpose = ""
    @State private var outOfScopeReason = ""
    @State private var importing = false
    @State private var replacePart: Int?
    @State private var message: String?
    @State private var reading = false
    // W1: the real page (or time range) of a typed transcription; drafts waiting for a person's check.
    @State private var manualPage = 1
    @State private var manualFrom = ""
    @State private var manualTo = ""
    @State private var revising: UUID?
    @State private var saving = false
    @State private var drafts: [CaseReadingDraft] = []
    @State private var approving: CaseReadingDraft?
    /// One operation per draft shown: a second tap or a retry after a failure sends the same request (one decision).
    @State private var operations: [UUID: UUID] = [:]
    // W7 (owner 2026-12-20): close a draft without text — no readable text, or a better copy requested.
    @State private var noTextFor: CaseReadingDraft?
    @State private var copyFor: CaseReadingDraft?
    @State private var copyText = ""
    @State private var copyRecipient = ""
    @State private var closedDrafts: [CaseReadingOutcome] = []
    @State private var closeOperations: [UUID: UUID] = [:]

    private var timed: Bool { record.kind == .audio || record.kind == .video }
    /// A scan or a photo has one page per part (the part IS the page); a file part may have many pages.
    private var pagedFile: Bool { record.kind == .file }

    var body: some View {
        Section(ViewerText.text("evidence.text", "Text and language")) {
            TextField(ViewerText.text("evidence.language", "Evidence language (e.g. en, de, hi, pt-BR)"), text: $language)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { Task { await setLanguage() } }
            Button(ViewerText.text("evidence.read", "Read on this device")) { Task { await read() } }.disabled(reading)
            Button(ViewerText.text("evidence.retry", "Read the unread pages again")) { Task { await retry() } }.disabled(reading)
            Text(ViewerText.text("evidence.read.note", "Text recognition and speech recognition run on this device; nothing is sent anywhere.")).font(.caption2)
            if record.kind == .video {
                Text(ViewerText.text("evidence.video.mac", "A video is read on the Mac (its sound and the text in its frames). On this device you can type what it says, with its time range.")).font(.caption2)
            }
            Stepper(record.kind == .scan || record.kind == .photo
                        ? ViewerText.format("evidence.manual.page", "Page %1$@", String(manualPart))
                        : ViewerText.format("evidence.manual.part", "Part %1$@", String(manualPart)),
                    value: $manualPart, in: 1...max(record.parts.count, 1))
            if pagedFile {
                Stepper(ViewerText.format("evidence.manual.pageInPart", "Page %1$@ of this part", String(manualPage)), value: $manualPage, in: 1...9_999)
            }
            if timed {
                TextField(ViewerText.text("evidence.manual.from", "From (m:ss)"), text: $manualFrom).keyboardType(.numbersAndPunctuation)
                TextField(ViewerText.text("evidence.manual.to", "To (m:ss)"), text: $manualTo).keyboardType(.numbersAndPunctuation)
            }
            // Typed exactly as the source shows it: no spelling correction, capitals or smart punctuation.
            TextField(ViewerText.text("evidence.manual", "Type what this part says (when it cannot be read)"), text: $manualText, axis: .vertical)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(revising == nil ? ViewerText.text("evidence.manual.saveDraft", "Save as a draft to check")
                                   : ViewerText.text("evidence.manual.saveCorrection", "Save the corrected draft")) { Task { await manual() } }
                .disabled(manualText.isEmpty || saving)
            Text(ViewerText.text("evidence.manual.note", "Typed text becomes case text only after you check it against the source and approve it.")).font(.caption2)
        }
        if !drafts.isEmpty {
            Section(ViewerText.text("evidence.drafts", "Waiting for your check")) {
                ForEach(drafts) { d in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "\(draftPlace(d)) · \(CaseMethodWords.method(d.method))").font(.caption)
                        Text(verbatim: d.text).font(.callout).textSelection(.enabled)
                        if !d.uncertain.isEmpty {
                            Text(ViewerText.format("evidence.drafts.unsure", "Unsure lines: %1$@", d.uncertain.map { String($0 + 1) }.joined(separator: ", ")))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        HStack {
                            Button(ViewerText.text("evidence.drafts.approve", "Approve…")) { approving = d }.buttonStyle(.bordered)
                            Button(ViewerText.text("evidence.drafts.correct", "Correct")) { correct(d) }.buttonStyle(.borderless)
                        }
                        HStack {
                            Button(ViewerText.text("evidence.drafts.noText", "No readable text…")) { noTextFor = d }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("evidence.drafts.noText")
                            Button(ViewerText.text("evidence.drafts.copy", "Request a better copy…")) {
                                copyText = ViewerText.format("evidence.drafts.copy.prefill", "Better copy of %1$@, %2$@ — the scan is unreadable",
                                                             record.title, draftPlace(d))
                                copyRecipient = ""
                                copyFor = d
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("evidence.drafts.copy")
                        }
                        .font(.callout)
                    }
                }
            }
            .confirmationDialog(ViewerText.text("evidence.drafts.confirm", "Approve this transcription?"),
                                isPresented: Binding(get: { approving != nil }, set: { if !$0 { approving = nil } }), titleVisibility: .visible,
                                presenting: approving) { d in
                Button(ViewerText.text("evidence.drafts.confirmButton", "I checked it against the source — approve")) { Task { await approve(d) } }
                Button(ViewerText.text("evidence.drafts.cancel", "Not yet"), role: .cancel) {}
            } message: { d in
                Text(verbatim: ViewerText.text("evidence.drafts.meaning", "Approval says this text matches the source. It says nothing about whether the document is true.")
                     + "\n\n" + draftPlace(d))
            }
            .confirmationDialog(ViewerText.text("evidence.drafts.noText.confirm", "No readable text on this page?"),
                                isPresented: Binding(get: { noTextFor != nil }, set: { if !$0 { noTextFor = nil } }), titleVisibility: .visible,
                                presenting: noTextFor) { d in
                Button(ViewerText.text("evidence.drafts.noText.confirmButton", "I checked the page — it has no readable text")) { Task { await noText(d) } }
                Button(ViewerText.text("evidence.drafts.cancel", "Not yet"), role: .cancel) {}
            } message: { d in
                Text(verbatim: ViewerText.text("evidence.drafts.noText.meaning", "No text is approved. The page stays unread in the case, marked as checked with no readable text.")
                     + "\n\n" + draftPlace(d))
            }
            .sheet(isPresented: Binding(get: { copyFor != nil }, set: { if !$0 { copyFor = nil } })) {
                if let d = copyFor { copyRequestSheet(d) }
            }
        }
        if !closedDrafts.isEmpty {
            Section(ViewerText.text("evidence.drafts.closed", "Checked without text")) {
                ForEach(closedDrafts) { o in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: o.kind == .noReadableText
                             ? ViewerText.text("evidence.drafts.closed.noText", "Checked: no readable text")
                             : ViewerText.text("evidence.drafts.closed.copy", "Better copy requested"))
                            .font(.callout.weight(.semibold))
                        Text(verbatim: ViewerText.format("evidence.drafts.closed.line", "Part %1$@ · %2$@ · %3$@", String(o.part), o.actor,
                                                         o.at.formatted(date: .abbreviated, time: .shortened)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        Section(ViewerText.text("evidence.version", "Pages and versions")) {
            Text(ViewerText.format("evidence.version.now", "Version %1$@ · %2$@ part(s)", String(record.version), String(record.parts.count))).font(.caption)
            Button(ViewerText.text("evidence.page.add", "Add a page at the end")) { replacePart = nil; importing = true }
            Stepper(ViewerText.format("evidence.page.replace", "Replace part %1$@", String(manualPart)), value: $manualPart, in: 1...max(record.parts.count, 1))
            Button(ViewerText.text("evidence.page.replaceChoose", "Choose the replacement…")) { replacePart = manualPart; importing = true }
            Text(ViewerText.text("evidence.page.note", "The earlier version stays. Only work that cites a changed page is marked for review.")).font(.caption2)
        }
        Section(ViewerText.text("evidence.scope", "Scope")) {
            TextField(ViewerText.text("evidence.scope.reason", "Why it is outside the case's scope"), text: $outOfScopeReason)
            Button(ViewerText.text("evidence.scope.out", "Mark as outside scope")) { Task { await scope(false) } }.disabled(outOfScopeReason.isEmpty)
            Button(ViewerText.text("evidence.scope.in", "Bring back into scope")) { Task { await scope(true) } }
        }
        Section(ViewerText.text("evidence.holder", "Who holds it")) {
            LabeledContent(ViewerText.text("evidence.holder.now", "Current holder"), value: holder)
            Picker(ViewerText.text("evidence.handTo", "Hand over to"), selection: $handTo) {
                Text(verbatim: "—").tag("")
                ForEach(Array(Set(members.map(\.name))).sorted(), id: \.self) { Text($0).tag($0) }
            }
            TextField(ViewerText.text("evidence.handPurpose", "Purpose of the handover"), text: $purpose)
            Button(ViewerText.text("evidence.handOver", "Record the handover")) { Task { await handOver() } }.disabled(handTo.isEmpty || purpose.isEmpty)
            if let message { Text(message).font(.callout) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image, .pdf, .plainText]) { r in Task { await revise(r) } }
        .task { await load() }
    }

    private var store: CaseStore { workspace.store }

    private func say<T>(_ o: CaseOutcome<T>, ok: String) async {
        if let u = o.unavailable { message = CaseWords.reason(u.reason) } else { message = ok; await onChange() }
    }

    private func load() async {
        if let caseID = record.context.caseID { members = await store.members(of: caseID, as: workspace.actor).value ?? [] }
        holder = await store.holders(of: record.id, as: workspace.actor).value?.current ?? record.collector
        drafts = await store.readingDrafts(of: record.id, as: workspace.actor).value ?? []
        closedDrafts = await store.readingOutcomes(of: record.id, as: workspace.actor).value ?? []
    }

    /// "Request a better copy": the request's description (prefilled) and whom it is asked of.
    private func copyRequestSheet(_ d: CaseReadingDraft) -> some View {
        NavigationStack {
            Form {
                Section {
                    TextField(ViewerText.text("evidence.drafts.copy.what", "What to ask for"), text: $copyText, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("evidence.drafts.copy.text")
                    TextField(ViewerText.text("evidence.drafts.copy.who", "Ask it of (person or office)"), text: $copyRecipient)
                        .accessibilityIdentifier("evidence.drafts.copy.recipient")
                } footer: {
                    Text(ViewerText.text("evidence.drafts.copy.note", "A request is added to the case's requests and this page is set aside until a better copy arrives. Nothing is sent by the app."))
                }
            }
            .navigationTitle(ViewerText.text("evidence.drafts.copy.title", "Request a better copy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ViewerText.text("evidence.drafts.cancel", "Not yet")) { copyFor = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("evidence.drafts.copy.create", "Create request")) { Task { await requestCopy(d) } }
                        .disabled(copyText.trimmingCharacters(in: .whitespaces).isEmpty || copyRecipient.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("evidence.drafts.copy.create")
                }
            }
        }
    }

    private func closeOperation(_ d: CaseReadingDraft) -> UUID {
        let op = closeOperations[d.id] ?? UUID()
        closeOperations[d.id] = op
        return op
    }

    private func noText(_ d: CaseReadingDraft) async {
        switch await store.recordNoReadableText(d.id, operation: closeOperation(d), as: workspace.actor) {
        case .available:
            message = ViewerText.text("evidence.drafts.noText.done", "Recorded: checked, no readable text. No text was approved.")
            noTextFor = nil
            await onChange(); await load()
        case .unavailable(let u):
            message = ViewerText.text("evidence.drafts.notRecorded", "Not recorded — nothing changed; try again.") + " " + CaseWords.reason(u.reason)
        }
    }

    private func requestCopy(_ d: CaseReadingDraft) async {
        let item = ViewerText.format("evidence.drafts.copy.item", "%1$@, %2$@", record.title, draftPlace(d))
        switch await store.requestBetterCopy(d.id, description: copyText, item: item, recipient: copyRecipient, operation: closeOperation(d),
                                             as: workspace.actor) {
        case .available:
            message = ViewerText.text("evidence.drafts.copy.done", "Request added to the case. This page is set aside until a better copy arrives.")
            copyFor = nil
            await onChange(); await load()
        case .unavailable(let u):
            message = ViewerText.text("evidence.drafts.notRecorded", "Not recorded — nothing changed; try again.") + " " + CaseWords.reason(u.reason)
        }
    }

    private func draftPlace(_ d: CaseReadingDraft) -> String {
        CasePlaceWords.place(d.locator, part: d.part, start: d.start, end: d.end, kind: record.kind)
    }

    /// "m:ss", "h:mm:ss" or seconds.
    private func seconds(_ s: String) -> Double? {
        let bits = s.trimmingCharacters(in: .whitespaces).split(separator: ":").map { Double($0) }
        guard !bits.isEmpty, bits.count <= 3, bits.allSatisfy({ $0 != nil }) else { return nil }
        return bits.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }

    private func correct(_ d: CaseReadingDraft) {
        manualText = d.text
        manualPart = d.part
        manualPage = d.pages?.first ?? 1
        if d.locator == .time { manualFrom = CaseStore.clock(d.start); manualTo = CaseStore.clock(d.end) }
        revising = d.id
    }

    private func retry() async {
        reading = true; defer { reading = false }
        switch await store.retryIncompletePages(record.id, with: CaseLocalReader.device(), as: workspace.actor) {
        case .available(let e):
            message = CasePlaceWords.coverage(e.status) + (CasePlaceWords.reason(e.reason).map { " " + $0 } ?? "")
            await onChange(); await load()
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }

    private func approve(_ d: CaseReadingDraft) async {
        let op = operations[d.id] ?? UUID()
        operations[d.id] = op
        switch await store.approveReading(d.id, digest: d.digest, operation: op, as: workspace.actor) {
        case .available(let a):
            message = a.flagged.isEmpty ? ViewerText.format("evidence.drafts.approved", "Approved by %1$@.", a.actor)
                : ViewerText.format("evidence.drafts.approvedFlagged", "Approved by %1$@. Work that quoted the earlier text is marked for review: %2$@.", a.actor, String(a.flagged.count))
            approving = nil
            await onChange(); await load()
        case .unavailable(let u):
            // Nothing was published; the draft stays, and the same request is sent again on the next tap.
            message = ViewerText.text("evidence.drafts.notApproved", "Not approved — nothing changed. The draft is kept; try again.") + " " + CaseWords.reason(u.reason)
        }
    }

    private func setLanguage() async {
        await say(await store.setEvidenceLanguage(record.id, language, as: workspace.actor), ok: ViewerText.text("evidence.language.saved", "Evidence language saved."))
    }

    private func read() async {
        reading = true; defer { reading = false }
        if record.kind == .audio, SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            _ = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
            }
        }
        switch await store.readEvidence(record.id, with: CaseLocalReader.device(), as: workspace.actor) {
        case .available(let e):
            let reason = CasePlaceWords.reason(e.reason).map { " " + $0 } ?? ""
            message = CasePlaceWords.coverage(e.status) + reason
            await onChange(); await load()
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }

    /// Save the typed transcription as a draft at its real place. The field is cleared ONLY after the draft is saved;
    /// on any failure everything typed stays.
    private func manual() async {
        let lang = language.isEmpty ? "und" : language
        let place: CaseReadingPlace?
        if timed {
            guard let from = seconds(manualFrom), let to = seconds(manualTo) else {
                message = ViewerText.text("evidence.manual.needTime", "Give the time range it covers (from and to)."); return
            }
            place = .time(from, to)
        } else {
            place = .page(pagedFile ? manualPage : 1)
        }
        saving = true; defer { saving = false }
        switch await store.addManualText(record.id, part: manualPart, place: place, text: manualText, language: lang, revising: revising, as: workspace.actor) {
        case .available:
            message = ViewerText.text("evidence.manual.draftSaved", "Draft saved. Check it against the source, then approve it.")
            manualText = ""; manualFrom = ""; manualTo = ""; revising = nil
            await load()
        case .unavailable(let u):
            message = (u.intended == "page" ? ViewerText.text("evidence.manual.needPage", "That page is not in this part.")
                       : u.intended == "time" ? ViewerText.text("evidence.manual.needTime", "Give the time range it covers (from and to).")
                       : CaseWords.reason(u.reason)) + " " + ViewerText.text("evidence.manual.kept", "What you typed is kept.")
        }
    }

    private func scope(_ inScope: Bool) async {
        await say(await store.setEvidenceScope(record.id, inScope: inScope, reason: outOfScopeReason, as: workspace.actor),
                  ok: ViewerText.text("evidence.scope.saved", "Scope saved."))
    }

    private func handOver() async {
        await say(await store.handOver(record.id, to: handTo, purpose: purpose, as: workspace.actor), ok: ViewerText.text("evidence.handOver.saved", "Handover recorded."))
        purpose = ""; await load()
    }

    private func revise(_ result: Result<URL, Error>) async {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        defer { try? FileManager.default.removeItem(at: copy) }
        guard (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { message = CaseWords.reason(.storeUnreadable); return }
        var changes: [CaseSourceChange] = record.parts.map { .keep(part: $0.part) }
        if let n = replacePart, n >= 1, n <= changes.count { changes[n - 1] = .add(copy) } else { changes.append(.add(copy)) }
        let reason = replacePart == nil ? ViewerText.text("evidence.page.added", "Page added") : ViewerText.text("evidence.page.replaced", "Page replaced")
        switch await store.reviseSource(record.id, changes, reason: reason, as: workspace.actor) {
        case .available(let r):
            message = ViewerText.format("evidence.page.result", "Version %1$@ saved; %2$@ item(s) marked for review.", String(r.version), String(r.flagged.count))
            await onChange()
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }
}

// MARK: - Passage picker (for findings and contradictions)

struct CasePassagePicker: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @Binding var chosen: [CaseCitationInput]
    @Binding var labels: [UUID: String]
    var stances: [CaseCitationStance] = [.supports, .contradicts, .context]
    @State private var words = ""
    @State private var hits: [CasePassageHit] = []
    @State private var stance: CaseCitationStance = .supports

    var body: some View {
        Section(ViewerText.text("picker.header", "Passages")) {
            ForEach(chosen, id: \.passageID) { c in
                Text(verbatim: "\(CaseStanceWords.stance(c.stance)): \(labels[c.passageID] ?? "")").font(.caption)
            }
            HStack {
                TextField(ViewerText.text("picker.search", "Find a passage"), text: $words).onSubmit { Task { await find() } }
                Button(ViewerText.text("picker.find", "Find")) { Task { await find() } }
            }
            Picker(ViewerText.text("picker.stance", "As"), selection: $stance) {
                ForEach(stances, id: \.self) { Text(CaseStanceWords.stance($0)).tag($0) }
            }
            ForEach(hits) { h in
                Button { add(h) } label: {
                    Text(verbatim: "\(h.title) · \(CasePlaceWords.place(h.locator, part: h.part, start: h.start, end: h.end, kind: h.kind)): \(h.text)").font(.caption).lineLimit(2)
                }
            }
        }
    }

    private func add(_ h: CasePassageHit) {
        guard !chosen.contains(where: { $0.passageID == h.id }) else { return }
        chosen.append(CaseCitationInput(passageID: h.id, stance: stance))
        labels[h.id] = "\(h.title), \(CasePlaceWords.place(h.locator, part: h.part, start: h.start, end: h.end, kind: h.kind))"
    }

    private func find() async { hits = await workspace.store.findPassages(words, in: caseID, as: workspace.actor).value?.hits ?? [] }
}

enum CaseStanceWords {
    static func stance(_ s: CaseCitationStance) -> String {
        switch s {
        case .supports: return ViewerText.text("stance.supports", "For")
        case .contradicts: return ViewerText.text("stance.contradicts", "Against")
        case .context: return ViewerText.text("stance.context", "Context")
        case .accountA: return ViewerText.text("stance.accountA", "Account 1")
        case .accountB: return ViewerText.text("stance.accountB", "Account 2")
        }
    }

    static func citation(_ c: CaseCitation) -> String {
        "\(stance(c.stance)) · v\(c.version) · \(CasePlaceWords.place(c.locator, part: c.part, start: c.start, end: c.end, kind: .file)): “\(c.quote)”"
    }
}

// MARK: - Findings (inv.findings)

struct CaseFindingsView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var findings: [CaseFindingRecord] = []
    @State private var writing = false
    @State private var loaded = false

    var body: some View {
        List {
            ForEach(findings) { f in
                NavigationLink { CaseFindingView(workspace: workspace, findingID: f.id) } label: {
                    VStack(alignment: .leading) {
                        Text(f.question).font(.callout)
                        Text(verbatim: "\(CaseStatusWords.finding(f.status)) · r\(f.revision)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            // iPhone check 2026-12-18: an empty Findings page showed nothing at all.
            if loaded && findings.isEmpty {
                ContentUnavailableView {
                    Label(ViewerText.text("finding.empty.title", "No findings yet"), systemImage: "checkmark.seal")
                } description: {
                    Text(ViewerText.text("finding.empty.detail", "A finding answers one question of the case from its cited passages."))
                } actions: {
                    Button(ViewerText.text("finding.new", "New finding")) { writing = true }
                }
            }
        }
        .navigationTitle(ViewerText.text("work.findings.title", "Findings"))
        .toolbar { Button { writing = true } label: { Label(ViewerText.text("finding.new", "New finding"), systemImage: "plus") } }
        .sheet(isPresented: $writing, onDismiss: { Task { await load() } }) {
            FindingEditor(workspace: workspace, caseID: caseID, existing: nil)
        }
        .task { await load() }
    }

    private func load() async {
        findings = await workspace.store.findings(in: caseID, as: workspace.actor).value ?? []
        loaded = true
    }
}

enum CaseStatusWords {
    static func finding(_ s: CaseFindingStatus) -> String {
        switch s {
        case .draft: return ViewerText.text("finding.status.draft", "Draft")
        case .needsReview: return ViewerText.text("finding.status.needsReview", "To review: a source changed")
        case .approved: return ViewerText.text("finding.status.approved", "Approved")
        case .returned: return ViewerText.text("finding.status.returned", "Returned")
        }
    }

    static func conflict(_ s: CaseConflictStatus) -> String {
        switch s {
        case .awaitingEnquiry: return ViewerText.text("conflict.status.awaiting", "No line of enquiry yet")
        case .enquiryOpen: return ViewerText.text("conflict.status.open", "Enquiry under way")
        case .revisit: return ViewerText.text("conflict.status.revisit", "Revisit: a source changed")
        case .resolved: return ViewerText.text("conflict.status.resolved", "Resolved")
        }
    }

    static func product(_ s: CaseWorkProductState) -> String {
        switch s {
        case .readyToPrepare: return ViewerText.text("product.ready", "Ready to prepare")
        case .draft: return ViewerText.text("product.draft", "Draft")
        case .needsReconciliation: return ViewerText.text("product.reconcile", "Needs reconciliation")
        case .reviewed: return ViewerText.text("product.reviewed", "Reviewed")
        }
    }
}

struct FindingEditor: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let existing: CaseFindingRecord?
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var text = ""
    @State private var limits = ""
    @State private var chosen: [CaseCitationInput] = []
    @State private var labels: [UUID: String] = [:]
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(ViewerText.text("finding.question", "Question")) { TextField(ViewerText.text("finding.question", "Question"), text: $question, axis: .vertical) }
                Section(ViewerText.text("finding.text", "Finding")) { TextField(ViewerText.text("finding.text", "Finding"), text: $text, axis: .vertical) }
                Section(ViewerText.text("finding.limits", "Limits")) { TextField(ViewerText.text("finding.limits.field", "What it does not rest on, what is still open"), text: $limits, axis: .vertical) }
                CasePassagePicker(workspace: workspace, caseID: caseID, chosen: $chosen, labels: $labels)
                if let problem { Section { Text(problem).foregroundStyle(.red) } }
            }
            .navigationTitle(existing == nil ? ViewerText.text("finding.new", "New finding") : ViewerText.text("finding.revise", "Revise"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(ViewerText.text("common.save", "Save")) { Task { await save() } }.disabled(text.isEmpty || question.isEmpty) }
            }
            .onAppear {
                if let e = existing, question.isEmpty { question = e.question; text = e.text; limits = e.limits }
            }
        }
    }

    private func save() async {
        let s = workspace.store, a = workspace.actor
        let failed: CaseUnavailable?
        if let e = existing {
            failed = await s.reviseFinding(e.id, question: question, text: text, limits: limits, citing: chosen, as: a).unavailable
        } else {
            failed = await s.draftFinding(question: question, text: text, limits: limits, citing: chosen, in: caseID, as: a).unavailable
        }
        if let failed { problem = CaseWords.reason(failed.reason) } else { dismiss() }
    }
}

struct CaseFindingView: View {
    let workspace: CaseWorkspace
    let findingID: UUID
    @State private var f: CaseFindingRecord?
    @State private var note = ""
    @State private var problem: String?
    @State private var revising = false

    var body: some View {
        List {
            if let f {
                Section {
                    Text(f.question).font(.headline)
                    Text(f.text)
                    if !f.limits.isEmpty { Text(ViewerText.text("finding.limits", "Limits") + ": " + f.limits).font(.callout) }
                    Text(verbatim: "\(CaseStatusWords.finding(f.status)) · r\(f.revision) · \(f.author)").font(.caption)
                    if f.balance != .contraryConsidered {
                        Text(ViewerText.text("finding.noContrary", "Nothing against it is linked. Record what was checked against it, even if nothing was found.")).font(.caption).foregroundStyle(.orange)
                    }
                }
                Section(ViewerText.text("picker.header", "Passages")) {
                    ForEach(f.citations) { c in Text(CaseStanceWords.citation(c)).font(.caption) }
                }
                Section(ViewerText.text("finding.decision", "Review")) {
                    ForEach(Array(f.decisions.enumerated()), id: \.offset) { _, d in
                        Text(verbatim: "r\(d.revision) · \(d.decision) · \(d.actor)\(d.solo ? " (solo)" : "") · \(d.note)").font(.caption)
                    }
                    TextField(ViewerText.text("finding.note", "Note (required to return)"), text: $note)
                    Button(ViewerText.text("finding.approve", "Approve this revision")) { Task { await decide(true) } }
                    Button(ViewerText.text("finding.return", "Return with the note")) { Task { await decide(false) } }
                    Text(ViewerText.text("finding.approve.note", "Someone with review rights decides. The author approves only when nobody else in the case may review.")).font(.caption2)
                }
                Section { Button(ViewerText.text("finding.revise", "Revise")) { revising = true } }
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.findings.title", "Findings"))
        .sheet(isPresented: $revising, onDismiss: { Task { await load() } }) {
            if let f { FindingEditor(workspace: workspace, caseID: workspace.activeCaseID ?? UUID(), existing: f) }
        }
        .task { await load() }
    }

    private func load() async {
        switch await workspace.store.finding(findingID, as: workspace.actor) {
        case .available(let r): f = r
        case .unavailable(let u): problem = CaseWords.reason(u.reason)
        }
    }

    private func decide(_ approve: Bool) async {
        if let u = await workspace.store.decideFinding(findingID, approve: approve, note: note, as: workspace.actor).unavailable {
            problem = CaseWords.reason(u.reason)
        } else { problem = nil; note = "" }
        await load()
    }
}

// MARK: - Contradictions and enquiries (inv.contradiction-gap)

struct CaseConflictsView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var conflicts: [CaseConflictRecord] = []
    @State private var adding = false

    var body: some View {
        List {
            ForEach(conflicts) { c in
                NavigationLink { CaseConflictView(workspace: workspace, caseID: caseID, conflictID: c.id) } label: {
                    VStack(alignment: .leading) {
                        Text(c.point).font(.callout)
                        Text(CaseStatusWords.conflict(c.status)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(ViewerText.text("work.conflicts.title", "Contradictions"))
        .toolbar { Button { adding = true } label: { Label(ViewerText.text("conflict.new", "Record a contradiction"), systemImage: "plus") } }
        .sheet(isPresented: $adding, onDismiss: { Task { await load() } }) { ConflictEditor(workspace: workspace, caseID: caseID) }
        .task { await load() }
    }

    private func load() async { conflicts = await workspace.store.conflicts(in: caseID, as: workspace.actor).value ?? [] }
}

struct ConflictEditor: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var point = ""
    @State private var chosen: [CaseCitationInput] = []
    @State private var labels: [UUID: String] = [:]
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(ViewerText.text("conflict.point", "The unresolved point")) { TextField(ViewerText.text("conflict.point", "The unresolved point"), text: $point, axis: .vertical) }
                CasePassagePicker(workspace: workspace, caseID: caseID, chosen: $chosen, labels: $labels, stances: [.accountA, .accountB])
                Text(ViewerText.text("conflict.help", "Choose the two passages that disagree, one as each account.")).font(.caption)
                if let problem { Section { Text(problem).foregroundStyle(.red) } }
            }
            .navigationTitle(ViewerText.text("conflict.new", "Record a contradiction"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(ViewerText.text("common.save", "Save")) { Task { await save() } }.disabled(chosen.count < 2 || point.isEmpty) }
            }
        }
    }

    private func save() async {
        guard let a = chosen.first(where: { $0.stance == .accountA }) ?? chosen.first, let b = chosen.last(where: { $0.passageID != a.passageID }) else { return }
        if let u = await workspace.store.openConflict(point, accountA: a.passageID, accountB: b.passageID, in: caseID, as: workspace.actor).unavailable {
            problem = CaseWords.reason(u.reason)
        } else { dismiss() }
    }
}

struct CaseConflictView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let conflictID: UUID
    @State private var c: CaseConflictRecord?
    @State private var flags: [CaseReviewFlag] = []
    @State private var members: [CaseMember] = []
    @State private var action = ""
    @State private var owner = ""
    @State private var due = Date().addingTimeInterval(7 * 86_400)
    @State private var disposition = ""
    @State private var reasoning = ""
    @State private var problem: String?

    var body: some View {
        List {
            if let c {
                Section { Text(c.point).font(.headline); Text(CaseStatusWords.conflict(c.status)).font(.caption) }
                Section(ViewerText.text("conflict.accounts", "The accounts")) {
                    ForEach(c.accounts) { a in Text(CaseStanceWords.citation(a)).font(.callout) }
                }
                ForEach(flags) { f in FlagCompare(workspace: workspace, flag: f) { await load() } }
                // Owner 2026-12-18: the case's country's own term ("Investigative leads" in a US case).
                Section(ViewerTerms.label(.lineOfEnquiry, generic: ViewerText.text("conflict.enquiries", "Lines of enquiry"),
                                          country: workspace.cases.first { $0.id == caseID }?.setup.country)) {
                    ForEach(c.enquiries) { e in EnquiryRow(workspace: workspace, enquiry: e, disposition: $disposition, locale: workspace.conventions(caseID)) { await load() } }
                    TextField(ViewerText.text("enquiry.action", "Next action (request the original, interview the witness …)"), text: $action)
                    Picker(ViewerText.text("enquiry.owner", "Owner"), selection: $owner) {
                        Text(verbatim: "—").tag("")
                        ForEach(Array(Set(members.map(\.name))).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    DatePicker(ViewerText.text("enquiry.due", "Due"), selection: $due, displayedComponents: .date)
                    Button(ViewerText.text("enquiry.assign", "Assign")) { Task { await assign() } }.disabled(action.isEmpty || owner.isEmpty)
                }
                Section(ViewerText.text("conflict.decision", "Decision")) {
                    TextField(ViewerText.text("conflict.reasoning", "Reasoning"), text: $reasoning, axis: .vertical)
                    Button(ViewerText.text("conflict.resolve", "Resolve (both accounts stay)")) { Task { await decide(true) } }.disabled(reasoning.isEmpty)
                    Button(ViewerText.text("conflict.reopen", "Reopen")) { Task { await decide(false) } }.disabled(reasoning.isEmpty)
                }
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.conflicts.title", "Contradictions"))
        .task { await load() }
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor
        c = await s.conflicts(in: caseID, as: a).value?.first { $0.id == conflictID }
        flags = await s.reviewFlags(in: caseID, as: a).value?.filter { $0.ownerID == conflictID } ?? []
        members = await s.members(of: caseID, as: a).value ?? []
    }

    private func assign() async {
        if let u = await workspace.store.assignEnquiry(action, owner: owner, dueAt: due, conflict: conflictID, in: caseID, as: workspace.actor).unavailable {
            problem = CaseWords.reason(u.reason)
        } else { action = ""; problem = nil }
        await load()
    }

    private func decide(_ resolved: Bool) async {
        if let u = await workspace.store.decideConflict(conflictID, resolved: resolved, reasoning: reasoning, as: workspace.actor).unavailable {
            problem = CaseWords.reason(u.reason)
        } else { reasoning = ""; problem = nil }
        await load()
    }
}

struct EnquiryRow: View {
    let workspace: CaseWorkspace
    let enquiry: CaseEnquiryRecord
    @Binding var disposition: String
    /// The case's conventions (CaseWorkspace.conventions).
    var locale: Locale = .autoupdatingCurrent
    let onChange: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "\(enquiry.action) — \(enquiry.owner)" + (enquiry.dueAt.map { " · " + CaseConventions.date($0, locale: locale) } ?? "")).font(.callout)
            if let d = enquiry.disposition { Text(d).font(.caption).foregroundStyle(.secondary) }
            if enquiry.status == .open {
                TextField(ViewerText.text("enquiry.disposition", "What was found (or why it stopped)"), text: $disposition)
                HStack {
                    Button(ViewerText.text("enquiry.done", "Done")) { Task { await close(true) } }.disabled(disposition.isEmpty)
                    Button(ViewerText.text("enquiry.cancel", "Stop")) { Task { await close(false) } }.disabled(disposition.isEmpty)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func close(_ done: Bool) async {
        _ = await workspace.store.completeEnquiry(enquiry.id, done: done, disposition: disposition, as: workspace.actor)
        disposition = ""
        await onChange()
    }
}

/// A changed source: the cited passage as it was and the newest version at the same place, side by side; a person says
/// whether the work still holds or was changed.
struct FlagCompare: View {
    let workspace: CaseWorkspace
    let flag: CaseReviewFlag
    let onChange: () async -> Void
    @State private var note = ""
    @Environment(\.horizontalSizeClass) private var size

    var body: some View {
        Section(ViewerText.format("flag.header", "Source changed: version %1$@ → %2$@", String(flag.oldVersion), String(flag.newVersion))) {
            let layout = size == .regular ? AnyLayout(HStackLayout(alignment: .top)) : AnyLayout(VStackLayout(alignment: .leading))
            layout {
                VStack(alignment: .leading) {
                    Text(ViewerText.text("flag.before", "As cited")).font(.caption.bold())
                    Text(flag.oldText).font(.callout)
                }
                VStack(alignment: .leading) {
                    Text(ViewerText.text("flag.after", "Newest version")).font(.caption.bold())
                    Text(flag.newText ?? ViewerText.text("flag.notRead", "Not read yet — read the source first.")).font(.callout)
                }
            }
            if !flag.closed {
                TextField(ViewerText.text("flag.note", "What you checked"), text: $note)
                HStack {
                    Button(ViewerText.text("flag.holds", "Still holds")) { Task { await close("stillHolds") } }
                    Button(ViewerText.text("flag.changed", "Changed it")) { Task { await close("changed") } }
                }
                .buttonStyle(.bordered).disabled(note.isEmpty)
            }
        }
    }

    private func close(_ o: String) async {
        _ = await workspace.store.closeReviewFlag(flag.id, outcome: o, note: note, as: workspace.actor)
        await onChange()
    }
}

// MARK: - Requests

struct CaseRequestsView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var requests: [CaseRequestRecord] = []
    @State private var adding = false
    /// Gap assessment 2026-12-18 §1A: a failed read says so — never an empty list that looks like "no requests".
    @State private var readFailed = false
    /// The first read has answered (an empty state is not shown before it).
    @State private var loaded = false

    var body: some View {
        List {
            if readFailed {
                Section {
                    Text(ViewerText.text("request.readFailed", "The requests of this case could not be read. Nothing was changed; try again."))
                        .foregroundStyle(.red)
                    Button(ViewerText.text("request.readAgain", "Read again")) { Task { await load() } }
                }
            }
            ForEach(requests) { r in
                NavigationLink { CaseRequestView(workspace: workspace, caseID: caseID, requestID: r.id, focusItem: nil) } label: {
                    VStack(alignment: .leading) {
                        Text(r.description).font(.callout)
                        Text(verbatim: "\(r.recipient) · \(r.owner)" + (r.dueAt.map { " · " + CaseConventions.date($0, locale: workspace.conventions(caseID)) } ?? "")
                             + " · \(r.outstandingItems.count)/\(r.items.count)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            // UI review 2026-12-18 I1: an empty list says what it is for (a failed read keeps its own message above).
            if requests.isEmpty, !readFailed, loaded {
                ContentUnavailableView {
                    Label(ViewerText.text("request.empty.title", "No requests yet"), systemImage: "envelope")
                } description: {
                    Text(ViewerText.text("request.empty.detail", "Record what you ask others for — documents, records, answers — and track each item until it arrives."))
                } actions: {
                    Button(ViewerText.text("request.new", "New request")) { adding = true }
                }
            }
        }
        .navigationTitle(ViewerText.text("work.requests.title", "Requests"))
        .toolbar { Button { adding = true } label: { Label(ViewerText.text("request.new", "New request"), systemImage: "plus") } }
        .sheet(isPresented: $adding, onDismiss: { Task { await load() } }) { RequestEditor(workspace: workspace, caseID: caseID) }
        .task { await load() }
    }

    private func load() async {
        let read = await workspace.store.requests(in: caseID, as: workspace.actor)
        if let list = read.value { requests = list; readFailed = false } else { readFailed = true }
        loaded = true
    }
}

struct RequestEditor: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var description = ""
    @State private var items = ""
    @State private var recipient = ""
    @State private var owner = ""
    @State private var hasDue = true
    @State private var due = Date().addingTimeInterval(7 * 86_400)
    @State private var problem: String?
    /// A save is under way: Save is disabled until it answers (a slow write cannot be sent twice).
    @State private var saving = false
    /// UI review 2026-12-18 I4: the keyboard closes by scrolling or with Done above it.
    @FocusState private var field: Int?

    var body: some View {
        NavigationStack {
            Form {
                TextField(ViewerText.text("request.description", "What is asked for"), text: $description)
                    .focused($field, equals: 1)
                TextField(ViewerText.text("request.items", "Items, one per line"), text: $items, axis: .vertical)
                    .focused($field, equals: 2)
                TextField(ViewerText.text("request.recipient", "Sent to"), text: $recipient)
                    .focused($field, equals: 3)
                TextField(ViewerText.text("request.owner", "Owner (you if empty)"), text: $owner)
                    .focused($field, equals: 4)
                Toggle(ViewerText.text("request.hasDue", "Due date"), isOn: $hasDue)
                if hasDue { DatePicker(ViewerText.text("enquiry.due", "Due"), selection: $due, displayedComponents: .date) }
                Text(ViewerText.text("request.note", "The app prepares the letter; you send it yourself.")).font(.caption)
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(ViewerText.text("request.new", "New request"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("common.save", "Save")) { Task { await save() } }.disabled(saving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(ViewerText.text("common.done", "Done")) { field = nil }
                }
            }
        }
    }

    /// What is still empty, in the sheet's own words (gap assessment 2026-12-18 §1A: the message names the field).
    static func missing(description: String, items: String, recipient: String) -> [String] {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var out: [String] = []
        if blank(description) { out.append(ViewerText.text("request.missing.description", "Add what is asked for.")) }
        if items.split(separator: "\n").allSatisfy({ blank(String($0)) }) { out.append(ViewerText.text("request.missing.items", "Add at least one item.")) }
        if blank(recipient) { out.append(ViewerText.text("request.missing.recipient", "Add who it is sent to.")) }
        return out
    }

    private func save() async {
        guard !saving else { return }
        let missing = Self.missing(description: description, items: items, recipient: recipient)
        guard missing.isEmpty else {
            problem = (missing + [ViewerText.text("request.missing.nothingSaved", "Nothing was saved.")]).joined(separator: " ")
            return
        }
        saving = true
        defer { saving = false }
        let list = items.split(separator: "\n").map(String.init)
        let o = await workspace.store.createRequest(description, items: list, recipient: recipient.trimmingCharacters(in: .whitespaces),
                                                    owner: owner, dueAt: hasDue ? due : nil, in: caseID, as: workspace.actor)
        if let u = o.unavailable { problem = CaseWords.reason(u.reason) } else { dismiss() }
    }
}

struct CaseRequestView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let requestID: UUID
    let focusItem: UUID?
    @State private var r: CaseRequestRecord?
    @State private var evidence: [EvidenceRecord] = []
    @State private var receivedAs: [UUID: UUID] = [:]
    @State private var note = ""
    @State private var problem: String?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if let r {
                    Section {
                        Text(r.description).font(.headline)
                        Text(verbatim: "\(r.recipient) · \(r.owner)" + (r.dueAt.map { " · " + CaseConventions.date($0, locale: workspace.conventions(caseID)) } ?? "")).font(.caption)
                    }
                    Section(ViewerText.text("request.itemsHeader", "Items")) {
                        ForEach(r.items) { item in itemRow(item).id(item.id).listRowBackground(item.id == focusItem ? Color.accentColor.opacity(0.15) : nil) }
                    }
                    Section(ViewerText.text("request.letter", "Letter")) {
                        Text(r.letter).font(.callout).textSelection(.enabled)
                        ShareLink(item: r.letter) { Label(ViewerText.text("request.share", "Send it yourself…"), systemImage: "square.and.arrow.up") }
                    }
                    if r.status == .outstanding {
                        Section {
                            TextField(ViewerText.text("request.closeNote", "Note"), text: $note)
                            Button(ViewerText.text("request.fulfilled", "Mark fulfilled")) { Task { await close(true) } }
                            Button(ViewerText.text("request.withdraw", "Withdraw")) { Task { await close(false) } }
                        }
                    }
                }
                if let problem { Section { Text(problem).foregroundStyle(.red) } }
            }
            .task {
                await load()
                if let focusItem { proxy.scrollTo(focusItem, anchor: .center) }
            }
        }
        .navigationTitle(ViewerText.text("work.requests.title", "Requests"))
    }

    @ViewBuilder private func itemRow(_ item: CaseRequestItem) -> some View {
        VStack(alignment: .leading) {
            Text(item.label).font(.callout)
            if item.receivedEvidence != nil {
                Text(ViewerText.text("request.received", "Received")).font(.caption).foregroundStyle(.green)
            } else {
                Picker(ViewerText.text("request.receivedAs", "Arrived as"), selection: Binding(get: { receivedAs[item.id] }, set: { receivedAs[item.id] = $0 })) {
                    Text(verbatim: "—").tag(UUID?.none)
                    ForEach(evidence) { Text($0.title).tag(UUID?.some($0.id)) }
                }
                Button(ViewerText.text("request.markReceived", "Record as received")) { Task { await received(item.id) } }.disabled(receivedAs[item.id] == nil)
            }
        }
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor
        r = await s.requests(in: caseID, as: a).value?.first { $0.id == requestID }
        evidence = await s.evidenceList(in: caseID, as: a).value ?? []
    }

    private func received(_ item: UUID) async {
        guard let ev = receivedAs[item] else { return }
        if let u = await workspace.store.recordRequestItemReceived(requestID, item: item, evidence: ev, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        await load()
    }

    private func close(_ fulfilled: Bool) async {
        if let u = await workspace.store.closeRequest(requestID, fulfilled: fulfilled, note: note, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        await load()
    }
}

// MARK: - Chronology and people

struct CaseChronologyView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var entries: [CaseChronologyEntry] = []
    @State private var settlement: [CaseSettlement] = []
    @State private var day = ""
    @State private var what = ""
    @State private var kind = FAKind.unclassified
    @State private var amount = ""
    @State private var reference = ""
    @State private var money = CaseChronologyMoneyIdentity()
    @State private var chosen: [CaseCitationInput] = []
    @State private var labels: [UUID: String] = [:]
    @State private var problem: String?

    var body: some View {
        List {
            ForEach(entries) { e in
                VStack(alignment: .leading) {
                    Text(verbatim: "\(e.day) · \(e.what)").font(.callout)
                    if let a = e.amount { Text(verbatim: "\(e.currency) \(FAMoney.format(a, currency: e.currency, locale: workspace.conventions(caseID))) · \(e.reference)").font(.caption.monospaced()) }
                    if let id = Self.identityLine(e) { Text(id).font(.caption.monospaced()) }
                    // iPhone check 2026-12-18: a bare "0" under each entry — the count of cited passages, now named.
                    Text(ViewerText.format("chronology.citedCount", "Passages cited: %1$@", String(e.citations.count))).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if !settlement.isEmpty {
                Section(ViewerText.text("chronology.settlement", "Payment check (local arithmetic)")) {
                    ForEach(settlement, id: \.reference) { s in Text(CaseSettlementWords.line(s)).font(.callout) }
                }
            }
            Section(ViewerText.text("chronology.add", "Add an entry")) {
                TextField(ViewerText.text("chronology.day", "Day (yyyy-mm-dd)"), text: $day).keyboardType(.numbersAndPunctuation)
                TextField(ViewerText.text("chronology.what", "What happened"), text: $what)
                Picker(ViewerText.text("chronology.kind", "Kind"), selection: $kind) {
                    ForEach([FAKind.unclassified, .invoice, .payment, .receipt, .reversal, .refund, .balance], id: \.self) { Text(Self.kindWord($0)).tag($0) }
                }
                TextField(ViewerText.text("chronology.amount", "Amount with its currency (e.g. EUR 600,000.00)"), text: $amount)
                TextField(ViewerText.text("chronology.reference", "Reference (invoice number …)"), text: $reference)
                if CaseMoneyDirection.of(kind) != nil {
                    TextField(ViewerText.text("chronology.account", "Account, as the statement states it"), text: $money.account)
                    TextField(ViewerText.text("chronology.transactionID", "This line's transaction ID on the statement"), text: $money.transactionID)
                }
                if CaseMoneyDirection.of(kind) == .credit {
                    TextField(ViewerText.text("chronology.original", "Transaction its source says it returns (e.g. P-42)"), text: $money.originalTransactionID)
                    Text(ViewerText.text("chronology.original.footer", "Linked to that debit only when a cited passage of this line names it, in the same account and currency."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button(ViewerText.text("common.save", "Save")) { Task { await add() } }.disabled(day.isEmpty || what.isEmpty)
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            // The statement line the entry is read from (its passage is what a recorded original is checked against).
            CasePassagePicker(workspace: workspace, caseID: caseID, chosen: $chosen, labels: $labels, stances: [.supports, .context])
        }
        .navigationTitle(ViewerText.text("work.chronology", "Chronology"))
        .task { await load() }
    }

    static func kindWord(_ k: FAKind) -> String {
        switch k {
        case .invoice: return ViewerText.text("kind.invoice", "Invoice (not a movement)")
        case .payment: return ViewerText.text("kind.payment", "Payment (money out)")
        case .receipt: return ViewerText.text("kind.receipt", "Receipt (money in)")
        case .reversal: return ViewerText.text("kind.reversal", "Reversal")
        case .refund: return ViewerText.text("kind.refund", "Refund")
        case .balance: return ViewerText.text("kind.balance", "Balance (not a movement)")
        default: return ViewerText.text("kind.unclassified", "Not yet classified")
        }
    }

    private func load() async {
        entries = await workspace.store.chronology(in: caseID, as: workspace.actor).value ?? []
        settlement = await workspace.store.board(caseID, as: workspace.actor).value?.settlement ?? []
    }

    /// "Account 7718 · R-19 · returns P-42" (nil when nothing of the line's identity is recorded).
    static func identityLine(_ e: CaseChronologyEntry) -> String? {
        var parts: [String] = []
        if !e.account.isEmpty { parts.append(ViewerText.format("chronology.line.account", "Account %1$@", e.account)) }
        if !e.transactionID.isEmpty { parts.append(e.transactionID) }
        if !e.originalTransactionID.isEmpty { parts.append(ViewerText.format("chronology.line.original", "returns %1$@", e.originalTransactionID)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func add() async {
        let credit = CaseMoneyDirection.of(kind) == .credit
        var identity = CaseMoneyDirection.of(kind) == nil ? CaseChronologyMoneyIdentity.empty : money
        if !credit { identity.originalTransactionID = "" }
        let o = await workspace.store.addChronology(day, what, kind: kind, amount: amount.isEmpty ? nil : amount, reference: reference,
                                                    money: identity, citing: chosen, to: caseID, as: workspace.actor)
        if let u = o.unavailable { problem = CaseWords.reason(u.reason); await load(); return }
        what = ""; amount = ""; money = CaseChronologyMoneyIdentity(); chosen = []; labels = [:]; problem = nil
        await load()
    }
}

struct CasePeopleView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var people: [CasePersonRecord] = []
    @State private var suggestions: [[UUID]] = []
    @State private var name = ""
    @State private var about = ""
    @State private var basis = ""
    @State private var problem: String?

    var body: some View {
        List {
            ForEach(people) { p in VStack(alignment: .leading) { Text(p.name); Text(p.description).font(.caption).foregroundStyle(.secondary) } }
            ForEach(suggestions, id: \.self) { pair in
                Section(ViewerText.text("people.same", "Possibly the same person — you decide")) {
                    Text(pair.compactMap { id in people.first { $0.id == id }?.name }.joined(separator: " · "))
                    TextField(ViewerText.text("people.basis", "Basis for your decision"), text: $basis)
                    HStack {
                        Button(ViewerText.text("people.isSame", "Same person")) { Task { await decide(pair, true) } }
                        Button(ViewerText.text("people.isDifferent", "Different people")) { Task { await decide(pair, false) } }
                    }
                    .buttonStyle(.bordered).disabled(basis.isEmpty)
                }
            }
            Section(ViewerText.text("people.add", "Add a person")) {
                TextField(ViewerText.text("people.name", "Name"), text: $name)
                TextField(ViewerText.text("people.about", "Who they are in the case"), text: $about)
                Button(ViewerText.text("common.save", "Save")) { Task { await add() } }.disabled(name.isEmpty)
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.people", "People"))
        .task { await load() }
    }

    private func load() async {
        people = await workspace.store.people(in: caseID, as: workspace.actor).value ?? []
        suggestions = await workspace.store.board(caseID, as: workspace.actor).value?.possibleSamePeople ?? []
    }

    private func add() async {
        if let u = await workspace.store.addPerson(name, description: about, to: caseID, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        name = ""; about = ""; await load()
    }

    private func decide(_ pair: [UUID], _ same: Bool) async {
        guard pair.count == 2 else { return }
        if let u = await workspace.store.decideIdentity(pair[0], pair[1], same: same, basis: basis, in: caseID, as: workspace.actor).unavailable {
            problem = CaseWords.reason(u.reason)
        }
        basis = ""; await load()
    }
}

// MARK: - Roles, work products, closure

struct CaseMembersView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var members: [CaseMember] = []
    @State private var name = ""
    @State private var role = CaseAccessRole.investigator
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                ForEach(members, id: \.self) { m in
                    HStack {
                        VStack(alignment: .leading) { Text(m.name); Text(CaseWords.role(m.role)).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Button(role: .destructive) { Task { await revoke(m) } } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel(ViewerText.text("members.revoke", "Take this role away"))
                    }
                }
            } footer: {
                Text(ViewerText.text("members.footer", "Taking a role away stops new access on this device. Copies already exported or issued are not recalled."))
            }
            Section(ViewerText.text("members.add", "Give someone a role")) {
                TextField(ViewerText.text("people.name", "Name"), text: $name)
                Picker(ViewerText.text("members.role", "Role"), selection: $role) {
                    ForEach([CaseAccessRole.owner, .investigator, .reviewer, .viewer, .contributor]) { Text(CaseWords.role($0)).tag($0) }
                }
                Text(CaseRoleWords.explanation(role)).font(.caption)
                Button(ViewerText.text("members.grant", "Give the role")) { Task { await grant() } }.disabled(name.isEmpty)
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.members", "People and roles"))
        .task { await load() }
    }

    private func load() async { members = await workspace.store.members(of: caseID, as: workspace.actor).value ?? [] }

    private func grant() async {
        if let u = await workspace.store.grantRole(role, to: name, in: caseID, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) } else { name = ""; problem = nil }
        await load()
    }

    private func revoke(_ m: CaseMember) async {
        if let u = await workspace.store.revokeRole(m.role, from: m.name, in: caseID, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        await load()
    }
}

enum CaseRoleWords {
    static func explanation(_ r: CaseAccessRole) -> String {
        switch r {
        case .owner: return ViewerText.text("role.owner.explain", "Everything in this case, including who may do what, closing and reopening.")
        case .investigator: return ViewerText.text("role.investigator.explain", "Opens the case, records and changes the work and evidence, and issues reports.")
        case .reviewer: return ViewerText.text("role.reviewer.explain", "Opens the case and approves or returns findings and work products. Does not change the work.")
        case .contributor: return ViewerText.text("role.contributor.explain", "Returns requested material only.")
        case .viewer: return ViewerText.text("role.viewer.explain", "Opens the case and reads it. Changes nothing.")
        }
    }
}

struct CaseWorkProductsView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    @State private var products: [CaseWorkProductRecord] = []
    @State private var note = ""
    @State private var problem: String?

    /// The profession's work products: pilot jobs in the §8 order, then the expansion jobs (Appendix A; the Mac's completion rule: job, document type, states).
    private var jobs: [String] {
        let own = CaseJobCatalog.jobs(forPersona: standalone.setup.personaID).map(\.workProductID)
        return own.isEmpty ? CaseJobCatalog.jobs(forPersona: WorkPersona.investigator.rawValue).map(\.workProductID) : own
    }

    var body: some View {
        List {
            ForEach(jobs, id: \.self) { job in
                Section(job) {
                    let current = products.first { $0.jobID == job }
                    Text(current.map { CaseStatusWords.product($0.state) + " · " + $0.actor } ?? ViewerText.text("product.none", "Not started")).font(.callout)
                    Menu(ViewerText.text("product.set", "Set the state")) {
                        ForEach(CaseWorkProductState.allCases, id: \.self) { s in
                            Button(CaseStatusWords.product(s)) { Task { await set(job, s) } }
                        }
                    }
                }
            }
            Section { TextField(ViewerText.text("product.note", "Note"), text: $note) } footer: {
                Text(ViewerText.text("product.footer", "“Reviewed” is set by someone with review rights."))
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.products", "Work products"))
        .task { await load() }
    }

    private func load() async { products = await workspace.store.workProducts(in: standalone.id, as: workspace.actor).value ?? [] }

    private func set(_ job: String, _ s: CaseWorkProductState) async {
        if let u = await workspace.store.setWorkProduct(job, s, note: note, in: standalone.id, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) } else { problem = nil }
        await load()
    }
}

struct CaseClosureView: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    @State private var history: [CaseStageRecord] = []
    @State private var reason = ""
    @State private var recipient = ""
    @State private var conditions = ""
    @State private var extra = ""
    @State private var problem: String?

    private var closed: Bool { history.last?.closed == true }

    var body: some View {
        List {
            Section(ViewerText.text("closure.history", "History")) {
                ForEach(Array(history.enumerated()), id: \.offset) { _, h in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(h.closed ? ViewerText.text("case.action.closed", "Case closed") : ViewerText.text("case.action.reopened", "Case reopened")) · \(h.actor) · \(CaseConventions.date(h.at, time: .shortened, locale: workspace.conventions(caseID)))").font(.callout)
                        Text(h.reason).font(.caption)
                        ForEach(h.unresolved, id: \.self) { Text(verbatim: "• " + $0).font(.caption2) }
                        if !h.reopenConditions.isEmpty { Text(ViewerText.text("closure.conditions", "Reopen when") + ": " + h.reopenConditions).font(.caption2) }
                    }
                }
            }
            Section(closed ? ViewerText.text("closure.reopen", "Reopen") : ViewerText.text("closure.close", "Close")) {
                TextField(ViewerText.text("closure.reason", "Reason"), text: $reason, axis: .vertical)
                if !closed {
                    TextField(ViewerText.text("closure.recipient", "Who is told"), text: $recipient)
                    TextField(ViewerText.text("closure.conditions", "Reopen when"), text: $conditions)
                    TextField(ViewerText.text("closure.extra", "Other unresolved points, one per line"), text: $extra, axis: .vertical)
                    Text(ViewerText.text("closure.note", "Open enquiries, outstanding requests and unapproved findings are listed with the closure. Issued reports stay as issued.")).font(.caption2)
                }
                Button(closed ? ViewerText.text("closure.reopen", "Reopen") : ViewerText.text("closure.close", "Close")) { Task { await change() } }.disabled(reason.isEmpty)
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.text("work.closure", "Close or reopen"))
        .task { await load() }
    }

    private func load() async { history = await workspace.store.stageHistory(of: caseID, as: workspace.actor).value ?? [] }

    private func change() async {
        let s = workspace.store, a = workspace.actor
        let failed: CaseUnavailable?
        if closed { failed = await s.reopenCase(caseID, reason: reason, as: a).unavailable }
        else {
            let lines = extra.split(separator: "\n").map(String.init)
            failed = await s.closeCase(caseID, reason: reason, recipient: recipient, reopenConditions: conditions, alsoUnresolved: lines, as: a).unavailable
        }
        if let failed { problem = CaseWords.reason(failed.reason) } else { reason = ""; problem = nil }
        await load()
    }
}

// MARK: - Deep link destination and map

/// Opens what a next action names — the exact record — and says when the case changed since.
struct CaseLinkView: View {
    let workspace: CaseWorkspace
    let link: CaseDeepLink
    @State private var arrival: CaseLinkArrival?
    @State private var problem: String?

    var body: some View {
        Group {
            if let a = arrival {
                destination(a.target)
                    .safeAreaInset(edge: .top) {
                        if a.caseChanged {
                            Text(ViewerText.text("link.changed", "The case's context changed since this was suggested.")).font(.caption).padding(6)
                                .frame(maxWidth: .infinity).background(.yellow.opacity(0.2))
                        }
                    }
            } else if let problem {
                Text(problem).foregroundStyle(.red).padding()
            } else {
                ProgressView()
            }
        }
        .task {
            switch await workspace.store.resolve(link, as: workspace.actor) {
            case .available(let a): arrival = a
            case .unavailable(let u): problem = CaseWords.reason(u.reason)
            }
        }
    }

    @ViewBuilder private func destination(_ t: CaseLinkTarget) -> some View {
        switch t {
        case .request(let r, let item): CaseRequestView(workspace: workspace, caseID: link.caseID, requestID: r.id, focusItem: item?.id)
        case .finding(let f): CaseFindingView(workspace: workspace, findingID: f.id)
        case .conflict(let c): CaseConflictView(workspace: workspace, caseID: link.caseID, conflictID: c.id)
        case .enquiry(let e):
            if let c = e.conflictID { CaseConflictView(workspace: workspace, caseID: link.caseID, conflictID: c) } else { CaseConflictsView(workspace: workspace, caseID: link.caseID) }
        case .evidence(let e): EvidenceDetailView(workspace: workspace, evidenceID: e.id)
        case .flag(let f): List { FlagCompare(workspace: workspace, flag: f) {} }
        case .chronology: CaseChronologyView(workspace: workspace, caseID: link.caseID)
        }
    }
}

/// A focused map: the records around the next action (phone: their neighbours; iPad: two steps), drawn on a circle.
struct CaseMapView: View {
    let map: CaseBoardMap
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            let points = positions(in: geo.size)
            ZStack {
                Path { p in
                    for e in map.edges {
                        guard let a = points[e.from], let b = points[e.to] else { continue }
                        p.move(to: a); p.addLine(to: b)
                    }
                }
                .stroke(.secondary.opacity(0.5), lineWidth: 1)
                ForEach(map.nodes) { n in
                    if let pt = points[n.id] {
                        Text(n.label).font(.caption2).lineLimit(2).frame(maxWidth: 110).padding(4)
                            .background(RoundedRectangle(cornerRadius: 6).fill(color(n.kind).opacity(0.18)))
                            .position(pt)
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(ViewerText.text("map.a11y", "Map of the records around the next action. The same is available as a list."))
    }

    private func positions(in size: CGSize) -> [UUID: CGPoint] {
        var out: [UUID: CGPoint] = [:]
        let n = max(map.nodes.count, 1)
        let r = min(size.width, size.height) / 2 - 30
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        for (i, node) in map.nodes.enumerated() {
            let angle = Double(i) / Double(n) * 2 * Double.pi
            out[node.id] = n == 1 ? c : CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
        }
        return out
    }

    private func color(_ k: CaseLinkKind) -> Color {
        switch k {
        case .finding: return .green
        case .conflict: return .orange
        case .request, .requestItem: return .blue
        case .evidence: return .gray
        default: return .purple
        }
    }
}

struct CaseMapList: View {
    let map: CaseBoardMap
    var body: some View {
        List(map.nodes) { n in
            VStack(alignment: .leading) {
                Text(n.label)
                let linked = map.edges.filter { $0.from == n.id || $0.to == n.id }.count
                Text(ViewerText.format("map.links", "%1$@ link(s)", String(linked))).font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(ViewerText.text("work.map", "Map"))
    }
}
#endif
