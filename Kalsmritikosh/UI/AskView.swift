//
//  AskView.swift
//  Kalsmritikosh
//
//  Conversational Ask. Every prompt + answer is persisted via
//  ConversationsRepository so the user can scroll back, follow up, and
//  return to old threads. New conversations start automatically on
//  first launch and via the "New" button.
//

import SwiftUI
import os
import OSLog
import UniformTypeIdentifiers

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct AskView: View {
    @Environment(AppState.self) private var appState
    @State private var question: String = ""
    #if !os(macOS)
    /// iPhone/iPad: the paperclip opens the system's file picker.
    @State private var pickingAttachments = false
    #endif
    /// Minimum-touch: the input is focused on appear and after each send /
    /// new conversation, so the flow is simply type → Enter → answer with no
    /// click into the field first.
    @FocusState private var inputFocused: Bool
    @State private var asking = false
    @State private var conversationID: UUID?
    @State private var turns: [ConversationTurn] = []
    /// T11 — Verified answers indexed by their turn id so the bubble
    /// can render the quality strip directly (instead of folding it
    /// into a plain-text body line).
    @State private var verifiedAnswers: [UUID: VerifiedAnswer] = [:]
    /// A6 / A7 — the AI challenge or draft of an answer, shown in a sheet (never filed on its own).
    @State private var aiReview: AIAssist.Review?
    @State private var aiReviewMessage: String?
    /// GK — the general-knowledge blocks, keyed by the archive answer's turn.
    /// UI STATE ONLY, deliberately: never a persisted turn (the brain may read
    /// prior turns as context), never in the ledger, never exportable.
    @State private var generalKnowledgeBlocks: [UUID: String] = [:]
    /// §1.3 — the closest passage shown under a "not found" answer, keyed by
    /// the answer's turn. UI state only, like the GK block: never persisted,
    /// never evidence, never exported.
    @State private var nearestPassages: [UUID: NearestPassage] = [:]
    /// Unified path SEARCH-16 (owner 2026-11-22) — not tested yet: follow-up questions under each answer
    /// (UI state only; never persisted, never evidence).
    @State private var followUps: [UUID: [String]] = [:]
    /// Unified path AI-26 (owner 2026-11-22, round 2) — not tested yet. "Needs review" flags shown live under the answer
    /// (the independent second reading runs after the answer; its flag is polled for a few minutes).
    /// Owner decision 2026-11-30 — each turn's committed answer, for its live second-AI-check line.
    @State private var checkAnswerByTurn: [UUID: UUID] = [:]
    /// The recorded check line of each reopened turn (answer_checks), shown when no check of this launch is live for it.
    @State private var storedChecksByTurn: [UUID: AnswerCheck.Status] = [:]
    /// Love programme L5 — the answer being reported as wrong (nil: sheet closed).
    @State private var reportingWrong: AnswerWrongReport?
    @State private var reviewFlagsByTurn: [UUID: [AnswerReviewFlag]] = [:]
    /// Unified path SEARCH-17 (owner 2026-11-22) — not tested yet: the reference-shelf lane (UI state only,
    /// like the GK block — never persisted, never evidence) and the shelf sheet.
    @State private var shelfBlocks: [UUID: String] = [:]
    @State private var showShelf = false
    /// Phase H — currently-open investigation sheet. Holds the
    /// in-flight Investigation as the runner streams updates. nil
    /// when no sheet is showing.
    @State private var activeInvestigation: Investigation?
    /// Phase H — true while the planner+runner are working. Drives the
    /// spinner on the Investigate button.
    @State private var investigationInFlight: Bool = false
    /// Phase H — terminal failure message from the runner. Surfaced
    /// inside the sheet so the user knows why no answer appeared.
    @State private var investigationError: String?
    /// Conversation-history browser. Every Ask is persisted in SQLite
    /// (ConversationsRepository); this lets the user return to an old
    /// thread after starting a new one — they were never lost, just not
    /// previously reachable from the UI.
    @State private var showHistory = false
    @State private var pastConversations: [Conversation] = []
    /// ALCOA ALC-18 — retracted conversations of this scope (kept, listed apart).
    @State private var retractedConversations: [Conversation] = []
    /// Composer attachments — files picked via the paperclip. Each file is
    /// ingested into the ledger the moment it's picked (initialFast: custody +
    /// searchable text in seconds; deeper tiers arrive as background upgrades),
    /// so the very next question can already retrieve and cite it. Chips clear
    /// on send; the ingested knowledge is durable either way.
    @State private var attachments: [AskAttachment] = []
    /// §1.3 — the source sheet a citation chip (or a walk-step row) opens,
    /// positioned at the quoted passage.
    @State private var openSource: CitationOpenTarget?
    /// SRC-08 — a cited version that cannot be opened: its passage from the ledger, labelled.
    @State private var openedPassage: OpenedSource?

    /// Navigation merge (scope §3) — Ask inside the open case: questions are answered only from that case's
    /// documents (InvestigationAnswerService, the same path as a case's Ask job). nil: the whole library.
    let caseScope: AskCaseScope?
    /// Persona walk 2026-12-07 — the composer's example question follows the profession (presentation only).
    @AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var personaRaw = ""
    @Environment(\.personaOverride) private var personaOverride

    /// Gap review E01 — told the question being typed (the case's Ask sheet carries it to "Open in Search").
    let onDraftChange: ((String) -> Void)?

    public init(caseScope: AskCaseScope? = nil, onDraftChange: ((String) -> Void)? = nil) {
        self.caseScope = caseScope; self.onDraftChange = onDraftChange
    }

    public var body: some View {
        // The middle is ALWAYS a ScrollView (empty-state hero centered via
        // containerRelativeFrame, or the transcript), exactly like every other
        // surface that lays out correctly (Settings, Answers, …): a ScrollView
        // absorbs whatever height the macOS 26 NavigationSplitView proposes,
        // where a raw expanding stack inflates and pushes chrome off-window.
        // The composer is pinned to the VIEWPORT bottom with safeAreaInset —
        // the platform pattern for message bars — so it cannot be pushed out.
        ScrollViewReader { proxy in
            ScrollView {
                if turns.isEmpty {
                    placeholder
                        .frame(maxWidth: .infinity)
                        .containerRelativeFrame(.vertical, alignment: .center)
                } else {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(turns) { turn in
                            turnBubble(turn)
                                .id(turn.id)
                                .transition(.popIn)
                        }
                    }
                    .sheet(item: $reportingWrong) { report in
                        AnswerWrongSheet(report: report) { reportingWrong = nil }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(Theme.springSoft, value: turns.count)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AuroraBackdrop())
            .onChange(of: turns.count) { _, _ in
                if let last = turns.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        #if !os(macOS)
        .scrollDismissesKeyboard(.interactively)   // iPhone/iPad: a swipe down the answers puts the keyboard away
        #endif
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                header
                Divider().opacity(0.4)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if !attachments.isEmpty {
                    attachmentChips
                }
                input
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: caseScope?.caseID) { await loadOrCreateConversation() }
        .onChange(of: question) { _, new in onDraftChange?(new) }
        .onAppear {
            inputFocused = true
            // Seed from a Home persona "try asking" example, if any.
            if let seeded = appState.pendingAskQuestion, !seeded.isEmpty {
                question = seeded
                appState.pendingAskQuestion = nil
            }
        }
        // N-6 — a question sent from the menu bar while Ask is already open.
        .onChange(of: appState.pendingAskQuestion) { _, new in
            if let seeded = new, !seeded.isEmpty {
                question = seeded
                appState.pendingAskQuestion = nil
                inputFocused = true
            }
        }
        .sheet(isPresented: $showHistory) {
            ConversationHistorySheet(
                conversations: pastConversations,
                retracted: retractedConversations,
                currentID: conversationID,
                onOpen: { id in Task { await openConversation(id) } },
                onDelete: { id in Task { await deleteConversation(id) } },
                onClose: { showHistory = false }
            )
        }
        .sheet(item: $openedPassage) { opened in CitedPassageSheet(opened: opened) { openedPassage = nil } }
        .sheet(item: $openSource) { target in
            CitationSourceSheet(target: target) { openSource = nil }
        }
        .sheet(item: $activeInvestigation) { inv in
            InvestigationSheet(
                investigation: inv,
                inFlight: investigationInFlight,
                error: investigationError,
                onDismiss: { activeInvestigation = nil },
                onAcceptAsAnswer: { synthesis in
                    Task { await acceptInvestigationAsAnswer(synthesis) }
                }
            )
            .modifier(ConsentSheets(nested: true))   // the investigation asks its permission while this sheet is up
        }
    }

    /// Phase J.7 — bookmark the current question. Doesn't submit it;
    /// just persists for later via the Saved Queries tab.
    private func saveCurrentQuestion() async {
        guard let repo = appState.savedQueries else { return }
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let category = QueryCategoryClassifier().classify(question: q).rawValue
        let saved = SavedQuery(question: q, category: category)
        try? await repo.insert(saved)
    }

    private func startInvestigation() {
        guard let runner = appState.investigationRunner else { return }
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        investigationError = nil
        investigationInFlight = true
        // Seed the sheet with a skeleton investigation so it opens
        // immediately; the runner overwrites it as updates arrive.
        activeInvestigation = Investigation(question: q)
        Task {
            for await update in runner.investigate(question: q) {
                await MainActor.run {
                    apply(update: update)
                }
            }
            await MainActor.run {
                investigationInFlight = false
            }
        }
    }

    private func apply(update: InvestigationUpdate) {
        InvestigationProgress.apply(update, investigation: &activeInvestigation, inFlight: &investigationInFlight,
                                    error: &investigationError)
    }

    /// Insert the synthesis as an assistant turn so it lands in the
    /// regular chat history. Useful when the user wants to keep the
    /// investigation's conclusion as part of the conversation.
    private func acceptInvestigationAsAnswer(_ synthesis: String) async {
        guard let repo = appState.conversations,
              let convID = conversationID else {
            activeInvestigation = nil
            return
        }
        let qText = (activeInvestigation?.question ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSynthesis = synthesis.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qText.isEmpty, !trimmedSynthesis.isEmpty else {
            activeInvestigation = nil
            return
        }
        let userOrdinal = (try? await repo.nextOrdinal(for: convID)) ?? 0
        let userTurn = ConversationTurn(
            conversationID: convID,
            ordinal: userOrdinal,
            role: .user,
            body: qText
        )
        try? await repo.appendTurn(userTurn)

        let assistantOrdinal = (try? await repo.nextOrdinal(for: convID)) ?? userOrdinal + 1
        let assistantTurn = ConversationTurn(
            conversationID: convID,
            ordinal: assistantOrdinal,
            role: .assistant,
            body: trimmedSynthesis
        )
        try? await repo.appendTurn(assistantTurn)

        await MainActor.run {
            turns.append(userTurn)
            turns.append(assistantTurn)
            activeInvestigation = nil
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Ask")
                    .font(Theme.display(24, .bold))
                // UI review 2026-12-18 (M4): the empty state already says where answers come from; the header keeps the
                // required caution once, in secondary text (it was orange beside a line saying the opposite).
                Text(LegalNotice.askEntry)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            InfoPopoverButton(
                title: "How answers work",
                // Persona walk follow-up 2026-12-08: plain words (it spoke of the engine and of experts).
                message: "Ask in plain language. The app finds the parts of your documents that bear on the question, reads them, and writes an answer that names where each point comes from.",
                systemImage: "sparkles",
                bullets: [
                    "Every point comes from your documents",
                    "Where each point comes from is listed under the answer",
                    "Choose quicker or more thorough answers in Settings ▸ Answering & modes"
                ]
            )
            Spacer()
            Button {
                Task { await loadHistory(); showHistory = true }
            } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
            .buttonStyle(.pressable)
            .controlSize(.small)
            .help("Browse past conversations — every Ask is saved.")
            // Unified path SEARCH-17 (owner 2026-11-22) — not tested yet.
            Button {
                showShelf = true
            } label: {
                Label("Reference shelf", systemImage: "books.vertical")
            }
            .buttonStyle(.pressable)
            .controlSize(.small)
            .help("Reference documents (laws, rules, manuals) quoted in their own block — never counted as evidence.")
            .sheet(isPresented: $showShelf) { ReferenceShelfView { showShelf = false } }
            Button {
                Task { await startNewConversation() }
            } label: {
                Label("New", systemImage: "plus.bubble")
            }
            .buttonStyle(.pressable)
            .controlSize(.small)
        }
        .phoneIconOnlyLabels()   // iPhone: History, Reference shelf and New as icons (their words squeezed the note, 2026-12-28)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
    }

    private var placeholder: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.03)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                    .frame(width: 76, height: 76)
                Image(systemName: "sparkles")
                    .scaledFont(32, weight: .light, relativeTo: .largeTitle)
                    .foregroundStyle(Theme.brandGradient())
                    .symbolEffect(.pulse)
            }
            VStack(spacing: 10) {
                Text("What do you want to know?")
                    .font(Theme.display(30, .bold))
                    .multilineTextAlignment(.center)
                Text("Investigations Made Easy answers only from the documents you added — every statement shows the quote it comes from.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
                // GUI walk 2026-11-18: the chip said "Private · on-device" in Online mode too; it follows the mode.
                Label(ConnectivityMode.current == .online ? "Online · AI only for cases you allow" : "Private · on this Mac",
                      systemImage: ConnectivityMode.current == .online ? "cloud" : "lock.shield")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                    .padding(.top, 2)
            }
            // SHIP_DECISIONS / P8.3 — Ask opens BLANK: no suggestion grid, no
            // leading the witness. The user discovers their own questions; the
            // input box below is the only affordance.
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
    }

    private var isBlank: Bool { question.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The composer's hint: one of this profession's own questions ("Ask about this matter — for example: …").
    private var composerHint: String {
        _ = personaRaw
        let persona = personaOverride ?? caseScope.flatMap { WorkProfile.persona(forCase: $0.caseID, AppDefaults.store) } ?? PersonaEveryday.resolve()
        return PersonaEveryday.askPrompt(persona, inCase: caseScope != nil)
    }

    /// Modern assistant-style composer: a rounded, width-capped bar that grows with the text (1–6 lines),
    /// secondary glyph actions, and a filled circular send. Enter sends; Shift+Enter inserts a newline.
    private var input: some View {
        HStack(alignment: .bottom, spacing: 6) {
            #if !os(macOS)
            // iPhone/iPad: puts the keyboard away. In the composer — the keyboard bar's floating "Done" covered Send.
            if inputFocused {
                Button { inputFocused = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.title3)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .padding(.leading, 10).padding(.bottom, 10)
                .accessibilityLabel("Hide keyboard")
            }
            #endif
            // Persona walk 2026-12-07: the hint is one of the profession's own questions. Still no suggestion grid (P8.3):
            // nothing is asked until the person types.
            TextField(composerHint, text: $question, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body)
                .lineLimit(1...6)
                .padding(.leading, 16)
                .padding(.vertical, 11)
                .focused($inputFocused)
                .accessibilityIdentifier("ask.question")
                .onSubmit(submit)
                #if !os(macOS)
                // iPhone and iPad: a multi-line field turns Return into a new line — Return sends instead (as Enter on
                // the Mac), and the keyboard button beside the field puts it away.
                .submitLabel(.send)
                .onChange(of: question) { _, new in
                    if new.hasSuffix("\n") {
                        question = String(new.dropLast())
                        submit()
                    }
                }
                #endif
                // P2.7 — the person started typing: a question is seconds away,
                // so load the on-device model now (Apple's prewarm guidance).
                .onChange(of: question.isEmpty) { wasEmpty, isEmpty in
                    if wasEmpty, !isEmpty { AppState.prewarmOnDeviceModel() }
                }
            Button(action: attachFiles) {
                Image(systemName: "paperclip").scaledFont(15, relativeTo: .body).frame(width: 32, height: 32)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Attach files")
            #if !os(macOS)
            .fileImporter(isPresented: $pickingAttachments, allowedContentTypes: SourceType.attachableContentTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result, !urls.isEmpty { attach(urls, scoped: true) }
            }
            #endif
            .help("Attach files — they are added to your documents and can be searched and quoted in this and every later question.")
            .disabled(appState.ingest == nil)
            .guidance(GuidanceTip("Attach files",
                                  what: "Adds files to your archive so they become searchable, citable evidence for this and every future question. Nothing is uploaded.",
                                  enabledWhen: "Available once the archive has finished starting up."),
                      enabled: appState.ingest != nil)
            Button {
                Task { await saveCurrentQuestion() }
            } label: { Label("Bookmark", systemImage: "bookmark").labelStyle(.iconOnly).scaledFont(15, relativeTo: .body).frame(width: 32, height: 32) }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Save this question for later (visible in the Saved surface).")
            .disabled(appState.savedQueries == nil || isBlank)
            .guidance(GuidanceTip("Save question",
                                  what: "Bookmarks this question so you can return to it from the Saved surface.",
                                  enabledWhen: "Type a question first."),
                      enabled: appState.savedQueries != nil && !isBlank)
            Button {
                startInvestigation()
            } label: {
                if investigationInFlight {
                    ProgressView().controlSize(.small).frame(width: 32, height: 32)
                } else {
                    Image(systemName: "magnifyingglass.circle").scaledFont(15, relativeTo: .body).frame(width: 32, height: 32)
                }
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Investigate question")
            .help("Decompose this question into focused sub-questions and synthesize an answer.")
            .disabled(appState.investigationRunner == nil || investigationInFlight || isBlank)
            .guidance(GuidanceTip("Investigate",
                                  what: "Breaks a big question into focused sub-questions, answers each from your evidence, and synthesizes a cited result. Slower than Ask, but deeper.",
                                  enabledWhen: "Type a question, and wait for any running investigation to finish."),
                      enabled: appState.investigationRunner != nil && !investigationInFlight && !isBlank)
            Button(action: submit) {
                ZStack {
                    Circle().fill(isBlank ? AnyShapeStyle(Color.secondary.opacity(0.25)) : AnyShapeStyle(Theme.brandGradient()))
                        .frame(width: 32, height: 32)
                    if asking {
                        ProgressView().controlSize(.small).tint(.white)
                    } else {
                        Image(systemName: "arrow.up").scaledFont(14, weight: .bold, relativeTo: .body)
                            .foregroundStyle(isBlank ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
                    }
                }
            }
            .buttonStyle(.pressable)
            .keyboardShortcut(.return, modifiers: [])
            .disabled(asking || isBlank)
            .accessibilityLabel("Send question")
            .guidance(GuidanceTip("Send",
                                  what: "Answers your question from your on-device evidence, with citations, a confidence read, and any conflicts. Press Return to send.",
                                  enabledWhen: "Type a question first."),
                      enabled: !asking && !isBlank)
            .animation(Theme.springFast, value: asking)
            .padding(.trailing, 6)
            .padding(.bottom, 4)
        }
        .padding(.vertical, 1)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.brand.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
        .frame(maxWidth: 820)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)   // clean pinned-bar backing over scroll content
    }

    // MARK: - Attachments

    /// One row of removable chips above the composer, one per picked file,
    /// each showing its live ingest state. Removing a chip only clears the
    /// chip — content already ingested stays in the archive (durable ledger).
    private var attachmentChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { att in
                    HStack(spacing: 6) {
                        switch att.state {
                        case .ingesting:
                            ProgressView().controlSize(.mini)
                        case .ready:
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .imageScale(.small)
                        case .failed:
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .imageScale(.small)
                        }
                        Text(att.url.lastPathComponent)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 180)
                        Button {
                            attachments.removeAll { $0.id == att.id }
                        } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                                .foregroundStyle(.secondary)
                                .imageScale(.small) }
                        .buttonStyle(.borderless)
                        .help(att.state == .ready
                              ? "Remove from this question — the file stays in your documents."
                              : "Dismiss chip.")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Theme.brand.opacity(0.15), lineWidth: 1))
                    .help(att.state.helpText)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }

    /// Paperclip action: pick files, then ingest each one immediately with
    /// the fast intent (custody + searchable text now; structure/vectors as
    /// background upgrades) so the next question can already cite them. This
    /// is the evidence-gated equivalent of a chat "attach": nothing rides
    /// along with a single message — attached content joins the archive.
    private func attachFiles() {
        #if !os(macOS)
        guard PurchaseCenter.shared.allowPaidAction("attach documents", importing: true) else { return }   // N4
        pickingAttachments = true   // the system's file picker (Files, iCloud Drive…), handled on the paperclip button
        #endif
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        // Only offer the formats the app can actually read end to end.
        panel.allowedContentTypes = SourceType.attachableContentTypes
        panel.prompt = "Attach"
        panel.message = String(localized: "Attach a document, spreadsheet, email, image, recording or video — it is added to your private documents and can be quoted.", bundle: L10n.bundle)
        guard PurchaseCenter.shared.allowPaidAction("attach documents", importing: true) else { return }   // N4
        guard panel.runModal() == .OK else { return }
        attach(panel.urls, scoped: false)
        #endif
    }

    /// Reads each attached file now (custody + searchable text; structure and vectors follow in the background) — the
    /// Mac's panel and the iPhone/iPad file picker both end here. `scoped`: picked in Files (iOS), read under its access.
    private func attach(_ urls: [URL], scoped: Bool) {
        for url in urls {
            let attachment = AskAttachment(url: url, state: .ingesting)
            attachments.append(attachment)
            Task {
                // iPhone/iPad: a file picked in Files is read under its scoped access, released when done.
                let accessing = scoped && url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    guard let ingest = appState.ingest else {
                        throw CocoaError(.featureUnsupported)
                    }
                    _ = try await ingest.ingest(fileAt: url, intent: .initialFast)
                    await MainActor.run {
                        if let idx = attachments.firstIndex(where: { $0.id == attachment.id }) {
                            attachments[idx].state = .ready
                        }
                    }
                } catch {
                    KalsmritikoshLog.ui.error("Ask attach ingest failed for \(url.lastPathComponent, privacy: .private): \(error.localizedDescription, privacy: .public)")
                    await MainActor.run {
                        if let idx = attachments.firstIndex(where: { $0.id == attachment.id }) {
                            attachments[idx].state = .failed
                        }
                    }
                }
            }
        }
    }

    // MARK: - Turn bubbles

    @ViewBuilder
    private func turnBubble(_ turn: ConversationTurn) -> some View {
        switch turn.role {
        case .user:
            HStack {
                Spacer(minLength: 60)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(turn.body)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 11)
                        .background(Theme.bubbleGradient, in: .rect(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.brand.opacity(0.28), radius: 8, y: 3)
                        .frame(maxWidth: 520, alignment: .trailing)
                        .textSelection(.enabled)
                    Text(turn.createdAt.formatted(date: .omitted, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 4)
                }
            }
        case .assistant:
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(.tint)
                            .imageScale(.small)
                        Text(turn.createdAt.formatted(date: .omitted, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if !turn.body.isEmpty {
                            Button {
                                // User evaluation 2026-11-02, M2: the copy kept markdown ("**Effective Date:**") and
                                // named no source file. It is now plain text ending with the sources by name.
                                let ids = Array(Set((verifiedAnswers[turn.id]?.citations ?? []).map(\.objectID)))
                                let body = turn.body
                                Task { @MainActor in
                                    let names = ids.isEmpty ? [:] : ((try? await appState.objects?.sourceFilenames(for: Set(ids))) ?? [:])
                                    let text = AnswerCopyText.make(body: body, sourceNames: ids.compactMap { names[$0] })
                                    NSPasteboard.general.clearContents()
                                    switch ProtectedExport.prepare(text) {
                                    case .success(let safe): NSPasteboard.general.setString(safe, forType: .string)
                                    case .failure(let refusal): refusal.present()
                                    }
                                }
                            } label: { Label("Copy", systemImage: "doc.on.doc").labelStyle(.iconOnly)
                                    .imageScale(.small) }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .help("Copy this answer")
                            .accessibilityIdentifier("ask.answer.copy")
                            // M2: saving an answer was only a right-click "receipt" in JSON; a plain save is here.
                            Button {
                                saveAnswerText(for: turn)
                            } label: { Label("Save", systemImage: "square.and.arrow.down").labelStyle(.iconOnly)
                                    .imageScale(.small) }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .help("Save this answer, with its sources, as a text file")
                            .accessibilityIdentifier("ask.answer.save")
                        }
                    }
                    // U-1 — ANSWER/EVIDENCE SEPARATION. The Answer section
                    // (sentence · badge · one-line trust note) renders first
                    // and cannot be touched by anything that fails below it;
                    // the Evidence section (About/footers, quality strip)
                    // follows with its own complete/partial/failed state.
                    // The split is byte-preserving — same composer output,
                    // two sections. HISTORY bodies keep their markdown
                    // headings via assistantBody.
                    let sections = AnswerPresentation.split(
                        body: turn.body, answer: verifiedAnswers[turn.id])
                    Group {
                        if turn.body.isEmpty {
                            // Streaming/verifying — show the animated
                            // thinking indicator until the first token
                            // or the verified answer lands.
                            HStack(spacing: 8) {
                                ThinkingIndicator()
                                Text("Reconstructing from your archive…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .cardSurface(cornerRadius: 16)
                        } else {
                            VStack(alignment: .leading, spacing: 6) {
                                assistantBody(sections.answer.text)
                                    .textSelection(.enabled)
                                if let badge = sections.answer.badge {
                                    AnswerBadgeChip(badge: badge)
                                }
                                if let note = sections.answer.trustNote {
                                    Text(note)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .cardSurface(cornerRadius: 16)
                        }
                    }
                    if let verified = verifiedAnswers[turn.id] {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Evidence", systemImage: "doc.text.magnifyingglass")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            switch sections.evidence.state {
                            case .complete:
                                EmptyView()
                            case .partial(let reason):
                                Label(reason, systemImage: "exclamationmark.circle")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            case .failed(let reason):
                                Label(reason, systemImage: "xmark.octagon")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            if !sections.evidence.text.isEmpty {
                                assistantBody(sections.evidence.text)
                                    .textSelection(.enabled)
                            }
                            CitationChips(citations: verified.citations) { citation in
                                revealSource(objectID: citation.objectID, quote: citation.snippet)
                            }
                            QualityStrip(
                                answer: verified,
                                onEvidenceTap: { objectID in
                                    let quote = verified.citations.first(where: { $0.objectID == objectID })?.snippet
                                    revealSource(objectID: objectID, quote: quote)
                                }
                            )
                            AnswerTrustPanel(answer: verified, caseID: caseScope?.caseID) { objectID, quote in
                                revealSource(objectID: objectID, quote: quote)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        // UI run i, I-1: `.accessibilityElement(children: .contain)` + `.accessibilityLabel` on this
                        // container (which holds the AppKit-backed horizontal chip row) sent SwiftUI's label
                        // resolver into unbounded recursion the moment any assistive client read a chip —
                        // four crashes. The heading is a real (visually hidden) element instead.
                        .accessibilityIdentifier("ask.evidence")
                    }
                    // §1.3 — closest match on a not-found answer: explicitly
                    // NOT an answer, openable at the passage.
                    if let near = nearestPassages[turn.id] {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Not an answer \u{2014} the closest passage in your documents", systemImage: "scope")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("\u{201C}\(near.quote)\u{201D}")
                                .font(.callout)
                                .textSelection(.enabled)
                            HStack(spacing: 8) {
                                Button {
                                    revealSource(objectID: near.objectID, quote: near.quote)
                                } label: {
                                    Label("Open at this passage", systemImage: "doc.text.magnifyingglass")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                Text("Shares: \(near.sharedTerms.joined(separator: ", "))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3])))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .accessibilityIdentifier("ask.closestPassage")
                    }
                    // Owner decision 2026-11-30 — the second AI check, live while it runs in the background, then what it found.
                    // A reopened answer shows the recorded line (the check of this launch, if one is live, comes first).
                    if let answerID = checkAnswerByTurn[turn.id] ?? turn.answerLedgerID, let check = AnswerCheckCenter.shared.status(answerID: answerID) {
                        AnswerCheckLine(status: check)
                    } else if let stored = storedChecksByTurn[turn.id] {
                        AnswerCheckLine(status: stored)
                    }
                    // Love programme L5 (owner 2026-12-07): "This answer is wrong" — kept on this Mac, exportable by the person.
                    if let answerID = checkAnswerByTurn[turn.id] ?? turn.answerLedgerID {
                        Button {
                            reportingWrong = AnswerWrongReport(answerID: answerID, question: questionBefore(turn), answer: turn.body)
                        } label: { Label("This answer is wrong…", systemImage: "hand.thumbsdown") }
                        .buttonStyle(.borderless).controlSize(.small)
                        .help("Tell us what is wrong with this answer. It is kept on this Mac; you can export your reports from Settings ▸ Help & feedback.")
                        .padding(.horizontal, 10)
                        .accessibilityIdentifier("ask.answerWrong")
                    }
                    // Unified path AI-26 (owner 2026-11-22, round 2) — not tested yet. Needs review, live in Ask.
                    if let flags = reviewFlagsByTurn[turn.id], !flags.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Needs review — a second, separate reading of the same evidence differs", systemImage: "exclamationmark.bubble")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                            ForEach(Array(flags.enumerated()), id: \.offset) { _, flag in
                                Text(flag.detail).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .accessibilityIdentifier("ask.needsReview")
                    }
                    // Unified path SEARCH-16 (owner 2026-11-22) — not tested yet. Tap a suggestion to ask it.
                    if let suggestions = followUps[turn.id], !suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("You could ask next", systemImage: "questionmark.bubble")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(suggestions, id: \.self) { s in
                                Button {
                                    question = s
                                    submit()
                                } label: {
                                    Text(s).font(.callout).multilineTextAlignment(.leading)
                                }
                                .buttonStyle(.borderless)
                                .disabled(asking)
                                .help("Ask this question. It is only a suggestion drawn from the documents this answer cites.")
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .accessibilityIdentifier("ask.followUps")
                    }
                    // Unified path SEARCH-17 (owner 2026-11-22) — not tested yet. Lane 2: the reference shelf,
                    // labelled, quoted, separate from the archive answer above and from general knowledge below.
                    if let shelf = shelfBlocks[turn.id] {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Your reference shelf", systemImage: "books.vertical")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.indigo)
                            Text(shelf)
                                .font(.callout)
                                .textSelection(.enabled)
                        }
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.indigo.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5])))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .accessibilityIdentifier("ask.referenceShelf")
                    }
                    // GK — the SECOND LANE: banner-marked, visually separate,
                    // below the archive lane's receipt. Never shares a block
                    // with grounded text; never persisted; never exported.
                    if let gk = generalKnowledgeBlocks[turn.id] {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Not from your documents", systemImage: "globe")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                            Text(gk)
                                .font(.callout)
                                .textSelection(.enabled)
                        }
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.orange.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5])))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("General knowledge, not from your documents: \(gk)")
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .sheet(item: Binding(get: { aiReview.map { AIReviewItem(review: $0) } }, set: { if $0 == nil { aiReview = nil } })) { item in
                    AIReviewSheet(review: item.review) { aiReview = nil }
                }
                .alert("Online AI", isPresented: Binding(get: { aiReviewMessage != nil }, set: { if !$0 { aiReviewMessage = nil } })) {
                    Button("OK", role: .cancel) { aiReviewMessage = nil }
                } message: { Text(aiReviewMessage ?? "") }
                .contextMenu {
                    if verifiedAnswers[turn.id] != nil {
                        Button {
                            saveAnswerText(for: turn)
                        } label: {
                            Label("Save answer as text…", systemImage: "square.and.arrow.down")
                        }
                        .accessibilityIdentifier("ask.answer.menu.saveText")
                        Button {
                            exportAnswerReceipt(for: turn)
                        } label: {
                            Label("Export verifiable receipt (for checking later)…", systemImage: "checkmark.seal")
                        }
                        .accessibilityIdentifier("ask.answer.menu.receipt")
                        // W3-2 — hand the answer to DEVONthink with links back to each passage (the Mac app; iOS has no
                        // way to hand a file to it here).
                        #if os(macOS)
                        if ProductModuleFlags.isEnabled(.sendToDevonthink), let verified = verifiedAnswers[turn.id] {
                            Button {
                                let idx = turns.firstIndex(where: { $0.id == turn.id })
                                let q = (idx.flatMap { $0 > 0 ? turns[$0 - 1].body : nil }) ?? ""
                                Task { @MainActor in
                                    let outcome = await appState.sendToDevonthink(question: q, answer: verified)
                                    appState.deepLinkMessage = outcome == .sentToDevonthink ? nil : outcome.message
                                }
                            } label: {
                                Label("Send to DEVONthink", systemImage: "square.and.arrow.up.on.square")
                            }
                            .accessibilityIdentifier("ask.answer.menu.devonthink")
                        }
                        #endif
                        // A6 / A7 — Online AI reviews of this answer from its own passages.
                        if let verified = verifiedAnswers[turn.id], OnlineSettings.cloudAllowed {
                            let idx = turns.firstIndex(where: { $0.id == turn.id })
                            let q = (idx.flatMap { $0 > 0 ? turns[$0 - 1].body : nil }) ?? ""
                            Button {
                                runAIReview(verified, question: q, draft: false)
                            } label: {
                                Label("Challenge this answer with AI…", systemImage: "exclamationmark.bubble")
                            }
                            .accessibilityIdentifier("ask.answer.menu.challengeAI")
                            Button {
                                runAIReview(verified, question: q, draft: true)
                            } label: {
                                Label("Draft a report paragraph with AI…", systemImage: "doc.text")
                            }
                            .accessibilityIdentifier("ask.answer.menu.draftAI")
                        }
                        // I-1 — a bundle anyone can verify without this app.
                        if ProductModuleFlags.isEnabled(.proofBundles) {
                            Button {
                                exportProofBundle(for: turn)
                            } label: {
                                Label("Export proof bundle…", systemImage: "seal")
                            }
                            .accessibilityIdentifier("ask.answer.menu.proofBundle")
                        }
                    }
                }
                Spacer(minLength: 60)
            }
        }
    }

    /// I-1 — export a signed proof bundle (bundle.json + offline verify.html) into a chosen folder.
    private func exportProofBundle(for turn: ConversationTurn) {
        guard let answer = verifiedAnswers[turn.id] else { return }
        let idx = turns.firstIndex(where: { $0.id == turn.id })
        let question = (idx.flatMap { $0 > 0 ? turns[$0 - 1].body : nil }) ?? ""
        Task { @MainActor in
            let ids = Set(answer.citations.map(\.objectID))
            let names = (try? await appState.objects?.sourceFilenames(for: ids)) ?? [:]
            let hashes = (try? await appState.objects?.sourceHashes(for: ids)) ?? [:]
            let bundle = ProofBundle.build(question: question, answer: answer.answerText ?? answer.body,
                                           citations: answer.citations.map { ($0.objectID, $0.snippet) },
                                           filenames: names, hashes: hashes)
            guard let signed = bundle.signed() else {
                KalsmritikoshLog.ui.error("Proof bundle: no signing key available")
                return
            }
            // Re-review 2026-11-02: a signed proof bundle holding a protected identity is refused, never altered.
            let content = ([question, answer.answerText ?? answer.body] + answer.citations.map(\.snippet) + Array(names.values)).joined(separator: "\n")
            if case .failure(let refusal) = ProtectedExport.prepare(content, refuseIfPresent: true) { refusal.present(); return }
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "Save proof bundle here"
            guard panel.runModal() == .OK, let parent = panel.url else { return }
            let safe = String(question.prefix(40)).replacingOccurrences(of: "/", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Deep dive batch 4: checked again at write against the register read now (a signed bundle is refused, never altered).
            if case .failure(let refusal) = await ProtectedExport.recheck(content, refuseIfPresent: true, names: { try await appState.protectedNamesNow() }) {
                KalsmritikoshLog.ui.error("Proof bundle refused at write")
                refusal.present(); return
            }
            do {
                let dir = try signed.write(into: parent, folderName: "Proof — \(safe.isEmpty ? "answer" : safe)")
                // ALCOA ALC-04 — the bundle carries quotes (a derived copy) of each cited document: `exported` in their custody.
                if let db = appState.database {
                    await CustodyRepository.recordForVersions(db, objects: Array(ids), kind: .exported, actor: InvestigatorProfile.name,
                                                              detail: "proof bundle exported; sha256 \(ProofBundle.sha256Hex(signed.answer).prefix(16))")
                }
                #if os(macOS)
                NSWorkspace.shared.activateFileViewerSelecting([dir])   // iPhone and iPad stay in the app (no jump to Files)
                #endif
            } catch {
                KalsmritikoshLog.ui.error("Proof bundle write failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Save the answer as plain text with its question and its sources by file name (user evaluation
    /// 2026-11-02, M2), through the same protected-export gate as Copy.
    private func saveAnswerText(for turn: ConversationTurn) {
        let idx = turns.firstIndex(where: { $0.id == turn.id })
        let question = (idx.flatMap { $0 > 0 ? turns[$0 - 1].body : nil }) ?? ""
        let ids = Array(Set((verifiedAnswers[turn.id]?.citations ?? []).map(\.objectID)))
        let body = turn.body
        Task { @MainActor in
            let names = ids.isEmpty ? [:] : ((try? await appState.objects?.sourceFilenames(for: Set(ids))) ?? [:])
            let answer = AnswerCopyText.make(body: body, sourceNames: ids.compactMap { names[$0] })
            let text = (question.isEmpty ? "" : "Question: \(question)\n\n") + answer + "\n"
            let safeText: String
            switch ProtectedExport.prepare(text) {
            case .success(let s): safeText = s
            case .failure(let refusal): refusal.present(); return
            }
            let panel = NSSavePanel.makeForSaving()
            panel.allowedContentTypes = [.plainText]
            let safe = String(question.prefix(40)).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            panel.nameFieldStringValue = "Answer — \(safe.isEmpty ? "untitled" : safe).txt"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return }
            // Deep dive batch 4: checked again at write — a source protected while the panel was open still stops the file.
            if case .failure(let refusal) = await ProtectedExport.writeRechecked(safeText, to: url, refuseIfPresent: false,
                                                                                names: { try await appState.protectedNamesNow() }) {
                KalsmritikoshLog.ui.error("Answer save refused at write")
                refusal.present()
            }
        }
    }

    /// Export a tamper-evident receipt for this answer: the answer text plus each
    /// supporting citation's verbatim snippet + source, chained so any later edit
    /// breaks the seal. Re-checkable offline in Verify Receipt.
    private func exportAnswerReceipt(for turn: ConversationTurn) {
        guard let answer = verifiedAnswers[turn.id] else { return }
        let idx = turns.firstIndex(where: { $0.id == turn.id })
        let question = (idx.flatMap { $0 > 0 ? turns[$0 - 1].body : nil }) ?? ""
        Task {
            let ids = Set(answer.citations.map(\.objectID))
            let names = (try? await appState.objects?.sourceFilenames(for: ids)) ?? [:]
            let hashes = (try? await appState.objects?.sourceHashes(for: ids)) ?? [:]
            var drafts: [ReceiptDraft] = [
                ReceiptDraft(
                    claim: question.isEmpty ? "Answer" : "Answer to: \(question)",
                    source: "Investigations Made Easy (on this Mac; every statement checked against its quote)",
                    passage: answer.answerText ?? answer.body
                )
            ]
            for (i, c) in answer.citations.enumerated() {
                var fn = names[c.objectID] ?? "source \(c.objectID.uuidString.prefix(8))"
                if let h = hashes[c.objectID] { fn += " [sha256:\(h)]" }
                drafts.append(ReceiptDraft(claim: "Supporting evidence \(i + 1)", source: fn, passage: c.snippet))
            }
            let sealed = VerifiableReceipt.seal(
                title: question.isEmpty ? "Answer receipt" : "Answer: \(question)", drafts: drafts
            )
            let json = ReceiptSigner.exportJSON(sealed)
            await MainActor.run {
                saveReceipt(json, suggestedName: question)
                TrustedTimestamps.stampReceiptIfEnabled(appState.database, seal: sealed.seal)   // ALCOA ALC-12 (off by default)
            }
        }
    }

    @MainActor
    private func saveReceipt(_ raw: String, suggestedName: String) {
        Task { @MainActor in
        // Re-review 2026-11-02: a sealed receipt is never altered after sealing (that breaks verification and
        // its passage hashes would confirm a guessed name) — one holding a protected identity is refused.
        let json = raw
        if case .failure(let refusal) = ProtectedExport.prepare(raw, refuseIfPresent: true) { refusal.present(); return }
        let panel = NSSavePanel.makeForSaving()
        if let jsonType = UTType(filenameExtension: "json") { panel.allowedContentTypes = [jsonType] }
        let safe = String(suggestedName.prefix(40))
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "Verifiable receipt — \(safe.isEmpty ? "answer" : safe).json"
        panel.message = String(localized: "A sealed record of this answer and its passages. Open it later in Verify Receipt to check nothing was changed. To keep a readable copy, use Save answer as text.", bundle: L10n.bundle)
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Deep dive batch 4: checked again at write (a sealed receipt is refused, never altered).
        if case .failure(let refusal) = await ProtectedExport.writeRechecked(json, to: url, refuseIfPresent: true,
                                                                            names: { try await appState.protectedNamesNow() }) {
            KalsmritikoshLog.ui.error("Answer receipt refused at write")
            refusal.present()
        }
        }
    }

    /// HISTORY follow-on — render an assistant body as markdown when
    /// possible. The narrative composer's folded body carries `##
    /// chapter headings` and bolded contradiction lines; plain Text()
    /// would show the literal `##`. We parse with options that allow
    /// inline + block formatting; failure falls back to plain text.
    @ViewBuilder
    private func assistantBody(_ raw: String) -> some View {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attributed = try? AttributedString(markdown: raw, options: options) {
            Text(attributed)
        } else {
            Text(raw)
        }
    }

    // MARK: - Walk-step clickthrough

    /// §1.3 — open a cited source IN THE APP at the quoted passage (the
    /// SourceViewer finds and highlights `quote`; Reveal in Finder stays one
    /// click away in its corner menu). Non-fatal when the KO has no
    /// underlying file row (rare; should only happen mid-ingest).
    private func revealSource(objectID: UUID, quote: String?) {
        // SRC-01/SRC-08 — the cited version, or the cited passage labelled with why it cannot open.
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: objectID, quote: quote) {
            case .viewer(let target): openSource = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }

    // MARK: - Lifecycle

    private func loadOrCreateConversation() async {
        guard let repo = appState.conversations else { return }
        // LS24 — the most recent conversation of THIS scope only (this case's, or the library's), or a new
        // one bound to it: Ask in case B never shows case A's or the library's questions.
        do {
            let (conv, existing) = try await repo.resumeOrCreate(caseID: caseScope?.caseID)
            let stored = await appState.answerLedger?.storedCheckLines(for: existing) ?? [:]
            await MainActor.run {
                self.conversationID = conv.id
                self.turns = existing
                self.storedChecksByTurn = stored
                self.verifiedAnswers = [:]
                self.nearestPassages = [:]
                self.generalKnowledgeBlocks = [:]
            }
        } catch {
            KalsmritikoshLog.ui.error("Failed to open the Ask conversation: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Conversation history

    /// Load the list of past conversations for the history sheet.
    private func loadHistory() async {
        guard let repo = appState.conversations else { return }
        let convs = (try? await repo.recent(limit: 200, caseID: caseScope?.caseID)) ?? []
        let gone = (try? await repo.retracted(limit: 200, caseID: caseScope?.caseID)) ?? []
        await MainActor.run { self.pastConversations = convs; self.retractedConversations = gone }
    }

    /// Open a past conversation: hydrate its turns into the transcript.
    private func openConversation(_ id: UUID) async {
        guard let repo = appState.conversations else { return }
        let existing = (try? await repo.turns(for: id)) ?? []
        // G2/Stage-3 — restore the durable evidence for each assistant turn
        // that carries a ledger link: citations, verification status and the
        // receipt come back from the answer ledger, not from rendered prose.
        // Turns without a link (legacy, or persistence failed) stay in the
        // honest "evidence not linked" state (body text only).
        var restored: [UUID: VerifiedAnswer] = [:]
        let stored = await appState.answerLedger?.storedCheckLines(for: existing) ?? [:]
        if let ledger = appState.answerLedger {
            for turn in existing where turn.role == .assistant {
                if let aid = turn.answerLedgerID,
                   let verified = try? await ledger.reconstructVerifiedAnswer(answerID: aid) {
                    restored[turn.id] = verified
                }
            }
        }
        await MainActor.run {
            self.conversationID = id
            self.turns = existing
            self.verifiedAnswers = restored
            self.storedChecksByTurn = stored
            self.showHistory = false
            self.inputFocused = true
        }
    }

    /// ALCOA ALC-18 — retract a conversation: hidden from the list, kept on this Mac (only an erasure removes it).
    /// If it's the one on screen, start a fresh thread.
    private func deleteConversation(_ id: UUID) async {
        guard let repo = appState.conversations else { return }
        do { try await repo.retract(id, by: InvestigatorProfile.name) } catch {
            KalsmritikoshLog.ui.error("Conversation not retracted: \(error.localizedDescription, privacy: .private)")
        }
        await loadHistory()
        if id == conversationID { await startNewConversation() }
    }

    private func startNewConversation() async {
        guard let repo = appState.conversations else { return }
        do {
            let conv = try await repo.create(caseID: caseScope?.caseID)
            await MainActor.run {
                self.conversationID = conv.id
                self.turns = []
                self.storedChecksByTurn = [:]
                self.inputFocused = true
            }
        } catch {
            KalsmritikoshLog.ui.error("Failed to start conversation: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Submit

    private func submit() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking else { return }
        // §11 — asking the archive is analysis, a paid action. Decided before anything is written (N4: it
        // used to run after the question was saved, and a refusal left Ask stuck "asking").
        // Pay as you go (2026-11-15): pack credits alone open asking when the answer goes through the relay.
        guard PurchaseCenter.shared.allowPaidAction("ask questions", aiAsk: true) else { return }
        asking = true
        question = ""
        // Chips are transient composer UI; the attached files are already
        // (being) ingested durably, so the question below can cite them.
        attachments.removeAll()

        Task {
            guard let repo = appState.conversations, let convID = conversationID else {
                await MainActor.run { asking = false }
                return
            }

            // 1) Persist + append the user turn.
            let userOrdinal = (try? await repo.nextOrdinal(for: convID)) ?? 0
            let userTurn = ConversationTurn(
                conversationID: convID,
                ordinal: userOrdinal,
                role: .user,
                body: q
            )
            try? await repo.appendTurn(userTurn)
            await MainActor.run { self.turns.append(userTurn) }

            // 2) Placeholder assistant turn that we mutate in place as
            //    stream chunks arrive. SwiftUI re-renders the bubble
            //    each time `turns[index].body` grows.
            let assistantOrdinal = (try? await repo.nextOrdinal(for: convID)) ?? userOrdinal + 1
            let placeholder = ConversationTurn(
                conversationID: convID,
                ordinal: assistantOrdinal,
                role: .assistant,
                body: ""
            )
            await MainActor.run { self.turns.append(placeholder) }
            let placeholderID = placeholder.id

            // Query-driven priority ingest. The moment the user hits
            // send, extract nouns from the question and front-load any
            // filename-matching files in watched roots. Fire-and-forget
            // so the brain's answer call runs in parallel — the user
            // sees something immediately, and the next time they ask the
            // boosted files are already in the canonical store.
            Task { await appState.boostIngestForQuestion(q) }

            // 3) The full brain answer is the ONLY LLM path (spec P1.3).
            //    The previous ungrounded streaming preview — which fed the raw
            //    user question straight to the model, unbudgeted and uncited —
            //    is removed. Ask consumes only the budgeted, evidence-grounded
            //    brain answer, so nothing ungrounded ever reaches the user.
            // OPS-003D — production screen scope (not DEBUG-only testUnrestricted).
            // Global Q&A: no workspace restriction, full sensitivity ceiling, privilege hidden.
            let answer: VerifiedAnswer
            if let caseScope {
                // In a case: the case's own answering path (its source scope, its AI permission, its
                // offline search results) — nothing outside the case can enter the answer.
                answer = await appState.answerInCase(caseScope, question: q)
            } else {
                // AI split AI-47 (owner 2026-11-23): the archive Ask runs on the agent loop (ArchiveAgent) — the AI searches
                // and reads the archive, every send cleared, previewed and recorded; with no AI set up, "Set up AI" and the
                // search results as a list. Candidate review UB1: the list names the missing setup step, and the prompt
                // above the window offers the one action that fixes it. (The rule pipeline only with
                // RetiredPaths.ruleAnswerComposers switched back on.)
                answer = await appState.answerArchive(question: q)
            }

            // Speed PERF-36 torrent (owner 2026-11-23) — not tested yet: the cited documents go first in the drains.
            await appState.notePriorityAnswer(answer)
            // 4) Replace the bubble body with the verified, cited answer.
            let assistantBody = renderAnswer(answer)
            let finalTurn = ConversationTurn(
                id: placeholderID,
                conversationID: convID,
                ordinal: assistantOrdinal,
                role: .assistant,
                body: assistantBody,
                createdAt: placeholder.createdAt
            )
            try? await repo.appendTurn(finalTurn)
            await MainActor.run {
                if let idx = self.turns.firstIndex(where: { $0.id == placeholderID }) {
                    self.turns[idx] = finalTurn
                }
                self.verifiedAnswers[placeholderID] = answer
                self.asking = false
            }

            // Ledger-AI v28 — persist the answer against a fresh corpus
            // snapshot (closed-corpus contract). Best-effort.
            // G2/Stage-3 — bind this turn to its durable answer so reopening
            // the conversation restores citations/status/receipt from the
            // ledger instead of losing them.
            // LS24 — an answer made in a case is stamped with the case (origin_scope_id), so erasing the case
            // removes it even when it was refused or cites only shared documents.
            let recordedAnswerID = await appState.recordAnswer(question: q, answer: answer, originScopeID: caseScope?.caseID)
            if let ledgerAnswerID = recordedAnswerID {
                try? await repo.linkAnswer(turnID: placeholderID, answerLedgerID: ledgerAnswerID)
            }

            // Unified path AI-26 (owner 2026-11-22, round 2) — not tested yet. Watch for the second reading's flag.
            if let flagID = answer.ledgerAnswerID ?? recordedAnswerID, let ledger = appState.answerLedger {
                let turnID = placeholderID
                checkAnswerByTurn[turnID] = flagID
                Task(priority: .utility) {
                    for wait in [3, 10, 30, 60, 120] {
                        try? await Task.sleep(for: .seconds(wait))
                        if Task.isCancelled { return }
                        let flags: [AnswerReviewFlag]
                        do { flags = try await ledger.reviewFlags(answerID: flagID) } catch {
                            KalsmritikoshLog.ui.error("Ask: review flags not read: \(error.localizedDescription, privacy: .public)")
                            return
                        }
                        if !flags.isEmpty {
                            await MainActor.run { self.reviewFlagsByTurn[turnID] = flags }
                            return
                        }
                    }
                }
            }

            // Unified path SEARCH-16 (owner 2026-11-22) — not tested yet: follow-up suggestions, no model call.
            let suggestions = await appState.followUpSuggestions(question: q, answer: answer, caseID: caseScope?.caseID)
            if !suggestions.isEmpty {
                await MainActor.run { self.followUps[placeholderID] = suggestions }
            }

            // §1.3 — closest match: after a genuine not-found (never a
            // conversational brush-off, never an out-of-scope question), show
            // the single passage sharing the most question terms, if any.
            // Both extra lanes read beyond the case (the whole archive's text; general knowledge), so a
            // question asked in a case gets neither (AskCaseScope.extraLanesAllowed).
            let notFound = answer.answerState == .notFound
                || GeneralKnowledgeLane.eligible(refused: answer.refused, refusalReason: answer.refusalReason)
            if AskCaseScope.extraLanesAllowed(caseScope), notFound,
               !RetiredPaths.isOn(.ruleQuestionInterpretation) || QuestionShapeRouter.route(q).shape != .outOfScope,   // AI-47
               let chunksRepo = appState.chunks {
                let hits = (try? await chunksRepo.searchFTS(q, limit: 12)) ?? []
                if let near = NearestPassageFinder.pick(
                    question: q, candidates: hits.map { ($0.objectID, $0.text) }) {
                    await MainActor.run { self.nearestPassages[placeholderID] = near }
                }
            }

            // GK — the second lane: only AFTER the archive lane finished and
            // REFUSED, only when the setting is on. One model call, zero
            // retrieval; FM unavailable → the honest note. The block is UI
            // state keyed to this turn — nothing here is persisted, recorded,
            // cited, or exportable.
            // Unified path SEARCH-17 (owner 2026-11-22) — not tested yet. Lane 2, the reference shelf: when
            // the archive found nothing, or the question asks what a rule/term means. Outside a case only
            // (a case reads its own documents). General knowledge (lane 3) runs only when the shelf had nothing.
            var shelfAnswered = false
            if AskCaseScope.extraLanesAllowed(caseScope),
               ReferenceShelfLane.shouldSearch(question: q, archiveFoundNothing: notFound),
               let block = await appState.referenceShelfBlock(question: q) {
                shelfAnswered = true
                await MainActor.run { self.shelfBlocks[placeholderID] = block }
            }
            if !shelfAnswered, AskCaseScope.extraLanesAllowed(caseScope), FeatureFlags.generalKnowledgeLaneValue(),
               GeneralKnowledgeLane.eligible(refused: answer.refused, refusalReason: answer.refusalReason) {
                if let caps = appState.capabilities {
                    let gkText = await GeneralKnowledgeLane.answer(question: q, capabilities: caps)
                    await MainActor.run {
                        self.generalKnowledgeBlocks[placeholderID] = gkText.map(GeneralKnowledgeLane.render)
                            ?? GeneralKnowledgeLane.unavailableNote
                    }
                }
            }

            if userOrdinal == 0 {
                let head = String(q.prefix(60))
                try? await repo.updateTitle(head, for: convID)
            }
        }
    }

    private func renderAnswer(_ answer: VerifiedAnswer) -> String {
        var lines: [String] = []
        if answer.refused {
            lines.append("Investigations Made Easy can't ground an answer to that yet.")
            if let reason = answer.refusalReason { lines.append("Reason: \(reason)") }
        } else {
            lines.append(answer.body)
        }
        // A1.3 / RC-8 — ONE confidence presentation: the word, and honest
        // source grammar (never "citation(s)", never a percent beside a word).
        let sources = Set(answer.citations.map(\.objectID)).count
        lines.append("")
        let confidence = QualityStrip.confidenceWord(answer.confidence)
        if sources > 0 {
            lines.append(String(localized: "Confidence: \(confidence) · sources: \(sources)", bundle: L10n.bundle))
        } else {
            lines.append(String(localized: "Confidence: \(confidence)", bundle: L10n.bundle))
        }
        // W-5.5 — the ADAPTIVE DISCLAIMER: a model-free answer says so.
        // Signal: the reasoning trace recorded zero model calls, or the
        // deterministic composer stamped its no-model receipt in the body.
        let modelFree = (answer.reasoningTrace.map { $0.llmPurposes.isEmpty } ?? false)
            || answer.body.contains("no model was consulted")
        if modelFree, !answer.refused {
            lines.append("Answered from your records — no AI involved. Verify against the cited sources.")
        }
        if !answer.contradictions.isEmpty {
            lines.append("⚠ Contradictions:")
            for c in answer.contradictions {
                // AI split AI-49 — a rule-made conflict is labelled a hint.
                lines.append("  - " + (c.isAIVerified ? "" : AIFindingLabels.hint + ": ") + c.description)
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Answer badge chip (U-1)

/// The badge from the semantics table, rendered as a small chip in the
/// Answer section. Labels come from `AnswerBadge.label` verbatim — this
/// view never re-words them.
private struct AnswerBadgeChip: View {
    let badge: AnswerBadge

    private var style: (Color, String) {
        switch badge {
        case .supported:          return (.green, "checkmark.seal.fill")
        case .partiallySupported: return (.yellow, "circle.lefthalf.filled")
        case .unverified:         return (.purple, "eye.trianglebadge.exclamationmark")
        case .notFound:           return (.secondary, "questionmark.circle")
        case .twinVerified:       return (.green, "checkmark.shield")
        case .aiReadingDiffered:  return (.orange, "arrow.triangle.branch")
        case .unconfirmed:        return (.purple, "exclamationmark.magnifyingglass")
        }
    }

    var body: some View {
        let (color, icon) = style
        HStack(spacing: 5) {
            Image(systemName: icon)
                .imageScale(.small)
            Text(badge.label)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
        .accessibilityLabel("Answer status: \(badge.label)")
    }
}

// MARK: - Suggestion card

/// Polished starter-prompt card: colored icon chip, material surface,
/// hover lift + accent ring. Extracted so each card owns its hover
/// state (a ForEach can't hold per-row @State cleanly).
// MARK: - Conversation history sheet

/// Browses past Ask conversations (persisted in SQLite). Tapping a row
/// reopens that thread; Retract hides it and keeps it (ALCOA ALC-18 — only an erasure removes a transcript).
private struct ConversationHistorySheet: View {
    let conversations: [Conversation]
    let retracted: [Conversation]
    let currentID: UUID?
    let onOpen: (UUID) -> Void
    let onDelete: (UUID) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(.tint)
                Text("Past conversations")
                    .font(.headline)
                Spacer()
                Button("Done", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            Text("Every question you ask is saved on this Mac. Reopen a thread to keep going where you left off. Retract hides a conversation and keeps it; only erasing its case (or a person or everything) removes it.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !retracted.isEmpty { retractedList }
            Divider()
            if conversations.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .scaledFont(32, weight: .light, relativeTo: .largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No past conversations yet — ask a question and it is kept here.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(conversations) { conv in
                            row(conv)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(20)
        .platformFrame(width: 480, height: 540)
    }

    private var retractedList: some View {
        DisclosureGroup("Retracted (kept): \(retracted.count)") {
            ForEach(retracted) { conv in
                Text(Self.retractedLine(conv)).font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.caption)
    }

    static func retractedLine(_ conv: Conversation) -> String {
        let title = conv.title?.isEmpty == false ? (conv.title ?? "") : "Untitled conversation"
        let when = conv.retractedAt.map { ExportDateStyle.stamp($0) } ?? "time not recorded"
        return "\(title) — retracted \(when)" + (conv.retractedBy.map { " by \($0)" } ?? "")
    }

    private func row(_ conv: Conversation) -> some View {
        let isCurrent = conv.id == currentID
        return HStack(spacing: 10) {
            Image(systemName: isCurrent ? "bubble.left.fill" : "bubble.left")
                .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            VStack(alignment: .leading, spacing: 2) {
                Text((conv.title?.isEmpty == false ? conv.title! : "Untitled conversation"))
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(conv.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if isCurrent {
                Text("Open")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            Button {
                onDelete(conv.id)
            } label: { Label("Retract", systemImage: "eye.slash").labelStyle(.iconOnly).foregroundStyle(.secondary) }
            .buttonStyle(.borderless)
            .help("Retract this conversation (hidden here and kept; only an erasure removes it)")
        }
        .padding(10)
        .background(
            isCurrent ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .contentShape(Rectangle())
        .onTapGesture { onOpen(conv.id) }
        // L8: the row opens from VoiceOver and the keyboard too (its Retract button stays its own control).
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open conversation") { onOpen(conv.id) }
    }
}

// MARK: - Phase H Investigation sheet

/// Sheet that renders an in-flight (or finished) Investigation.
/// Shows: original question, per-step sub-question rows (each
/// rendering the verified answer body once it arrives), and a final
/// synthesis block when ready. Accepts an "Add to chat" button that
/// posts the synthesis back into the AskView conversation.
private struct InvestigationSheet: View {
    let investigation: Investigation
    let inFlight: Bool
    let error: String?
    let onDismiss: () -> Void
    let onAcceptAsAnswer: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass.circle")
                    .foregroundStyle(.tint)
                Text("Investigation")
                    .font(.headline)
                Spacer()
                if InvestigationProgress.phase(of: investigation, inFlight: inFlight, error: error).isWorking {
                    ProgressView().controlSize(.small)
                }
                Button("Close", action: onDismiss)
                    .keyboardShortcut(.cancelAction)
            }
            Text(investigation.question)
                .font(.title3.weight(.medium))
                .textSelection(.enabled)
            if let error {
                VStack(alignment: .leading, spacing: 6) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(InvestigationProgress.nextStepAfterFailure)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .background(Color.orange.opacity(0.08))
                .cornerRadius(8)
                .accessibilityIdentifier("ask.investigation.failure")
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    // GUI walk 2026-12-09 (3): spins only while planning — never under a failure.
                    if InvestigationProgress.phase(of: investigation, inFlight: inFlight, error: error) == .planning {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Planning sub-questions…")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(Array(investigation.steps.enumerated()), id: \.element.id) { idx, step in
                        stepRow(idx: idx + 1, step: step)
                    }
                    if let synthesis = investigation.synthesis, !synthesis.isEmpty {
                        synthesisBlock(synthesis)
                    } else if !investigation.steps.isEmpty
                        && investigation.steps.allSatisfy({ $0.answer != nil })
                        && inFlight {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Synthesizing final answer…")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(.vertical, 4)
            }
            .frame(minHeight: 320, maxHeight: 520)
        }
        .padding(20)
        .platformFrame(width: 640)
    }

    @ViewBuilder
    private func stepRow(idx: Int, step: InvestigationStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(idx).")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.tint)
                Text(step.question)
                    .font(.callout.weight(.medium))
                    .textSelection(.enabled)
                Spacer()
                if step.answer == nil {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            if let answer = step.answer {
                Text(answer.answerText ?? answer.body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(.leading, 18)
                let pct = Int(answer.confidence.value * 100)
                Text("Confidence \(pct)% · citations: \(answer.citations.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 18)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func synthesisBlock(_ synthesis: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundStyle(.tint)
                Text("Synthesis")
                    .font(.headline)
                Spacer()
                Button {
                    onAcceptAsAnswer(synthesis)
                } label: {
                    Label("Add to chat", systemImage: "plus.bubble")
                }
            }
            Text(synthesis)
                .font(.body)
                .textSelection(.enabled)
                .padding(10)
                .background(.tint.opacity(0.08), in: .rect(cornerRadius: 8))
        }
        .padding(.top, 6)
    }
}

/// One composer attachment and its live ingest state. Value type held in
/// view state only — the durable record is the ingested KnowledgeObject.
private struct AskAttachment: Identifiable {
    enum State: Equatable {
        case ingesting
        case ready
        case failed

        var helpText: String {
            switch self {
            case .ingesting: return "Reading — becoming searchable…"
            case .ready:     return "Read — searchable and citable in your archive."
            case .failed:    return "Could not be read — see Sources for details."
            }
        }
    }

    let id = UUID()
    let url: URL
    var state: State
}

#if DEBUG
#Preview("Ask — empty state") {
    AskView()
        .environment(AppState())
        .platformFrame(width: 940, height: 660)
}
#endif




// MARK: - A6 / A7 — AI review of an answer

private struct AIReviewItem: Identifiable {
    let id = UUID()
    let review: AIAssist.Review
}

extension AskView {
    fileprivate func runAIReview(_ verified: VerifiedAnswer, question: String, draft: Bool) {
        Task { @MainActor in
            do { aiReview = try await appState.reviewAnswerWithAI(verified, question: question, draft: draft) }
            catch is CancellationError {}
            catch { aiReviewMessage = error.localizedDescription }
        }
    }
}

/// Shows an AI challenge or draft with what it rests on and the citation check. Copy only — it is never
/// saved as a finding or into a report by itself.
struct AIReviewSheet: View {
    let review: AIAssist.Review
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(review.kind, systemImage: "sparkles").font(.title3.bold())
            if review.isFullyCited {
                Label("Every point cites a passage that was sent.", systemImage: "checkmark.seal").font(.caption).foregroundStyle(.green)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    if !review.unknownCitations.isEmpty {
                        Text("Cites passages that were never sent: \(review.unknownCitations.joined(separator: ", ")) — treat those points as unsupported.")
                    }
                    if !review.uncitedSentences.isEmpty {
                        Text("\(review.uncitedSentences.count) sentences cite no passage — treat them as unsupported.")
                    }
                }
                .font(.caption).foregroundStyle(.orange)
            }
            ScrollView {
                Text(review.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                Divider().padding(.vertical, 6)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(review.passages, id: \.label) { p in
                        Text("[\(p.label)] \(p.source)").font(.caption.weight(.semibold))
                        Text(p.text.prefix(600)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minHeight: 320)
            HStack {
                Text("Written by an AI from the passages listed. Not a finding; check it before using any of it.").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("Copy") {
                    // The same protected-identity gate as every copy and export (candidate re-review P-B1).
                    switch ProtectedExport.prepare(review.text) {
                    case .success(let safe): NSPasteboard.general.clearContents(); NSPasteboard.general.setString(safe, forType: .string)
                    case .failure(let refusal): refusal.present()
                    }
                }
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16).platformFrame(width: 680)
    }
}

/// The text "Copy this answer" puts on the clipboard: the answer without markdown marks, then the
/// sources it cites by file name (user evaluation 2026-11-02, M2).
nonisolated enum AnswerCopyText {
    static func make(body: String, sourceNames: [String]) -> String {
        var lines = body.components(separatedBy: "\n").map { line -> String in
            var l = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            if let r = l.range(of: #"^#{1,6}\s+"#, options: .regularExpression) { l.removeSubrange(r) }
            return l
        }
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        let names = Array(NSOrderedSet(array: sourceNames).compactMap { $0 as? String }).sorted()
        if !names.isEmpty {
            lines.append("")
            lines.append(names.count == 1 ? "Source: \(names[0])" : "Sources:")
            if names.count > 1 { lines += names.map { "• \($0)" } }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Ask inside a case (navigation merge, scope §3)

/// The case a question is asked in: its id, its workspace (the access scope) and its title (for the label).
public nonisolated struct AskCaseScope: Equatable, Sendable {
    public let caseID: UUID
    public let workspaceID: UUID
    public let title: String

    public init(caseID: UUID, workspaceID: UUID, title: String) {
        self.caseID = caseID; self.workspaceID = workspaceID; self.title = title
    }

    /// The closest-passage note and the general-knowledge block read outside the case, so they run only
    /// for a question asked across the whole library.
    public static func extraLanesAllowed(_ scope: AskCaseScope?) -> Bool { scope == nil }

    /// The access a case question is read under — the same as a case's Ask job (PersonaJobsView.run).
    public var access: SensitiveAccessContext {
        SensitiveAccessContext(scope: SensitiveScope(
            workspaceID: workspaceID, maximumSensitivity: .restricted, permitsPrivilegedMaterial: false, purpose: .export))
    }

    /// What is shown when the case could not answer (the reason is logged; nothing is guessed).
    static func failure(_ reason: String) -> VerifiedAnswer {
        VerifiedAnswer(body: "This question could not be answered in this case: \(reason) Nothing was guessed.",
                       citations: [], confidence: .zero, refused: true, refusalReason: reason, answerState: .notFound)
    }
}

extension AppState {
    /// Answer a question from the case's documents only, through the case's answering service.
    func answerInCase(_ scope: AskCaseScope, question: String) async -> VerifiedAnswer {
        guard let service = investigationAnswers else {
            return AskCaseScope.failure("the library isn't open yet.")
        }
        do {
            let answered = try await service.answer(caseID: scope.caseID, question: question, access: scope.access).verified
            // AI split AI-48 (owner 2026-11-23): what the AI recorded while reading (its money classifications, people's
            // roles) reaches the case's records after the answer (never delays it).
            let caseID = scope.caseID
            Task(priority: .utility) {
                await self.applyAIMoneyClassifications(caseID: caseID)
                await self.applyAIPeopleRoles(caseID: caseID)
            }
            return answered
        } catch {
            KalsmritikoshLog.ui.error("Case question failed: \(error.localizedDescription, privacy: .public)")
            return AskCaseScope.failure(error.localizedDescription)
        }
    }
}

// MARK: - "This answer is wrong" (love programme L5, owner 2026-12-07)

struct AnswerWrongReport: Identifiable {
    let answerID: UUID
    let question: String
    let answer: String
    var id: UUID { answerID }
}

extension AskView {
    /// The question asked just before an answer (its user turn).
    func questionBefore(_ turn: ConversationTurn) -> String {
        guard let i = turns.firstIndex(where: { $0.id == turn.id }) else { return "" }
        return turns[..<i].last(where: { $0.role == .user })?.body ?? ""
    }
}

/// What is wrong with an answer, in the person's words; recorded beside the answer in the encrypted ledger, never sent.
struct AnswerWrongSheet: View {
    @Environment(AppState.self) private var appState
    let report: AnswerWrongReport
    let done: () -> Void
    @State private var wrong = ""
    @State private var shouldSay = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This answer is wrong").font(.headline)
            Text("Your report is kept beside the answer on this Mac and is never sent. Export your reports from Settings ▸ Help & feedback to share them.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Question: \(report.question)").font(.caption).lineLimit(3)
            TextField("What is wrong (a wrong figure, date, name, a missed document…)", text: $wrong, axis: .vertical)
                .lineLimit(3...6)
            TextField("What the documents actually say (optional)", text: $shouldSay, axis: .vertical)
                .lineLimit(2...5)
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", action: done).keyboardShortcut(.cancelAction)
                Button("Save report") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(wrong.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("ask.answerWrong.save")
            }
        }
        .padding(16)
        .platformFrame(width: 520)
    }

    private func save() {
        guard let ledger = appState.answerLedger else { error = String(localized: "The library isn't open yet; nothing was saved.", bundle: L10n.bundle); return }
        let r = report, w = wrong, s = shouldSay
        Task {
            do {
                try await ledger.recordFeedback(answerID: r.answerID, question: r.question, answer: r.answer, whatIsWrong: w,
                                                shouldSay: s, reporter: InvestigatorProfile.name)
                done()
            } catch {
                KalsmritikoshLog.ui.error("Answer report not saved: \(String(describing: error), privacy: .public)")
                self.error = String(localized: "Not saved: \(error.localizedDescription)", bundle: L10n.bundle)
            }
        }
    }
}
