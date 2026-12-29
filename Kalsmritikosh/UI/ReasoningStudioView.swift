//
//  ReasoningStudioView.swift
//  Kalsmritikosh
//
//  The Reasoning Studio — a guided, start-to-finish root-cause investigation:
//  Frame the problem → Brainstorm causes → 5 Whys → Fishbone (Ishikawa) diagram
//  → Conclude → Report with a prepared-by / submit-to approval block and export
//  (Markdown, Copy, Print → Save as PDF). Deterministic throughout; an optional
//  Full-power AI only *suggests* causes and next "whys" that you curate.
//
//  Analyses persist on-device as JSON (no schema migration, nothing uploaded).
//

import SwiftUI
import UniformTypeIdentifiers
import os
#if os(macOS)
import AppKit
#endif

struct RCAMarkdownDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? ""
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

public struct ReasoningStudioView: View {
    @Environment(AppState.self) private var appState

    /// Final brief §3.1 — drafts live in the encrypted ledger, bound to their case.
    @State private var storage = StudioStorage(studio: "reasoning", legacyKey: "kalsmritikosh.rca.store")
    @State private var analyses: [RootCauseAnalysis] = []
    @State private var loaded = false
    @State private var activeID: UUID?
    @State private var stage: RootCauseAnalysis.Stage = .frame

    // transient input buffers
    @State private var ideaText = ""
    @State private var newFactor = ""
    @State private var newRecommendation = ""
    @State private var aiBusy = false
    @State private var aiNote: String?
    @State private var showExporter = false
    /// Review R2: the one rendering of the report being exported — its bytes go to the file and the record.
    @State private var exportPackage: StudioExportPackage?
    /// Case plan 2026-11-16 (REASON-13): the source versions the open analysis may cite (its case's scope), and for which.
    @State private var citationChoices: [(id: UUID, label: String)] = []
    @State private var citationChoicesFor: UUID?
    /// REASON-13 (audit 2026-12-08): the analysis an evidence request is being raised from, and what happened.
    @State private var requestingFor: RootCauseAnalysis?
    @State private var requestNote: String?

    public init() {}

    private var aiAvailable: Bool { appState.capabilities != nil }   // AI-42 (owner 2026-11-23): Full power no longer switches the AI off

    public var body: some View {
        Group {
            if let binding = activeBinding {
                studio(binding)
            } else {
                listScreen
            }
        }
        .onAppear(perform: load)
        .task(id: activeID) { await loadCitationChoices() }
        .sheet(item: $requestingFor) { rca in
            CaseMapTextSheet(title: "Request evidence", hint: "What is asked for (e.g. The shift log for 9 March)",
                             note: "Added to the case's evidence requests with this analysis's problem as its question. The app sends nothing; record when you send it.") { text in
                Task { await raiseRequest(rca, asking: text) }
            } close: { requestingFor = nil }
        }
        .studioStorageBanner(storage)
        .fileExporter(isPresented: $showExporter,
                      document: RCAMarkdownDocument(text: exportPackage?.text ?? ""),
                      contentType: .plainText,
                      defaultFilename: exportFilename) { result in
            // Recorded only after the file was written (final brief §3.1 / §4 artifact pipeline).
            if case .success(let url) = result, let pkg = exportPackage {
                storage.exported(pkg, format: "markdown", writtenTo: url, app: appState)
            }
            exportPackage = nil
        }
    }

    // MARK: - Persistence

    private func load() {
        guard !loaded else { return }
        loaded = true
        Task { analyses = await storage.load(RootCauseAnalysis.self, app: appState) }
    }
    private func persist() { storage.persist(analyses, app: appState) }

    private var activeBinding: Binding<RootCauseAnalysis>? {
        guard let id = activeID, let idx = analyses.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { analyses[idx] },
            set: { analyses[idx] = $0; analyses[idx].updatedAt = Date(); persist() }
        )
    }

    // MARK: - List screen

    private var listScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Reasoning Studio", systemImage: "brain.head.profile")
                        .font(.largeTitle.weight(.bold))
                    Text("Run a structured investigation from start to finish — brainstorm, 5 Whys, a fishbone cause-and-effect diagram, then a written conclusion and an approval-ready report you can submit. Everything stays on this Mac.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button { newAnalysis() } label: {
                        Label("New investigation", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .guidance(GuidanceTip("New investigation",
                                          what: "Starts a fresh root-cause analysis. You'll frame the problem, then work through brainstorm, 5 Whys, and a fishbone diagram to a conclusion and a submittable report."))
                    Button { loadSample() } label: {
                        Label("Load a worked example", systemImage: "wand.and.stars")
                    }
                    .guidance(GuidanceTip("Load a worked example",
                                          what: "Adds a fully worked sample investigation (an SIU claim-inconsistency case) so you can click straight through every stage and see the finished report."))
                }

                if analyses.isEmpty {
                    ContentUnavailableView("No investigations yet",
                                           systemImage: "brain.head.profile",
                                           description: Text("Create one to start reasoning through a case with brainstorming, 5 Whys and a fishbone diagram."))
                        .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                        ForEach(analyses.sorted { $0.updatedAt > $1.updatedAt }) { rca in
                            analysisCard(rca)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 940, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Reasoning Studio")
    }

    private func analysisCard(_ rca: RootCauseAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(rca.title.trimmed.isEmpty ? "Untitled" : rca.title)
                    .font(.headline).lineLimit(1)
                Spacer()
                statusChip(rca.approval.status)
            }
            Text(rca.problemStatement.trimmed.isEmpty ? "No problem statement yet." : rca.problemStatement)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: rca.completionFraction).tint(.green)
            HStack {
                Text("Updated \(rca.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2).foregroundStyle(.tertiary)
                Spacer()
                Button(role: .destructive) { delete(rca) } label: { Label("Remove", systemImage: "trash").labelStyle(.iconOnly) }
                    .help(StudioEraseButton.removeHelp)
                StudioEraseButton(storage: storage, id: rca.id) { delete(rca) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Delete this investigation")
                Button("Open") { activeID = rca.id; stage = firstIncompleteStage(rca) }
                    .buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func newAnalysis() {
        var rca = RootCauseAnalysis(title: "New investigation", now: Date())
        rca.approval.preparedBy = PlatformAccount.fullName
        StudioAudit.record(&rca.history, "Created")
        analyses.append(rca); persist()
        activeID = rca.id; stage = .frame
    }
    private func loadSample() {
        let rca = RootCauseAnalysis.sample(now: Date())
        analyses.append(rca); persist()
        activeID = rca.id; stage = .fishbone   // open where the visual payoff is
    }
    private func delete(_ rca: RootCauseAnalysis) {
        analyses.removeAll { $0.id == rca.id }; persist()
        if activeID == rca.id { activeID = nil }
    }
    private func firstIncompleteStage(_ rca: RootCauseAnalysis) -> RootCauseAnalysis.Stage {
        RootCauseAnalysis.Stage.allCases.first { !rca.isComplete($0) } ?? .report
    }

    // MARK: - Studio (an open analysis)

    private func studio(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(spacing: 0) {
            studioHeader(rca)
            Divider()
            stepperBar(rca.wrappedValue)
            Divider()
            ScrollView {
                stageContent(rca)
                    .padding(24)
                    .frame(maxWidth: 900, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .top)
            }
        }
    }

    private func studioHeader(_ rca: Binding<RootCauseAnalysis>) -> some View {
        HStack(spacing: 12) {
            Button { activeID = nil } label: { Label("All investigations", systemImage: "chevron.left").font(.caption) }
                .buttonStyle(.plain).foregroundStyle(.tint)
            TextField("Case / matter name", text: rca.title)
                .textFieldStyle(.plain).font(.headline).frame(maxWidth: 360)
            statusChip(rca.wrappedValue.approval.status)
            Spacer()
            Button { approveNow(rca.wrappedValue) } label: {
                Label(storage.approvedIDs.contains(rca.wrappedValue.id) ? "Approved" : "Approve", systemImage: storage.approvedIDs.contains(rca.wrappedValue.id) ? "checkmark.seal.fill" : "checkmark.seal")
            }.controlSize(.small)
            .help("Approve exactly this version. Reports carry a DRAFT banner until a current approval covers them; any change returns the draft to draft.")
            .task(id: rca.wrappedValue.id) { await storage.refreshApproval(rca.wrappedValue.id, app: appState) }
            Button { exportNow(rca.wrappedValue) } label: { Label("Export", systemImage: "square.and.arrow.up") }
                .controlSize(.small)
            #if os(macOS)
            Button { printNow(rca.wrappedValue) } label: { Label("Print", systemImage: "printer") }
                .controlSize(.small)
                .help("Print — or choose “Save as PDF” in the print dialog")
            #endif
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    private func stepperBar(_ rca: RootCauseAnalysis) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(RootCauseAnalysis.Stage.allCases.enumerated()), id: \.element) { idx, s in
                Button { stage = s } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle()
                                .fill(stage == s ? AnyShapeStyle(.tint) : (rca.isComplete(s) ? AnyShapeStyle(.green.opacity(0.9)) : AnyShapeStyle(.quaternary)))
                                .frame(width: 30, height: 30)
                            Image(systemName: rca.isComplete(s) && stage != s ? "checkmark" : s.systemImage)
                                .scaledFont(13, weight: .semibold, relativeTo: .body)
                                .foregroundStyle(stage == s || rca.isComplete(s) ? Color.white : Color.secondary)
                        }
                        Text(s.title).font(.caption2.weight(stage == s ? .bold : .regular))
                            .foregroundStyle(stage == s ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                if idx < RootCauseAnalysis.Stage.allCases.count - 1 {
                    Rectangle().fill(.quaternary).frame(height: 2).frame(maxWidth: 40)
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }

    @ViewBuilder
    private func stageContent(_ rca: Binding<RootCauseAnalysis>) -> some View {
        switch stage {
        case .frame:      frameStage(rca)
        case .brainstorm: brainstormStage(rca)
        case .fiveWhys:   fiveWhysStage(rca)
        case .fishbone:   fishboneStage(rca)
        case .conclude:   concludeStage(rca)
        case .report:     reportStage(rca)
        }
    }

    // MARK: Stage 1 — Frame

    private func frameStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader("Frame the problem",
                        "State the effect you're investigating in one clear sentence — the incident, the discrepancy, the outcome. Everything downstream hangs off this.")
            Text("Problem statement").font(.callout.weight(.semibold))
            TextEditor(text: rca.problemStatement)
                .font(.body).frame(minHeight: 120)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            Text("Tip: describe what happened, where, and how you know — not why yet. Example: “The claimant's stated injury date is inconsistent across three documents.”")
                .font(.caption).foregroundStyle(.secondary)
            nextButton(to: .brainstorm)
        }
    }

    // MARK: Stage 2 — Brainstorm

    private func brainstormStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader("Brainstorm possible causes",
                        "Get every plausible cause out of your head first — no filtering. You'll organise and test them next. Park anything you want to keep but set aside.")
            HStack(spacing: 8) {
                TextField("Add a possible cause and press Return", text: $ideaText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addIdea(rca) }
                Button { addIdea(rca) } label: { Label("Add", systemImage: "plus") }
                    .disabled(ideaText.trimmed.isEmpty)
                    .guidance(GuidanceTip("Add a cause",
                                          what: "Captures one brainstorm idea. Add freely — you organise and test them in the next steps.",
                                          enabledWhen: "Type a possible cause first."),
                              enabled: !ideaText.trimmed.isEmpty)
                if aiAvailable {
                    Button { Task { await aiSuggestCauses(rca) } } label: {
                        if aiBusy { ProgressView().controlSize(.small) }
                        else { Label("Suggest (AI)", systemImage: "sparkles") }
                    }
                    .disabled(aiBusy || rca.wrappedValue.problemStatement.trimmed.count < 4)
                    .help("On-device AI proposes candidate causes to consider — you keep or discard each. Nothing is uploaded.")
                }
            }
            if let aiNote { Text(aiNote).font(.caption).foregroundStyle(.secondary) }

            if rca.wrappedValue.brainstorm.isEmpty {
                Text("No ideas yet. Aim for quantity — 8–12 is a good start.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(rca.brainstorm) { $idea in
                ideaRow($idea, rca: rca)
            }
            nextButton(to: .fiveWhys)
        }
    }

    private func ideaRow(_ idea: Binding<RCAIdea>, rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
            Image(systemName: idea.wrappedValue.parked ? "moon.zzz" : "lightbulb")
                .foregroundStyle(idea.wrappedValue.parked ? Color.secondary : Color.yellow)
            TextField("Cause", text: idea.text).textFieldStyle(.plain)
                .strikethrough(idea.wrappedValue.parked)
            Menu {
                Button("None") { idea.wrappedValue.category = nil }
                ForEach(rca.wrappedValue.fishbone.map(\.name), id: \.self) { name in
                    Button(name) { idea.wrappedValue.category = name; sortIdeaIntoFishbone(idea.wrappedValue, rca: rca) }
                }
            } label: {
                Text(idea.wrappedValue.category ?? "Sort…").font(.caption)
            }
            .menuStyle(.borderlessButton).fixedSize()
            Button { idea.wrappedValue.parked.toggle() } label: {
                Image(systemName: idea.wrappedValue.parked ? "arrow.uturn.up" : "moon.zzz")
            }.buttonStyle(.plain).foregroundStyle(.secondary)
                .help(idea.wrappedValue.parked ? "Un-park" : "Park — keep but set aside")
                .accessibilityLabel(idea.wrappedValue.parked ? "Un-park idea" : "Park idea")
            Button { rca.wrappedValue.brainstorm.removeAll { $0.id == idea.wrappedValue.id } } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.secondary)
        }
        RCASupportEditor(citations: idea.citations, assumption: idea.assumption, choices: citationChoices)
            .padding(.leading, 26)
        }
        .padding(8)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: Stage 3 — 5 Whys

    private func fiveWhysStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader("Ask “why?” five times",
                        "Start from the problem and keep asking why the previous answer happened. Each answer becomes the next question. Three to five levels usually reaches a root cause you can act on.")
            if rca.wrappedValue.fiveWhys.isEmpty {
                Button { seedFirstWhy(rca) } label: { Label("Start the chain", systemImage: "arrow.down.right.circle") }
                    .buttonStyle(.borderedProminent)
            }
            ForEach(rca.fiveWhys) { $step in
                let i = rca.wrappedValue.fiveWhys.firstIndex { $0.id == step.id } ?? 0
                whyRow(index: i, step: $step, rca: rca)
            }
            if !rca.wrappedValue.fiveWhys.isEmpty {
                HStack {
                    Button { addWhy(rca) } label: { Label("Add another “why”", systemImage: "plus") }
                        .controlSize(.small)
                    if aiAvailable {
                        Button { Task { await aiSuggestWhy(rca) } } label: {
                            if aiBusy { ProgressView().controlSize(.small) }
                            else { Label("Suggest next (AI)", systemImage: "sparkles") }
                        }
                        .controlSize(.small)
                        .disabled(aiBusy)
                        .help("On-device AI proposes the next answer to test — you edit or discard it.")
                    }
                }
            }
            nextButton(to: .fishbone)
        }
    }

    private func whyRow(index i: Int, step: Binding<RCAWhyStep>, rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Why #\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(.tint)
                Spacer()
                Button { rca.wrappedValue.fiveWhys.removeAll { $0.id == step.wrappedValue.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            TextField("Question", text: step.question).textFieldStyle(.roundedBorder).font(.callout.weight(.medium))
            TextField("Because… (this becomes the next question)", text: step.answer, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(1...3)
            TextField("Your note on where this came from (optional; not a checked citation)", text: step.evidence)
                .textFieldStyle(.roundedBorder).font(.caption)
            RCASupportEditor(citations: step.citations, assumption: step.assumption, choices: citationChoices)
        }
        .padding(10)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .leading) {
            Rectangle().fill(.tint.opacity(0.5)).frame(width: 3)
        }
    }

    // MARK: Stage 4 — Fishbone

    private func fishboneStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader("Organise causes on a fishbone",
                        "Sort the plausible causes into the six arms of an Ishikawa diagram. Star the ones you judge probable. The diagram is your cause-and-effect picture of the case.")
            FishboneDiagram(effect: rca.wrappedValue.problemStatement,
                            categories: rca.wrappedValue.fishbone)
                .frame(height: 340)
                .frame(maxWidth: .infinity)
                .background(.quaternary.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            ForEach(rca.fishbone) { $cat in
                fishboneCategoryEditor($cat)
            }
            nextButton(to: .conclude)
        }
    }

    private func fishboneCategoryEditor(_ cat: Binding<RCAFishboneCategory>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(cat.wrappedValue.name, systemImage: "fish").font(.callout.weight(.semibold))
                Spacer()
                Button { cat.wrappedValue.causes.append(RCAFishboneCause(text: "")) } label: { Label("Add", systemImage: "plus").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.tint)
            }
            if cat.wrappedValue.causes.isEmpty {
                Text("No causes here yet — add one below.").font(.caption).foregroundStyle(.tertiary)
            }
            ForEach(cat.causes) { $cause in
                VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Button { cause.likely.toggle() } label: {
                        Image(systemName: cause.likely ? "star.fill" : "star")
                            .foregroundStyle(cause.likely ? Color.yellow : Color.secondary)
                    }.buttonStyle(.plain).help("Mark as a probable cause — your judgement; the report says so and shows what it rests on")
                    .accessibilityLabel(cause.likely ? "Unmark probable cause" : "Mark as probable cause")
                    TextField("Cause", text: $cause.text).textFieldStyle(.plain)
                    Button { cat.wrappedValue.causes.removeAll { $0.id == cause.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
                RCASupportEditor(citations: $cause.citations, assumption: $cause.assumption, choices: citationChoices)
                    .padding(.leading, 26)
                }
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: Stage 5 — Conclude

    private func concludeStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            stageHeader("Reach a conclusion",
                        "State the root cause your analysis supports, the factors that contributed, and what you recommend. Pull from the starred fishbone causes and the end of your 5 Whys.")

            if !starredCauses(rca.wrappedValue).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Probable causes you starred").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(starredCauses(rca.wrappedValue), id: \.self) { c in
                        Label(c, systemImage: "star.fill").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            Picker("Outcome", selection: rca.conclusion.outcome) {
                ForEach(RCAConclusionOutcome.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("rca.outcome")
            if rca.wrappedValue.conclusion.outcome == .inconclusive {
                Text("The report will say the analysis is inconclusive on the available evidence and name no established root cause. You may still note a leading candidate below.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(rca.wrappedValue.conclusion.outcome == .inconclusive ? "Leading candidate (optional, not established)" : "Root cause")
                .font(.callout.weight(.semibold))
            TextEditor(text: rca.conclusion.rootCause)
                .font(.body).frame(minHeight: 70)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))

            Text("What the conclusion rests on").font(.callout.weight(.semibold))
            Text(RCAReportRenderer.basisLine(rca.wrappedValue)).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            RCASupportEditor(citations: rca.conclusion.citations, assumption: .constant(""), choices: citationChoices, showsAssumption: false)
            // REASON-13 (audit 2026-12-08): ask for what the conclusion still lacks, as an evidence request of the case.
            if storage.caseOf[rca.wrappedValue.id] != nil {
                HStack {
                    Button("Request evidence…") { requestingFor = rca.wrappedValue }
                        .help("Adds an evidence request to this analysis's case, naming the problem as its question. The app sends nothing; record when you send it.")
                        .accessibilityHint("Adds an evidence request to this analysis's case. The app sends nothing.")
                        .accessibilityIdentifier("rca.requestEvidence")
                    if let requestNote { Text(requestNote).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }

            Text("Why it wasn't caught sooner — escape cause (optional)").font(.callout.weight(.semibold))
            TextEditor(text: rca.conclusion.escapeRootCause)
                .font(.body).frame(minHeight: 56)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            Text("The 8D “escape” cause: why existing checks didn't detect this earlier. Fixing it prevents recurrence, not just this instance.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            listEditor(title: "Contributing factors",
                       items: rca.conclusion.contributingFactors,
                       newText: $newFactor, placeholder: "Add a contributing factor")
            recommendationsEditor(rca)

            Text("Summary (for the reader)").font(.callout.weight(.semibold))
            TextEditor(text: rca.conclusion.summary)
                .font(.body).frame(minHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))

            nextButton(to: .report)
        }
    }

    /// Recommendations, each linked to the cause it addresses (8D cause→action).
    private func recommendationsEditor(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recommendations").font(.callout.weight(.semibold))
            Text("Tie each action to the cause it addresses — including the escape cause, so it prevents recurrence, not just this instance.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(rca.conclusion.recommendations) { $rec in
                HStack(spacing: 8) {
                    TextField("Action", text: $rec.text).textFieldStyle(.plain)
                    Picker("", selection: $rec.addresses) {
                        ForEach(RCACauseTarget.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.labelsHidden().fixedSize()
                    Button { rca.wrappedValue.conclusion.recommendations.removeAll { $0.id == rec.id } } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                TextField("Add a recommendation", text: $newRecommendation).textFieldStyle(.roundedBorder)
                    .onSubmit { addRecommendation(rca) }
                Button { addRecommendation(rca) } label: { Label("Add", systemImage: "plus").labelStyle(.iconOnly) }
                    .disabled(newRecommendation.trimmed.isEmpty)
            }
        }
        .padding(10).background(.quaternary.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
    }
    private func addRecommendation(_ rca: Binding<RootCauseAnalysis>) {
        let t = newRecommendation.trimmed; guard !t.isEmpty else { return }
        rca.wrappedValue.conclusion.recommendations.append(RCARecommendation(text: t)); newRecommendation = ""
    }

    private func listEditor(title: String, items: Binding<[String]>, newText: Binding<String>,
                            placeholder: String, numbered: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.callout.weight(.semibold))
            ForEach(Array(items.wrappedValue.enumerated()), id: \.offset) { idx, _ in
                HStack(spacing: 8) {
                    Image(systemName: numbered ? "\(min(idx + 1, 50)).circle" : "circle.fill")
                        .font(.caption2).foregroundStyle(.secondary)
                    TextField("", text: Binding(get: { items.wrappedValue[idx] },
                                                set: { var a = items.wrappedValue; a[idx] = $0; items.wrappedValue = a }))
                        .textFieldStyle(.plain)
                    Button { var a = items.wrappedValue; a.remove(at: idx); items.wrappedValue = a } label: { Label("Remove", systemImage: "xmark.circle").labelStyle(.iconOnly) }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                TextField(placeholder, text: newText).textFieldStyle(.roundedBorder)
                    .onSubmit { addToList(items, newText) }
                Button { addToList(items, newText) } label: { Label("Add", systemImage: "plus").labelStyle(.iconOnly) }
                    .disabled(newText.wrappedValue.trimmed.isEmpty)
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: Stage 6 — Report + approval

    private func reportStage(_ rca: Binding<RootCauseAnalysis>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            stageHeader("Report & approval",
                        "Fill the sign-off block, then submit for approval. Once approved, export or print (Save as PDF) and hand it to the recipient. The preview below is the exact document.")

            // Approval controls
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    field("Prepared by", rca.approval.preparedBy)
                    field("Submit to (recipient / authority)", rca.approval.submittedTo)
                }
                approvalActions(rca)
                if rca.wrappedValue.approval.status == .approved || rca.wrappedValue.approval.status == .returned {
                    HStack(spacing: 12) {
                        field("Decision by", rca.approval.approver)
                        field("Decision note", rca.approval.decisionNote)
                    }
                }
            }
            .padding(14)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))

            // Live document preview
            Text("Document preview").font(.callout.weight(.semibold))
            ScrollView {
                Text(RCAReportRenderer.markdown(rca.wrappedValue, generatedAt: Date()))
                    .font(.callout.monospaced()).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .frame(maxHeight: 380)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))

            HStack(spacing: 10) {
                Button { copyNow(rca.wrappedValue) } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button { exportNow(rca.wrappedValue) } label: { Label("Export Markdown", systemImage: "square.and.arrow.up") }
                #if os(macOS)
                Button { printNow(rca.wrappedValue) } label: { Label("Print / Save as PDF", systemImage: "printer") }
                #endif
            }
        }
    }

    private func approvalActions(_ rca: Binding<RootCauseAnalysis>) -> some View {
        HStack(spacing: 10) {
            statusChip(rca.wrappedValue.approval.status)
            Spacer()
            switch rca.wrappedValue.approval.status {
            case .draft, .returned:
                Button {
                    rca.wrappedValue.approval.status = .pendingApproval
                    rca.wrappedValue.approval.submittedAt = Date()
                } label: { Label("Submit for approval", systemImage: "paperplane") }
                .buttonStyle(.borderedProminent)
                .disabled(!rca.wrappedValue.isComplete(.conclude) || rca.wrappedValue.approval.submittedTo.trimmed.isEmpty)
                .guidance(GuidanceTip("Submit for approval",
                                      what: "Marks the report as pending the recipient's decision and stamps the time. You can still print or export it.",
                                      enabledWhen: "State a root cause (Conclude) and fill “Submit to” first."),
                          enabled: rca.wrappedValue.isComplete(.conclude) && !rca.wrappedValue.approval.submittedTo.trimmed.isEmpty)
            case .pendingApproval:
                Button {
                    rca.wrappedValue.approval.status = .returned
                    rca.wrappedValue.approval.decidedAt = Date()
                } label: { Label(String(localized: "rca.approval.return", defaultValue: "Return", bundle: L10n.bundle, comment: "Button: the approver sends the root-cause report back to its author undecided, for more work. Not \"go back\"."), systemImage: "arrow.uturn.left") }
                Button {
                    if rca.wrappedValue.approval.approver.trimmed.isEmpty { rca.wrappedValue.approval.approver = PlatformAccount.fullName }
                    rca.wrappedValue.approval.status = .approved
                    rca.wrappedValue.approval.decidedAt = Date()
                } label: { Label("Approve & sign", systemImage: "checkmark.seal.fill") }
                .buttonStyle(.borderedProminent)
            case .approved:
                Label("Approved — ready to submit", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                Button { rca.wrappedValue.approval.status = .draft } label: { Text("Reopen").font(.caption) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Small pieces

    private func stageHeader(_ title: String, _ blurb: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.weight(.bold))
            Text(blurb).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(label, text: text).textFieldStyle(.roundedBorder)
        }
    }

    private func nextButton(to next: RootCauseAnalysis.Stage) -> some View {
        HStack {
            Spacer()
            Button { stage = next } label: { Label("Next: \(next.title)", systemImage: "arrow.right") }
                .buttonStyle(.borderedProminent)
        }
        .padding(.top, 4)
    }

    private func statusChip(_ status: RCAApprovalStatus) -> some View {
        let tint: Color = switch status {
        case .draft: .secondary
        case .pendingApproval: .orange
        case .approved: .green
        case .returned: .red
        }
        return Text(status.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(tint.opacity(0.16), in: Capsule())
            .foregroundStyle(tint)
    }

    // MARK: - Mutations

    private func addIdea(_ rca: Binding<RootCauseAnalysis>) {
        let t = ideaText.trimmed; guard !t.isEmpty else { return }
        rca.wrappedValue.brainstorm.append(RCAIdea(text: t)); ideaText = ""
    }
    private func sortIdeaIntoFishbone(_ idea: RCAIdea, rca: Binding<RootCauseAnalysis>) {
        guard let cat = idea.category,
              let idx = rca.wrappedValue.fishbone.firstIndex(where: { $0.name == cat }) else { return }
        if !rca.wrappedValue.fishbone[idx].causes.contains(where: { $0.text == idea.text }) {
            rca.wrappedValue.fishbone[idx].causes.append(RCAFishboneCause(text: idea.text))
        }
    }
    private func seedFirstWhy(_ rca: Binding<RootCauseAnalysis>) {
        let p = rca.wrappedValue.problemStatement.trimmed
        rca.wrappedValue.fiveWhys = [RCAWhyStep(question: p.isEmpty ? "Why did this happen?" : "Why did this happen: \(p)?")]
    }
    private func addWhy(_ rca: Binding<RootCauseAnalysis>) {
        let last = rca.wrappedValue.fiveWhys.last?.answer.trimmed ?? ""
        let q = last.isEmpty ? "Why?" : "Why did that happen — \(last)?"
        rca.wrappedValue.fiveWhys.append(RCAWhyStep(question: q))
    }
    private func addToList(_ items: Binding<[String]>, _ newText: Binding<String>) {
        let t = newText.wrappedValue.trimmed; guard !t.isEmpty else { return }
        items.wrappedValue.append(t); newText.wrappedValue = ""
    }
    private func starredCauses(_ rca: RootCauseAnalysis) -> [String] {
        rca.fishbone.flatMap { $0.causes }.filter { $0.likely && !$0.text.trimmed.isEmpty }.map(\.text)
    }

    // MARK: - AI assist

    private func aiSuggestCauses(_ rca: Binding<RootCauseAnalysis>) async {
        guard let caps = appState.capabilities else { return }
        aiBusy = true; aiNote = nil
        let existing = rca.wrappedValue.brainstorm.map(\.text)
        let suggestions = await RootCauseAIAssist.suggestCauses(
            problem: rca.wrappedValue.problemStatement, existing: existing, capabilities: caps)
        aiBusy = false
        if suggestions.isEmpty { aiNote = String(localized: "No suggestions right now — add causes manually, or try again.", bundle: L10n.bundle); return }
        for s in suggestions { rca.wrappedValue.brainstorm.append(RCAIdea(text: s)) }
        aiNote = String(localized: "\(suggestions.count) AI suggestions added — review, edit or remove each.", bundle: L10n.bundle)
    }

    private func aiSuggestWhy(_ rca: Binding<RootCauseAnalysis>) async {
        guard let caps = appState.capabilities else { return }
        aiBusy = true
        let answers = rca.wrappedValue.fiveWhys.map(\.answer).filter { !$0.trimmed.isEmpty }
        let why = await RootCauseAIAssist.suggestNextWhy(
            problem: rca.wrappedValue.problemStatement, answersSoFar: answers, capabilities: caps)
        aiBusy = false
        guard let why else { return }
        let last = answers.last ?? ""
        rca.wrappedValue.fiveWhys.append(RCAWhyStep(question: last.isEmpty ? "Why?" : "Why did that happen — \(last)?", answer: why))
    }

    // MARK: - Report output

    /// Every deliverable that LEAVES the studio (copy/print/export) carries a
    /// signed seal — content hash, honest stage completion, signer key.
    private func sealed(_ rca: RootCauseAnalysis, approved: Bool = false) -> String {
        let stages = RootCauseAnalysis.Stage.allCases
        return StudioDeliverableSeal.sealedReport(
            studio: "Root-Cause Analysis", title: rca.title,
            report: (approved ? "" : StudioStorage.draftBanner) + RCAReportRenderer.markdown(rca, generatedAt: Date()),
            stagesComplete: stages.filter { rca.isComplete($0) }.count,
            stagesTotal: stages.count, at: Date())
    }

    // MARK: Export package (review R2) — rendered and sealed once; the same bytes are written and recorded

    private func exportNow(_ v: RootCauseAnalysis) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: exportAuthorisation(v), render: { sealed(v, approved: $0) }) else { return }
            exportPackage = pkg
            showExporter = true
        }
    }
    private func copyNow(_ v: RootCauseAnalysis) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: exportAuthorisation(v), render: { sealed(v, approved: $0) }) else { return }
            #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(pkg.text, forType: .string)
            #endif
            storage.exported(pkg, format: "clipboard", writtenTo: nil, app: appState)
        }
    }
    private func printNow(_ v: RootCauseAnalysis) {
        Task {
            guard let pkg = await storage.package(v, app: appState, authorise: exportAuthorisation(v), render: { sealed(v, approved: $0) }) else { return }
            #if os(macOS)
            // Recorded only when the print job completed — a cancelled dialog, or a build that cannot print, records nothing.
            if AppPrinting.run(text: pkg.text, jobTitle: "Root-Cause Analysis — \(v.title)").released { storage.exported(pkg, format: "print", writtenTo: nil, app: appState) }
            #endif
        }
    }
    /// Approve exactly this version (every stage complete, every source resolved, nothing waived).
    private func approveNow(_ v: RootCauseAnalysis) {
        Task {
            let gate = v.citationGate
            let why = await storage.approve(v, provenance: gate.provenance, values: gate.values, privileged: false, app: appState)
            storage.notice = why ?? "Approved — this exact version. Any change returns it to draft."
        }
    }
    /// Case plan 2026-11-16 (REPORT-11): every quoted citation is re-checked against its source in the case immediately
    /// before the report leaves (a source that left the case or no longer holds the words stops the export).
    private func exportAuthorisation(_ v: RootCauseAnalysis) -> StudioStorage.ExportAuthorisation {
        let gate = v.citationGate
        return StudioStorage.ExportAuthorisation(provenance: gate.provenance, values: gate.values, privileged: false)
    }

    /// REASON-13 — the request goes through the case's evidence request service (the one the map uses).
    private func raiseRequest(_ rca: RootCauseAnalysis, asking: String) async {
        requestingFor = nil
        guard let caseID = storage.caseOf[rca.id], let service = appState.investigationAnalysis else {
            requestNote = String(localized: "Not requested: this analysis has no case open in the app.", bundle: L10n.bundle)
            return
        }
        do {
            _ = try await StudioEvidenceRequest.raise(service, caseID: caseID, asking: asking, analysis: rca, actor: InvestigatorProfile.name)
            requestNote = String(localized: "Requested — it is listed in the case's evidence requests.", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.ui.error("Studio evidence request failed: \(error.localizedDescription, privacy: .public)")
            requestNote = String(localized: "Not requested: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// The exact source versions in the open analysis's case scope, labelled. An analysis with no case offers none.
    private func loadCitationChoices() async {
        guard let id = activeID else { citationChoices = []; citationChoicesFor = nil; return }
        guard citationChoicesFor != id else { return }
        citationChoicesFor = id
        guard let scope = storage.caseOf[id], let custody = appState.investigationCustody, let files = appState.caseFiles else {
            citationChoices = []
            return
        }
        do {
            let ids = try await custody.manifest(caseID: scope).map(\.sourceVersionID)
            let labels = try await files.file.sourceLabels(ids)
            citationChoices = ids.map { ($0, labels[$0] ?? "Source \($0.uuidString.prefix(8))") }
        } catch {
            KalsmritikoshLog.ui.error("RCA citation choices failed: \(error.localizedDescription, privacy: .public)")
            citationChoices = []
        }
    }

    private var activeReport: String {
        guard let b = activeBinding else { return "" }
        return sealed(b.wrappedValue)
    }
    private var exportFilename: String {
        let t = activeBinding?.wrappedValue.title ?? "investigation"
        return "root-cause-\(t.replacingOccurrences(of: " ", with: "-").lowercased())"
    }
}

// MARK: - Fishbone diagram (Ishikawa) — drawn, not a placeholder

struct FishboneDiagram: View {
    let effect: String
    let categories: [RCAFishboneCategory]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let spineY = h / 2
            let headX = w - 150
            ZStack {
                // Spine + arrowhead into the effect head
                Path { p in
                    p.move(to: CGPoint(x: 20, y: spineY))
                    p.addLine(to: CGPoint(x: headX, y: spineY))
                }
                .stroke(Color.secondary, lineWidth: 2)

                // Bones
                ForEach(Array(categories.enumerated()), id: \.element.id) { idx, cat in
                    boneView(idx: idx, cat: cat, w: headX, spineY: spineY, h: h)
                }

                // Effect head
                Text(effect.trimmed.isEmpty ? "The effect / problem" : effect)
                    .font(.caption.weight(.bold))
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .frame(width: 140)
                    .background(.tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.tint))
                    .position(x: headX + 74, y: spineY)
            }
        }
    }

    private func boneView(idx: Int, cat: RCAFishboneCategory, w: CGFloat, spineY: CGFloat, h: CGFloat) -> some View {
        let count = max(categories.count, 1)
        let usable = w - 60
        let step = usable / CGFloat((count + 1) / 2 + 1)
        let column = idx / 2
        let anchorX = 40 + step * CGFloat(column + 1)
        let up = idx % 2 == 0
        let tipY = up ? spineY - (h / 2 - 24) : spineY + (h / 2 - 24)
        let tipX = anchorX - 46
        let likely = cat.causes.filter { $0.likely && !$0.text.trimmed.isEmpty }.count
        return ZStack {
            Path { p in
                p.move(to: CGPoint(x: anchorX, y: spineY))
                p.addLine(to: CGPoint(x: tipX, y: tipY))
            }
            .stroke(Color.secondary.opacity(0.7), lineWidth: 1.5)

            VStack(spacing: 1) {
                Text(cat.name).font(.caption2.weight(.bold))
                if !cat.causes.isEmpty {
                    Text(verbatim: String(localized: "\(cat.causes.count) causes") + (likely > 0 ? " · \(likely)★" : ""))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(cat.causes.isEmpty ? AnyShapeStyle(.quaternary.opacity(0.4)) : AnyShapeStyle(.tint.opacity(0.14)),
                        in: RoundedRectangle(cornerRadius: 6))
            .position(x: tipX, y: up ? tipY - 8 : tipY + 8)
        }
    }
}

#if DEBUG
#Preview("Fishbone diagram") {
    FishboneDiagram(
        effect: "Claimant's injury date is inconsistent across documents",
        categories: [
            RCAFishboneCategory(name: "People", causes: [RCAFishboneCause(text: "Adjuster transcription error", likely: true)]),
            RCAFishboneCategory(name: "Process", causes: [RCAFishboneCause(text: "No intake verification step", likely: true),
                                                           RCAFishboneCause(text: "Manual re-keying")]),
            RCAFishboneCategory(name: "Policy & Management", causes: []),
            RCAFishboneCategory(name: "Equipment & Tools", causes: [RCAFishboneCause(text: "Legacy claim form")]),
            RCAFishboneCategory(name: "Information & Evidence", causes: [RCAFishboneCause(text: "Conflicting medical records", likely: true)]),
            RCAFishboneCategory(name: "Environment", causes: [])
        ])
    .platformFrame(width: 900, height: 360)
    .padding()
}

#Preview("Reasoning Studio") {
    ReasoningStudioView()
        .environment(AppState())
        .platformFrame(width: 1040, height: 760)

}
#endif
