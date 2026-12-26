//
//  SpatialSnapshot.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §3 — the boundary between a host's authorised, filtered case data and the 3D map.
//  Immutable, Sendable records with stable scoped IDs, typed relationships, states, source references and the scope the
//  host captured them under. The host builds a snapshot on its own actor from what it may show (records AND fields
//  authorised); the map never reads a store. Duplicate IDs, dangling endpoints and a selection outside the snapshot are
//  refused at construction. Independent of SwiftUI, Metal, the Mac model and the viewer store. No I/O.
//

import Foundation

/// A stable, scoped identity: case, origin type, origin record and (for links) the subrecord or assertion. Never an
/// endpoint pair, an array index, a visible title or a process-randomised hash.
public nonisolated struct SpatialID: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }

    /// The compound key: each component is percent-escaped so no two different tuples can make the same key.
    public init(caseID: String, originType: String, recordID: String, sub: String? = nil) {
        let parts = [caseID, originType, recordID] + (sub.map { [$0] } ?? [])
        self.rawValue = parts.map(Self.escape).joined(separator: "/")
    }

    public static func < (a: SpatialID, b: SpatialID) -> Bool { a.rawValue < b.rawValue }
    public var description: String { rawValue }

    static func escape(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.:")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

/// Where a node or a link comes from: the origin record, its version and (when known) the precise locator.
public nonisolated struct OriginKey: Hashable, Comparable, Sendable {
    public let type: String
    public let recordID: String
    public let version: String?
    public let locator: String?

    public init(type: String, recordID: String, version: String? = nil, locator: String? = nil) {
        self.type = type; self.recordID = recordID; self.version = version; self.locator = locator
    }

    public static func < (a: OriginKey, b: OriginKey) -> Bool {
        (a.type, a.recordID, a.version ?? "", a.locator ?? "") < (b.type, b.recordID, b.version ?? "", b.locator ?? "")
    }
}

/// The scope a snapshot was captured under: case + revision + permission epoch + filter generation. A late result whose
/// scope differs from the current one is dropped, never drawn.
public nonisolated struct ScopeToken: Hashable, Sendable {
    public let caseID: String
    public let revision: String
    public let permissionEpoch: Int
    public let filterGeneration: Int

    public init(caseID: String, revision: String, permissionEpoch: Int, filterGeneration: Int) {
        self.caseID = caseID; self.revision = revision
        self.permissionEpoch = permissionEpoch; self.filterGeneration = filterGeneration
    }
}

/// What a change of scope token does to what the shell shows (3D kit §3 step 3; the production matrix's Scope and history
/// row). Another case: everything of the earlier case goes (frame, labels, pick table, candidates, trace, Back stack,
/// framing); so does arriving from no snapshot. Another permission epoch, or no snapshot (authorisation lost): the frame, labels, pick table, candidates
/// and isolated trace are cleared at once; the framing may stay. Another revision or filter generation (a changed basis):
/// the scene is rebuilt from the new snapshot (the old one is never picked against) and the view stays.
public nonisolated enum SpatialScopeChange: Equatable, Sendable {
    case none, rebuild, clear, reset

    public static func of(_ old: ScopeToken?, _ new: ScopeToken?) -> SpatialScopeChange {
        if old == new { return .none }
        guard let new else { return .clear }
        // From nothing (first data, or after authorisation was lost) the earlier view is not trusted: start afresh.
        guard let old else { return .reset }
        if old.caseID != new.caseID { return .reset }
        if old.permissionEpoch != new.permissionEpoch { return .clear }
        return .rebuild
    }
}

/// What a node stands for, by the app's existing domain kinds. The glyph is chosen from this, never from a file type.
public nonisolated enum SpatialKind: String, Sendable, CaseIterable, Codable {
    case account, debit, credit, invoiceReference, evidencePart, sourceSet, gap, question
    case person, organisation, event, location, document, unknown
}

/// The state shown for a node. Text always carries the reason; colour is never the only cue.
public nonisolated enum SpatialNodeState: String, Sendable, Codable {
    /// Read from a source whose check passed (or needs none).
    case established
    /// Expected (a manifest, request, numbering gap or reviewed assertion says so) but not in the case.
    case missing
    /// In the case but on hold: its check failed or is pending.
    case held
    /// An open question; nothing is asserted.
    case open
    /// Restricted or unavailable to this person (shown without its content).
    case restricted
}

/// The state of a link: an established relationship, or an unresolved one (dashed, no definitive arrowhead).
public nonisolated enum SpatialLinkState: String, Sendable, Codable {
    case established, unresolved, failed
}

/// A position on the home plane (u right, v up, in scene units) and a depth in ±0.24 used only for viewing.
public nonisolated struct SpatialPlacement: Hashable, Sendable {
    public var u: Double
    public var v: Double
    public var depth: Double
    public init(u: Double, v: Double, depth: Double) { self.u = u; self.v = v; self.depth = depth }
}

public nonisolated struct SpatialNode: Hashable, Sendable, Identifiable {
    public let id: SpatialID
    public let kind: SpatialKind
    public let title: String
    public let subtitle: String
    public let state: SpatialNodeState
    public let origins: [OriginKey]
    public var placement: SpatialPlacement
    /// The glyph's bounding radius in scene units (before the compact mesh scale).
    public let radius: Double
    /// The source family the node belongs to (statement set, document, message thread …): one depth lane per family.
    public let sourceGroup: String?
    /// The record this one is part of (a page's statement set), kept near it.
    public let parent: SpatialID?
    /// The transaction's ISO currency code for money records (the glyph's mark comes from it; never converted).
    public let currency: String?
    /// The host's words for the state (why it is missing, held or open; a fold's contents) — text, never colour alone.
    public let reason: String
    /// A typed distinction the host knows (a statement page, a supported reversal …) — chooses a high-detail model only;
    /// nil keeps the kind's own glyph. Never inferred by the map.
    public let detail: SpatialNodeDetail?
    /// The host records the item as disputed (a case note challenges it) — the caution marker shows beside its glyph.
    public let disputed: Bool

    public init(id: SpatialID, kind: SpatialKind, title: String, subtitle: String, state: SpatialNodeState,
                origins: [OriginKey], placement: SpatialPlacement, radius: Double,
                sourceGroup: String? = nil, parent: SpatialID? = nil, currency: String? = nil, reason: String = "",
                detail: SpatialNodeDetail? = nil, disputed: Bool = false) {
        self.id = id; self.kind = kind; self.title = title; self.subtitle = subtitle; self.state = state
        self.origins = origins; self.placement = placement; self.radius = radius
        self.sourceGroup = sourceGroup; self.parent = parent; self.currency = currency; self.reason = reason
        self.detail = detail; self.disputed = disputed
    }
}

public nonisolated struct SpatialLink: Hashable, Sendable, Identifiable {
    public let id: SpatialID
    public let from: SpatialID
    public let to: SpatialID
    /// The host's localised verb ("Records", "Reverses" …); the host owns the meaning.
    public let relation: String
    /// Arrows only on semantically directed relationships.
    public let directed: Bool
    public let state: SpatialLinkState
    /// The citation, account or item this specific edge rests on.
    public let basis: [OriginKey]
    /// The host's words for that basis ("Bala's statement", "the statement line names P-42").
    public let basisText: String
    /// The host's reason text for the state (why it is unresolved, what failed).
    public let reason: String
    /// A featured link is drawn thicker and lifted higher (the reference's demo reversal).
    public let featured: Bool
    /// The sideways bend in scene units; nil lets the layout assign a stable parallel lane.
    public var bend: Double?

    public init(id: SpatialID, from: SpatialID, to: SpatialID, relation: String, directed: Bool, state: SpatialLinkState,
                basis: [OriginKey], reason: String = "", featured: Bool = false, bend: Double? = nil, basisText: String = "") {
        self.id = id; self.from = from; self.to = to; self.relation = relation; self.directed = directed
        self.state = state; self.basis = basis; self.reason = reason; self.featured = featured; self.bend = bend
        self.basisText = basisText
    }
}

public nonisolated enum SpatialSnapshotError: Error, Equatable, Sendable {
    case duplicateID(SpatialID)
    case danglingEndpoint(link: SpatialID, endpoint: SpatialID)
    case unknownSelection(SpatialID)
}

/// What the map asks its host to do. The host resolves it through its own selection, inspector and actions.
public nonisolated enum SpatialIntent: Hashable, Sendable {
    case select(SpatialID)
    case trace(SpatialID)
    case inspectSource(OriginKey)
    case clearSelection
    case restorePreviousView
    /// Owner 2026-12-17 (3D editing): the person chose the host's menu item `item` for this record or connection.
    case menu(SpatialID, item: String)
    /// A record was carried and let go here (its own depth lane): the host moves it through its audited layout, or refuses.
    case move(SpatialID, to: SpatialPlacement)
    /// A record was carried onto another: the host opens its link editor (nothing is linked until the person saves).
    case link(from: SpatialID, to: SpatialID)
}

/// One entry of a record's or connection's menu that the HOST supplies (the shell adds Focus, Trace and Open source itself).
/// Choosing it sends `.menu(id, item: id)`; a disabled entry says why in `note`.
public nonisolated struct SpatialMenuItem: Hashable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let systemImage: String
    public let enabled: Bool
    public let note: String?
    public init(id: String, title: String, systemImage: String, enabled: Bool = true, note: String? = nil) {
        self.id = id; self.title = title; self.systemImage = systemImage; self.enabled = enabled; self.note = note
    }
}

public nonisolated struct SpatialSnapshot: Sendable, Equatable {
    public let scope: ScopeToken
    public let nodes: [SpatialNode]
    public let links: [SpatialLink]
    public let selected: SpatialID?
    private let nodeIndex: [SpatialID: Int]
    private let linkIndex: [SpatialID: Int]

    /// Nodes and links are kept in stable ID order (the same inputs in any order give the same snapshot).
    public init(scope: ScopeToken, nodes: [SpatialNode], links: [SpatialLink], selected: SpatialID? = nil) throws {
        let ns = nodes.sorted { $0.id < $1.id }
        let ls = links.sorted { $0.id < $1.id }
        var seen = Set<SpatialID>()
        var ni: [SpatialID: Int] = [:], li: [SpatialID: Int] = [:]
        for (i, n) in ns.enumerated() {
            guard seen.insert(n.id).inserted else { throw SpatialSnapshotError.duplicateID(n.id) }
            ni[n.id] = i
        }
        for (i, l) in ls.enumerated() {
            guard seen.insert(l.id).inserted else { throw SpatialSnapshotError.duplicateID(l.id) }
            for e in [l.from, l.to] where ni[e] == nil { throw SpatialSnapshotError.danglingEndpoint(link: l.id, endpoint: e) }
            li[l.id] = i
        }
        if let s = selected, !seen.contains(s) { throw SpatialSnapshotError.unknownSelection(s) }
        self.scope = scope; self.nodes = ns; self.links = ls; self.selected = selected
        self.nodeIndex = ni; self.linkIndex = li
    }

    public func node(_ id: SpatialID) -> SpatialNode? { nodeIndex[id].map { nodes[$0] } }
    public func link(_ id: SpatialID) -> SpatialLink? { linkIndex[id].map { links[$0] } }

    /// Only the given nodes, and only links whose two endpoints both remain (a trace or an isolated neighbourhood). The
    /// selection is kept when it survives.
    public func restricted(to ids: Set<SpatialID>) -> SpatialSnapshot {
        let ns = nodes.filter { ids.contains($0.id) }
        let ls = links.filter { ids.contains($0.from) && ids.contains($0.to) }
        let keep = selected.flatMap { s in ids.contains(s) || ls.contains { $0.id == s } ? s : nil }
        // Cannot fail (a subset of a valid snapshot with both endpoints kept); if it ever did, show nothing rather than
        // the unrestricted map.
        return (try? SpatialSnapshot(scope: scope, nodes: ns, links: ls, selected: keep)) ?? .empty(scope)
    }

    /// Nothing to show (an empty case, or everything filtered out).
    public static func empty(_ scope: ScopeToken) -> SpatialSnapshot {
        SpatialSnapshot(unchecked: scope)
    }

    private init(unchecked scope: ScopeToken) {
        self.scope = scope; self.nodes = []; self.links = []; self.selected = nil; self.nodeIndex = [:]; self.linkIndex = [:]
    }

    public static func == (a: SpatialSnapshot, b: SpatialSnapshot) -> Bool {
        a.scope == b.scope && a.nodes == b.nodes && a.links == b.links && a.selected == b.selected
    }
}
