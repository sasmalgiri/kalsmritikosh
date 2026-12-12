//
//  DossierView.swift
//  Kalsmritikosh
//
//  Universal History program, Phase 10. The Dossier now reconstructs a subject's
//  history through the CANONICAL engine: it resolves the typed name to a canonical
//  entity id (or asks the user to disambiguate) and calls
//  HistoryReconstructionEngine directly — it no longer sends a free-text
//  "Reconstruct the history of <name>" to a global search (trust rule 3: a named
//  subject can never silently become global archive activity). Chapters, coverage
//  and gaps come from the deterministic outline; the rendered prose is the rule-based
//  renderer, not RAG.
//

import SwiftUI

public struct DossierView: View {
    @Environment(AppState.self) private var appState

    @State private var subject: String = ""
    @State private var streaming = false
    @State private var phase: String = ""
    @State private var resolvedName: String?
    @State private var dossierChanges: DossierChanges?   // I-12
    @State private var candidates: [SubjectCandidate] = []
    @State private var narrative: HistoryNarrative?
    @State private var coverage: HistoryCoverage?
    @State private var gaps: [HistoryGap] = []
    @State private var contradictions: Int = 0
    // Unified path HISTORY-09 (owner 2026-11-22) — not tested yet: what changed since the subject's
    // previous reconstruction (HistoryDiffEngine), and where to look for missing chapters (MissingChapterEngine).
    @State private var historyDiff: HistoryDiff?
    /// Unified path HISTORY-09 (owner 2026-11-22, round 2) — not tested yet. Change against the saved history (earlier session).
    @State private var persistedChange: (at: Date, new: Int, retracted: Int, changed: Int)?
    @State private var nextSteps: [MissingChapterAction] = []
    @State private var error: String?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            input
        }
        .background(AuroraBackdrop(intensity: 0.5))
    }

    private var header: some View {
        HStack {
            Image(systemName: "person.text.rectangle").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Dossier").font(Theme.display(28, .bold))
                Text("A focused, evidence-cited history of one subject — every spelling of its name brought together.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let name = resolvedName {
                VStack(alignment: .leading, spacing: 2) {
                    Text("— \(name)").font(.headline).foregroundStyle(.secondary)
                    // I-12 — what arrived about this subject since the dossier was last opened.
                    if let changes = dossierChanges {
                        Text(changes.summary).font(.caption).foregroundStyle(changes.newDocuments.isEmpty ? Color.secondary : Color.orange)
                        if !changes.newDocuments.isEmpty {
                            Text(changes.newDocuments.prefix(5).joined(separator: ", "))
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            Spacer()
            if streaming {
                ProgressView().controlSize(.small)
                Text(phase.isEmpty ? "Reconstructing…" : phase).font(.caption).foregroundStyle(.secondary)
                TypingCursor()   // Unified path ARCH-12 (owner 2026-11-22) — not tested yet.
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        if narrative == nil, candidates.isEmpty, error == nil {
            placeholder
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if !candidates.isEmpty { ambiguityCard }
                    if let cov = coverage { coverageRibbon(cov) }
                    if narrative != nil, let name = resolvedName {
                        // AI split AI-49 — the AI's dated events about this subject first; the chapters below are hints.
                        AIPictureBlock(lens: .story, subject: name, limit: 6)
                        RuleHintBanner(what: "the chapters below were assembled by the app's rules")
                    }
                    if let n = narrative {
                        ForEach(n.chapters, id: \.ordinal) { chapterCard($0) }
                        if let note = n.gapsNote { gapsCard(note) }
                    }
                    if let d = historyDiff { diffCard(d) }
                    if historyDiff == nil, let c = persistedChange {
                        Label(Self.persistedChangeLine(c), systemImage: "clock.arrow.2.circlepath").font(.callout).foregroundStyle(.secondary)
                    }
                    if !nextSteps.isEmpty { nextStepsCard }
                    if contradictions > 0 {
                        Label(String(localized: "\(contradictions) contradictions preserved — both accounts kept, none merged.", bundle: L10n.bundle, comment: "Dossier; a count"),
                              systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout)
                    }
                    if let err = error {
                        Text(err).font(.callout).foregroundStyle(.orange)
                    }
                }
                .padding(16)
            }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.text.rectangle").scaledFont(36, relativeTo: .largeTitle).foregroundStyle(.tint)
            Text("Open a dossier.").font(.title3.weight(.medium))
            Text("Enter a person, project, or organization. Investigations Made Easy brings together every spelling of the name and reconstructs its evidence-cited history — chapters, coverage and gaps.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
        }
        .padding(40).frame(maxWidth: .infinity)
    }

    private var ambiguityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Which subject did you mean?", systemImage: "questionmark.circle")
                .font(.caption.weight(.semibold)).foregroundStyle(.tint)
            ForEach(candidates) { c in
                Button {
                    Task { await run(subject: .forKind(c.kind, id: c.id), name: c.displayName) }
                } label: {
                    HStack {
                        Text(c.displayName).font(.body)
                        Text("· \(c.kind.rawValue)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(localized: "\(c.mentionCount) mentions", bundle: L10n.bundle, comment: "Dossier subject choice; a count")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08)).cornerRadius(10)
    }

    private func coverageRibbon(_ c: HistoryCoverage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                Label("\(c.datedItems) dated", systemImage: "calendar")
                Label("\(c.undatedItems) undated", systemImage: "calendar.badge.exclamationmark")
                Label(String(localized: "\(c.evidenceObjectCount) sources", bundle: L10n.bundle, comment: "Dossier coverage; a count"), systemImage: "doc.text.magnifyingglass")
                Label("\(c.eventCount) event · \(c.assertionCount) assertion · \(c.genericFactCount) fact",
                      systemImage: "square.stack.3d.up")
            }
            .font(.caption).foregroundStyle(.secondary)
            // F09 — a story built from capped material says so, with the exact counts left out.
            if let note = Self.incompleteNote(c) {
                Label(note, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    /// Plain-language note naming what the story did NOT include, or nil when it saw everything.
    static func incompleteNote(_ c: HistoryCoverage) -> String? {
        guard !c.isComplete else { return nil }
        var parts: [String] = []
        let events = c.deferredEventCount
        if events > 0 { parts.append(String(localized: "\(events) events", bundle: L10n.bundle, comment: "Dossier: an item of the list of what the story left out; a count")) }
        let statements = c.deferredAssertionCount
        if statements > 0 { parts.append(String(localized: "\(statements) statements", bundle: L10n.bundle, comment: "Dossier: an item of the list of what the story left out; a count")) }
        let connections = c.deferredRelationshipCount
        if connections > 0 { parts.append(String(localized: "\(connections) connections", bundle: L10n.bundle, comment: "Dossier: an item of the list of what the story left out; a count")) }
        let list = parts.joined(separator: ", ")
        return String(localized: "Not everything is in this story: \(list) about this subject were too many to include.", bundle: L10n.bundle, comment: "Dossier; the argument lists counts such as “3 events, 2 connections”")
    }

    /// What changed since the saved history (persisted change summary).
    private static func persistedChangeLine(_ c: (at: Date, new: Int, retracted: Int, changed: Int)) -> String {
        let when = c.at.formatted(date: .abbreviated, time: .shortened)
        let total = c.new + c.retracted + c.changed
        if total == 0 {
            return String(localized: "Since the history saved \(when): nothing changed.", bundle: L10n.bundle, comment: "Dossier; the argument is a date and time")
        }
        let added = c.new
        let retracted = c.retracted
        let changed = c.changed
        return String(localized: "Since the history saved \(when): \(added) new · \(retracted) no longer supported · \(changed) changed.", bundle: L10n.bundle, comment: "Dossier; a date and time, then three counts")
    }

    private func chapterCard(_ chapter: RenderedChapter) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(chapter.title).font(.title3.weight(.semibold))
            if chapter.prose.isEmpty {
                Text(String(localized: "(\(chapter.itemIDs.count) items recorded.)", bundle: L10n.bundle, comment: "Dossier chapter without prose; a count")).font(.callout.italic()).foregroundStyle(.secondary)
            } else {
                Text(chapter.prose).font(.body).textSelection(.enabled)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.04))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.12), lineWidth: 1))
        .cornerRadius(10)
    }

    /// Unified path HISTORY-09 (owner 2026-11-22) — not tested yet.
    private func diffCard(_ d: HistoryDiff) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("What changed since the previous history", systemImage: "clock.arrow.2.circlepath").font(.caption.weight(.semibold))
            if d.isEmpty {
                Text("Nothing changed since the previous reconstruction.").font(.callout).foregroundStyle(.secondary)
            } else {
                Text("New: \(d.newItems.count) · no longer supported: \(d.retractedItems.count) · changed: \(d.changedItems.count) · new gaps: \(d.newGaps.count) · gaps filled: \(d.resolvedGaps.count)")
                    .font(.callout).foregroundStyle(.secondary)
                ForEach(Array(d.changedItems.prefix(5).enumerated()), id: \.offset) { _, c in
                    Text("• " + c.changes.joined(separator: "; ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.3)).cornerRadius(10)
    }

    /// Unified path HISTORY-09 (owner 2026-11-22) — not tested yet.
    private var nextStepsCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Where to look for the missing chapters", systemImage: "magnifyingglass").font(.caption.weight(.semibold))
            ForEach(nextSteps.prefix(6), id: \.id) { a in
                Text("• " + a.prompt).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.04)).cornerRadius(10)
    }

    private func gapsCard(_ note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Missing chapters", systemImage: "questionmark.folder").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            Text(note).font(.callout).foregroundStyle(.secondary)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.06)).cornerRadius(10)
    }

    private var input: some View {
        HStack(spacing: 8) {
            TextField("Subject (person, project, organization)…", text: $subject)
                .textFieldStyle(.roundedBorder)
                .onSubmit { Task { await start() } }
                .disabled(streaming)
            Button { Task { await start() } } label: { Label("Find in document", systemImage: "doc.text.magnifyingglass").labelStyle(.iconOnly).font(.title2) }
            .buttonStyle(.plain)
            .disabled(streaming || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .guidance(GuidanceTip("Build dossier",
                                  what: "Assembles everything known about a person, project or organization from your evidence — each fact cited to its source.",
                                  enabledWhen: "Type a subject, and wait for any current build to finish."),
                      enabled: !(streaming || subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func reset() {
        candidates = []; narrative = nil; coverage = nil; gaps = []; contradictions = 0; error = nil; resolvedName = nil
        historyDiff = nil; persistedChange = nil; nextSteps = []
    }

    private func start() async {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !streaming else { return }
        reset()
        // Canonical resolution FIRST — never a free-text global search.
        switch await appState.resolveHistorySubject(trimmed) {
        case .resolved(let r):
            await run(subject: r.subject, name: r.displayName)
        case .ambiguous(let cands):
            candidates = cands
        case .notFound, .none:
            error = String(localized: "No subject found for “\(trimmed)”. Try a different name, or add sources first.", bundle: L10n.bundle)
        }
    }

    private func run(subject: HistorySubject, name: String) async {
        guard !streaming else { return }
        reset()
        resolvedName = name
        dossierChanges = await appState.dossierChanges(for: name)
        streaming = true
        defer { streaming = false }
        for await update in appState.reconstructHistory(subject: subject) {
            switch update {
            case .resolvingSubject: phase = "Resolving…"
            case .collecting(let n): phase = "Collecting (\(n) items)…"
            case .temporalising(let n): phase = "Building claims (\(n))…"
            case .reconciling: phase = "Reconciling…"
            case .outlineReady(let outline):
                let rendered = HistoryNarrativeRenderer().render(outline: outline)
                narrative = rendered
                coverage = outline.coverage
                gaps = outline.gaps
                contradictions = outline.contradictions.count
                // Unified path HISTORY-09 (owner 2026-11-22) — not tested yet.
                if let previous = appState.previousHistoryOutline(for: name) {
                    historyDiff = HistoryDiffEngine().diff(old: previous, new: outline)
                } else if let c = await appState.changeSincePersistedHistory(outline, excluding: nil) {
                    // Unified path HISTORY-09 (owner 2026-11-22, round 2) — not tested yet. Against the saved history.
                    persistedChange = c
                }
                appState.rememberHistoryOutline(outline, for: name)
                nextSteps = MissingChapterEngine().actions(for: outline.gaps, persona: .investigator)
            case .chapterReady:
                continue   // chapters already in the rendered narrative
            case .verified(let result):
                await appState.persistHistory(result, narrative: narrative)
            case .failed(let reason):
                error = reason
            }
        }
        if narrative == nil, error == nil {
            error = String(localized: "No history could be reconstructed for \(name).", bundle: L10n.bundle)
        }
    }
}
