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
//  checks for a reversal before counting a second debit as a second settlement.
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

nonisolated struct BoardMapEdge: Sendable, Equatable, Hashable { let from: UUID; let to: UUID }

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
        let settlement = CaseSettlementCheck.check(i.chronology, statementComplete: i.pageGaps.isEmpty && i.coverage.isComplete)
        return CaseBoard(caseID: i.caseID, question: i.question, position: position(i), missingProof: missingProof(i),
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

    static func map(_ i: CaseBoardInput) -> CaseBoardMap {
        var nodes: [BoardMapNode] = []
        var edges: [BoardMapEdge] = []
        var evidence: Set<UUID> = []
        for f in i.findings {
            nodes.append(BoardMapNode(id: f.id, kind: .finding, label: f.question))
            for c in f.citations { edges.append(BoardMapEdge(from: f.id, to: c.evidenceID)); evidence.insert(c.evidenceID) }
        }
        for c in i.conflicts {
            nodes.append(BoardMapNode(id: c.id, kind: .conflict, label: c.point))
            for a in c.accounts { edges.append(BoardMapEdge(from: c.id, to: a.evidenceID)); evidence.insert(a.evidenceID) }
        }
        for e in i.enquiries {
            nodes.append(BoardMapNode(id: e.id, kind: .enquiry, label: e.action))
            if let c = e.conflictID { edges.append(BoardMapEdge(from: e.id, to: c)) }
        }
        for r in i.requests {
            nodes.append(BoardMapNode(id: r.id, kind: .request, label: r.description))
            if let e = r.enquiryID { edges.append(BoardMapEdge(from: r.id, to: e)) }
            for item in r.items { if let ev = item.receivedEvidence { edges.append(BoardMapEdge(from: r.id, to: ev)); evidence.insert(ev) } }
        }
        for c in i.chronology {
            nodes.append(BoardMapNode(id: c.id, kind: .chronology, label: c.day + " " + c.what))
            for x in c.citations { edges.append(BoardMapEdge(from: c.id, to: x.evidenceID)); evidence.insert(x.evidenceID) }
        }
        for e in i.coverage.entries { evidence.insert(e.evidenceID) }
        for e in i.coverage.entries where evidence.contains(e.evidenceID) { nodes.append(BoardMapNode(id: e.evidenceID, kind: .evidence, label: e.title)) }
        return CaseBoardMap(nodes: nodes, edges: edges)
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

/// For one invoice reference: how many copies of the invoice, how many debits, how many reversals — and what that means.
nonisolated struct CaseSettlement: Sendable, Equatable {
    enum Conclusion: String, Sendable, Equatable {
        /// One debit settles the invoice; a second copy of the invoice is not a second payment.
        case settledOnce
        /// More invoice copies than settled debits, and the statements are incomplete: a second payment is unconfirmed.
        case secondPaymentUnconfirmed
        /// A second debit was made and reversed: settled once.
        case secondDebitReversed
        /// A second debit stands (no reversal found).
        case secondPaymentMade
        /// A credit after the second debit is not classified: its purpose is unresolved.
        case creditUnresolved
        /// No debit found.
        case unpaid
    }
    let reference: String
    let currency: String
    let amount: Decimal
    let invoiceCopies: Int
    let debits: Int
    let reversals: Int
    let unclassifiedCredits: Int
    let conclusion: Conclusion
}

nonisolated enum CaseSettlementCheck {
    static func check(_ entries: [CaseChronologyEntry], statementComplete: Bool) -> [CaseSettlement] {
        let invoices = entries.filter { $0.kind == .invoice && !$0.reference.isEmpty && $0.amount != nil }
        let refs = Array(Set(invoices.map(\.reference))).sorted()
        return refs.compactMap { ref -> CaseSettlement? in
            guard let inv = invoices.first(where: { $0.reference == ref }), let amount = inv.amount else { return nil }
            let same = entries.filter { $0.reference == ref && $0.currency == inv.currency && $0.amount == amount }
            let copies = same.filter { $0.kind == .invoice }.count
            let debits = same.filter { $0.kind == .payment }.count
            let reversals = same.filter { $0.kind == .reversal || $0.kind == .refund }.count
            let credits = same.filter { $0.kind == .receipt || $0.kind == .unclassified }.count
            let settled = debits - reversals
            let c: CaseSettlement.Conclusion
            if debits == 0 { c = .unpaid }
            else if debits > 1 && credits > 0 && settled > 1 { c = .creditUnresolved }
            else if debits > 1 && settled <= 1 { c = .secondDebitReversed }
            else if debits > 1 { c = .secondPaymentMade }
            else if copies > 1 && !statementComplete { c = .secondPaymentUnconfirmed }
            else { c = .settledOnce }
            return CaseSettlement(reference: ref, currency: inv.currency, amount: amount, invoiceCopies: copies, debits: debits,
                                  reversals: reversals, unclassifiedCredits: credits, conclusion: c)
        }
    }

    /// An account's arithmetic: opening + credits − debits against the stated closing (exact decimals, one currency).
    static func difference(opening: Decimal, movements: [Decimal], statedClosing: Decimal) -> Decimal {
        statedClosing - movements.reduce(opening, +)
    }
}
