//
//  CaseViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 — the standalone screens on the phone and iPad: Cases (S1: create a case
//  offline, its context kept per case, the question and the next action first), Capture (S2: scan, Files, photo or
//  video, a consented interview — into the active case or the safe inbox; permissions asked only when needed) and Review
//  (each item's source, custody and a check of the original against the digest recorded at receipt). Everything reads
//  and writes through CaseStore, which checks the person's role in the case. On iPad the lists and the detail sit side by
//  side (NavigationSplitView); on iPhone they stack. Reports (S6) are not built yet, so there is no Reports tab.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI
import UIKit
import AVFoundation
import UniformTypeIdentifiers

/// The standalone store and the active case, shared by the Cases, Capture and Review tabs.
@MainActor
@Observable
final class CaseWorkspace {
    let store: CaseStore
    private(set) var state: CaseStoreState = .unavailable(.keyMissing)
    private(set) var cases: [StandaloneCase] = []
    var problem: String?
    private let defaults: UserDefaults
    static let actorKey = "kalsmritikosh.standalone.actorName"
    static let activeKey = "kalsmritikosh.standalone.activeCase"

    var actorName: String {
        didSet { defaults.set(actorName, forKey: Self.actorKey) }
    }
    /// The case new material goes to (nil = the safe inbox). Kept on this device only.
    var activeCaseID: UUID? {
        didSet { defaults.set(activeCaseID?.uuidString, forKey: Self.activeKey) }
    }

    init(store: CaseStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        actorName = defaults.string(forKey: Self.actorKey) ?? ""
        activeCaseID = defaults.string(forKey: Self.activeKey).flatMap(UUID.init(uuidString:))
    }

    static func standard() -> CaseWorkspace {
        let root = (try? CaseStore.standardRoot()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("StandaloneCases")
        return CaseWorkspace(store: CaseStore(root: root, keyring: KeychainCaseKeyring()))
    }

    /// Does this device hold standalone cases (protected material for the lock)?
    nonisolated static func hasSavedCases(root: URL? = try? CaseStore.standardRoot()) -> Bool {
        guard let root else { return false }
        return FileManager.default.fileExists(atPath: root.appendingPathComponent(CaseStore.databaseName).path)
    }

    var actor: CaseActor { CaseActor(name: actorName.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var activeCase: StandaloneCase? { cases.first { $0.id == activeCaseID } }

    /// Owner 2026-12-18 — the locale a case's dates, numbers and money are shown in: the interface language with the case's
    /// own country (CaseConventions); a case with no country, or one not loaded, keeps this device's locale.
    func conventions(_ caseID: UUID?) -> Locale {
        CaseConventions.locale(language: Bundle.main.preferredLocalizations.first ?? "en",
                               country: caseID.flatMap { id in cases.first { $0.id == id }?.setup.country })
    }

    func load() async {
        let current = await store.state
        state = current == .ready ? .ready : await store.open()
        await refresh()
    }

    func refresh() async {
        guard state == .ready, !actor.name.isEmpty else { cases = []; return }
        switch await store.cases(for: actor) {
        case .available(let list):
            cases = list
            if let a = activeCaseID, !list.contains(where: { $0.id == a }) { activeCaseID = nil }
        case .unavailable(let u):
            problem = CaseWords.reason(u.reason)
        }
    }

    func create(_ setup: CaseSetup) async -> StandaloneCase? {
        switch await store.createCase(setup, by: actor) {
        case .available(let c):
            activeCaseID = c.id
            await refresh()
            return c
        case .unavailable(let u):
            problem = CaseWords.reason(u.reason)
            return nil
        }
    }

    func lockScreen() { problem = nil }
}

/// The words for the store's outcomes.
enum CaseWords {
    static func reason(_ r: CaseUnavailableReason) -> String {
        switch r {
        case .caseMissing: return ViewerText.text("case.unavailable.missing", "This case is not on this device. Nothing else was searched.")
        case .recordMissing: return ViewerText.text("case.unavailable.record", "This item is not in the case.")
        case .notPermitted: return ViewerText.text("case.unavailable.permission", "Your role in this case does not allow this.")
        case .keyMissing: return ViewerText.text("case.unavailable.key", "The key for your cases is not on this device. Your cases are kept; restore the key with your recovery kit.")
        case .storeUnreadable: return ViewerText.text("case.unavailable.store", "Your cases could not be read. Nothing was changed.")
        case .migrationFailed: return ViewerText.text("case.unavailable.migration", "Your cases could not be updated to this version. They are kept unchanged; try again or contact support.")
        case .lowStorage: return ViewerText.text("case.unavailable.storage", "Not enough free space on this device. Nothing was saved; free some space and try again.")
        case .interrupted: return ViewerText.text("case.unavailable.interrupted", "This was not finished. What reached storage is kept; try again.")
        case .caseClosed: return ViewerText.text("case.unavailable.closed", "The case is closed. Its record stays readable; someone who manages the case can reopen it with a reason.")
        case .incomplete: return ViewerText.text("case.unavailable.incomplete", "Something required is missing (a reason, a note, a passage or an approval). Nothing was saved.")
        }
    }

    static func role(_ r: CaseAccessRole) -> String {
        switch r {
        case .owner: return ViewerText.text("case.role.owner", "Owner")
        case .investigator: return ViewerText.text("case.role.investigator", "Investigator")
        case .reviewer: return ViewerText.text("case.role.reviewer", "Reviewer")
        case .contributor: return ViewerText.text("case.role.contributor", "Contributor")
        case .viewer: return ViewerText.text("case.role.viewer", "Viewer")
        }
    }

    /// A recorded action (case log or handling record); an action this build does not know is shown as stored.
    static func action(_ a: String) -> String {
        switch a {
        case "created": return ViewerText.text("case.action.created", "Case opened")
        case "contextChanged": return ViewerText.text("case.action.contextChanged", "Context changed")
        case "taskAdded": return ViewerText.text("case.action.taskAdded", "Task added")
        case "jobRecordAdded": return ViewerText.text("case.action.jobRecordAdded", "Professional record added")
        case "jobRecordRevised": return ViewerText.text("case.action.jobRecordRevised", "Professional record revised")
        case "jobRecordAccepted": return ViewerText.text("case.action.jobRecordAccepted", "Professional record accepted by a reviewer")
        case "jobRecordReturned": return ViewerText.text("case.action.jobRecordReturned", "Professional record returned by a reviewer")
        case "evidenceAdmitted": return ViewerText.text("case.action.evidenceAdmitted", "Evidence added")
        case "received": return ViewerText.text("case.action.received", "Received")
        case "assigned": return ViewerText.text("case.action.assigned", "Moved from the inbox")
        case "derived": return ViewerText.text("case.action.derived", "Copy made from it")
        case "textRead": return ViewerText.text("case.action.textRead", "Text read on this device")
        case "revised": return ViewerText.text("case.action.revised", "New version (page added or replaced)")
        case "handedOver": return ViewerText.text("case.action.handedOver", "Handed over")
        case "requestAnswered": return ViewerText.text("case.action.requestAnswered", "Received for a request")
        case "closed": return ViewerText.text("case.action.closed", "Case closed")
        case "reopened": return ViewerText.text("case.action.reopened", "Case reopened")
        case "findingDrafted": return ViewerText.text("case.action.findingDrafted", "Finding written")
        case "findingRevised": return ViewerText.text("case.action.findingRevised", "Finding revised")
        case "findingApproved": return ViewerText.text("case.action.findingApproved", "Finding approved")
        case "findingReturned": return ViewerText.text("case.action.findingReturned", "Finding returned")
        case "conflictOpened": return ViewerText.text("case.action.conflictOpened", "Contradiction recorded")
        case "conflictResolved": return ViewerText.text("case.action.conflictResolved", "Contradiction resolved")
        case "enquiryAssigned": return ViewerText.text("case.action.enquiryAssigned", "Line of enquiry assigned")
        case "requestPrepared": return ViewerText.text("case.action.requestPrepared", "Request prepared")
        case "roleGranted": return ViewerText.text("case.action.roleGranted", "Role given")
        case "roleRevoked": return ViewerText.text("case.action.roleRevoked", "Role taken away")
        case "searchRecorded": return ViewerText.text("case.action.searchRecorded", "Search recorded")
        case "reportIssued": return ViewerText.text("case.action.reportIssued", "Report issued")
        case "reportFailed": return ViewerText.text("case.action.reportFailed", "Report not issued (failed)")
        case "sentToDevice": return ViewerText.text("case.action.sentToDevice", "Sent to another of the person's devices")
        case "sharedWithColleague": return ViewerText.text("case.action.sharedWithColleague", "Shared with a colleague")
        case "syncConflictResolved": return ViewerText.text("case.action.syncConflictResolved", "Decision chosen between two devices")
        case "deviceRevoked": return ViewerText.text("case.action.deviceRevoked", "Device taken off the list")
        default: return a
        }
    }

    static func country(_ code: String) -> String {
        switch code {
        case CaseCountry.international: return ViewerText.text("case.country.international", "International or several countries")
        case CaseCountry.unspecified: return ViewerText.text("case.country.unspecified", "Country not stated")
        default: return Locale.current.localizedString(forRegionCode: code) ?? code
        }
    }
}

// MARK: - Cases (S1)

struct CasesTab: View {
    @Bindable var workspace: CaseWorkspace
    @State private var creating = false
    @State private var selection: UUID?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                if workspace.actor.name.isEmpty {
                    Section(ViewerText.text("case.you.header", "Your name in case records")) {
                        TextField(ViewerText.text("case.you.field", "Your name"), text: $workspace.actorName)
                            .textContentType(.name)
                            .onSubmit { Task { await workspace.refresh() } }
                    }
                }
                if let p = workspace.problem { Section { Text(p).foregroundStyle(.red) } }
                Section {
                    ForEach(workspace.cases) { c in
                        NavigationLink(value: c.id) { CaseRow(c: c) }
                    }
                    if workspace.cases.isEmpty, !workspace.actor.name.isEmpty {
                        Text(ViewerText.text("case.none", "No case yet. Start one with a question — it stays on this device, works offline and needs no Mac."))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(ViewerText.text("tab.cases", "Cases"))
            .toolbar {
                Button { creating = true } label: { Label(ViewerText.text("case.new", "New case"), systemImage: "plus") }
                    .disabled(workspace.actor.name.isEmpty || workspace.state != .ready)
                    .accessibilityIdentifier("case.new")
            }
        } detail: {
            if let id = selection, let c = workspace.cases.first(where: { $0.id == id }) {
                // The case keeps its own navigation stack (on iPhone the split view collapses into one): a page pushed from
                // the case (requests, the 3D map, a record the map opens) returns to the case, not to the Cases list
                // (simulator walk 2026-12-17: Back skipped the case and the map's Open record had nowhere to push).
                NavigationStack { CaseDetailView(workspace: workspace, standalone: c) }
                    .id(id)
            } else {
                ContentUnavailableView(ViewerText.text("case.choose", "Choose a case."), systemImage: "folder",
                                       description: Text(ViewerText.text("case.choose.detail", "Its question, evidence and next step show here.")))
            }
        }
        .sheet(isPresented: $creating) { NewCaseSheet(workspace: workspace) { selection = $0 } }
        .onChange(of: selection) { _, id in if let id { workspace.activeCaseID = id } }
        .task { await workspace.load() }
    }
}

struct CaseRow: View {
    let c: StandaloneCase
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(c.setup.title).font(.headline)
            Text(verbatim: "\(ViewerTerms.profession(c.setup.personaID, country: c.setup.country)) · \(CaseWords.country(c.setup.country))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// S1 — a new case: the question first; profession, assignment, an explicit country and jurisdiction, the suggested
/// template (confirmed by the person), owner, scope, recipients and exclusions.
struct NewCaseSheet: View {
    let workspace: CaseWorkspace
    let onCreated: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var title = ""
    @State private var persona = WorkPersona.investigator.rawValue
    @State private var assignment: String?
    @State private var country = CaseCountry.unspecified
    @State private var jurisdiction = ""
    @State private var useTemplate = true
    @State private var owner = ""
    @State private var scope = ""
    @State private var recipients = ""
    @State private var exclusions = ""
    @State private var saving = false
    /// UI review 2026-12-18 I4: the keyboard closes by scrolling or with Done above it.
    @FocusState private var field: Int?

    private var template: String? { CaseTemplateSuggestion.suggested(forPersona: persona) }
    private var ready: Bool {
        !(question + title).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && country != CaseCountry.unspecified && !saving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(ViewerText.text("case.new.question", "The question"), text: $question, axis: .vertical)
                        .focused($field, equals: 1)
                    TextField(ViewerText.text("case.new.title", "Short title (optional)"), text: $title)
                        .focused($field, equals: 2)
                } header: {
                    Text(ViewerText.text("case.new.question.header", "What do you need to find out?"))
                } footer: {
                    // UI review 2026-12-18 I6: what is still needed, said plainly (not as a warning) while Create waits.
                    if (question + title).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(ViewerText.text("case.new.question.required", "Write the question or a short title to create the case."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section(ViewerText.text("case.new.work.header", "Your work")) {
                    Picker(ViewerText.text("case.new.profession", "Profession"), selection: $persona) {
                        ForEach(WorkPersona.allCases) { Text(ViewerCaseWords.profession($0.rawValue)).tag($0.rawValue) }
                    }
                    Picker(ViewerText.text("case.new.assignment", "Assignment"), selection: $assignment) {
                        ForEach(CaseAssignmentCatalog.types(forPersona: persona)) { Text(ViewerCaseWords.assignment($0.id)).tag(String?.some($0.id)) }
                    }
                }
                Section {
                    // UI review 2026-12-18 I3: about 250 places — a searchable list, as Settings ▸ Language & Region.
                    NavigationLink {
                        CountryChooser(selection: $country, countries: Self.countries)
                    } label: {
                        LabeledContent(ViewerText.text("case.new.country", "Country"), value: CaseWords.country(country))
                    }
                    .accessibilityIdentifier("case.new.country")
                    TextField(ViewerText.text("case.new.jurisdiction", "State, province, court or regulator (optional)"), text: $jurisdiction)
                        .focused($field, equals: 3)
                } header: {
                    Text(ViewerText.text("case.new.where.header", "Where"))
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        // Walk 2026-12-17: Create stayed disabled with no word why — the sheet now says what is still needed.
                        if country == CaseCountry.unspecified {
                            Text(ViewerText.text("case.new.country.required", "Choose a country (or International) to create the case."))
                                .accessibilityIdentifier("case.new.country.required")
                        }
                        Text(ViewerText.text("case.new.where.footer", "Choose the country yourself; the app never takes it from this device. Changing the app's language never changes it."))
                    }
                }
                Section {
                    if let template {
                        Toggle(ViewerText.format("case.new.template", "Use the general workflow “%1$@”", ProfessionalJobWords.workflow(template)), isOn: $useTemplate)
                    } else {
                        Text(ViewerText.text("case.new.template.none", "No suggested workflow for this profession; you can work without one.")).font(.callout)
                    }
                } footer: {
                    Text(ViewerText.text("case.new.template.footer", "A general workflow, not a procedure validated for your jurisdiction."))
                }
                Section(ViewerText.text("case.new.scope.header", "Scope")) {
                    TextField(ViewerText.text("case.new.owner", "Case owner (you if empty)"), text: $owner)
                        .focused($field, equals: 4)
                    TextField(ViewerText.text("case.new.scope", "What the case covers (people, period, matters)"), text: $scope, axis: .vertical)
                        .focused($field, equals: 5)
                    TextField(ViewerText.text("case.new.recipients", "Who receives the findings (comma-separated)"), text: $recipients)
                        .focused($field, equals: 6)
                    TextField(ViewerText.text("case.new.exclusions", "What is excluded"), text: $exclusions, axis: .vertical)
                        .focused($field, equals: 7)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(ViewerText.text("case.new", "New case"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.cancel", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ViewerText.text("case.new.create", "Create")) { Task { await create() } }.disabled(!ready)
                        .accessibilityIdentifier("case.create")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(ViewerText.text("common.done", "Done")) { field = nil }
                }
            }
            .onAppear { assignment = CaseAssignmentCatalog.defaultID(forPersona: persona) }
            .onChange(of: persona) { _, p in assignment = CaseAssignmentCatalog.defaultID(forPersona: p) }
        }
    }

    /// Two-letter ISO regions that are countries or territories: the groupings ISO reserves alongside them (European
    /// Union, Eurozone, United Nations, Outlying Oceania) are not places a case is in.
    static let notCountries: Set<String> = ["EU", "EZ", "UN", "QO"]
    static let countries: [String] = Locale.Region.isoRegions.map(\.identifier)
        .filter { CaseCountry.isISOCode($0) && !notCountries.contains($0) }
        .sorted { CaseWords.country($0).localizedStandardCompare(CaseWords.country($1)) == .orderedAscending }

    private func create() async {
        saving = true; defer { saving = false }
        let kind = CaseAssignmentCatalog.type(assignment)?.asksFor ?? "subdivision"
        let setup = CaseSetup(
            title: title, question: question, personaID: persona, assignmentID: assignment, country: country,
            jurisdictions: [CaseJurisdictionRef.typed(jurisdiction, kind: kind)].compactMap { $0 },
            templateID: useTemplate ? template : nil, owner: owner.trimmingCharacters(in: .whitespacesAndNewlines),
            scope: scope, recipients: recipients.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            exclusions: exclusions)
        if let c = await workspace.create(setup) { onCreated(c.id); dismiss() }
    }
}

/// UI review 2026-12-18 I3 — the case's country from a searchable list: International and Not chosen first, then every
/// country by its name in the interface language; the chosen one is ticked. The stored value stays the ISO code.
struct CountryChooser: View {
    @Binding var selection: String
    let countries: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return countries }
        return countries.filter { CaseWords.country($0).localizedStandardContains(q) || $0.localizedCaseInsensitiveCompare(q) == .orderedSame }
    }

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section {
                    row(CaseCountry.international)
                    row(CaseCountry.unspecified)
                }
            }
            Section {
                ForEach(shown, id: \.self) { row($0) }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: ViewerText.text("case.new.country.search", "Search countries"))
        .overlay {
            if shown.isEmpty, !query.trimmingCharacters(in: .whitespaces).isEmpty { ContentUnavailableView.search(text: query) }
        }
        .navigationTitle(ViewerText.text("case.new.country", "Country"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack {
                Text(CaseWords.country(code)).foregroundStyle(Color.primary)
                Spacer()
                if selection == code { Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold) }
            }
        }
        .accessibilityAddTraits(selection == code ? .isSelected : [])
    }
}

/// A case: the question and the next action first, then its context, tasks, evidence and log.
struct CaseDetailView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    @State private var evidence: [EvidenceRecord] = []
    @State private var tasks: [String] = []
    @State private var log: [CaseLogEntry] = []
    @State private var newTask = ""
    @State private var problem: String?
    @State private var board: CaseBoard?

    var body: some View {
        List {
            // S4 — the question, position, missing proof and one next action above the fold.
            CaseBoardSection(workspace: workspace, caseID: standalone.id, board: board)
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
            CaseWorkSections(workspace: workspace, standalone: standalone, board: board)
            Section(ViewerText.text("case.context", "Context")) {
                LabeledContent(ViewerText.text("case.new.profession", "Profession"), value: ViewerTerms.profession(standalone.setup.personaID, country: standalone.setup.country))
                LabeledContent(ViewerText.text("case.new.assignment", "Assignment"), value: ViewerCaseWords.assignment(standalone.setup.assignmentID))
                LabeledContent(ViewerText.text("case.new.country", "Country"), value: CaseWords.country(standalone.setup.country))
                // Owner 2026-12-18: the case's local terms are a machine draft (CaseTerminology.status) — said, not hidden.
                if ViewerTerms.covers(country: standalone.setup.country) {
                    LabeledContent(ViewerTerms.statusLabel, value: ViewerTerms.statusValue).accessibilityIdentifier("case.termsStatus")
                }
                ForEach(standalone.setup.jurisdictions, id: \.id) { j in Text(j.display) }
                if let t = standalone.setup.templateID { LabeledContent(ViewerText.text("case.workflow", "Workflow"), value: ProfessionalJobWords.workflow(t)) }
                LabeledContent(ViewerText.text("case.owner", "Owner"), value: standalone.setup.owner)
                LabeledContent(ViewerText.text("case.role", "Your role"), value: CaseWords.role(standalone.role))
                if !standalone.setup.scope.isEmpty { Text(standalone.setup.scope).font(.callout) }
                if !standalone.setup.recipients.isEmpty { LabeledContent(ViewerText.text("case.recipients", "Recipients"), value: standalone.setup.recipients.joined(separator: ", ")) }
                if !standalone.setup.exclusions.isEmpty { LabeledContent(ViewerText.text("case.exclusions", "Excluded"), value: standalone.setup.exclusions) }
            }
            Section(ViewerText.text("case.tasks", "Tasks")) {
                ForEach(tasks, id: \.self) { Text($0) }
                HStack {
                    TextField(ViewerText.text("case.task.new", "Add a task"), text: $newTask)
                    Button(ViewerText.text("case.task.add", "Add")) { Task { await addTask() } }.disabled(newTask.isEmpty)
                }
            }
            Section(ViewerText.text("case.evidence", "Evidence")) {
                ForEach(evidence) { e in
                    NavigationLink { EvidenceDetailView(workspace: workspace, evidenceID: e.id) } label: { EvidenceRow(e: e, locale: workspace.conventions(standalone.id)) }
                }
                if evidence.isEmpty {
                    Text(ViewerText.text("case.evidence.none", "No evidence in this case yet.")).foregroundStyle(.secondary)
                }
            }
            Section(ViewerText.text("case.log", "Case log")) {
                ForEach(log, id: \.seq) { l in
                    Text(verbatim: "\(CaseConventions.date(l.at, time: .shortened, locale: workspace.conventions(standalone.id))) (\(l.timeZone)) · \(l.actor) · \(CaseWords.action(l.action))").font(.caption)
                }
            }
        }
        .navigationTitle(standalone.setup.title)
        .task(id: standalone.id) { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        let s = workspace.store, a = workspace.actor, id = standalone.id
        evidence = await s.evidenceList(in: id, as: a).value ?? []
        tasks = await s.tasks(in: id, as: a).value ?? []
        log = await s.log(id, as: a).value ?? []
        switch await s.board(id, as: a) {
        case .available(let b): board = b
        case .unavailable(let u): problem = CaseWords.reason(u.reason)
        }
    }

    private func addTask() async {
        let text = newTask; newTask = ""
        if let u = await workspace.store.addTask(text, to: standalone.id, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        await reload()
    }
}

struct EvidenceRow: View {
    let e: EvidenceRecord
    /// The case's conventions (CaseWorkspace.conventions); the device's where the row is not inside a case.
    var locale: Locale = .autoupdatingCurrent
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(e.title).font(.callout)
            Text(verbatim: "\(CaseConventions.date(e.acquiredAt, time: .shortened, locale: locale)) (\(e.acquiredTimeZone)) · \(e.collector)")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Review (S2's custody record)

struct ReviewTab: View {
    let workspace: CaseWorkspace
    @State private var items: [EvidenceRecord] = []
    @State private var inbox: [EvidenceRecord] = []

    var body: some View {
        NavigationSplitView {
            List {
                ActiveCaseBanner(workspace: workspace)
                if items.isEmpty && inbox.isEmpty {
                    // UI review 2026-12-18 I1: an empty Review says what will appear here, not two empty headings.
                    Section {
                        ContentUnavailableView(ViewerText.text("review.empty.title", "Nothing to review yet"), systemImage: "checkmark.seal",
                                               description: Text(ViewerText.text("review.empty.detail", "Scans, photos and recordings from Capture show here with who handled them.")))
                    }
                } else {
                    Section(ViewerText.text("case.evidence", "Evidence")) {
                        ForEach(items) { e in NavigationLink { EvidenceDetailView(workspace: workspace, evidenceID: e.id) } label: { EvidenceRow(e: e) } }
                        if items.isEmpty {
                            Text(workspace.activeCaseID == nil ? ViewerText.text("review.noCase", "No case chosen above.")
                                                               : ViewerText.text("case.evidence.none", "No evidence in this case yet."))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section(ViewerText.text("capture.inbox", "Inbox (not yet in a case)")) {
                        ForEach(inbox) { e in NavigationLink { EvidenceDetailView(workspace: workspace, evidenceID: e.id) } label: { EvidenceRow(e: e) } }
                        if inbox.isEmpty {
                            Text(ViewerText.text("review.inbox.none", "Nothing waiting outside a case.")).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(ViewerText.text("tab.review", "Review"))
        } detail: {
            Text(ViewerText.text("review.choose", "Choose an item to see where it came from and who handled it.")).foregroundStyle(.secondary)
        }
        .task(id: workspace.activeCaseID) { await reload() }
    }

    private func reload() async {
        let s = workspace.store, a = workspace.actor
        if let id = workspace.activeCaseID { items = await s.evidenceList(in: id, as: a).value ?? [] } else { items = [] }
        inbox = await s.evidenceList(in: nil, as: a).value ?? []
    }
}

struct EvidenceDetailView: View {
    let workspace: CaseWorkspace
    let evidenceID: UUID
    @State private var record: EvidenceRecord?
    @State private var check: String?
    @State private var problem: String?
    /// A scan's first page or a photo, made by the store only for someone who may open the item.
    @State private var thumb: UIImage?

    var body: some View {
        List {
            if let r = record {
                Section {
                    if let thumb { Image(uiImage: thumb).resizable().scaledToFit().frame(maxHeight: 180).accessibilityHidden(true) }
                    LabeledContent(ViewerText.text("evidence.acquired", "Acquired"), value: "\(CaseConventions.date(r.acquiredAt, time: .standard, locale: workspace.conventions(r.context.caseID))) (\(r.acquiredTimeZone))")
                    LabeledContent(ViewerText.text("evidence.collector", "Collected by"), value: r.collector)
                    LabeledContent(ViewerText.text("evidence.origin", "Origin"), value: r.origin)
                    Text(r.captureNote).font(.caption)
                    if let n = r.pageCount { LabeledContent(ViewerText.text("evidence.pages", "Pages"), value: "\(n)") }
                    if let d = r.durationSeconds { LabeledContent(ViewerText.text("evidence.duration", "Length"), value: Duration.seconds(d).formatted(.time(pattern: .minuteSecond))) }
                    if let c = r.consent { LabeledContent(ViewerText.text("evidence.consent", "Consent"), value: c) }
                    Text(r.location == nil ? ViewerText.text("evidence.location.none", "Location: not recorded") : ViewerText.text("evidence.location.some", "Location: recorded")).font(.caption)
                }
                Section(ViewerText.text("evidence.received", "As received")) {
                    ForEach(r.parts, id: \.sourceVersionID) { p in
                        Text(verbatim: "\(p.part) · SHA-256 \(p.sha256.prefix(16))… · \(ByteCountFormatter.string(fromByteCount: p.byteSize, countStyle: .file))").font(.caption.monospaced())
                    }
                    Button(ViewerText.text("evidence.check", "Check the original")) { Task { await verify() } }
                    if let check { Text(check).font(.callout) }
                }
                if !r.derivatives.isEmpty {
                    Section(ViewerText.text("evidence.derived", "Made from it")) {
                        ForEach(r.derivatives, id: \.id) { d in Text(verbatim: "\(d.kind) · SHA-256 \(d.sha256.prefix(16))…").font(.caption.monospaced()) }
                    }
                }
                Section(ViewerText.text("evidence.custody", "Handling record")) {
                    ForEach(r.custody, id: \.seq) { c in
                        Text(verbatim: "\(CaseConventions.date(c.at, time: .shortened, locale: workspace.conventions(r.context.caseID))) (\(c.timeZone)) · \(c.actor) · \(CaseWords.action(c.action)) — \(c.detail)").font(.caption)
                    }
                }
                if r.context.caseID != nil {
                    EvidenceWorkSection(workspace: workspace, record: r) { await reload() }
                }
                if r.context.caseID == nil, let active = workspace.activeCase {
                    Section {
                        Button(ViewerText.format("evidence.assign", "Add to “%1$@”", active.setup.title)) { Task { await assign(active.id) } }
                    }
                }
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(record?.title ?? "")
        .task { await reload() }
    }

    private func reload() async {
        switch await workspace.store.evidence(evidenceID, as: workspace.actor) {
        case .available(let r):
            record = r
            if r.kind == .scan || r.kind == .photo {
                thumb = await workspace.store.thumbnail(evidenceID, as: workspace.actor).value.flatMap { UIImage(data: $0) }
            }
        case .unavailable(let u): problem = CaseWords.reason(u.reason)
        }
    }

    private func verify() async {
        switch await workspace.store.verifyOriginal(evidenceID, as: workspace.actor) {
        case .available(let bad):
            check = bad.isEmpty ? ViewerText.text("evidence.check.ok", "Every part matches the digest recorded when it was received.")
                                : ViewerText.format("evidence.check.bad", "Part(s) %1$@ do not match what was received.", bad.map(String.init).joined(separator: ", "))
        case .unavailable(let u): check = CaseWords.reason(u.reason)
        }
    }

    private func assign(_ caseID: UUID) async {
        if let u = await workspace.store.assign(evidenceID, to: caseID, as: workspace.actor).unavailable { problem = CaseWords.reason(u.reason) }
        await reload()
    }
}

/// The active case, always visible while capturing or reviewing; tap to choose another or the inbox.
struct ActiveCaseBanner: View {
    @Bindable var workspace: CaseWorkspace
    var body: some View {
        Section {
            Picker(ViewerText.text("capture.into", "Into"), selection: $workspace.activeCaseID) {
                Text(ViewerText.text("capture.inbox", "Inbox (not yet in a case)")).tag(UUID?.none)
                ForEach(workspace.cases) { Text($0.setup.title).tag(UUID?.some($0.id)) }
            }
            .accessibilityIdentifier("capture.activeCase")
        }
    }
}
#endif
