//
//  PersonaStudioShell.swift
//  Kalsmritikosh
//
//  The shared staged-studio shell used by the persona studios: list screen with
//  cards, real-life stage stepper with completion gates, report preview with
//  Copy / Export / Print, JSON persistence, and automatic audit-trail recording
//  (created · example loaded · report copied/exported/printed) so every
//  deliverable's history is preserved and presentable on demand.
//

import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

// MARK: - Protocols

public protocol StudioStageProtocol: CaseIterable, Hashable {
    var title: String { get }
    var systemImage: String { get }
}

public protocol StudioDeliverable: StudioPersisted {
    associatedtype Stage: StudioStageProtocol
    var title: String { get set }
    var updatedAt: Date { get set }
    var history: [StudioAuditEntry]? { get set }
    func isComplete(_ s: Stage) -> Bool
    var completionFraction: Double { get }
}

/// A2/A3 — a studio that can be filled from a case and whose export is gated on provenance:
/// every filled field rests on a case document or is marked as the investigator's entry.
public protocol CaseBackedStudio {
    var history: [StudioAuditEntry]? { get set }
    var provenance: StudioProvenance? { get set }
    /// Every filled field by path, for the export gate.
    var gateValues: [String: String] { get }
    mutating func prefill(from facts: StudioCaseFacts)
    /// A privilege log needs the privileged sources (it describes them; it never prints them).
    static var needsPrivilegedSources: Bool { get }
    /// K6 — field paths whose content must be documentary (a resolved case source) before the work
    /// product can be approved; `*` matches one path segment ("schedule.*.amount"). A filled field
    /// here that is the investigator's own entry blocks approval.
    static var mandatoryEvidence: [String] { get }
    /// After a fill: what the case holds that a fill's batch limit left off the lists (said with the fill's message, never
    /// silent — nine-persona audit 2026-12-30). Empty when nothing was left.
    func prefillShortfall(from facts: StudioCaseFacts) -> [String]
}

extension CaseBackedStudio {
    public static var needsPrivilegedSources: Bool { false }
    public static var mandatoryEvidence: [String] { [] }
    public func prefillShortfall(from facts: StudioCaseFacts) -> [String] { [] }
}

public nonisolated enum StudioMandatoryEvidence {
    public static func matches(_ path: String, _ pattern: String) -> Bool {
        let a = path.split(separator: "."), b = pattern.split(separator: ".")
        guard a.count == b.count else { return false }
        return zip(a, b).allSatisfy { $0.1 == "*" || $0.0 == $0.1 }
    }

    /// Filled mandatory fields that are not documentary evidence.
    public static func missing(values: [String: String], provenance: StudioProvenance?, patterns: [String]) -> [String] {
        values.keys.sorted().filter { path in
            guard patterns.contains(where: { matches(path, $0) }),
                  !(values[path] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            return StudioExportGate.status(of: values[path] ?? "", provenance: provenance?[path]) != .evidenced
        }
    }
}

// MARK: - Configuration

public struct StudioConfig<M: StudioDeliverable> {
    public var name: String
    public var icon: String
    public var blurb: String
    /// D-7 — optional jurisdiction disclosure rendered as a caption under the
    /// blurb, for studios whose template cites a named national instrument.
    public var jurisdiction: String? = nil
    public var storeKey: String
    public var filenamePrefix: String
    public var newItem: (Date) -> M
    public var sampleItem: (Date) -> M
    public var subtitle: (M) -> String
    public var render: (M, Date) -> String
    /// CS5b — the profession's case working record ("Case work" in the header), and how a draft here opens as it.
    var slice: PersonaSlice? = nil
    var slicePrior: ((M) -> PersonaSlicePrior)? = nil
}

// MARK: - Shell

public struct PersonaStudioShell<M: StudioDeliverable, StageContent: View>: View {
    private let config: StudioConfig<M>
    private let stageContent: (Binding<M>, M.Stage, @escaping (M.Stage) -> Void) -> StageContent

    /// Final brief §3.1 — drafts live in the encrypted ledger, bound to their case.
    @State private var storage: StudioStorage
    @State private var items: [M] = []
    @State private var loaded = false
    @State private var activeID: UUID?
    @State private var stage: M.Stage?
    @State private var showExporter = false
    /// Review R2: the one rendering of the report being exported — its bytes go to the file and the record.
    @State private var exportPackage: StudioExportPackage?
    @State private var showHistory = false
    @Environment(AppState.self) private var appState
    @State private var caseChoices: [StudioCaseChoice] = []
    @State private var filling = false
    @State private var fillMessage: String?
    /// The report action waiting on the provenance gate, and the fields that stopped it.
    @State private var gatedAction: String?
    @State private var gatedFields: [String] = []
    /// Field path → why its cited source did not resolve (final brief §3.2).
    @State private var gatedReasons: [String: String] = [:]
    /// The draft's gate values when it was stopped — the alert names each field by its row's own words (GUI walk 2026-12-09 (4)).
    @State private var gatedValues: [String: String] = [:]
    /// GUI walk 2026-12-09 (4) — "Mark as my entries and continue", remembered for this session per draft and field.
    @State private var gateDecisions = StudioGateDecisions()

    public init(config: StudioConfig<M>,
                @ViewBuilder stageContent: @escaping (Binding<M>, M.Stage, @escaping (M.Stage) -> Void) -> StageContent) {
        self.config = config
        self.stageContent = stageContent
        _storage = State(initialValue: StudioStorage(studio: config.storeKey.replacingOccurrences(of: "kalsmritikosh.", with: "").replacingOccurrences(of: ".store", with: ""),
                                                     legacyKey: config.storeKey))
    }

    private var stages: [M.Stage] { Array(M.Stage.allCases) }
    private var currentStage: M.Stage? { stage ?? stages.first }

    public var body: some View {
        Group {
            if let binding = activeBinding { studio(binding) } else { listScreen }
        }
        .onAppear(perform: load)
        .studioStorageBanner(storage)
        .alert("Some entries have no source", isPresented: Binding(get: { gatedAction != nil }, set: { if !$0 { gatedAction = nil } })) {
            Button("Mark as my entries and continue") { releaseGate() }
            Button("Cancel", role: .cancel) { gatedAction = nil }
        } message: {
            Text(gateMessage)
        }
        .fileExporter(isPresented: $showExporter,
                      document: RCAMarkdownDocument(text: exportPackage?.text ?? ""),
                      contentType: .plainText,
                      defaultFilename: exportFilename) { result in
            // Recorded only after the file was written and read back (the ledger's export log is the
            // history of what left the app — writing it into the draft would change the approved content).
            if case .success(let url) = result, let pkg = exportPackage {
                storage.exported(pkg, format: "markdown", writtenTo: url, app: appState)
            }
            exportPackage = nil
        }
    }

    // MARK: Persistence

    private func load() {
        guard !loaded else { return }
        loaded = true
        Task { items = await storage.load(M.self, app: appState) }
    }
    private func persist() { storage.persist(items, app: appState) }
    private var activeBinding: Binding<M>? {
        guard let id = activeID, let idx = items.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(get: { items[idx] },
                       set: { items[idx] = $0; items[idx].updatedAt = Date(); persist() })
    }

    // MARK: List

    private var listScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(config.name, systemImage: config.icon).font(.largeTitle.weight(.bold))
                    Text(config.blurb).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let jurisdiction = config.jurisdiction {
                        Text(jurisdiction).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 10) {
                    Button { newItem() } label: { Label("New", systemImage: "plus.circle.fill") }
                        .buttonStyle(.borderedProminent)
                        .guidance(GuidanceTip(String(localized: "New", bundle: L10n.bundle, comment: "Report studio button: start a new record."),
                                              what: String(localized: "Starts a new \(config.name) record and walks the real-life stages to the finished hardcopy.", bundle: L10n.bundle,
                                                           comment: "Report studio tooltip. Argument: the studio's name.")))
                    Button { loadSample() } label: { Label("Load a worked example", systemImage: "wand.and.stars") }
                    if let slice = config.slice { PersonaSliceLaunchMenu(prior: .blank(slice)) }
                }
                if items.isEmpty {
                    ContentUnavailableView("Nothing here yet", systemImage: config.icon,
                                           description: Text("Create one, or load the worked example to see the finished document."))
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                        ForEach(items.sorted { $0.updatedAt > $1.updatedAt }, id: \.id) { m in card(m) }
                    }
                }
            }
            .padding(24).frame(maxWidth: 940, alignment: .leading).frame(maxWidth: .infinity)
        }
        .navigationTitle(config.name)
    }

    private func card(_ m: M) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(m.title.trimmed.isEmpty ? "Untitled" : m.title).font(.headline).lineLimit(1)
            Text(config.subtitle(m)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            ProgressView(value: m.completionFraction).tint(.green)
            HStack {
                Text(m.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Button(role: .destructive) { items.removeAll { $0.id == m.id }; persist() } label: { Label("Remove", systemImage: "trash").labelStyle(.iconOnly) }
                    .help(StudioEraseButton.removeHelp)
                StudioEraseButton(storage: storage, id: m.id) { items.removeAll { $0.id == m.id }; persist() }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Button("Open") { activeID = m.id; stage = firstIncomplete(m) }
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(16).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func newItem() {
        var m = config.newItem(Date())
        StudioAudit.record(&m.history, "Created")
        items.append(m); persist(); activeID = m.id; stage = stages.first
    }
    private func loadSample() {
        let m = config.sampleItem(Date())
        items.append(m); persist(); activeID = m.id; stage = stages.last
    }
    private func firstIncomplete(_ m: M) -> M.Stage? {
        stages.first { !m.isComplete($0) } ?? stages.last
    }

    // MARK: Studio

    private func studio(_ m: Binding<M>) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button { activeID = nil } label: { Label("All records", systemImage: "chevron.left").font(.caption) }
                    .buttonStyle(.plain).foregroundStyle(.tint)
                TextField("Title", text: m.title).textFieldStyle(.plain).font(.headline).frame(maxWidth: 360)
                Spacer()
                Button { showHistory.toggle() } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                    .controlSize(.small)
                    .popover(isPresented: $showHistory) { historyPanel(m.wrappedValue) }
                if m.wrappedValue is any CaseBackedStudio { fillFromCaseMenu(m) }
                if let slice = config.slice { PersonaSliceLaunchMenu(prior: config.slicePrior?(m.wrappedValue) ?? .blank(slice), boundCaseID: storage.caseOf[m.wrappedValue.id]) }
                Button { approveNow(m.wrappedValue) } label: {
                    Label(storage.approvedIDs.contains(m.wrappedValue.id) ? "Approved" : "Approve",
                          systemImage: storage.approvedIDs.contains(m.wrappedValue.id) ? "checkmark.seal.fill" : "checkmark.seal")
                }.controlSize(.small)
                .help("Approve exactly this version. Reports carry a DRAFT banner until a current approval covers them; any change returns the draft to draft.")
                .task(id: m.wrappedValue.id) { await storage.refreshApproval(m.wrappedValue.id, app: appState) }
                Button { gate(m, "copy") }
                    label: { Label("Copy", systemImage: "doc.on.doc") }.controlSize(.small)
                Button { gate(m, "export") } label: { Label("Export", systemImage: "square.and.arrow.up") }.controlSize(.small)
                #if os(macOS)
                Button { gate(m, "print") }
                    label: { Label("Print", systemImage: "printer") }.controlSize(.small)
                #endif
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            if let fillMessage {
                Text(fillMessage).font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            stepper(m.wrappedValue)
            Divider()
            ScrollView {
                Group {
                    if let s = currentStage {
                        stageContent(m, s) { stage = $0 }
                    }
                }
                .padding(24).frame(maxWidth: 980, alignment: .leading).frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    private func historyPanel(_ m: M) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Document history").font(.headline)
            if let h = m.history, !h.isEmpty {
                ForEach(h.sorted { $0.date < $1.date }) { e in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(e.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Text(e.action).font(.caption)
                    }
                }
                Text("This history is printed on the exported hardcopy as an appendix.")
                    .font(.caption2).foregroundStyle(.tertiary)
            } else {
                Text("No recorded events yet; each change you make is listed here.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14).platformFrame(minWidth: 320, alignment: .leading)
    }

    private func stepper(_ m: M) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(stages.enumerated()), id: \.element) { idx, s in
                Button { stage = s } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(currentStage == s ? AnyShapeStyle(.tint) : (m.isComplete(s) ? AnyShapeStyle(.green.opacity(0.9)) : AnyShapeStyle(.quaternary)))
                                .frame(width: 30, height: 30)
                            Image(systemName: m.isComplete(s) && currentStage != s ? "checkmark" : s.systemImage)
                                .scaledFont(13, weight: .semibold, relativeTo: .body)
                                .foregroundStyle(currentStage == s || m.isComplete(s) ? Color.white : Color.secondary)
                        }
                        Text(s.title).font(.caption2.weight(currentStage == s ? .bold : .regular))
                            .foregroundStyle(currentStage == s ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                if idx < stages.count - 1 {
                    Rectangle().fill(.quaternary).frame(height: 2).frame(maxWidth: 40)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    // MARK: Report actions


    /// Every report that LEAVES the app carries the signed deliverable seal:
    /// content hash, honest stage completion, installation-key signature —
    /// the one shell seals all ten studios.
    private func sealedReport(_ m: M, approved: Bool = false) -> String {
        let complete = stages.filter { m.isComplete($0) }.count
        let report = (approved ? "" : StudioStorage.draftBanner) + config.render(m, Date())
        return StudioDeliverableSeal.sealedReport(
            studio: config.name, title: m.title,
            report: report,
            stagesComplete: complete, stagesTotal: stages.count, at: Date())
    }

    // MARK: Case fill + provenance gate (A2/A3)

    private func fillFromCaseMenu(_ m: Binding<M>) -> some View {
        Menu {
            if caseChoices.isEmpty {
                Text("No open cases — start one in Cases")
            } else {
                Section("Fill from") {
                    ForEach(caseChoices) { c in
                        Button(c.title) { fill(m, from: c) }
                    }
                }
                // Review step 5: a draft can belong to a case without anything being filled from it.
                Section("Assign to case without filling") {
                    ForEach(caseChoices) { c in
                        Button(c.title) { assign(m, to: c) }
                    }
                }
            }
        } label: {
            Label(filling ? "Filling…" : "Fill from case", systemImage: "tray.and.arrow.down")
        }
        .controlSize(.small)
        .disabled(filling)
        .task {
            caseChoices = await appState.studioCaseChoices()
            // Owner 2026-12-07 — a new draft opened from a case's "Your outputs" fills from that case at once.
            let fresh = ((m.wrappedValue as? any CaseBackedStudio)?.provenance?.isEmpty) ?? true
            if fresh, let id = StudioCaseLaunch.take(), let c = caseChoices.first(where: { $0.id == id }) {
                caseChoices = [c] + caseChoices.filter { $0.id != id }
                fill(m, from: c)
            }
        }
        .guidance(GuidanceTip(String(localized: "Fill from case", bundle: L10n.bundle),
                              what: String(localized: "Fills the empty fields from the case's own documents. Each filled field keeps the source it came from; anything you type or change is marked as your entry.", bundle: L10n.bundle)))
    }

    private func assign(_ m: Binding<M>, to choice: StudioCaseChoice) {
        filling = true
        Task {
            defer { filling = false }
            let caseTitle = choice.title
            if await storage.bind(m.wrappedValue.id, to: choice, app: appState) {
                fillMessage = String(localized: "Assigned to \u{201C}\(caseTitle)\u{201D}; nothing was filled. Its sources are now checked against that case.", bundle: L10n.bundle,
                                     comment: "Report studio. Argument: the case's title.")
            } else {
                fillMessage = String(localized: "Not assigned: this draft belongs to another case.", bundle: L10n.bundle)
            }
        }
    }

    private func fill(_ m: Binding<M>, from choice: StudioCaseChoice) {
        guard let current = m.wrappedValue as? any CaseBackedStudio else { return }
        let privileged = type(of: current).needsPrivilegedSources
        filling = true
        Task {
            defer { filling = false }
            guard await storage.bind(m.wrappedValue.id, to: choice, app: appState) else {
                fillMessage = String(localized: "Not filled: this draft belongs to another case.", bundle: L10n.bundle)
                return
            }
            guard let facts = await appState.studioCaseFacts(choice, includePrivileged: privileged),
                  var cb = m.wrappedValue as? any CaseBackedStudio else {
                fillMessage = String(localized: "The case could not be read.", bundle: L10n.bundle)
                return
            }
            let before = cb.provenance?.count ?? 0
            cb.prefill(from: facts)
            let filled = (cb.provenance?.count ?? 0) - before
            if var updated = cb as? M {
                StudioAudit.record(&updated.history, "Filled \(filled) field(s) from case \u{201C}\(choice.title)\u{201D}")   // l10n-exempt: the draft's stored history record
                m.wrappedValue = updated
            }
            let caseTitle = choice.title
            if filled > 0 {
                fillMessage = String(localized: "Filled \(filled) fields from \u{201C}\(caseTitle)\u{201D}; each keeps its source.", bundle: L10n.bundle,
                                     comment: "Report studio. Arguments: the number of fields filled, the case's title.")
            } else {
                fillMessage = String(localized: "Nothing new to fill from \u{201C}\(caseTitle)\u{201D} — the case states none of the empty fields.", bundle: L10n.bundle,
                                     comment: "Report studio. Argument: the case's title.")
            }
            // What a batch left off the lists and what the case reader could not read: said, never silent.
            let left = cb.prefillShortfall(from: facts) + JobText.withheldLimitation(0, facts: facts)
            if !left.isEmpty, let shown = fillMessage { fillMessage = ([shown] + left).joined(separator: " ") }
        }
    }

    /// Run a report action, or hold it until the unsupported fields are resolved.
    private func gate(_ m: Binding<M>, _ action: String) {
        guard let cb = m.wrappedValue as? any CaseBackedStudio else { perform(m.wrappedValue, action); return }
        let missing = StudioExportGate.unsupportedFields(cb.gateValues, provenance: cb.provenance)
        let id = m.wrappedValue.id, values = cb.gateValues, provenance = cb.provenance
        let privileged = type(of: cb).needsPrivilegedSources
        let validated = m.wrappedValue
        Task { @MainActor in
            // References resolve against the draft's own case (final brief §3.2).
            let context = await appState.studioEvidenceContext(caseID: storage.caseOf[id], workspaceID: nil, includePrivileged: privileged)
            let unresolved = await StudioEvidenceResolver.unresolved(values: values, provenance: provenance, context: context)
            guard missing.isEmpty && unresolved.isEmpty else {
                gatedFields = (missing + unresolved.keys.sorted()).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                gatedReasons = unresolved
                gatedValues = values
                gatedAction = action
                // Already marked by the person for this draft in this session: marked again and recorded, not asked again.
                if gateDecisions.covers(gatedFields, for: id) { releaseGate(earlier: true) }
                return
            }
            // The exact value that was checked is the one exported (the package refuses if the
            // screen moved on in the meantime).
            perform(validated, action)
        }
    }

    private func gatedName(_ path: String) -> String { StudioExportGate.fieldName(path, values: gatedValues) }

    /// The "Some entries have no source" alert's message.
    private var gateMessage: String {
        let count = gatedFields.count
        if gatedReasons.isEmpty {
            var names = gatedFields.prefix(6).map(gatedName).joined(separator: ", ")
            if count > 6 { names += " …" }
            return String(localized: "\(count) filled fields are neither taken from the case's documents nor marked as your own entry: \(names). A report that leaves the app must say, for every line, which it is.",
                          bundle: L10n.bundle, comment: "Report studio alert. Arguments: the number of fields, their names.")
        }
        let reasons = gatedReasons.keys.sorted().prefix(4).map { key in
            let reason = gatedReasons[key] ?? ""
            return "\(gatedName(key)): \(reason)"
        }.joined(separator: "; ")
        return String(localized: "\(count) fields need a decision. Some cite a source that does not check out — \(reasons). Marking them as your entries prints them as yours, not as documentary evidence.",
                      bundle: L10n.bundle, comment: "Report studio alert. Arguments: the number of fields, each field's name with why its source does not check out.")
    }

    private func releaseGate(earlier: Bool = false) {
        guard let action = gatedAction, let m = activeBinding else { return }
        gatedAction = nil
        if var cb = m.wrappedValue as? any CaseBackedStudio {
            var p = cb.provenance
            let marked = gatedFields
            gateDecisions.record(marked, for: m.wrappedValue.id)
            StudioExportGate.markAsInvestigatorEntries(marked, unresolved: Set(gatedReasons.keys), provenance: &p)
            cb.provenance = p
            if var updated = cb as? M {
                StudioAudit.record(&updated.history, "Marked \(marked.count) field(s) as investigator entries (\(gatedReasons.count) whose cited source did not resolve)"   // l10n-exempt: the draft's stored history record
                                   + (earlier ? " — as decided earlier in this session" : ""))
                m.wrappedValue = updated
            }
        }
        perform(m.wrappedValue, action)
    }

    /// Report actions on one package (review R2): frozen, rendered and sealed once; the same bytes are
    /// copied, printed or written, and recorded only after the action completed.
    private func perform(_ v: M, _ action: String) {
        Task {
            let cb = v as? any CaseBackedStudio
            let authorise = cb.map { StudioStorage.ExportAuthorisation(provenance: $0.provenance, values: $0.gateValues, privileged: type(of: $0).needsPrivilegedSources) }
            guard let pkg = await storage.package(v, app: appState, authorise: authorise, render: { sealedReport(v, approved: $0) }) else { return }
            switch action {
            case "copy":
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pkg.text, forType: .string)
                storage.exported(pkg, format: "clipboard", writtenTo: nil, app: appState)
            case "export":
                exportPackage = pkg
                showExporter = true
            #if os(macOS)
            case "print":
                // A cancelled print dialog, or a build that cannot print, records nothing.
                if AppPrinting.run(text: pkg.text, jobTitle: "\(config.name) — \(v.title)").released { storage.exported(pkg, format: "print", writtenTo: nil, app: appState) }
            #endif
            default: break
            }
        }
    }

    /// Approve exactly this version (every stage complete, every source resolved, nothing waived).
    private func approveNow(_ v: M) {
        let cb = v as? any CaseBackedStudio
        let privileged = cb.map { type(of: $0).needsPrivilegedSources } ?? false
        Task {
            let mandatory = cb.map { type(of: $0).mandatoryEvidence } ?? []
            let why = await storage.approve(v, provenance: cb?.provenance, values: cb?.gateValues ?? [:], privileged: privileged, mandatory: mandatory, app: appState)
            storage.notice = why ?? String(localized: "Approved — this exact version. Any change returns it to draft.", bundle: L10n.bundle)
        }
    }

    private var exportFilename: String {
        "\(config.filenamePrefix)-\((activeBinding?.wrappedValue.title ?? "report").replacingOccurrences(of: " ", with: "-").lowercased())"
    }
}

// MARK: - Shared stage-editor bits

struct StudioStageHeader: View {
    let title: String
    let blurb: String
    init(_ title: String, _ blurb: String) { self.title = title; self.blurb = blurb }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.weight(.bold))
            Text(blurb).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StudioField: View {
    let label: String
    @Binding var text: String
    init(_ label: String, _ text: Binding<String>) { self.label = label; _text = text }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(label, text: $text).textFieldStyle(.roundedBorder)
        }
    }
}

struct StudioReportPreview: View {
    let text: String
    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            Text(text).font(.callout.monospaced()).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }
        .frame(maxHeight: 360)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
    }
}
