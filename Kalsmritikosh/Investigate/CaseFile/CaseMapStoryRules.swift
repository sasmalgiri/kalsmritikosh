//
//  CaseMapStoryRules.swift
//  Kalsmritikosh
//
//  Map story P1–P2 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.3 "Pass A: rules"). The lines the case's own records already
//  prove, drawn without AI and without a network: PURE projection code called from CaseMapProjector.project. Nothing is
//  written; every line names the records it comes from (origins) and, where there is one, the passage (sources).
//
//  R1 every allegation and hypothesis belongs to the case            (partOfCase, case → item)
//  R2 a task with no action contract and no work link is case work   (partOfCase, case → task)
//  R3 a recorded approval is its own card, joined to the payment     (approved, approval → money record)
//  R4 an approver whose name equals a case person's name is NOT linked: a pending "same name only" pairing
//  R5 a case person named in a case document                         (mentions, document → person)
//  R6 a dated event read from a case document that names a case person (involvedIn, person → event)
//  R7 emails between two case people, merged per sender and recipient (communicated; Bcc never shown)
//  R8 a relationship a case document states between two case people  (relatedAs, with the document's verb)
//  R9 an organisation recorded on a person's profile from a source   (memberOf, person → organisation)
//  Names found in the documents that are not people of this case: a few faded "found in documents" cards (never added on
//  their own), the rest counted.
//
//  A rule line is a hint read from the records, never a finding: it says so wherever it is shown.
//

import CryptoKit
import Foundation

/// Map story P2 — what the case's documents say about people, read for exactly the case's documents (bounded, paged).
public nonisolated struct CaseMapLedgerFacts: Sendable, Equatable {
    public struct Entity: Sendable, Hashable {
        public let id: UUID
        public let name: String
        /// The ledger's kind ("person", "organization", "vendor", "client").
        public let kind: String
        public init(id: UUID, name: String, kind: String) { self.id = id; self.name = name; self.kind = kind }
        public var isOrganisation: Bool { kind != "person" }
    }
    public struct Mention: Sendable, Hashable {
        public let id: UUID
        public let entityID: UUID
        public let objectID: UUID
        /// The words as they stand in the document.
        public let surface: String
        public init(id: UUID, entityID: UUID, objectID: UUID, surface: String) {
            self.id = id; self.entityID = entityID; self.objectID = objectID; self.surface = surface
        }
    }
    public struct Event: Sendable, Hashable {
        public let id: UUID
        public let title: String
        public let date: Date
        public let endDate: Date?
        public let objectID: UUID
        public let entityIDs: [UUID]
        public init(id: UUID, title: String, date: Date, endDate: Date?, objectID: UUID, entityIDs: [UUID]) {
            self.id = id; self.title = title; self.date = date; self.endDate = endDate; self.objectID = objectID; self.entityIDs = entityIDs
        }
    }
    public struct Relationship: Sendable, Hashable {
        public let id: UUID
        /// The ledger's relationship kind (`Relationship.Kind` raw value).
        public let kind: String
        public let from: UUID
        public let to: UUID
        public let objectID: UUID
        public init(id: UUID, kind: String, from: UUID, to: UUID, objectID: UUID) {
            self.id = id; self.kind = kind; self.from = from; self.to = to; self.objectID = objectID
        }
    }
    public struct Participant: Sendable, Hashable {
        public let objectID: UUID
        public let entityID: UUID
        /// "from", "sender", "to", "cc" (Bcc and Reply-To are never read for the map).
        public let role: String
        public init(objectID: UUID, entityID: UUID, role: String) { self.objectID = objectID; self.entityID = entityID; self.role = role }
    }
    public var entities: [UUID: Entity] = [:]
    public var mentions: [Mention] = []
    public var events: [Event] = []
    public var relationships: [Relationship] = []
    public var participants: [Participant] = []
    /// What the bounded reads left out, in words ("first 20,000 mentions read; more are in the documents").
    public var notes: [String] = []
    public init() {}
}

public nonisolated enum CaseMapStoryRules {

    /// The words every belongs-to-the-case line carries (the view says the profession's own word for "case").
    public static let belongsText = "Belongs to this case — from the case file"
    /// The faded card's state.
    public static let foundText = "Found in the documents — not a person of this case"
    /// The most "found in documents" cards drawn (the rest are counted).
    public static let foundNamesCap = 12
    /// The most dated events read from the documents drawn as cards (the rest are counted).
    public static let ledgerEventCap = 200
    /// The most sources listed on one merged line (the origins keep every record).
    static let sourcesPerLine = 5

    /// The lookups the projection built for the case's documents.
    struct Context {
        let caseID: UUID
        let caseNode: CaseMapNodeID
        let docForObject: [UUID: CaseMapNodeID]
        let objectForVersion: [UUID: UUID]
        let nameForVersion: [UUID: String]
    }

    /// What the rules drew beyond lines: the names found in the documents and what the bounded reads left out.
    struct Outcome {
        var foundNamesTotal = 0
        var foundNamesDrawn = 0
        /// CS6 — candidates set aside as ordinary words ("Bank transfer", "Bill"), and those a person marked "Not a name".
        var foundNamesSetAside = 0
        var foundNamesMarkedNotNames = 0
        var notes: [String] = []
    }

    static func link(_ ctx: Context, _ type: CaseMapLinkType, _ from: CaseMapNodeID, _ to: CaseMapNodeID, origins: [CaseMapOrigin],
                     sources: [CaseMapSourceRef], by: CaseMapAssertion, review: CaseMapReviewState, status: CaseMapStatus, basis: String,
                     into links: inout [String: CaseMapLink]) -> CaseMapLink? {
        guard from != to, !origins.isEmpty else { return nil }
        let id = CaseMapLink.makeID(type: type, from: from, to: to, origins: origins)
        let l = CaseMapLink(id: id, caseID: ctx.caseID, from: from, to: to, type: type, origins: origins, sources: sources,
                            assertedBy: by, review: review, status: status, basis: basis)
        links[id] = l
        return l
    }

    /// Lower-cased letters and digits, one space between words (how two names are compared — exactly, nothing fuzzy).
    static func normalizedName(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    // MARK: - P1: R1–R4

    static func applyCaseRules(_ input: CaseMapInput, _ ctx: Context, nodes: inout [CaseMapNodeID: CaseMapNode], links: inout [String: CaseMapLink]) {
        let s = input.snapshot
        let caseID = ctx.caseID
        func id(_ k: CaseMapRecordKind, _ u: UUID) -> CaseMapNodeID { CaseMapNodeID(caseID: caseID, kind: k, id: u) }
        guard nodes[ctx.caseNode] != nil else { return }
        let structural = CaseMapAssertion.rule("the case file")
        // R1 — every allegation and hypothesis of the case.
        for a in s.allegations where nodes[id(.allegation, a.id)] != nil {
            _ = link(ctx, .partOfCase, ctx.caseNode, id(.allegation, a.id), origins: [CaseMapOrigin(.allegation, a.id.uuidString)], sources: [],
                     by: structural, review: .notApplicable, status: .recorded(belongsText),
                     basis: "\(a.label) is recorded in this case's file. Belonging to the case says nothing about whether it is true.", into: &links)
        }
        for h in input.hypotheses where h.hypothesis.caseID == caseID && nodes[id(.hypothesis, h.hypothesis.id)] != nil {
            _ = link(ctx, .partOfCase, ctx.caseNode, id(.hypothesis, h.hypothesis.id), origins: [CaseMapOrigin(.hypothesis, h.hypothesis.id.uuidString)],
                     sources: [], by: structural, review: .notApplicable, status: .recorded(belongsText),
                     basis: "Recorded in this case's file as a \(h.hypothesis.kind == .lead ? "lead" : "hypothesis"). A working idea, not a finding.", into: &links)
        }
        // R2 — tasks with no action contract and no work link: work of this case, no question named yet.
        let ledger = input.reportLedger
        let contracted = Set(ledger.contracts.filter { $0.caseID == caseID }.map(\.taskID))
        let worked = Set(ledger.workLinks.filter { $0.caseID == caseID && $0.isActive && $0.workKind == .task }.map(\.workID))
        for t in s.tasks where !contracted.contains(t.task.id) && !worked.contains(t.task.id) && nodes[id(.task, t.task.id)] != nil {
            _ = link(ctx, .partOfCase, ctx.caseNode, id(.task, t.task.id), origins: [CaseMapOrigin(.task, t.task.id.uuidString)], sources: [],
                     by: structural, review: .notApplicable, status: .recorded(belongsText),
                     basis: "Work of this case; no question is named for it yet.", into: &links)
        }
        // R3 / R4 — approvals (v228), as the source states them.
        guard let ml = input.moneyLedger, ml.caseID == caseID else { return }
        let peopleByName = Dictionary(grouping: s.people) { normalizedName($0.name) }
        for a in ml.approvals where a.isActive {
            let nid = id(.approval, a.id)
            let src: [CaseMapSourceRef] = a.sourceVersionID.map { v in
                [CaseMapSourceRef(sourceVersionID: v, objectID: ctx.objectForVersion[v], blockID: a.blockID,
                                  documentName: ctx.nameForVersion[v] ?? a.sourceName, quote: a.quote)]
            } ?? []
            var node = CaseMapNode(id: nid, revision: nil, kind: .approval, title: a.approvedBy,
                                   wording: ["\(a.subjectKind.label): \(a.subject)", a.approvedBy, "Where it is said: \(a.sourceLine())"].joined(separator: "\n"),
                                   status: src.isEmpty ? CaseMapStatus(.unsupported, CaseApprovals.noSource)
                                                       : .recorded("As the source states it — not a finding that it was proper"),
                                   review: .notApplicable, sources: src, author: .investigator(a.recordedBy), recordedAt: a.recordedAt,
                                   eventDate: nil, history: [], changedSourceWarning: nil, isDocumentary: false)
            node.dateText = a.approvedText
            nodes[nid] = node
            if let m = a.moneyRecordID, nodes[id(.moneyRecord, m)] != nil {
                _ = link(ctx, .approved, nid, id(.moneyRecord, m), origins: [CaseMapOrigin(.approval, a.id.uuidString)], sources: src,
                         by: .investigator(a.recordedBy), review: .notApplicable,
                         status: src.isEmpty ? CaseMapStatus(.unsupported, CaseApprovals.noSource) : .recorded("Approval recorded from a document"),
                         basis: "\(a.approvedBy). An approval is what the source records — not a finding that the payment was proper.", into: &links)
            } else {
                _ = link(ctx, .partOfCase, ctx.caseNode, nid, origins: [CaseMapOrigin(.approval, a.id.uuidString)], sources: [],
                         by: structural, review: .notApplicable, status: .recorded(belongsText),
                         basis: "An approval recorded in this case (\(a.subjectKind.label.lowercased()): \(a.subject)).", into: &links)
            }
            // R4 — a name alone is never the same person: the pair waits for a person's decision.
            for p in (peopleByName[normalizedName(a.approver)] ?? []).sorted(by: { $0.id.uuidString < $1.id.uuidString }) where nodes[id(.person, p.id)] != nil {
                _ = link(ctx, .possibleSamePerson, nid, id(.person, p.id),
                         origins: [CaseMapOrigin(.rule, "approver-same-name"), CaseMapOrigin(.approval, a.id.uuidString)], sources: [],
                         by: .rule("same name only"), review: .pendingReview,
                         status: CaseMapStatus(.unassessed, "Same name only — not evidence that the approver is this case person"),
                         basis: "The approver is named “\(a.approver)”, the same name as this case person. A name alone does not make them the same person.",
                         into: &links)
            }
        }
    }

    // MARK: - P2: R5–R9 and names found in the documents

    /// The verb a relationship kind is drawn with; nil: not drawn (a co-occurrence or a mention is not a relationship).
    public static func verb(forRelationship kind: String) -> String? {
        switch kind {
        case "worksWith": return "works with"
        case "sent": return "sent to"
        case "received": return "received from"
        case "paid": return "paid"
        case "contracted": return "contracted with"
        case "partOf": return "part of"
        case "owns": return "owns"
        case "manages": return "manages"
        case "reportsTo": return "reports to"
        case "emailed": return "emailed"
        case "affiliated": return "affiliated with"
        case "other": return "related to"
        default: return nil   // mentioned, co_occurs, event_linked
        }
    }

    static func applyLedgerRules(_ input: CaseMapInput, _ ctx: Context, nodes: inout [CaseMapNodeID: CaseMapNode], links: inout [String: CaseMapLink]) -> Outcome {
        var out = Outcome()
        let s = input.snapshot
        let caseID = ctx.caseID
        func id(_ k: CaseMapRecordKind, _ u: UUID) -> CaseMapNodeID { CaseMapNodeID(caseID: caseID, kind: k, id: u) }
        func docRef(_ object: UUID, quote: String?) -> CaseMapSourceRef {
            CaseMapSourceRef(sourceVersionID: nil, objectID: object, documentName: ctx.docForObject[object].flatMap { nodes[$0]?.title }, quote: quote)
        }
        let fromDocs = CaseMapAssertion.rule("names read from the documents")
        let unchecked = CaseMapStatus(.unassessed, "Read from the document — not checked")

        // R9 — organisations recorded on a person's profile, from a source (one card per organisation name).
        for a in input.personAttributes.sorted(by: { $0.id.uuidString < $1.id.uuidString })
        where a.kind == .organisation && a.origin == .source && a.isActive && nodes[id(.person, a.personID)] != nil {
            let key = normalizedName(a.value)
            guard !key.isEmpty else { continue }
            let org = CaseMapNodeID(caseID: caseID, kind: .personAttribute, recordID: String(CaseFileHash.sha256(key).prefix(32)))
            let src: [CaseMapSourceRef] = a.sourceVersionID.map { v in
                [CaseMapSourceRef(sourceVersionID: v, objectID: ctx.objectForVersion[v], documentName: ctx.nameForVersion[v], quote: a.quote)]
            } ?? []
            if nodes[org] == nil {
                nodes[org] = CaseMapNode(id: org, revision: nil, kind: .organisation, title: a.value, wording: a.line,
                                         status: .recorded("Named on a person's profile, from a source"), review: .notApplicable, sources: src,
                                         author: .investigator(a.recordedBy), recordedAt: a.recordedAt, eventDate: nil, history: [],
                                         changedSourceWarning: nil, isDocumentary: false)
            }
            _ = link(ctx, .memberOf, id(.person, a.personID), org, origins: [CaseMapOrigin(.personAttribute, a.id.uuidString)], sources: src,
                     by: .investigator(a.recordedBy), review: .notApplicable, status: .recorded("As recorded on the profile, from a source"),
                     basis: a.line, into: &links)
        }

        guard let f = input.ledger else { return out }
        out.notes = f.notes
        // Each document entity → the case-person rows linked to it (two rows may name one entity; each gets its line).
        var personsOf: [UUID: [UUID]] = [:]
        for p in s.people { if let e = p.entityID { personsOf[e, default: []].append(p.id) } }
        for k in personsOf.keys { personsOf[k]?.sort { $0.uuidString < $1.uuidString } }
        func persons(_ entity: UUID) -> [CaseMapNodeID] { (personsOf[entity] ?? []).map { id(.person, $0) }.filter { nodes[$0] != nil } }

        // R5 — a case person named in a case document: one line per document and person, every mention its origin.
        var mentionGroups: [String: (doc: CaseMapNodeID, person: CaseMapNodeID, mentions: [CaseMapLedgerFacts.Mention])] = [:]
        // Names that are not people of this case: their mentions, per entity.
        var foundMentions: [UUID: [CaseMapLedgerFacts.Mention]] = [:]
        for m in f.mentions {
            guard let doc = ctx.docForObject[m.objectID] else { continue }
            let ps = persons(m.entityID)
            if ps.isEmpty {
                if f.entities[m.entityID] != nil { foundMentions[m.entityID, default: []].append(m) }
                continue
            }
            for p in ps { mentionGroups["\(doc.key)|\(p.key)", default: (doc, p, [])].mentions.append(m) }
        }
        for key in mentionGroups.keys.sorted() {
            guard let g = mentionGroups[key] else { continue }
            let ms = g.mentions.sorted { $0.id.uuidString < $1.id.uuidString }
            let words = Array(Set(ms.map(\.surface))).sorted().prefix(3).map { "“\($0)”" }.joined(separator: ", ")
            _ = link(ctx, .mentions, g.doc, g.person, origins: ms.map { CaseMapOrigin(.entityMention, $0.id.uuidString) },
                     sources: ms.prefix(sourcesPerLine).map { docRef($0.objectID, quote: $0.surface) }, by: fromDocs, review: .notApplicable,
                     status: unchecked,
                     basis: "The document names \(words) \(ms.count) time(s); this case person is linked to that name. Being named is not evidence of anything else.",
                     into: &links)
        }

        // R6 — dated events read from a case document that name a case person (bounded; the rest counted).
        let events = f.events.filter { ev in ctx.docForObject[ev.objectID] != nil && ev.entityIDs.contains { !persons($0).isEmpty } }
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.id.uuidString < $1.id.uuidString }
        if events.count > ledgerEventCap {
            out.notes.append("\(ledgerEventCap) of \(events.count) dated events read from the documents are drawn; the rest are in the documents' own timelines.")
        }
        for ev in events.prefix(ledgerEventCap) {
            guard let doc = ctx.docForObject[ev.objectID] else { continue }
            let nid = id(.ledgerEvent, ev.id)
            let src = [docRef(ev.objectID, quote: nil)]
            var node = CaseMapNode(id: nid, revision: nil, kind: .event, title: String(ev.title.prefix(80)), wording: ev.title, status: unchecked,
                                   review: .notApplicable, sources: src, author: .rule("dated events read from the documents"), recordedAt: nil,
                                   eventDate: ev.date, history: [], changedSourceWarning: nil, isDocumentary: false)
            node.dateEnd = ev.endDate
            nodes[nid] = node
            _ = link(ctx, .derivedFrom, nid, doc, origins: [CaseMapOrigin(.ledgerEvent, ev.id.uuidString)], sources: src,
                     by: .rule("dated events read from the documents"), review: .notApplicable, status: unchecked,
                     basis: "The event and its date were read from this document. Reading them is not checking them.", into: &links)
            for e in ev.entityIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
                for p in persons(e) {
                    _ = link(ctx, .involvedIn, p, nid, origins: [CaseMapOrigin(.ledgerEvent, ev.id.uuidString)], sources: src,
                             by: .rule("dated events read from the documents"), review: .notApplicable, status: unchecked,
                             basis: "The document names this person in the event. Being named in an event is not taking part in it.", into: &links)
                }
            }
        }

        // R7 — emails between two case people: sender (From / Sender) → each recipient (To / Cc), merged per pair.
        var byMessage: [UUID: [CaseMapLedgerFacts.Participant]] = [:]
        for p in f.participants where ctx.docForObject[p.objectID] != nil { byMessage[p.objectID, default: []].append(p) }
        var pairs: [String: (from: CaseMapNodeID, to: CaseMapNodeID, messages: Set<UUID>)] = [:]
        for (message, ps) in byMessage {
            let senders = Set(ps.filter { $0.role == "from" || $0.role == "sender" }.flatMap { persons($0.entityID) })
            let recipients = Set(ps.filter { $0.role == "to" || $0.role == "cc" }.flatMap { persons($0.entityID) })
            for a in senders { for b in recipients where a != b {
                pairs["\(a.key)|\(b.key)", default: (a, b, [])].messages.insert(message)
            }}
        }
        for key in pairs.keys.sorted() {
            guard let g = pairs[key] else { continue }
            let ms = g.messages.sorted { $0.uuidString < $1.uuidString }
            if var l = link(ctx, .communicated, g.from, g.to, origins: ms.map { CaseMapOrigin(.emailMessage, $0.uuidString) },
                            sources: ms.prefix(sourcesPerLine).map { docRef($0, quote: nil) }, by: .rule("email headers"), review: .notApplicable,
                            status: CaseMapStatus(.unassessed, "Read from the message headers — not checked"),
                            basis: "\(ms.count) message(s) in this case from one to the other (From to To or Cc). Blind copies are never shown.",
                            into: &links) {
                l.verb = "emailed · \(ms.count)"
                links[l.id] = l
            }
        }

        // R8 — relationships the documents state between two case people, with the document's verb.
        var rels: [String: (from: CaseMapNodeID, to: CaseMapNodeID, verb: String, rows: [CaseMapLedgerFacts.Relationship])] = [:]
        for r in f.relationships where ctx.docForObject[r.objectID] != nil {
            guard let verb = verb(forRelationship: r.kind) else { continue }
            for a in persons(r.from) { for b in persons(r.to) where a != b {
                rels["\(a.key)|\(b.key)|\(r.kind)", default: (a, b, verb, [])].rows.append(r)
            }}
        }
        for key in rels.keys.sorted() {
            guard let g = rels[key] else { continue }
            let rows = g.rows.sorted { $0.id.uuidString < $1.id.uuidString }
            if var l = link(ctx, .relatedAs, g.from, g.to, origins: rows.map { CaseMapOrigin(.ledgerRelationship, $0.id.uuidString) },
                            sources: rows.prefix(sourcesPerLine).map { docRef($0.objectID, quote: nil) }, by: fromDocs, review: .notApplicable,
                            status: unchecked,
                            basis: "The document states that one \(g.verb) the other (\(rows.count) time(s)). What a document states is not checked here.",
                            into: &links) {
                l.verb = g.verb
                links[l.id] = l
            }
        }

        // Names found in the documents that are not people of this case: a few faded cards, the rest counted. Never added.
        // CS6 (Deep Engineering §8.5) — candidates only: ordinary words read as names are set aside (counted), and a name a
        // person marked "Not a name" is not drawn (the ledger's entity and mentions are unchanged).
        let caseNames = Set(s.people.map { normalizedName($0.name) })
        let notNames = CaseMapFoundNameReview.notNames(input.dismissals.filter { $0.caseID == caseID })
        var setAside: [String] = []
        let ranked = foundMentions.compactMap { (entity, ms) -> (CaseMapLedgerFacts.Entity, [CaseMapLedgerFacts.Mention], Int)? in
            guard let e = f.entities[entity] else { return nil }
            if notNames.contains(e.id.uuidString.lowercased()) { out.foundNamesMarkedNotNames += 1; return nil }
            if CaseMapFoundNameReview.isOrdinaryWords(e.name) { setAside.append(e.name); return nil }
            return (e, ms, Set(ms.map(\.objectID)).count)
        }.sorted { a, b in
            if a.2 != b.2 { return a.2 > b.2 }
            if a.1.count != b.1.count { return a.1.count > b.1.count }
            if a.0.name.lowercased() != b.0.name.lowercased() { return a.0.name.lowercased() < b.0.name.lowercased() }
            return a.0.id.uuidString < b.0.id.uuidString
        }
        // GUI walk 2026-12-10: one name read twice (once as a person, once as an organisation) was drawn as two "Asha Rao"
        // cards. A name is drawn once — the reading in the most documents — and counted once.
        var seenNames = Set<String>()
        let distinct = ranked.filter { seenNames.insert(normalizedName($0.0.name)).inserted }
        out.foundNamesTotal = distinct.count
        let asideNames = Array(Set(setAside.map { $0.trimmingCharacters(in: .whitespaces) })).sorted()
        out.foundNamesSetAside = asideNames.count
        if !asideNames.isEmpty {
            out.notes.append(CaseContextText.text("workspace.found.setAside", "%lld word(s) the document reader took for names are set aside as ordinary words, not drawn as names: %@.")
                .replacingOccurrences(of: "%lld", with: String(asideNames.count))
                .replacingOccurrences(of: "%@", with: asideNames.prefix(4).map { "“\($0)”" }.joined(separator: ", ") + (asideNames.count > 4 ? "…" : "")))
        }
        for (e, ms, docs) in distinct.prefix(foundNamesCap) {
            let nid = id(.ledgerEntity, e.id)
            let sorted = ms.sorted { $0.id.uuidString < $1.id.uuidString }
            let sameName = caseNames.contains(normalizedName(e.name))
            nodes[nid] = CaseMapNode(id: nid, revision: nil, kind: e.isOrganisation ? .organisation : .person, title: e.name,
                                     wording: "Named in \(docs) document(s) of this case, \(ms.count) time(s)."
                                        + (sameName ? " A person of this case has the same name; a name alone does not make them the same person." : ""),
                                     status: CaseMapStatus(.unassessed, foundText), review: .pendingReview,
                                     sources: sorted.prefix(sourcesPerLine).map { docRef($0.objectID, quote: $0.surface) }, author: fromDocs,
                                     recordedAt: nil, eventDate: nil, history: [], changedSourceWarning: nil, isDocumentary: false)
            out.foundNamesDrawn += 1
            let byDoc = Dictionary(grouping: sorted) { $0.objectID }
            for object in byDoc.keys.sorted(by: { $0.uuidString < $1.uuidString }).prefix(3) {
                guard let doc = ctx.docForObject[object], let dm = byDoc[object] else { continue }
                _ = link(ctx, .mentions, doc, nid, origins: dm.map { CaseMapOrigin(.entityMention, $0.id.uuidString) },
                         sources: dm.prefix(sourcesPerLine).map { docRef($0.objectID, quote: $0.surface) }, by: fromDocs, review: .notApplicable,
                         status: unchecked, basis: "The document names “\(dm.first?.surface ?? e.name)” \(dm.count) time(s). Not a person of this case.",
                         into: &links)
            }
        }
        return out
    }

    /// Whether a map item is a name found in the documents (a faded card, offered to the case with one click).
    public static func isFoundName(_ id: CaseMapNodeID) -> Bool { id.kind == .ledgerEntity }
}
