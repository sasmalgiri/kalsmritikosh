//
//  ViewerSpatialAdapter.swift
//  KalsmritikoshViewer
//
//  Owner instructions 2026-12-15, 3D kit §2 (KalsmritikoshViewer rows), §3 step 1, §5 iPad/iPhone, §6 — the live 3D map on
//  the iPhone and iPad.
//
//  The adapter (this part is plain logic; it is also compiled into the Mac test target):
//    • Built through the AUTHORISED board only (`CaseStore.board`, the actor's role checked; findings, contradictions and
//      chronology already as this person reads them; restricted evidence absent from coverage and page gaps). The
//      renderer never enumerates the store. Restricted evidence (health and sensitive family papers, a restricted
//      record's items, a protected source — the 2fc51349 rules) is therefore never a record, a link end, a count, a
//      search row, a restored selection or an exported line of the map.
//    • Typed links from the board (BoardMapEdge, enriched where it is made): finding → evidence via citation, conflict →
//      evidence via account, enquiry → conflict, request → enquiry, request → evidence via received item, chronology →
//      evidence via citation — each with its relation, direction, basis (citation / account / item / record), source
//      version, part and status. A citation whose source changed (an open review flag) is unresolved: reliance withdrawn.
//    • What the board knows is missing, with its basis: an outstanding request item ("asks for", unresolved) and a page
//      the pages' own numbering says is absent ("expects", unresolved). Nothing is invented.
//    • Money through the shared settlement rule (CaseSettlementRule): debits, credits and references from the chronology;
//      a credit → debit link only when the rule linked them; the net movement only when the rule computed one, with the
//      lines it covers. This device's chronology records no original-transaction reference yet, so a reversal here stays
//      unresolved and says why.
//    • Stable compound IDs (case / record kind / record ID; links: case / relation / generating record / basis ID).
//    • Scope token: case + revision (context revision) + permission epoch (role and the person's hidden-item set, as a
//      digest) + filter generation (the shared dependency digest of everything shown), so a role change, an access change
//      or a changed basis invalidates the scene, labels, pick table and the trace.
//    • Actions by the current role, as CaseDeepLinks resolved by `CaseStore.resolve` with the person's role at the moment
//      of opening (reauthorised before a source opens; a later revision is said on arrival).
//  The screen (iOS only, below): iPhone — a full-screen scene with Back, Fit and a compact View menu and a bottom panel
//  (title, status, reason, Trace, Open source; expands for the passage place and actions), 44-point controls, the map's
//  one-finger orbit leaves the screen's leading edge to the system back gesture. iPad — the inspector beside the scene in
//  regular width, the bottom panel in a narrow split view, the selection kept across width changes; pointer and touch.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

// MARK: - Targets and actions

/// The phone record behind a 3D item.
nonisolated struct ViewerSpatialTarget: Sendable, Equatable, Hashable {
    let kind: CaseLinkKind
    let recordID: UUID
    var itemID: UUID? = nil
}

nonisolated enum ViewerSpatialActionKind: String, Sendable, Equatable { case openRecord, openSource, reviewChange }

/// One action offered for a selected item: what it opens, as a deep link the store resolves with the person's role.
nonisolated struct ViewerSpatialAction: Sendable, Equatable, Identifiable {
    let kind: ViewerSpatialActionKind
    let link: CaseDeepLink
    var id: String { kind.rawValue }
}

/// The snapshot for one board read, with its reverse lookup and the role it was read with.
nonisolated struct ViewerSpatialMapping: Sendable, Equatable {
    let snapshot: SpatialSnapshot
    let caseID: UUID
    let caseRevision: Int
    let role: CaseAccessRole
    /// Record items → their phone records; link items → their generating record.
    let records: [SpatialID: ViewerSpatialTarget]
    /// Link items → the board edge they draw (nil for derived links: gaps, references, money).
    let edges: [SpatialID: BoardMapEdge]
    /// Link items → the evidence a link's basis cites (opened by Open source).
    let sources: [SpatialID: UUID]
    /// Open review flags by the citation they flag.
    let flags: [UUID: UUID]

    func link(_ kind: CaseLinkKind, _ id: UUID, item: UUID? = nil, from: SpatialID) -> CaseDeepLink {
        CaseDeepLink(caseID: caseID, kind: kind, recordID: id, itemID: item, caseRevision: caseRevision,
                     returnTo: CaseReturnLocation(screen: "map3d", recordID: records[from]?.recordID))
    }

    /// The actions this person's role allows for an item (nothing for an item outside the snapshot).
    func actions(for id: SpatialID) -> [ViewerSpatialAction] {
        guard role.operations.contains(.read), snapshot.node(id) != nil || snapshot.link(id) != nil else { return [] }
        var out: [ViewerSpatialAction] = []
        if let t = records[id] { out.append(ViewerSpatialAction(kind: .openRecord, link: link(t.kind, t.recordID, item: t.itemID, from: id))) }
        if let ev = sources[id] { out.append(ViewerSpatialAction(kind: .openSource, link: link(.evidence, ev, from: id))) }
        let mayReview = !role.operations.isDisjoint(with: [.review, .work])
        if mayReview, let e = edges[id], e.status == .sourceChanged, let flag = flags[e.basisID] {
            out.append(ViewerSpatialAction(kind: .reviewChange, link: link(.flag, flag, from: id)))
        }
        return out
    }

    /// Does this (freshly read) mapping still permit opening `link` for the item `id`? A link taken from an earlier read —
    /// before a role change, an access change or a changed basis — opens only if the same action is offered now.
    func permits(_ link: CaseDeepLink, for id: SpatialID) -> Bool {
        guard snapshot.node(id) != nil || snapshot.link(id) != nil else { return false }
        return actions(for: id).contains { $0.link.kind == link.kind && $0.link.recordID == link.recordID && $0.link.itemID == link.itemID }
    }

    /// The deep link Open source follows for an origin key of the selected item (its evidence, never another item).
    func source(for key: OriginKey, selected: SpatialID?) -> CaseDeepLink? {
        guard let s = selected else { return nil }
        if let ev = sources[s] { return link(.evidence, ev, from: s) }
        if let t = records[s], t.kind == .evidence, key.recordID == t.recordID.uuidString { return link(.evidence, t.recordID, from: s) }
        return nil
    }
}

// MARK: - The adapter

nonisolated enum ViewerSpatialAdapter {

    static func nodeID(_ caseID: UUID, _ kind: String, _ id: UUID, sub: String? = nil) -> SpatialID {
        SpatialID(caseID: caseID.uuidString, originType: kind, recordID: id.uuidString, sub: sub)
    }

    static func linkID(_ caseID: UUID, _ relation: String, _ from: UUID, _ basis: String) -> SpatialID {
        SpatialID(caseID: caseID.uuidString, originType: "link." + relation, recordID: from.uuidString, sub: basis)
    }

    /// The permission epoch: the role and the person's hidden-item set, as a stable digest (never the IDs themselves).
    static func epoch(role: CaseAccessRole, hidden: Set<String>) -> Int {
        SpatialEvidenceRules.digest([role.rawValue, "|"] + hidden.sorted())
    }

    static func kind(_ k: CaseLinkKind) -> SpatialKind {
        switch k {
        case .finding: return .evidencePart
        case .conflict: return .question
        case .enquiry: return .event
        case .request: return .document
        case .evidence: return .document
        case .chronology: return .event
        case .flag, .requestItem: return .unknown
        }
    }

    static func moneyKind(_ k: FAKind) -> SpatialKind? { SpatialEvidenceRules.moneyKind(k) }

    static func radius(_ k: SpatialKind) -> Double {
        switch k {
        case .account: return 46
        case .question, .gap: return 37
        case .debit, .credit, .sourceSet: return 36
        default: return 34
        }
    }

    /// Everything one board read gives the map. Throws only if the board's records cannot form a valid snapshot (a
    /// duplicate or dangling identity) — the screen then shows the list, never a wrong map.
    static func mapping(_ b: CaseBoard, role: CaseAccessRole, epoch: Int, focus: UUID?, selected: SpatialID? = nil) throws -> ViewerSpatialMapping {
        var build = Build(board: b)
        build.boardRecords()
        build.boardLinks()
        build.gaps()
        build.money()
        let nodes = place(build.nodes, links: build.links, focus: focus.flatMap { build.nodeOf[$0] })
        let scope = ScopeToken(caseID: b.caseID.uuidString, revision: "r\(b.caseRevision)", permissionEpoch: epoch,
                               filterGeneration: SpatialEvidenceRules.dependencyDigest(nodes: nodes, links: build.links))
        let keep = selected.flatMap { s in nodes.contains { $0.id == s } || build.links.contains { $0.id == s } ? s : nil }
        let snap = try SpatialSnapshot(scope: scope, nodes: nodes, links: build.links, selected: keep)
        var flags: [UUID: UUID] = [:]
        for f in b.flags where !f.closed { flags[f.citationID] = f.id }
        return ViewerSpatialMapping(snapshot: snap, caseID: b.caseID, caseRevision: b.caseRevision, role: role, records: build.records,
                                    edges: build.edges, sources: build.sources, flags: flags)
    }

    /// Radial placement around the focus (its component first), components side by side; depth lanes per source family;
    /// a bounded collision pass. The same board gives the same layout.
    static func place(_ drafts: [SpatialNode], links: [SpatialLink], focus: SpatialID?) -> [SpatialNode] {
        let pairs = links.map { ($0.from, $0.to) }
        var plane = SpatialLayout.radial(nodes: drafts.map(\.id), links: pairs, focus: focus)
        let radii = Dictionary(uniqueKeysWithValues: drafts.map { ($0.id, $0.radius) })
        plane = SpatialLayout.separate(plane, radii: radii)
        let depth = SpatialLayout.depthLanes(drafts)
        return drafts.map { n in
            var m = n
            let q = plane[n.id] ?? .zero
            m.placement = SpatialPlacement(u: q.x, v: q.y, depth: depth[n.id] ?? 0)
            return m
        }
    }

    /// The working set while one board is read.
    struct Build {
        let board: CaseBoard
        var nodes: [SpatialNode] = []
        var links: [SpatialLink] = []
        var nodeOf: [UUID: SpatialID] = [:]
        var records: [SpatialID: ViewerSpatialTarget] = [:]
        var edges: [SpatialID: BoardMapEdge] = [:]
        var sources: [SpatialID: UUID] = [:]
        var seen = Set<SpatialID>()
        var caseID: UUID { board.caseID }

        init(board: CaseBoard) { self.board = board }

        mutating func addNode(_ n: SpatialNode, record: ViewerSpatialTarget?) {
            guard seen.insert(n.id).inserted else { return }
            nodes.append(n)
            if let record { records[n.id] = record }
        }

        mutating func addLink(_ l: SpatialLink, record: ViewerSpatialTarget?, source: UUID?) {
            guard nodes.contains(where: { $0.id == l.from }), nodes.contains(where: { $0.id == l.to }) else { return }
            guard seen.insert(l.id).inserted else { return }
            links.append(l)
            if let record { records[l.id] = record }
            if let source { sources[l.id] = source }
        }

        // Records of the board (only what the person may read; unsupported kinds are a neutral solid with their label).
        mutating func boardRecords() {
            let chronology = Dictionary(uniqueKeysWithValues: board.chronology.map { ($0.id, $0) })
            let coverage = Dictionary(board.coverage.entries.map { ($0.evidenceID, $0) }, uniquingKeysWith: { a, _ in a })
            for n in board.map.nodes {
                let sid = ViewerSpatialAdapter.nodeID(caseID, n.kind.rawValue, n.id)
                nodeOf[n.id] = sid
                var k = ViewerSpatialAdapter.kind(n.kind)
                var subtitle = ViewerSpatialWords.kind(n.kind)
                var state = SpatialNodeState.established
                var reason = ""
                var group: String?
                var currency: String?
                var origin = OriginKey(type: n.kind.rawValue, recordID: n.id.uuidString)
                switch n.kind {
                case .finding:
                    let f = board.findings.first { $0.id == n.id }
                    if f?.status == .needsReview { state = .held }
                    reason = f.map { ViewerSpatialWords.finding($0.status) } ?? ""
                case .conflict:
                    let c = board.conflicts.first { $0.id == n.id }
                    if c?.status != .resolved { state = .open }
                    reason = c.map { ViewerSpatialWords.conflict($0.status) } ?? ""
                case .request:
                    let r = board.requests.first { $0.id == n.id }
                    reason = r.map(ViewerSpatialWords.request) ?? ""
                case .evidence:
                    if let e = coverage[n.id] {
                        origin = OriginKey(type: "evidence", recordID: n.id.uuidString, version: "v\(e.version)")
                        if e.status == .partlyRead || e.status == .inaccessible { state = .held }
                        reason = ViewerSpatialWords.coverage(e.status)
                    }
                    group = n.id.uuidString
                case .chronology:
                    if let e = chronology[n.id] {
                        if let mk = ViewerSpatialAdapter.moneyKind(e.kind) { k = mk; currency = e.currency.isEmpty ? nil : e.currency }
                        if let a = e.amount, !e.currency.isEmpty { subtitle += " · " + e.currency + " " + FAMoney.format(a, currency: e.currency) }
                        group = e.citations.first?.evidenceID.uuidString
                        let flagged = Set(board.flags.filter { !$0.closed }.map(\.citationID))
                        if e.citations.contains(where: { flagged.contains($0.id) }) {
                            state = .held; reason = ViewerSpatialWords.sourceChanged
                        }
                    }
                default:
                    break
                }
                let node = SpatialNode(id: sid, kind: k, title: n.label, subtitle: subtitle, state: state, origins: [origin],
                                       placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: ViewerSpatialAdapter.radius(k),
                                       sourceGroup: group, currency: currency, reason: reason)
                addNode(node, record: ViewerSpatialTarget(kind: n.kind, recordID: n.id))
            }
        }

        // The board's typed links (made where the generating record and its basis are known).
        mutating func boardLinks() {
            for e in board.map.edges {
                guard let from = nodeOf[e.from], let to = nodeOf[e.to] else { continue }
                let sid = ViewerSpatialAdapter.linkID(caseID, e.relation.rawValue, e.from, e.basisID.uuidString)
                let current = e.status == .current
                let basis = OriginKey(type: e.basisKind.rawValue, recordID: e.basisID.uuidString,
                                      version: e.sourceVersion.map { "v\($0)" }, locator: e.part.map { "part \($0)" })
                let link = SpatialLink(id: sid, from: from, to: to, relation: ViewerSpatialWords.relation(e), directed: true,
                                       state: current ? .established : .unresolved, basis: [basis],
                                       reason: current ? "" : ViewerSpatialWords.sourceChanged, basisText: ViewerSpatialWords.basis(e))
                let generating = board.map.nodes.first { $0.id == e.from }
                let target = generating.map { ViewerSpatialTarget(kind: $0.kind, recordID: $0.id) }
                let cites = e.basisKind == .citation || e.basisKind == .account || e.basisKind == .item
                addLink(link, record: target, source: cites ? e.to : nil)
                edges[sid] = e
            }
        }

        // What the board knows is missing, each with its basis: an outstanding request item, a page the numbering expects.
        mutating func gaps() {
            for r in board.requests where r.status == .outstanding {
                guard let from = nodeOf[r.id] else { continue }
                for item in r.outstandingItems {
                    let sid = ViewerSpatialAdapter.nodeID(caseID, CaseLinkKind.requestItem.rawValue, item.id)
                    let node = SpatialNode(id: sid, kind: .gap, title: item.label, subtitle: ViewerSpatialWords.kind(.requestItem),
                                           state: .missing, origins: [OriginKey(type: "requestItem", recordID: item.id.uuidString)],
                                           placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: 37, parent: from,
                                           reason: ViewerSpatialWords.requested)
                    addNode(node, record: ViewerSpatialTarget(kind: .requestItem, recordID: r.id, itemID: item.id))
                    let lid = ViewerSpatialAdapter.linkID(caseID, "requestAsks", r.id, item.id.uuidString)
                    let link = SpatialLink(id: lid, from: from, to: sid, relation: ViewerSpatialWords.asks, directed: true, state: .unresolved,
                                           basis: [OriginKey(type: "item", recordID: item.id.uuidString)], reason: ViewerSpatialWords.requested,
                                           basisText: ViewerSpatialWords.itemBasis(item.label))
                    addLink(link, record: ViewerSpatialTarget(kind: .request, recordID: r.id), source: nil)
                }
            }
            for g in board.pageGaps {
                guard let from = nodeOf[g.evidenceID] else { continue }
                let sub = "\(g.page)of\(g.of)"
                let sid = ViewerSpatialAdapter.nodeID(caseID, "pageGap", g.evidenceID, sub: sub)
                let words = ViewerSpatialWords.pageGap(g)
                let node = SpatialNode(id: sid, kind: .gap, title: ViewerSpatialWords.pageTitle(g), subtitle: g.title, state: .missing,
                                       origins: [OriginKey(type: "pageSequence", recordID: g.evidenceID.uuidString, locator: "page \(g.page) of \(g.of)")],
                                       placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: 37,
                                       sourceGroup: g.evidenceID.uuidString, parent: from, reason: words)
                addNode(node, record: ViewerSpatialTarget(kind: .evidence, recordID: g.evidenceID))
                let lid = ViewerSpatialAdapter.linkID(caseID, "pageExpected", g.evidenceID, sub)
                let link = SpatialLink(id: lid, from: from, to: sid, relation: ViewerSpatialWords.expects, directed: true, state: .unresolved,
                                       basis: [OriginKey(type: "pageSequence", recordID: g.evidenceID.uuidString, locator: "page \(g.page) of \(g.of)")],
                                       reason: words, basisText: ViewerSpatialWords.numbering(g))
                addLink(link, record: ViewerSpatialTarget(kind: .evidence, recordID: g.evidenceID), source: nil)
            }
        }

        // Money through the shared settlement rule.
        mutating func money() {
            let flagged = Set(board.flags.filter { !$0.closed }.map(\.citationID))
            let observations = CaseSettlementCheck.observations(board.chronology, flagged: flagged)
            guard !observations.isEmpty else { return }
            let complete = board.pageGaps.isEmpty && board.coverage.isComplete
            let result = CaseSettlementRule.resolve(observations, statementComplete: complete)
            references()
            for r in result.credits {
                guard let id = UUID(uuidString: r.creditID), let credit = nodeOf[id] else { continue }
                if let cl = SpatialEvidenceRules.creditLink(r), let oid = UUID(uuidString: cl.original), let debit = nodeOf[oid] {
                    let verb = cl.verb
                    let lid = ViewerSpatialAdapter.linkID(caseID, "settlement", id, cl.original)
                    let basis = r.basisIDs.map { OriginKey(type: "settlementRule", recordID: $0, version: "rule v\(r.ruleVersion)") }
                    let link = SpatialLink(id: lid, from: credit, to: debit, relation: ViewerSpatialWords.credit(verb), directed: true,
                                           state: .established, basis: basis, featured: true,
                                           basisText: ViewerSpatialWords.ruleBasis(r.ruleVersion))
                    addLink(link, record: ViewerSpatialTarget(kind: .chronology, recordID: id), source: nil)
                    if verb == .reverses { markReversal(credit) }
                } else {
                    annotate(credit, ViewerSpatialWords.credit(r))
                }
            }
            // Only movements of money that has an amount and a currency (a dated entry without an amount moves nothing).
            for m in result.movements where !m.currency.isEmpty && (m.grossDebit != 0 || m.credits != 0) {
                let line = ViewerSpatialWords.movement(m)
                for o in observations where o.currency == m.currency {
                    if let id = UUID(uuidString: o.id), let sid = nodeOf[id] { annotate(sid, line) }
                }
            }
        }

        /// A reference shared by money lines is one record (a reference only — never an invoice document).
        mutating func references() {
            var refs: [String: [CaseChronologyEntry]] = [:]
            for e in board.chronology where !e.reference.isEmpty && (CaseMoneyDirection.of(e.kind) != nil || e.kind == .invoice) {
                refs[e.reference, default: []].append(e)
            }
            for ref in refs.keys.sorted() {
                let sid = SpatialID(caseID: caseID.uuidString, originType: "reference", recordID: ref)
                let node = SpatialNode(id: sid, kind: .invoiceReference, title: ref, subtitle: ViewerSpatialWords.referenceKind,
                                       state: .established, origins: [OriginKey(type: "reference", recordID: ref)],
                                       placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: 34, reason: ViewerSpatialWords.referenceOnly)
                addNode(node, record: nil)
                for e in refs[ref] ?? [] {
                    guard let from = nodeOf[e.id] else { continue }
                    let lid = ViewerSpatialAdapter.linkID(caseID, "references", e.id, ref)
                    let link = SpatialLink(id: lid, from: from, to: sid, relation: ViewerSpatialWords.references, directed: true,
                                           state: .established, basis: [OriginKey(type: "record", recordID: e.id.uuidString)],
                                           basisText: ViewerSpatialWords.recordBasis)
                    addLink(link, record: ViewerSpatialTarget(kind: .chronology, recordID: e.id), source: nil)
                }
            }
        }

        mutating func annotate(_ id: SpatialID, _ words: String) {
            guard let i = nodes.firstIndex(where: { $0.id == id }), !words.isEmpty else { return }
            let n = nodes[i]
            let reason = n.reason.isEmpty ? words : n.reason + " · " + words
            nodes[i] = SpatialNode(id: n.id, kind: n.kind, title: n.title, subtitle: n.subtitle, state: n.state, origins: n.origins,
                                   placement: n.placement, radius: n.radius, sourceGroup: n.sourceGroup, parent: n.parent,
                                   currency: n.currency, reason: reason, detail: n.detail, disputed: n.disputed)
        }

        /// The shared settlement rule found this credit to be an explicitly supported full reversal (its model only).
        mutating func markReversal(_ id: SpatialID) {
            guard let i = nodes.firstIndex(where: { $0.id == id }) else { return }
            let n = nodes[i]
            nodes[i] = SpatialNode(id: n.id, kind: n.kind, title: n.title, subtitle: n.subtitle, state: n.state, origins: n.origins,
                                   placement: n.placement, radius: n.radius, sourceGroup: n.sourceGroup, parent: n.parent,
                                   currency: n.currency, reason: n.reason, detail: .supportedReversal, disputed: n.disputed)
        }
    }
}

// MARK: - Reading it from the store (one authorised board read)

extension CaseStore {

    /// The 3D map of a case as this person may read it now: the board (role checked), the role, and the permission epoch
    /// of the person's hidden items. Nothing else is read.
    func spatialMap(_ caseID: UUID, as actor: CaseActor, focus: UUID?, selected: SpatialID? = nil, now: Date = Date()) -> CaseOutcome<ViewerSpatialMapping> {
        let read = board(caseID, as: actor, now: now)
        guard case .available(let b) = read else { return .unavailable(read.unavailable ?? CaseUnavailable(reason: .notPermitted, intended: nil)) }
        return outcome(caseID.uuidString) {
            let role = try require(.read, actor, caseID)
            let hidden = try hiddenEvidence(try ledger(), caseID, from: actor)
            let epoch = ViewerSpatialAdapter.epoch(role: role, hidden: hidden)
            return try ViewerSpatialAdapter.mapping(b, role: role, epoch: epoch, focus: focus, selected: selected)
        }
    }
}

// MARK: - Size classes (model level)

/// Where the selected item's details go: beside the scene (iPad, regular width, wide enough for the map to stay usable)
/// or in the bottom panel (iPhone, and iPad in a narrow split view). The selection itself is kept outside the layout, so
/// crossing 620 points never loses it.
nonisolated enum ViewerSpatialLayout: Equatable {
    case inspector
    case panel

    static let inspectorWidth = 320.0

    static func of(width: Double, regular: Bool) -> ViewerSpatialLayout {
        regular && width - inspectorWidth >= 620 ? .inspector : .panel
    }
}

/// The screen's case-independent state: what is selected and whether the panel is expanded. Width changes never touch it;
/// a new board read keeps the selection only while the item is still in the snapshot.
nonisolated struct ViewerSpatialSession: Equatable {
    var selected: SpatialID?
    var expanded = false

    mutating func apply(_ mapping: ViewerSpatialMapping) {
        guard let s = selected else { return }
        if mapping.snapshot.node(s) == nil && mapping.snapshot.link(s) == nil { selected = nil; expanded = false }
    }
}

// MARK: - Words

nonisolated enum ViewerSpatialWords {

    static func kind(_ k: CaseLinkKind) -> String {
        switch k {
        case .finding: return ViewerText.text("map3d.kind.finding", "Finding")
        case .conflict: return ViewerText.text("map3d.kind.conflict", "Contradiction")
        case .enquiry: return ViewerText.text("map3d.kind.enquiry", "Line of enquiry")
        case .request: return ViewerText.text("map3d.kind.request", "Request")
        case .evidence: return ViewerText.text("map3d.kind.evidence", "Source")
        case .chronology: return ViewerText.text("map3d.kind.chronology", "Chronology entry")
        case .flag: return ViewerText.text("map3d.kind.flag", "Review flag")
        case .requestItem: return ViewerText.text("map3d.kind.requestItem", "Requested item")
        }
    }

    static var referenceKind: String { ViewerText.text("map3d.kind.reference", "Reference") }
    static var referenceOnly: String { ViewerText.text("map3d.reason.reference", "A reference only — not an invoice document.") }
    static var sourceChanged: String { ViewerText.text("map3d.reason.sourceChanged", "The cited source changed; reliance is withdrawn until a person reviews it.") }
    static var requested: String { ViewerText.text("map3d.reason.requested", "Requested, not received.") }
    static var asks: String { ViewerText.text("map3d.rel.asks", "Asks for") }
    static var expects: String { ViewerText.text("map3d.rel.expects", "Expects") }
    static var references: String { ViewerText.text("map3d.rel.references", "References") }
    static var recordBasis: String { ViewerText.text("map3d.basis.record", "The record itself") }

    static func relation(_ e: BoardMapEdge) -> String {
        switch e.relation {
        case .findingCites:
            switch e.stance {
            case .contradicts?: return ViewerText.text("map3d.rel.contradicts", "Contradicted by")
            case .context?: return ViewerText.text("map3d.rel.context", "Context from")
            default: return ViewerText.text("map3d.rel.supports", "Supported by")
            }
        case .conflictAccount: return ViewerText.text("map3d.rel.account", "Account in")
        case .enquiryFollows: return ViewerText.text("map3d.rel.follows", "Follows up")
        case .requestServes: return ViewerText.text("map3d.rel.serves", "Requested for")
        case .requestReceived: return ViewerText.text("map3d.rel.received", "Received as")
        case .chronologyCites: return ViewerText.text("map3d.rel.records", "Recorded in")
        }
    }

    static func basis(_ e: BoardMapEdge) -> String {
        let place = ViewerText.format("map3d.place", "version %1$@, part %2$@", String(e.sourceVersion ?? 0), String(e.part ?? 0))
        switch e.basisKind {
        case .citation: return ViewerText.format("map3d.basis.citation", "Citation, %1$@", place)
        case .account: return ViewerText.format("map3d.basis.account", "Account, %1$@", place)
        case .item: return ViewerText.text("map3d.basis.item", "The request item it was received for")
        case .record: return recordBasis
        }
    }

    static func itemBasis(_ label: String) -> String { ViewerText.format("map3d.basis.requestItem", "Request item “%1$@”", label) }

    static func numbering(_ g: CasePageGap) -> String {
        ViewerText.format("map3d.basis.numbering", "The pages' own numbering (page %1$@ of %2$@)", String(g.page), String(g.of))
    }

    static func pageTitle(_ g: CasePageGap) -> String { ViewerText.format("map3d.pageTitle", "Page %1$@", String(g.page)) }

    static func pageGap(_ g: CasePageGap) -> String {
        ViewerText.format("map3d.reason.pageGap", "The pages say there are %1$@; page %2$@ is not in the case.", String(g.of), String(g.page))
    }

    static func ruleBasis(_ v: Int) -> String {
        ViewerText.format("map3d.basis.rule", "Settlement rule %1$@: an authorised, current citation names the original transaction", String(v))
    }

    static func credit(_ v: SpatialEvidenceRules.CreditVerb) -> String {
        switch v {
        case .reverses: return ViewerText.text("map3d.rel.reverses", "Reverses")
        case .partlyReverses: return ViewerText.text("map3d.rel.partlyReverses", "Partly reverses")
        case .refunds: return ViewerText.text("map3d.rel.refunds", "Refunds")
        }
    }

    /// Why a credit is not linked to a debit (said on the credit; no link is drawn).
    static func credit(_ r: CaseCreditResolution) -> String {
        switch r.reason {
        case .sourceNotCurrent, .citationNotCurrent:
            return ViewerText.text("map3d.reason.creditStale", "Its source is not current: reliance is withdrawn and it is not reassigned to another debit.")
        case .conflictingRecords, .duplicateOriginalID, .exceedsOriginal:
            return ViewerText.text("map3d.reason.creditReview", "Recorded in conflicting ways or beyond the original: sent to review.")
        case .ordinaryReceipt:
            return ViewerText.text("map3d.reason.receipt", "An ordinary receipt, not a reversal.")
        case .notClassified:
            return ViewerText.text("map3d.reason.creditUnclassified", "Not classified yet: its purpose is unresolved.")
        case .originalNotFound, .originalInOtherAccount, .accountNotStated, .currencyDiffers, .amountUnreadable:
            return ViewerText.text("map3d.reason.originalUnmatched", "Its source names the transaction it returns, but no single debit with that ID in the same account and currency is recorded here, so which debit it returns is unresolved.")
        default:
            return ViewerText.text("map3d.reason.noOriginal", "No authorised, current source on this device names the transaction it returns, so which debit it returns is unresolved.")
        }
    }

    static func movement(_ m: CaseMoneyMovement) -> String {
        let cur = m.currency
        // A movement without a currency shows the figure alone (was "Debits  0" with a double space).
        func amount(_ d: Decimal) -> String { cur.isEmpty ? FAMoney.format(d, currency: cur) : cur + " " + FAMoney.format(d, currency: cur) }
        if let net = m.netDebit {
            return ViewerText.format("map3d.money.netLines", "Net debit %1$@ (lines: %2$@): debits %3$@, credits %4$@.",
                                     amount(net), String(m.population.count), amount(m.grossDebit), amount(m.credits))
        }
        let why = m.blockers.isEmpty ? ViewerText.text("map3d.money.block.incomplete", "the statements are incomplete") : blocker(m.blockers[0])
        return ViewerText.format("map3d.money.noNet", "Debits %1$@ in the lines present; the net movement is not worked out: %2$@.", amount(m.grossDebit), why)
    }

    static func blocker(_ b: CaseMoneyBlocker) -> String {
        switch b {
        case .missingPart, .unreadPart: return ViewerText.text("map3d.money.block.incomplete", "the statements are incomplete")
        case .sourceNotCurrent: return ViewerText.text("map3d.money.block.source", "a line's source is not current")
        case .conflictingLine: return ViewerText.text("map3d.money.block.conflict", "a line is recorded in two ways")
        case .unclassifiedLine: return ViewerText.text("map3d.money.block.unclassified", "a line is not classified")
        case .unreadableAmount: return ViewerText.text("map3d.money.block.amount", "an amount cannot be read exactly")
        }
    }

    static func finding(_ s: CaseFindingStatus) -> String {
        switch s {
        case .draft: return ViewerText.text("map3d.finding.draft", "Draft")
        case .needsReview: return ViewerText.text("map3d.finding.needsReview", "To review: a cited source changed")
        case .approved: return ViewerText.text("map3d.finding.approved", "Approved by a reviewer")
        case .returned: return ViewerText.text("map3d.finding.returned", "Returned by the reviewer")
        }
    }

    static func conflict(_ s: CaseConflictStatus) -> String {
        switch s {
        case .awaitingEnquiry: return ViewerText.text("map3d.conflict.awaiting", "Nobody is following it up yet")
        case .enquiryOpen: return ViewerText.text("map3d.conflict.open", "A line of enquiry is open")
        case .revisit: return ViewerText.text("map3d.conflict.revisit", "To revisit: a source changed")
        case .resolved: return ViewerText.text("map3d.conflict.resolved", "Resolved")
        }
    }

    static func request(_ r: CaseRequestRecord) -> String {
        switch r.status {
        // Release gaps 2026-12-18: a count after a colon reads right in every language (was "item(s)").
        case .outstanding: return ViewerText.format("map3d.request.outstandingCount", "Not received yet: %1$@", String(r.outstandingItems.count))
        case .fulfilled: return ViewerText.text("map3d.request.fulfilled", "Fulfilled")
        case .withdrawn: return ViewerText.text("map3d.request.withdrawn", "Withdrawn")
        }
    }

    static func coverage(_ s: CaseCoverageStatus) -> String {
        switch s {
        case .read: return ViewerText.text("map3d.coverage.read", "Read")
        case .partlyRead: return ViewerText.text("map3d.coverage.partly", "Partly read")
        case .inaccessible: return ViewerText.text("map3d.coverage.notRead", "Not read")
        case .outOfScope: return ViewerText.text("map3d.coverage.outOfScope", "Outside the scope")
        }
    }

    static func action(_ k: ViewerSpatialActionKind) -> String {
        switch k {
        case .openRecord: return ViewerText.text("map3d.action.open", "Open record")
        case .openSource: return ViewerText.text("map3d.openSource", "Open source")
        case .reviewChange: return ViewerText.text("map3d.action.review", "Review the changed source")
        }
    }
}

// MARK: - The screen (iPhone and iPad)

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI

/// "Open 3D map" under the small one-hop (iPhone) / two-hop (iPad) summary, with the local flag on; the summary, its list
/// and ordinary deep linking are unchanged.
struct ViewerSpatialMapLink: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let focus: UUID
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var fullScreen = false

    var body: some View {
        if SpatialMapFeature.isEnabled() {
            if sizeClass == .regular {
                // Owner 2026-12-17: on iPad the 3D map opens full screen (the whole display, the inspector beside it); Done
                // returns to the case.
                Button(ViewerText.text("map3d.open", "Open 3D map")) { fullScreen = true }
                    .accessibilityIdentifier("map3d.open")
                    .fullScreenCover(isPresented: $fullScreen) {
                        NavigationStack {
                            ViewerSpatialMapScreen(workspace: workspace, caseID: caseID, focus: focus)
                                .toolbar {
                                    ToolbarItem(placement: .cancellationAction) {
                                        Button(ViewerText.text("map3d.done", "Done")) { fullScreen = false }
                                            .accessibilityIdentifier("map3d.done")
                                    }
                                }
                        }
                    }
            } else {
                NavigationLink(ViewerText.text("map3d.open", "Open 3D map")) {
                    // iPhone: the pushed page takes the whole screen (no tab bar under the map).
                    ViewerSpatialMapScreen(workspace: workspace, caseID: caseID, focus: focus)
                        .toolbar(.hidden, for: .tabBar)
                }
                .accessibilityIdentifier("map3d.open")
            }
        }
    }
}

/// The whole case map around the current focus, as this person may read it now.
struct ViewerSpatialMapScreen: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let focus: UUID
    /// The camera and view settings of this screen, in memory only (never case data).
    @State private var viewState = SpatialViewState()
    @State private var mapping: ViewerSpatialMapping?
    @State private var shown: SpatialSnapshot?
    @State private var session = ViewerSpatialSession()
    @State private var command: SpatialMapCommand?
    @State private var opened: CaseDeepLink?
    @State private var problem: String?
    /// The scene's size (the screen less the inspector), for framing the case's records (owner 2026-12-17).
    @State private var sceneSize = CGSize.zero
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { geo in
            let layout = ViewerSpatialLayout.of(width: Double(geo.size.width), regular: sizeClass == .regular)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    scene
                        .onGeometryChange(for: CGSize.self) { proxy in proxy.size } action: { s in
                            sceneSize = s
                            frame()
                        }
                    if layout == .panel && session.selected != nil { panel(height: geo.size.height) }
                }
                if layout == .inspector && session.selected != nil {
                    Divider()
                    ScrollView { details(expanded: true, toggle: false) }
                        .frame(width: ViewerSpatialLayout.inspectorWidth)
                        .background(.regularMaterial)
                }
            }
        }
        .navigationTitle(ViewerText.text("map3d.title", "3D map"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { link in CaseLinkView(workspace: workspace, link: link) }
        .onAppear { Task { await reload() } }
    }

    @ViewBuilder private var scene: some View {
        if let problem, mapping == nil {
            Text(problem).foregroundStyle(.orange).padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            // Owner 2026-12-17: hold a record or connection for its menu (Focus, Trace, Open source, then what this person's
            // role may open). The phone does not edit the map in this release, so nothing is carried.
            SpatialMapView(strings: Self.strings, snapshot: shown, state: $viewState, chrome: .touch, command: $command,
                           menuItems: menuItems, arranging: false, onIntent: handle) {
                SpatialMapList(strings: Self.strings, snapshot: shown, scopeLine: nil, onIntent: handle, onFocus: nil, menuItems: menuItems)
            }
        }
    }

    /// The bottom panel: title, status, reason, Trace and Open source; expanded, the passage place and the actions. The
    /// map keeps the space above it (the scene is laid out above the panel, never under it).
    private func panel(height: CGFloat) -> some View {
        ScrollView { details(expanded: session.expanded, toggle: true) }
            .frame(maxHeight: session.expanded ? height * 0.6 : min(190, height * 0.4))
            .background(.regularMaterial)
            .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder private func details(expanded: Bool, toggle: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let s = shown, let id = session.selected, let m = mapping {
                ViewerSpatialDetails(strings: Self.strings, snapshot: s, id: id, expanded: expanded, actions: m.actions(for: id),
                                     isolated: viewState.isolation != nil,
                                     trace: { command = .trace(id) }, focus: { command = .focus(id) },
                                     openSource: { open(.openSource) }, open: { a in authorise(a.link) })
                if toggle {
                    Button(expanded ? ViewerText.text("map3d.less", "Less") : ViewerText.text("map3d.more", "More")) {
                        session.expanded.toggle()
                    }
                    .frame(minHeight: 44)
                }
            } else {
                Text(ViewerText.text("map3d.nothingSelected", "Select a record or a connection on the map or in the list."))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Data

    /// One authorised board read; the selection is kept only while the item is still shown to this person.
    private func reload() async {
        let selected = session.selected
        switch await workspace.store.spatialMap(caseID, as: workspace.actor, focus: focus, selected: selected) {
        case .available(let m):
            mapping = m
            session.apply(m)
            shown = m.snapshot
            problem = nil
            viewState.bounds = .scene(radius: SpatialLayout.sceneRadius(m.snapshot.nodes, spread: 1))
            frame()
        case .unavailable(let u):
            // Authorisation lost or the case is gone: nothing of the earlier map stays on screen.
            mapping = nil; shown = nil; session = ViewerSpatialSession()
            problem = CaseWords.reason(u.reason)
        }
    }

    /// Home (and Fit) frames every record of the case on this screen; the camera goes there until the person moves it.
    private func frame() {
        guard let m = mapping, sceneSize.width >= 1, sceneSize.height >= 1 else { return }
        let vp = SpatialViewport(width: Double(sceneSize.width), height: Double(sceneSize.height))
        viewState.frame(SpatialArrange.framing(m.snapshot.nodes, spread: 1, in: vp, limits: viewState.bounds.distance))
    }

    private func select(_ id: SpatialID?) {
        session.selected = id
        if id == nil { session.expanded = false }
        guard let m = mapping else { return }
        shown = (try? SpatialSnapshot(scope: m.snapshot.scope, nodes: m.snapshot.nodes, links: m.snapshot.links, selected: id)) ?? m.snapshot
    }

    private func handle(_ intent: SpatialIntent) {
        switch intent {
        case .select(let id): select(id)
        case .clearSelection: select(nil)
        case .inspectSource: open(.openSource)
        case .trace, .restorePreviousView: break
        case .menu(let id, let item):
            // The menu's own record: selected, then opened through the same reauthorisation as the panel's actions.
            select(id)
            guard let kind = ViewerSpatialActionKind(rawValue: item),
                  let a = mapping?.actions(for: id).first(where: { $0.kind == kind }) else { return }
            authorise(a.link)
        case .move, .link:
            break   // the phone does not edit the map in this release (arranging is off)
        }
    }

    /// The menu entries this person's role allows for an item (Open source is the shell's own entry).
    private func menuItems(_ id: SpatialID) -> [SpatialMenuItem] {
        (mapping?.actions(for: id) ?? []).filter { $0.kind != .openSource }.map { a in
            SpatialMenuItem(id: a.kind.rawValue, title: ViewerSpatialWords.action(a.kind),
                            systemImage: a.kind == .reviewChange ? "exclamationmark.triangle" : "arrow.up.forward.square")
        }
    }

    private func open(_ kind: ViewerSpatialActionKind) {
        guard let id = session.selected, let a = mapping?.actions(for: id).first(where: { $0.kind == kind }) else { return }
        authorise(a.link)
    }

    /// Reauthorise before anything opens: read the map again with the current role; open only if the item is still
    /// there. The destination then resolves the link with the person's role at that moment.
    private func authorise(_ link: CaseDeepLink) {
        let id = session.selected
        Task {
            await reload()
            guard let id, let m = mapping, m.permits(link, for: id) else { return }
            opened = link
        }
    }

    static var strings: SpatialMapStrings {
        var s = SpatialMapStrings(
            surfaceLabel: ViewerText.text("map3d.a11y", "3D map of the case"),
            unavailable: ViewerText.text("map3d.unavailable", "The 3D map could not start on this device, so the list is shown."),
            retry: ViewerText.text("map3d.retry", "Retry"),
            fit: ViewerText.text("map3d.fit", "Fit"), focus: ViewerText.text("map3d.focus", "Focus"), back: ViewerText.text("map3d.back", "Back"),
            trace: ViewerText.text("map3d.trace", "Trace"), showAll: ViewerText.text("map3d.showAll", "Show all"),
            zoomIn: ViewerText.text("map3d.zoomIn", "Zoom in"), zoomOut: ViewerText.text("map3d.zoomOut", "Zoom out"),
            labels: ViewerText.text("map3d.labels", "Labels"), depth: ViewerText.text("map3d.depth", "Depth"),
            autoOrbit: ViewerText.text("map3d.autoOrbit", "Auto orbit"), pauseOrbit: ViewerText.text("map3d.pauseOrbit", "Pause orbit"),
            list: ViewerText.text("map3d.list", "List"), view3D: ViewerText.text("map3d.view3D", "3D view"),
            openSource: ViewerText.text("map3d.openSource", "Open source"),
            hint: ViewerText.text("map3d.hint.touch", "Drag to orbit · Pinch to zoom · Two fingers to pan"),
            depthNote: ViewerText.text("map3d.depthNote", "Depth separates objects for viewing only; it shows no time, distance, credibility or strength of evidence."),
            keyboardHelp: ViewerText.text("map3d.keys", "Arrow keys orbit · + and − zoom · ] and [ next and previous item · L connections · F Focus · H Fit · B Back · T trace · O open source · Esc cancel"),
            chooseTitle: ViewerText.text("map3d.choose", "Several items are here. Choose one:"), cancel: ViewerText.text("map3d.cancel", "Cancel"),
            from: ViewerText.text("map3d.from", "From"), relationship: ViewerText.text("map3d.relationship", "Relationship"),
            to: ViewerText.text("map3d.to", "To"), basis: ViewerText.text("map3d.basis", "Basis"),
            sourceVersion: ViewerText.text("map3d.sourceVersion", "Source version"), noVersion: ViewerText.text("map3d.notRecorded", "Not recorded"),
            status: ViewerText.text("map3d.status", "Status"), reason: ViewerText.text("map3d.reason", "Reason"),
            records: ViewerText.text("map3d.records", "Records"), connections: ViewerText.text("map3d.connections", "Connections"),
            nodeState: nodeState, linkState: linkState, traceScope: traceScope, subsetScope: subsetScope,
            showMore: ViewerText.text("map3d.showMore", "Show more"),
            viewMenu: ViewerText.text("map3d.viewMenu", "View options"))
        s.arrange = SpatialArrangeStrings(menu: ViewerText.text("map3d.menu", "Actions"), close: ViewerText.text("map3d.close", "Close"))
        s.highDetail = ViewerText.text("map3d.highDetail", "High detail")
        s.viewMenu = ViewerText.text("map3d.viewMenu", "View options")
        s.highDetailHelp = ViewerText.text("map3d.highDetail.help", "Detailed models for accounts, rupee debits, statement pages, references and supported reversals, with a caution marker beside missing, held or disputed records")
        return s
    }

    static func subsetScope(_ records: Int, _ total: Int, _ links: Int, _ totalLinks: Int) -> String {
        ViewerText.format("map3d.subset", "Showing %1$@ of %2$@ records and %3$@ of %4$@ connections",
                          records.formatted(), total.formatted(), links.formatted(), totalLinks.formatted())
    }

    static func nodeState(_ s: SpatialNodeState) -> String {
        switch s {
        case .established: return ViewerText.text("map3d.state.established", "Established")
        case .missing: return ViewerText.text("map3d.state.missing", "Missing: expected but not in the case")
        case .held: return ViewerText.text("map3d.state.held", "On hold: its check failed or is pending")
        case .open: return ViewerText.text("map3d.state.open", "Open question: nothing is asserted")
        case .restricted: return ViewerText.text("map3d.state.restricted", "Restricted")
        }
    }

    static func linkState(_ s: SpatialLinkState) -> String {
        switch s {
        case .established: return ViewerText.text("map3d.state.established", "Established")
        case .unresolved: return ViewerText.text("map3d.state.unresolved", "Unresolved")
        case .failed: return ViewerText.text("map3d.state.failed", "Check failed")
        }
    }

    static func traceScope(_ title: String, _ records: Int, _ links: Int) -> String {
        ViewerText.format("map3d.traceScope", "Trace of %1$@ — records: %2$@, connections: %3$@", title, records.formatted(), links.formatted())
    }
}

/// The selected item's details (bottom panel or inspector): title, status, reason, Trace and Open source first; expanded,
/// the connection's facts or the record's place, and the actions this person's role allows.
struct ViewerSpatialDetails: View {
    let strings: SpatialMapStrings
    let snapshot: SpatialSnapshot
    let id: SpatialID
    let expanded: Bool
    let actions: [ViewerSpatialAction]
    let isolated: Bool
    let trace: () -> Void
    let focus: () -> Void
    let openSource: () -> Void
    let open: (ViewerSpatialAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let l = snapshot.link(id) {
                let f = SpatialLinkFacts.of(l, in: snapshot)
                Text(strings.linkName(f)).font(.headline)
                fact(strings.status, strings.linkState(f.state))
                if !f.reason.isEmpty { fact(strings.reason, f.reason) }
                if expanded {
                    fact(strings.basis, f.basis.isEmpty ? strings.noVersion : f.basis.joined(separator: "; "))
                    fact(strings.sourceVersion, f.sourceVersions.isEmpty ? strings.noVersion : f.sourceVersions.joined(separator: ", "))
                }
            } else if let n = snapshot.node(id) {
                Text(n.title).font(.headline)
                fact(strings.status, strings.nodeState(n.state))
                if !n.reason.isEmpty { fact(strings.reason, n.reason) }
                if expanded {
                    if !n.subtitle.isEmpty { Text(n.subtitle).font(.subheadline) }
                    ForEach(n.origins, id: \.self) { o in
                        fact(strings.sourceVersion, [o.version, o.locator].compactMap { $0 }.joined(separator: " · ").ifEmpty(strings.noVersion))
                    }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { primaryActions }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { primaryActions }
            }
            if expanded {
                ForEach(actions.filter { $0.kind != .openSource }) { a in
                    Button(ViewerSpatialWords.action(a.kind)) { open(a) }.frame(minHeight: 44)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var primaryActions: some View {
        if actions.contains(where: { $0.kind == .openSource }) {
            Button(action: openSource) { Text(strings.openSource).frame(minWidth: 44, minHeight: 44) }
                .buttonStyle(.borderedProminent)
        }
        if !isolated {
            Button(action: trace) { Text(strings.trace).frame(minWidth: 44, minHeight: 44) }
                .buttonStyle(.bordered)
        }
        Button(action: focus) { Text(strings.focus).frame(minWidth: 44, minHeight: 44) }
            .buttonStyle(.bordered)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        (Text(label + ": ").font(.callout.weight(.semibold)) + Text(value).font(.callout))
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension String {
    func ifEmpty(_ other: String) -> String { isEmpty ? other : self }
}
#endif
