//
//  StudioCaseControls.swift
//  Kalsmritikosh
//
//  A2/A3 for the studios that have their own screens (privilege log, workplace report, SIU
//  referral, forensic engagement, fact-check memo): the "Fill from case" menu, and the gate that
//  stops Copy / Export / Print while a filled field rests on neither a case document nor an
//  investigator-entry mark. The shared studio shell has the same behaviour built in.
//

import SwiftUI

/// Owner 2026-12-07 (persona walk) — a specialist screen opened from a case's "Your outputs" remembers that case: its next
/// new draft fills from it (empty fields only, each with its source), and the case is listed first in "Fill from case".
@MainActor
enum StudioCaseLaunch {
    private(set) static var caseID: UUID?
    static func open(_ destination: Destination, from caseID: UUID) {
        Self.caseID = caseID
        SurfaceOpener.open(destination)
    }
    /// The launched case, once (a later draft is not filled again without the person choosing).
    static func take() -> UUID? { defer { caseID = nil }; return caseID }
}

/// "Fill from case" — lists the open cases and fills the model's empty fields from one.
struct StudioFillFromCaseMenu<M: CaseBackedStudio>: View {
    @Binding var model: M
    @Environment(AppState.self) private var appState
    @State private var choices: [StudioCaseChoice] = []
    @State private var filling = false
    @Binding var message: String?
    /// Binds the draft to the chosen case first (final brief §3.1); false stops the fill.
    var bind: ((StudioCaseChoice) async -> Bool)? = nil

    var body: some View {
        Menu {
            if choices.isEmpty {
                Text("No open cases — start one in Cases")
            } else {
                Section("Fill from") {
                    ForEach(choices) { c in Button(c.title) { fill(c) } }
                }
                // Review step 5: a draft can belong to a case without anything being filled from it.
                if bind != nil {
                    Section("Assign to case without filling") {
                        ForEach(choices) { c in Button(c.title) { assign(c) } }
                    }
                }
            }
        } label: {
            Label(filling ? "Filling…" : "Fill from case", systemImage: "tray.and.arrow.down")
        }
        .controlSize(.small)
        .disabled(filling)
        .task {
            choices = await appState.studioCaseChoices()
            // A new draft opened from a case's "Your outputs" fills from that case at once.
            if (model.provenance?.isEmpty ?? true), let id = StudioCaseLaunch.take(), let c = choices.first(where: { $0.id == id }) {
                choices = [c] + choices.filter { $0.id != id }
                fill(c)
            }
        }
        .guidance(GuidanceTip("Fill from case",
                              what: "Fills the empty fields from the case's own documents. Each filled field keeps the source it came from; anything you type or change is marked as your entry."))
    }

    private func assign(_ choice: StudioCaseChoice) {
        guard let bind else { return }
        filling = true
        Task {
            defer { filling = false }
            let caseTitle = choice.title
            if await bind(choice) {
                message = String(localized: "Assigned to “\(caseTitle)”; nothing was filled. Its sources are now checked against that case.", bundle: L10n.bundle, comment: "Studio: draft assigned to a case; the argument is the case title")
            } else {
                message = String(localized: "Not assigned: this draft belongs to another case.", bundle: L10n.bundle)
            }
        }
    }

    private func fill(_ choice: StudioCaseChoice) {
        filling = true
        Task {
            defer { filling = false }
            if let bind, !(await bind(choice)) {
                message = String(localized: "Not filled: this draft belongs to another case.", bundle: L10n.bundle)
                return
            }
            guard let facts = await appState.studioCaseFacts(choice, includePrivileged: M.needsPrivilegedSources) else {
                message = String(localized: "The case could not be read.", bundle: L10n.bundle)
                return
            }
            var m = model
            let before = m.provenance?.count ?? 0
            m.prefill(from: facts)
            let filled = (m.provenance?.count ?? 0) - before
            StudioAudit.record(&m.history, "Filled \(filled) field(s) from case \u{201C}\(choice.title)\u{201D}") // l10n-exempt: the draft's stored history record
            model = m
            let caseTitle = choice.title
            if filled > 0 {
                message = String(localized: "Filled \(filled) fields from “\(caseTitle)”; each keeps its source.", bundle: L10n.bundle, comment: "Studio: Fill from case; a count and the case title")
            } else {
                message = String(localized: "Nothing new to fill from “\(caseTitle)” — the case states none of the empty fields.", bundle: L10n.bundle, comment: "Studio: Fill from case; the case title")
            }
            // What a batch left off the lists and what the case reader could not read: said, never silent.
            let left = m.prefillShortfall(from: facts) + JobText.withheldLimitation(0, facts: facts)
            if !left.isEmpty, let shown = message { message = ([shown] + left).joined(separator: " ") }
        }
    }
}

/// Holds a report action until the unsupported fields are resolved.
@MainActor @Observable
final class StudioProvenanceGate {
    var fields: [String] = []
    /// Field path → why its cited source did not resolve (final brief §3.2).
    var reasons: [String: String] = [:]
    var isPresented = false
    var checking = false
    private var pending: (() -> Void)?
    private var markAll: (() -> Void)?
    /// Set by the screen: resolves a draft's evidenced fields against its own case (draft id, values,
    /// provenance, privileged sources allowed). Unset, every evidenced field counts as unchecked.
    var resolve: ((UUID, [String: String], StudioProvenance?, Bool) async -> [String: String])?
    /// GUI walk 2026-12-09 (4) — "Mark as my entries and continue", remembered for this session per draft and field.
    private(set) var decisions = StudioGateDecisions()
    private var pendingDraft: UUID?
    /// The draft's gate values when it was stopped — the alert names each field by its row's own words.
    private var pendingValues: [String: String] = [:]

    /// Run `action` with the EXACT value that was validated, once every filled field is either
    /// resolved to a source in the draft's case or marked as the investigator's entry; otherwise ask
    /// first, with the reason for each field. If the draft changes while it is being checked, nothing
    /// runs (review R2) — the person exports again.
    func run<M: CaseBackedStudio & StudioPersisted>(_ model: Binding<M>, _ action: @escaping (M) -> Void) {
        let m = model.wrappedValue
        let missing = StudioExportGate.unsupportedFields(m.gateValues, provenance: m.provenance)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let validated = try? encoder.encode(m)
        checking = true
        Task { @MainActor in
            defer { checking = false }
            let unresolved: [String: String]
            if let resolve {
                unresolved = await resolve(m.id, m.gateValues, m.provenance, M.needsPrivilegedSources)
            } else {
                unresolved = await StudioEvidenceResolver.unresolved(values: m.gateValues, provenance: m.provenance, context: nil)
            }
            // The live draft must still be the one that was checked.
            guard let validated, (try? encoder.encode(model.wrappedValue)) == validated else {
                notice = String(localized: "The draft changed while it was being checked, so nothing was done. Try again.", bundle: L10n.bundle)
                isPresented = true
                return
            }
            guard !missing.isEmpty || !unresolved.isEmpty else { action(m); return }
            let stopped = (missing + unresolved.keys.sorted()).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            let failed = Set(unresolved.keys)
            @MainActor func mark(earlier: Bool) {
                var m = model.wrappedValue
                var p = m.provenance
                StudioExportGate.markAsInvestigatorEntries(stopped, unresolved: failed, provenance: &p)
                m.provenance = p
                StudioAudit.record(&m.history, "Marked \(stopped.count) field(s) as investigator entries (\(failed.count) whose cited source did not resolve)" // l10n-exempt: the draft's stored history record
                                   + (earlier ? " — as decided earlier in this session" : ""))
                model.wrappedValue = m
            }
            // The person already marked exactly these fields of this draft in this session: marked again (printed as
            // their entries, recorded), not asked again.
            if decisions.covers(stopped, for: m.id) {
                mark(earlier: true)
                action(model.wrappedValue)
                return
            }
            fields = stopped
            reasons = unresolved
            pendingDraft = m.id
            pendingValues = m.gateValues
            pending = { action(model.wrappedValue) }
            markAll = { mark(earlier: false) }
            isPresented = true
        }
    }

    /// A message shown instead of the field list (the draft changed during the check).
    var notice: String?

    func confirm() {
        if let pendingDraft, markAll != nil { decisions.record(fields, for: pendingDraft) }
        markAll?(); pending?(); clear()
    }
    func clear() {
        pending = nil; markAll = nil; fields = []; reasons = [:]; notice = nil; isPresented = false
        pendingDraft = nil; pendingValues = [:]
    }

    /// A field as the person knows it (GUI walk 2026-12-09 (4): the alert listed "evidence.<UUID>.date").
    func name(_ path: String) -> String { StudioExportGate.fieldName(path, values: pendingValues) }

    /// The alert's explanation: unsupported fields, then each unresolved source with its reason.
    var explanation: String {
        if let notice { return notice }
        let plain = fields.filter { reasons[$0] == nil }.map(name)
        var parts: [String] = []
        // Unified path ARCH-12 (owner 2026-11-22) — not tested yet: the export error's own wording, with the field names.
        if !plain.isEmpty { parts.append(StudioExportError.unsupportedFields(plain).localizedDescription) }
        if !reasons.isEmpty {
            let shown = reasons.keys.sorted().prefix(4).map { "\(name($0)): \(reasons[$0] ?? "")" }
            let reasonCount = reasons.count
            let shownList = shown.joined(separator: "; ")
            if reasonCount > 4 {
                parts.append(String(localized: "\(reasonCount) fields cite a source that does not check out — \(shownList) ….", bundle: L10n.bundle, comment: "Studio export check; a count and the first four fields with their reasons (more not shown)"))
            } else {
                parts.append(String(localized: "\(reasonCount) fields cite a source that does not check out — \(shownList).", bundle: L10n.bundle, comment: "Studio export check; a count and each field with its reason"))
            }
        }
        parts.append(String(localized: "A report that leaves the app must say, for every line, which it is. Marking them as your entries prints them as yours, not as documentary evidence.", bundle: L10n.bundle))
        return parts.joined(separator: " ")
    }
}

extension View {
    /// The alert shown while a report action waits on the provenance gate.
    func studioProvenanceGate(_ gate: StudioProvenanceGate) -> some View {
        alert(gate.notice == nil ? "Some entries have no source" : "Nothing was done", isPresented: Binding(get: { gate.isPresented }, set: { if !$0 { gate.clear() } })) {
            if gate.notice == nil { Button("Mark as my entries and continue") { gate.confirm() } }
            Button(gate.notice == nil ? "Cancel" : "OK", role: .cancel) { gate.clear() }
        } message: {
            Text(gate.explanation)
        }
    }
}

/// Review L4 — Remove keeps a draft in the record; Erase removes its content, with a reason, and is
/// refused while a legal hold covers the draft or its case.
struct StudioEraseButton: View {
    static var removeHelp: String { String(localized: "Remove from the list. The draft stays in the record (with its versions and exports); use Erase to remove its content.", bundle: L10n.bundle, comment: "Tooltip of a studio draft's Remove button") }
    let storage: StudioStorage
    let id: UUID
    let onErased: () -> Void
    @Environment(AppState.self) private var appState
    @State private var asking = false
    @State private var reason = ""
    @State private var basis = ""
    @State private var refusal: String?
    @State private var working = false

    var body: some View {
        Button { asking = true } label: { Label("Erase…", systemImage: "xmark.bin").labelStyle(.iconOnly) }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help("Erase this draft's content — every version and export snapshot — keeping only a record that it was erased, by whom and why.")
            .popover(isPresented: $asking) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Erase this draft").font(.headline)
                    Text(String(localized: "Its content, every earlier version and every export snapshot are cleared from the library. What stays: the dates, the fingerprints and the record of this erasure. Not possible while a legal hold covers the draft or its case. Files you exported, backups and snapshots you made, and sync folders keep their own copies; remove those yourself.", bundle: L10n.bundle, comment: "Erase a studio draft: what is cleared, what stays, and what the erasure cannot reach"))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    TextField("Reason (required) — e.g. the person's request and its date", text: $reason).textFieldStyle(.roundedBorder)
                    TextField("Basis (optional) — e.g. the law or policy relied on", text: $basis).textFieldStyle(.roundedBorder)
                    if let refusal { Text(refusal).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                    HStack {
                        Spacer()
                        Button("Cancel") { asking = false }
                        Button("Erase", role: .destructive) {
                            working = true
                            Task {
                                defer { working = false }
                                if let why = await storage.erase(id, reason: reason, legalBasis: basis, app: appState) {
                                    refusal = why
                                } else {
                                    asking = false
                                    onErased()
                                }
                            }
                        }
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
                    }
                }
                .padding(14).frame(width: 380)
            }
    }
}
