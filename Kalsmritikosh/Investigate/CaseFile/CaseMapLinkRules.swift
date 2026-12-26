//
//  CaseMapLinkRules.swift
//  Kalsmritikosh
//
//  Map story P4 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.4 "Manual editing"): which kinds of line a person may draw by hand
//  between two kinds of record — a PURE table, so the link editor offers only the kinds that make sense for the two ends
//  (a payment is approved by someone; a document supports a question; two people email each other). The write itself still
//  checks the ends belong to the case (CaseMapRepository.addLink); this table only decides what is offered.
//

import Foundation

public nonisolated enum CaseMapLinkRules {

    /// The roles a record plays at one end of a hand-drawn line.
    enum Role: Hashable, Sendable { case question, person, material, statement, event, work, request, money, report }

    static func roles(_ k: CaseMapRecordKind) -> Set<Role> {
        switch k {
        case .caseFile, .allegation, .hypothesis: return [.question]
        case .person: return [.person]
        case .document, .exhibit: return [.material]
        case .interview, .addendum: return [.statement, .material]
        case .journal: return [.event, .material]
        case .task: return [.work]
        case .request: return [.work, .request]
        case .moneyRecord: return [.money, .event]
        case .moneyAccount: return [.money]
        case .report, .reportItem, .reportPoint: return [.report, .material]
        default: return []
        }
    }

    /// What each drawable kind of line joins: (roles at its start, roles at its end).
    struct Ends: Sendable {
        let from: Set<Role>
        let to: Set<Role>
        init(_ from: Set<Role>, _ to: Set<Role>) { self.from = from; self.to = to }
    }
    static let table: [CaseMapLinkType: Ends] = [
        .supports: Ends([.material, .statement, .event, .money, .report], [.question]),
        .challenges: Ends([.material, .statement, .event, .money, .report], [.question]),
        .qualifies: Ends([.material, .statement, .event, .report], [.question, .report]),
        .mentions: Ends([.material, .statement, .event, .report], [.person, .money, .event, .question, .work]),
        .attributedTo: Ends([.material, .statement, .event, .report], [.person]),
        .occurredBefore: Ends([.event, .money, .statement], [.event, .money, .statement]),
        .occurredAfter: Ends([.event, .money, .statement], [.event, .money, .statement]),
        .dependsOn: Ends([.work], [.work]),
        .requestsEvidenceFor: Ends([.work], [.question]),
        .receivedInResponseTo: Ends([.material, .statement], [.request]),
        .derivedFrom: Ends([.material, .statement, .event, .report, .money], [.material, .statement, .report]),
        .supersedes: Ends([.material, .statement, .report], [.material, .statement, .report]),
        .selectedForReport: Ends([.material, .statement, .event, .money], [.report]),
        .approved: Ends([.person], [.money, .work, .event, .question]),
        .communicated: Ends([.person], [.person]),
        .memberOf: Ends([.person], [.person]),
        .relatedAs: Ends([.person], [.person]),
        .involvedIn: Ends([.person], [.event, .money, .statement, .work]),
        // Map story P8 (v230) — the family tree: a parent of a child, two people married or partners.
        .parentOf: Ends([.person], [.person]),
        .spouseOf: Ends([.person], [.person]),
    ]

    /// The kinds of line a person may draw from `from` to `to`, in the order the editor lists them. Empty when the two ends
    /// cannot be joined by hand (the same record, or a record that is not linkable).
    public static func allowed(from: CaseMapRecordKind, to: CaseMapRecordKind) -> [CaseMapLinkType] {
        guard CaseMapRecordKind.linkable.contains(from), CaseMapRecordKind.linkable.contains(to) else { return [] }
        let a = roles(from), b = roles(to)
        return CaseMapLinkType.allCases.filter { t in
            guard t.drawable, let rule = table[t] else { return false }
            return !rule.from.isDisjoint(with: a) && !rule.to.isDisjoint(with: b)
        }
    }

    /// The same for two map items (their records' kinds).
    public static func allowed(from: CaseMapNodeID, to: CaseMapNodeID) -> [CaseMapLinkType] {
        guard from != to else { return [] }
        return allowed(from: from.kind, to: to.kind)
    }

    /// The kind the editor starts on: the first allowed (nil: nothing can be drawn between them).
    public static func suggested(from: CaseMapNodeID, to: CaseMapNodeID) -> CaseMapLinkType? { allowed(from: from, to: to).first }
}

/// Map story P4 — the words for an automatic line (one the app draws from the records): what dismissing it does, and where
/// the record it comes from is corrected. A line is never a record; correcting the record is what changes it.
public nonisolated enum CaseMapRuleLineWords {
    public static let dismissNote = "The line is hidden from the map and counted under it as dismissed, with your reason. Nothing is deleted; the record it comes from is unchanged, and the line can be shown again from that count."

    public static func dismissExplanation(_ l: CaseMapLink, in p: CaseMapProjection) -> String {
        "“\(p.node(l.from)?.title ?? "?") — \(CaseMapStyle.label(l, in: p)) — \(p.node(l.to)?.title ?? "?")”. " + dismissNote
    }

    /// The end of the line that is the record it comes from (to open and correct), if it is on the map.
    public static func recordEnd(_ l: CaseMapLink, in p: CaseMapProjection) -> CaseMapNodeID? {
        for o in l.origins {
            for end in [l.from, l.to] where end.kind == o.kind && end.recordID == o.recordID && p.node(end) != nil { return end }
            if o.kind == .approval {
                let id = CaseMapNodeID(caseID: l.caseID, kind: .approval, recordID: o.recordID)
                if p.node(id) != nil { return id }
            }
        }
        return nil
    }

    /// Where to correct what the line is read from, in plain words.
    public static func whereToCorrect(_ l: CaseMapLink, in p: CaseMapProjection) -> String {
        let kinds = Set(l.origins.map(\.kind))
        if kinds.contains(.approval) && l.type == .possibleSamePerson {
            return "Only the names are the same. Record whether they are the same person in People; the approval itself is edited in Case tools ▸ Money ▸ Who approved it."
        }
        if kinds.contains(.approval) { return "It comes from a recorded approval: edit the approval in Case tools ▸ Money ▸ Who approved it (withdraw it with your reason and record it again)." }
        if kinds.contains(.entityMention) { return "It comes from a name the app read in a document: if this person is linked to the wrong name, change the person's link in People." }
        if kinds.contains(.emailMessage) { return "It comes from the messages' headers: if a person is linked to the wrong name or address, change the person in People." }
        if kinds.contains(.ledgerRelationship) { return "It comes from a relationship read from a document: if a person is linked to the wrong name, change the person in People." }
        if kinds.contains(.ledgerEvent) { return "It comes from a dated event read from a document: record your own chronology entry with the correct date, and dismiss this line." }
        if kinds.contains(.personAttribute) { return "It comes from a line on the person's profile: withdraw or correct that line in People." }
        if kinds.contains(.allegation) || kinds.contains(.hypothesis) || kinds.contains(.task) {
            return "It says the item belongs to this case, from the case file: change or withdraw the item itself (open it at the line's end)."
        }
        return "Change the record it comes from (named under “Comes from”); the line follows."
    }
}

/// Map story P4 — what the link editor holds while a person draws a line by hand (the drag, "Link to another item…", or
/// correcting an AI suggestion). Pure, so what may be saved is testable without a view.
public nonisolated struct CaseMapLinkDraft: Equatable, Sendable {
    public var from: CaseMapNodeID
    public var to: CaseMapNodeID?
    public var type: CaseMapLinkType?
    /// The person's own words on the line (optional, at most 80 characters).
    public var label: String = ""
    public var certainty: CaseMapCertainty = .notStated
    public var validity: CaseMapValidity? = nil
    /// "Where is this said?" — the passage; nil: "None — my own judgement".
    public var source: CaseMapSourceRef? = nil
    /// Why they are linked (required).
    public var rationale: String = ""

    public init(from: CaseMapNodeID, to: CaseMapNodeID? = nil, type: CaseMapLinkType? = nil) {
        self.from = from; self.to = to
        self.type = type ?? to.flatMap { CaseMapLinkRules.suggested(from: from, to: $0) }
    }

    /// The kinds the editor offers for these two ends (every drawable kind while the other end is not chosen).
    public var allowedTypes: [CaseMapLinkType] {
        guard let to else { return CaseMapLinkType.allCases.filter(\.drawable) }
        return CaseMapLinkRules.allowed(from: from, to: to)
    }

    /// Why it cannot be saved yet, in words (nil: it can).
    public var problem: String? {
        guard let to else { return "Choose the other item." }
        guard to != from else { return "A link needs two different items." }
        guard let type else { return allowedTypes.isEmpty ? "These two items cannot be linked by hand." : "Choose the kind of line." }
        guard allowedTypes.contains(type) else { return "A “\(type.label)” line does not join these two kinds of item." }
        if label.trimmingCharacters(in: .whitespacesAndNewlines).count > CaseMapRepository.labelLimit {
            return "The words on the line can be at most \(CaseMapRepository.labelLimit) characters."
        }
        if let v = validity, let a = v.from, let b = v.to, b < a { return "The period ends before it starts." }
        if rationale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Say why they are linked." }
        return nil
    }

    /// The label as it is written (nil when blank).
    public var cleanLabel: String? {
        let t = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
