//
//  WorkplaceProcess.swift
//  Kalsmritikosh
//
//  CS5 slice 3 (Deep Engineering §5, HR / Compliance) — reuses the workplace investigation's party roles, allegations,
//  response states and standards. A local term is bound to a concept only when its meaning matches (otherwise it stays a
//  local term, shown as such). The report recipient, the hearing decision-maker and the appeal reviewer are distinct
//  EVENTS with distinct people. A hearing decision recorded by someone else keeps the attributed decision-maker, the
//  recorder and the evidence of authority apart. Each allegation keeps its own outcome.
//

import Foundation

/// The concepts of the workplace process a local term may name.
public nonisolated enum WIConcept: String, Codable, Sendable, CaseIterable {
    case allegation, respondent, complainant, hearing, decisionMaker, appeal, writtenWarning, finding
}

/// A local term bound to a concept — only when the meanings match; otherwise it is kept, unbound.
public nonisolated struct WITermBinding: Codable, Sendable, Equatable {
    public let localTerm: String
    public let concept: WIConcept?
    public let note: String
    /// Binds `localTerm` to `concept` only when the person confirms the meanings match.
    public init(localTerm: String, concept: WIConcept, meaningsMatch: Bool, note: String) {
        self.localTerm = localTerm; self.concept = meaningsMatch ? concept : nil; self.note = note
    }
    public var isBound: Bool { concept != nil }
}

public nonisolated enum WIAllegationOutcome: String, Codable, Sendable, CaseIterable {
    case substantiated, notSubstantiated, partlySubstantiated, inconclusive
    public var label: String {
        switch self {
        case .substantiated: return CaseContextText.text("slice.hr.outcome.substantiated", "Substantiated")
        case .notSubstantiated: return CaseContextText.text("slice.hr.outcome.not", "Not substantiated")
        case .partlySubstantiated: return CaseContextText.text("slice.hr.outcome.partly", "Partly substantiated")
        case .inconclusive: return CaseContextText.text("slice.hr.outcome.inconclusive", "Inconclusive")
        }
    }
}

public nonisolated struct WIAllegationResult: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var allegation: String
    public var outcome: WIAllegationOutcome?
    public var reasoning: String
    public var response: WIResponseState
    public init(allegation: String, response: WIResponseState = .notYetPut) {
        self.allegation = allegation; self.outcome = nil; self.reasoning = ""; self.response = response
    }
}

/// The three process events, each its own record with its own person.
public nonisolated struct WIProcessEvent: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case reportDelivered, hearingDecision, appealReview }
    public var id = UUID()
    public let kind: Kind
    /// The recipient of the report / the decision-maker / the appeal reviewer.
    public let person: String
    /// Who entered the event (may differ from `person`).
    public let recordedBy: String
    /// What shows the person's authority (for a decision recorded by someone else).
    public let authorityEvidence: String?
    public let summary: String
    public let at: Date
}

public nonisolated struct WorkplaceProcessRecord: PersonaCaseWork, Equatable {
    public static let studio = "cs5.hr.process"
    public static let personaID = "com.kalsmritikosh.persona.compliance"
    public static let jobID = "hr.findings-memo"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var standard: WIStandard
    public var allegations: [WIAllegationResult]
    public var terms: [WITermBinding]
    public var events: [WIProcessEvent]
    public var decisions: [PersonaDecision]

    public init(caseID: UUID, title: String, standard: WIStandard, allegations: [WIAllegationResult]) {
        self.caseID = caseID; self.title = title; self.standard = standard; self.allegations = allegations
        self.terms = []; self.events = []; self.decisions = []
    }

    /// Record an event. The report recipient, the hearing decision-maker and the appeal reviewer must be different people;
    /// a decision recorded by someone other than the decision-maker needs the evidence of authority.
    public mutating func add(_ kind: WIProcessEvent.Kind, person: String, recordedBy: String, authorityEvidence: String? = nil,
                             summary: String, at: Date = Date()) throws -> WIProcessEvent {
        let p = person.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.personNeeded", "Name the person.")) }
        let others = events.filter { $0.kind != kind }.map { $0.person.lowercased() }
        if others.contains(p.lowercased()) {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.distinct", "The report recipient, the hearing decision-maker and the appeal reviewer must be different people."))
        }
        if kind == .appealReview, !events.contains(where: { $0.kind == .hearingDecision }) {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.appealFirst", "An appeal reviews a recorded hearing decision; record the decision first."))
        }
        if kind != .reportDelivered, recordedBy.lowercased() != p.lowercased(), (authorityEvidence ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.authority", "A decision recorded by someone else needs the evidence of the decision-maker's authority."))
        }
        let e = WIProcessEvent(kind: kind, person: p, recordedBy: recordedBy, authorityEvidence: authorityEvidence, summary: summary, at: at)
        events.append(e)
        return e
    }

    /// Set one allegation's outcome (each allegation keeps its own).
    public mutating func decide(allegation id: UUID, outcome: WIAllegationOutcome, reasoning: String) throws {
        guard let i = allegations.firstIndex(where: { $0.id == id }) else { throw PersonaWorkError.notFound }
        guard !reasoning.trimmingCharacters(in: .whitespaces).isEmpty else { throw PersonaWorkError.reasonRequired }
        guard allegations[i].response != .notYetPut else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.response", "Put the allegation to the respondent before deciding it."))
        }
        allegations[i].outcome = outcome; allegations[i].reasoning = reasoning
    }

    public func eventLabel(_ k: WIProcessEvent.Kind) -> String {
        switch k {
        case .reportDelivered: return CaseContextText.text("slice.hr.event.report", "Report delivered to")
        case .hearingDecision: return CaseContextText.text("slice.hr.event.hearing", "Hearing decision by")
        case .appealReview: return CaseContextText.text("slice.hr.event.appeal", "Appeal reviewed by")
        }
    }

    public func markdown() -> String {
        var o = "# " + CaseContextText.text("slice.hr.title", "Workplace investigation outcome") + " — \(title)\n\n"
        let undecided = allegations.filter { $0.outcome == nil }.count
        if undecided > 0 { o += "_" + String(format: CaseContextText.text("slice.common.partial", "Partial: %lld item(s) not yet done."), undecided) + "_\n\n" }
        o += "## " + CaseContextText.text("slice.hr.allegations", "Allegations") + "\n"
        for (n, a) in allegations.enumerated() {
            o += "\(n + 1). \(a.allegation) — **\(a.outcome?.label ?? CaseContextText.text("slice.hr.undecided", "Not yet decided"))**"
            if !a.reasoning.isEmpty { o += " — \(a.reasoning)" }
            o += "\n"
        }
        if !terms.isEmpty {
            o += "\n## " + CaseContextText.text("slice.hr.terms", "Local terms") + "\n"
            for t in terms {
                o += "- “\(t.localTerm)”: " + (t.concept.map { CaseContextText.text("slice.hr.boundTo", "same meaning as") + " \($0.rawValue)" }
                                                ?? CaseContextText.text("slice.hr.unbound", "kept as a local term (meaning differs)")) + " — \(t.note)\n"
            }
        }
        if !events.isEmpty {
            o += "\n## " + CaseContextText.text("slice.hr.process", "Process") + "\n"
            for e in events {
                o += "- \(eventLabel(e.kind)) \(e.person)"
                if e.recordedBy != e.person { o += "; " + CaseContextText.text("slice.common.recordedBy", "recorded by") + " \(e.recordedBy)" }
                if let a = e.authorityEvidence { o += "; " + CaseContextText.text("slice.common.authority", "evidence of authority") + ": \(a)" }
                o += " — \(e.summary)\n"
            }
        }
        return o + PersonaSliceText.decisions(decisions)
    }
}
