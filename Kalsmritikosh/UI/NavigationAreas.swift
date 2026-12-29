//
//  NavigationAreas.swift
//  Kalsmritikosh
//
//  Navigation merge (Core and Add-On Scope 2026-11-06, §3): the Evidence, Search and Outputs areas, the
//  More tools list and the notice a screen shows when its optional pack is off. Each area hosts the
//  existing screens unchanged; what is new is the line at the top that says whether the person is working
//  in the open case or in the whole library, and (in Search) which of the two is searched or asked.
//  The rules behind the words are in NavigationMap.swift.
//

import SwiftUI
import os

// MARK: - The open case

/// The open case's title and document counts, read from the ledger by id (the preference holds the id only).
@MainActor @Observable
final class ActiveCaseModel {
    private(set) var caseID: UUID?
    private(set) var workspaceID: UUID?
    private(set) var facts: ContextLabel.CaseFacts?
    /// The open case could not be read (the label says so instead of claiming the whole library).
    private(set) var loadError: String?
    /// The case last open is no longer in this ledger (erased, or the sample ledger is open).
    private(set) var missing = false
    private(set) var loaded = false
    /// Gap review E01 — the case the last read was for, and what came of it (nil: no case asked for).
    private(set) var outcome: Outcome?
    /// Gap review E01 — each read's number: a slower earlier read that finishes last is discarded, never shown.
    private var generation = 0

    enum Outcome: Equatable { case ready(UUID), missing(UUID), unreadable(UUID) }

    /// What a case read gives the Search area: the case's workspace and its facts (nil: not in the ledger).
    struct Read: Sendable {
        let workspaceID: UUID
        let facts: ContextLabel.CaseFacts
    }

    func load(_ app: AppState, raw: String) async {
        guard let id = ActiveCaseContext.caseID(raw: raw) else {
            await load(raw: raw) { _ in nil }
            await app.notePriorityCase(nil)
            return
        }
        // Speed PERF-36 torrent (owner 2026-11-23) — not tested yet: the open case's documents go first in every queue.
        Task { await app.notePriorityCase(id) }
        let repo = app.investigationCases
        await load(raw: raw) { id in
            guard let repo else { throw CaseReadUnavailable() }
            guard let record = try await repo.fetch(caseID: id) else { return nil }
            return Read(workspaceID: record.caseHeader.workspaceID,
                        facts: .init(title: record.caseHeader.title, inScope: record.authorizedSourceRefs.count,
                                     excluded: record.excludedSourceRefs.count, closed: record.caseHeader.status == .closed))
        }
    }

    struct CaseReadUnavailable: Error {}

    /// The read itself, with the fetch given (tests pass a stub). Only the latest call's result is kept.
    func load(raw: String, fetch: @escaping (UUID) async throws -> Read?) async {
        generation += 1
        let mine = generation
        loaded = false; loadError = nil; missing = false
        guard let id = ActiveCaseContext.caseID(raw: raw) else { clear(); outcome = nil; loaded = true; return }
        let result: Result<Read?, Error>
        do { result = .success(try await fetch(id)) } catch { result = .failure(error) }
        guard mine == generation else { return }   // a later read was asked for: this one is out of date
        defer { loaded = true }
        switch result {
        case .success(let read?):
            caseID = id; workspaceID = read.workspaceID; facts = read.facts; outcome = .ready(id)
        case .success(nil):
            clear(); missing = true; outcome = .missing(id)
        case .failure(let error):
            KalsmritikoshLog.ui.error("Open case read failed: \(error.localizedDescription, privacy: .public)")
            clear(); outcome = .unreadable(id)
            // Evidence and Outputs list the library either way; Search holds instead (SearchHoldPanel).
            loadError = String(localized: "The open case could not be read, so this shows the whole library.", bundle: L10n.bundle)
        }
    }

    private func clear() { caseID = nil; workspaceID = nil; facts = nil }
}

/// The line at the top of Evidence and Outputs: in a case (which, how many documents) or the whole library.
struct CaseContextBar: View {
    enum Area { case evidence, outputs }
    let area: Area
    let model: ActiveCaseModel
    let onNavigate: (Destination) -> Void
    /// UI review M11 (2026-12-18): one more line under the detail — on Evidence ▸ Sources, where the per-case work is kept
    /// (exhibit numbers, custody…), which had its own banner and a second "Open Cases" button.
    var note: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: model.facts == nil ? "books.vertical" : "folder.badge.person.crop")
                .foregroundStyle(model.facts == nil ? Color.secondary : Theme.brand)
            VStack(alignment: .leading, spacing: 2) {
                if let f = model.facts {
                    Text(ContextLabel.caseHeadline(f)).font(.callout.weight(.semibold))
                    Text(area == .evidence ? ContextLabel.evidenceDetail(f)
                         : "Saved answers, questions and notes below are the library's. This case's report and its exports are in its file ▸ Log & exports.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(ContextLabel.libraryHeadline).font(.callout.weight(.semibold))
                    Text(model.loadError ?? (model.missing ? String(localized: "The case last open is not in this library. \(ContextLabel.libraryDetail)", bundle: L10n.bundle) : ContextLabel.libraryDetail))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if let note {
                    Text(note)
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("nav.context.note")
                }
            }
            Spacer(minLength: 8)
            if let id = model.caseID {
                Button(area == .evidence ? "Open this case's evidence" : "Open this case's report and exports") {
                    ActiveCaseContext.prepareOpen(caseID: id, tab: (area == .evidence ? CaseFileTab.evidence : CaseFileTab.log).rawValue)
                    onNavigate(.cases)
                }
                .controlSize(.small)
            } else {
                Button("Open Cases") { onNavigate(.cases) }.controlSize(.small)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        #if !os(macOS)
        // iPhone/iPad: the whole height its wrapped lines need — the screen below was laid from a shorter bar and cut
        // its last line (2026-12-27).
        .fixedSize(horizontal: false, vertical: true)
        #endif
        .background(Theme.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nav.context")
    }
}

// MARK: - Evidence

/// Evidence: intake and review — Sources, Subjects, Reading quality and Reading progress, with the import queue. The
/// engine dashboard opens from Reading progress ▸ "Technical details…" (persona walk 2026-12-07).
struct EvidenceAreaView: View {
    @Environment(AppState.self) private var appState
    /// The section an old destination opens (nil: the section last used).
    let section: EvidenceSection?
    let onNavigate: (Destination) -> Void
    @AppStorage("kalsmritikosh.nav.evidenceSection", store: AppDefaults.store) private var lastSection = EvidenceSection.sources.rawValue
    @AppStorage(ActiveCaseContext.key, store: AppDefaults.store) private var activeRaw = ""
    @State private var context = ActiveCaseModel()
    @State private var showImportQueue = false

    private var current: EvidenceSection { section ?? EvidenceSection(rawValue: lastSection) ?? .sources }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                AreaHeaderRow {
                    Text("Evidence").font(.title2.bold())
                    Spacer()
                    if ProductModuleFlags.isEnabled(.importQueue), !appState.importQueue.items.isEmpty {
                        Button { showImportQueue = true } label: {
                            Label("Import queue (\(appState.importQueue.pendingCount))", systemImage: "list.bullet.rectangle")
                        }
                        .controlSize(.small)
                    }
                    Picker("Section", selection: Binding(get: { current }, set: { new in guard new != current else { return }; pick(new) })) {   // only a real change (iOS writes back)
                        ForEach(EvidenceSection.allCases) { Text($0.title).tag($0) }
                    }
                    .areaSectionPickerStyle()
                    .labelsHidden()
                    .accessibilityIdentifier("nav.evidence.section")
                }
                CaseContextBar(area: .evidence, model: context, onNavigate: onNavigate,
                               note: current == .sources ? EvidenceWords.current().caseWork : nil)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
            Divider()
            Group {
                switch current {
                case .sources: SourcesView()
                case .library: LibraryView()
                case .completeness: CompletenessView()
                case .live: ReadingProgressView(onNavigate: onNavigate)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .areaContentClipped()
        }
        .task(id: activeRaw) { await context.load(appState, raw: activeRaw) }
        .onAppear { if let section { lastSection = section.rawValue } }
        .sheet(isPresented: $showImportQueue) { ImportQueueView(queue: appState.importQueue).modifier(ConsentSheets(nested: true)) }
    }

    private func pick(_ s: EvidenceSection) {
        lastSection = s.rawValue
        onNavigate(s.destination)
    }
}

// MARK: - Outputs

/// Outputs: saved answers, saved questions, notes and work products; exports of the timeline, people or
/// documents; the open case's report is one click away in its file.
struct OutputsAreaView: View {
    @Environment(AppState.self) private var appState
    let section: OutputsSection?
    let onNavigate: (Destination) -> Void
    @AppStorage("kalsmritikosh.nav.outputsSection", store: AppDefaults.store) private var lastSection = OutputsSection.answers.rawValue
    @AppStorage(ActiveCaseContext.key, store: AppDefaults.store) private var activeRaw = ""
    @State private var context = ActiveCaseModel()
    @State private var showExports = false

    private var current: OutputsSection { section ?? OutputsSection(rawValue: lastSection) ?? .answers }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                AreaHeaderRow {
                    Text("Outputs").font(.title2.bold())
                    Spacer()
                    Picker("Section", selection: Binding(get: { current }, set: { new in guard new != current else { return }; pick(new) })) {   // only a real change (iOS writes back)
                        ForEach(OutputsSection.allCases) { Text($0.title).tag($0) }
                    }
                    .areaSectionPickerStyle()
                    .labelsHidden()
                    .accessibilityIdentifier("nav.outputs.section")
                }
                // GUI walk 2026-12-08: on its own row — beside the title and the four tabs it was cut to "…or docu…".
                Button { showExports = true } label: { Label("Export timeline, people or documents…", systemImage: "square.and.arrow.up") }
                    .controlSize(.small)
                    .help("CSV, Word and PDF, with a count first and a receipt beside the file. Case reports are exported from the case file.")
                    .accessibilityIdentifier("outputs.exportCenter")
                CaseContextBar(area: .outputs, model: context, onNavigate: onNavigate)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
            Divider()
            Group {
                switch current {
                case .answers: AnswersView()
                case .saved: SavedQueriesView()
                case .notebook: NotebookView()
                case .handoff: WorkProductHandoffView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .areaContentClipped()
        }
        .task(id: activeRaw) { await context.load(appState, raw: activeRaw) }
        .onAppear { if let section { lastSection = section.rawValue } }
        .sheet(isPresented: $showExports) {
            // The Export Center has its own Done (a second one here showed two, 2026-12-27).
            ExportCenterView()
                .environment(appState)
        }
    }

    private func pick(_ s: OutputsSection) {
        lastSection = s.rawValue
        onNavigate(s.destination)
    }
}

// MARK: - Search (with Ask)

/// Search: find words or ask a question, in the open case by default; the whole library only when chosen.
/// Case scope runs the case search (CaseSearchService, this case's documents only) and the case's Ask
/// (InvestigationAnswerService); library scope runs the archive search and the archive Ask.
struct SearchAreaView: View {
    @Environment(AppState.self) private var appState
    let mode: SearchMode
    let onNavigate: (Destination) -> Void
    @AppStorage(ActiveCaseContext.key, store: AppDefaults.store) private var activeRaw = ""
    @State private var context = ActiveCaseModel()
    /// Starts from the stored case id at once, so a query handed over from the header search box is never
    /// run on the library before the case is known.
    @State private var state = SearchAreaState(activeCase: ActiveCaseContext.caseID())
    /// A query typed into the header box while searching a case (the case search runs it).
    @State private var caseSeed: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                #if os(macOS)
                HStack(spacing: 12) {
                    Text("Search").font(.title2.bold())
                    modePicker.fixedSize()
                    Spacer()
                    if context.facts != nil, state.activeCase != nil {
                        scopePicker.fixedSize()
                    } else {
                        Label("Whole library", systemImage: "books.vertical").font(.caption).foregroundStyle(.secondary)
                    }
                }
                #else
                // iPhone and iPad: the title and Find/Ask on one row, where to look on the next (a title and two segmented
                // choices that may not shrink do not fit across a phone — that layout never settled, 2026-12-27).
                HStack(spacing: 12) {
                    Text("Search").font(.title2.bold())
                    Spacer(minLength: 8)
                    modePicker.fixedSize()   // iPad: it stretched to 988 pt
                }
                if context.facts != nil, state.activeCase != nil {
                    scopePicker
                } else {
                    Label("Whole library", systemImage: "books.vertical").font(.caption).foregroundStyle(.secondary)
                }
                #endif
                Text(detailLine)
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("nav.search.detail")
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .areaContentClipped()
        }
        .task(id: activeRaw) {
            let id = ActiveCaseContext.caseID(raw: activeRaw)
            state.caseChanged(id)
            await reload()
        }
        .onAppear(perform: takePendingQuery)
        .onChange(of: appState.pendingSearchQuery) { _, _ in takePendingQuery() }
        .onChange(of: appState.pendingSearchHandoff) { _, _ in takePendingQuery() }
        .onChange(of: appState.pendingAskQuestion) { _, _ in takePendingQuery() }
    }

    /// Find words or Ask a question.
    private var modePicker: some View {
        Picker("Mode", selection: Binding(get: { mode }, set: { new in guard new != mode else { return }; onNavigate(new == .ask ? .ask : .search) })) {
            ForEach(SearchMode.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("nav.search.mode")
    }

    /// This case or the whole library (shown while a case is open).
    private var scopePicker: some View {
        Picker("Look in", selection: Binding(get: { state.scope.caseID != nil }, set: { inCase in
            // Only a real change: iOS's segmented control can write its current value back while it is set up, and
            // re-running narrow()/widen() then re-rendered the picker without end (2026-12-27).
            guard inCase != (state.scope.caseID != nil) else { return }
            if inCase { state.narrow() } else { state.widen() }
        })) {
            Text("This case").tag(true)
            Text("Whole library").tag(false)
        }
        .pickerStyle(.segmented)
        .help("“This case” looks only in “\(context.facts?.title ?? "")”. “Whole library” looks in every document you added.")
        .accessibilityIdentifier("nav.search.scope")
    }

    /// The scope used: the case scope stays the case scope (held or loading); the library only when no case is open or
    /// the person chose it.
    private var effectiveScope: SearchScope { state.scope }

    private var detailLine: String {
        if let hold = state.hold { return SearchHoldText.line(hold, mode: mode) }
        return ContextLabel.searchDetail(effectiveScope, mode: mode, caseTitle: context.facts?.title)
    }

    @ViewBuilder
    private var content: some View {
        if let hold = state.hold {
            SearchHoldPanel(hold: hold, query: state.waiting?.query, caseTitle: context.facts?.title,
                            onRetry: retry, onChooseCase: chooseCase, onWiden: { state.widen(); takePendingQuery() })
        } else {
            scopedContent
        }
    }

    @ViewBuilder
    private var scopedContent: some View {
        switch (effectiveScope, mode) {
        case (.activeCase(let id), .find):
            if context.caseID == id, state.caseReady {
                CaseSearchPanel(caseID: id, actor: InvestigatorProfile.name, closed: context.facts?.closed ?? false,
                                embedded: true, seed: $caseSeed) {}
                    .id(id)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case (.activeCase(let id), .ask):
            if context.caseID == id, state.caseReady, let ws = context.workspaceID, let facts = context.facts {
                AskView(caseScope: AskCaseScope(caseID: id, workspaceID: ws, title: facts.title))
                    .id(id)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case (.library, .find):
            SearchView()
        case (.library, .ask):
            AskView()
        }
    }

    private func retry() {
        guard let target = state.retry() else { return }
        if ActiveCaseContext.caseID(raw: activeRaw) == target {
            Task { await reload() }
        } else {
            activeRaw = target.uuidString   // the case the query was asked in: the task above reads it
        }
    }

    /// Gap review E01: a case that is gone or unreadable HOLDS the search (Retry / Choose case / Search whole library);
    /// nothing widens to the library and nothing handed over is run until the person chooses.
    private func reload() async {
        await context.load(appState, raw: activeRaw)
        switch context.outcome {
        case .ready(let c)?: state.caseLoaded(c)
        case .missing(let c)?: state.caseLoadFailed(c, missing: true)
        case .unreadable(let c)?: state.caseLoadFailed(c, missing: false)
        case nil: break
        }
        takePendingQuery()
    }

    private func chooseCase() {
        state.chooseCase()
        onNavigate(.cases)
    }

    /// Gap review E01 — every query handed to Search: one carrying its case (the case's Ask sheet, the header box, the menu
    /// bar), or a plain one from a library screen. A plain query or question in a case scope runs in the case; in the library
    /// scope the library screens take it themselves. Held queries stay unsubmitted.
    private func takePendingQuery() {
        if let h = appState.pendingSearchHandoff {
            appState.pendingSearchHandoff = nil
            state.receive(h)
        }
        if state.scope.caseID != nil {
            if let q = appState.pendingSearchQuery?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
                appState.pendingSearchQuery = nil
                state.receive(SearchHandoff(caseID: nil, query: q, mode: .find))
            }
            // A question for the case's Ask is taken by it once the case is read; until then (or while held) it waits here.
            if state.hold != nil || !state.caseReady, let q = appState.pendingAskQuestion, !q.isEmpty {
                appState.pendingAskQuestion = nil
                state.receive(SearchHandoff(caseID: nil, query: q, mode: .ask))
            }
        }
        guard let ready = state.release(mode: mode) else { return }
        switch (state.scope, ready.mode) {
        case (.activeCase, .find): caseSeed = ready.query
        case (_, .ask): appState.pendingAskQuestion = ready.query
        case (.library, .find): appState.pendingSearchQuery = ready.query
        }
    }
}

/// Gap review E01 — the words of a held search.
enum SearchHoldText {
    static func line(_ hold: SearchHold, mode: SearchMode) -> String {
        switch hold {
        case .missing:
            return CaseContextText.text("search.hold.missing.line", "The case this search is for is not in this library. Nothing was searched; your search is kept until you choose.")
        case .unreadable:
            return CaseContextText.text("search.hold.unreadable.line", "The case this search is for could not be read. Nothing was searched; your search is kept until you choose.")
        case .caseSwitched:
            return CaseContextText.text("search.hold.switched.line", "This search was started in another case than the one open now. Nothing was searched; your search is kept until you choose.")
        }
    }
}

/// Gap review E01 — what Search shows instead of results while a case search is held: the kept query (not run), why, and
/// the three choices. No library results, answers or suggestions are shown here.
struct SearchHoldPanel: View {
    let hold: SearchHold
    let query: String?
    let caseTitle: String?
    let onRetry: () -> Void
    let onChooseCase: () -> Void
    let onWiden: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(CaseContextText.text("search.hold.title", "Your search is waiting"), systemImage: "pause.circle")
                .font(.headline)
            if let query, !query.isEmpty {
                Text(String(format: CaseContextText.text("search.hold.query", "Kept, not run: “%@”"), query))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("nav.search.hold.query")
            }
            if let caseTitle, hold == .unreadable || hold == .missing {
                Text(String(format: CaseContextText.text("search.hold.case", "Case: %@"), caseTitle)).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button(CaseContextText.text("search.hold.retry", "Retry"), action: onRetry)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("nav.search.hold.retry")
                Button(CaseContextText.text("search.hold.choose", "Choose case…"), action: onChooseCase)
                    .accessibilityIdentifier("nav.search.hold.choose")
                Button(CaseContextText.text("search.hold.widen", "Search whole library"), action: onWiden)
                    .accessibilityIdentifier("nav.search.hold.widen")
            }
            Text(CaseContextText.text("search.hold.note", "“Search whole library” looks in every document you added, not only one case."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nav.search.hold")
    }
}

// MARK: - Merged screens (Track B)

/// One screen holding several former screens as its parts (MergedScreen): the name, a picker of the parts and one line
/// saying what the chosen part shows, then that part — the former screen, unchanged. Choosing a part navigates to its own
/// destination, so Back/Forward and recent screens record it.
struct MergedScreenView: View {
    let screen: MergedScreen
    let part: Destination
    let onNavigate: (Destination) -> Void
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    @Environment(\.personaOverride) private var personaOverride

    private var title: String {
        _ = personaRaw
        // Professional Jobs keeps the profession's own name for it ("Guided steps" for one's own dispute).
        if screen == .work { return Destination.work.personaTitle(ShellWords.for(PersonaEveryday.resolve(personaOverride))) }
        // UI review M10 (2026-12-18): the page opened from the sidebar's Review row is headed "Review", as the row is named.
        if screen == .attention { return Destination.review.title }
        return screen.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                AreaHeaderRow {
                    Text(title).font(.title2.bold())
                    Spacer()
                    Picker("Part", selection: Binding(get: { part }, set: { new in guard new != part else { return }; onNavigate(new) })) {   // only a real change (iOS writes back)
                        ForEach(screen.parts) { Text(MergedScreen.partTitle($0)).tag($0) }
                    }
                    .areaSectionPickerStyle()
                    .labelsHidden()
                    .accessibilityLabel("Part of \(title)")
                    .accessibilityIdentifier("nav.merged.\(screen.rawValue).part")
                }
                Text(part.blurb)
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .areaContentClipped()
        }
        // GUI walk 2026-12-09: `.contain` keeps the parts' own identifiers (the picker's nav.merged.<screen>.part was
        // overwritten by this container's identifier, so a walk could not find it).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nav.merged.\(screen.rawValue)")
    }

    @ViewBuilder private var content: some View {
        switch part {
        case .timeline: TimelineView()
        case .history: HistoryView()
        case .story: CaseStoryView()
        case .dossier: DossierView()
        case .explore: ExplorerView()
        case .connections: ConnectionFinderView()
        case .review: ReviewView()
        case .insights: InsightsView()
        case .changes: ChangesView()
        case .findings: FactStatusView()
        case .assertions: AssertionsView()
        case .work: PersonaJobsView()
        case .workCenter: WorkCenterView(onNavigate: onNavigate)
        case .registers: RegistersView()
        default: EmptyView()   // not a part of any merged screen (the router never sends one here)
        }
    }
}

// MARK: - More tools

/// Every specialist screen, grouped by the work it supports. None is needed for an ordinary case.
struct MoreToolsView: View {
    let onNavigate: (Destination) -> Void
    /// Track B (owner 2026-12-06, "combine or simplify"): specialist and duplicate screens are listed only on request;
    /// every one stays one click away here and in the ⌘K palette.
    @AppStorage(MoreToolsView.showAllKey, store: AppDefaults.store) private var showAll = false
    static let showAllKey = "kalsmritikosh.moreTools.showAll"
    /// Persona walk 2026-12-07: the screens this profession opens most come first, in its own words.
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    @Environment(\.personaOverride) private var personaOverride

    /// Screens most investigations never need, or that repeat a view the case already has (the case's own timeline,
    /// people, review and work); listed under "Show all tools".
    /// Track B (2026-12-09): History, Case Story, Explore, Connections, Assertions, Insights, What Changed, Work Center
    /// and Logs & Trackers were listed here until they became parts of a merged screen (MergedScreen); they are not
    /// listed on their own any more.
    static let specialist: Set<Destination> = [
        .dataLab, .reasoning, .rsStudio, .gnStudio, .inStudio, .dsStudio,
        .citations, .convert, .knowledge, .trends, .freshness, .query, .sutra, .sopBoard,
    ]

    static func listed(_ items: [Destination], showAll: Bool) -> [Destination] {
        // Track B (2026-12-09): a screen merged into another is listed once, as the merged screen (its host).
        let merged = items.filter { d in MergedScreen.of(d).map { $0.host == d } ?? true }
        return showAll ? merged : merged.filter { !specialist.contains($0) }
    }

    /// Whether a destination is reached from the list: listed itself, or a part of a merged screen that is listed.
    static func reachable(_ d: Destination, in listed: Set<Destination>) -> Bool {
        listed.contains(MergedScreen.of(d)?.host ?? d)
    }

    /// Persona walk follow-up 2026-12-08: the full list leaves out the screens already listed under "Your everyday tools"
    /// just above it, so no screen is listed twice ("Compare documents" and "Compare Documents"). Every screen stays
    /// reachable: from the everyday list, the full list and the ⌘K palette.
    static func fullList(_ items: [Destination], showAll: Bool, everyday: Set<Destination>) -> [Destination] {
        listed(items, showAll: showAll).filter { !everyday.contains($0) }
    }

    /// The full list's names in everyday words (Destination.plainNames; the palette finds both names).
    static var plainNames: [Destination: String] { Destination.plainNames }

    /// The name the full list shows for a screen: its everyday name, the persona's name for it, else its own.
    static func listName(_ dest: Destination, _ words: ShellWords) -> String {
        if let m = MergedScreen.of(dest), m.host == dest { return m == .work ? dest.personaTitle(words) : m.title }
        return plainNames[dest] ?? dest.personaTitle(words)
    }

    /// The line under a screen's name: a merged screen says what all its parts show.
    static func listBlurb(_ dest: Destination) -> String {
        if let m = MergedScreen.of(dest), m.host == dest { return m.blurb }
        return dest.blurb
    }

    private var everydaySet: Set<Destination> { Set(PersonaEveryday.dailyTools(persona).map(\.destination)) }

    /// The groups and screens the list shows, leaving out `everyday` (L2 surface counts: LovableProgramTests.l2SurfaceCounts).
    static func groups(showAll: Bool, everyday: Set<Destination> = []) -> [(group: Destination.Group, items: [Destination])] {
        Destination.Group.allCases.compactMap { g in
            let all = g == .system ? g.items.filter { ![.settings, .guide, .moreTools].contains($0) } : g.items
            let items = fullList(all, showAll: showAll, everyday: everyday)
            return (g.inMoreTools && !items.isEmpty) ? (g, items) : nil
        }
    }

    /// How many screens wait under "Show all tools", leaving out `everyday`.
    static func hiddenCount(everyday: Set<Destination> = []) -> Int {
        Destination.Group.allCases.filter(\.inMoreTools).flatMap(\.items).filter { specialist.contains($0) && !everyday.contains($0) }.count
    }

    private var groups: [(group: Destination.Group, items: [Destination])] { Self.groups(showAll: showAll, everyday: everydaySet) }
    private var hiddenCount: Int { Self.hiddenCount(everyday: everydaySet) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Everything else").font(.title2.bold())
                    Text(words.noun.everythingElseLead())
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                everyday
                ForEach(groups, id: \.group) { entry in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.group.title).font(.headline)
                        Text(entry.group.blurb).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
                            ForEach(entry.items) { dest in row(dest) }
                        }
                    }
                }
                Button(showAll ? "Show fewer tools" : "Show all tools (\(hiddenCount) more)") { showAll.toggle() }
                    .accessibilityIdentifier("nav.moreTools.showAll")
                    .help(showAll ? "Lists only the tools most investigations use."
                                  : "Also lists the specialist screens and those that repeat a view each case already has. Nothing is removed; each is also in the ⌘K palette.")
            }
            .padding(20)
            .frame(maxWidth: 980, alignment: .leading)
        }
        .accessibilityIdentifier("nav.moreTools")
    }

    private var persona: WorkPersona { _ = personaRaw; return PersonaEveryday.resolve(personaOverride) }
    private var words: ShellWords { ShellWords.for(persona) }

    /// The screens this profession opens most, named the way it names them; each is also in the full list below.
    private var everyday: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your everyday tools").font(.headline)
            // iPhone has no ⌘K palette to point to.
            Text(PlatformDevice.isPhone
                 ? "The screens your work uses most, named the way you would name them. The full list below holds the rest."
                 : "The screens your work uses most, named the way you would name them. The full list below holds the rest; every screen is also in the ⌘K palette.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
                ForEach(PersonaEveryday.dailyTools(persona), id: \.self) { tool in
                    row(tool.destination, name: tool.name, what: tool.what, id: "nav.moreTools.everyday.\(tool.destination.rawValue)")
                }
            }
        }
        .accessibilityIdentifier("nav.moreTools.everyday")
    }

    private func row(_ dest: Destination, name: String? = nil, what: String? = nil, id: String? = nil) -> some View {
        let title = name ?? Self.listName(dest, words), blurb = what ?? Self.listBlurb(dest)
        return Button { onNavigate(dest) } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: dest.icon).foregroundStyle(Theme.brand).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(title).font(.callout.weight(.medium))
                        if let hint = dest.shortcutHint { Text(hint).font(.caption2.monospaced()).foregroundStyle(.tertiary) }
                    }
                    Text(blurb).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title == dest.title ? "\(dest.title) — \(dest.blurb)" : "\(title) — opens \(dest.title). \(blurb)")
        .accessibilityIdentifier(id ?? "nav.moreTools.\(dest.rawValue)")
    }
}

// MARK: - A screen whose optional pack is off

/// The screen of an optional pack opens either way — work made with it stays readable — and, with the pack
/// off, says so at the top with the way to turn it on.
struct PackGatedScreen<Content: View>: View {
    let dest: Destination
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            if let text = PackNotice.text(for: dest) {
                HStack(spacing: 10) {
                    Image(systemName: "puzzlepiece.extension").foregroundStyle(.orange)
                    Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(PackNotice.remedy) {
                        NotificationCenter.default.post(name: .kalsmritikoshPaletteEntry, object: "set.modules")
                    }
                    .controlSize(.small)
                    .accessibilityIdentifier("nav.pack.turnOn")
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.10))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("nav.pack.off")
                Divider()
            }
            content
        }
    }
}

/// An area's title row (Evidence, Outputs, Search…): one row, as on the Mac. On iPhone and iPad the row scrolls
/// sideways when it is wider than the screen (a phone cannot hold a title and two segmented choices side by side).
/// Two earlier iOS variants — stacked by size class, then a custom wrapping layout — looped while a screen slid in
/// (2026-12-27); a plain row in a horizontal scroll view is the platform's own stable pattern.
struct AreaHeaderRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(macOS)
        HStack(spacing: 12) { content() }
        #else
        // iPhone/iPad: the row when it fits, else its parts one under the other (2026-12-27). Not a sideways scroll view:
        // it took more height than its row and the taps below it (Outputs' "Export…" never answered), and it hid
        // picker choices off screen.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content() }
            VStack(alignment: .leading, spacing: 8) { content() }
                .fixedSize(horizontal: false, vertical: true)
        }
        #endif
    }
}

extension View {
    /// An area's screen below its header: on iPhone/iPad clipped to its own frame — a scroll view's top edge effect
    /// (iOS 26) drew a frosted band over the header's last line and took its taps (2026-12-27). Unchanged on the Mac.
    @ViewBuilder
    func areaContentClipped() -> some View {
        #if os(macOS)
        self
        #else
        clipped()
        #endif
    }

    /// An area's section picker: segmented on the Mac and iPad; on iPhone a menu, since four or five segments are wider
    /// than the screen (Evidence 508 pt, Outputs 484 pt on a 402 pt iPhone).
    @ViewBuilder
    func areaSectionPickerStyle() -> some View {
        #if os(macOS)
        pickerStyle(.segmented).fixedSize()
        #else
        if PlatformDevice.isPhone {
            pickerStyle(.menu).fixedSize()
        } else {
            pickerStyle(.segmented).fixedSize()
        }
        #endif
    }
}
