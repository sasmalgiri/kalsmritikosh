//
//  PersonaSliceStanding.swift
//  Kalsmritikosh
//
//  CS5b — what still holds each slice's work open, in plain words (the "Needs …" of its job's completion line and the
//  blocking states its screen shows). Each slice states its own: documents not yet classified, allegations not yet put
//  or decided, exceptions in a schedule, unexplained prior claims, claims not yet verified, missing archival details,
//  unresolved conflicts and outstanding searches, a reply still awaited. Nothing here decides; it only reads the work.
//

import Foundation

public nonisolated protocol PersonaWorkStanding {
    /// What still holds the work open (empty: nothing).
    var openItems: [String] { get }
    /// True when the open items are exceptions to reconcile (a schedule's figures), not steps still to do.
    var openItemsAreExceptions: Bool { get }
}

nonisolated public extension PersonaWorkStanding {
    var openItemsAreExceptions: Bool { false }
}

extension PrivilegeReview: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        var o: [String] = []
        if remaining > 0 { o.append(String(format: CaseContextText.text("slice.open.law.unclassified", "%lld document(s) not yet classified"), remaining)) }
        let flagged = items.filter(\.furtherReview).count
        if flagged > 0 { o.append(String(format: CaseContextText.text("slice.open.law.flagged", "%lld document(s) flagged for further review"), flagged)) }
        if redactedCopies.contains(where: { !$0.validated }) { o.append(CaseContextText.text("slice.law.copyInvalid", "Outgoing redacted copy FAILED validation")) }
        return o
    }
}

extension WorkplaceProcessRecord: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        var o: [String] = []
        let notPut = allegations.filter { $0.response == .notYetPut }.count
        if notPut > 0 { o.append(String(format: CaseContextText.text("slice.open.hr.notPut", "%lld allegation(s) not yet put to the respondent"), notPut)) }
        let undecided = allegations.filter { $0.outcome == nil }.count
        if undecided > 0 { o.append(String(format: CaseContextText.text("slice.open.hr.undecided", "%lld allegation(s) not yet decided"), undecided)) }
        return o
    }
}

extension ForensicScheduleRecord: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        exceptions.map { e in (lines.first { $0.id == e.lineID }.map { "\($0.date) \($0.payee) “\($0.amountAsWritten)”: " } ?? "") + e.label }
    }
    public var openItemsAreExceptions: Bool { true }
}

extension SIUReferralRecord: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        let n = indicators.count
        return n > 0 ? [String(format: CaseContextText.text("slice.open.siu.indicators", "%lld prior claim(s) unexplained — an indicator for review"), n)] : []
    }
}

extension FactCheckStory: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        let n = claims.filter { $0.status != .verified }.count
        var o = n > 0 ? [String(format: CaseContextText.text("slice.open.jrn.claims", "%lld claim(s) not verified"), n)] : []
        o += permissionGaps
        return o
    }
}

extension ArchivalResearch: nonisolated PersonaWorkStanding {
    public var openItems: [String] { missing }
}

extension GenealogyProofFile: nonisolated PersonaWorkStanding {
    /// Form standards §B8 — the same gaps the editor and the output read.
    public var openItems: [String] { proofGaps }
}

extension PersonalDisputeRecord: nonisolated PersonaWorkStanding {
    public var openItems: [String] {
        var o: [String] = []
        switch externalState {
        case .notSent: o.append(DisputeExternalState.notSent.label)
        case .waitingForReply:
            o.append(DisputeExternalState.waitingForReply.label + (replyPromisedBy.map { " — " + CaseContextText.text("slice.ind.promised", "Reply promised by") + " \($0)" } ?? ""))
        case .replied, .closedByThem: break
        }
        if DisputeExternalState.closureLeavesOpen(externalState, personalOutcome) {
            o.append(DisputeExternalState.closedByThem.label + " — " + personalOutcome.label)
        }
        // Form standards §B9 — an unpaid refund stays open whatever their portal says; a missing enclosure is flagged.
        if let r = refundLine { o.append(r) }
        for e in missingEnclosures {
            let n = documents.first { $0.id == e.documentID }?.name ?? "—"
            o.append(String(format: CaseContextText.text("ind.preview.missing", "Not enclosed: %@ — not found in the case"), n))
        }
        return o
    }
}

/// One saved slice work as its job's completion reads it: the specific work (id, case, revision), what holds it open,
/// and the latest decision on it.
public nonisolated struct PersonaWorkSnapshot: Sendable, Equatable {
    public let workID: UUID
    public let caseID: UUID
    public let jobID: String
    public let title: String
    public let revision: Int
    public let openItems: [String]
    public let openItemsAreExceptions: Bool
    public let latestDecision: PersonaDecision?
    public init(workID: UUID, caseID: UUID, jobID: String, title: String, revision: Int, openItems: [String], openItemsAreExceptions: Bool,
                latestDecision: PersonaDecision?) {
        self.workID = workID; self.caseID = caseID; self.jobID = jobID; self.title = title; self.revision = revision
        self.openItems = openItems; self.openItemsAreExceptions = openItemsAreExceptions; self.latestDecision = latestDecision
    }
}

nonisolated public extension PersonaWorkSnapshot {
    /// The investigator slice's job (its product is an enquiry opened from a contradiction, worked to a disposition).
    static let investigatorJobID = "inv.contradiction-gap"

    /// The investigator's slice as its job reads it: the newest enquiry of the register opened from a contradiction. Open
    /// while it has open actions, items still missing from a linked request, or no disposition; its disposition (decided
    /// by, recorded by) is the decision. The revision counts the enquiry's recorded steps (actions and returns).
    static func investigator(caseID: UUID, register: [CaseEnquiry], fromContradiction: Set<UUID>) -> PersonaWorkSnapshot? {
        guard let e = register.last(where: { fromContradiction.contains($0.id) }) else { return nil }
        var open: [String] = []
        let openActions = e.openActionCount
        if openActions > 0 { open.append(String(format: CaseContextText.text("procout.openActions", "%lld open action(s)"), openActions)) }
        let missing = e.actions.flatMap(\.missingItems)
        if !missing.isEmpty { open.append(CaseContextText.text("procout.missing", "still missing") + ": " + missing.joined(separator: ", ")) }
        if e.isOpen && openActions == 0 { open.append(CaseContextText.text("slice.open.inv.disposition", "the enquiry's disposition is not yet recorded")) }
        let decision = e.disposition.map {
            PersonaDecision(id: $0.id, kind: .decided, decidedBy: $0.decidedBy ?? $0.actor, recordedBy: $0.actor, reason: $0.reason ?? "", at: $0.recordedAt)
        }
        let steps = 1 + e.actions.count + e.actions.compactMap(\.latestRevision).reduce(0, +)
        return PersonaWorkSnapshot(workID: e.id, caseID: caseID, jobID: investigatorJobID, title: e.question, revision: steps,
                                   openItems: e.isOpen ? open : [], openItemsAreExceptions: false, latestDecision: e.isOpen ? nil : decision)
    }
}
