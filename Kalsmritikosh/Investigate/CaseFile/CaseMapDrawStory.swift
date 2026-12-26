//
//  CaseMapDrawStory.swift
//  Kalsmritikosh
//
//  Map story P5 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.3 "Draw the story"): what one press of "Draw the story" did, in
//  honest counts — PURE, so the sheet's words are testable without a view. Pass A (the rules) needs no AI and no network:
//  the lines the records prove are drawn by the projection itself (CaseMapStoryRules), and the pass reads the case again.
//  Pass B is the case's existing AI assistant (CaseAIAssistService.run with the links task), only when the person pressed the
//  button and only under the case's AI permission; what it returns are suggestions, drawn violet and dashed until a person
//  decides each. No model is named here and no prompt or provider is added.
//

import Foundation
import os

/// Map story P5 — an AI link proposal drawn on the map while it waits for a person.
public nonisolated struct CaseMapSuggestion: Hashable, Sendable {
    public let proposalID: UUID
    /// The case's verifier found at least one passage it cites (else: a model hypothesis, shown only on request).
    public let cited: Bool
    public let uncertainty: String
    public init(proposalID: UUID, cited: Bool, uncertainty: String) { self.proposalID = proposalID; self.cited = cited; self.uncertainty = uncertainty }
}

public nonisolated enum CaseMapDrawStory {

    /// What the AI pass did.
    public enum AIOutcome: Sendable, Equatable {
        /// The AI could not run here (not set up, off in this case, no permission): why. Only the records' lines were drawn.
        case off(String)
        /// The person chose the records' lines only (nothing was sent).
        case rulesOnly
        /// The assistant ran; the proposals it kept (links among them become suggestions on the map).
        case ran(proposals: Int, note: String?)
        /// The run ended without proposals (a provider failure, a refusal…): why. Nothing was kept.
        case failed(String)
    }

    /// The words the sheet says when the AI did not run.
    public static let aiOffLine = "AI is off — only lines your records prove were drawn"
    /// A suggestion's state, and a model hypothesis's (no passage the case's verifier found).
    public static let suggestedText = "Suggested by the AI — not a decision"
    public static let hypothesisText = "Model hypothesis — no passage verified"

    /// Pass B: the case's existing AI assistant with the links task, focused on `focus` (unlinked items; empty: the whole
    /// case). Only called on the person's press. Never throws: an assistant that cannot run says why.
    public static func runAI(_ ai: CaseAIAssistService?, caseID: UUID, focus: [String], actor: String) async -> AIOutcome {
        guard let ai else { return .off("the AI assistant is not available on this Mac now") }
        do {
            let r = try await ai.run(caseID: caseID, task: CaseAIAssistTask(kind: .links, focus: focus, note: "Draw the story"), actor: actor)
            switch r.outcome {
            case .done, .cached:
                var note: String? = r.coverage.map(\.statement)
                if !r.suppressed.isEmpty { note = (note.map { $0 + " " } ?? "") + "\(r.suppressed.count) suggestion(s) you already decided were not offered again." }
                return .ran(proposals: r.proposals.count, note: note)
            case .notRun:
                return .off(r.reason ?? "the AI is not set up")
            case .failed, .refused, .declined, .cancelled:
                return .failed(r.reason ?? "the run ended without suggestions.")
            }
        } catch let e as CaseAIAssistError {
            if case .off = e { return .off("the AI assistant is off in this case") }
            KalsmritikoshLog.app.error("Draw the story: the AI pass did not run: \(e.localizedDescription, privacy: .public)")
            return .failed(e.localizedDescription)
        } catch {
            KalsmritikoshLog.app.error("Draw the story: the AI pass did not run: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }

    /// "What was drawn": every count from the projection the map now shows.
    public struct Summary: Sendable, Equatable {
        public var recordLines = 0
        public var recordBreakdown: [(String, Int)] = []
        public var suggested = 0
        public var suggestedCited = 0
        public var suggestedUncited = 0
        public var namesNotPeople = 0
        public var unreadDocuments = 0
        public var newLines: Set<String> = []
        public var aiOff: String? = nil
        public var aiNote: String? = nil

        public static func == (a: Summary, b: Summary) -> Bool {
            a.recordLines == b.recordLines && a.recordBreakdown.map(\.0) == b.recordBreakdown.map(\.0) && a.recordBreakdown.map(\.1) == b.recordBreakdown.map(\.1)
                && a.suggested == b.suggested && a.suggestedCited == b.suggestedCited && a.suggestedUncited == b.suggestedUncited
                && a.namesNotPeople == b.namesNotPeople && a.unreadDocuments == b.unreadDocuments && a.newLines == b.newLines && a.aiOff == b.aiOff && a.aiNote == b.aiNote
        }

        /// The sheet's lines, in order.
        public var lines: [String] {
            var out: [String] = []
            let parts = recordBreakdown.filter { $0.1 > 0 }.map { "\($0.1) \($0.0)" }.joined(separator: ", ")
            out.append("From your records: \(recordLines) line\(recordLines == 1 ? "" : "s")" + (parts.isEmpty ? "." : " (\(parts))."))
            if let aiOff {
                out.append(CaseMapDrawStory.aiOffLine + " (\(aiOff)).")
            } else {
                out.append("Suggested by the AI: \(suggested) line\(suggested == 1 ? "" : "s") waiting for you (\(suggestedCited) cite a passage, \(suggestedUncited) do not).")
                if let aiNote { out.append(aiNote) }
            }
            var not: [String] = []
            if namesNotPeople > 0 { not.append("\(namesNotPeople) name\(namesNotPeople == 1 ? " is" : "s are") not people of this case") }
            if unreadDocuments > 0 { not.append("\(unreadDocuments) document\(unreadDocuments == 1 ? "" : "s") could not be read") }
            if !not.isEmpty { out.append("Not drawn: " + not.joined(separator: "; ") + ".") }
            if !newLines.isEmpty { out.append("\(newLines.count) of these line\(newLines.count == 1 ? " is" : "s are") new since you pressed the button.") }
            return out
        }
    }

    /// A line the records prove: drawn from a record or a rule, not a person's own link and not an AI suggestion.
    public static func isRecordLine(_ l: CaseMapLink) -> Bool {
        if l.origins.first?.kind == .investigatorLink || l.suggestion != nil { return false }
        if case .model = l.assertedBy { return false }
        return true
    }

    /// The words a record line is counted under.
    static func group(_ l: CaseMapLink) -> String {
        switch l.type {
        case .partOfCase: return "belong to the case"
        case .approved: return "approvals"
        case .mentions, .involvedIn, .communicated, .relatedAs, .memberOf:
            if case .rule = l.assertedBy { return "people in documents" }
            return l.type == .memberOf ? "people in documents" : "evidence"
        case .moneyFrom, .moneyTo, .accountRelation: return "money"
        case .possibleSamePerson, .samePersonDecided: return "same person?"
        case .dependsOn, .requestsEvidenceFor, .receivedInResponseTo: return "work"
        default: return "evidence"
        }
    }

    static let groupOrder = ["belong to the case", "approvals", "people in documents", "money", "evidence", "work", "same person?"]

    /// The summary of what the map shows now; `before` are the line ids shown before the press (what is new is the rest).
    public static func summary(_ p: CaseMapProjection, before: Set<String>, ai: AIOutcome) -> Summary {
        var s = Summary()
        let records = p.links.filter(isRecordLine)
        s.recordLines = records.count
        let counts = Dictionary(grouping: records, by: group).mapValues(\.count)
        s.recordBreakdown = groupOrder.compactMap { g in counts[g].map { (g, $0) } }
        let suggestions = p.links.filter { $0.suggestion != nil && CaseMapStyle.isSuggestion($0) }
        s.suggested = suggestions.count
        s.suggestedCited = suggestions.filter { $0.suggestion?.cited == true }.count
        s.suggestedUncited = s.suggested - s.suggestedCited
        s.namesNotPeople = p.foundNamesTotal
        s.unreadDocuments = p.nodes.filter { $0.id.kind == .document && $0.status.kind == .failed }.count
        s.newLines = Set(p.links.map(\.id)).subtracting(before)
        switch ai {
        case .off(let why): s.aiOff = why
        case .rulesOnly: s.aiOff = "you chose the records' lines only; nothing was sent"
        case .ran(_, let note): s.aiNote = note
        case .failed(let why): s.aiNote = "The AI did not return suggestions this time: \(why) Nothing was kept."
        }
        return s
    }

    /// What the AI is asked about: the items nothing links to yet that a link may point at (never a document key: the
    /// assistant names documents by their number in what it reads), at most 40; empty: the whole case.
    public static func focus(_ p: CaseMapProjection) -> [String] {
        let unlinked = Set(p.unlinked)
        return p.nodes.map(\.id).filter { unlinked.contains($0) && CaseMapRecordKind.linkable.contains($0.kind) && $0.kind != .document }
            .sorted().prefix(40).map(\.key)
    }

    /// The suggestions still waiting, in the order "Review them one by one" steps through (cited first, then by item).
    public static func reviewOrder(_ p: CaseMapProjection, includeUncited: Bool) -> [String] {
        p.links.filter { l in CaseMapStyle.isSuggestion(l) && (includeUncited || l.suggestion?.cited == true) }
            .sorted { a, b in
                let ca = a.suggestion?.cited == true, cb = b.suggestion?.cited == true
                if ca != cb { return ca }
                return (a.from, a.to, a.id) < (b.from, b.to, b.id)
            }
            .map(\.id)
    }
}
