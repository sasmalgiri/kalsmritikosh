//
//  KnowledgeView.swift
//  Kalsmritikosh
//
//  Split nav over People / Companies / Projects + Killer features.
//

import SwiftUI
import os
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct KnowledgeView: View {
    @State private var selection: KnowledgeTab = .people

    enum KnowledgeTab: String, CaseIterable, Identifiable, Hashable {
        case people, companies, projects, killer
        case merges   // Unified path IN-18 (owner 2026-11-22, round 2) — not tested yet.
        var id: String { rawValue }
        // P8.6 — no internal "Killer" naming in user-facing UI.
        var label: String {
            switch self {
            case .killer: return "Highlights"
            case .merges: return "Automatic merges"
            default:      return rawValue.capitalized
            }
        }
        var icon: String {
            switch self {
            case .people: return "person.2"
            case .companies: return "building.2"
            case .projects: return "shippingbox"
            case .killer: return "sparkles"
            case .merges: return "arrow.triangle.merge"
            }
        }
    }

    public init() {}

    /// GUI walk 2026-12-09 (6) — the list of kinds beside the chosen list. This was a NavigationSplitView inside the
    /// window's own split view: on screen its detail drew the people list in a narrow column at its right edge (names
    /// cut to "Asha", "Bill"; pinning that detail to its column did not change it). A plain row of two columns: the kinds
    /// at a fixed width, the chosen list filling the rest.
    static let kindsColumnWidth: CGFloat = 230

    public var body: some View {
        HStack(spacing: 0) {
            List {
                Text("Browse the entities extracted from your files — people, companies, projects — with their mentions and export.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                ForEach(KnowledgeTab.allCases) { tab in
                    Button {
                        selection = tab
                    } label: {
                        HStack {
                            Label(tab.label, systemImage: tab.icon)
                            Spacer()
                            if selection == tab {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }
            }
            .scrollContentBackground(.hidden)
            .frame(width: Self.kindsColumnWidth)
            Divider()
            Group {
                switch selection {
                case .people: KnowledgeListView(kind: .person)
                case .companies: KnowledgeListView(kind: .organization)
                case .projects: KnowledgeListView(kind: .project)
                case .killer: KillerFeaturesView()
                case .merges: AutomaticMergesView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle("Knowledge")
        .background(AuroraBackdrop(intensity: 0.5))
    }
}

private struct KnowledgeListView: View {
    @Environment(AppState.self) private var appState
    let kind: Entity.Kind
    @State private var rows: [EntitySummaryRow] = []
    @State private var excluded: [EntitySummaryRow] = []
    @State private var exportingForID: Entity.ID?
    @State private var showExcluded = false
    /// The entity currently being renamed (drives the correction alert).
    @State private var correcting: EntitySummaryRow?
    @State private var correctionText = ""
    /// v52 merge: the loser awaiting a merge-target choice (drives the picker),
    /// plus the merged-away entities and their reveal toggle.
    @State private var merging: EntitySummaryRow?
    @State private var merged: [EntitySummaryRow] = []
    @State private var showMerged = false
    // K10 — erasing one person's derived record.
    @State private var erasing: EntitySummaryRow?
    @State private var eraseReason = ""
    @State private var eraseStatus: String?
    /// SEC-07 — the last person erasure's outcome (its earlier backups can be deleted on an explicit choice).
    @State private var eraseOutcome: AppState.ErasureOutcome?

    /// GUI walk 2026-12-09 (6) — the list's width: wide enough for a full name, its badge and the AI picture above it.
    static let listMinWidth: CGFloat = 360, listIdealWidth: CGFloat = 560

    var body: some View {
        VStack {
            if rows.isEmpty && excluded.isEmpty {
                LedgerEmptyState {
                    FirstRunNudge(icon: "books.vertical",
                                  title: "Nothing here yet",
                                  message: "Add your files and the people, places, and events found in them appear here — unified across every document.")
                }
            } else {
                List {
                    if let lens = aiLens {
                        // AI split AI-49 — the people / organisations the AI recorded in your cases, with their roles.
                        Section { AIPictureBlock(lens: lens, limit: 8) }
                    }
                    Section {
                        ForEach(rows) { row in
                            entityRow(row)
                        }
                    } header: {
                        RuleHintBanner(what: "these names and their kind were found by the app's rules")
                    }
                    if showExcluded && !excluded.isEmpty {
                        Section("Excluded — hidden from answers, kept for the record") {
                            ForEach(excluded) { row in
                                excludedRow(row)
                            }
                        }
                    }
                    if showMerged && !merged.isEmpty {
                        Section("Merged — folded into another entity, kept for the record") {
                            ForEach(merged) { row in
                                mergedRow(row)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: Self.listMinWidth, idealWidth: Self.listIdealWidth, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(kind.rawValue.capitalized)
        .safeAreaInset(edge: .bottom) {
            if let eraseStatus {
                VStack(alignment: .leading, spacing: 4) {
                    Text(eraseStatus).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    if let eraseOutcome { ErasureBackupsChoice(outcome: eraseOutcome) }
                }
                .padding(8)
            }
        }
        .alert("Erase \(erasing?.value ?? "this person")?", isPresented: Binding(get: { erasing != nil }, set: { if !$0 { erasing = nil } })) {
            TextField("Why erase (required)", text: $eraseReason)
            Button("Erase", role: .destructive) {
                guard let row = erasing else { return }
                let reason = eraseReason
                Task {
                    do {
                        let out = try await appState.erasePerson(row.id, reason: reason, legalBasis: nil, actor: InvestigatorProfile.name)
                        eraseStatus = out.summary
                        eraseOutcome = out
                    } catch { eraseStatus = error.localizedDescription }
                    await refresh()
                }
            }
            .disabled(eraseReason.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) { erasing = nil }
        } message: {
            Text("Removes everything the app derived about this person — the name record, its spellings, mentions, links and case-subject entries — and keeps only a record that it was erased. Original documents are not edited; you'll be told how many still name them. A legal hold refuses it.")
        }
        .toolbar {
            if !excluded.isEmpty {
                ToolbarItem {
                    Toggle(isOn: $showExcluded) {
                        Label("Excluded (\(excluded.count))", systemImage: "eye.slash")
                    }
                    .toggleStyle(.button)
                }
            }
            if !merged.isEmpty {
                ToolbarItem {
                    Toggle(isOn: $showMerged) {
                        Label("Merged (\(merged.count))", systemImage: "arrow.triangle.merge")
                    }
                    .toggleStyle(.button)
                }
            }
        }
        .sheet(item: $merging) { loser in
            MergeTargetPicker(
                loser: loser,
                kind: kind,
                candidates: rows.filter { $0.id != loser.id }
            ) { winner in
                Task { await mergeInto(loser, winner: winner) }
            }
        }
        .alert("Correct spelling", isPresented: Binding(
            get: { correcting != nil },
            set: { if !$0 { correcting = nil } }
        )) {
            TextField("Corrected name", text: $correctionText)
            Button("Cancel", role: .cancel) { correcting = nil }
            Button("Save") {
                if let row = correcting { Task { await applyCorrection(row, to: correctionText) } }
            }
        } message: {
            Text("Adds the corrected spelling so future lookups resolve to this entity. The original is kept; the change is recorded in the Audit trail.")
        }
        .task { await refresh() }
    }

    /// AI split AI-49 — which AI picture lens this list has (people and organisations; none for projects).
    private var aiLens: AIFindingLabels.Lens? {
        switch kind {
        case .person: return .people
        case .organization: return .organisations
        default: return nil
        }
    }

    /// One active entity row + its human-in-loop context menu.
    private func entityRow(_ row: EntitySummaryRow) -> some View {
        HStack {
            EntityChip(row.value, kind: kind)
                .layoutPriority(1)   // the name before the space beside it
            Spacer(minLength: 8)
            ConfidenceBadge(row.confidence)
        }
        .contextMenu {
            Button {
                Task { await exportDossier(for: row) }
            } label: {
                Label("Export dossier…", systemImage: "square.and.arrow.up")
            }
            .disabled(exportingForID != nil)
            Divider()
            Button {
                correctionText = row.value
                correcting = row
            } label: {
                Label("Correct spelling…", systemImage: "pencil")
            }
            Button {
                merging = row
            } label: {
                Label("Merge into…", systemImage: "arrow.triangle.merge")
            }
            .disabled(rows.count < 2)
            Button(role: .destructive) {
                Task { await reject(row) }
            } label: {
                Label("Reject (exclude)", systemImage: "eye.slash")
            }
            if kind == .person {
                Button(role: .destructive) {
                    eraseReason = ""
                    erasing = row
                } label: {
                    Label("Erase this person…", systemImage: "person.crop.circle.badge.xmark")
                }
            }
        }
    }

    /// One merged (loser) entity row, greyed, with a one-tap Unmerge (split).
    private func mergedRow(_ row: EntitySummaryRow) -> some View {
        HStack {
            EntityChip(row.value, kind: kind)
                .opacity(0.5)
            Spacer()
            InfoPopoverButton(topic: "task-people-and-namesakes")   // §6.8 — merging identities
            Button {
                Task { await unmerge(row) }
            } label: {
                Label("Unmerge", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Split this merged identity back out. Nothing is deleted; the split is recorded in the audit log.")
        }
    }

    /// One excluded entity row, greyed, with a one-tap Restore.
    private func excludedRow(_ row: EntitySummaryRow) -> some View {
        HStack {
            EntityChip(row.value, kind: kind)
                .opacity(0.5)
            Spacer()
            Button {
                Task { await restore(row) }
            } label: {
                Label("Restore", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
    }

    private func refresh() async {
        guard let entities = appState.entities else { return }
        let active = (try? await entities.list(kind: kind, limit: 500)) ?? []
        let hidden = (try? await entities.listExcluded(kind: kind, limit: 500)) ?? []
        let folded = (try? await entities.listMerged(kind: kind, limit: 500)) ?? []
        await MainActor.run {
            self.rows = active
            self.excluded = hidden
            self.merged = folded
        }
    }

    // MARK: - Human-in-loop actions (reversible, audit-logged)

    /// Soft-exclude an entity: it stops appearing in the browser, answers, and
    /// dossiers, but is NOT deleted (preserve-everything). Recorded in
    /// fact_reviews so it shows in the Audit trail and can be restored.
    private func reject(_ row: EntitySummaryRow) async {
        guard PurchaseCenter.shared.allowPaidAction("review people and organisations") else { return }   // N4
        guard let entities = appState.entities else { return }
        try? await entities.setReviewStatus(row.id, "rejected")
        _ = try? await appState.factReviews?.record(FactReview(
            subjectKind: .entity, subjectID: row.id, action: .reject,
            priorValue: row.value, reviewer: "user",
            reason: "Excluded from the Knowledge browser"
        ))
        await refresh()
    }

    private func restore(_ row: EntitySummaryRow) async {
        guard PurchaseCenter.shared.allowPaidAction("review people and organisations") else { return }   // N4
        guard let entities = appState.entities else { return }
        try? await entities.setReviewStatus(row.id, nil)
        _ = try? await appState.factReviews?.record(FactReview(
            subjectKind: .entity, subjectID: row.id, action: .accept,
            priorValue: row.value, reviewer: "user", reason: "Restored"
        ))
        await refresh()
    }

    /// Non-destructive rename: keep the original canonical value, add the
    /// corrected spelling as an alias so lookups resolve, and record the
    /// correction in the Audit trail.
    private func applyCorrection(_ row: EntitySummaryRow, to newName: String) async {
        guard PurchaseCenter.shared.allowPaidAction("review people and organisations") else { return }   // N4
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        correcting = nil
        guard !trimmed.isEmpty, trimmed != row.value,
              let entities = appState.entities else { return }
        try? await entities.addAlias(entityID: row.id, aliasNormalized: trimmed, source: "user-correction")
        _ = try? await appState.factReviews?.record(FactReview(
            subjectKind: .entity, subjectID: row.id, action: .correct,
            priorValue: row.value, newValue: trimmed, reviewer: "user",
            reason: "Corrected spelling"
        ))
        await refresh()
    }

    /// Soft-merge `loser` into `winner`: the loser folds under the winner
    /// (mentions combine, old spelling resolves via alias), reversibly. Recorded
    /// in fact_reviews (.merge) for the Audit trail.
    private func mergeInto(_ loser: EntitySummaryRow, winner: EntitySummaryRow) async {
        guard PurchaseCenter.shared.allowPaidAction("review people and organisations") else { return }   // N4
        merging = nil
        guard loser.id != winner.id, let entities = appState.entities else { return }
        do {
            try await entities.merge(loserID: loser.id, winnerID: winner.id)
            _ = try? await appState.factReviews?.record(FactReview(
                subjectKind: .entity, subjectID: loser.id, action: .merge,
                priorValue: loser.value, newValue: winner.value, reviewer: "user",
                reason: "Merged \"\(loser.value)\" into \"\(winner.value)\""
            ))
            // Unified path IN-18 (owner 2026-11-22, round 2) — not tested yet. Human merges join the reconciliation audit too.
            if let db = appState.database {
                do {
                    try await EntityReconciliationAuditRepository(database: db).record(
                        ReconciliationEvent(op: .merge(winner: winner.id, losers: [loser.id]), initiatedByHuman: true,
                                            atMillis: Int64(Date().timeIntervalSince1970 * 1000)), origin: "review")
                } catch { KalsmritikoshLog.ui.error("Merge not audited: \(error.localizedDescription, privacy: .public)") }
            }
        } catch {
            // Rejected merges (cycle / cross-kind) are a no-op; nothing to undo.
            print("Merge skipped: \(error)")
        }
        await refresh()
    }

    /// Reverse a merge — the loser reappears as its own entity. Recorded (.split).
    private func unmerge(_ row: EntitySummaryRow) async {
        guard PurchaseCenter.shared.allowPaidAction("review people and organisations") else { return }   // N4
        guard let entities = appState.entities else { return }
        try? await entities.unmerge(loserID: row.id)
        _ = try? await appState.factReviews?.record(FactReview(
            subjectKind: .entity, subjectID: row.id, action: .split,
            priorValue: row.value, reviewer: "user", reason: "Unmerged"
        ))
        await refresh()
    }

    /// Build the markdown dossier and run a save panel so the user
    /// can drop it wherever. We don't auto-save — the user owns
    /// where private knowledge gets written.
    private func exportDossier(for row: EntitySummaryRow) async {
        guard let entities = appState.entities,
              let events = appState.events,
              let objects = appState.objects else { return }
        exportingForID = row.id
        defer { exportingForID = nil }
        let markdown: String?
        do {
            markdown = try await EntityDossier.build(
                forEntityID: row.id,
                entities: entities,
                events: events,
                objects: objects
            )
        } catch {
            markdown = nil
        }
        guard let body = markdown, !body.isEmpty else { return }
        await MainActor.run { saveDossier(body, suggestedName: row.value) }
    }

    @MainActor
    private func saveDossier(_ raw: String, suggestedName: String) {
        #if canImport(AppKit)
        let body: String
        switch ProtectedExport.prepare(raw) {
        case .success(let safe): body = safe
        case .failure(let refusal): refusal.present(); return
        }
        let panel = NSSavePanel.makeForSaving()
        if let mdType = UTType(filenameExtension: "md") {
            panel.allowedContentTypes = [mdType]
        }
        let safe = suggestedName
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "\(safe.isEmpty ? "dossier" : safe).md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Deep dive batch 4: checked again at write — a source protected while the panel was open still stops the file.
        Task { @MainActor in
            if case .failure(let refusal) = await ProtectedExport.writeRechecked(body, to: url, refuseIfPresent: false,
                                                                                names: { try await appState.protectedNamesNow() }) {
                KalsmritikoshLog.ui.error("Dossier export refused at write")
                refusal.present()
            }
        }
        #endif
    }
}

/// Sheet that picks the WINNER a loser entity should merge into. Shows the
/// same-kind canonicals, searchable; picking one folds the loser into it.
private struct MergeTargetPicker: View {
    let loser: EntitySummaryRow
    let kind: Entity.Kind
    let candidates: [EntitySummaryRow]
    let onPick: (EntitySummaryRow) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [EntitySummaryRow] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return candidates }
        return candidates.filter { $0.value.lowercased().contains(q) }
    }

    /// CS3b — a complete phrase per kind of name (never "Search " + an English noun + "s").
    static func searchPrompt(_ kind: Entity.Kind) -> LocalizedStringKey {
        switch kind {
        case .person: return "Search people…"
        case .organization, .vendor, .client: return "Search organizations…"
        case .project, .deliverable: return "Search projects…"
        case .address, .city, .country, .location: return "Search places…"
        default: return "Search names…"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Merge \u{201C}\(loser.value)\u{201D} into…")
                .font(.headline)
            Text("Pick the entity these are the same as. \u{201C}\(loser.value)\u{201D} will fold into it — mentions combine and the old spelling still resolves. Reversible; recorded in the Audit trail.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(Self.searchPrompt(kind), text: $query)
                .textFieldStyle(.roundedBorder)
            List(filtered) { row in
                Button {
                    onPick(row)
                    dismiss()
                } label: {
                    HStack {
                        EntityChip(row.value, kind: kind)
                        Spacer()
                        ConfidenceBadge(row.confidence)
                    }
                }
                .buttonStyle(.plain)
            }
            .frame(minHeight: 240)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
            }
        }
        .padding()
        .platformFrame(minWidth: 420, minHeight: 380)
    }
}
