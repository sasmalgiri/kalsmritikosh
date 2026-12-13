//
//  ResearchRoutes.swift
//  Kalsmritikosh
//
//  CS5 slices 7 and 8 (Deep Engineering §5, Researcher / Historian and Genealogist).
//
//  Researcher: the systematic-review route (PRISMA flow, GRADE by outcome — `ResearchReview`) stays for assignments that
//  call for it. A distinct ARCHIVAL route records shelf mark, folio, transcription, uncertain readings, citation and the
//  scholar's interpretation. Opening a historical manuscript creates no screening or GRADE obligation.
//
//  Genealogist: the proof argument and research log (no-result searches included) are reused. An outstanding search is
//  linked from a candidate, an event or a source. Dates and places are kept exactly as transcribed, with the historical
//  jurisdiction and any normalised interpretation beside them. An unresolved parentage conflict stays visible in the
//  exported proof or progress report.
//

import Foundation

// MARK: - Researcher

public nonisolated enum ResearchRoute: String, Codable, Sendable {
    case systematicReview, archival
    /// The obligations the route creates. Only a systematic review has screening (PRISMA) and certainty (GRADE) duties.
    public var obligations: [String] {
        switch self {
        case .systematicReview: return ["protocol", "screening", "prismaFlow", "gradeByOutcome"]
        case .archival: return ["shelfMark", "folio", "transcription", "citation"]
        }
    }
}

public nonisolated struct UncertainReading: Codable, Sendable, Equatable {
    /// The passage as transcribed, with the doubtful part marked.
    public let span: String
    public let alternatives: [String]
    public let note: String
}

public nonisolated struct ArchivalItem: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var repository: String
    public var shelfMark: String
    public var folio: String
    /// The transcription exactly as read (never normalised).
    public var transcription: String
    public var uncertain: [UncertainReading]
    public var citation: String
    /// The scholar's interpretation, kept apart from the transcription.
    public var interpretation: String
    /// Form standards §B7 — the structured locator and the editor's interventions (ResearchReporting.swift).
    public var locator: ArchivalLocator?
    public var interventions: [EditorialIntervention]?
}

public nonisolated struct ArchivalResearch: PersonaCaseWork, Equatable {
    public static let studio = "cs5.res.archival"
    public static let personaID = "com.kalsmritikosh.persona.researcher"
    public static let jobID = "res.transcription"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public let route: ResearchRoute
    public var items: [ArchivalItem]
    public var decisions: [PersonaDecision]

    public init(caseID: UUID, title: String, items: [ArchivalItem] = []) {
        self.caseID = caseID; self.title = title; self.route = .archival; self.items = items; self.decisions = []
    }

    /// What is still missing for each item (shelf mark, folio, transcription, citation).
    public var missing: [String] {
        items.flatMap { i -> [String] in
            var m: [String] = []
            if i.shelfMark.isEmpty { m.append("\(i.citation.isEmpty ? i.id.uuidString.prefix(8).description : i.citation): shelf mark") }
            if i.folio.isEmpty { m.append("\(i.shelfMark): folio") }
            if i.transcription.isEmpty { m.append("\(i.shelfMark): transcription") }
            if i.citation.isEmpty { m.append("\(i.shelfMark): citation") }
            m += i.interventionProblems
            return m
        }
    }

    public func markdown() -> String {
        var o = "# " + CaseContextText.text("slice.res.title", "Archival transcription and interpretation") + " — \(title)\n\n"
        if !missing.isEmpty { o += "_" + String(format: CaseContextText.text("slice.common.partial", "Partial: %lld item(s) not yet done."), missing.count) + "_\n\n" }
        for i in items {
            o += "## \(i.repository), \(i.shelfMark), fol. \(i.folio)\n\n"
            if i.locator != nil {
                o += "**" + CaseContextText.text("res.loc.title", "Where to find it") + "**\n\n"
                for (label, value) in i.locatorLines { o += "- \(label): \(value)\n" }
                o += "\n"
            }
            o += "**" + CaseContextText.text("res.verbatim", "Transcription (verbatim, as in the source)") + "**\n\n> \(i.transcription)\n\n"
            if let ivs = i.interventions, !ivs.isEmpty {
                o += "**" + CaseContextText.text("res.iv.title", "Editorial interventions (the editor's, not in the source)") + "**\n\n"
                for v in ivs { o += "- \(v.kind.label): “\(v.asInSource)” → [\(v.reading)]" + (v.note.isEmpty ? "" : " — \(v.note)") + "\n" }
                o += "\n"
            }
            for u in i.uncertain {
                o += "- " + CaseContextText.text("slice.res.uncertain", "Uncertain reading") + ": “\(u.span)” — " + u.alternatives.joined(separator: " / ") + " — \(u.note)\n"
            }
            o += "\n**" + CaseContextText.text("slice.res.citation", "Citation") + ":** \(i.citation)\n\n"
            o += "**" + CaseContextText.text("slice.res.interpretation", "Interpretation (the researcher's, not the source's)") + ":** \(i.interpretation)\n\n"
        }
        return o + PersonaSliceText.decisions(decisions)
    }
}

// MARK: - Genealogist

/// A date or place kept exactly as transcribed, with the historical jurisdiction and an optional normalised reading.
public nonisolated struct TranscribedFact: Codable, Sendable, Equatable {
    public let asWritten: String
    public let historicalJurisdiction: String?
    public let normalized: String?
}

public nonisolated struct GenealogyEvent: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let kind: String
    public let person: String
    public let date: TranscribedFact
    public let place: TranscribedFact
    public let source: String
}

/// An outstanding search, linked from what raised it.
public nonisolated struct OutstandingSearch: Codable, Sendable, Equatable, Identifiable {
    public enum LinkKind: String, Codable, Sendable { case candidate, event, source }
    public var id = UUID()
    public let linkKind: LinkKind
    public let linkedID: String
    public let plan: String
    public var done: Bool = false
}

public nonisolated struct ParentageConflict: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let child: String
    public let candidates: [String]
    public let evidence: String
    public var resolution: String?
    public var isResolved: Bool { !(resolution ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
}

public nonisolated struct GenealogyProofFile: PersonaCaseWork, Equatable {
    public static let studio = "cs5.gen.proof"
    public static let personaID = "com.kalsmritikosh.persona.genealogist"
    public static let jobID = "gen.proof-argument"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var question: String
    /// The research log (reused): every search, those with no result included.
    public var log: [GNSearch]
    public var events: [GenealogyEvent]
    public var outstanding: [OutstandingSearch]
    public var conflicts: [ParentageConflict]
    public var decisions: [PersonaDecision]
    /// Form standards §B8 — the written proof elements (GenealogyProofStandard.swift).
    public var proof: GenealogyProofElements?

    public init(caseID: UUID, title: String, question: String) {
        self.caseID = caseID; self.title = title; self.question = question
        self.log = []; self.events = []; self.outstanding = []; self.conflicts = []; self.decisions = []
    }

    /// The proof argument only when the work product supports it (`proofGaps` empty); otherwise a progress report that
    /// says what is still missing. An unresolved conflict stays visible until resolved.
    public func markdown() -> String {
        let gaps = proofGaps
        let open = conflicts.filter { !$0.isResolved }
        let pending = outstanding.filter { !$0.done }
        let p = proof ?? GenealogyProofElements()
        let heading = gaps.isEmpty ? CaseContextText.text("slice.gen.proof", "Proof argument")
                                   : CaseContextText.text("slice.gen.progress", "Progress report")
        var o = "# \(heading) — \(title)\n\n**" + CaseContextText.text("slice.gen.question", "Research question") + ":** \(question)\n\n"
        if !gaps.isEmpty {
            o += "## " + CaseContextText.text("gen.stillNeeded", "Not yet a proof argument — still needed") + "\n"
            for g in gaps { o += "- \(g)\n" }
            o += "\n"
        }
        if !open.isEmpty {
            o += "## " + CaseContextText.text("slice.gen.conflicts", "Unresolved parentage conflict") + "\n"
            for c in open { o += "- \(c.child): " + c.candidates.joined(separator: " / ") + " — \(c.evidence)\n" }
            o += "\n"
        }
        if !p.researchScope.isEmpty { o += "## " + CaseContextText.text("gen.scope", "Scope and adequacy of the research") + "\n\n\(p.researchScope)\n\n" }
        o += "## " + CaseContextText.text("slice.gen.events", "Events (as transcribed)") + "\n"
        for e in events {
            o += "- \(e.kind), \(e.person): “\(e.date.asWritten)”" + (e.date.normalized.map { " [\($0)]" } ?? "")
                + ", “\(e.place.asWritten)”" + (e.place.historicalJurisdiction.map { " (\($0))" } ?? "") + (e.place.normalized.map { " [\($0)]" } ?? "")
                + " — \(e.source)\n"
        }
        if !p.assertions.isEmpty {
            o += "\n## " + CaseContextText.text("gen.assertions", "Material assertions and their citations") + "\n"
            for a in p.assertions { o += "- \(a.statement) — \(a.citation.isEmpty ? "—" : a.citation)\n" }
        }
        o += "\n## " + CaseContextText.text("slice.gen.log", "Research log") + "\n"
        for s in log { o += "- " + Self.logLine(s) + "\n" }
        if !pending.isEmpty {
            o += "\n## " + CaseContextText.text("slice.gen.outstanding", "Outstanding searches") + "\n"
            for p in pending { o += "- \(p.plan) — " + CaseContextText.text("slice.gen.linkedFrom", "raised from") + " \(p.linkKind.rawValue) \(p.linkedID)\n" }
        }
        if !p.correlation.isEmpty { o += "\n## " + CaseContextText.text("gen.correlation", "Correlation of the evidence") + "\n\n\(p.correlation)\n" }
        let resolved = conflicts.filter(\.isResolved)
        if !resolved.isEmpty {
            o += "\n## " + CaseContextText.text("gen.resolved", "Conflicts resolved") + "\n"
            for c in resolved { o += "- \(c.child): \(c.resolution ?? "")\n" }
        }
        if !p.conclusion.isEmpty { o += "\n## " + CaseContextText.text("gen.conclusion", "Conclusion") + "\n\n\(p.conclusion)\n" }
        return o + PersonaSliceText.decisions(decisions)
    }
}

// MARK: - Individual / Family

public nonisolated struct PaperSent: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let name: String
    public let sentOn: String
    public let via: String
}

/// The other side's process state, as they state it.
public nonisolated enum DisputeExternalState: String, Codable, Sendable {
    case notSent, waitingForReply, replied, closedByThem
    public var label: String {
        switch self {
        case .notSent: return CaseContextText.text("slice.ind.notSent", "Not sent yet")
        case .waitingForReply: return CaseContextText.text("slice.ind.waiting", "Waiting for their reply")
        case .replied: return CaseContextText.text("slice.ind.replied", "They replied")
        case .closedByThem: return CaseContextText.text("slice.ind.closedByThem", "Closed by them")
        }
    }
}

/// What actually happened for the person — recorded independently of the other side's status.
public nonisolated enum DisputePersonalOutcome: String, Codable, Sendable {
    case pending, remedyReceived, partlyReceived, notReceived
    public var label: String {
        switch self {
        case .pending: return CaseContextText.text("slice.ind.pending", "Nothing received yet")
        case .remedyReceived: return CaseContextText.text("slice.ind.received", "What I asked for was received")
        case .partlyReceived: return CaseContextText.text("slice.ind.partly", "Partly received")
        case .notReceived: return CaseContextText.text("slice.ind.notReceived", "Not received")
        }
    }
}

public nonisolated struct HouseholdDocument: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let name: String
    public let member: String
    /// Linked to this dispute (only linked documents go into a shared packet).
    public let linkedToDispute: Bool
    /// Form standards §B9 — the case document it is (so an enclosure can be checked), where the original is kept, and
    /// whether it belongs in the family binder.
    public var sourceVersionID: UUID? = nil
    public var originalLocation: String? = nil
    public var inBinder: Bool? = nil
}

public nonisolated struct PersonalDisputeRecord: PersonaCaseWork, Equatable {
    public static let studio = "cs5.ind.dispute"
    public static let personaID = "com.kalsmritikosh.persona.individual"
    public static let jobID = "ind.fix-it"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var counterparty: String
    public var remedyRequested: String
    public var papersSent: [PaperSent]
    public var externalReference: String?
    public var replyPromisedBy: String?
    public var externalState: DisputeExternalState
    public var personalOutcome: DisputePersonalOutcome
    public var actualResult: String?
    public var documents: [HouseholdDocument]
    public var decisions: [PersonaDecision]
    /// Form standards §B9 — the letter, the refund and the family binder (PersonalLetter.swift).
    public var letter: ComplaintLetter?
    public var refund: RefundTracking?
    public var binder: FamilyBinder?

    /// Short intake: who, what was asked for.
    public init(caseID: UUID, title: String, counterparty: String, remedyRequested: String) {
        self.caseID = caseID; self.title = title; self.counterparty = counterparty; self.remedyRequested = remedyRequested
        self.papersSent = []; self.externalReference = nil; self.replyPromisedBy = nil; self.externalState = .notSent
        self.personalOutcome = .pending; self.actualResult = nil; self.documents = []; self.decisions = []
    }

    /// A portal acknowledgment: its reference, and the waiting state (with the reply date it promises).
    public mutating func acknowledged(reference: String, replyPromisedBy: String?) {
        externalReference = reference
        self.replyPromisedBy = replyPromisedBy
        externalState = .waitingForReply
    }

    /// The documents a shared packet carries: only those linked to this dispute (unrelated household records excluded).
    public var packetDocuments: [HouseholdDocument] { documents.filter(\.linkedToDispute) }

    /// Form standards §B9 — the verified enclosures are cited at their case version, so the issue rechecks them.
    public var sourceReferences: [CaseOutputSourceReference] {
        verifiedEnclosures.compactMap { e in
            documents.first { $0.id == e.documentID }.flatMap { d in d.sourceVersionID.map { CaseOutputSourceReference(sourceVersionID: $0, locator: d.name) } }
        }
    }

    public func markdown() -> String {
        var o = "# \(title)\n\n"
        o += "- " + CaseContextText.text("slice.ind.with", "With") + ": \(counterparty)\n"
        o += "- " + CaseContextText.text("slice.ind.asked", "What I asked for") + ": \(remedyRequested)\n"
        if let r = externalReference { o += "- " + CaseContextText.text("slice.ind.reference", "Their reference") + ": \(r)\n" }
        if let p = replyPromisedBy { o += "- " + CaseContextText.text("slice.ind.promised", "Reply promised by") + ": \(p)\n" }
        o += "- " + CaseContextText.text("slice.ind.theirStatus", "Their status") + ": \(externalState.label)\n"
        o += "- " + CaseContextText.text("slice.ind.myOutcome", "What actually happened for me") + ": \(personalOutcome.label)" + (actualResult.map { " — \($0)" } ?? "") + "\n"
        if !papersSent.isEmpty {
            o += "\n## " + CaseContextText.text("slice.ind.papers", "Papers sent") + "\n"
            for p in papersSent { o += "- \(p.name) — \(p.sentOn), \(p.via)\n" }
        }
        let packet = packetDocuments
        if !packet.isEmpty {
            o += "\n## " + CaseContextText.text("slice.ind.packet", "Documents in this packet") + "\n"
            for d in packet { o += "- \(d.name)\n" }
        }
        return o + PersonaSliceText.decisions(decisions)
    }
}
