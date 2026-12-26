//
//  CaseBoard.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S4 · Decide what to check next — the case board: the question, the current
//  position, the missing proof and ONE precise next action (above the fold), then the chronology, people, evidence for
//  and against each finding, conflicting accounts, requests with owners and deadlines, a focused map and an equivalent
//  list. Every action is a deep link by case, record, item and case revision, carrying where to return.
//
//  The ordering rules are the Mac's (SyncCore/CaseDomain/CaseNextRules.swift: which overdue request first; what a
//  question's evidence still lacks). Also here, pure and local (no AI): the page-sequence check that finds a missing page
//  from "Page n of m" lines, and the settlement check that never equates a duplicate invoice with a duplicate payment and
//  checks for a reversal before counting a second debit as a second settlement (the shared §6.2 resolver decides).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

// MARK: - Deep links

nonisolated enum CaseLinkKind: String, Sendable, Codable, Equatable, Hashable { case request, requestItem, finding, conflict, enquiry, evidence, flag, chronology }

/// Where to come back to after following a link (the screen and the record that was focused).
nonisolated struct CaseReturnLocation: Sendable, Codable, Equatable, Hashable { let screen: String; let recordID: UUID? }

nonisolated struct CaseDeepLink: Sendable, Codable, Equatable, Hashable {
    let caseID: UUID
    let kind: CaseLinkKind
    let recordID: UUID
    var itemID: UUID? = nil
    /// The case's context revision when the link was made (a later revision is said on arrival).
    let caseRevision: Int
    var returnTo: CaseReturnLocation? = nil
}

/// What a link opens now.
nonisolated enum CaseLinkTarget: Sendable, Equatable {
    case request(CaseRequestRecord, item: CaseRequestItem?)
    case finding(CaseFindingRecord)
    case conflict(CaseConflictRecord)
    case enquiry(CaseEnquiryRecord)
    case evidence(EvidenceRecord)
    case flag(CaseReviewFlag)
    case chronology(CaseChronologyEntry)
}

nonisolated struct CaseLinkArrival: Sendable, Equatable {
    let target: CaseLinkTarget
    /// The case's context changed since the link was made.
    let caseChanged: Bool
    let returnTo: CaseReturnLocation?
}

// MARK: - Next action and board

nonisolated struct CaseNextAction: Sendable, Equatable {
    enum Kind: String, Sendable, Equatable {
        case reviewChangedSource, overdueRequest, overdueRequests, missingItem, assignEnquiry, readMaterial, recordContrary, approveFinding,
             writeFinding, issueReport, none
    }
    let kind: Kind
    let headline: String
    let reason: String
    /// The record it opens (several, in `orderReason`'s order, for a list).
    let links: [CaseDeepLink]
    let orderReason: String?
}

nonisolated struct BoardMapNode: Sendable, Equatable, Hashable, Identifiable { let id: UUID; let kind: CaseLinkKind; let label: String }

/// What a board link means (3D kit §3 step 1): typed where the generating record is still known.
nonisolated enum BoardMapRelation: String, Sendable, Codable, Equatable, Hashable {
    /// finding → evidence, through one citation (its stance says for, against or context)
    case findingCites
    /// contradiction → evidence, through one account
    case conflictAccount
    /// line of enquiry → the contradiction it follows up
    case enquiryFollows
    /// request → the line of enquiry it serves
    case requestServes
    /// request → evidence, through the request item it was received for
    case requestReceived
    /// chronology entry → evidence, through one citation
    case chronologyCites
}

/// What one edge rests on: the citation, the account, the request item, or the generating record itself.
nonisolated enum BoardMapBasisKind: String, Sendable, Codable, Equatable, Hashable { case citation, account, item, record }

/// Whether reliance on the edge's basis stands: current, or withdrawn because the cited passage's source changed (an
/// open review flag) until a person reviews it.
nonisolated enum BoardMapEdgeStatus: String, Sendable, Codable, Equatable, Hashable { case current, sourceChanged }

/// One typed board link, made where the generating record and its citation, account or item are known. Two citations of
/// the same passage pair stay two edges (keyed by relation, generating record and basis — never by the endpoints).
nonisolated struct BoardMapEdge: Sendable, Equatable, Hashable {
    let from: UUID
    let to: UUID
    let relation: BoardMapRelation
    let basisKind: BoardMapBasisKind
    /// The citation, account (citation) or item ID; the generating record's ID for a record basis.
    let basisID: UUID
    /// The evidence version the basis cites (nil: not a citation).
    var sourceVersion: Int? = nil
    /// Part, locator and span of a cited passage (nil: not a citation).
    var part: Int? = nil
    var locator: CaseLocatorKind? = nil
    var start: Double? = nil
    var end: Double? = nil
    var stance: CaseCitationStance? = nil
    var status: BoardMapEdgeStatus = .current

    /// The stable key of this assertion within the case.
    var key: String { relation.rawValue + "/" + from.uuidString + "/" + basisID.uuidString }

    static func cited(_ from: UUID, _ c: CaseCitation, _ relation: BoardMapRelation, kind: BoardMapBasisKind, flagged: Set<UUID>) -> BoardMapEdge {
        BoardMapEdge(from: from, to: c.evidenceID, relation: relation, basisKind: kind, basisID: c.id, sourceVersion: c.version,
                     part: c.part, locator: c.locator, start: c.start, end: c.end, stance: c.stance,
                     status: flagged.contains(c.id) ? .sourceChanged : .current)
    }
}

/// The case's links as a small graph; the phone shows the neighbourhood of the focused record, the iPad a wider one.
nonisolated struct CaseBoardMap: Sendable, Equatable {
    let nodes: [BoardMapNode]
    let edges: [BoardMapEdge]

    func local(around focus: UUID, depth: Int) -> CaseBoardMap {
        var keep: Set<UUID> = [focus]
        var frontier: Set<UUID> = [focus]
        for _ in 0..<max(depth, 0) {
            var next: Set<UUID> = []
            for e in edges {
                if frontier.contains(e.from) && !keep.contains(e.to) { next.insert(e.to) }
                if frontier.contains(e.to) && !keep.contains(e.from) { next.insert(e.from) }
            }
            keep.formUnion(next); frontier = next
        }
        return CaseBoardMap(nodes: nodes.filter { keep.contains($0.id) }, edges: edges.filter { keep.contains($0.from) && keep.contains($0.to) })
    }
}

nonisolated struct CaseBoard: Sendable, Equatable {
    let caseID: UUID
    /// The case's context revision the board was read at (deep links carry it).
    let caseRevision: Int
    let question: String
    let position: String
    let missingProof: [String]
    let next: CaseNextAction
    let chronology: [CaseChronologyEntry]
    let people: [CasePersonRecord]
    /// Possible same people — suggestions only; a person decides.
    let possibleSamePeople: [[UUID]]
    let findings: [CaseFindingRecord]
    let conflicts: [CaseConflictRecord]
    let requests: [CaseRequestRecord]
    let enquiries: [CaseEnquiryRecord]
    let flags: [CaseReviewFlag]
    let coverage: CaseCoverage
    let pageGaps: [CasePageGap]
    let settlement: [CaseSettlement]
    let map: CaseBoardMap
}

nonisolated struct CaseBoardInput: Sendable {
    let caseID: UUID
    let caseRevision: Int
    let question: String
    let closed: Bool
    let chronology: [CaseChronologyEntry]
    let people: [CasePersonRecord]
    let identity: [CaseIdentityDecision]
    let findings: [CaseFindingRecord]
    let conflicts: [CaseConflictRecord]
    let requests: [CaseRequestRecord]
    let enquiries: [CaseEnquiryRecord]
    let flags: [CaseReviewFlag]
    let coverage: CaseCoverage
    let pageGaps: [CasePageGap]
    let issuedReports: Int
}

nonisolated enum CaseBoardProjection {

    static func make(_ i: CaseBoardInput, now: Date) -> CaseBoard {
        let flagged = Set(i.flags.filter { $0.ownerKind == "chronology" && !$0.closed }.map(\.citationID))
        let settlement = CaseSettlementCheck.check(i.chronology, statementComplete: i.pageGaps.isEmpty && i.coverage.isComplete, flagged: flagged)
        return CaseBoard(caseID: i.caseID, caseRevision: i.caseRevision, question: i.question, position: position(i), missingProof: missingProof(i),
                         next: nextAction(i, now: now), chronology: i.chronology, people: i.people,
                         possibleSamePeople: possibleSame(i.people, decided: i.identity), findings: i.findings, conflicts: i.conflicts,
                         requests: i.requests, enquiries: i.enquiries, flags: i.flags, coverage: i.coverage, pageGaps: i.pageGaps,
                         settlement: settlement, map: map(i))
    }

    static func position(_ i: CaseBoardInput) -> String {
        if i.findings.isEmpty { return ViewerText.text("board.position.none", "No finding yet.") }
        let approved = String(i.findings.filter { $0.status == .approved }.count)
        let draft = String(i.findings.filter { $0.status == .draft || $0.status == .returned }.count)
        let review = String(i.findings.filter { $0.status == .needsReview }.count)
        return ViewerText.format("board.position", "Findings: %1$@ approved, %2$@ in draft, %3$@ to review after a source changed.", approved, draft, review)
    }

    static func missingProof(_ i: CaseBoardInput) -> [String] {
        var out: [String] = []
        for r in i.requests where r.status == .outstanding {
            for item in r.outstandingItems { out.append(ViewerText.format("board.missing.item", "Requested, not received: %1$@", item.label)) }
        }
        for g in i.pageGaps {
            out.append(ViewerText.format("board.missing.page", "%1$@: page %2$@ of %3$@ is not in the case", g.title, String(g.page), String(g.of)))
        }
        for e in i.coverage.limits where e.status != .outOfScope {
            out.append(ViewerText.format("board.missing.read", "%1$@: %2$@ of %3$@ part(s) not read", e.title, String(e.partsTotal - e.partsRead), String(e.partsTotal)))
        }
        for f in i.findings where f.balance != .contraryConsidered {
            out.append(ViewerText.format("board.missing.contrary", "“%1$@”: nothing against it is linked yet", f.question))
        }
        return out
    }

    static func link(_ i: CaseBoardInput, _ kind: CaseLinkKind, _ id: UUID, item: UUID? = nil) -> CaseDeepLink {
        CaseDeepLink(caseID: i.caseID, kind: kind, recordID: id, itemID: item, caseRevision: i.caseRevision, returnTo: CaseReturnLocation(screen: "board", recordID: nil))
    }

    /// The single most pressing action. Order: a changed source → overdue requests (the Mac's order) → partly received
    /// requests → contradictions without an enquiry → material not read → findings lacking contrary evidence → findings
    /// awaiting approval → no finding → issue.
    static func nextAction(_ i: CaseBoardInput, now: Date) -> CaseNextAction {
        if i.closed {
            return CaseNextAction(kind: .none, headline: ViewerText.text("next.closed", "The case is closed."), reason: "", links: [], orderReason: nil)
        }
        if let f = i.flags.first {
            let what = i.findings.first(where: { $0.id == f.ownerID })?.question ?? i.conflicts.first(where: { $0.id == f.ownerID })?.point ?? ""
            return CaseNextAction(kind: .reviewChangedSource, headline: ViewerText.format("next.flag", "Review “%1$@”: its source changed", what),
                                  reason: ViewerText.format("next.flag.reason", "Version %1$@ replaced the passage it cites; both versions are shown.", String(f.newVersion)),
                                  links: [link(i, .flag, f.id)], orderReason: nil)
        }
        let overdue = i.requests.filter { CaseRequestOrder.isOverdue(due: $0.dueAt, outstanding: $0.status == .outstanding, now: now) }
            .sorted { CaseRequestOrder.precedes(dueA: $0.dueAt, missingA: $0.outstandingItems.count, dueB: $1.dueAt, missingB: $1.outstandingItems.count) }
        if overdue.count == 1, let r = overdue.first {
            let item = r.outstandingItems.first
            let headline = item.map { ViewerText.format("next.missing", "Review the missing %1$@", $0.label) }
                ?? ViewerText.format("next.followUp", "Follow up “%1$@”", r.description)
            return CaseNextAction(kind: .overdueRequest, headline: headline,
                                  reason: ViewerText.format("next.overdue.reason", "The request “%1$@” to %2$@ is past its due date.", r.description, r.recipient),
                                  links: [link(i, item == nil ? .request : .requestItem, r.id, item: item?.id)], orderReason: nil)
        }
        if overdue.count > 1 {
            return CaseNextAction(kind: .overdueRequests, headline: ViewerText.format("next.overdueMany", "Review the overdue requests (%1$@)", String(overdue.count)),
                                  reason: overdue.prefix(3).map { "“\($0.description)”" }.joined(separator: ", "),
                                  links: overdue.map { link(i, $0.outstandingItems.isEmpty ? .request : .requestItem, $0.id, item: $0.outstandingItems.first?.id) },
                                  orderReason: ViewerText.text("next.order.requests", "Earliest due date first; on the same date, the request with more items missing first."))
        }
        let partly = i.requests.first { $0.status == .outstanding && !$0.outstandingItems.isEmpty && $0.outstandingItems.count < $0.items.count }
        if let r = partly, let item = r.outstandingItems.first {
            return CaseNextAction(kind: .missingItem, headline: ViewerText.format("next.missing", "Review the missing %1$@", item.label),
                                  reason: ViewerText.format("next.partly.reason", "Part of “%1$@” has arrived.", r.description),
                                  links: [link(i, .requestItem, r.id, item: item.id)], orderReason: nil)
        }
        if let c = i.conflicts.first(where: { $0.status == .awaitingEnquiry }) {
            return CaseNextAction(kind: .assignEnquiry, headline: ViewerText.format("next.enquiry", "Assign a line of enquiry for “%1$@”", c.point),
                                  reason: ViewerText.text("next.enquiry.reason", "Two accounts disagree and nobody is following it up."),
                                  links: [link(i, .conflict, c.id)], orderReason: nil)
        }
        if let e = i.coverage.entries.first(where: { $0.status == .inaccessible || $0.status == .partlyRead }) {
            let part = e.unreadParts.first.map(String.init) ?? "1"
            return CaseNextAction(kind: .readMaterial, headline: ViewerText.format("next.read", "Read or type part %1$@ of “%2$@”", part, e.title),
                                  reason: ViewerText.text("next.read.reason", "It was not read, so nothing in it can be searched or cited yet."),
                                  links: [link(i, .evidence, e.evidenceID)], orderReason: nil)
        }
        if let f = i.findings.first(where: { $0.status != .approved && $0.balance != .contraryConsidered }) {
            return CaseNextAction(kind: .recordContrary, headline: ViewerText.format("next.contrary", "Record what was checked against “%1$@”", f.question),
                                  reason: ViewerText.text("next.contrary.reason", "Absence of a contradiction proves nothing: link what was checked, even if nothing was found."),
                                  links: [link(i, .finding, f.id)], orderReason: nil)
        }
        if let f = i.findings.first(where: { $0.status == .draft || $0.status == .returned }) {
            return CaseNextAction(kind: .approveFinding, headline: ViewerText.format("next.approve", "Have “%1$@” reviewed", f.question),
                                  reason: ViewerText.text("next.approve.reason", "A reviewer approves or returns each finding before a report is issued."),
                                  links: [link(i, .finding, f.id)], orderReason: nil)
        }
        if i.findings.isEmpty {
            return CaseNextAction(kind: .writeFinding, headline: ViewerText.format("next.write", "Write a finding for: %1$@", i.question),
                                  reason: ViewerText.text("next.write.reason", "Link it to the exact passages for and against."), links: [], orderReason: nil)
        }
        if i.issuedReports == 0 {
            return CaseNextAction(kind: .issueReport, headline: ViewerText.text("next.issue", "Issue the report"),
                                  reason: ViewerText.text("next.issue.reason", "Every finding is approved."), links: [], orderReason: nil)
        }
        return CaseNextAction(kind: .none, headline: ViewerText.text("next.none", "Nothing is waiting. Close the case when the work is done."),
                              reason: "", links: [], orderReason: nil)
    }

    /// People whose names fold to the same letters, not yet decided by a person — suggestions only.
    static func possibleSame(_ people: [CasePersonRecord], decided: [CaseIdentityDecision]) -> [[UUID]] {
        var out: [[UUID]] = []
        let keys = people.map { p in CaseStore.fold(p.name).components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.sorted() }
        for a in 0..<people.count {
            for b in (a + 1)..<max(a + 1, people.count) where keys[a] == keys[b] && !keys[a].isEmpty {
                let done = decided.contains { Set([$0.a, $0.b]) == Set([people[a].id, people[b].id]) }
                if !done { out.append([people[a].id, people[b].id]) }
            }
        }
        return out
    }

    /// The board's links, typed at their creation sites (3D kit §3 step 1): finding → evidence via citation, conflict →
    /// evidence via account, enquiry → conflict, request → enquiry, request → evidence via received item, chronology →
    /// evidence via citation. Only edges whose two ends are records of this board are kept, so an item the person may not
    /// open (absent from coverage) leaves no edge, no ID and no count behind.
    static func map(_ i: CaseBoardInput) -> CaseBoardMap {
        var nodes: [BoardMapNode] = []
        var edges: [BoardMapEdge] = []
        let flagged = Set(i.flags.filter { !$0.closed }.map(\.citationID))
        for f in i.findings {
            nodes.append(BoardMapNode(id: f.id, kind: .finding, label: f.question))
            for c in f.citations { edges.append(.cited(f.id, c, .findingCites, kind: .citation, flagged: flagged)) }
        }
        for c in i.conflicts {
            nodes.append(BoardMapNode(id: c.id, kind: .conflict, label: c.point))
            for a in c.accounts { edges.append(.cited(c.id, a, .conflictAccount, kind: .account, flagged: flagged)) }
        }
        for e in i.enquiries {
            nodes.append(BoardMapNode(id: e.id, kind: .enquiry, label: e.action))
            if let c = e.conflictID { edges.append(BoardMapEdge(from: e.id, to: c, relation: .enquiryFollows, basisKind: .record, basisID: e.id)) }
        }
        for r in i.requests {
            nodes.append(BoardMapNode(id: r.id, kind: .request, label: r.description))
            if let e = r.enquiryID { edges.append(BoardMapEdge(from: r.id, to: e, relation: .requestServes, basisKind: .record, basisID: r.id)) }
            for item in r.items {
                if let ev = item.receivedEvidence { edges.append(BoardMapEdge(from: r.id, to: ev, relation: .requestReceived, basisKind: .item, basisID: item.id)) }
            }
        }
        for c in i.chronology {
            nodes.append(BoardMapNode(id: c.id, kind: .chronology, label: c.day + " " + c.what))
            for x in c.citations { edges.append(.cited(c.id, x, .chronologyCites, kind: .citation, flagged: flagged)) }
        }
        // Every item the person may open is a record of the map (as before); hidden items are not in coverage.
        for e in i.coverage.entries { nodes.append(BoardMapNode(id: e.evidenceID, kind: .evidence, label: e.title)) }
        let known = Set(nodes.map(\.id))
        return CaseBoardMap(nodes: nodes, edges: edges.filter { known.contains($0.from) && known.contains($0.to) })
    }
}

// MARK: - Page sequence (a missing page found from the pages' own "Page n of m")

nonisolated struct CasePageGap: Sendable, Equatable { let evidenceID: UUID; let title: String; let page: Int; let of: Int }

nonisolated enum CasePageSequence {
    /// "Page 2 of 3", "page 2/3", "Seite 2 von 3", "p. 2 of 3" — the page number and the total a page states.
    static func stated(_ text: String) -> (page: Int, of: Int)? {
        let pattern = #"(?i)\b(?:page|p\.|seite|página|pagina|pagina)\s*(\d{1,4})\s*(?:of|/|von|de|di|sur)\s*(\d{1,4})\b"#
        guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
        let digits = text[r].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard digits.count >= 2, digits[0] >= 1, digits[0] <= digits[1] else { return nil }
        return (digits[0], digits[1])
    }

    /// Pages a document says it has that are not in it (from the pages that state "n of m").
    static func gaps(evidenceID: UUID, title: String, pageTexts: [String]) -> [CasePageGap] {
        let stated = pageTexts.compactMap(stated)
        guard let total = stated.map(\.of).max() else { return [] }
        let present = Set(stated.map(\.page))
        return (1...total).filter { !present.contains($0) }.map { CasePageGap(evidenceID: evidenceID, title: title, page: $0, of: total) }
    }
}

// MARK: - Settlement check (local arithmetic, no AI)

/// For one invoice reference: how many copies of the invoice, how many debits, how many are reversed — and what that
/// means. Owner instructions 2026-12-15 (3D kit §6.2): the conclusion comes from the shared resolver
/// (SyncCore/CaseDomain/CaseSettlementRule.swift), the same rule the Mac and the map use. A reversal counts only when an
/// authorised, versioned, current citation names the original transaction; this device's chronology records no
/// original-transaction reference yet, so a reversal or refund recorded here stays unresolved (said so in the words).
nonisolated struct CaseSettlement: Sendable, Equatable {
    typealias Conclusion = CaseDuplicatePaymentConclusion
    let reference: String
    let currency: String
    let amount: Decimal
    let invoiceCopies: Int
    let debits: Int
    /// Debits fully reversed by an explicitly linked credit.
    let reversals: Int
    /// Credits of the reference with no supported original (unclassified, unresolved or in review).
    let unclassifiedCredits: Int
    let conclusion: Conclusion
    let ruleVersion: Int
}

nonisolated enum CaseSettlementCheck {
    static func check(_ entries: [CaseChronologyEntry], statementComplete: Bool, flagged: Set<UUID> = []) -> [CaseSettlement] {
        let observations = Self.observations(entries, flagged: flagged)
        let result = CaseSettlementRule.resolve(observations, statementComplete: statementComplete)
        let invoices = entries.compactMap { e -> (reference: String, amount: Decimal, currency: String)? in
            guard e.kind == .invoice, !e.reference.isEmpty, let a = e.amount else { return nil }
            return (e.reference, a, e.currency)
        }
        let checks = CaseSettlementRule.duplicatePayments(invoices: invoices, observations: observations, result: result,
                                                          statementComplete: statementComplete)
        return checks.map { c in
            CaseSettlement(reference: c.reference, currency: c.currency, amount: c.amount, invoiceCopies: c.invoiceCopies,
                           debits: c.debitIDs.count, reversals: c.reversedDebitIDs.count, unclassifiedCredits: c.unresolvedCreditIDs.count,
                           conclusion: c.conclusion, ruleVersion: c.ruleVersion)
        }
    }

    /// The chronology's money lines as ledger observations. Lineage: the first cited passage (two entries citing the same
    /// passage for the same day and amount are one line recorded twice). A line whose cited passage was replaced by a newer
    /// source version (an open review flag) is not current: reliance on it is withdrawn until a person reviews it.
    ///
    /// Schema v5: the line's account and own transaction ID identify it within its statement; a credit's recorded original
    /// becomes a claim the rule tests — the citation of this line that names it (else its first citation), with its source
    /// version, whether the person reading may open it and whether it is still current. The recorded ID alone links nothing.
    static func observations(_ entries: [CaseChronologyEntry], flagged: Set<UUID>) -> [CaseLedgerObservation] {
        entries.compactMap { e -> CaseLedgerObservation? in
            guard CaseMoneyDirection.of(e.kind) != nil else { return nil }
            let lineage = e.citations.first.map { "\($0.evidenceID.uuidString)|\($0.partSHA)|\($0.passageID?.uuidString ?? "")" } ?? ""
            let stale = e.citations.contains { flagged.contains($0.id) }
            return CaseLedgerObservation(id: e.id.uuidString, lineage: lineage, account: e.account, transactionID: e.transactionID, day: e.day,
                                         kind: e.kind, amount: e.amount, currency: e.currency, reference: e.reference,
                                         check: stale ? .stale : .current, original: claim(e, flagged: flagged))
        }
    }

    /// A credit's recorded original as the rule's claim (nil: none recorded).
    static func claim(_ e: CaseChronologyEntry, flagged: Set<UUID>) -> CaseOriginalClaim? {
        let named = e.originalTransactionID
        guard !named.isEmpty else { return nil }
        let naming = e.citations.first { CaseSettlementRule.names($0.quote, named) }
        guard let c = naming ?? e.citations.first else {
            // No citation this person may open: withheld → not authorised; none at all → not versioned.
            return CaseOriginalClaim(transactionID: named, citationID: "", evidenceVersion: nil, authorised: !e.citationsWithheld,
                                     check: .missing, quote: "")
        }
        return CaseOriginalClaim(transactionID: named, citationID: c.id.uuidString, evidenceVersion: c.version, authorised: true,
                                 check: flagged.contains(c.id) ? .stale : .current, quote: c.quote)
    }

    /// An account's arithmetic: opening + credits − debits against the stated closing (exact decimals, one currency).
    static func difference(opening: Decimal, movements: [Decimal], statedClosing: Decimal) -> Decimal {
        statedClosing - movements.reduce(opening, +)
    }
}

/// The board's settlement words (the chronology screen, the board and the 3D map read the same line).
nonisolated enum CaseSettlementWords {
    static func line(_ s: CaseSettlement) -> String {
        let amount = s.currency + " " + FAMoney.format(s.amount, currency: s.currency)
        switch s.conclusion {
        case .settledOnce: return ViewerText.format("settle.once", "%1$@ (%2$@): settled once; %3$@ invoice copy/copies is not a second payment.", s.reference, amount, String(s.invoiceCopies))
        case .secondPaymentUnconfirmed: return ViewerText.format("settle.unconfirmed", "%1$@ (%2$@): one debit found; a second payment is unconfirmed because the statements are incomplete.", s.reference, amount)
        case .secondDebitReversed: return ViewerText.format("settle.reversed", "%1$@ (%2$@): a second debit was reversed; settled once.", s.reference, amount)
        case .secondPaymentMade: return ViewerText.format("settle.twice", "%1$@ (%2$@): two debits and no reversal found.", s.reference, amount)
        case .creditUnresolved: return ViewerText.format("settle.credit.noOriginal", "%1$@ (%2$@): a credit after the second debit is not linked to the debit it returns (it is not classified, or its source does not name the original transaction); its purpose is unresolved.", s.reference, amount)
        case .incomplete: return ViewerText.format("settle.incomplete", "%1$@ (%2$@): %3$@ debit(s) found in the pages present; the statements are incomplete, so whether it was paid, and how often, is unresolved.", s.reference, amount, String(s.debits))
        case .unpaid: return ViewerText.format("settle.unpaid", "%1$@ (%2$@): no debit found.", s.reference, amount)
        }
    }
}
