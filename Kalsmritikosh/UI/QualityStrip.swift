//
//  QualityStrip.swift
//  Kalsmritikosh
//
//  T11 — Compact one-line answer-quality summary. Words before numbers,
//  no raw floats. Tapping "Conflicts: K" expands a list of contradiction
//  sources. While ingest is running, a header line shows "Answered from
//  X% of your archive".
//

import SwiftUI

public struct QualityStrip: View {
    public let answer: VerifiedAnswer
    @State private var conflictsExpanded = false
    /// G3 Phase 5 — "Why this answer?" disclosure. Renders the typed
    /// walk-path chain that the bond engine produced for this answer.
    @State private var walkExpanded = false
    /// Phase J.1 — "How did Kalsmritikosh answer this?" disclosure. Renders
    /// the captured ReasoningTrace: path, retrieval shape, expert
    /// pipeline membership, assumptions, uncertainties.
    @State private var planExpanded = false
    /// §1.3 (owner decision 2026-09-27) — ONE "Technical details" disclosure
    /// holds the reasoning path, the plan, the evidence ranking and the raw
    /// identifiers, so the answer surface stays plain for everyone else.
    @State private var technicalExpanded = false
    /// G3 Phase 5 UI — optional callback for walk-step row taps. When
    /// non-nil, tapping a step row hands the first evidence KO id back
    /// so the parent can reveal the source (typically in Finder). nil =
    /// rows are read-only.
    public var onEvidenceTap: (@MainActor (UUID) -> Void)?

    public init(
        answer: VerifiedAnswer,
        onEvidenceTap: (@MainActor (UUID) -> Void)? = nil
    ) {
        self.answer = answer
        self.onEvidenceTap = onEvidenceTap
    }

    /// True only when the answer itself records that no model took part: its reasoning trace lists no model
    /// call, or its composer stamped the no-model receipt. Unknown stays "AI-assisted" (the cautious label).
    static func usedNoModel(_ answer: VerifiedAnswer) -> Bool {
        // AI off and Online off: no model can have taken part in any answer (agent UI run on 82127048: rule
        // answers still read "AI-assisted" because their trace or body carries no no-model marker).
        if EvidenceOnlyRelease.enforced && !OnlineSettings.cloudAllowed { return true }
        if let trace = answer.reasoningTrace { return trace.llmPurposes.isEmpty }
        return answer.body.contains("no model was consulted")
    }

    /// Closed-corpus answer-state chip (Ledger-AI v28). Colour-codes the
    /// verdict so the user sees at a glance whether the archive actually
    /// supports the answer. Hidden when `.unknown` (gate not run yet).
    @ViewBuilder
    private var answerStatePill: some View {
        let state = answer.answerState
        let (color, icon): (Color, String) = {
            switch state {
            case .supported:             return (.green, "checkmark.seal.fill")
            case .partiallySupported:    return (.yellow, "circle.lefthalf.filled")
            case .contradicted:          return (.orange, "exclamationmark.triangle.fill")
            case .notFound:              return (.secondary, "questionmark.circle")
            case .insufficientlyIndexed: return (.blue, "hourglass")
            case .unverified:            return (.purple, "eye.trianglebadge.exclamationmark")
            case .unknown:               return (.secondary, "circle")
            }
        }()
        HStack(spacing: 5) {
            Image(systemName: icon)
                .imageScale(.small)
            Text(state.displayName)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.12), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.3), lineWidth: 1))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if answer.answerState != .unknown {
                answerStatePill
            }
            if let report = answer.report,
               report.ingestCoverage < 1.0 {
                Text("Answered from \(Int(report.ingestCoverage * 100))% of your archive")
                    .font(.caption2.italic())
                    .foregroundStyle(.secondary)
            }
            Text(QualityStrip.formatLine(answer))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                // UI run k: no `.accessibilityLabel` here. Selectable text is AppKit-backed, and a SwiftUI label
                // override on it sent the label resolver into unbounded recursion (main-thread stack overflow)
                // whenever an assistive client read a fresh answer — the I-1 crash family. The line reads as itself.
            if !answer.contradictions.isEmpty {
                conflictsDisclosure
            }
            technicalDetailsDisclosure
            // Legal / accuracy declaration — shown on EVERY answer.
            HStack(alignment: .top, spacing: 5) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                Text(Self.usedNoModel(answer) ? LegalNotice.recordAnswerFooter : LegalNotice.answerFooter)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - AI-49 conflicts: the AI's (counted) and rule hints (labelled, not counted)

    private var conflictsButtonTitle: String {
        let ai = answer.aiVerifiedConflicts.count, hints = answer.conflictHints.count
        if conflictsExpanded { return String(localized: "Hide conflicts", bundle: L10n.bundle) }
        if ai > 0 && hints > 0 {
            return String(localized: "Show conflicts found by AI (\(ai)) and rule hints (\(hints))", bundle: L10n.bundle)
        }
        if ai > 0 { return String(localized: "Show \(ai) conflicts found by AI", bundle: L10n.bundle) }
        return String(localized: "Show \(hints) rule hints", bundle: L10n.bundle)
    }

    @ViewBuilder
    private var conflictsDisclosure: some View {
        Button { conflictsExpanded.toggle() } label: {
            Label(conflictsButtonTitle, systemImage: conflictsExpanded ? "chevron.up" : "chevron.down").font(.caption)
        }
        .buttonStyle(.borderless)
        if conflictsExpanded {
            ForEach(Array(answer.aiVerifiedConflicts.enumerated()), id: \.offset) { _, c in
                conflictCard(c, label: AIFindingLabels.ai, tint: .orange)
            }
            ForEach(Array(answer.conflictHints.enumerated()), id: \.offset) { _, c in
                conflictCard(c, label: AIFindingLabels.hint, tint: .gray)
            }
        }
    }

    private func conflictCard(_ c: VerifiedAnswer.Contradiction, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(c.description).font(.caption.bold())
            Text("• \(c.claimA)").font(.caption2)
            Text("• \(c.claimB)").font(.caption2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: .rect(cornerRadius: 6))
    }

    // MARK: - §1.3 Technical details

    @ViewBuilder
    private var technicalDetailsDisclosure: some View {
        Button {
            technicalExpanded.toggle()
        } label: {
            Label(technicalExpanded ? "Hide technical details" : "Technical details",
                  systemImage: technicalExpanded ? "chevron.up" : "wrench.and.screwdriver")
                .font(.caption)
        }
        .buttonStyle(.borderless)
        .accessibilityHint("Shows how the answer was built and the raw identifiers behind it.")
        if technicalExpanded {
            VStack(alignment: .leading, spacing: 6) {
                if !answer.walkSteps.isEmpty {
                    whyThisAnswer(steps: answer.walkSteps)
                }
                if let trace = answer.reasoningTrace {
                    explainPlanDisclosure(trace)
                }
                if answer.citations.count >= 2 {
                    evidenceRankingDisclosure(answer.citations)
                }
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(QualityStrip.technicalLines(answer).enumerated()), id: \.offset) { _, line in
                        planRow(label: line.label, value: line.value)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: 6))
            }
            .padding(.leading, 8)
        }
    }

    /// The raw identifiers behind an answer — what a support request or an
    /// audit needs, and what an ordinary reader never has to see. Pure, so the
    /// receipt of what is disclosed is testable.
    static func technicalLines(_ answer: VerifiedAnswer) -> [(label: String, value: String)] {
        var lines: [(String, String)] = []
        lines.append(("State", answer.answerState.displayName))
        if let id = answer.ledgerAnswerID { lines.append(("Answer ID", id.uuidString)) }
        if let state = answer.ledgerState { lines.append(("Ledger", "state \(state)")) }
        if let resolved = answer.resolvedQuestion, !resolved.isEmpty {
            lines.append(("Resolved as", resolved))
        }
        lines.append(("Confidence", String(format: "%.2f", answer.confidence.value)))
        lines.append(("Build", BuildIdentity.gitSHA))
        for (i, c) in answer.citations.enumerated() {
            var value = "doc \(c.objectID.uuidString.prefix(8))"
            if let chunk = c.chunkID { value += " · passage \(chunk.uuidString.prefix(8))" }
            if let event = c.eventID { value += " · event \(event.uuidString.prefix(8))" }
            lines.append(("Source \(i + 1)", value))
        }
        return lines
    }

    /// Phase J.14 — top-3 citations by composite EvidenceScore. The
    /// ranker doesn't have access to event dates from this view, so
    /// freshness defaults to 0.5; independence + corroboration +
    /// provenance still produce a meaningful ordering.
    @State private var evidenceRankExpanded: Bool = false

    @ViewBuilder
    private func evidenceRankingDisclosure(_ citations: [VerifiedAnswer.Citation]) -> some View {
        Button {
            evidenceRankExpanded.toggle()
        } label: {
            Label(
                evidenceRankExpanded ? "Hide evidence ranking" : "Rank evidence",
                systemImage: evidenceRankExpanded ? "chevron.up" : "chevron.down"
            )
            .font(.caption)
        }
        .buttonStyle(.borderless)
        if evidenceRankExpanded {
            let ranked = EvidenceRanker().ranked(citations: citations).prefix(3)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(ranked.enumerated()), id: \.offset) { _, pair in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(String(format: "%.0f%%", pair.score.composite * 100))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .frame(width: 44, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pair.citation.snippet.isEmpty
                                 ? "object \(pair.citation.objectID.uuidString.prefix(8))"
                                 : String(pair.citation.snippet.prefix(120)))
                                .font(.caption)
                                .lineLimit(2)
                            HStack(spacing: 8) {
                                miniTerm("ind", value: pair.score.independence)
                                miniTerm("corr", value: pair.score.corroboration)
                                miniTerm("fresh", value: pair.score.freshness)
                                miniTerm("prov", value: pair.score.provenance)
                            }
                        }
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.06), in: .rect(cornerRadius: 6))
        }
    }

    @ViewBuilder
    private func miniTerm(_ label: String, value: Double) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(String(format: "%.0f", value * 100))
                .font(.caption2.monospacedDigit())
        }
    }

    // MARK: - Phase J.1: ExplainPlan disclosure

    @ViewBuilder
    private func explainPlanDisclosure(_ trace: ReasoningTrace) -> some View {
        Button {
            planExpanded.toggle()
        } label: {
            Label(
                planExpanded
                    ? "Hide reasoning plan"
                    : "How did Investigations Made Easy answer this?",
                systemImage: planExpanded ? "chevron.up" : "chevron.down"
            )
            .font(.caption)
        }
        .buttonStyle(.borderless)
        if planExpanded {
            VStack(alignment: .leading, spacing: 6) {
                planRow(label: "Path", value: trace.pathTaken)
                planRow(label: "Intent", value: trace.intent)
                if let category = trace.queryCategory {
                    planRow(label: "Category", value: category)
                }
                if !trace.retrievalLayers.isEmpty {
                    planRow(
                        label: "Retrieval",
                        value: trace.retrievalLayers.joined(separator: " → ")
                            + (trace.shortCircuitedAt.map { " (short-circuited at \($0))" } ?? "")
                    )
                }
                planRow(
                    label: "Counts",
                    value: countsLine(trace.retrievalCounts)
                )
                if !trace.expertIDs.isEmpty {
                    planRow(label: "Experts", value: trace.expertIDs.joined(separator: ", "))
                }
                if !trace.llmPurposes.isEmpty {
                    planRow(label: "LLM calls", value: trace.llmPurposes.joined(separator: ", "))  // jargon-ok: developer diagnostics
                }
                if !trace.assumptions.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Assumptions / downgrades")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(Array(trace.assumptions.enumerated()), id: \.offset) { _, line in
                            Text("• \(line)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if !trace.uncertainties.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open uncertainties")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.orange)
                        ForEach(Array(trace.uncertainties.enumerated()), id: \.offset) { _, line in
                            Text("• \(line)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.06), in: .rect(cornerRadius: 6))
        }
    }

    @ViewBuilder
    private func planRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(label):")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 70, alignment: .leading)
            Text(value)
                .font(.caption2.monospaced())
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
    }

    private func countsLine(_ c: ReasoningTrace.RetrievalCounts) -> String {
        var parts: [String] = []
        if c.events > 0 { parts.append("\(c.events) ev") }
        if c.entities > 0 { parts.append("\(c.entities) ent") }
        if c.chunks > 0 { parts.append("\(c.chunks) chunk") }
        if c.summaries > 0 { parts.append("\(c.summaries) sum") }
        if c.relationships > 0 { parts.append("\(c.relationships) rel") }
        if c.walkSteps > 0 { parts.append("\(c.walkSteps) walk") }
        return parts.isEmpty ? "none" : parts.joined(separator: " · ")
    }

    // MARK: - G3 Phase 5: Why this answer?

    @ViewBuilder
    private func whyThisAnswer(steps: [WalkStep]) -> some View {
        Button {
            walkExpanded.toggle()
        } label: {
            Label(
                walkExpanded
                    ? "Hide reasoning path"
                    : "Why this answer? (\(steps.count) steps)",
                systemImage: walkExpanded ? "chevron.up" : "chevron.down"
            )
            .font(.caption)
        }
        .buttonStyle(.borderless)
        if walkExpanded {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.offset) { (idx, step) in
                    walkRow(index: idx, step: step)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.06), in: .rect(cornerRadius: 6))
        }
    }

    /// One row in the walk-path disclosure. Tappable when an
    /// `onEvidenceTap` closure is wired AND the step has at least one
    /// evidence KO id — the closure reveals the first source.
    @ViewBuilder
    private func walkRow(index: Int, step: WalkStep) -> some View {
        let tappable = onEvidenceTap != nil && !step.evidenceObjectIDs.isEmpty
        HStack(alignment: .center, spacing: 4) {
            Text("\(index + 1).")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
            Text(step.fromFact.displayName)
                .font(.caption.bold())
                .foregroundStyle(QualityStrip.color(for: step.fromFact))
            Image(systemName: "arrow.right")
                .imageScale(.small)
                .foregroundStyle(.secondary)
            Text(QualityStrip.label(forBond: step.bond))
                .font(.caption.monospaced())
                .foregroundStyle(.tint)
            Image(systemName: "arrow.right")
                .imageScale(.small)
                .foregroundStyle(.secondary)
            Text(step.toFact.displayName)
                .font(.caption.bold())
                .foregroundStyle(QualityStrip.color(for: step.toFact))
            if !step.evidenceObjectIDs.isEmpty {
                Text("(\(step.evidenceObjectIDs.count) src)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if tappable {
                    Image(systemName: "arrow.up.right.square")
                        .imageScale(.small)
                        .foregroundStyle(.tint)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard let cb = onEvidenceTap,
                  let firstID = step.evidenceObjectIDs.first else { return }
            cb(firstID)
        }
        // L8: the step opens its first source from VoiceOver and the keyboard too.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(tappable ? .isButton : [])
        .accessibilityAction {
            guard let cb = onEvidenceTap, let firstID = step.evidenceObjectIDs.first else { return }
            cb(firstID)
        }
    }

    /// Builds the one-line strip text:
    /// `Confidence: strong · Evidence: N claims, M files [, K dropped] · Agreement: X% · Timeliness: newest <date>, fresh X%, covers Y%, gap <range> · Conflicts: 0`
    public static func formatLine(_ answer: VerifiedAnswer) -> String {
        var parts: [String] = []
        let word = confidenceWord(answer.confidence)
        parts.append(String(localized: "Confidence: \(word)", bundle: L10n.bundle))

        let claimCount = answer.citations.count
        let fileCount = Set(answer.citations.map(\.objectID)).count
        if let dropped = answer.report?.droppedUnverifiable, dropped > 0 {
            parts.append(String(localized: "Evidence: passages \(claimCount), files \(fileCount), dropped \(dropped)", bundle: L10n.bundle))
        } else {
            parts.append(String(localized: "Evidence: passages \(claimCount), files \(fileCount)", bundle: L10n.bundle))
        }

        if let report = answer.report {
            // G2-5 — surface agreement when it's actually informative.
            // Agreement is the share of claims that don't contradict each
            // other. A perfect 1.0 is the boring default; below ~0.9
            // means at least one pairwise conflict slipped through.
            if report.agreementScore < 0.99, claimCount > 1 {
                let agreement = Int(report.agreementScore * 100)
                parts.append(String(localized: "Agreement: \(agreement)%", bundle: L10n.bundle))
            }

            var timeliness: [String] = []
            if let newest = report.newestEvidenceDate {
                let date = newest.formatted(date: .abbreviated, time: .omitted)
                timeliness.append(String(localized: "newest \(date)", bundle: L10n.bundle))
            }
            // G2-5 — freshness is the exponential-decay factor on age.
            // nil for historical intents where staleness is expected.
            if let fresh = report.freshness {
                let percent = Int(fresh * 100)
                timeliness.append(String(localized: "fresh \(percent)%", bundle: L10n.bundle))
            }
            // Only surface "covers X%" when there's a real intent-window
            // signal — otherwise `coverage` is nil and the line is misleading.
            if let coverage = report.coverage, coverage > 0 {
                let percent = Int(coverage * 100)
                timeliness.append(String(localized: "covers \(percent)% of window", bundle: L10n.bundle))
            }
            // G2-5 — surface up to three coverage gaps; older code only
            // showed one even when several existed. Beyond three the line
            // becomes noise.
            let gaps = report.coverageGaps.prefix(3)
            for gap in gaps {
                let interval = formatInterval(gap)
                timeliness.append(String(localized: "gap \(interval)", bundle: L10n.bundle))
            }
            if report.coverageGaps.count > gaps.count {
                let more = report.coverageGaps.count - gaps.count
                timeliness.append(String(localized: "\(more) more gaps", bundle: L10n.bundle))
            }
            if !timeliness.isEmpty {
                let list = timeliness.joined(separator: ", ")
                parts.append(String(localized: "Timeliness: \(list)", bundle: L10n.bundle))
            }
        }

        // AI split AI-49 — only conflicts the AI found and the app quote-checked are counted; rule-made ones are hints.
        parts.append(String(localized: "Conflicts: \(answer.aiVerifiedConflicts.count)", bundle: L10n.bundle))
        // ALCOA ALC-09 — a reading stopped before the AI was done says so here too.
        if let why = CaseReader.stoppedEarlyReasons(answer.body) { parts.append(CaseReader.stoppedEarlyLead + " " + why) }
        return parts.joined(separator: " · ")
    }

    static func confidenceWord(_ c: Confidence) -> String {
        switch c.value {
        case 0.7...: return String(localized: "strong", bundle: L10n.bundle, comment: "Confidence word")
        case 0.4..<0.7: return String(localized: "moderate", bundle: L10n.bundle, comment: "Confidence word")
        default: return String(localized: "weak", bundle: L10n.bundle, comment: "Confidence word")
        }
    }

    /// G3 Phase 5 polish — map raw bond names (snake_case ontology
    /// keys) to short English phrases for the walk-path UI. Unknown
    /// bonds fall back to a space-separated form so a new bond rule
    /// added to Ontology.rules still renders without crashing.
    private static func label(forBond raw: String) -> String {
        switch raw {
        case "affiliated_with": return "is affiliated with"
        case "signed_by": return "signed by"
        case "party_a": return "is party A of"
        case "party_b": return "is party B of"
        case "amends": return "amends"
        case "owns": return "owns"
        case "delivered_by": return "delivered by"
        case "issued_by": return "issued by"
        case "issued_to": return "issued to"
        case "invoice_for": return "invoice for"
        case "delivers_for": return "delivers for"
        case "sent_by": return "sent by"
        case "received_by": return "received by"
        case "discusses": return "discusses"
        case "about": return "about"
        case "attended_by": return "attended by"
        case "made_by": return "made by"
        default: return raw.replacingOccurrences(of: "_", with: " ")
        }
    }

    private static func formatInterval(_ i: DateInterval) -> String {
        "\(i.start.formatted(date: .abbreviated, time: .omitted))–\(i.end.formatted(date: .abbreviated, time: .omitted))"
    }

    /// G4.8 — color-code FactType so the eye can pick out subjects vs
    /// objects in the walk path at a glance. Same swatches the future
    /// timeline / dossier UI should reuse.
    fileprivate static func color(for type: FactType) -> Color {
        switch type {
        case .person:        return .blue
        case .organization:  return .orange
        case .project:       return .green
        case .contract:      return .purple
        case .amendment:     return .indigo
        case .invoice:       return .pink
        case .delivery:      return .teal
        case .email:         return .cyan
        case .meeting:       return .mint
        case .decision:      return .yellow
        }
    }
}
