//
//  CaseMapWorkspaceView.swift
//  Kalsmritikosh
//
//  Living case map, M2 (plan §4): the case's working view when "Case maps" is on (the default since 2026-11-15).
//  • A header that stays put: title, stage, the question (expandable), what the app could read, and counts
//    that open the matching items; "What changed", "Next action", "Search this case", "Return to overview".
//  • The manual view strip: Overview, Questions, People, Chronology, Findings, Changes and saved views;
//    Previous/Next and keys; it never moves on its own. A breadcrumb and Back to the previous focus.
//  • The map or the equivalent list (same filters, same selection, same inspector), and one inspector.
//  Opening, panning or switching views reads the ledger only: nothing is sent anywhere.
//  M6–M8: "What changed" opens the case's change feed; "History" the recorded states (read-only, with an
//  obvious "Return to current"); "Readiness" the explicit work states; "Export" goes through CaseOutputService
//  only (CaseMapExportRoutes). Locking the app clears what is shown and drops late loads.
//

import SwiftUI
import os

struct CaseMapWorkspaceView: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var service: CaseMapService?
    @State private var questionExpanded = false
    /// GUI walk 2026-12-10 — the workspace's height, measured; a short window folds the header so the map has room.
    @State private var workspaceHeight: CGFloat = 2000
    /// The person opened the folded case details.
    @State private var detailsOpen = false
    @State private var showChanges = false
    @State private var showLegend = false
    @State private var savingView = false
    @State private var newViewName = ""
    @State private var confirmArrange: CaseMapWorkspaceModel.ArrangeScope?
    @State private var openSource: CitationOpenTarget?
    @State private var openedPassage: OpenedSource?
    @State private var feedService: CaseChangeFeedService?
    @State private var historyService: CaseHistoryService?
    @State private var showHistory = false
    @State private var showReadiness = false
    @State private var exportStatus: String?
    @State private var lock = AppLock.shared
    @State private var showCoverage = false
    @State private var firstUse = CaseMapFirstUse.shouldShow(AppDefaults.store)
    /// S12 — the case tools sheet (automation, AI assistant, money, people and roles, patterns, history set, briefings, exchange).
    @State private var tools: CaseMapTool?
    /// Case plan 2026-11-16 (MAP-13): "What haven't we considered?" for the whole case.
    @State private var methodReview: CaseMethodReviewTarget?
    /// Speed PERF-31 (owner 2026-11-23) — not tested yet. The pending coalesced reload.
    @State private var pendingReload: Task<Void, Never>?
    /// Map story P5 — "Draw the story": the sheet's phase (nil: closed), and what the map showed before the press.
    @State private var drawPhase: CaseMapDrawStoryPhase?
    @State private var drawBefore: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var findFocused: Bool

    private var map: CaseMapWorkspaceModel { model.map }
    private var repository: CaseMapRepository? { service?.repository }

    /// GUI walk D2 — the workspace hard-framed to the real space (macOS 26 split-view sizing, as RootView pins Ask):
    /// the GeometryReader passes no minimum or ideal size upwards, and the workspace is laid out at exactly that size,
    /// top-aligned and clipped, so nothing can be drawn above or below the window.
    static func pinned(model: CaseFileModel, s: CaseFileSnapshot) -> some View {
        ViewportPinned { CaseMapWorkspaceView(model: model, s: s) }.clipped()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            strip
            Divider()
            content
            Divider()
            footer
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { workspaceHeight = $0 }
        // M9 — Reduce Motion: no animated transition anywhere in the map workspace.
        .transaction { t in if reduceMotion { t.animation = nil; t.disablesAnimations = true } }
        .task(id: model.caseID) { await start() }
        // Map history — closing the map (or opening another case) ends the case's burst: its version is recorded now.
        .onDisappear { map.cancelPending(); let id = model.caseID; Task { await CaseVersionScheduler.shared.flush(id) } }
        // Speed PERF-31 (owner 2026-11-23) — not tested yet. The three triggers share one debounced reload: a change that
        // moves several of them at once reads the case once.
        .onChange(of: model.snapshot?.actions.count) { _, _ in scheduleReload() }
        .onChange(of: model.review.items) { _, _ in scheduleReload() }
        .onChange(of: model.requests.map(\.request.revision)) { _, _ in scheduleReload() }
        .sheet(item: $methodReview) { t in
            CaseMethodReviewSheet(target: t, actor: model.actor, closed: model.snapshot?.caseHeader.status == .closed) { methodReview = nil }
                .modifier(ConsentSheets(nested: true))
        }
        .sheet(isPresented: $showChanges) {
            CaseChangeFeedPanel(map: map, feedService: feedService, actor: model.actor) { showChanges = false }
        }
        .sheet(isPresented: $showHistory) {
            CaseHistoryPanel(map: map, history: historyService, caseID: model.caseID, actor: model.actor) { showHistory = false }
        }
        .sheet(isPresented: $showReadiness) {
            CaseReadinessPanel(readiness: readiness, select: { _ = map.reveal($0) }) { showReadiness = false }
        }
        // M8 — locking the app clears the case, the inspector's content, the feed and any recorded state, and
        // drops whatever is still loading; unlocking reads the case again.
        .onChange(of: lock.locked) { _, locked in
            if locked {
                Task { await CaseVersionScheduler.shared.flushAll() }
                showChanges = false; showHistory = false; showReadiness = false
                openSource = nil; openedPassage = nil
                map.closeOut()
            } else {
                map.reopenAfterLock()
                Task { await reload() }
            }
        }
        .sheet(isPresented: Binding(get: { map.briefRequested }, set: { map.briefRequested = $0 })) {
            CaseMapBriefPanel(model: model, service: service) { map.briefRequested = false }
        }
        // S3 — a saved view that opened into its frames puts the frame's positions up.
        .onChange(of: map.activeFrameKey) { _, _ in Task { await map.syncFramePlacements(service) } }
        .sheet(isPresented: $savingView) { saveViewSheet }
        // Map story P5 — "Draw the story" and what it drew.
        .sheet(isPresented: Binding(get: { drawPhase != nil }, set: { if !$0 { drawPhase = nil } })) {
            if let phase = drawPhase {
                CaseMapDrawStorySheet(title: words.drawStoryLabel, phase: phase,
                                      sendAndRun: { Task { await drawStoryAI(send: true) } },
                                      rulesOnly: { Task { await drawStoryAI(send: false) } },
                                      reviewOneByOne: { reviewSuggestions() },
                                      close: { finishDrawStory() })
                .modifier(ConsentSheets(nested: true))
            }
        }
        // Map story P4/P5 — the link editor when it is not opened from the map itself (correcting a suggestion from the details,
        // the list or the one-by-one review).
        .sheet(item: Binding(get: { map.linkEditor?.anchor == nil && !map.spatialFullScreen ? map.linkEditor : nil },
                             set: { map.linkEditor = $0 })) { request in
            if let p = map.projection {
                CaseMapLinkEditor(projection: p, caseID: model.caseID, request: request) { draft in
                    let mode = request.mode
                    Task {
                        await map.saveFromEditor(draft, mode: mode, repository: repository, actor: model.actor)
                        await reload()
                    }
                } cancel: { map.linkEditor = nil }
            }
        }
        // Owner decision 5 (2026-12-09) — after Auto-fill and after documents are added, the rules pass: the case is read again
        // and the new lines the records prove draw themselves in. Deterministic; nothing is sent.
        .onChange(of: CaseMapRulesPass.shared.requests[model.caseID]) { _, _ in Task { await rulesPass() } }
        .sheet(item: $tools) { t in
            CaseMapToolsPanel(model: model, projection: map.projection, service: service, tool: t,
                              close: { tools = nil; Task { await reload() } },
                              open: { id in tools = nil; _ = map.reveal(id) },
                              pathScope: map.result.map(CaseMapPathScope.init))
                .modifier(ConsentSheets(nested: true))
        }
        .sheet(item: $openSource) { target in CitationSourceSheet(target: target) { openSource = nil } }
        .sheet(item: $openedPassage) { opened in
            VStack(spacing: 0) {
                if let note = opened.note {
                    Label(note, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        .accessibilityIdentifier("caseMap.source.unavailable")
                }
                EvidenceViewer(citation: opened.citation)
                HStack { Spacer(); Button("Close") { openedPassage = nil }.keyboardShortcut(.cancelAction) }.padding(10)
            }
        }
        .confirmationDialog(arrangeTitle, isPresented: Binding(get: { confirmArrange != nil }, set: { if !$0 { confirmArrange = nil } })) {
            Button("Arrange") {
                if let scope = confirmArrange { Task { await map.arrange(scope, repository: repository) } }
                confirmArrange = nil
            }
            Button("Cancel", role: .cancel) { confirmArrange = nil }
        } message: {
            Text("Pinned items stay where they are. Undo puts every moved item back. No case record changes.")
        }
    }

    // MARK: Loading

    private func start() async {
        if service == nil { service = CaseMapServiceFactory.map(appState) }
        map.ai = appState.caseAIAssist
        // Deep dive batch 5 — "What changed" is read against this person's seen position from the first read.
        map.adoptViewer(model.actor)
        if let db = appState.database {
            if feedService == nil { feedService = CaseChangeFeedService(database: db) }
            if historyService == nil, let service { historyService = CaseHistoryService(database: db, map: service) }
        }
        // Map history (owner 2026-12-10) — every write the map makes (a move, an arrangement, a reset, a link) starts the case's
        // quiet period: one version per burst, and the audit chain sealed soon.
        let app = appState, caseID = model.caseID, actor = model.actor
        map.onWrite = { CaseVersionScheduler.shared.noteChange(app, caseID: caseID, actor: actor) }
        await reload()
        // S12 (HELP-01) — a case started from a question "with a team" opens on People and roles.
        if let t = CaseMapWorkspaceMemoryHint.take(caseID: model.caseID) { tools = t }
        // A version is due when the case changed since its newest one (changes made outside the map, or before this build).
        if map.liveProjection != nil, !lock.locked { CaseVersionScheduler.shared.noteChange(appState, caseID: model.caseID, actor: model.actor) }
    }

    /// Speed PERF-31 (owner 2026-11-23) — not tested yet. One reload 250 ms after the last trigger.
    func scheduleReload() {
        pendingReload?.cancel()
        pendingReload = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    /// Read the case again (the view, selection and positions are kept), then what changed.
    func reload() async {
        guard let service else { map.error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        guard !lock.locked else { return }
        await map.refresh(service)
        if let feedService { await map.refreshFeed(feedService) }
        await map.refreshCoverage(service.repository)
    }

    /// M7 — the readiness panel's states, from the same projection the map shows (the live case).
    private var readiness: CaseReadiness? {
        guard let p = map.liveProjection, let snap = model.snapshot else { return nil }
        return CaseReadiness.compute(projection: p, snapshot: snap, requests: model.requests, coverage: model.coverage)
    }

    // MARK: Map story P5 — Draw the story

    /// Pass A (the rules; no AI, nothing sent): read the case again. Then, when the AI may run here, show what it would read
    /// besides the documents and wait for the person's "Send and run"; otherwise say AI is off.
    func drawStory() async {
        drawBefore = Set(map.liveProjection?.links.map(\.id) ?? [])
        drawPhase = .running("Drawing the lines your records prove…")
        await reload()
        guard let ai = appState.caseAIAssist else { await finishSummary(.off("the AI assistant is not available on this Mac now")); return }
        do {
            let mode = try await ai.policy(caseID: model.caseID).policy.mode
            guard mode != .off else { await finishSummary(.off("the AI assistant is off in this case")); return }
        } catch {
            KalsmritikoshLog.ui.error("Draw the story: the case's AI policy could not be read: \(error.localizedDescription, privacy: .public)")
            await finishSummary(.off("the case's AI settings could not be read")); return
        }
        guard OneAI.isSetUp else { await finishSummary(.off("AI is not set up on this Mac (Settings ▸ Online)")); return }
        do {
            let lines = try await ai.outsideDocumentsPreview(caseID: model.caseID)
            drawPhase = .preview(lines.isEmpty ? ["Nothing besides the documents you allowed."] : lines)
        } catch {
            KalsmritikoshLog.ui.error("Draw the story: the preview could not be read: \(error.localizedDescription, privacy: .public)")
            await finishSummary(.failed(error.localizedDescription))
        }
    }

    /// Pass B, only after the person chose "Send and run" (or the records' lines only).
    func drawStoryAI(send: Bool) async {
        guard send else { await finishSummary(.rulesOnly); return }
        drawPhase = .running("The AI is reading the case for lines to suggest…")
        let focus = map.liveProjection.map(CaseMapDrawStory.focus) ?? []
        let outcome = await CaseMapDrawStory.runAI(appState.caseAIAssist, caseID: model.caseID, focus: focus, actor: model.actor)
        await reload()
        await finishSummary(outcome)
    }

    private func finishSummary(_ outcome: CaseMapDrawStory.AIOutcome) async {
        guard let p = map.liveProjection else { drawPhase = nil; return }
        drawPhase = .done(CaseMapDrawStory.summary(p, before: drawBefore, ai: outcome))
    }

    /// After the sheet: the new lines draw themselves in, and the Story opens if another view was showing.
    private func finishDrawStory() {
        let fresh: Set<String>
        if case .done(let s)? = drawPhase { fresh = s.newLines } else { fresh = [] }
        drawPhase = nil
        if !map.isStoryView { map.go(to: .builtIn(.story)) }
        if !reduceMotion, !fresh.isEmpty {
            map.beginDrawIn(fresh)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int(CaseMapMotionPlan.drawInDuration * 1000) + 100))
                map.finishDrawIn()
            }
        }
    }

    private func reviewSuggestions() {
        drawPhase = nil
        if let p = map.liveProjection { map.startSuggestionReview(CaseMapDrawStory.reviewOrder(p, includeUncited: map.showUnsupportedSuggestions)) }
    }

    /// Owner decision 5 — the rules pass after Auto-fill or after documents were added: read again, draw the new lines in.
    private func rulesPass() async {
        let before = Set(map.liveProjection?.links.map(\.id) ?? [])
        await reload()
        guard let p = map.liveProjection else { return }
        let fresh = Set(p.links.filter(CaseMapDrawStory.isRecordLine).map(\.id)).subtracting(before)
        if !fresh.isEmpty {
            map.notice = CaseMapRulesPass.notice(count: fresh.count, reason: CaseMapRulesPass.shared.reasons[model.caseID])
            if !reduceMotion {
                map.beginDrawIn(fresh)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(Int(CaseMapMotionPlan.drawInDuration * 1000) + 100))
                    map.finishDrawIn()
                }
            }
        }
    }

    // MARK: Header (stays visible)

    /// Persona walk follow-up 2026-12-08 — the case's persona words (the stage, "Search matter evidence").
    private var words: ShellWords { ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)) }

    private var header: some View {
        let counts = map.headerCounts
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                // CS6 (Deep Engineering §8.1) — the case's title and stage are shown once, in the case's own header above (the
                // walk found them three times: window, case header, map header). This row names the map and holds its commands.
                Label(CaseContextText.text("workspace.map.heading", "Case map"), systemImage: "map")
                    .font(.callout.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("case.map.heading")
                if !compactChrome {
                    // Explanatory metadata: with the case details, not in the folded row.
                    Text("Preview").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                        .help("The case map is a preview. The case sections stay available and hold the same records.")
                }
                Spacer()
                if map.loading { ProgressView().controlSize(.small) }
                if compactChrome {
                    // GUI walk 2026-12-10 — a short window: the header folds to this one row so the map keeps its room.
                    // CS3 (2026-12-10 renders): a long translated label ("Geschichte des Mandats zeichnen") was cut mid-word;
                    // the buttons keep their whole words, and fall back to their icons (VoiceOver still reads the words)
                    // when the row has no room for them.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            drawStoryButton.fixedSize()
                            toolsMenu
                        }
                        HStack(spacing: 8) {
                            drawStoryButton.labelStyle(.iconOnly)
                            toolsMenu.labelStyle(.iconOnly)
                        }
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                }
                if workspaceIsShort {
                    Button { detailsOpen.toggle() } label: {
                        Label(detailsOpen ? "Fewer case details" : "Case details", systemImage: detailsOpen ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .help(detailsOpen ? "Fold the case's question, counts and buttons so the map has more room."
                                      : "Show the case's question, counts and buttons (What changed, History, Readiness, Brief…). The window is short, so they are folded to give the map room.")
                    .accessibilityIdentifier("case.map.details")
                }
                Button { Task { await reload() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .help("Read the case again from the library. Nothing is sent anywhere.")
            }
            // Gap review E05 — one compact next action at every size: below 900 pt, where Case details folds, it stays here.
            if compactChrome {
                compactNextAction(compact: true)
                // The folded controls' keyboard shortcuts keep working.
                Button("What haven't we considered?") {
                    methodReview = CaseMethodReviewTarget(caseID: model.caseID, question: nil, title: map.projection?.title ?? "This case")
                }
                .keyboardShortcut("u", modifiers: [.command, .control])
                .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
                openToolsShortcut
            } else {
                fullHeaderDetails(counts)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, compactChrome ? 6 : 10)
    }

    /// The window is too short to give the map room under the whole header (GUI walk 2026-12-10: in a 720 pt window the map
    /// had about 250 pt, under three notes).
    private var workspaceIsShort: Bool { workspaceHeight < Self.shortWorkspaceHeight }
    /// The header is folded to one row: a short window, unless the person opened the case details.
    private var compactChrome: Bool { workspaceIsShort && !detailsOpen }
    /// Below this height of the map workspace, the header folds.
    static let shortWorkspaceHeight: CGFloat = 900

    private var drawStoryButton: some View {
        // Map story P5 — "Draw the story": the lines the records prove (no AI), then, on AI plans and under the case's AI
        // permission, the AI's suggestions — each waiting for the person.
        Button { Task { await drawStory() } } label: { Label(words.drawStoryLabel, systemImage: "wand.and.stars") }
            .caseMapControlHelp("Draw the story")
            .disabled(reason: map.isHistorical ? "A recorded state is read-only." : (map.liveProjection == nil ? "The map has not been read yet." : nil))
            .accessibilityIdentifier("case.map.drawStory.button")
    }

    private var toolsMenu: some View {
        // S12 — the case's services that had no screen, reachable by keyboard (⌃⌘T) and VoiceOver.
        // L2 (2026-12-08): the case persona's everyday tools first, every other tool one step away under
        // "More tools" — the same split as the tools sheet's list (it showed all nineteen in one flat menu).
        let persona = WorkProfile.persona(forCase: model.caseID)
        return Menu {
            ForEach(CaseMapTool.everyday(for: persona)) { t in
                Button { tools = t } label: { Label(t.title, systemImage: t.symbol) }
            }
            Divider()
            Menu("More tools") {
                ForEach(CaseMapTool.more(for: persona)) { t in
                    Button { tools = t } label: { Label(t.title, systemImage: t.symbol) }
                }
            }
        } label: { Label(words.toolsMenuLabel, systemImage: "wrench.and.screwdriver") }
            .fixedSize()
            .caseMapControlHelp("Case tools")
            .accessibilityIdentifier("case.map.tools")
    }

    private var openToolsShortcut: some View {
        // ⌃⌘T opens on the first everyday tool, so the sheet's "More tools" stays folded (it opened on
        // Automation, a More tool, which unfolded the whole list).
        let persona = WorkProfile.persona(forCase: model.caseID)
        return Button("Open case tools") { tools = CaseMapTool.everyday(for: persona).first ?? .found }
            .keyboardShortcut("t", modifiers: [.command, .control])
            .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
    }

    /// Gap review E05 — the next action with its reason (one line when the header is folded).
    private func compactNextAction(compact: Bool) -> some View {
        CaseCompactNextAction(model: model, compact: compact) { step in
            CaseNextNavigator.openChecked(step, model: model, app: appState, fromMap: true)
        }
        .buttonStyle(.borderless)
    }

    @ViewBuilder private func fullHeaderDetails(_ counts: CaseMapWorkspaceModel.HeaderCounts) -> some View {
            compactNextAction(compact: false)
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "questionmark.circle").foregroundStyle(.secondary).accessibilityHidden(true)
                if let q = map.projection?.question {
                    Text(q).font(.callout).lineLimit(questionExpanded ? nil : 1)
                        .fixedSize(horizontal: false, vertical: questionExpanded)
                    if q.count > 80 {
                        Button(questionExpanded ? "Less" : "More") { questionExpanded.toggle() }.buttonStyle(.borderless).font(.caption)
                    }
                } else {
                    Text("No question recorded yet — record it in Case sections ▸ Overview (purpose) or the intake summary.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 14) {
                if let coverage = model.coverage {
                    Label(coverage.summaryLine, systemImage: "doc.on.doc").font(.caption).lineLimit(1)
                        .help("What the app could read of this case's documents. Case sections ▸ Overview lists every document not read, with its reason.")
                } else {
                    Label("Reading coverage not loaded yet", systemImage: "doc.on.doc").font(.caption).foregroundStyle(.secondary)
                }
                countButton(String(localized: "\(counts.unresolvedQuestions) open questions", bundle: L10n.bundle), String(localized: "Open questions", bundle: L10n.bundle), counts.unresolvedQuestions, .questions, "questionmark.circle")
                countButton(String(localized: "\(counts.awaitingReview) awaiting review", bundle: L10n.bundle), String(localized: "Awaiting review", bundle: L10n.bundle), counts.awaitingReview, .review, "hourglass")
                countButton(String(localized: "\(counts.outstandingRequests) outstanding requests", bundle: L10n.bundle), String(localized: "Outstanding requests", bundle: L10n.bundle), counts.outstandingRequests, .requests, "tray.and.arrow.down")
                countButton(String(localized: "\(counts.overdueActions) overdue actions", bundle: L10n.bundle), String(localized: "Overdue actions", bundle: L10n.bundle), counts.overdueActions, .overdue, "exclamationmark.circle")
                Spacer()
            }
            // GUI walk 2026-12-08: the nine controls wrap onto a second line instead of being cut to "What…", "Hist…",
            // "Read…", "Next…" and "Retu…" in a 1,100 pt window.
            CaseMapWrappingRow(spacing: 8, lineSpacing: 6) {
                Button { showChanges = true } label: {
                    Label(whatChangedTitle, systemImage: "clock.arrow.circlepath")
                }
                .help("This case's changes since your seen position. Seeing them is not reviewing them.")
                Button { showHistory = true } label: { Label("Changes over time", systemImage: "calendar.badge.clock") }
                    .help("Every version of this case map, with what made each one: step through them on the map, see what changed between two, find where track was lost.")
                    .accessibilityIdentifier("case.map.changesOverTime")
                Button { showReadiness = true } label: { Label("Readiness", systemImage: "list.bullet.clipboard") }
                    .help("The state of the work — questions, evidence, review, requests, findings and tasks. No percentage.")
                Button { map.briefAnchor = nil; map.briefRequested = true } label: { Label("Brief", systemImage: "doc.richtext") }
                    .help("The case brief: purpose, scope, the recorded position, what is unresolved, contrary material, changes and next work — each opens on the map. Also your own brief, briefings and what changed since you were here.")
                Button { nextAction() } label: { Label("Next action", systemImage: "arrow.right.circle") }
                    .disabled(reason: model.glance?.nextStep == nil ? "No next step is recorded for this case." : nil)
                Menu {
                    Button("Find on this map") { findFocused = true }
                        .help("Finds items of this whole case on the map by their words, including collapsed groups. It does not look inside documents.")
                    Button(words.searchCaseLabel) { map.searchEvidenceRequested = true }
                        .help("Searches the text and recorded details of this case's documents, and says what it could not search.")
                } label: { Label(words.searchMenuLabel, systemImage: "magnifyingglass") }
                    .fixedSize()
                    .help("Choose: find items on this map, or search the case's documents.")
                Button { map.returnToOverview() } label: { Label("Return to overview", systemImage: "house") }
                Button {
                    methodReview = CaseMethodReviewTarget(caseID: model.caseID, question: nil, title: map.projection?.title ?? "This case")
                } label: { Label("What haven't we considered?", systemImage: "lightbulb") }
                    .keyboardShortcut("u", modifiers: [.command, .control])   // MAP-13
                    .caseMapControlHelp("What haven't we considered?")
                    .accessibilityIdentifier("case.map.methodReview")
                drawStoryButton
                toolsMenu
                openToolsShortcut
            }
            .buttonStyle(.bordered).controlSize(.small)
    }

    /// CS3c: `text` is the complete counted phrase (plural forms in the catalogue); `spoken` names the count for VoiceOver.
    private func countButton(_ text: String, _ spoken: String, _ n: Int, _ which: CaseMapWorkspaceModel.HeaderCount, _ symbol: String) -> some View {
        Button { map.open(which) } label: { Label(text, systemImage: symbol).font(.caption.monospacedDigit()) }
            .buttonStyle(.borderless)
            .help("Open these items in the list.")
            .accessibilityLabel(spoken)
            .accessibilityValue(String(n))
            .accessibilityHint(CaseMapSpoken.countHint())
    }

    private func nextAction() {
        guard let step = model.glance?.nextStep else { return }
        // The step is done in the case sections; the map is kept where it was (Back returns to it — gap review E05).
        CaseNextNavigator.openChecked(step, model: model, app: appState, fromMap: true)
    }

    // MARK: View strip, breadcrumb, Back

    private var strip: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button { map.step(-1) } label: { Label("Previous view", systemImage: "chevron.left") }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.leftArrow, modifiers: [.command, .control])
                    .help("Previous view (⌃⌘←)")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        let refs = map.strip
                        ForEach(Array(refs.enumerated()), id: \.element) { index, ref in
                            let selected = ref == map.view
                            Button { map.go(to: ref) } label: {
                                Label(map.title(ref), systemImage: symbol(ref)).font(.callout)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(selected ? Color.accentColor.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 1.5 : 0.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(CaseMapSpoken.stripLabel(map.title(ref)))
                            .accessibilityValue(CaseMapSpoken.stripValue(index: index, count: refs.count, selected: selected))
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                            .contextMenu {
                                if case .saved(let id) = ref, let repository {
                                    Button("Remove this saved view") { Task { await map.deleteSavedView(id, repository: repository) } }
                                }
                            }
                        }
                    }
                }
                Button { map.step(1) } label: { Label("Next view", systemImage: "chevron.right") }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.rightArrow, modifiers: [.command, .control])
                    .help("Next view (⌃⌘→)")
                Button("Save view…") { newViewName = ""; savingView = true }.controlSize(.small)
                Picker("Show as", selection: Binding(get: { map.presentation }, set: { map.showAs($0) })) {
                    ForEach(CaseMapWorkspaceModel.Presentation.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 300)
                .accessibilityLabel("Show as map, list, table or timeline")
                .help("The same records, selection and chosen range as a map, a list, a table or a timeline.")
            }
            HStack(spacing: 6) {
                Button { map.goBack() } label: { Label("Back", systemImage: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).controlSize(.small)
                    .disabled(reason: map.canGoBack ? nil : "Nothing to go back to yet.")
                    .keyboardShortcut("[", modifiers: [.command, .control])
                    .help("Back to the previous view and selection (⌃⌘[)")
                Button { map.goForward() } label: { Label("Forward", systemImage: "arrow.uturn.forward") }
                    .buttonStyle(.borderless).controlSize(.small)
                    .disabled(reason: map.canGoForward ? nil : "Nothing to go forward to.")
                    .keyboardShortcut("]", modifiers: [.command, .control])
                    .help("Forward to where Back left (⌃⌘])")
                Text(map.breadcrumb.joined(separator: " › ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityLabel(String(localized: "Location: \(map.breadcrumb.joined(separator: ", "))", bundle: L10n.bundle))
                Spacer()
                @Bindable var m = map
                // CS6 (Deep Engineering §8.2) — "Find on this map" is not "Search case records": its own icon (a scope, not
                // the magnifier over a page), its place in the map's strip, its own VoiceOver words and identifier.
                HStack(spacing: 4) {
                    Image(systemName: "scope").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Find on this map", text: $m.search)
                        .textFieldStyle(.roundedBorder)
                        .focused($findFocused)
                        .accessibilityLabel(Text("Find on this map"))
                        .accessibilityHint(CaseContextText.text("workspace.find.a11y.hint", "Finds items drawn on this map by their words. It does not search inside the documents; “%@” does.")
                            .replacingOccurrences(of: "%@", with: words.searchCaseLabel))
                        .accessibilityIdentifier("case.map.find")
                }
                .frame(maxWidth: 220)
                .help("Finds items of this whole case by their words, including those in collapsed groups. It does not search inside the documents.")
                Toggle("Waiting for me", isOn: $m.awaitingOnly).toggleStyle(.checkbox).controlSize(.small)
                    .help("Only items not reviewed yet, deferred, reopened or pending.")
            }
            if !map.frameStack.isEmpty { frameBar }
            else if map.isStoryView { storyLayoutRow }
            else { Text(map.baseKind.emphasis).font(.caption2).foregroundStyle(.secondary) }
            let held = map.collapsedMatches
            if !held.isEmpty {
                Button { _ = map.reveal(held[0]) } label: {
                    Label("\(held.count) matches are in collapsed groups — show the first", systemImage: "rectangle.expand.vertical")
                }
                .buttonStyle(.link).font(.caption)
                .help("Opens the group that holds it, selects it and centres the map on it. Nothing in the case changes.")
                .accessibilityIdentifier("case.map.revealCollapsedMatch")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    /// Map story P6 — the Story's layout, in the professions' own words (each profession opens on its own; the choice is kept
    /// for this case). Choosing one never moves the view by itself.
    private var storyLayoutRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Picker("Layout", selection: Binding(get: { map.storyKind }, set: { k in Task { await map.setStoryKind(k, service: service) } })) {
                ForEach(CaseMapStoryLayout.Kind.allCases) { k in Label(k.title, systemImage: k.symbol).tag(k) }
            }
            .pickerStyle(.menu).fixedSize()
            .accessibilityLabel("Story layout")
            .accessibilityValue(map.storyKind.title)
            .accessibilityIdentifier("case.map.storyLayout")
            .help("How the Story is laid out: Story, Money trail, Issues and proof, Claims and sources, Timeline, or Why it happened. Your own moves in each layout are kept apart from the other views.")
            if compactChrome {
                Text(map.storyKind.explanation).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    .help(map.storyKind.explanation)
            } else {
                Text(map.storyKind.explanation).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Smart-map M1 — the frame breadcrumb: the case map, then each frame opened; any level returns exactly to how it was.
    private var frameBar: some View {
        HStack(spacing: 4) {
            Image(systemName: "square.on.square").foregroundStyle(.secondary).accessibilityHidden(true)
            ForEach(map.frameTrail, id: \.depth) { level in
                if level.depth > 0 { Text("›").foregroundStyle(.secondary).accessibilityHidden(true) }
                if level.depth == map.frameStack.count {
                    Text(level.title).font(.caption.weight(.semibold)).lineLimit(1)
                        .accessibilityLabel("Frame \(level.depth): \(level.title), current")
                } else {
                    Button(level.depth == 0 ? "Case map" : level.title) { Task { await map.returnToFrame(depth: level.depth, service: service) } }
                        .buttonStyle(.link).font(.caption).lineLimit(1)
                        .help(level.depth == 0 ? "Back to the case map, as you left it." : "Back to this frame, as you left it.")
                        .accessibilityLabel(level.depth == 0 ? "Return to the case map" : "Return to frame \(level.depth): \(level.title)")
                }
            }
            Spacer()
            Button("Up one frame") { Task { await map.returnToFrame(depth: map.frameStack.count - 1, service: service) } }
                .buttonStyle(.borderless).font(.caption)
                .keyboardShortcut(.upArrow, modifiers: [.command, .control])
                .help("Back to the level this frame was opened from, exactly as it was (⌃⌘↑).")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Frames")
        .accessibilityIdentifier("case.map.frames")
    }

    private func symbol(_ ref: CaseMapWorkspaceModel.ViewRef) -> String {
        switch ref {
        case .builtIn(let k): return k.symbol
        case .saved: return "bookmark"
        }
    }

    // MARK: Content: honest states, then the map or the list, with the inspector

    @ViewBuilder private var content: some View {
        if let state = map.loadState, case .failed(let why) = state {
            stateMessage("The case map could not be read", why + " Nothing is shown as if it were the case. Choose Refresh, or use Case sections.", "xmark.octagon")
        } else if let p = map.projection, let result = map.result {
            VStack(alignment: .leading, spacing: 0) {
                banners(p)
                // In a short window the first-use card waits until there is room (it is still shown once there is).
                if firstUse && !compactChrome { firstUseCard }
                // M9 — narrow windows: below the threshold the inspector is a drawer over the map. The width comes
                // from the GeometryReader and every part is pinned to it (macOS 26 split-view sizing).
                GeometryReader { geo in
                    let drawer = CaseMapWorkspaceLayout.inspectorIsDrawer(width: geo.size.width)
                    ZStack(alignment: .topTrailing) {
                        HStack(spacing: 0) {
                            mainArea(p, result)
                                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                            // Release gaps 2026-12-18: the details column appears with a selection; with nothing selected
                            // the map has the whole width (an empty inspector only said "Choose an item…").
                            if !drawer && map.selection != nil {
                                Divider()
                                inspector(p).frame(width: CaseMapWorkspaceLayout.inspectorWidth)
                            }
                        }
                        if drawer {
                            Button { setDrawer(!map.drawerOpen) } label: {
                                Label(map.drawerOpen ? "Hide details" : "Show details", systemImage: "sidebar.trailing")
                            }
                            .keyboardShortcut("i", modifiers: [.command, .control])
                            .help("Shows the inspector for the selected item over the map (⌃⌘I). The window is too narrow to show it beside the map.")
                            .accessibilityIdentifier("case.map.showDetails")
                            .padding(8)
                            .zIndex(2)
                            if map.drawerOpen {
                                VStack(spacing: 0) {
                                    Color.clear.frame(height: 40)
                                    inspector(p)
                                }
                                .frame(width: CaseMapWorkspaceLayout.drawerWidth(for: geo.size.width), height: geo.size.height)
                                .background(.regularMaterial)
                                .overlay(alignment: .leading) { Divider() }
                                .zIndex(1)
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel("Details")
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        } else {
            ProgressView("Reading the case…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func mainArea(_ p: CaseMapProjection, _ result: CaseMapViewResult) -> some View {
        if p.nodes.count <= 1 {
            stateMessage("Nothing to map yet",
                         "Next: record the question this case is to answer, then bring documents into the case (“Add documents…” at the top of the case), select passages and decide contradictions. Each appears here.",
                         "map")
        } else if let empty = CaseMapEmptyState.viewEmpty(result.counts, view: map.baseKind) {
            stateMessage(empty.title, String(localized: "Next: \(empty.next)", bundle: L10n.bundle), "eye.slash")
        } else {
            switch map.presentation {
            case .list:
                CaseMapList(map: map, projection: p, result: result, repository: repository, actor: model.actor,
                            openFrame: { id in Task { await map.openFrame(id, service: service) } },
                            addFoundName: { id in addFoundName(id, in: p) }, reload: { await reload() })
            case .table:
                CaseMapTable(map: map, projection: p, result: result)
            case .timeline:
                CaseMapTimeline(map: map, projection: p, result: result)
            case .map:
                if SpatialMapFeature.isEnabled() {
                    MacSpatialMapRegion(map: map, projection: p, result: result, repository: repository, actor: model.actor,
                                        openSource: { open($0) }, reload: { await reload() }) {
                        CaseMapCanvas(map: map, projection: p, result: result, repository: repository, actor: model.actor,
                                      addFoundName: { id in addFoundName(id, in: p) }, reload: { await reload() })
                    }
                } else {
                    CaseMapCanvas(map: map, projection: p, result: result, repository: repository, actor: model.actor,
                                  addFoundName: { id in addFoundName(id, in: p) }, reload: { await reload() })
                }
            }
        }
    }

    /// Map story P2 — a name found in the documents becomes a person of the case, linked to that name (one click; recorded
    /// in the case log like any person added by hand).
    private func addFoundName(_ id: CaseMapNodeID, in p: CaseMapProjection) {
        guard let file = appState.caseFiles?.file, let n = p.node(id), let entity = UUID(uuidString: id.recordID) else {
            exportStatus = String(localized: "The library isn't open yet; nobody was added.", bundle: L10n.bundle); return
        }
        let caseID = model.caseID, actor = model.actor, name = n.title
        Task {
            do {
                _ = try await file.addPerson(caseID: caseID, name: name, role: .other, entityID: entity, contact: nil,
                                             notes: "Added from the map: the name was found in the case's documents.", actor: actor)
                map.select(nil)
                await reload()
                exportStatus = words.noun.personAdded(name: name)
            } catch {
                KalsmritikoshLog.ui.error("Case map: adding a found name failed: \(error.localizedDescription, privacy: .public)")
                exportStatus = error.localizedDescription
            }
        }
    }

    private func inspector(_ p: CaseMapProjection) -> some View {
        CaseMapInspector(model: model, s: s, projection: p, repository: repository,
                         reload: { await reload() }, openSource: { open($0) },
                         openFrame: { id in Task { await map.openFrame(id, service: service) } })
    }

    private func setDrawer(_ open: Bool) {
        if let a = CaseMapMotion.animation(reduceMotion: reduceMotion) { withAnimation(a) { map.drawerOpen = open } } else { map.drawerOpen = open }
    }

    /// The first-use explanation: once, above the map, dismissible; the person can work while it shows.
    private var firstUseCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lightbulb").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(CaseMapFirstUse.text).font(.caption).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("More about the case map") { SurfaceOpener.openHelp("task-case-map-first-use") }.buttonStyle(.link).font(.caption)
            Button("Got it") { CaseMapFirstUse.dismiss(AppDefaults.store); firstUse = false }.controlSize(.small)
        }
        .padding(8)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 16).padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.map.firstUse")
    }

    @ViewBuilder private func banners(_ p: CaseMapProjection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let h = map.history {
                HStack(spacing: 8) {
                    Label(h.summary.stateLabel + " Read-only.", systemImage: "clock.arrow.circlepath")
                        .font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { map.returnToCurrent() } label: { Label("Return to current", systemImage: "arrow.uturn.forward.circle") }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                        .keyboardShortcut(.escape, modifiers: [.command])
                        .accessibilityIdentifier("case.map.returnToCurrent")
                }
                .padding(8)
                .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                // Map history — step through every version, see what changed, put the cards back, save it as a view.
                CaseMapVersionBar(map: map, history: historyService, service: service, actor: model.actor)
                if !h.unavailableVersions.isEmpty {
                    Label("\(h.unavailableVersions.count) source versions this state cited are no longer in the library: their words are not shown and the current version is not shown in their place.",
                          systemImage: "questionmark.folder").foregroundStyle(.secondary)
                }
            }
            CaseMapLiveDiffBar(map: map)
            switch map.loadState {
            case .partial(let parts)?:
                Label("Incomplete: \(parts.map(\.label).joined(separator: ", ")) could not be read. Those items are not on the map; this is not an empty result.",
                      systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            case .stale(let why)?:
                Label(why, systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
            default: EmptyView()
            }
            // MAP-10 — access, processing and availability explained for the view, not only per item.
            if let r = map.result {
                ForEach(CaseMapViewExplanation.lines(p, result: r), id: \.self) { line in
                    Label(line, systemImage: "info.circle").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let s = map.subset, map.presentation != .table, map.presentation != .timeline { CaseMapSubsetBar(map: map, bucket: s) }
            if p.danglingLinks > 0 {
                Label("\(p.danglingLinks) of your map links point at an item no longer in this case; they are not drawn.", systemImage: "link.badge.plus")
                    .foregroundStyle(.secondary)
            }
            if let e = exportStatus { Label(e, systemImage: "square.and.arrow.up").foregroundStyle(.secondary) }
            if let e = map.error {
                HStack(spacing: 8) {
                    Label(e, systemImage: "xmark.octagon").foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    if map.retry != nil {
                        Button("Try again") {
                            Task { await map.retryLast(repository: repository, service: service, feedService: feedService, actor: model.actor) }
                        }
                        .controlSize(.small)
                    }
                    Button(ActionWords.dismissNotice) { map.dismissError() }.buttonStyle(.borderless).controlSize(.small)
                }
            }
            else if let n = map.notice { Label(n, systemImage: "info.circle").foregroundStyle(.secondary) }
            if let e = model.error { Label(e, systemImage: "xmark.octagon").foregroundStyle(.red) }
        }
        .font(.caption)
        .padding(.horizontal, 16).padding(.vertical, 4)
    }

    private func stateMessage(_ title: String, _ text: String, _ symbol: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    // MARK: Footer: counts and legend

    /// CS6 (CS3A finding: the count line was cut at 900 pt in every language) — the counts keep their whole line: beside the
    /// commands when both fit, otherwise on their own line above them (wrapping if they must), with Coverage and Legend
    /// falling back to their icons last. VoiceOver reads the same words in every arrangement.
    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                countsLine(wraps: false).fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 10)
                footerControls(iconOnly: false).fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                countsLine(wraps: true)
                HStack(spacing: 10) { Spacer(minLength: 0); footerControls(iconOnly: false) }
                    .fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                countsLine(wraps: true)
                HStack(spacing: 10) { Spacer(minLength: 0); footerControls(iconOnly: true) }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        // One anchor each for the two popovers, whichever arrangement of the footer is shown.
        .popover(isPresented: $showCoverage) { CaseMapCoveragePopover(coverage: map.coverage).padding(14).frame(width: 520) }
        .background { Color.clear.popover(isPresented: $showLegend) { CaseMapLegend().padding(14).frame(width: 420) } }
    }

    @ViewBuilder private func countsLine(wraps: Bool) -> some View {
        if let r = map.result {
            Text(r.counts.summary).font(.caption).foregroundStyle(.secondary)
                .lineLimit(wraps ? 3 : 1)
                .fixedSize(horizontal: false, vertical: wraps)
                .frame(maxWidth: wraps ? .infinity : nil, alignment: .leading)
                .accessibilityIdentifier("case.map.counts")
        }
    }

    @ViewBuilder private func footerControls(iconOnly: Bool) -> some View {
            Button { showCoverage.toggle(); if showCoverage { Task { await map.refreshCoverage(repository) } } } label: { Label("Coverage", systemImage: "square.grid.3x3.topleft.filled") }
                .labelStyle(CaseMapFooterLabelStyle(iconOnly: iconOnly))
                .buttonStyle(.borderless)
                .help("Every store of this case, how many records it holds, and how many of them are on the map — so the map's count is never read as the whole case.")
                .accessibilityIdentifier("case.map.coverage")
            Button { showLegend.toggle() } label: { Label("Legend", systemImage: "info.square") }
                .labelStyle(CaseMapFooterLabelStyle(iconOnly: iconOnly))
                .buttonStyle(.borderless)
                .help("Every icon, line and state, with what each means; and the keys.")
                .accessibilityIdentifier("case.map.legend")
            // Map story P5 — a model hypothesis (no passage verified) is drawn only when asked.
            Toggle("Show unsupported suggestions", isOn: Binding(get: { map.showUnsupportedSuggestions }, set: { map.showUnsupportedSuggestions = $0 }))
                .toggleStyle(.checkbox).font(.caption)
                .caseMapControlHelp("Show unsupported suggestions")
            Button("Reset view") { Task { await map.resetView(repository: repository, service: service) } }
                .buttonStyle(.borderless)
                .help("Puts this view's zoom, filters, hidden items and the map's positions back to their starting state. No case record is changed or removed.")
            Button("Undo") {
                Task {
                    let link = map.undoChangesLink
                    await map.undo(repository: repository, actor: model.actor)
                    if link { await reload() }
                }
            }
                .buttonStyle(.borderless)
                .help(map.undoDescription)
                .disabled(reason: map.canUndo ? nil : "Nothing to undo.")
                .keyboardShortcut("z", modifiers: [.command, .control])
            Menu("Export") {
                // A7 (owner 2026-12-06): the signed case report from the map too (it was only in the sections view).
                Button("Case file report as PDF…") { exportCaseReport(.pdf) }
                Button("Case file report as Word…") { exportCaseReport(.docx) }
                Divider()
                Button("Export map as PDF (with its relationship table)…") { export(.pdf) }
                Button("Export map as PNG and the table as CSV…") { export(.png) }
                Button("Export the relationship table (CSV)…") { export(.csv) }
                Divider()
                Button("Copy the relationship table") { exportCopy() }
                Button("Print the relationship table") { exportPrint() }
                Divider()
                Button("Export the case package (read-only, whole case)…") { exportProduct(.wholeCase) }
                if case .node(let id)? = map.selection {
                    Button("Export the selected branch as a package…") { exportProduct(.branch(id)) }
                }
                Button("Export the money report…") { exportProduct(nil) }
                Button("Export this case's review record…") { exportReviewRecord() }
                Divider()
                Button("Approve the reports and the package at this revision") { approveOutputs() }
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityIdentifier("case.map.export")
            .help("Exports what this view shows, with every link traced to its sources, through the app's export checks. A recorded state says which state it is.")
            .disabled(reason: map.result == nil ? "The map has not been read yet." : nil)
            Menu("Arrange") {
                if case .node(let id)? = map.selection {
                    Button("Arrange the selected item's branch") { confirmArrange = .branch(id) }
                }
                Button("Arrange everything in this view") { confirmArrange = .view }
                if !map.multiSelection.isEmpty {
                    Divider()
                    Button("Arrange the chosen items (\(map.multiSelection.count))") { confirmArrange = .chosen(map.multiSelection) }
                    Button("Pin the chosen items") { Task { await map.setPinned(true, map.multiSelection, repository: repository) } }
                    Button("Unpin the chosen items") { Task { await map.setPinned(false, map.multiSelection, repository: repository) } }
                    Button("Clear the choice") { map.clearMulti() }
                }
            }
            .menuStyle(.borderlessButton).fixedSize()
    }

    private func exportCaseReport(_ format: CaseReportDocumentFormat) {
        let named = model.named, actor = model.actor, coverage = model.coverage, requests = model.requests, money = model.money, persona = WorkProfile.persona(forCase: model.caseID), procedure = model.procedureLine, reportReads = model.reportReads
        model.exportReportDocument(appState, format: format, name: "Case file - \(s.caseHeader.title)") {
            CaseFileDocuments.caseFileReport($0, named: named, coverage: coverage, requests: requests, money: money, by: actor, persona: persona, procedure: procedure, reads: reportReads)
        }
    }

    /// CS3c: "What changed", with the number of new changes when there are any (one complete phrase each).
    private var whatChangedTitle: String {
        let n = map.feed?.newChanges.count ?? 0
        if n == 0 { return String(localized: "What changed", bundle: L10n.bundle) }
        return String(localized: "What changed (\(n))", bundle: L10n.bundle, comment: "The case map's What changed button with the number of new changes")
    }

    private var arrangeTitle: String {
        switch confirmArrange {
        case .branch?: return String(localized: "Arrange the selected item and the items linked to it?", bundle: L10n.bundle)
        case .view?:
            let shown = map.result?.shown.count ?? 0
            return String(localized: "Arrange every item shown in this view (\(shown))?", bundle: L10n.bundle)
        case .chosen(let ids)?: return String(localized: "Arrange the \(ids.count) chosen items?", bundle: L10n.bundle)
        case nil: return String(localized: "Arrange", bundle: L10n.bundle)
        }
    }

    // MARK: Sheets

    private var saveViewSheet: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Save this view").font(.headline)
            Text("Keeps the view's kinds, filters, hidden items, collapsed groups, folded branches and the frames open now under a name, in this case's encrypted records. It copies no case record.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Name (e.g. Payment authorisation)", text: $newViewName)
            HStack {
                Spacer()
                Button("Cancel") { savingView = false }.keyboardShortcut(.cancelAction)
                Button("Save view") {
                    guard let repository else { return }
                    let name = newViewName
                    Task { await map.saveCurrentView(named: name, repository: repository, actor: model.actor) }
                    savingView = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(reason: newViewName.trimmingCharacters(in: .whitespaces).isEmpty ? "Give the view a name." : nil)
            }
        }
        .padding(16)
        .frame(width: 420)
    }

    // MARK: Export (M8) — through CaseOutputService only

    private func exportRequest() -> CaseMapExportRequest? {
        guard let p = map.projection, let r = map.result else { return nil }
        let selected: CaseMapNodeID? = { if case .node(let id)? = map.selection { return id }; return nil }()
        let state: CaseMapExportRequest.State = map.history.map { .recorded($0.summary) } ?? .current(Date())
        let scope = map.history?.summary.scopeFingerprint ?? map.liveScopeFingerprint
        return CaseMapExportRequest(projection: p, placements: map.displayPlacements, shown: r.shown, links: r.links, selection: selected,
                                    viewTitle: map.title(map.view), state: state, scopeFingerprint: scope)
    }

    private func export(_ format: CaseMapExportFormat) {
        guard let outputs = appState.caseOutputs, let req = exportRequest() else { exportStatus = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        Task { exportStatus = await CaseMapExportRoutes.exportFile(outputs: outputs, request: req, format: format, actor: model.actor) }
    }

    /// S11 — the case package (whole case or a branch), or the money report (nil), through CaseOutputService.
    private func exportProduct(_ selection: CasePackageSelection?) {
        guard let outputs = appState.caseOutputs, let service else { exportStatus = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let caseID = model.caseID, actor = model.actor, title = map.projection?.title ?? "Case"
        Task {
            if let selection {
                exportStatus = await CaseMapExportRoutes.exportPackage(outputs: outputs, caseID: caseID, title: title, selection: selection, actor: actor, service: service)
            } else {
                exportStatus = await CaseMapExportRoutes.exportMoneyReport(outputs: outputs, caseID: caseID, title: title, actor: actor)
            }
        }
    }

    /// S11 (OUTPUT-01) — a review case's own record, through the release check.
    private func exportReviewRecord() {
        guard let outputs = appState.caseOutputs, let db = appState.database, let file = appState.caseFiles?.file, let service else {
            exportStatus = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return
        }
        let review = CaseHistoryReviewService(database: db, file: file, map: service)
        let caseID = model.caseID, actor = model.actor, title = map.projection?.title ?? "Case"
        Task { exportStatus = await CaseMapExportRoutes.exportReviewRecord(outputs: outputs, review: review, caseID: caseID, title: title, actor: actor) }
    }

    /// S11 (OUTPUT-08) — approve the case's conclusion outputs at its current revision (a review decision; refused without
    /// the review role in a team case; labelled self-approved in a solo case).
    private func approveOutputs() {
        guard let outputs = appState.caseOutputs else { exportStatus = String(localized: "The library isn't open yet; nothing was approved.", bundle: L10n.bundle); return }
        let caseID = model.caseID, actor = model.actor
        Task {
            do {
                let done = try await outputs.approve(caseID: caseID, kinds: [.caseFileReport, .casePackage, .moneyReport, .briefing, .reviewRecord], note: nil, actor: actor)
                let revision = done.first.map { String($0.revisionFence.prefix(12)) } ?? ""
                exportStatus = String(localized: "Kinds of output approved: \(done.count), at case revision \(revision). Any change to the case makes them drafts again.", bundle: L10n.bundle)
            } catch {
                KalsmritikoshLog.ui.error("Output approval not recorded: \(error.localizedDescription, privacy: .public)")
                exportStatus = error.localizedDescription
            }
        }
    }

    private func exportCopy() {
        guard let outputs = appState.caseOutputs, let req = exportRequest() else { exportStatus = String(localized: "The library isn't open yet; nothing was copied.", bundle: L10n.bundle); return }
        Task { exportStatus = await CaseMapExportRoutes.copyTable(outputs: outputs, request: req, actor: model.actor) }
    }

    private func exportPrint() {
        guard let outputs = appState.caseOutputs, let req = exportRequest() else { exportStatus = String(localized: "The library isn't open yet; nothing was printed.", bundle: L10n.bundle); return }
        Task { exportStatus = await CaseMapExportRoutes.printTable(outputs: outputs, request: req, actor: model.actor) }
    }

    // MARK: Open a source (the existing source-reopen path; identifiers only in the preference)

    func open(_ ref: CaseMapSourceRef) {
        guard let object = ref.objectID else { model.error = String(localized: "This source has no readable document in the case; it cannot be opened.", bundle: L10n.bundle); return }
        model.workspace.state.lastSource = CaseSourcePosition(objectID: object, origin: nil, revision: ref.sourceVersionID)
        let quote = ref.quote
        Task { @MainActor in
            // SRC-01/SRC-08 — the CITED version: its kept copy, or the file only when its bytes are the cited
            // ones. Otherwise the cited passage from the ledger, labelled — never a newer document in its place.
            switch await CitedSourceOpening.resolve(appState, objectID: object, sourceVersionID: ref.sourceVersionID, quote: quote, blockID: ref.blockID) {
            case .viewer(let target): openSource = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }
}

/// The legend: every kind's icon, every line style, every state — always available. Map story P1: generated from
/// CaseMapStyle, so each sample is drawn exactly as the map draws it (colour, shape, dash, arrowhead, marker).
struct CaseMapLegend: View {
    @AppStorage(CaseMapPictureStyle.key, store: AppDefaults.store) private var pictureStyle = CaseMapPictureStyle.symbols.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Legend").font(.headline)
                Picker("Pictures on the map", selection: $pictureStyle) {
                    ForEach(CaseMapPictureStyle.allCases) { Text($0.label).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).fixedSize().font(.caption)
                Text("Items").font(.caption.weight(.semibold))
                ForEach(CaseMapNodeKind.allCases) { k in
                    HStack(spacing: 8) {
                        CaseMapLegendCard(style: CaseMapStyle.node(kind: k), emoji: pictureStyle == CaseMapPictureStyle.emoji.rawValue)
                        Text(k.label).font(.caption)
                    }
                    .accessibilityElement(children: .combine)
                }
                HStack(spacing: 8) {
                    CaseMapLegendCard(style: CaseMapNodeStyle(color: .teal, shape: .capsule, symbol: CaseMapNodeKind.person.symbol, emoji: "👤", dashed: true, faded: true),
                                      emoji: pictureStyle == CaseMapPictureStyle.emoji.rawValue)
                    Text("Found in documents — a name the documents mention that is not a person of this case; faded until you add it")
                        .font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                Text("Lines (the arrow points from the item to what it relates to, and ends on that item's edge)").font(.caption.weight(.semibold))
                ForEach(CaseMapLinkType.allCases) { t in
                    HStack(alignment: .firstTextBaseline) {
                        CaseMapLegendLine(style: CaseMapStyle.link(type: t), dash: CaseMapVisual.dash(t), money: CaseMapStyle.isMoney(t))
                            .frame(width: 60, height: 14)
                            .accessibilityLabel("\(t.stroke.rawValue) line" + (t.directed ? " with an arrow" : ""))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.label).font(.caption.weight(.medium))
                            Text(HelpText.caseMapLink(t)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                // Map story P4 — a person's own link with no passage cited: the note's dotted line.
                HStack(alignment: .firstTextBaseline) {
                    CaseMapLegendLine(style: CaseMapStyle.link(type: .supports), dash: [2, 4])
                        .frame(width: 60, height: 14)
                        .accessibilityLabel("dotted line")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(CaseMapStyle.ownJudgementText).font(.caption.weight(.medium))
                        Text("A line you drew with “None — my own judgement”: drawn dotted, never documentary support.")
                            .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                // Map story P5 — an AI suggestion: violet, dashed, a sparkle, until a person decides it.
                HStack(alignment: .firstTextBaseline) {
                    CaseMapLegendLine(style: CaseMapLinkStyle(color: .violet, width: .regular, stroke: .dashed, arrowhead: .filled, marker: .sparkle, verb: "suggested", quiet: false),
                                      dash: [8, 5])
                        .frame(width: 60, height: 14)
                        .accessibilityLabel("dashed violet line with an arrow")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Suggested by the AI").font(.caption.weight(.medium))
                        Text("A line the AI suggests, with the passage it cites; it is not a decision until you accept it. One with no passage verified is shown only under “Show unsupported suggestions”.")
                            .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("States").font(.caption.weight(.semibold))
                ForEach(CaseMapStatus.Kind.allCases, id: \.self) { k in
                    VStack(alignment: .leading, spacing: 1) {
                        Label(k.label, systemImage: k.symbol).font(.caption.weight(.medium))
                        Text(HelpText.caseMapStatus(k)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Review states").font(.caption.weight(.semibold))
                ForEach(CaseMapReviewState.allCases, id: \.self) { r in
                    Text("\(r.label) — \(HelpText.caseMapReview(r))").font(.caption2).fixedSize(horizontal: false, vertical: true)
                }
                // S12 (HELP-03) — folds, what changed and uncertainty, in the legend's own words (the same text as Help).
                Text("Groups, changes and certainty").font(.caption.weight(.semibold))
                ForEach(CaseMapLegendExtras.lines, id: \.title) { line in
                    VStack(alignment: .leading, spacing: 1) {
                        Label(line.title, systemImage: line.symbol).font(.caption.weight(.medium))
                        Text(line.text).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Keys").font(.caption.weight(.semibold))
                ForEach(HelpText.caseMapKeyboard(CaseMapKeyboard.lines), id: \.self) { Text($0).font(.caption2).fixedSize(horizontal: false, vertical: true) }
                Text("Zoom changes how much of each item is shown — at close zoom a card adds its state, date, amount, sources and first line — never the records or their states. A folded branch shows how many items it holds and how many are new, blocked or waiting for review.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(CaseMapLegendExtras.widthRule)
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 460)
    }
}

/// A small card drawn as the map draws that kind (colour, shape, picture).
struct CaseMapLegendCard: View {
    let style: CaseMapNodeStyle
    let emoji: Bool
    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let box = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
                let path = CaseMapCanvas.outline(style.shape, box, scale: 0.5)
                ctx.opacity = style.faded ? 0.6 : 1
                ctx.fill(path, with: .color(CaseMapPalette.cardFill(style.color)))
                ctx.stroke(path, with: .color(CaseMapPalette.color(style.color)),
                           style: StrokeStyle(lineWidth: style.shape == .titleCard ? 2 : 1, dash: style.dashed ? [3, 2] : []))
            }
            if emoji { Text(style.emoji).font(.caption) } else { Image(systemName: style.symbol).font(.caption).foregroundStyle(CaseMapPalette.color(style.color)) }
        }
        .frame(width: 44, height: 20)
        .accessibilityHidden(true)
    }
}

/// A short line drawn as the map draws that kind of line (colour, width, dash, arrowhead, marker).
struct CaseMapLegendLine: View {
    let style: CaseMapLinkStyle
    let dash: [Double]
    var money = false
    var body: some View {
        Canvas { ctx, size in
            let y = size.height / 2
            let c = CaseMapCurve(start: CaseMapPoint(x: 2, y: y), control: CaseMapPoint(x: size.width / 2, y: y), end: CaseMapPoint(x: size.width - 2, y: y))
            var path = Path()
            path.move(to: CGPoint(x: c.start.x, y: y)); path.addLine(to: CGPoint(x: c.end.x, y: y))
            let colour = CaseMapPalette.color(style.color)
            ctx.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: money ? CaseMapStyle.moneyMinWidth + 2 : style.width.width, dash: dash.map { CGFloat($0) }))
            if style.arrowhead != .none {
                let pts = CaseMapEdgeGeometry.arrowhead(c, length: 8, halfWidth: 4)
                var head = Path()
                head.move(to: CGPoint(x: pts[0].x, y: pts[0].y)); head.addLine(to: CGPoint(x: pts[1].x, y: pts[1].y)); head.addLine(to: CGPoint(x: pts[2].x, y: pts[2].y))
                head.closeSubpath()
                ctx.fill(head, with: .color(colour))
            }
            if style.marker != .none {
                let m = CGPoint(x: size.width / 2, y: y)
                let disc = Path(ellipseIn: CGRect(x: m.x - 5, y: m.y - 5, width: 10, height: 10))
                ctx.fill(disc, with: .color(Color(nsColor: .controlBackgroundColor)))
                ctx.stroke(disc, with: .color(colour), lineWidth: 1)
                ctx.draw(Text(style.marker == .cross ? "✕" : style.marker == .sparkle ? "✦" : "✓").font(.caption2).foregroundStyle(colour), at: m)
            }
        }
    }
}

/// S3 (GRAPH-06) — every store of the case, its records and how many are on the map.
struct CaseMapCoveragePopover: View {
    let coverage: CaseMapCoverage?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Coverage of this case").font(.headline)
            Text("The map draws the case's questions, people, documents, statements, events, reports, work and money. Other stores are reached from the item they belong to (the inspector's “Other records” for a person, an interview or the case) or in the case sections. Counts are this case's rows now.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let c = coverage {
                if let s = c.summary { Label(s, systemImage: "exclamationmark.circle").font(.caption).fixedSize(horizontal: false, vertical: true) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(c.rows.filter { ($0.rows ?? 1) > 0 }) { r in
                            HStack(alignment: .firstTextBaseline) {
                                Text(r.table.replacingOccurrences(of: "_", with: " ")).font(.caption).frame(width: 200, alignment: .leading).lineLimit(1)
                                Text(r.rows.map(String.init) ?? "not counted").font(.caption.monospacedDigit()).frame(width: 70, alignment: .trailing)
                                Text(r.onMap.map { "\($0) on the map" } ?? r.map).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                            }
                            if let p = r.problem { Text(p).font(.caption2).foregroundStyle(.red) }
                        }
                    }
                }
                .frame(maxHeight: 360)
            } else {
                Text("Reading the case's stores…").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}


/// A row that places its controls left to right at their own size and starts a new line when the next one does not fit —
/// so a control is never cut short (GUI walk 2026-12-08, the case map's header).
struct CaseMapWrappingRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let lines = Self.lines(subviews, width: width, spacing: spacing)
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1))
        let used = lines.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in Self.lines(subviews, width: bounds.width, spacing: spacing) {
            var x = bounds.minX
            for (index, size) in line.items {
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + (size.width > 0 ? spacing : 0)
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line { var items: [(Int, CGSize)] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private static func lines(_ subviews: Subviews, width: CGFloat, spacing: CGFloat) -> [Line] {
        var lines: [Line] = [], current = Line()
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let gap: CGFloat = current.items.isEmpty || size.width == 0 ? 0 : spacing
            if !current.items.isEmpty, current.width + gap + size.width > width {
                lines.append(current); current = Line()
            }
            current.width += (current.items.isEmpty ? 0 : gap) + size.width
            current.height = max(current.height, size.height)
            current.items.append((index, size))
        }
        if !current.items.isEmpty { lines.append(current) }
        return lines
    }
}

/// CS6 — a label that shows its words, or only its icon when the row has no room (VoiceOver reads the words either way).
struct CaseMapFooterLabelStyle: LabelStyle {
    let iconOnly: Bool
    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if iconOnly { Label(configuration).labelStyle(.iconOnly) } else { Label(configuration).labelStyle(.titleAndIcon) }
    }
}
