//
//  CaseMapDrawStoryViews.swift
//  Kalsmritikosh
//
//  Map story P5 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.3): "Draw the story" on the case map — the sheet that says what was
//  drawn, the AI suggestions' Accept / Correct / Reject / Later (on the line's card, in the details and in the list), and
//  "Review them one by one" (⌘↩ accept, ⌘E correct, ⌫ reject, Space later). The rules pass needs no AI; the AI pass is the
//  case's existing assistant, only on the person's press, under the case's AI permission, showing first what it would send
//  besides the documents. Owner decision 5 (2026-12-09): the rules pass also runs after Auto-fill and after documents are
//  added (CaseMapRulesPass) — deterministic, never AI.
//

import SwiftUI
import os

/// Owner decision 5 — "the deterministic Draw the story pass runs after Auto-fill and after documents are added". The case's
/// map, when it is open, reads the case again and draws the new lines the records prove in; nothing is sent, no AI runs.
@MainActor @Observable
final class CaseMapRulesPass {
    static let shared = CaseMapRulesPass()
    /// How many times each case asked for the pass (the open map watches its case's count).
    private(set) var requests: [UUID: Int] = [:]
    /// Why the last pass of each case was asked for ("after Auto-fill", "after documents were added").
    private(set) var reasons: [UUID: String] = [:]

    /// CS3c: the map's notice as one complete phrase per reason (the reasons are stable English codes, never shown as such).
    nonisolated static func notice(count: Int, reason: String?) -> String {
        switch reason {
        case "after Auto-fill":
            return String(localized: "\(count) new lines your records prove, after Auto-fill.", bundle: L10n.bundle)
        case "after documents were added":
            return String(localized: "\(count) new lines your records prove, after documents were added.", bundle: L10n.bundle)
        default:
            return String(localized: "\(count) new lines your records prove.", bundle: L10n.bundle)
        }
    }

    func request(caseID: UUID, after reason: String) {
        requests[caseID, default: 0] += 1
        reasons[caseID] = reason
    }
}

/// What the "Draw the story" sheet shows.
enum CaseMapDrawStoryPhase: Equatable {
    /// Before anything is sent: the case text the AI would read besides the documents (legal review LS29).
    case preview([String])
    case running(String)
    case done(CaseMapDrawStory.Summary)
}

struct CaseMapDrawStorySheet: View {
    let title: String
    let phase: CaseMapDrawStoryPhase
    let sendAndRun: () -> Void
    let rulesOnly: () -> Void
    let reviewOneByOne: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "wand.and.stars").font(.headline)
            switch phase {
            case .preview(let lines):
                Text("The lines your records prove are drawn now. The AI can also suggest lines: besides the documents you allowed, it would read the case text below.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line).font(.caption).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
                HStack {
                    Spacer()
                    Button("Only the lines my records prove") { rulesOnly() }
                        .caseMapControlHelp("Only the lines my records prove")
                    Button("Send and run") { sendAndRun() }
                        .keyboardShortcut(.defaultAction)
                        .caseMapControlHelp("Send and run")
                }
            case .running(let what):
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(what).font(.callout) }
            case .done(let summary):
                Text("What was drawn").font(.subheadline.weight(.semibold))
                ForEach(summary.lines, id: \.self) { line in
                    Text(line).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                Text("A line from your records is a hint read from them, not a finding; a suggestion is the AI's, not a decision, until you accept it.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    if summary.suggested > 0 {
                        Button("Review them one by one") { reviewOneByOne() }
                            .caseMapControlHelp("Review them one by one")
                    }
                    Button("Done") { close() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(16)
        .platformFrame(width: 520)
        .accessibilityIdentifier("case.map.drawStory")
    }
}

/// Accept / Correct / Reject / Later for one AI suggestion (the line's card when it is pinned open, the details, the review).
struct CaseMapSuggestionActions: View {
    let map: CaseMapWorkspaceModel
    let link: CaseMapLink
    let actor: String
    let reload: () async -> Void
    /// Show the one-by-one keys (in the review bar).
    var withKeys = false
    @State private var reason = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                accept.modifier(CaseMapKey(on: withKeys, key: .return, modifiers: .command))
                Button("Correct…") { map.correctSuggestion(link) }
                    .modifier(CaseMapKey(on: withKeys, key: "e", modifiers: .command))
                    .caseMapControlHelp("Correct…")
                Button("Reject") { Task { await map.declineSuggestion(link, later: false, reason: reason, actor: actor); await reload() } }
                    .modifier(CaseMapKey(on: withKeys, key: .delete, modifiers: []))
                    .caseMapControlHelp("Reject")
                Button("Later") { Task { await map.declineSuggestion(link, later: true, reason: reason, actor: actor); await reload() } }
                    .modifier(CaseMapKey(on: withKeys, key: .space, modifiers: []))
                    .caseMapControlHelp("Later")
            }
            .controlSize(.small)
            TextField("Why (optional; kept with a Reject or Later)", text: $reason).font(.caption).textFieldStyle(.roundedBorder)
        }
        .disabled(map.isHistorical)
    }

    private var accept: some View {
        Button("Accept") { Task { await map.acceptSuggestion(link, actor: actor); await reload() } }
            .caseMapControlHelp("Accept")
    }
}

/// A keyboard shortcut only where it is asked for (the one-by-one review), so the details' buttons take no keys.
struct CaseMapKey: ViewModifier {
    let on: Bool
    let key: KeyEquivalent
    let modifiers: EventModifiers
    func body(content: Content) -> some View {
        if on { content.keyboardShortcut(key, modifiers: modifiers) } else { content }
    }
}

/// "Review them one by one": each suggestion centred with its card open, and the four decisions with their keys.
struct CaseMapSuggestionReviewBar: View {
    let map: CaseMapWorkspaceModel
    let projection: CaseMapProjection
    let actor: String
    let reload: () async -> Void

    var body: some View {
        if let r = map.suggestionReview, let lid = r.current, let l = projection.link(lid) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Suggestion \(r.position + 1) of \(r.queue.count)", systemImage: "sparkles").font(.caption.weight(.semibold))
                    Spacer()
                    Button { map.endSuggestionReview() } label: { Label("Stop reviewing", systemImage: "xmark.circle") }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                        .accessibilityLabel("Stop reviewing")
                        .keyboardShortcut(.cancelAction)
                }
                Text(CaseMapSpoken.linkLabel(l, in: projection)).font(.caption).lineLimit(2)
                CaseMapSuggestionActions(map: map, link: l, actor: actor, reload: reload, withKeys: true)
                if !PlatformDevice.isPhone {   // keys to press: none on iPhone (the buttons above say the same)
                    Text("⌘↩ Accept · ⌘E Correct · ⌫ Reject · Space Later").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(width: 380)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(CaseMapPalette.color(.violet).opacity(0.5), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("case.map.suggestionReview")
        }
    }
}

/// The one-by-one review's place in the queue (memory only).
struct CaseMapSuggestionReview: Equatable {
    var queue: [String]
    var position = 0
    var current: String? { queue.indices.contains(position) ? queue[position] : nil }
}

extension CaseMapWorkspaceModel {
    /// The suggestion a line stands for (nil: not an AI suggestion).
    private func proposalID(_ l: CaseMapLink) -> UUID? { l.suggestion?.proposalID }

    /// Accept: the person's own link is drawn with the suggestion's passage (the proposal is recorded as accepted).
    func acceptSuggestion(_ l: CaseMapLink, actor: String) async {
        guard let ai, let id = proposalID(l) else { error = String(localized: "The AI assistant is not available here; nothing was decided.", bundle: L10n.bundle); return }
        do {
            _ = try await ai.accept(caseID: caseID, proposalID: id, actor: actor)
            notice = String(localized: "Accepted: the line is now yours, drawn solid with the passage it cites.", bundle: L10n.bundle)
            error = nil
            advanceSuggestionReview(past: l.id)
        } catch {
            KalsmritikoshLog.ui.error("Suggestion not accepted: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not accepted: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Reject (or Later): kept in the case's proposal memory, so the same suggestion is not offered again unchanged.
    func declineSuggestion(_ l: CaseMapLink, later: Bool, reason: String, actor: String) async {
        guard let ai, let id = proposalID(l) else { error = String(localized: "The AI assistant is not available here; nothing was decided.", bundle: L10n.bundle); return }
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await ai.decline(caseID: caseID, proposalID: id, deferring: later,
                                 reason: why.isEmpty ? (later ? "Later — decided on the map" : "Rejected on the map") : why, actor: actor)
            notice = later ? "Kept for later; it stays on the map as a suggestion." : "Rejected: the line is gone from the map and will not be suggested again unchanged."
            error = nil
            advanceSuggestionReview(past: l.id)
        } catch {
            KalsmritikoshLog.ui.error("Suggestion not decided: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not recorded: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Correct: the link editor opens with the suggestion's kind, ends, passage and reason; saving records it as edited.
    func correctSuggestion(_ l: CaseMapLink) {
        guard let id = proposalID(l) else { return }
        var d = CaseMapLinkDraft(from: l.from, to: l.to, type: l.type)
        d.source = l.sources.first
        d.rationale = l.basis
        d.certainty = l.certainty
        linkEditor = CaseMapLinkEditorRequest(draft: d, mode: .correct(proposalID: id), anchor: nil)
    }

    /// Save a corrected suggestion: accepted as edited, with the person's kind, words, passage and reason.
    func saveCorrection(_ d: CaseMapLinkDraft, proposalID: UUID, actor: String) async {
        guard let ai else { error = String(localized: "The AI assistant is not available here; nothing was decided.", bundle: L10n.bundle); return }
        guard let to = d.to, let type = d.type, d.problem == nil else { error = d.problem; return }
        do {
            let correction = CaseAILinkCorrection(type: type, from: d.from, to: to, rationale: d.rationale, certainty: d.certainty, validity: d.validity,
                                                  source: d.source, label: d.cleanLabel)
            _ = try await ai.accept(caseID: caseID, proposalID: proposalID, editedText: d.rationale, correction: correction, actor: actor)
            notice = String(localized: "Corrected and accepted: the line is yours; the suggestion is recorded as edited.", bundle: L10n.bundle)
            error = nil
            if let lid = suggestionReview?.current { advanceSuggestionReview(past: lid) }
        } catch {
            KalsmritikoshLog.ui.error("Suggestion not corrected: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not recorded: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    func startSuggestionReview(_ queue: [String]) {
        guard !queue.isEmpty else { notice = String(localized: "No suggestion is waiting.", bundle: L10n.bundle); return }
        suggestionReview = CaseMapSuggestionReview(queue: queue)
        focusSuggestion()
    }

    func endSuggestionReview() { suggestionReview = nil; quickLook = false }

    /// Move on after a decision (the decided line leaves the queue).
    func advanceSuggestionReview(past lid: String) {
        guard var r = suggestionReview else { return }
        if let i = r.queue.firstIndex(of: lid) {
            r.queue.remove(at: i)
            if r.position > i || r.position >= r.queue.count { r.position = max(0, min(r.position, r.queue.count - 1)) }
        } else {
            r.position += 1
        }
        if r.current == nil { suggestionReview = nil; quickLook = false; notice = String(localized: "Every suggestion has been decided or kept for later.", bundle: L10n.bundle); return }
        suggestionReview = r
        focusSuggestion()
    }

    /// Select the current suggestion, centre it, and pin its card open.
    func focusSuggestion() {
        guard let lid = suggestionReview?.current, let l = projection?.link(lid) else { return }
        select(.link(lid))
        if let a = displayPlacements[l.from]?.point, let b = displayPlacements[l.to]?.point,
           let box = CaseMapLayout.bounds(of: [a, b], size: cardSize) {
            setViewport(CaseMapLayout.fit(box, width: canvasSize.width, height: canvasSize.height))
        }
        quickLook = true
    }
}
