//
//  CasesView.swift
//  Kalsmritikosh
//
//  Investigations Made Easy — the Cases screen (C-8 caseload over cases) and the new-case sheet
//  (C-2 typed intake, C-10 templates). Opening a case shows its case file (CaseFileView).
//

import SwiftUI
import UserNotifications
import os

public struct CasesView: View {
    @Environment(AppState.self) private var appState
    @State private var rows: [CaseloadRow] = []
    @State private var loading = true
    @State private var showClosed = false
    /// Ease fixes B — the ONE way to start a case: "New case…" (here, in the File menu and on Professional Jobs). Its sheet
    /// asks for the question first (optional); the intake details are there, folded, for whoever needs them.
    @State private var showNew = false
    /// v198 — contributing to someone else's shared folder needs no case of your own.
    @State private var contributing = false
    @State private var open: CaseloadRow?
    /// P1-A — the list keeps its filter, the case last opened stays selected after "Cases", and a case
    /// open when the app quit opens again (UI preferences only).
    @State private var search = AppDefaults.store.string(forKey: CasesView.searchKey) ?? ""
    @State private var selection: CaseloadRow.ID?
    @State private var resumed = false
    /// Persona walk 2026-12-07: the list speaks the person's own words (redrawn when Settings ▸ Your work changes).
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    private var words: ShellWords { _ = personaRaw; return .current() }

    static let lastOpenKey = "kalsmritikosh.cases.lastOpen"
    static let searchKey = "kalsmritikosh.cases.search"
    static let showClosedKey = "kalsmritikosh.cases.showClosed"

    public init() {}

    public var body: some View {
        Group {
            if let open {
                CaseFileView(caseID: open.caseID, workspaceID: open.workspaceID,
                             openableCases: Set(rows.map(\.caseID)),
                             openCase: { id in if let row = rows.first(where: { $0.caseID == id }) { self.open = row } },
                             onBack: {
                    selection = open.caseID
                    self.open = nil
                    Task { await load() }
                })
                .id(open.caseID)   // N1 — opening another case from this one starts a fresh case file
            } else {
                list
            }
        }
        .onChange(of: open?.caseID) { _, id in
            if let id { AppDefaults.store.set(id.uuidString, forKey: Self.lastOpenKey) } else { AppDefaults.store.removeObject(forKey: Self.lastOpenKey) }
        }
        .onChange(of: search) { _, v in AppDefaults.store.set(v, forKey: Self.searchKey) }
        .onChange(of: showClosed) { _, v in AppDefaults.store.set(v, forKey: Self.showClosedKey) }
        .navigationTitle(open?.title ?? words.casesTitle)   // GUI walk 2026-12-08: "Matters" in the window title too
        .sheet(isPresented: $showNew) {
            NewCaseSheet { created in
                showNew = false
                Task {
                    await load()
                    if let created { open = rows.first { $0.caseID == created } }
                }
            }
            .environment(appState)
        }
        .task {
            await load()
            // The first screen's (and the File menu's) "New case…" lands here with the sheet open.
            if AppDefaults.store.bool(forKey: FirstCaseEntry.pendingKey) {
                AppDefaults.store.removeObject(forKey: FirstCaseEntry.pendingKey)
                showNew = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: FirstCaseEntry.newCaseRequested)) { _ in
            AppDefaults.store.removeObject(forKey: FirstCaseEntry.pendingKey)
            showNew = true
        }
        // CS2 — a kalsmritikosh://case/<id> link: its context was resolved from the ledger; the case opens here.
        .onChange(of: appState.deepLinkCaseID) { _, _ in Task { await openLinkedCase() } }
    }

    private func openLinkedCase() async {
        guard let id = appState.deepLinkCaseID else { return }
        if !rows.contains(where: { $0.caseID == id }), let svc = appState.caseFiles {
            do { rows = try await svc.caseload(includeArchived: false) } catch {
                KalsmritikoshLog.app.error("Cases: the list could not be read for a link: \(error.localizedDescription, privacy: .public)")
            }
        }
        if let row = rows.first(where: { $0.caseID == id }) { open = row } else {
            appState.deepLinkMessage = String(localized: "This case is not on your case list (it may be archived).", bundle: L10n.bundle)
        }
        appState.deepLinkCaseID = nil
    }

    private var visible: [CaseloadRow] {
        rows.filter { showClosed || $0.stage.isActive }
            .filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || ($0.owner ?? "").localizedCaseInsensitiveContains(search) }
    }

    /// The list's header: one row on the Mac and iPad; on iPhone the title, then the filter and New, then the rest
    /// (in one row it was 512 pt wide on a 402 pt screen and cut at both edges, 2026-12-27).
    @ViewBuilder
    private var casesHeader: some View {
        if PlatformDevice.isPhone {
            VStack(alignment: .leading, spacing: 10) {
                casesTitleBlock
                HStack(spacing: 10) {
                    TextField("Filter", text: $search).textFieldStyle(.roundedBorder)
                    newCaseButton
                }
                HStack(spacing: 12) {
                    showClosedToggle
                    Spacer(minLength: 0)
                    projectsMenu
                    contributeButton
                }
            }
        } else {
            HStack(spacing: 12) {
                casesTitleBlock
                Spacer()
                TextField("Filter", text: $search).textFieldStyle(.roundedBorder).frame(width: 180)
                showClosedToggle
                projectsMenu
                contributeButton
                newCaseButton
            }
        }
    }

    private var casesTitleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(words.casesTitle).font(.title2.bold())
            Text(words.casesLead)
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var showClosedToggle: some View {
        Toggle("Show closed", isOn: $showClosed).toggleStyle(.platformCheckbox)
    }

    /// Navigation merge (scope §3): projects that group several cases, and the caseload triage,
    /// stay one step away from the case list — out of the beginner's path, not removed.
    private var projectsMenu: some View {
        Menu {
            Button("Projects and workspaces") { SurfaceOpener.open(.workspaces) }
            Button("Caseload triage") { SurfaceOpener.open(.caseload) }
            Button("Start page") { SurfaceOpener.open(.home) }
        } label: { Label("Projects", systemImage: "folder") }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Projects (workspaces) group several cases; Caseload triages every matter. Neither is needed to start a case.")
    }

    /// GUI walk 2026-11-18: the full label was cut off in the header; the help says what it is.
    private var contributeButton: some View {
        Button("Contribute…") { contributing = true }
            .caseMapControlHelp("Contribute to a team folder…")
            .sheet(isPresented: $contributing) { TeamContributeSheet(close: { contributing = false }) }
            .accessibilityIdentifier("cases.contribute")
    }

    private var newCaseButton: some View {
        Button { showNew = true } label: { Label(words.newLabel, systemImage: "plus") }
            .buttonStyle(.borderedProminent)
            .caseMapControlHelp("New case…")
            .accessibilityIdentifier("cases.newCase")
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            casesHeader
            .padding(20)
            summary.padding(.horizontal, 20).padding(.bottom, 8)
            Divider()
            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visible.isEmpty {
                ContentUnavailableView {
                    Label(rows.isEmpty ? "Nothing here yet" : "Nothing matches the filter", systemImage: "folder.badge.plus")
                } description: {
                    // Gap review E07 — no promise of a setup the person can decline ("None — start empty").
                    Text(rows.isEmpty ? String(format: CaseContextText.text("cases.empty.start", "%@: type the question it is to answer. Choose what it is about to have a plan and tasks set up, or start empty."), words.startLabel)
                                      : String(localized: "Change the filter or show closed ones.", bundle: L10n.bundle))
                } actions: {
                    if rows.isEmpty {
                        Button(words.newLabel) { showNew = true }.buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Persona walk follow-up 2026-12-08: the columns and the stage in the person's words ("Matter", "Priority",
                // "Deciding" for work that takes in no reports); the stored stage and severity are the same for everyone.
                let w = words
                Table(visible, selection: $selection) {
                    TableColumn(w.caseColumn) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).fontWeight(.medium)
                            if let k = CaseTemplate.template(id: r.kind) { Text(k.displayTitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        // CS3: VoiceOver says the row in the person's words ("Matter: Harbour v Wells"); the title is literal.
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(w.spokenRow(r.title))
                    }
                    // The case name is the column people read; the fixed columns beside it left it about 15 pt
                    // wide in a normal window, so every name showed as "…" (user evaluation 2026-11-02, M1).
                    .width(min: 200, ideal: 300)
                    TableColumn("Stage") { r in StageChip(stage: r.stage, words: w) }.width(110)
                    TableColumn(w.severityTitle) { r in Text(r.severity?.label ?? "—").foregroundStyle(severityColor(r.severity)) }.width(80)
                    TableColumn("Owner") { r in Text(r.owner ?? "—") }.width(min: 70, ideal: 110)
                    TableColumn("Next due") { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.nextDue.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—")
                                .foregroundStyle((r.nextDue ?? .distantFuture) < Date() ? .red : .primary)
                            if let t = r.nextTask { Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                    }.width(min: 110, ideal: 180)
                    TableColumn("Tasks") { r in
                        HStack(spacing: 4) {
                            Text("\(r.openTasks) open")
                            if r.overdueTasks > 0 { Text("\(r.overdueTasks) overdue").foregroundStyle(.red) }
                        }
                    }.width(130)
                    TableColumn("Age") { r in Text("\(r.ageDays(at: Date())) d") }.width(50)
                    TableColumn("") { r in
                        Button("Open") { open = r }.accessibilityLabel("Open \(r.title)")
                    }.width(60)
                }
                .onKeyPress(.return) {
                    guard let id = selection, let row = rows.first(where: { $0.caseID == id }) else { return .ignored }
                    open = row
                    return .handled
                }
                .contextMenu(forSelectionType: CaseloadRow.ID.self) { _ in } primaryAction: { ids in
                    if let id = ids.first { open = rows.first { $0.caseID == id } }
                }
            }
        }
    }

    private var summary: some View {
        let active = rows.filter { $0.stage.isActive }
        let overdue = active.reduce(0) { $0 + $1.overdueTasks }
        let retention = rows.filter { ($0.retainUntil ?? .distantFuture) <= Date() }.count
        let holds = active.reduce(0) { $0 + $1.outstandingHolds }
        return HStack(spacing: 18) {
            metric("\(active.count)", "active")
            // Intake, triage and legal holds are part of the day only for work that takes in reports.
            if words.takesInReports {
                metric("\(active.filter { $0.stage == .intake || $0.stage == .triage }.count)", "awaiting triage")
            }
            metric("\(overdue)", "overdue tasks", overdue > 0 ? .red : .primary)
            if words.takesInReports || holds > 0 { metric("\(holds)", "holds not acknowledged") }
            if retention > 0 { metric("\(retention)", "due for retention review", .orange) }
            Spacer()
        }
    }

    private func metric(_ value: String, _ label: String, _ color: Color = .primary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.title3.monospacedDigit().bold()).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func severityColor(_ s: CaseSeverity?) -> Color {
        switch s { case .critical: return .red; case .high: return .orange; default: return .primary }
    }

    private func load() async {
        defer { loading = false }
        guard let svc = appState.caseFiles else { return }
        do {
            rows = try await svc.caseload(includeArchived: false)
            // CS2 — every listed case's professional context, from the ledger, before a window reads its words.
            await appState.caseContexts?.refreshBook(rows.map(\.caseID))
            if let id = appState.deepLinkCaseID, let row = rows.first(where: { $0.caseID == id }) { open = row; appState.deepLinkCaseID = nil }
            if !resumed {
                resumed = true
                showClosed = AppDefaults.store.bool(forKey: Self.showClosedKey)
                // The case that was open when the app last quit opens again (never in the test host).
                if open == nil, !TestHost.isActive, let raw = AppDefaults.store.string(forKey: Self.lastOpenKey),
                   let row = rows.first(where: { $0.caseID.uuidString == raw }) {
                    open = row
                }
            }
        } catch {
            KalsmritikoshLog.app.error("Caseload failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

struct StageChip: View {
    let stage: CaseStage
    /// The persona's words for the stage ("Deciding" rather than "Triage" for a story or one's own file).
    var words: ShellWords = .for(nil)
    var body: some View {
        Text(words.stageLabel(stage))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
            .accessibilityLabel("Stage: \(words.stageLabel(stage))")
    }
    private var color: Color {
        switch stage {
        case .intake, .triage: return .purple
        case .open, .inProgress: return .blue
        case .onHold: return .orange
        case .findings: return .teal
        case .closed: return .secondary
        case .declined, .referred: return .gray
        }
    }
}

// MARK: - New case

/// Ease fixes B — what Professional Jobs does with a new case: open it for the chosen profession (its intake job) in the
/// chosen workspace. Returns why it could not, or nil.
struct ProfessionCaseStart {
    let professionName: String
    /// CS2 — the profession the case is opened for (its context is confirmed in the sheet).
    var persona: WorkPersona? = nil
    let start: @MainActor (_ title: String, _ question: String?, _ workspaceID: UUID?, _ context: CaseContextProposal) async -> String?
}

/// Ease fixes B — the ONE "New case…" sheet. The question comes first and is optional; the title is taken from it unless
/// one is typed. Opened from Cases or the File menu it records the intake (folded, optional) and applies a kind of
/// investigation if one is chosen; opened from Professional Jobs it opens the case for that profession (its intake job).
struct NewCaseSheet: View {
    @Environment(AppState.self) private var appState
    var profession: ProfessionCaseStart? = nil
    let done: (UUID?) -> Void

    @State private var question = ""
    @State private var title = ""
    @State private var workspaces: [Workspace] = []
    @State private var workspaceID: UUID?
    /// Gap review E07 — one draft case context for the whole sheet: the profession chosen for THIS case decides the examples,
    /// the reference fields, the template suggestion and the intake (it starts from the usual profile and subject).
    @State private var draft = NewCaseDraft.start()
    /// A profession change that would leave entered values unused: asked about before anything is dropped.
    @State private var pendingProfession: PendingProfession?
    @State private var bringDocuments = true
    @State private var team = false
    @State private var showIntake = false
    @State private var error: String?
    @State private var working = false
    /// Case workflow (owner 2026-12-10) — the person's own templates (latest versions, not withdrawn).
    @State private var userTemplates: [WorkflowTemplateSummary] = []
    @State private var showTemplates = false

    struct PendingProfession: Identifiable { let persona: WorkPersona?; let conflicts: [String]; var id: String { persona?.rawValue ?? "-" } }

    private var trimmedQuestion: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasName: Bool { !trimmedQuestion.isEmpty || !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var intro: String {
        // GUI walk 2026-12-08: in the person's own word ("the matter", "the story") as the sheet's title already is.
        // CS3: complete phrases of the case concept (no article or noun spliced in).
        let noun = ShellWords.for(draft.persona).noun
        let lead = profession.map { String(localized: "cases.new.forProfession", defaultValue: "For \($0.professionName). ", table: "Shell", bundle: L10n.bundle, comment: "New case sheet: the profession the case is opened for. The argument is the profession's name.") } ?? ""
        return lead + noun.newSheetIntro()
    }
    private var disabledReason: String? {
        if working { return "The case is being created." }
        return hasName ? nil : "Type the question the case is to answer, or a title."
    }

    /// Owner 2026-12-07 — the case's own word, and examples from its world (gap review E07: of the profession chosen for it).
    private var word: String { draft.word }
    private var examples: (question: String, title: String) { draft.examples }

    /// The draft with what is typed, for the preview.
    private var typedDraft: NewCaseDraft {
        var d = draft
        d.question = question; d.title = title
        return d
    }

    /// The profession picker: applied at once when nothing entered would be left unused; otherwise the person decides.
    private func requestProfession(_ id: String?) {
        let p = id.flatMap(WorkPersona.init(rawValue:))
        let conflicts = draft.conflicts(changingTo: p)
        if conflicts.isEmpty { draft.setProfession(p, keep: false) } else { pendingProfession = PendingProfession(persona: p, conflicts: conflicts) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(word == "case" ? "New case" : "New \(word)").font(.title2.bold()).padding([.top, .horizontal], 20)
            Text(intro)
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20).padding(.top, 4)
            Form {
                Section(draft.sectionTitle) {
                    TextField("The question (optional)", text: $question, prompt: Text(examples.question), axis: .vertical)
                        .lineLimit(2...4)
                    TextField("Title (optional when you type a question)", text: $title, prompt: Text(examples.title))
                    Picker("Workspace", selection: $workspaceID) {
                        Text(profession == nil ? ShellWords.for(draft.persona).noun.newWorkspace() : String(localized: "cases.new.generalWorkspace", defaultValue: "General (created if needed)", table: "Shell", bundle: L10n.bundle, comment: "New case sheet: the shared General workspace, made if it does not exist yet.")).tag(UUID?.none)
                        ForEach(workspaces) { Text($0.title).tag(Optional($0.id)) }
                    }
                    if profession == nil, workspaceID != nil { Toggle("Bring the workspace's documents into the case", isOn: $bringDocuments) }
                    if profession == nil {
                        Picker("What it is about (optional)", selection: Binding(get: { draft.templateID }, set: { draft.chooseTemplate($0) })) {
                            Text("None — start empty").tag("")
                            Section("Built in") {
                                ForEach(CaseTemplate.all) { Text($0.displayTitle).tag($0.id) }
                            }
                            // Case workflow (owner 2026-12-10): the person's own templates beside the built-in ones, marked.
                            if !userTemplates.isEmpty {
                                Section("Your templates") {
                                    ForEach(userTemplates) { t in
                                        if let v = t.latest { Text("\(v.name) (yours, version \(v.version))").tag(WorkflowTemplateChoice.user(versionID: v.id).id) }
                                    }
                                }
                            }
                        }
                        Button("Manage templates…") { showTemplates = true }.buttonStyle(.platformLink)
                        Picker("Who works on it", selection: $team) {
                            Text("Just me").tag(false)
                            Text("A team (give roles in Case tools ▸ Access)").tag(true)
                        }
                        .pickerStyle(.platformRadioGroup)
                    }
                }
                Section("How this case is worked") {
                    CaseContextFields(proposal: $draft.context, professionFixed: profession != nil,
                                      onProfessionChange: { requestProfession($0) })
                    // D9: this Mac's region is offered, never applied unseen — a case with no country follows no country's
                    // procedure and keeps each amount in its own currency.
                    if let s = NewCaseDraft.offeredCountry(for: draft.context) {
                        Text("No country is set for this case: no country's procedure applies, and dates and amounts are kept as the documents write them. Set your usual country in Settings ▸ Your work.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Use \(CaseCountry.label(s)) (this Mac's region)") { draft.context.country = s }
                            .buttonStyle(.platformLink)
                            .accessibilityIdentifier("caseContext.useMacRegion")
                    }
                }
                if profession == nil {
                    // Someone sorting out their own matter has no "intake": who reported it, a channel, anonymity.
                    let labels = draft.filedLabels
                    if !labels.isEmpty {
                        Section("References") {
                            ForEach(labels, id: \.self) { label in
                                TextField(label + " (optional)", text: Binding(get: { draft.references[label] ?? "" }, set: { draft.references[label] = $0 }))
                            }
                        }
                    }
                    // A genealogist, researcher, journalist or someone with their own matter takes in no reports.
                    if draft.takesInReports {
                        Section {
                            DisclosureGroup("How it came in and what was reported (optional)", isExpanded: $showIntake) { intakeFields }
                        }
                    }
                    // Gap review E07 — what "Create" will make, before it is made (an empty start is said to be one).
                    Section(CaseContextText.text("new.preview.heading", "What will be created")) {
                        ForEach(typedDraft.preview(userTemplates: userTemplates.compactMap(\.latest)), id: \.self) { line in
                            Text(line).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityIdentifier("newCase.preview")
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button(word == "case" ? "Create case" : "Create \(word)") { Task { await create() } }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(reason: disabledReason, remedy: working ? nil : "Type the question or a title.")
                    .accessibilityIdentifier("newCase.create")
            }
            .padding(20)
        }
        .platformFrame(width: 560, height: profession == nil ? 760 : 600)
        .task {
            workspaces = (try? await appState.workspaces?.all(includeArchived: false)) ?? []
            if profession != nil { workspaceID = workspaces.first?.id }
            // In the sample a new case starts in the sample's workspace, so it brings the sample's documents in (a new,
            // empty workspace gave it 0 sources and the sample refuses adding any).
            if SampleArchiveMode.isActive, let sample = workspaces.first(where: { $0.title == SampleReading.sampleWorkspaceTitle }) {
                workspaceID = sample.id
            }
            // Professional Jobs opens the case for its selected profession.
            if let p = profession?.persona, draft.context.personaID != p.rawValue {
                let fresh = CaseContextProposal.forNewWork(persona: p)
                draft.setProfession(p, keep: false)
                draft.context.assignmentID = fresh.assignmentID
            }
            await loadTemplates()
        }
        .confirmationDialog(CaseContextText.text("new.change.title", "Change the profession of this case?"),
                            isPresented: Binding(get: { pendingProfession != nil }, set: { if !$0 { pendingProfession = nil } }),
                            presenting: pendingProfession) { change in
            Button(CaseContextText.text("new.change.keep", "Change, and keep these values")) { draft.setProfession(change.persona, keep: true) }
            Button(CaseContextText.text("new.change.drop", "Change, and drop these values"), role: .destructive) { draft.setProfession(change.persona, keep: false) }
            Button(CaseContextText.text("new.change.cancel", "Keep the current profession"), role: .cancel) {}
        } message: { change in
            Text(String(format: CaseContextText.text("new.change.message", "The new profession does not use: %@. Kept values are filed under their own labels."),
                        change.conflicts.joined(separator: "; ")))
        }
        .sheet(isPresented: $showTemplates, onDismiss: { Task { await loadTemplates() } }) {
            WorkflowTemplatesView { showTemplates = false }.environment(appState)
        }
    }

    private func loadTemplates() async {
        do { userTemplates = try await appState.caseWorkflow?.library.templates(includeWithdrawn: false) ?? [] } catch {
            KalsmritikoshLog.app.error("New case: your templates could not be read: \(error.localizedDescription, privacy: .public)")
        }
    }

    @ViewBuilder private var intakeFields: some View {
        DatePicker("Received", selection: Binding(get: { draft.intake.receivedAt ?? Date() }, set: { draft.intake.receivedAt = $0 }), displayedComponents: .date)
        Picker("Channel", selection: Binding(get: { draft.intake.channel ?? .other }, set: { draft.intake.channel = $0 })) {
            ForEach(CaseIntakeChannel.allCases) { Text($0.label).tag($0) }
        }
        Toggle("Anonymous — store no identity for the person reporting", isOn: $draft.intake.anonymous)
        if !draft.intake.anonymous {
            TextField("Reported by", text: binding(\.complainant))
            TextField("Their contact", text: binding(\.complainantContact))
        }
        TextField("Summary", text: binding(\.allegationSummary), axis: .vertical).lineLimit(3...6)
        TextField("When it happened", text: binding(\.incidentDate), prompt: Text("e.g. 3 March 2026, or March–April 2026"))
        TextField("Where", text: binding(\.incidentLocation))
        TextField("People named", text: binding(\.peopleNamed))
    }

    private func binding(_ kp: WritableKeyPath<CaseIntake, String?>) -> Binding<String> {
        Binding(get: { draft.intake[keyPath: kp] ?? "" }, set: { draft.intake[keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func create() async {
        let name = FirstCaseEntry.title(question: question, typed: title)
        let asked = trimmedQuestion.isEmpty ? nil : trimmedQuestion
        working = true; defer { working = false }
        if let profession {
            if let why = await profession.start(name, asked, workspaceID, draft.context) { error = why } else { done(nil) }
            return
        }
        guard let cases = appState.investigationCases, let svc = appState.caseFiles, let wsRepo = appState.workspaces else {
            error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return
        }
        let actor = InvestigatorProfile.name
        let now = Date()
        do {
            var wsID = workspaceID
            if wsID == nil {
                let ws = Workspace(title: name)
                try await wsRepo.upsert(ws)
                wsID = ws.id
            }
            guard let wsID else { return }
            // CS2 — the case and its professional context are written in one transaction.
            let c = try await cases.createCase(workspaceID: wsID, title: name, purpose: asked ?? draft.intake.allegationSummary, context: draft.context, actor: actor, at: now)
            if bringDocuments, workspaceID != nil {
                _ = try await appState.investigationWorkspaceIntake?.includeWorkspaceSources(caseID: c.id, actor: actor, at: now)
            }
            var profile = try await svc.file.profile(caseID: c.id)
            var filed = draft.intake
            filed.references = draft.filedReferences()
            profile.intake = filed
            profile.owner = actor
            try await svc.file.saveProfile(profile, actor: actor, at: now)
            // Case workflow (owner 2026-12-10): a template — built in or the person's own — is used through the way-of-working
            // service, which records which template and version the case started from.
            if let wf = appState.caseWorkflow, let choice = WorkflowTemplateChoice(id: draft.templateID) {
                let report = try await wf.apply(choice, caseID: c.id, workspaceID: wsID, start: now, newCase: true, currentStoryLayout: nil, actor: actor, at: now)
                if let layout = report.storyLayoutToSet {
                    var s = CaseWorkspaceStore.load(caseID: c.id, defaults: AppDefaults.store)
                    var m = s.map ?? CaseMapWorkspaceMemory()
                    m.storyLayout = layout
                    s.map = m
                    CaseWorkspaceStore.save(s, caseID: c.id, defaults: AppDefaults.store)
                }
            } else if let t = CaseTemplate.template(id: draft.templateID) {
                try await svc.applyTemplate(t, caseID: c.id, workspaceID: wsID, actor: actor, at: now)
            }
            try await svc.file.recordTriage(caseID: c.id, CaseTriage(), actor: actor, at: now)   // intake → triage
            // The case works under the person's persona (its tools first, its words, its auto-fill steps).
            // (The case's profession is its recorded context; the older per-case preference is kept in step for compatibility.)
            if let persona = draft.persona ?? WorkProfile.persona(AppDefaults.store) { PersonaJobsModel.rememberPersona(persona.applicationID, for: c.id) }
            CaseReminders.scheduleSoon(svc: svc, caseID: c.id, caseTitle: c.title)
            if team { CaseMapWorkspaceMemoryHint.openTools(.people, caseID: c.id) }
            done(c.id)
        } catch {
            KalsmritikoshLog.app.error("New case failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Reminders (C-6)

/// The notification store reminders live in (a protocol so tests can watch what erasure removes).
nonisolated protocol CaseReminderCenter: Sendable {
    /// Pending and delivered case reminders: identifier and the title they show.
    func pending() async -> [(id: String, title: String)]
    func delivered() async -> [(id: String, title: String)]
    func removePending(_ ids: [String])
    func removeDelivered(_ ids: [String])
}

/// The system's notification centre. The unit-test host never touches it (no permission prompt, no
/// shared state across parallel hosts); tests inject their own centre.
nonisolated struct SystemCaseReminderCenter: CaseReminderCenter {
    func pending() async -> [(id: String, title: String)] {
        guard !TestHost.isActive else { return [] }
        return await UNUserNotificationCenter.current().pendingNotificationRequests().map { ($0.identifier, $0.content.title) }
    }
    func delivered() async -> [(id: String, title: String)] {
        guard !TestHost.isActive else { return [] }
        return await UNUserNotificationCenter.current().deliveredNotifications().map { ($0.request.identifier, $0.request.content.title) }
    }
    func removePending(_ ids: [String]) {
        guard !TestHost.isActive, !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
    func removeDelivered(_ ids: [String]) {
        guard !TestHost.isActive, !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// Local notifications for case tasks with a due date: one on the morning of the due day. Nothing
/// leaves the Mac; reminders are re-scheduled whenever the case's tasks change.
/// SEC-07 / TEAM-08 — a notification shows on the lock screen, in Notification Centre and in the system's
/// notification database, outside the encrypted ledger and outside erasure. So it names nothing: no
/// task title, no case title, no person — only that a case task is due. Erasing a case removes its
/// reminders (pending and delivered); erasing a person or all data removes every reminder that an
/// older build wrote with titles; erasing all data removes every case reminder.
nonisolated enum CaseReminders {
    /// What every reminder shows (no case content).
    /// CS3c: the notification speaks the interface language (it still names no case, task or person).
    static var title: String { String(localized: "A case task is due today", bundle: L10n.bundle, comment: "Notification title of a task reminder") }
    static var body: String { String(localized: "Open Investigations Made Easy to see which one.", bundle: L10n.bundle, comment: "Notification body of a task reminder") }
    static let idPrefix = "case-"
    static func prefix(_ caseID: UUID) -> String { "\(idPrefix)\(caseID.uuidString)-" }

    /// Where reminders are kept; tests bind their own.
    @TaskLocal static var center: any CaseReminderCenter = SystemCaseReminderCenter()

    /// GUI walk 2026-12-08: started, never awaited, by the screens that save a case or a task. `schedule` waits for the
    /// person's answer to macOS's notification prompt the first time; awaited, New matter's sheet stayed open with its
    /// button greyed until the prompt was answered (it went unanswered in the corner for ten minutes).
    static func scheduleSoon(svc: CaseFileService, caseID: UUID, caseTitle: String) {
        Task { await schedule(svc: svc, caseID: caseID, caseTitle: caseTitle) }
    }

    static func schedule(svc: CaseFileService, caseID: UUID, caseTitle _: String) async {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { return }
        } catch {
            KalsmritikoshLog.app.error("Reminder permission failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        let items: [CaseTaskItem]
        do { items = try await svc.caseTasks(caseID: caseID) } catch {
            KalsmritikoshLog.app.error("Reminder tasks unreadable: \(error.localizedDescription, privacy: .public)")
            items = []
        }
        let prefix = prefix(caseID)
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let cal = Calendar.current
        for item in items where ProfessionalTaskStatus.activeWork.contains(item.task.status) {
            guard let due = item.deadline?.value.date, due > Date() else { continue }
            var when = cal.dateComponents([.year, .month, .day], from: due)
            when.hour = 9
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            let request = UNNotificationRequest(identifier: prefix + item.task.id.uuidString, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
            do { try await center.add(request) } catch {
                KalsmritikoshLog.app.error("Reminder failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Remove reminders, pending and delivered. `caseID` nil = every case reminder (full erase).
    /// Returns how many were removed.
    @discardableResult
    static func remove(caseID: UUID?) async -> Int {
        let match = caseID.map(prefix) ?? idPrefix
        let c = center
        let p = await c.pending().map(\.id).filter { $0.hasPrefix(match) }
        let d = await c.delivered().map(\.id).filter { $0.hasPrefix(match) }
        c.removePending(p)
        c.removeDelivered(d)
        return p.count + d.count
    }

    /// Remove every case reminder whose text is not the content-free one (written by an older build with
    /// the task and case titles, which may name an erased person). Returns how many were removed.
    @discardableResult
    static func removeNamingReminders() async -> Int {
        let c = center
        let p = await c.pending().filter { $0.id.hasPrefix(idPrefix) && $0.title != title }.map(\.id)
        let d = await c.delivered().filter { $0.id.hasPrefix(idPrefix) && $0.title != title }.map(\.id)
        c.removePending(p)
        c.removeDelivered(d)
        return p.count + d.count
    }
}
