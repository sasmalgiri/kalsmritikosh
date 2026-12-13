//
//  GenealogyProofStandard.swift
//  Kalsmritikosh
//
//  Form standards §B8 (owner instructions 2026-12-12, Genealogist). The heading "Proof argument" is earned by the work
//  product, never by the absence of open items: a written conclusion, the documented scope and adequacy of the research,
//  a citation for every material assertion, the correlation written out, every conflict resolved, every search classified
//  and none outstanding (the elements the Board for Certification of Genealogists' Genealogical Proof Standard names).
//  Otherwise it is a progress report. A search's result is a structured code with the collection coverage it had —
//  never read from its words, so a negative search written in Hindi is a negative search. The editor, the job's status
//  summary and the output all read the same `proofGaps`.
//

import Foundation

public nonisolated enum GNSearchOutcome: String, Codable, Sendable, CaseIterable {
    /// Searched and found what is recorded.
    case found
    /// Searched the stated coverage and found nothing (a negative search — it counts).
    case negative
    /// Part of the collection could not be searched (damaged, missing years, closed).
    case partial
    public var label: String {
        switch self {
        case .found: return CaseContextText.text("gen.outcome.found", "found")
        case .negative: return CaseContextText.text("slice.gen.noResult", "no result")
        case .partial: return CaseContextText.text("gen.outcome.partial", "partly searched")
        }
    }
}

/// A material assertion of the proof and the citation it rests on.
public nonisolated struct GenealogyAssertion: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var statement: String
    public var citation: String
    public init(statement: String, citation: String) { self.statement = statement; self.citation = citation }
}

/// The written elements of a proof argument.
public nonisolated struct GenealogyProofElements: Codable, Sendable, Equatable {
    /// What was searched and why that research is adequate for the question.
    public var researchScope: String = ""
    public var assertions: [GenealogyAssertion] = []
    /// How the evidence was correlated (independent sources, agreement, disagreement).
    public var correlation: String = ""
    public var conclusion: String = ""
    public init() {}
}

nonisolated public extension GenealogyProofFile {
    private static func blank(_ s: String?) -> Bool { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// What the work still lacks before it is a proof argument (empty: it is one).
    var proofGaps: [String] {
        let p = proof ?? GenealogyProofElements()
        var o: [String] = []
        if log.isEmpty { o.append(CaseContextText.text("gen.gap.noSearch", "No search recorded")) }
        let unclassified = log.filter { $0.outcome == nil }.count
        if unclassified > 0 { o.append(String(format: CaseContextText.text("gen.gap.unclassified", "%lld search result(s) not classified"), unclassified)) }
        let noCoverage = log.filter { $0.outcome != nil && $0.outcome != .found && Self.blank($0.coverage) }.count
        if noCoverage > 0 { o.append(String(format: CaseContextText.text("gen.gap.coverage", "%lld negative or partial search(es) without the coverage searched"), noCoverage)) }
        if Self.blank(p.researchScope) { o.append(CaseContextText.text("gen.gap.scope", "The scope and adequacy of the research are not documented")) }
        if p.assertions.isEmpty { o.append(CaseContextText.text("gen.gap.assertions", "No material assertion recorded with its citation")) }
        let uncited = p.assertions.filter { Self.blank($0.citation) }.count + events.filter { Self.blank($0.source) }.count
        if uncited > 0 { o.append(String(format: CaseContextText.text("gen.gap.uncited", "%lld material assertion(s) without a citation"), uncited)) }
        if Self.blank(p.correlation) { o.append(CaseContextText.text("gen.gap.correlation", "The correlation of the evidence is not written")) }
        let open = conflicts.filter { !$0.isResolved }.count
        if open > 0 { o.append(String(format: CaseContextText.text("slice.open.gen.conflicts", "%lld unresolved parentage conflict(s)"), open)) }
        let pending = outstanding.filter { !$0.done }.count
        if pending > 0 { o.append(String(format: CaseContextText.text("slice.open.gen.outstanding", "%lld outstanding search(es)"), pending)) }
        if Self.blank(p.conclusion) { o.append(CaseContextText.text("gen.gap.conclusion", "No written conclusion")) }
        return o
    }

    var isProofArgument: Bool { proofGaps.isEmpty }

    /// One research-log line: the structured outcome with its coverage — never inferred from the result's words.
    static func logLine(_ s: GNSearch) -> String {
        var o = "\(s.date) · \(s.repository) · \(s.source) — "
        guard let outcome = s.outcome else {
            return o + CaseContextText.text("gen.outcome.unclassified", "result not classified") + (s.result.isEmpty ? "" : " (\(s.result))")
        }
        o += outcome == .found ? s.result : outcome.label + (s.result.isEmpty ? "" : " (\(s.result))")
        if let c = s.coverage, !blank(c) { o += " · " + CaseContextText.text("gen.coverage", "coverage") + ": \(c)" }
        return o
    }
}
