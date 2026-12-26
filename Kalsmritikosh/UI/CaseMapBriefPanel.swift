//
//  CaseMapBriefPanel.swift
//  Kalsmritikosh
//
//  Smart-map S3 (BRIEF-01–BRIEF-08, MAP-08; plan §18 SM-01, SM-10). One panel, four parts, all working with AI off:
//  • Brief — the computed case or branch brief; every entry says why it is there and opens its record on the map
//    ("Show on map" reveals it wherever it is folded). "Set aside from the brief…" keeps the record and its evidence.
//  • Your brief — the investigator's structured brief in versions: write the next version, accept it; an accepted version
//    is never edited, and a brief written before later changes says so.
//  • Briefings — curated paths for a handover or review: add the selected record, the open branch, a saved view or a
//    note; open any step into the map; freeze one to keep the state of every step.
//  • Since you were here — what changed for you (unseen), what needs a review, work due and blocked work, and Resume.
//

import SwiftUI
import os

struct CaseMapBriefPanel: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let service: CaseMapService?
    let onDone: () -> Void

    enum Part: String, CaseIterable, Identifiable {
        case brief, yours, briefings, returning
        var id: String { rawValue }
        var title: String {
            switch self {
            case .brief: return String(localized: "map.Part.brief.title", defaultValue: "Brief", table: "Shell", bundle: L10n.bundle, comment: "Case map: Part title (brief).")
            case .yours: return String(localized: "map.Part.yours.title", defaultValue: "Your brief", table: "Shell", bundle: L10n.bundle, comment: "Case map: Part title (yours).")
            case .briefings: return String(localized: "map.Part.briefings.title", defaultValue: "Briefings", table: "Shell", bundle: L10n.bundle, comment: "Case map: Part title (briefings).")
            case .returning: return String(localized: "map.Part.returning.title", defaultValue: "Since you were here", table: "Shell", bundle: L10n.bundle, comment: "Case map: Part title (returning).")
            }
        }
    }
    @State private var part: Part = .brief
    @State private var ledger = CaseBriefLedger()
    @State private var error: String?
    @State private var notice: String?
    @State private var draft = CaseBriefText()
    @State private var settingAside: CaseMapBrief.Entry?
    @State private var asideReason = ""
    @State private var newBriefingTitle = ""
    @State private var noteText = ""
    @State private var pages: [String: Int] = [:]
    @State private var compareFrom: Int?
    /// BRIEF-10: who each version was given to, and the reader being recorded.
    @State private var handovers: [CaseBriefHandover] = []
    @State private var givenTo = ""
    @State private var givenVersion: UUID?

    private var map: CaseMapWorkspaceModel { model.map }
    private var file: CaseFileRepository? { appState.caseFiles?.file }
    private var anchor: CaseMapNodeID { map.briefAnchor ?? CaseMapNodeID(caseID: model.caseID, kind: .caseFile, id: model.caseID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(map.briefAnchor == nil ? "Case brief" : "Branch brief", systemImage: "doc.richtext").font(.headline)
                InfoPopoverButton(topic: "task-case-map-brief")
                Spacer()
                if map.briefAnchor != nil { Button("Brief of the whole case") { map.briefAnchor = nil } }
                Button("Close") { onDone() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Picker("Part", selection: $part) { ForEach(Part.allCases) { Text($0.title).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 14)
            if let e = error { Label(e, systemImage: "xmark.octagon").foregroundStyle(.red).font(.caption).padding(.horizontal, 14).padding(.top, 6) }
            else if let n = notice { Label(n, systemImage: "info.circle").foregroundStyle(.secondary).font(.caption).padding(.horizontal, 14).padding(.top, 6) }
            Divider().padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Gap review §3 — the four lines, at the top of the brief and of "Since you were here".
                    if part == .brief || part == .returning {
                        CaseDailyLinesView(model: model, fromMap: true, onOpen: onDone)
                        Divider()
                    }
                    if let p = map.liveProjection {
                        switch part {
                        case .brief: briefPart(p)
                        case .yours: yoursPart(p)
                        case .briefings: briefingsPart(p)
                        case .returning: returningPart(p)
                        }
                    } else {
                        Text("The case map has not been read yet, so there is nothing to brief from. Choose Refresh on the map.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .platformFrame(minWidth: 560, idealWidth: 680, maxWidth: 820, minHeight: 520)
        .task(id: model.caseID) { await reload() }
        .sheet(item: $settingAside) { e in asideSheet(e) }
    }

    private func reload() async {
        guard let file else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        do {
            ledger = try await file.briefLedger(caseID: model.caseID)
            handovers = try await file.briefHandovers(caseID: model.caseID)
            error = nil
        } catch {
            KalsmritikoshLog.ui.error("Briefs not read: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "The briefs could not be read: \(error.localizedDescription). Nothing is shown as if there were none.", bundle: L10n.bundle)
        }
    }

    /// Deep dive batch 5 — `onSuccess` clears what was typed, only once the change is recorded (it was cleared as soon as
    /// the save started, so a failed save lost the words).
    private func run(_ done: String, onSuccess: @escaping () -> Void = {}, _ body: @escaping (CaseFileRepository) async throws -> Void) {
        guard let file else { error = String(localized: "The library isn't open yet; nothing was recorded.", bundle: L10n.bundle); return }
        guard PurchaseCenter.shared.allowPaidAction("edit the case file") else { return }
        Task {
            if let failure = await CaseBriefPanelWrite.perform({ try await body(file) }, onSuccess: onSuccess) {
                self.error = String(localized: "Not recorded: \(failure). What you typed is kept.", bundle: L10n.bundle)
            } else {
                notice = done; error = nil
            }
            await reload()
        }
    }

    /// Open a record on the map wherever it is (MAP-08): the panel closes and the item is revealed and selected.
    private func show(_ id: CaseMapNodeID) {
        onDone()
        _ = map.reveal(id)
    }

    // MARK: Brief (BRIEF-01/03/04/05)

    @ViewBuilder private func briefPart(_ p: CaseMapProjection) -> some View {
        let brief = CaseMapBrief.compute(p, anchor: map.briefAnchor, changed: map.changedRecords, setAside: ledger.setAside)
        if let purpose = brief.purpose {
            section(String(localized: "Purpose", bundle: L10n.bundle)) { Text(purpose).font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
        } else {
            section(String(localized: "Purpose", bundle: L10n.bundle)) { Text("No question is recorded for this case yet — record it in Case sections ▸ Overview (purpose).").font(.callout).foregroundStyle(.secondary) }
        }
        // Case plan 2026-11-16 (BRIEF-10): where the case stands, in one honest line.
        section(String(localized: "Where the case stands", bundle: L10n.bundle)) {
            Text(brief.outcome).font(.callout).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("case.brief.outcome")
        }
        section(String(localized: "Scope", bundle: L10n.bundle)) { ForEach(brief.scope, id: \.self) { Text($0).font(.caption).fixedSize(horizontal: false, vertical: true) } }
        section(String(localized: "Where the material stands (counts, not a measure of truth)", bundle: L10n.bundle)) {
            ForEach(Array(brief.evidentialStates.enumerated()), id: \.offset) { _, s in
                HStack { Text(s.label).font(.caption); Spacer(); Text("\(s.count)").font(.caption.monospacedDigit()) }
            }
            Text("Work, kept apart from the evidence:").font(.caption.weight(.semibold)).padding(.top, 4)
            ForEach(Array(brief.workStates.enumerated()), id: \.offset) { _, s in
                HStack { Text(s.label).font(.caption); Spacer(); Text("\(s.count)").font(.caption.monospacedDigit()) }
            }
        }
        ForEach(brief.sections) { sec in
            section("\(sec.title) (\(sec.entries.count))") {
                if sec.entries.isEmpty { Text(sec.empty).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                let shown = Array(sec.entries.prefix(25 * (pages[sec.id] ?? 1)))
                ForEach(shown) { e in entryRow(e, setAsideAllowed: true) }
                if shown.count < sec.entries.count {
                    Button("Show \(min(25, sec.entries.count - shown.count)) more (\(sec.entries.count - shown.count) not shown yet)") {
                        pages[sec.id] = (pages[sec.id] ?? 1) + 1
                    }.buttonStyle(.borderless).font(.caption)
                }
            }
        }
        if !brief.setAside.isEmpty {
            section(String(localized: "Set aside from the brief by you (\(brief.setAside.count)) — still in the case", bundle: L10n.bundle)) {
                ForEach(brief.setAside) { e in
                    HStack {
                        entryRow(e, setAsideAllowed: false)
                        if let r = ledger.relevance.first(where: { $0.isActive && $0.record == e.node }) {
                            Button("Bring back") { run(String(localized: "Brought back into the brief.", bundle: L10n.bundle)) { try await $0.withdrawBriefRelevance(caseID: model.caseID, id: r.id, reason: "Brought back into the brief", actor: model.actor) } }
                                .controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    private func entryRow(_ e: CaseMapBrief.Entry, setAsideAllowed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(e.text).font(.callout).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Show on map") { show(e.node) }.buttonStyle(.platformLink).font(.caption)
                    .help("Opens this record on the map — out of a frame, a collapsed group or a folded branch if needed — and selects it.")
                if setAsideAllowed {
                    Button("Set aside from the brief…") { asideReason = ""; settingAside = e }.buttonStyle(.platformLink).font(.caption)
                        .help("Leaves the record in the case with its evidence; only this brief stops listing it. You can bring it back.")
                }
            }
            Text("Why it is here: \(e.why)").font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Basis: \(e.basis)").font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(6)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
    }

    private func asideSheet(_ e: CaseMapBrief.Entry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Set aside from the brief").font(.headline)
            Text("“\(e.text)” stays in the case with its sources and links; the brief stops listing it and shows it under “Set aside”.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Why it does not belong in the brief", text: $asideReason)
            HStack {
                Spacer()
                Button("Cancel") { settingAside = nil }.keyboardShortcut(.cancelAction)
                Button("Set aside") {
                    let why = asideReason, node = e.node
                    run(String(localized: "Set aside from the brief. The record is unchanged.", bundle: L10n.bundle)) { try await $0.setBriefRelevance(caseID: model.caseID, record: node, decision: .setAside, reason: why, actor: model.actor) }
                    settingAside = nil
                }
                .disabled(reason: asideReason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Say why.", bundle: L10n.bundle) : nil)
            }
        }
        .padding(16).platformFrame(width: 440)
    }

    // MARK: Your brief (BRIEF-02 / BRIEF-06)

    @ViewBuilder private func yoursPart(_ p: CaseMapProjection) -> some View {
        let versions = ledger.versions(of: anchor)
        Text("Write the brief in your own words. Each save is a new version; accepting a version fixes it — later material never rewrites it, and it says when it was written before later changes.")
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        section(String(localized: "Next version (\(versions.count + 1))", bundle: L10n.bundle)) {
            field(String(localized: "Purpose", bundle: L10n.bundle), \.purpose)
            field(String(localized: "Current position", bundle: L10n.bundle), \.position)
            field(String(localized: "Unresolved", bundle: L10n.bundle), \.unresolved)
            field(String(localized: "Alternatives and contrary material", bundle: L10n.bundle), \.alternatives)
            field(String(localized: "Next work", bundle: L10n.bundle), \.nextWork)
            HStack {
                Button("Start from the latest version") {
                    if let v = versions.first { draft = CaseBriefText(purpose: v.purpose, position: v.position, unresolved: v.unresolved, alternatives: v.alternatives, nextWork: v.nextWork) }
                }
                .disabled(reason: versions.isEmpty ? String(localized: "There is no earlier version yet.", bundle: L10n.bundle) : nil)
                Spacer()
                Button("Save as a new version") {
                    let text = draft, expected = versions.first?.version ?? 0, a = anchor
                    run(String(localized: "Saved as version \(expected + 1) (a draft until you accept it).", bundle: L10n.bundle), onSuccess: { draft = CaseBriefText() }) {
                        try await $0.writeBrief(caseID: model.caseID, anchor: a, text: text, expectedVersion: expected, actor: model.actor)
                    }
                }
                .disabled(reason: draft.isEmpty ? String(localized: "Write at least one part.", bundle: L10n.bundle) : nil)
            }
            .controlSize(.small)
        }
        if versions.isEmpty {
            Text("No version written yet. The computed brief (Brief) works without one.").font(.caption).foregroundStyle(.secondary)
        }
        // CHANGE-04: a version proposed from the case's records — an unaccepted proposal beside the accepted one; it never
        // amends an accepted version or covers your own newer draft (the service refuses it then, and says so).
        HStack {
            Button("Propose a version from the case's records") { proposeGenerated(p) }
                .controlSize(.small).caseMapControlHelp("Propose a version from the case's records")
            Text("Rule-based, AI off; it is a proposal until you accept it.").font(.caption2).foregroundStyle(.secondary)
        }
        // BRIEF-10: what changed since the version a reader was given.
        if versions.count > 1 {
            section(String(localized: "What changed since an earlier version", bundle: L10n.bundle)) {
                // The readers who were given a version: one click starts from theirs.
                let readers = Array(Set(handovers.filter { h in versions.contains { $0.id == h.briefID } }.map(\.givenTo))).sorted()
                if !readers.isEmpty {
                    HStack {
                        Text("Since what was given to:").font(.caption)
                        ForEach(readers, id: \.self) { r in
                            Button(r) {
                                if let id = CaseFileRepository.lastGiven(handovers, to: r) { compareFrom = versions.first { $0.id == id }?.version }
                            }
                            .buttonStyle(.platformLink).font(.caption)
                        }
                    }
                }
                Picker("Compare version", selection: $compareFrom) {
                    Text("Choose the version the reader was given").tag(Int?.none)
                    ForEach(versions.dropFirst()) { v in Text("Version \(v.version) — \(v.attribution)").tag(Optional(v.version)) }
                }
                .caseMapControlHelp("Compare version")
                if let from = compareFrom, let earlier = versions.first(where: { $0.version == from }), let latest = versions.first {
                    let parts = CaseBriefDiff.between(CaseBriefDiff.text(earlier), CaseBriefDiff.text(latest))
                    Text("Version \(from) → version \(latest.version)").font(.caption.weight(.semibold))
                    ForEach(parts, id: \.title) { part in
                        if part.unchanged { Text("\(part.title): unchanged").font(.caption).foregroundStyle(.secondary) }
                        else {
                            Text(part.title).font(.caption.weight(.semibold))
                            ForEach(part.added, id: \.self) { Text("+ \($0)").font(.caption).foregroundStyle(.green).fixedSize(horizontal: false, vertical: true) }
                            ForEach(part.removed, id: \.self) { Text("− \($0)").font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                }
            }
        }
        if let latest = versions.first {
            HStack {
                Picker("Version given", selection: Binding(get: { givenVersion ?? latest.id }, set: { givenVersion = $0 })) {
                    ForEach(versions) { v in Text("Version \(v.version)").tag(v.id) }
                }
                .frame(maxWidth: 200)
                TextField("Given to (a reader's name)", text: $givenTo).textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                Button("Record as given") {
                    let to = givenTo, id = givenVersion ?? latest.id
                    run(String(localized: "Recorded as given to \(to).", bundle: L10n.bundle), onSuccess: { givenTo = "" }) { try await $0.recordBriefHandover(caseID: model.caseID, briefID: id, givenTo: to, actor: model.actor) }
                }
                .caseMapControlHelp("Record as given")
                .disabled(reason: givenTo.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the reader's name.", bundle: L10n.bundle) : nil)
            }
            .controlSize(.small)
        }
        let view = CaseBriefRefreshView.resolve(ledger, anchor: anchor)
        if let proposal = view.proposal, let accepted = view.accepted {
            Label(view.acceptedIsStale
                  ? "Version \(proposal.version) is a generated proposal; the accepted version \(accepted.version) stays the brief until you accept another (version \(accepted.version) was written before later changes)."
                  : "Version \(proposal.version) is a generated proposal; the accepted version \(accepted.version) stays the brief until you accept another.",
                  systemImage: "doc.badge.clock").font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
        ForEach(versions) { v in
            section(String(localized: "Version \(v.version) — \(v.attribution)", bundle: L10n.bundle)) {
                if v.origin == .generated {
                    let by = v.generatedBy ?? String(localized: "a rule", bundle: L10n.bundle, comment: "Who generated a brief version when no name is recorded")
                    Label(String(localized: "Generated from the case's records by \(by) — not written by a person; accept it only after reading it.", bundle: L10n.bundle),
                          systemImage: "gearshape").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if ledger.isStale(v) {
                    Label("Written before later changes to the case. It is kept as written; read the Brief for what changed, and write a new version if needed.",
                          systemImage: "exclamationmark.arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                ForEach([(String(localized: "Purpose", bundle: L10n.bundle), v.purpose), (String(localized: "Current position", bundle: L10n.bundle), v.position), (String(localized: "Unresolved", bundle: L10n.bundle), v.unresolved),
                         (String(localized: "Alternatives and contrary material", bundle: L10n.bundle), v.alternatives), (String(localized: "Next work", bundle: L10n.bundle), v.nextWork)], id: \.0) { title, text in
                    if let text { VStack(alignment: .leading, spacing: 1) { Text(title).font(.caption.weight(.semibold)); Text(text).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) } }
                }
                Text(Self.writtenLine(v))
                    .font(.caption2).foregroundStyle(.secondary)
                // BRIEF-10: which reader was given this version.
                let given = handovers.filter { $0.briefID == v.id }
                if !given.isEmpty {
                    let readers = given.map { "\($0.givenTo) (\($0.givenAt.formatted(date: .abbreviated, time: .omitted)))" }.joined(separator: ", ")
                    Text(String(localized: "Given to \(readers)", bundle: L10n.bundle, comment: "Brief version; the argument is a list of readers with the day each was given it"))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if !v.isAccepted {
                    Button("Accept this version") { run(String(localized: "Accepted. It will not be edited; a change is a new version.", bundle: L10n.bundle)) { try await $0.acceptBrief(caseID: model.caseID, id: v.id, actor: model.actor) } }
                        .controlSize(.small)
                }
            }
        }
    }

    private func proposeGenerated(_ p: CaseMapProjection) {
        let text = CaseMapBrief.compute(p, anchor: map.briefAnchor, changed: map.changedRecords, setAside: ledger.setAside).generatedText
        let a = anchor, actor = model.actor, caseID = model.caseID
        guard let file else { error = String(localized: "The library isn't open yet; nothing was recorded.", bundle: L10n.bundle); return }
        Task {
            do {
                let fence = try await file.resultFence(caseID: caseID, anchor: a, policy: CaseMapBrief.drafterName, requestedBy: actor)
                switch try await file.applyGeneratedBrief(fence, text: text, generatedBy: CaseMapBrief.drafterName, policyNow: CaseMapBrief.drafterName) {
                case .applied: notice = String(localized: "Proposed as a new version, not accepted. Read it below and accept it, or write your own.", bundle: L10n.bundle); error = nil
                case .refusedNewerEdit: error = String(localized: "Not proposed: a newer version was written meanwhile, or your own draft is waiting. Accept or replace it first.", bundle: L10n.bundle)
                case .refusedInputsChanged: error = String(localized: "Not proposed: the case changed while the proposal was made. Try again.", bundle: L10n.bundle)
                case .refusedPolicyChanged: error = String(localized: "Not proposed: the rules changed while the proposal was made. Try again.", bundle: L10n.bundle)
                case .refusedClosed: error = String(localized: "Not proposed: the case is closed; the proposal waits under Case tools ▸ Closing and reopening.", bundle: L10n.bundle)
                case .superseded: error = String(localized: "Not proposed: a later proposal replaced it.", bundle: L10n.bundle)
                }
            } catch {
                KalsmritikoshLog.ui.error("Generated brief not proposed: \(error.localizedDescription, privacy: .public)")
                self.error = String(localized: "Not proposed: \(error.localizedDescription)", bundle: L10n.bundle)
            }
            await reload()
        }
    }

    private func field(_ title: String, _ key: WritableKeyPath<CaseBriefText, String?>) -> some View {
        TextField(title, text: Binding(get: { draft[keyPath: key] ?? "" }, set: { draft[keyPath: key] = $0 }), axis: .vertical).lineLimit(1...4)
    }

    // MARK: Briefings (BRIEF-08)

    @ViewBuilder private func briefingsPart(_ p: CaseMapProjection) -> some View {
        Text("A briefing is a path through the case for a handover or a review. Its steps point at the case's own records, branches and saved views — nothing is copied. A live briefing shows what changed since each step was added; a frozen one keeps every step as it was when frozen.")
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        HStack {
            TextField("New briefing title (e.g. Handover to Ben)", text: $newBriefingTitle)
            Button("Create briefing") {
                let t = newBriefingTitle
                run(String(localized: "Briefing created. Add steps to it.", bundle: L10n.bundle), onSuccess: { newBriefingTitle = "" }) {
                    _ = try await $0.createBriefing(caseID: model.caseID, title: t, purpose: nil, actor: model.actor)
                }
            }
            .disabled(reason: newBriefingTitle.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Give it a title.", bundle: L10n.bundle) : nil)
        }
        .controlSize(.small)
        ForEach(ledger.briefings.filter(\.isActive)) { b in briefingView(b, p) }
        let gone = ledger.briefings.filter { !$0.isActive }.count
        if gone > 0 { Text(String(localized: "\(gone) withdrawn briefings are kept in the case record.", bundle: L10n.bundle)).font(.caption2).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func briefingView(_ b: CaseBriefing, _ p: CaseMapProjection) -> some View {
        let steps = CaseBriefings.steps(b, in: p) { id in map.savedViews.first { $0.id == id }?.name }
        section(Self.briefingTitle(b)) {
            if let problem = b.frozenProblem { Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
            if steps.isEmpty { Text("No steps yet; the case's next steps appear here as work is planned.").font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(i + 1).").font(.caption.monospacedDigit())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(step.title).font(.callout).lineLimit(2)
                        if !step.state.isEmpty { Text(step.state).font(.caption2).foregroundStyle(.secondary).lineLimit(2) }
                        if let c = step.change { Label(c, systemImage: "arrow.triangle.2.circlepath").font(.caption2).foregroundStyle(.orange) }
                    }
                    Spacer()
                    openButton(step)
                    if !b.isFrozen {
                        Button("Remove") { let id = step.id; run(String(localized: "Step removed (kept in the case record).", bundle: L10n.bundle)) { try await $0.removeBriefingItem(caseID: model.caseID, itemID: id, actor: model.actor) } }
                            .buttonStyle(.borderless).font(.caption)
                    }
                }
            }
            if !b.isFrozen {
                HStack {
                    Menu("Add step") {
                        if case .node(let id)? = map.selection, let n = p.node(id) {
                            Button("The selected item: \(String(n.title.prefix(40)))") {
                                let rev = n.revision
                                run(String(localized: "Step added.", bundle: L10n.bundle)) { _ = try await $0.addBriefingItem(caseID: model.caseID, briefingID: b.id, kind: .record, record: id, revision: rev, actor: model.actor) }
                            }
                        }
                        if let a = map.frameStack.last?.anchor, let n = p.node(a) {
                            Button("The open branch: \(String(n.title.prefix(40)))") {
                                let rev = n.revision
                                run(String(localized: "Step added.", bundle: L10n.bundle)) { _ = try await $0.addBriefingItem(caseID: model.caseID, briefingID: b.id, kind: .frame, record: a, revision: rev, actor: model.actor) }
                            }
                        }
                        ForEach(map.savedViews) { v in
                            Button("Saved view: \(v.name)") { run(String(localized: "Step added.", bundle: L10n.bundle)) { _ = try await $0.addBriefingItem(caseID: model.caseID, briefingID: b.id, kind: .savedView, viewID: v.id, actor: model.actor) } }
                        }
                    }
                    .fixedSize()
                    TextField("Or a note for the reader", text: $noteText)
                    Button("Add note") {
                        let t = noteText
                        run(String(localized: "Note added.", bundle: L10n.bundle), onSuccess: { noteText = "" }) {
                            _ = try await $0.addBriefingItem(caseID: model.caseID, briefingID: b.id, kind: .note, note: t, actor: model.actor)
                        }
                    }
                    .disabled(reason: noteText.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Write the note.", bundle: L10n.bundle) : nil)
                }
                .controlSize(.small)
                Button("Freeze this briefing") {
                    guard let load = map.current else { error = String(localized: "The map has not been read yet.", bundle: L10n.bundle); return }
                    let proj = p, fence = load.fence
                    run(String(localized: "Frozen: every step is kept as it is now.", bundle: L10n.bundle)) { try await $0.freezeBriefing(caseID: model.caseID, briefingID: b.id, projection: proj, fence: fence, actor: model.actor) }
                }
                .controlSize(.small)
                .help("Records the state of every step now. A frozen briefing never changes; its steps still open into the live map.")
                Button("Export this briefing…") {
                    guard let outputs = appState.caseOutputs, let service else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
                    let caseID = model.caseID, actor = model.actor, id = b.id, title = b.title
                    Task { notice = await CaseMapExportRoutes.exportBriefing(outputs: outputs, caseID: caseID, briefingID: id, title: title, actor: actor, service: service) }
                }
                .controlSize(.small)
                .help("Saves the briefing through the app's export checks: protected names removed, every source re-checked, the case revision and approval stated.")
            }
        }
    }

    @ViewBuilder private func openButton(_ step: CaseBriefings.Step) -> some View {
        switch step.kind {
        case .record:
            if let r = step.record, !step.missing { Button("Show on map") { show(r) }.buttonStyle(.platformLink).font(.caption) }
        case .frame:
            if let r = step.record, !step.missing {
                Button("Open branch") { onDone(); Task { await map.openFrame(r, service: service) } }.buttonStyle(.platformLink).font(.caption)
            }
        case .savedView:
            if let v = step.viewID, !step.missing { Button("Open view") { onDone(); map.go(to: .saved(v)); Task { await map.syncFramePlacements(service) } }.buttonStyle(.platformLink).font(.caption) }
        case .note:
            EmptyView()
        }
    }

    // MARK: Since you were here (BRIEF-07)

    @ViewBuilder private func returningPart(_ p: CaseMapProjection) -> some View {
        let r = CaseReturnView.compute(p, feed: map.feed, memory: model.workspace.state.map)
        if let problem = r.feedProblem { Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        if let sel = r.resumeSelection, let n = p.node(sel) {
            HStack {
                Text(Self.resumeLine(n.title, frames: r.resumeFrames.count)).font(.callout).lineLimit(2)
                Spacer()
                Button("Resume") { onDone(); _ = map.reveal(sel) }.controlSize(.small)
            }
        }
        list(String(localized: "New to you — not marked as seen (\(r.unseen.count))", bundle: L10n.bundle), r.unseen,
             empty: String(localized: "Nothing new since you last marked the changes as seen. Seeing a change is not reviewing it.", bundle: L10n.bundle))
        list(String(localized: "Waiting for a review decision (\(r.reviewRequired.count))", bundle: L10n.bundle), r.reviewRequired, empty: String(localized: "Nothing is waiting for a review decision.", bundle: L10n.bundle))
        list(String(localized: "Work due or overdue (\(r.due.count))", bundle: L10n.bundle), r.due, empty: String(localized: "No open work is due in the next 7 days.", bundle: L10n.bundle))
        list(String(localized: "Blocked work (\(r.blocked.count))", bundle: L10n.bundle), r.blocked, empty: String(localized: "No open work is blocked or waiting for other open work.", bundle: L10n.bundle))
    }

    private func list(_ title: String, _ entries: [CaseMapBrief.Entry], empty: String) -> some View {
        section(title) {
            if entries.isEmpty { Text(empty).font(.caption).foregroundStyle(.secondary) }
            ForEach(entries.prefix(50)) { e in entryRow(e, setAsideAllowed: false) }
            if entries.count > 50 { Text("and \(entries.count - 50) more — the Brief lists them all.").font(.caption2).foregroundStyle(.secondary) }
        }
    }

    private static func briefingTitle(_ b: CaseBriefing) -> String {
        let title = b.title
        guard b.isFrozen else {
            return String(localized: "\(title) — live", bundle: L10n.bundle, comment: "Briefing heading; the argument is the briefing's title")
        }
        let when = b.frozenAt?.formatted(date: .abbreviated, time: .shortened) ?? ""
        return String(localized: "\(title) — frozen \(when)", bundle: L10n.bundle, comment: "Briefing heading; arguments: the briefing's title, when it was frozen")
    }

    private static func writtenLine(_ v: CaseBriefVersion) -> String {
        let written = v.writtenAt.formatted(date: .abbreviated, time: .shortened)
        guard let acceptedAt = v.acceptedAt else {
            return String(localized: "Written \(written)", bundle: L10n.bundle, comment: "Brief version; the argument is when it was written")
        }
        let accepted = acceptedAt.formatted(date: .abbreviated, time: .shortened)
        return String(localized: "Written \(written) · accepted \(accepted)", bundle: L10n.bundle, comment: "Brief version; arguments: when it was written, when it was accepted")
    }

    private static func resumeLine(_ title: String, frames: Int) -> String {
        if frames == 0 {
            return String(localized: "You were at: \(title)", bundle: L10n.bundle, comment: "Since you were here; the argument is the record's title")
        }
        return String(localized: "You were at: \(title) (inside \(frames) frames)", bundle: L10n.bundle, comment: "Since you were here; arguments: the record's title, how many frames deep it is")
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            content()
        }
    }
}

/// Deep dive batch 5 — one change from the brief panel: `onSuccess` (clearing what was typed) runs only when it was recorded.
/// Returns the failure to show, or nil.
@MainActor enum CaseBriefPanelWrite {
    static func perform(_ body: () async throws -> Void, onSuccess: () -> Void) async -> String? {
        do {
            try await body()
            onSuccess()
            return nil
        } catch {
            KalsmritikoshLog.ui.error("Brief change not recorded: \(error.localizedDescription, privacy: .public)")
            return error.localizedDescription
        }
    }
}
