//
//  SearchView.swift
//  Kalsmritikosh
//
//  Faceted + FTS5 search over chunks. M4 covers chunk hits;
//  M5 adds entity/event filters.
//
//  COMPETITOR-DNA (2026-08-19) — Batch search, the pattern ICIJ's Datashare
//  proved on the Pandora Papers: search a whole LIST at once (every name on
//  a roster, every account number) and see hits-per-query at a glance,
//  instead of running hundreds of single searches and missing the ones you
//  didn't think to try.
//

import SwiftUI

/// Pure parsing of a pasted batch list — one query per line, trimmed,
/// blanks dropped, duplicates removed (first occurrence wins).
public nonisolated enum BatchSearchParser {
    public static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}

public struct SearchView: View {
    @Environment(AppState.self) private var appState
    @State private var query: String = ""
    @State private var hits: [Chunk] = []
    @State private var searching = false
    /// The last search found nothing: said on the empty screen, which otherwise looked as if the search never ran
    /// (an example that names no one in these documents, 2026-12-27).
    @State private var noMatchQuery: String?
    // W1-1 / W1-2
    @State private var compiledSearch: CompiledSearch?
    @State private var coverage: SearchCoverage?
    // W1-4
    @State private var taggingObject: UUID?
    /// Chunks the user soft-excluded this session (greyed with a Restore).
    @State private var excludedIDs: Set<Chunk.ID> = []
    /// G1 — the hit being added to a case chronology.
    @State private var chronologyPassage: ChronologyPassage?

    // Batch search (the Datashare pattern).
    @State private var batchMode = false
    @State private var batchInput = ""
    @State private var batchResults: [(query: String, count: Int)] = []
    @State private var batchRunning = false
    @State private var batchProgress = 0
    /// Persona walk 2026-12-07: the empty search speaks the profession's words and offers its own searches.
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    /// The open case (E01): with one open, the header search box searches that case, so the empty screen says so.
    @AppStorage(ActiveCaseContext.key, store: AppDefaults.store) private var activeCaseRaw = ""
    @Environment(\.personaOverride) private var personaOverride

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $batchMode) {
                Text("Search").tag(false)
                Text("Batch list").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 240)
            .padding(.top, 10)
            .help("Batch list searches many terms at once — every name on a roster, every account number — and shows hits per term")
            if batchMode {
                batchPanel
            } else if hits.isEmpty {
                #if os(macOS)
                emptyState
                #else
                // iPhone/iPad: taller than a phone with the no-match line, and the overflow pushed the area's header up
                // under the header search field (2026-12-27).
                ScrollView { emptyState.frame(maxWidth: .infinity) }
                #endif
            } else {
                resultsList
            }
        }
        .background(AuroraBackdrop(intensity: 0.6))
        .onAppear { consumePendingQuery() }
        .onChange(of: appState.pendingSearchQuery) { _, _ in consumePendingQuery() }
        .sheet(item: Binding(
            get: { taggingObject.map(TaggedSubject.init) },
            set: { taggingObject = $0?.id }
        )) { subject in
            TagEditorSheet(subjectKind: .object, subjectID: subject.id,
                           subjectLabel: String(localized: "Document \(String(subject.id.uuidString.prefix(8)))", bundle: L10n.bundle, comment: "Tag editor title: a document named by the start of its id"))
        }
        .sheet(item: $chronologyPassage) { p in
            AddPassageToChronologySheet(passage: p) { chronologyPassage = nil }
        }
    }

    private struct TaggedSubject: Identifiable { let id: UUID }

    // MARK: Batch search

    private var batchPanel: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                Text("One search per line")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                TextEditor(text: $batchInput)
                    .font(.callout.monospaced())
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                Text("Paste a whole list — names, companies, account or policy numbers — and search them all at once. You'll see which ones your archive actually mentions, including the ones you'd never have searched by hand.")
                    .font(.caption).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button {
                        runBatch()
                    } label: {
                        Label(batchRunning
                              ? "Searching… \(batchProgress)/\(BatchSearchParser.parse(batchInput).count)"
                              : "Search all", systemImage: "text.magnifyingglass")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(batchRunning || BatchSearchParser.parse(batchInput).isEmpty)
                    .guidance(GuidanceTip("Search all",
                                          what: "Runs every term you listed (one per line) as its own search at once and shows how many documents match each — a fast way to sweep a whole checklist of terms.",
                                          enabledWhen: "Enter at least one term, and wait for any running batch to finish."),
                              enabled: !(batchRunning || BatchSearchParser.parse(batchInput).isEmpty))
                    if !batchResults.isEmpty {
                        Text("\(batchResults.filter { $0.count > 0 }.count) of \(batchResults.count) terms found")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .platformFrame(minWidth: 280, idealWidth: 340)

            VStack(alignment: .leading, spacing: 6) {
                if batchResults.isEmpty {
                    Spacer()
                    Text("Results appear here — one row per term, hits at a glance.")
                        .font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(batchResults.sorted { $0.count > $1.count }, id: \.query) { row in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(row.count > 0 ? Color.green : Color.secondary.opacity(0.4))
                                        .frame(width: 7, height: 7)
                                    Text(row.query).font(.callout).lineLimit(1)
                                    Spacer()
                                    Text(row.count >= batchCountCap ? "\(batchCountCap)+" : "\(row.count)")
                                        .font(.callout.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(row.count > 0 ? .primary : .tertiary)
                                    Button("Open") {
                                        batchMode = false
                                        query = row.query
                                        runSearch()
                                    }
                                    .controlSize(.small)
                                    .disabled(row.count == 0)
                                    .help("See the actual passages for this term")
                                }
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 7))
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .platformFrame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var batchCountCap: Int { 200 }

    private func runBatch() {
        let queries = BatchSearchParser.parse(batchInput)
        guard !queries.isEmpty, let chunks = appState.chunks else { return }
        batchRunning = true
        batchProgress = 0
        batchResults = []
        Task {
            var rows: [(String, Int)] = []
            for q in queries {
                let results = (try? await chunks.searchFTS(q, limit: batchCountCap)) ?? []
                let visible = await appState.screenAuthorizer?.filterChunks(results, boundary: .globalOwner) ?? []
                rows.append((q, visible.count))
                await MainActor.run {
                    batchProgress += 1
                    batchResults = rows
                }
            }
            await MainActor.run { batchRunning = false }
        }
    }

    /// Pick up a query typed into the always-visible header search box.
    private func consumePendingQuery() {
        guard let pending = appState.pendingSearchQuery,
              !pending.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        query = pending
        appState.pendingSearchQuery = nil
        runSearch()
    }

    private var persona: WorkPersona { _ = personaRaw; return PersonaEveryday.resolve(personaOverride) }

    /// Where to type. Gap review E01 follow-up (2026-12-15): with a case open the header box searches the open case (it
    /// carries the case), so "type in the search box at the top" would not search the library this screen shows.
    private var boxHint: String {
        if ActiveCaseContext.caseID(raw: activeCaseRaw) != nil {
            return String(localized: "With a case open, the search box at the top searches that case. The examples below search every document; a word search answers at once, without waiting for AI.", bundle: L10n.bundle)
        }
        return String(localized: "Type in the search box at the top; a word search answers at once, without waiting for AI.", bundle: L10n.bundle)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.brandGradient(0.16))
                    .frame(width: 84, height: 84)
                Image(systemName: "magnifyingglass")
                    .scaledFont(34, weight: .light, relativeTo: .largeTitle)
                    .foregroundStyle(Theme.brandGradient())
            }
            Text("Search all your \(EvidenceWords.for(persona).items)")
                .font(Theme.display(24, .bold))
            // Only while the field still holds the search that found nothing (cleared or changed: the line goes).
            if let raw = noMatchQuery, raw == query.trimmingCharacters(in: .whitespacesAndNewlines),
               case let q = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”")) {
                Label(String(localized: "Nothing in your documents matches “\(q)”. Try other words or a shorter search.", bundle: L10n.bundle),
                      systemImage: "magnifyingglass")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("search.noMatch")
            }
            Text([PersonaEveryday.searchHint(persona), boxHint].joined(separator: " "))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                Text("For example").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(PersonaEveryday.searchExamples(persona), id: \.self) { ex in
                    Button {
                        query = ex.words
                        runSearch()
                    } label: { Label(ex.say, systemImage: "magnifyingglass") }
                        .buttonStyle(.bordered)
                        .help("Searches every document for \(ex.words)")
                }
            }
            .accessibilityIdentifier("search.examples")
            Button {
                SurfaceOpener.open(.sources)
            } label: { Label("Add your files", systemImage: "folder") }
                .buttonStyle(.borderedProminent)
                .help("Nothing to search yet? Point the app at a folder — search works the moment files are read")
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text("\(hits.count) results")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                searchExplanation
                    .padding(.horizontal, 4)
                ForEach(hits) { chunk in
                    resultCard(chunk)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    /// W1-1 / W1-2 — what was searched, anything not understood, and coverage.
    @ViewBuilder
    private var searchExplanation: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let c = compiledSearch {
                if !c.summary.isEmpty {
                    Text(c.summary).font(.caption2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(c.issues, id: \.self) { issue in
                    Label(issue, systemImage: "exclamationmark.circle")
                        .font(.caption2).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let cov = coverage {
                Label(cov.headline, systemImage: cov.isComplete ? "checkmark.circle" : "circle.lefthalf.filled")
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = cov.indexingNote {
                    Text(note).font(.caption2).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func resultCard(_ chunk: Chunk) -> some View {
        let excluded = excludedIDs.contains(chunk.id)
        return VStack(alignment: .leading, spacing: 8) {
            Text(chunk.text)
                .font(.callout)
                .lineLimit(4)
                .textSelection(.enabled)
                .strikethrough(excluded)
                .foregroundStyle(excluded ? .secondary : .primary)
            HStack(spacing: 6) {
                Image(systemName: "doc.text")
                    .imageScale(.small)
                    .foregroundStyle(Theme.brand)
                    .accessibilityHidden(true)   // decorative: VoiceOver read "Plain Text Document"
                Text("Document \(chunk.objectID.uuidString.prefix(8)) · passage #\(chunk.ordinal)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                // W1-5 — copy a link that reopens this passage from any app.
                if ProductModuleFlags.isEnabled(.deepLinks) {
                    Button {
                        appState.copyLink(objectID: chunk.objectID, quote: String(chunk.text.prefix(200)))
                    } label: {
                        Label("Copy link", systemImage: "link").font(.caption2)
                    }
                    .buttonStyle(.borderless).controlSize(.small)
                }
                // W1-4 — tag the document this passage belongs to.
                if ProductModuleFlags.isEnabled(.userTags) {
                    Button {
                        taggingObject = chunk.objectID
                    } label: {
                        Label("Tag", systemImage: "tag").font(.caption2)
                    }
                    .buttonStyle(.borderless).controlSize(.small)
                    .help("Tag the document this passage comes from")
                }
                // G1 — make a chronology entry from this passage, linked to it.
                Button {
                    // Pinned to the chunk's block when it is made of exactly one; a chunk packed from several
                    // blocks is verified against the span of blocks that holds its words.
                    chronologyPassage = ChronologyPassage(objectID: chunk.objectID, quote: chunk.text,
                                                          blockID: chunk.evidenceBlockIDs.count == 1 ? chunk.evidenceBlockIDs.first : nil)
                } label: {
                    Label("Add to case chronology…", systemImage: "calendar.badge.plus").font(.caption2)
                }
                .buttonStyle(.borderless).controlSize(.small)
                .help("Make a chronology entry in a case from this passage, with the passage as its citation")
                .accessibilityIdentifier("search.hit.addToChronology")
                // Human-in-loop: exclude this passage from search + answers.
                if excluded {
                    Label("Excluded", systemImage: "eye.slash")
                        .font(.caption2).foregroundStyle(.tertiary)
                    Button("Restore") { Task { await setExcluded(chunk, false) } }
                        .font(.caption2).buttonStyle(.borderless).controlSize(.small)
                } else {
                    Button {
                        Task { await setExcluded(chunk, true) }
                    } label: {
                        Label("Reject", systemImage: "eye.slash")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless).controlSize(.small)
                    .help("Exclude this passage from search and answers (reversible, recorded in the Audit trail)")
                }
            }
            .phoneIconOnlyLabels()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(excluded ? 0.6 : 1)
        .cardSurface(cornerRadius: Theme.Radius.md)
    }

    /// Soft-exclude or restore a chunk. Never deletes the passage — flips
    /// review_status and records an append-only FactReview for the Audit trail.
    private func setExcluded(_ chunk: Chunk, _ excluded: Bool) async {
        guard let chunks = appState.chunks else { return }
        try? await chunks.setReviewStatus(chunk.id, excluded ? "rejected" : nil)
        _ = try? await appState.factReviews?.record(FactReview(
            subjectKind: .chunk, subjectID: chunk.id,
            action: excluded ? .reject : .accept,
            priorValue: String(chunk.text.prefix(120)), reviewer: "user",
            reason: excluded ? "Excluded passage from search" : "Restored passage"
        ))
        await MainActor.run {
            if excluded { excludedIDs.insert(chunk.id) } else { excludedIDs.remove(chunk.id) }
        }
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let chunks = appState.chunks else { return }
        searching = true
        Task {
            // W1-1 — advanced syntax when its module is on; plain keyword search otherwise.
            var compiled: CompiledSearch?
            let results: [Chunk]
            if let advanced = await appState.advancedSearch(q) {
                compiled = advanced.compiled
                results = advanced.hits
            } else {
                results = (try? await chunks.searchFTS(q, limit: 40)) ?? []
            }
            let filtered = await appState.screenAuthorizer?.filterChunks(results, boundary: .globalOwner) ?? []
            let coverage = await appState.searchCoverage(for: compiled)
            await MainActor.run {
                self.hits = filtered
                // "Nothing matches" only when nothing was found — not when the screen check was not ready to show hits.
                self.noMatchQuery = filtered.isEmpty && (results.isEmpty || appState.screenAuthorizer != nil) ? q : nil
                self.compiledSearch = compiled
                self.coverage = coverage
                self.searching = false
            }
        }
    }
}
