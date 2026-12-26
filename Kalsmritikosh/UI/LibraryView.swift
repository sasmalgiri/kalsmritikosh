//
//  LibraryView.swift
//  Kalsmritikosh
//
//  HISTORY Phase E.2 — the topic library. Lists the Phase B.2
//  detected communities and their LLM-derived summaries (B.3). Each
//  row is clickable: tapping pre-seeds the History tab with a
//  "Tell me the story of <topic>" question.
//
//  This is the "book index" surface — the user can see at a glance
//  what major topics exist in their archive without typing a query.
//

import SwiftUI

public struct LibraryView: View {
    @Environment(AppState.self) private var appState
    @State private var topics: [TopicMatch] = []
    @State private var bigPicture: [TopicRetriever.BigPictureNode] = []
    @State private var loading = true
    @State private var lastError: String?
    /// HISTORY follow-on — when the user taps a topic, this opens
    /// a sheet that runs the reconstructive composer scoped to the
    /// topic's title. Sheet hosts a stripped HistoryView body.
    @State private var openedTopic: TopicMatch?
    /// B-1 — loaded only when the list comes back EMPTY, to say why. An empty
    /// topic layer has at least seven causes wanting different responses, and
    /// the generic "add files and check back" copy this replaces was correct
    /// for exactly one of them. Told to a user with thousands of files already
    /// ingested, it was actively misleading.
    @State private var emptyReason: TopicLayerDiagnosis?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .background(AuroraBackdrop(intensity: 0.5))
        .task { await reload() }
        .sheet(item: $openedTopic) { topic in
            TopicReconstructionSheet(topic: topic) {
                openedTopic = nil
            }
            .environment(appState)
            .platformFrame(minWidth: 720, minHeight: 540)
            .modifier(ConsentSheets(nested: true))   // it asks the archive question permission as it opens
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "books.vertical.fill")
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Subjects")
                    .font(Theme.display(28, .bold))
                Text(EvidenceWords.current().subjectsLead)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text("\(topics.count) subjects")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                Task { await reload() }
            } label: { Label("Reload", systemImage: "arrow.clockwise").labelStyle(.iconOnly) }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            VStack(spacing: 8) {
                ProgressView()
                Text("Loading subjects…").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let err = lastError {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(err).font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if topics.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "book.pages")
                    .scaledFont(36, relativeTo: .largeTitle)
                    .foregroundStyle(.tint)
                Text(emptyReason?.emptyButCorrect == true
                     ? "No subjects — and nothing is wrong."
                     : "No subjects yet.")
                    .font(.title3.weight(.medium))
                // Persona walk 2026-12-07: the everyday words first; the REASON from the dependency chain (in the
                // reading engine's own terms) stays one click away under Technical details.
                Text("Subjects appear once enough of your documents have been read and connected. What was already read can be searched and asked about now.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                DisclosureGroup("Technical details") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(Self.emptyExplanation(emptyReason))
                        if let remedy = emptyReason?.firstMissing?.remedy, !remedy.isEmpty {
                            Text(remedy).fontWeight(.medium)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 480)
                .accessibilityIdentifier("subjects.empty.technical")
                // "Add your files" is offered ONLY when adding files is in fact
                // the answer. Offering it to someone whose archive is already
                // ingested sends them to do again the thing that did not work.
                if emptyReason == nil || emptyReason?.firstMissing?.id == .documents {
                    Button {
                        SurfaceOpener.open(.sources)
                    } label: { Label("Add your files", systemImage: "folder") }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        SurfaceOpener.open(.search)
                    } label: { Label("Search what was read", systemImage: "magnifyingglass") }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    // TT (Amendment A1) — "See the big picture": the topic
                    // tree's level-1 nodes, deterministically labelled
                    // (the anchor's display name where one anchors the
                    // subtree, else its corroborated winner terms).
                    if !bigPicture.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("See the big picture", systemImage: "square.grid.3x1.below.line.grid.1x2")
                                .font(.headline)
                            Text("The broad threads running through everything you added — each one groups several of the subjects below.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(bigPicture) { node in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(node.title).font(.callout.weight(.semibold))
                                    Spacer()
                                    Text("\(node.memberCount) connected")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("Big-picture thread: \(node.title), \(node.memberCount) connected people and things")
                            }
                        }
                        .padding(12)
                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                        Divider().padding(.vertical, 4)
                    }
                    ForEach(topics, id: \.communityID) { topic in
                        topicRow(topic)
                    }
                }
                .padding(14)
            }
            .scrollContentBackground(.hidden)
        }
    }

    private func topicRow(_ topic: TopicMatch) -> some View {
        Button {
            openedTopic = topic
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(topic.title)
                        .font(.title3.weight(.semibold))
                    Spacer()
                    Text("\(topic.memberCount) people and things")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Text(topic.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .cardSurface(cornerRadius: 12)
        }
        .buttonStyle(.plain)
    }

    /// AI-49: the topic's story is asked of the archive agent (as Ask outside a case does).
    private struct TopicReconstructionSheet: View {
        @Environment(AppState.self) private var appState
        let topic: TopicMatch
        let onClose: () -> Void
        @State private var chapters: [NarrativeChapter] = []
        @State private var finalAnswer: VerifiedAnswer?
        @State private var streaming = false

        /// AI-49 — the agent's answer (or the search results), as Ask shows it.
        private func storyAnswer(_ answer: VerifiedAnswer) -> some View {
            Text(answer.body).font(.body).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        var body: some View {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(topic.title).font(.title3.weight(.semibold))
                        Text("\(topic.memberCount) people and things").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if streaming { ProgressView().controlSize(.small) }
                    Button("Close", action: onClose).keyboardShortcut(.cancelAction)
                }
                .padding(14)
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        Text(topic.summary).font(.body).foregroundStyle(.secondary)
                        ForEach(chapters) { chapter in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(chapter.title).font(.headline)
                                if !chapter.prose.isEmpty {
                                    Text(chapter.prose).font(.body).textSelection(.enabled)
                                } else {
                                    Text("(\(chapter.eventIDs.count) events recorded.)")
                                        .font(.callout.italic())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.05))
                            .cornerRadius(8)
                        }
                        if let answer = finalAnswer { storyAnswer(answer) }
                        if let answer = finalAnswer, !answer.contradictions.isEmpty {
                            // AI split AI-49 — rule-made ones are labelled hints, never facts.
                            ForEach(answer.contradictions, id: \.description) { c in
                                Label((c.isAIVerified ? "" : AIFindingLabels.hint + ": ") + c.description, systemImage: "exclamationmark.triangle")
                                    .foregroundStyle(.orange)
                                    .font(.callout)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .task { await run() }
        }

        private func run() async {
            guard !streaming else { return }
            streaming = true
            defer { streaming = false }
            let q = "Tell me the story of \(topic.title)."
            // AI split AI-49 — the topic story is an archive question: the AI agent reads what the search finds (asked
            // once for this question); without AI, or on "Not now", the search results.
            finalAnswer = await appState.answerArchive(question: q)
        }
    }

    /// Plain-language reason, in the user's terms rather than the chain's.
    private static func emptyExplanation(_ d: TopicLayerDiagnosis?) -> String {
        guard let d, let missing = d.firstMissing else {
            // No diagnosis available is NOT "everything is fine" — it is
            // unknown, and saying so beats inventing a cause.
            return "Topics form on their own once your files have been read. "
                 + "Why this is empty could not be determined just now — the "
                 + "Data Health report in Settings explains the chain in full."
        }
        switch missing.outcome {
        case .absentExpected(let reason):   return reason.prefix(1).capitalized + reason.dropFirst() + "."
        case .absentUnexpected(let reason): return reason.prefix(1).capitalized + reason.dropFirst() + "."
        case .couldNotCheck:                return "Part of the check could not run, so the reason is unknown. See the Data Health report in Settings."
        case .present:                      return "Topics exist but none could be listed — see the Data Health report in Settings."
        }
    }

    private func reload() async {
        loading = true
        lastError = nil
        defer { loading = false }
        guard let retriever = appState.topicRetriever else {
            lastError = String(localized: "Subjects are not ready yet — they appear once your documents have been read. Reading progress shows how far it has got.", bundle: L10n.bundle)
            return
        }
        topics = await retriever.listTopics(limit: 200)
        bigPicture = await retriever.listBigPicture()
        // Diagnose ONLY on empty. On a populated library this query would be
        // work nobody asked for, and the answer would not be shown.
        if topics.isEmpty, let database = appState.database {
            emptyReason = await TopicLayerDiagnosis.run(database: database)
        } else {
            emptyReason = nil
        }
    }
}
