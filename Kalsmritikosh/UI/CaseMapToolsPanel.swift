//
//  CaseMapToolsPanel.swift
//  Kalsmritikosh
//
//  Smart-map S12 (HELP-04/05/07/08/10, ADAPT-05/06) — minimal, honest entry points for the case services built in S6–S11
//  that had no screen: automation policy and queue, the AI assistant's mode and proposals, money entry and figures, people
//  and roles, relationship patterns, the history set, briefings, and structured exchange files. One sheet from the map's
//  header ("Case tools", ⌃⌘T), a list of tools on the left (↑ ↓ to choose) and the chosen tool on the right. Every tool
//  says what it is for in text above its controls (never hover-only), shows one next action when it is empty or fails, and
//  calls the EXISTING services only — every change is checked by them (roles, closed case, erasure). Nothing here sends
//  anything anywhere; the AI assistant section never runs the AI (it shows and decides proposals).
//

import SwiftUI
import UniformTypeIdentifiers
import os

/// The tools, in the order the list shows them.
enum CaseMapTool: String, CaseIterable, Identifiable, Sendable {
    case automation, assistant, money, casePeople, team, teamFolder, people, patterns, history, closing, briefings, exchange
    // Unified path AI-28 / IN-20 (owner 2026-11-22) — not tested yet.
    case studyDeeper, enrichment
    // Unified path AI-37 / REASON-17 (owner 2026-11-22, round 2) — not tested yet.
    case aiSuggestions, scopeCheck
    // ALCOA ALC-02 (owner 2026-11-24): the person accepts, rejects or corrects each AI finding.
    case aiReview
    // ALCOA ALC-13 (owner 2026-11-24): what the app recorded for this case, per principle, exportable.
    case integrityReport
    // Make it easy (owner 2026-12-06): the map is the case's front, so what was found in the documents is a tool.
    case found
    // Case workflow (owner 2026-12-10): "the way this case is worked" — its plan, questions, tasks in order with their history,
    // automation, saved views and templates. Automation is a part of it (it lists one tool where Automation was listed).
    case workflow
    var id: String { rawValue }
    /// Love programme L2 (owner 2026-12-06): the tools most cases need, listed first; the rest stay one click away under
    /// "More tools" (nothing is removed).
    static let everyday: [CaseMapTool] = [.found, .money, .casePeople, .aiReview, .briefings, .closing]
    static var more: [CaseMapTool] { listed.filter { !everyday.contains($0) } }

    /// Track B B6/B7 (owner 2026-12-05: "switch off, combine, simplify"; merged 2026-12-09). Four tools repeated another
    /// one's job and are now its sections: the AI assistant, AI suggestions and Study deeper are parts of "Review AI
    /// findings" (one place for what the AI did in this case), and Scope check is part of "Briefings" (what goes to a
    /// reader, and whether it is still current). Each keeps its raw value, so a stored or requested tool still opens —
    /// on its section of the tool it now lives in.
    var host: CaseMapTool {
        switch self {
        case .assistant, .aiSuggestions, .studyDeeper: return .aiReview
        case .scopeCheck: return .briefings
        case .automation: return .workflow
        default: return self
        }
    }
    /// A tool's sections, in the order its picker shows them (empty: one part only).
    var sections: [CaseMapTool] {
        switch self {
        case .aiReview: return [.aiReview, .aiSuggestions, .assistant, .studyDeeper]
        case .briefings: return [.briefings, .scopeCheck]
        case .workflow: return [.workflow, .automation]
        default: return []
        }
    }
    /// The name of a section on its tool's picker.
    var sectionTitle: String {
        switch self {
        case .workflow: return "Steps and plan"
        case .automation: return "Automation"
        case .aiReview: return "AI findings"
        case .aiSuggestions: return "Suggestions"
        case .assistant: return "Assistant"
        case .studyDeeper: return "Study deeper"
        case .briefings: return "Briefings"
        case .scopeCheck: return "Still current?"
        default: return title
        }
    }
    /// The tools the lists show: every tool that is not a section of another.
    static var listed: [CaseMapTool] { allCases.filter { $0.host == $0 } }

    /// Owner 2026-12-06 — each persona's own everyday tools, in the order they use them ("Found in the documents" first for
    /// all: it holds Auto-fill). Every other tool stays under More tools; nothing is removed.
    static func everyday(for persona: WorkPersona?) -> [CaseMapTool] {
        switch persona {
        case .lawyer?: return [.found, .casePeople, .aiReview, .history, .briefings, .closing]
        // Track B (2026-12-09): Study deeper is a section of Review AI findings, which these lists already hold.
        case .journalist?: return [.found, .casePeople, .aiReview, .briefings, .history, .patterns]
        case .researcher?, .contentCreator?: return [.found, .aiReview, .patterns, .history, .briefings, .casePeople]
        case .siu?: return [.found, .money, .casePeople, .aiReview, .enrichment, .closing]
        case .forensicAccountant?: return [.found, .money, .patterns, .aiReview, .briefings, .closing]
        case .compliance?: return [.found, .casePeople, .people, .aiReview, .briefings, .closing]
        case .genealogist?: return [.found, .casePeople, .patterns, .history, .aiReview, .briefings]
        case .investigator?, .individual?, nil: return everyday
        }
    }
    static func more(for persona: WorkPersona?) -> [CaseMapTool] { listed.filter { !everyday(for: persona).contains($0) } }
    var title: String {
        switch self {
        case .automation: return String(localized: "map.CaseMapTool.automation.title", defaultValue: "Automation", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (automation).")
        case .assistant: return String(localized: "map.CaseMapTool.assistant.title", defaultValue: "AI assistant", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (assistant).")
        case .money: return String(localized: "map.CaseMapTool.money.title", defaultValue: "Money", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (money).")
        case .casePeople: return String(localized: "map.CaseMapTool.casePeople.title", defaultValue: "People in the case", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (casePeople).")
        case .team: return String(localized: "map.CaseMapTool.team.title", defaultValue: "Team and work", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (team).")
        case .teamFolder: return String(localized: "map.CaseMapTool.teamFolder.title", defaultValue: "Team folder", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (teamFolder).")
        // Track B B9 (2026-12-09): "People and roles" sat beside "People in the case" and read as a second people list;
        // it decides who may do what, so it is named for that.
        case .people: return String(localized: "map.CaseMapTool.people.title", defaultValue: "Access", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (people).")
        case .patterns: return String(localized: "map.CaseMapTool.patterns.title", defaultValue: "Relationship patterns", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (patterns).")
        case .history: return String(localized: "map.CaseMapTool.history.title", defaultValue: "History set", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (history).")
        case .closing: return String(localized: "map.CaseMapTool.closing.title", defaultValue: "Closing and reopening", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (closing).")
        case .briefings: return String(localized: "map.CaseMapTool.briefings.title", defaultValue: "Briefings", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (briefings).")
        case .exchange: return String(localized: "map.CaseMapTool.exchange.title", defaultValue: "Exchange files", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (exchange).")
        case .studyDeeper: return String(localized: "map.CaseMapTool.studyDeeper.title", defaultValue: "Study deeper", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (studyDeeper).")
        case .enrichment: return String(localized: "map.CaseMapTool.enrichment.title", defaultValue: "Check against saved lists", table: "Shell", bundle: L10n.bundle, comment: "Case map: the name of one of the case tools.")  // jargon-ok: the stable translation key names the tool's id, not shown
        case .aiSuggestions: return String(localized: "map.CaseMapTool.aiSuggestions.title", defaultValue: "AI suggestions", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (aiSuggestions).")
        case .scopeCheck: return String(localized: "map.CaseMapTool.scopeCheck.title", defaultValue: "Scope check", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (scopeCheck).")
        case .aiReview: return String(localized: "map.CaseMapTool.aiReview.title", defaultValue: "Review AI findings", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (aiReview).")
        case .integrityReport: return String(localized: "map.CaseMapTool.integrityReport.title", defaultValue: "Data integrity report", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (integrityReport).")
        case .found: return String(localized: "map.CaseMapTool.found.title", defaultValue: "Found in the documents", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (found).")
        case .workflow: return String(localized: "map.CaseMapTool.workflow.title", defaultValue: "Way of working", table: "Shell", bundle: L10n.bundle, comment: "Case map: CaseMapTool title (workflow).")
        }
    }
    var symbol: String {
        switch self {
        case .workflow: return "list.bullet.rectangle"
        case .automation: return "gearshape.2"
        case .assistant: return "sparkles"
        case .money: return "banknote"
        case .casePeople: return "person.text.rectangle"
        case .team: return "person.3.sequence"
        case .teamFolder: return "folder.badge.person.crop"
        case .people: return "person.2"
        case .patterns: return "point.3.connected.trianglepath.dotted"
        case .history: return "clock.arrow.circlepath"
        case .closing: return "archivebox"
        case .briefings: return "doc.richtext"
        case .exchange: return "arrow.left.arrow.right.square"
        case .studyDeeper: return "brain"
        case .enrichment: return "checklist"
        case .aiSuggestions: return "lightbulb"
        case .scopeCheck: return "scope"
        case .aiReview: return "checkmark.rectangle.stack"
        case .integrityReport: return "checkmark.seal"
        case .found: return "doc.text.magnifyingglass"
        }
    }
    /// What the tool is for, shown as text at the top of the section (HELP-04: critical instructions without hovering).
    var purpose: String {
        switch self {
        case .automation: return "What this case's rules may do by themselves, and the work they queued. The mode is never permission to send documents to an AI."
        case .assistant: return "The case's optional AI assistant: its mode and the proposals it returned. Every proposal waits for your decision; the case works fully by hand."
        case .money: return "Record an amount exactly as a document writes it, or import a bank statement file, and see the case's figures. Choose each amount's kind; currencies are never added together, and an entry with no kind is counted as \u{201C}not counted\u{201D} until you choose one."
        case .casePeople: return "Everyone the case concerns, with each role they hold here (a role never implies wrongdoing), a profile whose every line says where it comes from, places they were observed, and their statement."
        case .team: return "Who works on the case and what each person did: the team, work histories, declared capabilities and absences, conflict checks, and who could take a piece of work."
        case .teamFolder: return "Work with other people through a folder you can all reach — a file share, an external disk or a synced folder. Ask for a contribution, take in what comes back through the case's intake, and share assignments; there is no server and no account, and every item says whether it is only on this Mac or already in the folder."
        case .people: return "Who may do what in this case. Working alone you hold every role; giving someone a role makes it a team case."
        case .patterns: return "How two items of the map connect, following only the link types you choose. Reading a pattern records nothing."
        case .history: return "Other cases this case may consult, each with a purpose and a scope. Nothing is copied from them."
        case .closing: return "What each closure recorded (disposition, waived work, what stays unresolved), material that arrived after closure waiting for a decision, and finished work that newer evidence may reopen."
        case .briefings: return "Named, ordered sets of items for a reader. Export one through the export checks from the brief."
        case .exchange: return "Move this case's questions, people, dated events, their sources and your links in and out as a documented file (ime-case-exchange JSON, version 1)."
        case .studyDeeper: return "Ask the app to study the case's people more deeply now instead of waiting: it rebuilds what it has distilled about each one from the documents. With AI analysis off, the result is limited to what the app can read without it."
        case .aiSuggestions: return "The leads, questions and gaps the AI suggested for this case's documents, each tied to the documents it cites and checked to quote them. They are suggestions, never evidence; the AI reader also sees them in the case briefing."
        case .scopeCheck: return "Every answer, method, data set and work product made in this case, with the scope it was made under. One marked Stale was made before the case's documents or scope changed: check it again before relying on it."
        case .aiReview: return "Every finding the AI recorded in this case, with the run, the model asked for and the model that answered. Accept, reject or correct each one; a rejection or correction keeps your reason. Reports can use only accepted findings (final) or all of them (draft)."
        case .integrityReport: return "What the app recorded for this case under each of the twelve principles (ALCOA++ with Secure and Reliable): the audit-chain check, custody and a re-hash of each kept original, AI runs and your decisions, revisions, the access log, time zones, what was not read and why, holds, backups and retention. Built on those principles — it is not a statement of compliance."
        case .enrichment: return "Check the case's people against the sanctions lists already saved on this Mac. Nothing is sent; a list never saved is said, and a name match is a lead to review, never a finding. Registry and court searches are in Online tools."
        case .found: return "The dates, events and people the app and the AI found in this case's documents, not yet in the case. Add any with one click; each keeps its document and quote. Nothing is added by itself."
        case .workflow: return "How this case is worked: its plan, its questions, its tasks in your order with their status, due date, who does them and their history, its saved views and the templates it used. Change any of it here; nothing is deleted, and every change is in the case log. Save it as a template of your own, or use one."
        }
    }
    /// The Help topic that explains it in full.
    var helpTopic: String {
        switch self {
        case .automation: return "concept-case-actions-automation"
        case .assistant: return "concept-case-ai-assistant"
        case .money, .history: return "concept-case-money-history"
        case .people, .casePeople, .team, .teamFolder: return "concept-case-roles-access"
        case .closing: return "concept-case-actions-automation"
        case .patterns: return "task-case-search"
        case .briefings: return "task-case-map-brief"
        case .exchange: return "task-case-interop"
        case .studyDeeper: return "concept-case-ai-assistant"
        case .enrichment: return "task-online-tools"
        case .aiSuggestions, .scopeCheck, .aiReview: return "concept-case-ai-assistant"
        case .integrityReport: return "concept-data-integrity"
        case .found: return "concept-case-ai-assistant"
        case .workflow: return "task-case-way-of-working"
        }
    }
}

struct CaseMapToolsPanel: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let projection: CaseMapProjection?
    let service: CaseMapService?
    @State var tool: CaseMapTool
    let close: () -> Void
    /// Shows a record on the map (the workspace closes the panel and reveals it); nil: no map behind the panel.
    var open: ((CaseMapNodeID) -> Void)? = nil
    /// 3D kit §2 — what the map's current view permits relationship paths to use (nil: the whole projection).
    var pathScope: CaseMapPathScope? = nil
    @State private var showMore = false

    private func toolRow(_ t: CaseMapTool) -> some View {
        Label(t.title, systemImage: t.symbol).tag(t)
            .accessibilityLabel("Tool: \(t.title)")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Case tools", systemImage: "wrench.and.screwdriver").font(.headline)
                Spacer()
                Button("Help for this tool") { SurfaceOpener.openHelp(tool.helpTopic) }.buttonStyle(.platformLink)
                Button("Close") { close() }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            // A fixed-size sheet: the list keeps its width and the detail takes the rest (no split-view proposal involved).
            GeometryReader { geo in
                HStack(spacing: 0) {
                    // Track B (2026-12-09): a tool that is a section of another selects that one in the list.
                    List(selection: Binding(get: { Optional(tool.host) }, set: { if let t = $0, t != tool.host { tool = t } })) {
                        // Owner 2026-12-06: the everyday tools of the persona this case works under.
                        let persona = WorkProfile.persona(forCase: model.caseID)
                        // Persona walk 2026-12-07 — "Your everyday engagement to…" was cut off in the 210-pt list.
                        Section(persona == nil ? "Everyday" : "Your everyday tools") {
                            ForEach(CaseMapTool.everyday(for: persona)) { t in toolRow(t) }
                        }
                        Section("More tools", isExpanded: Binding(get: { showMore || !CaseMapTool.everyday(for: persona).contains(tool.host) },
                                                                  set: { showMore = $0 })) {
                            ForEach(CaseMapTool.more(for: persona)) { t in toolRow(t) }
                        }
                    }
                    .frame(width: 210)
                    .accessibilityIdentifier("case.tools.list")
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(tool.host.title).font(.title3.weight(.semibold))
                            if !tool.host.sections.isEmpty {
                                Picker("Part", selection: $tool) {
                                    ForEach(tool.host.sections) { Text($0.sectionTitle).tag($0) }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .fixedSize()
                                .accessibilityLabel("Part of \(tool.host.title)")
                                .accessibilityIdentifier("case.tools.section")
                            }
                            Text(tool.purpose).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Divider()
                            section
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(width: max(0, geo.size.width - 211), height: geo.size.height)
                    .accessibilityIdentifier("case.tools.detail")
                }
            }
        }
        .platformFrame(width: 860, height: 600)
    }

    @ViewBuilder private var section: some View {
        switch tool {
        case .automation: CaseAutomationTool(caseID: model.caseID, actor: model.actor)
        case .assistant: CaseAssistantTool(caseID: model.caseID, actor: model.actor)
        case .money: CaseMoneyTool(caseID: model.caseID, actor: model.actor)
        case .casePeople: CasePeopleInCaseTool(caseID: model.caseID, actor: model.actor)
        case .team: CaseTeamWorkTool(caseID: model.caseID, actor: model.actor, open: open)
        case .teamFolder: CaseTeamFolderTool(caseID: model.caseID, actor: model.actor)
        case .people: CasePeopleRolesTool(caseID: model.caseID, actor: model.actor)
        case .patterns: CasePatternTool(caseID: model.caseID, actor: model.actor, projection: projection, scope: pathScope)
        case .history: CaseHistorySetTool(caseID: model.caseID, actor: model.actor, service: service, open: open)
        case .closing: CaseMapClosingTool(caseID: model.caseID, actor: model.actor, service: service, open: open)
        case .briefings: CaseBriefingsTool(caseID: model.caseID, actor: model.actor, service: service)
        case .exchange: CaseExchangeTool(caseID: model.caseID, actor: model.actor, title: projection?.title ?? "Case")
        case .studyDeeper: CaseStudyDeeperTool(caseID: model.caseID)
        case .enrichment: CaseLocalEnrichmentTool(caseID: model.caseID)
        case .aiSuggestions: CaseAISuggestionsTool(caseID: model.caseID)
        case .scopeCheck: CaseScopeCheckTool(caseID: model.caseID)
        case .aiReview: CaseAIReviewTool(caseID: model.caseID, actor: model.actor)
        case .integrityReport: CaseIntegrityReportTool(caseID: model.caseID, actor: model.actor)
        case .found: CaseFoundInDocumentsTool(model: model)
        case .workflow: CaseWorkflowTool(caseID: model.caseID, workspaceID: model.workspaceID, actor: model.actor, openAutomation: { tool = .automation })
        }
    }
}

// MARK: - Automation

struct CaseAutomationTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var mode: CaseAutomationMode = .manual
    @State private var version = 0
    @State private var queue: [CaseOutboxItem] = []
    @State private var notice: String?
    /// Unified path ARCH-12 (owner 2026-11-22) — not tested yet: who the case's work may go to.
    @State private var recipients: [CaseExternalRecipient] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Mode", selection: $mode) { ForEach(CaseAutomationMode.allCases, id: \.self) { Text($0.label).tag($0) } }
                .pickerStyle(.platformRadioGroup)
            HStack {
                Button("Set automation mode") { Task { await setMode() } }.caseMapControlHelp("Set automation mode")
                Text("Policy version \(version)").font(.caption).foregroundStyle(.secondary)
            }
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
            Text("Queued and held work").font(.headline)
            if queue.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "Nothing is queued.", bundle: L10n.bundle), next: String(localized: "Automatic work appears here when a new document version arrives and the mode allows it.", bundle: L10n.bundle)))
            }
            ForEach(queue) { item in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.purpose).font(.callout)
                        Text("\(item.state.label)" + (item.stateReason.map { " — \($0)" } ?? "")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if [.queued, .held, .retrying, .failed].contains(item.state) {
                        Button("Cancel queued work") { Task { await cancel(item.id) } }.controlSize(.small).caseMapControlHelp("Cancel queued work")
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if queue.contains(where: { $0.state == .held }) {
                Button("Resume held work") { Task { await resume() } }.caseMapControlHelp("Resume held work")
            }
            if !recipients.isEmpty {
                Text("Authorised recipients").font(.headline)
                ForEach(recipients) { r in
                    Text("\(r.recipient) · \(r.channel) · \(r.contentScope)" + (r.isActive ? "" : " (withdrawn)"))
                        .font(.caption).foregroundStyle(r.isActive ? .primary : .secondary)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let auto = appState.caseAutomation else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then choose Refresh.", bundle: L10n.bundle)); return }
        do {
            let p = try await auto.policy(caseID: caseID)
            mode = p.policy.mode; version = p.version
            queue = try await auto.queue(caseID: caseID)
            recipients = try await auto.externalRecipients(caseID: caseID)
            state = .ready
        } catch {
            KalsmritikoshLog.ui.error("Automation tool: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: String(localized: "reading the automation policy", bundle: L10n.bundle))
        }
    }
    private func setMode() async {
        guard let auto = appState.caseAutomation else { return }
        do { version = try await auto.setMode(caseID: caseID, mode, actor: actor); notice = String(localized: "Mode recorded as policy version \(version).", bundle: L10n.bundle); state = .ready }
        catch { KalsmritikoshLog.ui.error("Automation mode not set: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "changing the case's policy", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func cancel(_ id: UUID) async {
        guard let auto = appState.caseAutomation else { return }
        do { try await auto.cancel(caseID: caseID, id: id, reason: "Cancelled from Case tools", actor: actor); await load() }
        catch { KalsmritikoshLog.ui.error("Automation cancel failed: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "cancelling work", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func resume() async {
        guard let auto = appState.caseAutomation else { return }
        do { let n = try await auto.resumeHeld(caseID: caseID, actor: actor); notice = String(localized: "\(n) items resumed.", bundle: L10n.bundle); await load() }
        catch { KalsmritikoshLog.ui.error("Automation resume failed: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "resuming work", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}

// MARK: - AI assistant (mode, an explicit run, and proposals)

struct CaseAssistantTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var policy = CaseAIPolicy()
    @State private var proposals: [CaseAIProposal] = []
    @State private var reason = ""
    /// Case plan 2026-11-16 (QA-16 / AI-04): an explicit run — nothing runs on navigation; the run's own gates apply (mode,
    /// set-up, daily limit, the case's permission asked once, privileged and restricted documents never sent, cache).
    @State private var taskKind: CaseAITaskKind = .review
    @State private var running = false
    @State private var runReport: String?
    /// Legal review LS29 (2026-12-05): the case text a run sends besides the documents, shown before the run.
    @State private var outsidePreview: [String]?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Mode", selection: $policy.mode) { ForEach(CaseAIMode.allCases, id: \.self) { Text($0.label).tag($0) } }
                .pickerStyle(.platformRadioGroup)
            Button("Set assistant mode") { Task { await setMode() } }.caseMapControlHelp("Set assistant mode")
            CaseToolStateView(state: state)
            HStack {
                Picker("Ask for", selection: $taskKind) {
                    Text("Claims relevant to the open questions").tag(CaseAITaskKind.review)
                    Text("Follow-up actions").tag(CaseAITaskKind.followUps)
                    Text("Links between records").tag(CaseAITaskKind.links)
                    Text("Placing records in branches").tag(CaseAITaskKind.organize)
                    Text("Summaries").tag(CaseAITaskKind.summary)
                }
                .frame(maxWidth: 340)
                Button("Run the assistant") { Task { await reviewBeforeRun() } }
                    .disabled(reason: policy.mode == .off ? "The assistant is off for this case." : (running ? "A run is in progress." : nil),
                              remedy: "Choose a mode other than Off and set it.")
                    .caseMapControlHelp("Run the assistant")
                if running { ProgressView().controlSize(.small) }
            }
            if let runReport { Text(runReport).font(.caption).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("case.ai.runReport") }
            if let lines = outsidePreview {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Besides the documents you allowed, this run sends the AI the case text below.").font(.callout.bold())
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 160)
                    HStack {
                        Button("Send and run") { Task { await sendShown(lines) } }.caseMapControlHelp("Send and run")
                        Button("Cancel") { outsidePreview = nil; runReport = "Not run; nothing was sent." }.caseMapControlHelp("Cancel")
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityIdentifier("case.ai.outsidePreview")
            }
            Text("Proposals waiting for you").font(.headline)
            let open = proposals.filter { $0.state == .proposed || $0.state == .deferred }
            if open.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "No proposal is waiting.", bundle: L10n.bundle), next: String(localized: "Ask the assistant from the case when it is on; everything else works by hand.", bundle: L10n.bundle)))
            }
            if !open.isEmpty {
                TextField("Reason (needed to reject or defer)", text: $reason).textFieldStyle(.roundedBorder)
            }
            ForEach(open) { p in
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.statement).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Text(p.label).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Accept proposal") { Task { await decide(p.id, accept: true, deferring: false) } }.caseMapControlHelp("Accept proposal")
                        Button("Reject proposal") { Task { await decide(p.id, accept: false, deferring: false) } }.caseMapControlHelp("Reject proposal")
                            .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? "A reason is needed." : nil, remedy: "Type the reason above.")
                        Button("Defer proposal") { Task { await decide(p.id, accept: false, deferring: true) } }.caseMapControlHelp("Defer proposal")
                            .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? "A reason is needed." : nil, remedy: "Type the reason above.")
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let ai = appState.caseAIAssist else {
            state = .aiFailed(reason: String(localized: "the assistant is not available on this Mac now.", bundle: L10n.bundle), next: String(localized: "Work on the case by hand; the assistant is optional.", bundle: L10n.bundle))
            return
        }
        do { policy = try await ai.policy(caseID: caseID).policy; proposals = try await ai.proposals(caseID: caseID); state = .ready }
        catch { KalsmritikoshLog.ui.error("Assistant tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading the assistant's proposals", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func setMode() async {
        guard let auto = appState.caseAutomation else { return }
        do { _ = try await auto.setAIPolicy(caseID: caseID, policy, actor: actor); await load() }
        catch { KalsmritikoshLog.ui.error("Assistant mode not set: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "changing the case's policy", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }

    /// Shows what the run sends besides the documents first; with nothing besides the documents it runs at once.
    private func reviewBeforeRun() async {
        guard let ai = appState.caseAIAssist else { return }
        do {
            let lines = try await ai.outsideDocumentsPreview(caseID: caseID)
            if lines.isEmpty { await runAssistant() } else { outsidePreview = lines }
        } catch {
            KalsmritikoshLog.ui.error("Assistant preview failed: \(error.localizedDescription, privacy: .public)")
            runReport = "The run could not start: \(error.localizedDescription)"
        }
    }

    /// Runs only if the case text is still what was shown; anything added meanwhile is shown first (legal review LN25).
    private func sendShown(_ shown: [String]) async {
        guard let ai = appState.caseAIAssist else { return }
        do {
            let now = try await ai.outsideDocumentsPreview(caseID: caseID)
            guard now == shown else { outsidePreview = now; runReport = "The case text changed; check it again before sending."; return }
            outsidePreview = nil
            await runAssistant()
        } catch {
            KalsmritikoshLog.ui.error("Assistant preview failed: \(error.localizedDescription, privacy: .public)")
            runReport = "The run could not start: \(error.localizedDescription)"
        }
    }

    private func runAssistant() async {
        guard let ai = appState.caseAIAssist else { return }
        running = true; defer { running = false }
        do {
            let r = try await ai.run(caseID: caseID, task: CaseAIAssistTask(kind: taskKind), actor: actor)
            runReport = Self.reportLine(r)
            await load()
        } catch {
            KalsmritikoshLog.ui.error("Assistant run failed: \(error.localizedDescription, privacy: .public)")
            runReport = "The run could not start: \(error.localizedDescription)"
        }
    }

    /// What the run did, in plain words (what was sent and what came back as proposals).
    static func reportLine(_ r: CaseAIRunReport) -> String {
        var s: String
        switch r.outcome {
        // CS3c: complete sentences from the catalogue, joined with a space; the excluded documents' names stay as recorded.
        case .done: s = String(localized: "Done: \(r.proposals.count) proposals to review below.", bundle: L10n.bundle)
        case .cached: s = String(localized: "Answered already for the same documents and policy; nothing was sent.", bundle: L10n.bundle)
        case .notRun, .declined, .refused, .failed, .cancelled: s = r.reason ?? String(localized: "Nothing was kept.", bundle: L10n.bundle)
        }
        if let c = r.coverage {
            if c.excluded.isEmpty {
                s += " " + String(localized: "Documents: \(c.sent) of \(c.caseDocuments) sent.", bundle: L10n.bundle)
            } else {
                let names = c.excluded.joined(separator: ", ")
                s += " " + String(localized: "Documents: \(c.sent) of \(c.caseDocuments) sent; not sent: \(names).", bundle: L10n.bundle)
            }
        }
        if !r.suppressed.isEmpty {
            s += " " + String(localized: "\(r.suppressed.count) suggestions already decided were not offered again.", bundle: L10n.bundle)
        }
        return s
    }

    private func decide(_ id: UUID, accept: Bool, deferring: Bool) async {
        guard let ai = appState.caseAIAssist else { return }
        do {
            if accept { _ = try await ai.accept(caseID: caseID, proposalID: id, actor: actor) }
            else { try await ai.decline(caseID: caseID, proposalID: id, deferring: deferring, reason: reason, actor: actor) }
            reason = ""
            await load()
        } catch { KalsmritikoshLog.ui.error("Proposal decision not recorded: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "deciding proposals", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}

// MARK: - Money

/// Money: record an amount by hand (its kind chosen, never assumed; its source document and place in it), import a bank
/// statement file (preview, then all or nothing, then a receipt), change a record's kind as a recorded revision, and see the
/// figures by currency with what they leave out.
struct CaseMoneyTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var ledger: CaseMoneyLedger?
    @State private var documents: [CaseMoneyDocument] = []
    /// Ease fixes A — no default kind: the person chooses one (an unclassified record counts in no figure).
    @State private var kind: CaseMoneyKind?
    @State private var amount = ""
    @State private var day = ""
    @State private var payer = ""
    @State private var payee = ""
    @State private var reference = ""
    @State private var sourceDocument: UUID?
    @State private var locator = ""
    @State private var quote = ""
    @State private var choosingFile = false
    @State private var pendingImport: CaseStatementImportDraft?
    @State private var reclassifying: CaseMoneyRecord?
    /// Case plan 2026-11-16 (MONEY-13): a look-alike pair the person is deciding (one payment or two), with the choice.
    @State private var deciding: CaseMoneyIdentityChoice?
    @State private var notice: String?
    /// Make it easy A2: the amounts found in the case documents, offered to bring in (nil = sheet closed).
    @State private var found: [CaseFoundAmount]?
    @State private var finding = false
    /// A6 — the payment whose approver is being recorded.
    @State private var approving: CaseApprovalDraft?
    /// MONEY-13 — the entry's source being opened.
    @State private var openingSource: CaseMoneySourceTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Make it easy A2 (owner 2026-12-06): what the app already read in the documents comes in with one step.
            HStack {
                Button("Bring in amounts found in the documents…") { Task { await findAmounts() } }
                    .caseMapControlHelp("Bring in amounts found in the documents…")
                    .disabled(reason: finding ? "Looking through the case documents…" : nil, remedy: "Wait a moment.")
                if finding { ProgressView().controlSize(.small) }
            }
            // Persona walk follow-up 2026-12-08: the figures come first (what the money shows), the entry form below them.
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("case.money.notice") }
            if let l = ledger { figures(l) }
            Divider()
            Text("Record one amount").font(.headline)
            entryForm
            Button("Record money…") { Task { await record() } }
                .caseMapControlHelp("Record money…")
                .disabled(reason: recordBlocked)
            Divider()
            HStack {
                // Owner 2026-12-18: the case's country's own word ("Import bank statement or passbook…" in an Indian case).
                Button(CaseTermText.label(.bankStatement, generic: String(localized: "Import bank statement…", bundle: L10n.bundle), caseID: caseID)) { choosingFile = true }
                    .caseMapControlHelp("Import bank statement…")
                // A11 (owner 2026-12-06): a statement already in the case (PDF, scan, Word) is imported from the text read.
                Menu("From a case document…") {
                    ForEach(documents) { d in Button(d.name) { Task { await prepareImport(from: d) } } }
                }
                .fixedSize()
                .caseMapControlHelp("From a case document…")
                .disabled(reason: documents.isEmpty ? "The case has no documents yet." : nil, remedy: "Add documents to the case first.")
                Text("A CSV or tab-separated file, or a statement already in the case, whose header names a date column and debit/credit columns.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { result in
            if case .success(let url) = result { Task { await prepareImport(url) } }
        }
        .sheet(item: $pendingImport) { draft in
            CaseStatementImportSheet(caseID: caseID, actor: actor, draft: draft, accounts: ledger?.accounts.filter(\.isActive) ?? []) { receipt in
                pendingImport = nil
                if let receipt { notice = receipt.summary; Task { await load() } }
            }
        }
        .sheet(isPresented: Binding(get: { found != nil }, set: { if !$0 { found = nil } })) {
            CaseFoundAmountsSheet(found: found ?? []) { chosen in
                found = nil
                if !chosen.isEmpty { Task { await bringIn(chosen) } }
            }
        }
        .sheet(item: $deciding) { choice in
            CaseMoneyIdentitySheet(caseID: caseID, actor: actor, choice: choice) { message in
                deciding = nil
                if let message { notice = message; Task { await load() } }
            }
        }
        .sheet(item: $reclassifying) { r in
            CaseMoneyReclassifySheet(caseID: caseID, actor: actor, record: r) { message in
                reclassifying = nil
                if let message { notice = message; Task { await load() } }
            }
        }
        .sheet(item: $approving) { d in
            CaseApprovalSheet(caseID: caseID, actor: actor, draft: d, documents: documents) { message in
                approving = nil
                if let message { notice = message; Task { await load() } }
            }
        }
        .sheet(item: $openingSource) { t in CaseMoneySourceSheet(target: t) { openingSource = nil } }
        .task { await load() }
    }

    /// MONEY-13 — open the entry's document (the cited version) at its words.
    private func openSource(_ r: CaseMoneyRecord) {
        guard let v = r.sourceVersionID else { return }
        Task {
            guard let file = appState.caseFiles?.file else { return }
            do {
                guard let object = try await file.moneySourceObjectID(caseID: caseID, sourceVersionID: v) else {
                    notice = String(localized: "This entry's document is no longer readable in the case; it cannot be opened.", bundle: L10n.bundle)
                    return
                }
                openingSource = CaseMoneySourceTarget(objectID: object, sourceVersionID: v, quote: r.quote, blockID: r.blockID)
            } catch {
                KalsmritikoshLog.ui.error("Money source not opened: \(error.localizedDescription, privacy: .public)")
                notice = String(localized: "The source could not be opened: \(error.localizedDescription)", bundle: L10n.bundle)
            }
        }
    }

    private var recordBlocked: String? {
        if kind == nil { return "Choose what the amount is (payment, receipt, refund …)." }
        if amount.trimmingCharacters(in: .whitespaces).isEmpty { return "Type the amount as the document writes it." }
        return nil
    }

    @ViewBuilder private var entryForm: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Picker("Kind", selection: $kind) {
                    Text("Choose a kind").tag(CaseMoneyKind?.none)
                    ForEach(CaseMoneyKind.allCases, id: \.self) { k in Text(Self.kindTitle(k)).tag(Optional(k)) }
                }
                TextField("Amount as written (e.g. INR 2.5 lakh)", text: $amount).textFieldStyle(.roundedBorder)
            }
            GridRow {
                TextField("Day (yyyy-MM-dd), optional", text: $day).textFieldStyle(.roundedBorder)
                TextField("Reference, optional", text: $reference).textFieldStyle(.roundedBorder)
            }
            GridRow {
                TextField("Payer as written, optional", text: $payer).textFieldStyle(.roundedBorder)
                TextField("Payee as written, optional", text: $payee).textFieldStyle(.roundedBorder)
            }
            GridRow {
                Picker("Source document (optional)", selection: $sourceDocument) {
                    Text("None — my own entry").tag(UUID?.none)
                    ForEach(documents) { d in Text(d.name).tag(Optional(d.id)) }
                }
                .caseMapControlHelp("Source document (optional)")
                TextField("Page or place in it, optional (e.g. p. 3, row 12)", text: $locator).textFieldStyle(.roundedBorder)
            }
            GridRow {
                TextField("Words as the document writes them, optional", text: $quote).textFieldStyle(.roundedBorder)
                    .gridCellColumns(2)
            }
        }
    }

    /// A kind as the picker shows it; "not yet classified" says what it means.
    static func kindTitle(_ k: CaseMoneyKind) -> String {
        k == .unclassified ? "Not yet classified (counts in no figure)" : k.label
    }

    /// Make it easy A3: the same amount to the same payee, or under the same reference, on different days — for any case.
    @ViewBuilder private func repeats(_ l: CaseMoneyLedger) -> some View {
        let groups = CaseFoundAmounts.repeats(l.records)
        if !groups.isEmpty {
            Text("Amounts that repeat (\(groups.count))").font(.headline)
            Text("The same amount with the same payee or reference on different days. Check each against its documents: it may be one payment recorded twice, or a payment made more than once.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(groups) { g in
                DisclosureGroup {
                    ForEach(g.records, id: \.self) { id in
                        if let r = l.record(id) { CaseMoneyEntryLine(record: r) { openSource($0) } }
                    }
                } label: {
                    Text("\(g.amountText) — \(g.records.count) times, \(g.basis)" + (g.days.isEmpty ? "" : " (\(g.days.joined(separator: ", ")))"))
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("case.money.repeat")
            }
        }
    }

    private func findAmounts() async {
        guard let l = ledger else { return }
        finding = true; defer { finding = false }
        let offered = await appState.caseFoundAmounts(caseID: caseID, existing: l.records)
        if offered.isEmpty { notice = String(localized: "No new amounts were found in the case documents (amounts already recorded are not offered again).", bundle: L10n.bundle) }
        else { found = offered }
    }

    private func bringIn(_ chosen: [CaseFoundAmount]) async {
        guard let file = appState.caseFiles?.file else { return }
        guard PurchaseCenter.shared.allowPaidAction("record money") else { return }
        var added = 0, refused: [String] = []
        for f in chosen {
            do { _ = try await file.recordMoney(caseID: caseID, f.input, actor: actor); added += 1 }
            catch { refused.append("\(f.amountText): \(error.localizedDescription)") }
        }
        var text = String(localized: "\(added) amounts brought in, unclassified — choose each one's kind to count it in the figures.", bundle: L10n.bundle)
        if !refused.isEmpty {
            var list = refused.prefix(3).joined(separator: "; ")
            if refused.count > 3 { list += " …" }
            text += " " + String(localized: "Not brought in: \(list)", bundle: L10n.bundle)
        }
        notice = text
        await load()
    }

    @ViewBuilder private func figures(_ l: CaseMoneyLedger) -> some View {
        let outcomes = l.outcomes()
        Text("Figures by currency").font(.headline)
        if outcomes.byCurrency.isEmpty {
            CaseToolStateView(state: .empty(what: String(localized: "No classified movement yet.", bundle: L10n.bundle), next: String(localized: "Record a payment, receipt, transfer, refund, reversal or fee; other kinds are mentions of money and enter no figure.", bundle: L10n.bundle)))
        }
        // S15 (ARCH-10) — the same canonical lines the map, the report and the AI's money tool show (net included).
        // Case plan 2026-11-16 (MONEY-13): each figure opens to every entry it counts, with where each comes from.
        ForEach(l.figures(), id: \.self) { f in
            let entries = l.records(for: f)
            if entries.isEmpty {
                Text("\(f.figure.label): \(f.text)")
                    .font(.callout.monospacedDigit()).fixedSize(horizontal: false, vertical: true)
            } else {
                DisclosureGroup {
                    // MONEY-13 (audit 2026-12-08): each entry opens its source at the quoted words.
                    ForEach(entries) { r in CaseMoneyEntryLine(record: r) { openSource($0) } }
                } label: {
                    Text(verbatim: "\(f.figure.label): \(f.text) — " + String(localized: "\(entries.count) entries"))
                        .font(.callout.monospacedDigit()).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("case.money.figure")
            }
        }
        whoPaidWhom(l)
        undecidedPairs(l)
        repeats(l)
        // Ease fixes A — what the figures leave out, counted, with the action that fixes it.
        let notCounted = l.unclassified.count
        if notCounted > 0 {
            Label(CaseMoneyTool.notCountedText(notCounted), systemImage: "exclamationmark.circle")
                .font(.callout.weight(.semibold)).foregroundStyle(.orange)
                .accessibilityIdentifier("case.money.notCounted")
        }
        ForEach(outcomes.warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        let current = l.current
        Text("Records (\(current.count))").font(.headline)
        ForEach(current) { r in
            HStack(alignment: .firstTextBaseline) {
                CaseMoneyEntryLine(record: r) { openSource($0) }
                Button("Who approved it…") { approving = CaseApprovalDraft(kind: .payment, record: r) }
                    .controlSize(.small).caseMapControlHelp("Who approved it…")
                Button("Change kind…") { reclassifying = r }.controlSize(.small).caseMapControlHelp("Change kind…")
            }
            ForEach(CaseApprovals.mapLines(l.approvals, record: r.id), id: \.self) { line in
                Label(line, systemImage: "checkmark.seal").font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        let replaced = l.amended.count
        if replaced > 0 { Text("\(replaced) records replaced by a revision are kept and shown in the money report; they count in no figure.").font(.caption).foregroundStyle(.secondary) }
        Divider()
        // A6 (owner audit 2026-12-08): who approved each payment or decision, with its source.
        CaseApprovalsBlock(caseID: caseID, actor: actor, ledger: l) { Task { await load() } }
        Divider()
        // QA-16 (2026-11-17): rates, account relationships and gaps (MONEY-08/09/11).
        CaseMoneyMoreBlock(caseID: caseID, actor: actor, ledger: l, documents: documents) { message in notice = message; Task { await load() } }
    }

    /// Persona walk 2026-12-07 (the forensic accountant): who paid whom, per currency, each payment once; each line opens
    /// to the records it counts, with where each comes from.
    @ViewBuilder private func whoPaidWhom(_ l: CaseMoneyLedger) -> some View {
        let flows = l.flows()
        if !flows.isEmpty {
            Text("Who paid whom (\(flows.count))").font(.headline)
            Text("Each payment counted once, per currency — currencies are never added together. A party is the account's recorded holder, else the account, else the name as written.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(flows) { f in
                DisclosureGroup {
                    ForEach(f.records, id: \.self) { id in
                        if let r = l.record(id) { CaseMoneyEntryLine(record: r) { openSource($0) } }
                    }
                } label: {
                    Text(f.line).font(.callout.monospacedDigit()).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("case.money.flow")
            }
        }
    }

    /// Look-alike pairs counted once until a person decides; each decision needs a reason and is kept (append-only).
    @ViewBuilder private func undecidedPairs(_ l: CaseMoneyLedger) -> some View {
        let pairs = l.undecidedPairs()
        if !pairs.isEmpty {
            Text("Possibly the same payment (\(pairs.count))").font(.headline)
            Text("Each pair is counted once until you decide. Same amount is not the same payment: decide from the documents.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                VStack(alignment: .leading, spacing: 4) {
                    ForEach([pair.a, pair.b]) { r in
                        Text(CaseMoneyTool.recordLine(r) + " · " + r.provenance).font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Button("Same payment…") { deciding = CaseMoneyIdentityChoice(a: pair.a, b: pair.b, decision: .sameTransaction) }
                            .controlSize(.small).caseMapControlHelp("Same payment…")
                        Button("Two payments…") { deciding = CaseMoneyIdentityChoice(a: pair.a, b: pair.b, decision: .distinct) }
                            .controlSize(.small).caseMapControlHelp("Two payments…")
                    }
                }
                .padding(6)
                .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityIdentifier("case.money.undecidedPair")
            }
        }
    }

    static func notCountedText(_ n: Int) -> String {
        String(localized: "\(n) entries not counted: choose a kind (“Change kind…”).", bundle: L10n.bundle)
    }

    static func recordLine(_ r: CaseMoneyRecord) -> String {
        var s = "\(kindTitle(r.kind)): \(r.display)"
        if let d = r.date ?? r.dateText { s += " — \(d)" }
        if let ref = r.reference { s += " — \(ref)" }
        return s
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do {
            ledger = try await file.moneyLedger(caseID: caseID)
            documents = try await file.moneyCaseDocuments(caseID: caseID)
            state = .ready
        } catch { KalsmritikoshLog.ui.error("Money tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading money records", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }

    private func record() async {
        guard let file = appState.caseFiles?.file, let kind else { return }
        guard PurchaseCenter.shared.allowPaidAction("record money") else { return }
        var input = CaseMoneyRecordInput(kind: kind, amountText: amount)
        let d = day.trimmingCharacters(in: .whitespaces)
        input.date = d.isEmpty ? nil : d
        input.reference = reference; input.payerName = payer; input.payeeName = payee
        input.quote = quote
        if let doc = documents.first(where: { $0.id == sourceDocument }) {
            input.sourceVersionID = doc.id
            input.sourceName = CaseMoneyTool.sourceName(doc.name, locator: locator)
        }
        do {
            _ = try await file.recordMoney(caseID: caseID, input, actor: actor)
            amount = ""; quote = ""; locator = ""; self.kind = nil
            notice = "Recorded."
            await load()
        } catch { KalsmritikoshLog.ui.error("Money not recorded: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "recording money", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }

    /// The source's name with the place in it ("Statement March.pdf, p. 3").
    static func sourceName(_ name: String, locator: String) -> String {
        let l = locator.trimmingCharacters(in: .whitespaces)
        return l.isEmpty ? name : "\(name), \(l)"
    }

    /// A11 — a statement in the case: its read text goes through the same preview, tied to the document itself.
    private func prepareImport(from document: CaseMoneyDocument) async {
        guard let file = appState.caseFiles?.file else { return }
        guard PurchaseCenter.shared.allowPaidAction("import a statement", importing: true) else { return }
        do {
            let text = try await file.moneyDocumentText(caseID: caseID, document: document.id)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                notice = String(localized: "Nothing was imported: no text was read from “\(document.name)”.", bundle: L10n.bundle); return
            }
            pendingImport = CaseStatementImportDraft(fileName: document.name, text: text, sha256: document.contentHash, document: document)
        } catch {
            KalsmritikoshLog.ui.error("Statement document not read: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: String(localized: "importing a statement", bundle: L10n.bundle))
        }
    }

    private func prepareImport(_ url: URL) async {
        guard let file = appState.caseFiles?.file else { return }
        guard PurchaseCenter.shared.allowPaidAction("import a statement", importing: true) else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                notice = String(localized: "Nothing was imported: the file is not text.", bundle: L10n.bundle); return
            }
            let digest = CaseStatementImportDraft.sha256(data)
            let match = try await file.moneyCaseDocument(caseID: caseID, sha256: digest)
            pendingImport = CaseStatementImportDraft(fileName: url.lastPathComponent, text: text, sha256: digest, document: match)
        } catch {
            KalsmritikoshLog.ui.error("Statement file not read: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: String(localized: "importing a statement", bundle: L10n.bundle))
        }
    }
}

// MARK: - People and roles

struct CasePeopleRolesTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var grants: [CaseAccessGrant] = []
    @State private var name = ""
    @State private var role: CaseAccessRole = .reviewer
    @State private var reason = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if grants.filter(\.isActive).isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "Working alone: you hold every role.", bundle: L10n.bundle), next: String(localized: "Give a role to a person only when someone else works on this case.", bundle: L10n.bundle)))
            }
            ForEach(grants.filter(\.isActive)) { g in
                HStack {
                    Text(g.line).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Remove role…") { Task { await revoke(g.id) } }.controlSize(.small).caseMapControlHelp("Remove role…")
                        .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? "A reason is needed." : nil, remedy: "Type the reason below.")
                }
            }
            Divider()
            HStack {
                TextField("Person's name", text: $name).textFieldStyle(.roundedBorder)
                Picker("Role", selection: $role) { ForEach(CaseAccessRole.allCases, id: \.self) { Text($0.label).tag($0) } }.frame(maxWidth: 200)
            }
            TextField("Reason (recorded in the access history)", text: $reason).textFieldStyle(.roundedBorder)
            Button("Give a role…") { Task { await grant() } }.caseMapControlHelp("Give a role…")
                .disabled(reason: name.trimmingCharacters(in: .whitespaces).isEmpty || reason.trimmingCharacters(in: .whitespaces).isEmpty ? "A name and a reason are needed." : nil)
            CaseToolStateView(state: state)
            Text("Names are recorded on this Mac; they are not signed-in accounts.").font(.caption).foregroundStyle(.secondary)
        }
        .task { await load() }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do { grants = try await file.accessGrants(caseID: caseID); state = .ready }
        catch { KalsmritikoshLog.ui.error("Roles tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading the case's roles", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func grant() async {
        guard let file = appState.caseFiles?.file else { return }
        do { _ = try await file.grantAccess(caseID: caseID, to: name, role: role, reason: reason, actor: actor); name = ""; reason = ""; await load() }
        catch { KalsmritikoshLog.ui.error("Role not given: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "giving roles", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func revoke(_ id: UUID) async {
        guard let file = appState.caseFiles?.file else { return }
        do { try await file.revokeAccess(caseID: caseID, grantID: id, reason: reason, actor: actor); reason = ""; await load() }
        catch { KalsmritikoshLog.ui.error("Role not removed: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "removing roles", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}

// MARK: - Relationship patterns

struct CasePatternTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let projection: CaseMapProjection?
    /// 3D kit §2 — the view's permitted records and links: the pickers offer only them and the search follows only them,
    /// so a folded, hidden or filtered record can neither carry a path nor show in a count.
    var scope: CaseMapPathScope? = nil
    @State private var from: CaseMapNodeID?
    @State private var to: CaseMapNodeID?
    @State private var lines: [String] = []
    @State private var name = ""
    @State private var state: CaseToolState = .ready
    @State private var lastQuery: CaseMapPathQuery?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let p = projection, p.nodes.count > 1 {
                Picker("From", selection: $from) {
                    Text("Choose an item").tag(CaseMapNodeID?.none)
                    ForEach(choices(p)) { n in Text("\(n.kind.label): \(String(n.title.prefix(60)))").tag(Optional(n.id)) }
                }
                Picker("To", selection: $to) {
                    Text("Any item").tag(CaseMapNodeID?.none)
                    ForEach(choices(p)) { n in Text("\(n.kind.label): \(String(n.title.prefix(60)))").tag(Optional(n.id)) }
                }
                HStack {
                    Button("Find paths") { find(p) }.caseMapControlHelp("Find paths")
                        .disabled(reason: from == nil ? "Choose where the path starts." : nil)
                    // Unified path GRAPH-13 (owner 2026-11-22, round 2) — not tested yet. The same bounded breadth-first
                    // search as Connections' "Search deeper": up to 8 links and 200,000 steps; the receipt states any cut.
                    Button("Search deeper") { find(p, deeper: true) }.caseMapControlHelp("Find paths")
                        .disabled(reason: from == nil ? "Choose where the path starts." : nil)
                }
                ForEach(lines, id: \.self) { Text($0).font(.caption).fixedSize(horizontal: false, vertical: true) }
                if lastQuery != nil {
                    HStack {
                        TextField("Pattern name", text: $name).textFieldStyle(.roundedBorder)
                        Button("Save pattern") { Task { await save() } }.caseMapControlHelp("Save pattern")
                            .disabled(reason: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Give the pattern a name." : nil)
                    }
                }
            } else {
                CaseToolStateView(state: .empty(what: String(localized: "The map has fewer than two items.", bundle: L10n.bundle), next: String(localized: "Record a question and bring documents into the case; patterns connect what is on the map.", bundle: L10n.bundle)))
            }
            CaseToolStateView(state: state)
        }
    }

    private func find(_ p: CaseMapProjection, deeper: Bool = false) {
        guard let from else { return }
        var q = CaseMapPathQuery(from: from, to: to)
        if deeper { q.maxLength = Self.deeperLength; q.maxSteps = Self.deeperSteps }   // Unified path GRAPH-13 (owner 2026-11-22, round 2) — not tested yet.
        switch CaseMapPathSearch.run(q, in: p, scope: scope) {
        case .success(let r): lines = r.lines; lastQuery = q; state = .ready
        case .failure(let e):
            lastQuery = nil
            switch e {
            case .rejected(let why): state = .blocked(reason: why.joined(separator: " "), next: String(localized: "Change the start, end or limits and choose Find paths again.", bundle: L10n.bundle))
            case .notInMap(let what): state = .empty(what: String(localized: "\(what) is not on the map now.", bundle: L10n.bundle), next: String(localized: "Choose Refresh on the map, then pick the items again.", bundle: L10n.bundle))
            }
        }
    }
    private func choices(_ p: CaseMapProjection) -> [CaseMapNode] {
        guard let scope else { return p.nodes }
        return p.nodes.filter { scope.nodes.contains($0.id) }
    }
    /// Unified path GRAPH-13 (owner 2026-11-22, round 2) — not tested yet. "Search deeper" bounds (Connections uses 8 steps).
    static let deeperLength = 8
    static let deeperSteps = 200_000
    private func save() async {
        guard let db = appState.database, let q = lastQuery else { return }
        do { _ = try await CaseSearchRepository(database: db).savePattern(caseID: caseID, name: name, kind: .live, query: q, result: nil, fence: nil, actor: actor); name = ""; state = .ready }
        catch { KalsmritikoshLog.ui.error("Pattern not saved: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "saving patterns", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}

// MARK: - History set

struct CaseHistorySetTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    var service: CaseMapService? = nil
    var open: ((CaseMapNodeID) -> Void)? = nil
    @State private var state: CaseToolState = .loading
    @State private var sources: [CaseHistorySource] = []
    @State private var cases: [CaseloadRow] = []
    @State private var other: UUID?
    @State private var purpose = ""
    @State private var scope: CaseHistoryScope = .identifiersOnly

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if sources.filter(\.isActive).isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "No other case is in this case's history set.", bundle: L10n.bundle), next: String(localized: "Add one below with the purpose you need it for.", bundle: L10n.bundle)))
            }
            ForEach(sources.filter(\.isActive)) { s in
                Text("\(s.kind.label): \(historySourceName(s)) — \(s.purpose) (\(s.scope.label))").font(.callout)
                // QA-16 (2026-11-17): compare, reference, known-at and review for a case in the set.
                if s.kind == .case, s.originCaseID != nil, cases.contains(where: { $0.caseID == s.originCaseID }) {
                    CaseHistoryReviewBlock(caseID: caseID, actor: actor, source: s, originTitle: historySourceName(s), service: service)
                }
            }
            Divider()
            Picker("Case", selection: $other) {
                Text("Choose a case").tag(UUID?.none)
                ForEach(cases.filter { $0.caseID != caseID }) { c in Text(c.title).tag(Optional(c.caseID)) }
            }
            Picker("Scope", selection: $scope) { ForEach(CaseHistoryScope.allCases, id: \.self) { Text($0.label).tag($0) } }
            TextField("Purpose (why this case may be consulted)", text: $purpose).textFieldStyle(.roundedBorder)
            Button("Add to history set…") { Task { await add() } }.caseMapControlHelp("Add to history set…")
                .disabled(reason: other == nil || purpose.trimmingCharacters(in: .whitespaces).isEmpty ? "Choose a case and state the purpose." : nil)
            CaseToolStateView(state: state)
            Divider()
            // HISTORY-01: identifiers chosen to be looked for in other cases, each with its matching basis.
            CaseOverlapIdentifiersBlock(caseID: caseID, actor: actor, service: service)
        }
        .task { await load() }
    }

    /// The other case's title, or "an erased case" when it no longer exists (SEC-07).
    private func historySourceName(_ s: CaseHistorySource) -> String {
        if let title = cases.first(where: { $0.caseID == s.originCaseID })?.title { return title }
        if s.kind == .case { return "an erased case" }
        return s.externalName ?? s.collectionRef ?? "—"
    }

    private func load() async {
        guard let svc = appState.caseFiles else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        do {
            sources = try await svc.file.historySources(caseID: caseID)
            cases = try await svc.caseload(includeArchived: true)
            state = .ready
        } catch { KalsmritikoshLog.ui.error("History set tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading the history set", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func add() async {
        guard let file = appState.caseFiles?.file, let other else { return }
        do { _ = try await file.addHistorySource(caseID: caseID, kind: .case, originCaseID: other, purpose: purpose, scope: scope, actor: actor); purpose = ""; await load() }
        catch { KalsmritikoshLog.ui.error("History source not added: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "changing the history set", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}

// MARK: - Briefings

struct CaseBriefingsTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let service: CaseMapService?
    @State private var state: CaseToolState = .loading
    @State private var briefings: [CaseBriefing] = []
    @State private var title = ""
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if briefings.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "No briefing yet.", bundle: L10n.bundle), next: String(localized: "Create one below, then add items to it from the Brief (“Add step”).", bundle: L10n.bundle)))
            }
            ForEach(briefings) { b in
                HStack {
                    VStack(alignment: .leading) {
                        Text(b.title).font(.callout)
                        Text(b.frozenAt == nil ? "Follows the case as it is now" : "Frozen").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Export this briefing…") { export(b) }.controlSize(.small).caseMapControlHelp("Export this briefing…")
                }
            }
            HStack {
                TextField("Title (e.g. For the director)", text: $title).textFieldStyle(.roundedBorder)
                Button("Create briefing") { Task { await create() } }.caseMapControlHelp("Create briefing")
                    .disabled(reason: title.trimmingCharacters(in: .whitespaces).isEmpty ? "Give the briefing a title." : nil)
            }
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
        }
        .task { await load() }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do { briefings = try await file.briefLedger(caseID: caseID).briefings.filter { $0.withdrawnAt == nil }; state = .ready }
        catch { KalsmritikoshLog.ui.error("Briefings tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading briefings", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func create() async {
        guard let file = appState.caseFiles?.file else { return }
        do { _ = try await file.createBriefing(caseID: caseID, title: title, purpose: nil, actor: actor); title = ""; await load() }
        catch { KalsmritikoshLog.ui.error("Briefing not created: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "creating briefings", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func export(_ b: CaseBriefing) {
        guard let outputs = appState.caseOutputs, let service else { notice = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let caseID = caseID, actor = actor
        Task { notice = await CaseMapExportRoutes.exportBriefing(outputs: outputs, caseID: caseID, briefingID: b.id, title: b.title, actor: actor, service: service) }
    }
}

// MARK: - Exchange files (ADAPT-06)

struct CaseExchangeTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let title: String
    @State private var state: CaseToolState = .loading
    @State private var receipts: [CaseExchangeReceipt] = []
    @State private var notice: String?
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Supported: questions, people (with a role), dated events with their source references, and the links you drew between them. Not supported: documents themselves, money, tasks, reports and decisions — an import lists every field it did not take.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Export structured exchange (JSON)…") { export() }.caseMapControlHelp("Export structured exchange (JSON)…")
                Button("Import structured exchange (JSON)…") { importing = true }.caseMapControlHelp("Import structured exchange (JSON)…")
            }
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true) }
            PhoneCaseBlock(caseID: caseID, actor: actor)
            Text("Import receipts").font(.headline)
            if receipts.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "Nothing imported yet.", bundle: L10n.bundle), next: String(localized: "Import a file exported from this app or written to the documented format.", bundle: L10n.bundle)))
            }
            ForEach(receipts, id: \.id) { r in
                VStack(alignment: .leading, spacing: 2) {
                    Text("From \(r.sourceSystem): \(r.summary)").font(.callout).fixedSize(horizontal: false, vertical: true)
                    ForEach(r.skipped + r.unsupportedFields.map { "Unsupported field: \($0)" } + r.limitations, id: \.self) {
                        Text($0).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { Task { await importFile(url) } }
        }
        .task { await load() }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do { receipts = try await file.exchangeImports(caseID: caseID); state = .ready }
        catch { KalsmritikoshLog.ui.error("Exchange tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading import receipts", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func export() {
        guard let outputs = appState.caseOutputs, let file = appState.caseFiles?.file else { notice = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let caseID = caseID, actor = actor, title = title
        Task { notice = await CaseMapExportRoutes.exportExchange(outputs: outputs, file: file, caseID: caseID, title: title, actor: actor) }
    }
    private func importFile(_ url: URL) async {
        guard let file = appState.caseFiles?.file else { return }
        guard PurchaseCenter.shared.allowPaidAction("import into the case") else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let r = try await file.importExchange(caseID: caseID, data: data, actor: actor)
            notice = r.summary
            await load()
        } catch {
            KalsmritikoshLog.ui.error("Exchange import refused: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: String(localized: "importing into the case", bundle: L10n.bundle))
        }
    }
}

// MARK: - ADAPT-05: supplied summaries on an unread document (inspector)

struct CaseSuppliedSummaryBlock: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let node: CaseMapNode
    @State private var summaries: [CaseSuppliedSummary] = []
    @State private var adding = false
    @State private var text = ""
    @State private var suppliedBy = ""
    @State private var basis = ""
    @State private var error: String?

    private var versions: Set<UUID> { Set(node.sources.compactMap(\.sourceVersionID)) }
    private var objects: Set<UUID> { Set(node.sources.compactMap(\.objectID)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(summaries.filter { $0.isActive }) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.label).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(s.summary).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .padding(6)
                .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                .accessibilityElement(children: .combine)
            }
            if node.status.kind == .failed || node.status.kind == .unassessed {
                Button("Attach a supplied summary…") { adding = true }.caseMapControlHelp("Attach a supplied summary…")
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .task(id: node.id) { await load() }
        .sheet(isPresented: $adding) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Attach a supplied summary").font(.headline)
                Text("For material the app could not read. It is shown as supplied by the person named — never as the document's words — and the original stays as it is.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                TextField("The summary, as supplied", text: $text, axis: .vertical).lineLimit(3...8)
                TextField("Who supplied it", text: $suppliedBy)
                TextField("Basis (e.g. the custodian's covering letter), optional", text: $basis)
                HStack {
                    Spacer()
                    Button("Cancel") { adding = false }.keyboardShortcut(.cancelAction)
                    Button("Attach") { Task { await add() } }.keyboardShortcut(.defaultAction)
                        .disabled(reason: text.trimmingCharacters(in: .whitespaces).isEmpty || suppliedBy.trimmingCharacters(in: .whitespaces).isEmpty ? "The summary and who supplied it are needed." : nil)
                }
            }
            .padding(16).platformFrame(width: 460)
        }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { return }
        do {
            summaries = try await file.suppliedSummaries(caseID: caseID).filter { s in
                (s.sourceVersionID.map(versions.contains) ?? false) || (s.objectID.map(objects.contains) ?? false)
            }
        } catch { KalsmritikoshLog.ui.error("Supplied summaries not read: \(error.localizedDescription, privacy: .public)") }
    }
    private func add() async {
        guard let file = appState.caseFiles?.file else { return }
        do {
            _ = try await file.addSuppliedSummary(caseID: caseID, sourceVersionID: node.sources.first?.sourceVersionID, objectID: node.sources.first?.objectID,
                                                  sourceName: node.title, summary: text, suppliedBy: suppliedBy, basis: basis, actor: actor)
            adding = false; text = ""; error = nil
            await load()
        } catch {
            KalsmritikoshLog.ui.error("Supplied summary not attached: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}

// MARK: - HELP-01: start a case from its question (Ease fixes B: the one "New case…" sheet, NewCaseSheet in CasesView)

nonisolated enum FirstCaseEntry {
    /// The ways in, and how many screens each takes before case work starts.
    enum Start: String, CaseIterable, Sendable {
        case question, documents, existingCase, sample
        var title: String {
            switch self {
            case .question: return String(localized: "map.Start.question.title", defaultValue: "New case…", table: "Shell", bundle: L10n.bundle, comment: "Case map: Start title (question).")
            case .documents: return String(localized: "map.Start.documents.title", defaultValue: "Start with my documents", table: "Shell", bundle: L10n.bundle, comment: "Case map: Start title (documents).")
            case .existingCase: return String(localized: "map.Start.existingCase.title", defaultValue: "Resume a case", table: "Shell", bundle: L10n.bundle, comment: "Case map: Start title (existingCase).")
            case .sample: return String(localized: "map.Start.sample.title", defaultValue: "Try a sample case", table: "Shell", bundle: L10n.bundle, comment: "Case map: Start title (sample).")
            }
        }
        /// Screens between the choice and the case's own work (the question start is one short sheet).
        var screensToCaseWork: Int {
            switch self {
            case .question: return 1
            case .documents: return 5
            case .existingCase: return 1
            case .sample: return 1
            }
        }
    }
    static let pendingKey = "kalsmritikosh.cases.startFromQuestion"
    /// Ease fixes B — "New case…" from the File menu (or the first screen): Cases opens with the one new-case sheet.
    static let newCaseRequested = Notification.Name("kalsmritikosh.cases.newCaseRequested")

    @MainActor static func requestNewCase() {
        AppDefaults.store.set(true, forKey: pendingKey)
        SurfaceOpener.open(.cases)
        NotificationCenter.default.post(name: newCaseRequested, object: nil)
    }

    /// The case title from the question when none is typed: its first line, at most 80 characters, without a trailing "?".
    static func title(question: String, typed: String) -> String {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { return t }
        let first = question.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).first ?? ""
        let trimmed = String(first.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: "? ").union(.whitespaces))
        return trimmed.isEmpty ? "New case" : trimmed
    }
}

/// Which tool to open when a case first opens on the map (set by the question start when a team was chosen).
@MainActor
enum CaseMapWorkspaceMemoryHint {
    private static var pending: [UUID: CaseMapTool] = [:]
    static func openTools(_ tool: CaseMapTool, caseID: UUID) { pending[caseID] = tool }
    static func take(caseID: UUID) -> CaseMapTool? { pending.removeValue(forKey: caseID) }
}


/// A look-alike pair and the decision the person is about to record (case plan 2026-11-16, MONEY-13).
struct CaseMoneyIdentityChoice: Identifiable {
    let a: CaseMoneyRecord
    let b: CaseMoneyRecord
    let decision: CaseMoneyIdentityDecision.Decision
    var id: String { a.id.uuidString + b.id.uuidString + decision.rawValue }
}

/// Record that two look-alike records are one payment or two, with a reason (MONEY-04's append-only decision).
struct CaseMoneyIdentitySheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let choice: CaseMoneyIdentityChoice
    let done: (String?) -> Void
    @State private var reason = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(choice.decision == .sameTransaction ? "Record as one payment" : "Record as two payments").font(.headline)
            Text(CaseMoneyTool.recordLine(choice.a)).font(.caption)
            Text(CaseMoneyTool.recordLine(choice.b)).font(.caption)
            TextField("Why (what in the documents shows it)", text: $reason, axis: .vertical)
                .lineLimit(2...4)
                .accessibilityIdentifier("case.money.identityReason")
            if let error { Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Record") { Task { await save() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .platformFrame(minWidth: 420)
    }

    private func save() async {
        guard let file = appState.caseFiles?.file else { error = String(localized: "The library isn't open.", bundle: L10n.bundle); return }
        do {
            try await file.decideMoneyIdentity(caseID: caseID, recordA: choice.a.id, recordB: choice.b.id, decision: choice.decision,
                                               reason: reason, actor: actor)
            done(choice.decision == .sameTransaction ? "Recorded as one payment; the figures count it once." : "Recorded as two payments; the figures count both.")
        } catch {
            KalsmritikoshLog.ui.error("Money identity decision failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}

/// Make it easy A2 — the amounts found in the case documents, each with where it came from and who found it; all chosen to
/// start with, any can be left out.
struct CaseFoundAmountsSheet: View {
    let found: [CaseFoundAmount]
    let done: ([CaseFoundAmount]) -> Void
    @State private var left: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Amounts found in the case documents").font(.title3.weight(.semibold))
            Text("Each comes in unclassified (it counts in no figure until you choose its kind), with its document and quote. Untick any you do not want.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List(found) { f in
                Toggle(isOn: Binding(get: { !left.contains(f.id) }, set: { on in if on { left.remove(f.id) } else { left.insert(f.id) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text([f.amountText, f.dateText, f.payer.map { "from " + $0 }, f.payee.map { "to " + $0 }, f.reference.map { "ref " + $0 }]
                                .compactMap { $0 }.joined(separator: " · ")).font(.callout)
                        if let q = f.quote { Text("“\(q.prefix(180))”").font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        Text([f.sourceName, f.finder.label].compactMap { $0 }.joined(separator: " — ")).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minHeight: 260)
            HStack {
                Button("Cancel") { done([]) }.keyboardShortcut(.cancelAction).caseMapControlHelp("Cancel")
                Spacer()
                let chosen = found.filter { !left.contains($0.id) }
                Button("Bring in \(chosen.count)") { done(chosen) }.keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty).caseMapControlHelp("Bring in")
            }
        }
        .padding(16)
        .platformFrame(width: 620, height: 520)
        .accessibilityIdentifier("case.money.foundSheet")
    }
}

/// Make it easy (owner 2026-12-06: "let the map be the default") — everything the app and the AI found in the case's
/// documents, in one place reachable from the map's Case tools: dates, events, people (each one click into the case);
/// amounts are brought in from the Money tool.
struct CaseFoundInDocumentsTool: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel

    var body: some View {
        let journal = model.snapshot?.journal ?? []
        let added = Set(journal.filter { $0.kind == .chronology }.compactMap(\.quote))
        let dates = CaseChronologyTab.documentDates(model.named?.events ?? [], alreadyAdded: added)
        let have = Set((model.snapshot?.people ?? []).map { $0.name.lowercased() })
        VStack(alignment: .leading, spacing: 12) {
            CaseAutoFillPanel(model: model)
            Divider()
            CaseReadLine(state: model.namedState, model: model)
            if model.named == nil {
                CaseToolStateView(state: .empty(what: String(localized: "The case's documents are still being read for dates and names.", bundle: L10n.bundle), next: String(localized: "Open the case's sections once; this list fills in.", bundle: L10n.bundle)))
            } else if dates.isEmpty {
                CaseToolStateView(state: .empty(what: String(localized: "No new dates were found in the case's documents.", bundle: L10n.bundle), next: String(localized: "Add documents to the case, or ask the AI below to look for events and people.", bundle: L10n.bundle)))
            }
            if !dates.isEmpty {
                Text("Dates found in the documents (\(dates.count))").font(.headline)
                ForEach(Array(dates.prefix(40).enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .firstTextBaseline) {
                        Text(CaseChronologyTab.eventDate(e)).font(.callout.monospacedDigit()).frame(width: 120, alignment: .leading)
                        Text(e.title).font(.callout).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let ref = e.refs.first, let quote = ref.quote, !quote.isEmpty {
                            Button("Add to chronology") { add(e, ref: ref, quote: quote) }.buttonStyle(.borderless).controlSize(.small)
                        }
                    }
                }
            }
            CaseAIEventSuggestions(model: model, added: added)
            CaseAIPeopleSuggestions(model: model, have: have.union((model.named?.named ?? []).map { $0.value.lowercased() }))
            Text("Amounts found in the documents are brought in from Money ▸ “Bring in amounts found in the documents…”.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("case.tools.found")
    }

    private func add(_ e: StudioCaseEvent, ref: StudioEvidenceRef, quote: String) {
        let caseID = model.caseID, actor = model.actor
        model.run(appState) { svc in
            _ = try await PassageChronology.add(caseID: caseID, objectID: ref.objectID, sourceVersionID: ref.sourceVersionID, quote: quote,
                                                text: e.title, eventDate: e.date, datePrecision: e.precision, caseFiles: svc, actor: actor)
        }
    }
}
