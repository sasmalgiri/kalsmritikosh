//
//  AnswersView.swift
//  Kalsmritikosh
//
//  A8 / A5.9 — the Answer Journal. Every answer the app ships is persisted as a
//  first-class object (answer + claims + claim→evidence) via AnswerLedgerRepository.
//  This surface lists those stored answers so a user can see, and later audit,
//  what was asked, how well-supported the reply was, and when. Reads straight
//  from the ledger — no model is consulted.
//

import SwiftUI

public struct AnswersView: View {
    @Environment(AppState.self) private var appState

    @State private var answers: [StoredAnswer] = []
    @State private var loading = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if answers.isEmpty && !loading {
                    emptyState
                } else {
                    // Unified path MAP-14 (owner 2026-11-22) — not tested yet: how well the recorded answers
                    // are supported, as exact counts.
                    EvidenceBarChartView(title: "Recorded answers by support", bars: supportBars)
                    ForEach(answers) { answer in
                        AnswerCard(answer: answer, loadClaims: { id in
                            (try? await appState.answerLedger?.claims(forAnswer: id)) ?? []
                        }, loadHistory: { id in
                            try? await appState.answerLedger?.history(answerID: id)
                        }, loadReviewFlags: { id in
                            // Unified path AI-26 (owner 2026-11-22) — not tested yet.
                            (try? await appState.answerLedger?.reviewFlags(answerID: id)) ?? []
                        }, loadChecks: { id in
                            // Owner decision 2026-11-30 — the second AI check recorded beside the answer.
                            (try? await appState.answerLedger?.checks(answerID: id)) ?? []
                        })
                    }
                }
            }
            .padding(24)
        }
        .background(AuroraBackdrop(intensity: 0.5))
        .task { await reload() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            // UI review M10 (2026-12-18): the page is named as its Outputs tab ("Saved answers").
            Text(OutputsSection.answers.title)
                .font(.largeTitle.weight(.semibold))
            Text("Every answer is recorded with its evidence, so any reply can be traced back to the files, events and blocks that supported it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.bubble")
                .scaledFont(34, weight: .light, relativeTo: .largeTitle)
                .foregroundStyle(.secondary)
            Text("No answers recorded yet")
                .font(.headline)
            Text("Ask a question in Search ▸ Ask a question — each answer is kept here with its sources, to check later.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var supportBars: [EvidenceBarChartView.Bar] {
        Dictionary(grouping: answers, by: { AnswerCard.label(of: $0.answerState) })   // the card's words, not the stored value ("not_found")
            .map { EvidenceBarChartView.Bar(label: $0.key, value: Double($0.value.count)) }
            .sorted { $0.value > $1.value }
    }

    private func reload() async {
        loading = true
        answers = (try? await appState.answerLedger?.recent(limit: 200)) ?? []
        loading = false
    }
}

/// One stored answer, showing its question, support state, confidence and date,
/// with the answer body available on expansion.
private struct AnswerCard: View {
    let answer: StoredAnswer
    let loadClaims: (UUID) async -> [AnswerLedgerRepository.StoredClaim]
    // AEE-M2 — the progressive revision history (provisional / corrected / review-ready /
    // verified / incomplete). nil for legacy pre-v89 answers with no revision chain.
    var loadHistory: (UUID) async -> AnswerHistory? = { _ in nil }
    // Unified path AI-26 (owner 2026-11-22) — not tested yet. "Needs review" flags recorded
    // beside the answer (an independent AI reading gave a different value).
    var loadReviewFlags: (UUID) async -> [AnswerReviewFlag] = { _ in [] }
    @State private var reviewFlags: [AnswerReviewFlag] = []
    /// Owner decision 2026-11-30 — the second AI check: live while it runs, else the last one recorded.
    var loadChecks: (UUID) async -> [AnswerCheckRecord] = { _ in [] }
    @State private var checks: [AnswerCheckRecord] = []
    /// Unified path MAP-14 (owner 2026-11-22) — not tested yet: the answer's claims as a board.
    @State private var showClaimBoard = false
    @State private var expanded = false
    @State private var claims: [AnswerLedgerRepository.StoredClaim] = []
    @State private var loadedEvidence = false
    @State private var history: AnswerHistory?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(answer.question)
                    .font(.callout.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !reviewFlags.isEmpty {
                    Text("Needs review")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                        .help(reviewFlags.map(\.detail).joined(separator: "\n"))
                }
                stateBadge
            }
            ForEach(Array(reviewFlags.enumerated()), id: \.offset) { _, flag in
                Text(flag.detail).font(.caption2).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let live = AnswerCheckCenter.shared.status(answerID: answer.id) {
                AnswerCheckLine(status: live)
            } else if let last = checks.last {
                AnswerCheckLine(status: AnswerCheck.Status(record: last, question: answer.question))
            }
            HStack(spacing: 12) {
                Label(confidenceText, systemImage: "gauge.medium")
                Label(dateText, systemImage: "clock")
                if let source = answer.source, !source.isEmpty {
                    Label(source, systemImage: "cpu")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            if expanded {
                Text(answer.body)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                revisionSection
                evidenceSection
                if loadedEvidence, !claims.isEmpty {
                    Button("Show the claims as a board") { showClaimBoard = true }
                        .font(.caption).buttonStyle(.platformLink)
                        .sheet(isPresented: $showClaimBoard) {
                            VStack(spacing: 0) {
                                HStack { Spacer(); Button("Done") { showClaimBoard = false }.keyboardShortcut(.cancelAction) }.padding(8)
                                EvidenceCanvasView(cards: claims.map {
                                    EvidenceCanvasView.ClaimCard(id: $0.id, statement: $0.text, evidenceCount: $0.evidence.count)
                                })
                            }
                            .platformFrame(minWidth: 640, minHeight: 460)
                        }
                }
            }
            Button(expanded ? "Hide answer" : "Show answer & evidence") {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                if expanded { Task { await loadEvidence() } }
            }
            .font(.caption.weight(.medium))
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: answer.id) { reviewFlags = await loadReviewFlags(answer.id); checks = await loadChecks(answer.id) }
    }

    /// A5.10 — the audit chain behind the answer: each claim and the evidence
    /// (sources, events, and structural block ids) that supports it.
    @ViewBuilder private var evidenceSection: some View {
        if loadedEvidence {
            if claims.allSatisfy({ $0.evidence.isEmpty }) {
                Text("No structured evidence recorded for this answer.")
                    .font(.caption2).foregroundStyle(.secondary)
            } else {
                Divider().padding(.vertical, 2)
                Text("Evidence")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(claims) { claim in
                    let totalBlocks = claim.evidence.reduce(0) { $0 + $1.blockIDs.count }
                    let sources = claim.evidence.filter { $0.objectID != nil }.count
                    let events = claim.evidence.filter { $0.eventID != nil }.count
                    HStack(spacing: 10) {
                        Image(systemName: "link").font(.caption2).foregroundStyle(.tint)
                        Text(evidenceSummary(sources: sources, events: events, blocks: totalBlocks))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }

    private func evidenceSummary(sources: Int, events: Int, blocks: Int) -> String {
        // CS3c: each part is a complete counted phrase with plural forms; " · " joins them as a list.
        var parts: [String] = []
        if sources > 0 { parts.append(String(localized: "\(sources) sources", bundle: L10n.bundle)) }
        if events > 0 { parts.append(String(localized: "\(events) events", bundle: L10n.bundle)) }
        if blocks > 0 { parts.append(String(localized: "\(blocks) evidence blocks", bundle: L10n.bundle)) }
        if parts.isEmpty { return String(localized: "no linked evidence", bundle: L10n.bundle) }
        return parts.joined(separator: " · ")
    }

    private func loadEvidence() async {
        guard !loadedEvidence else { return }
        claims = await loadClaims(answer.id)
        history = await loadHistory(answer.id)
        loadedEvidence = true
    }

    /// AEE-M2 — the minimal revision history: the current lifecycle state plus each revision,
    /// with a correction reason where one applies. Shown only when there is a real chain
    /// (more than one revision or a non-final current state); legacy answers show nothing.
    @ViewBuilder private var revisionSection: some View {
        if let history, history.latestState != nil,
           history.revisions.count > 1 || history.latestState != .verifiedFinal {
            Divider().padding(.vertical, 2)
            HStack(spacing: 6) {
                Text("Answer history")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if let s = history.latestState { lifecycleBadge(s) }
            }
            ForEach(history.revisions) { rev in
                HStack(alignment: .top, spacing: 8) {
                    Text("Rev \(rev.revisionNumber)")
                        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                    if rev.isCorrection {
                        Text("corrected — \(rev.correctionReason ?? rev.correctionReasonKind?.rawValue ?? "revised")")
                            .font(.caption2).foregroundStyle(.orange)
                    } else {
                        Text("working result").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private func lifecycleBadge(_ s: ProgressiveAnswerState) -> some View {
        let (label, color): (String, Color) = {
            switch s {
            case .immediateFinding, .groundedWorkingResult: return ("Provisional", .secondary)
            case .analysisProgress:                          return ("In progress", .secondary)
            case .reviewReady:                               return ("Review ready", .blue)
            case .verifiedFinal:                             return ("Verified", .green)
            case .corrected:                                 return ("Corrected", .orange)
            case .incomplete:                                return ("Incomplete", .red)
            }
        }()
        Text(label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private var stateBadge: some View {
        Text(stateLabel)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(stateColor.opacity(0.18), in: Capsule())
            .foregroundStyle(stateColor)
    }

    private var stateLabel: String { Self.label(of: answer.answerState) }

    /// A support state in the words the card shows (also the chart's bar labels).
    static func label(of state: AnswerState) -> String {
        switch state {
        case .supported:             return "Supported"
        case .partiallySupported:    return "Partial"
        case .contradicted:          return "Contradicted"
        case .notFound:              return "Not found"
        case .insufficientlyIndexed: return "Low coverage"
        case .unverified:            return "Unverified"
        case .unknown:               return "Unknown"
        }
    }

    private var stateColor: Color {
        switch answer.answerState {
        case .supported:             return .green
        case .partiallySupported:    return .yellow
        case .contradicted:          return .red
        case .notFound:              return .orange
        case .insufficientlyIndexed: return .orange
        case .unverified:            return .purple
        case .unknown:               return .secondary
        }
    }

    private var confidenceText: String {
        "\(Int((answer.confidence * 100).rounded()))% confidence"
    }

    private var dateText: String {
        answer.createdAt.formatted(date: .abbreviated, time: .shortened)
    }
}

#Preview("Answer cards") {
    ScrollView {
        VStack(spacing: 16) {
            AnswerCard(answer: StoredAnswer(
                question: "When did the Project Delta contract get signed, and by whom?",
                answerState: .supported,
                body: "The Project Delta contract was signed on 14 March 2025 by Alice Martin (Acme Corp) and Bob Chen (Delta Ltd), per the executed signature page in contract-final.pdf.",
                confidence: 0.86, source: "reasoning"
            ), loadClaims: { _ in [] })
            AnswerCard(answer: StoredAnswer(
                question: "Was the June invoice paid?",
                answerState: .partiallySupported,
                body: "An invoice for USD 12,000 was issued on 2 June; no matching payment confirmation was found in the archive.",
                confidence: 0.42, source: "financial"
            ), loadClaims: { _ in [] })
            AnswerCard(answer: StoredAnswer(
                question: "Who approved the budget increase?",
                answerState: .notFound,
                body: "No document in the archive records an approval for the budget increase.",
                confidence: 0.1, source: nil
            ), loadClaims: { _ in [] })
        }
        .padding()
    }
    .platformFrame(width: 560, height: 520)
}
