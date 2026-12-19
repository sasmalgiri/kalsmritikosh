//
//  CaseMapScale.swift
//  Kalsmritikosh
//
//  Map story P8 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.7 "Performance for large cases"), PURE: how the map stays readable
//  and quick when a case holds thousands of items and lines.
//  • Link cap and priority: at most `linkDrawCap` (1,500) lines are drawn in the visible area — what is selected or hovered
//    first, then contradictions, money, AI suggestions, evidence, work, and the case's structure last. The rest are held
//    back and the map says how many, as it does for cards.
//  • Level of detail for lines: at the outline zoom only bundles between areas (a lane of the Story, a collapsed group, a
//    cluster, or a stretch of the map) are drawn, one line per pair with "×n"; at the compact zoom lines of one kind between
//    the same two cards are merged into one with "×n" and carry no words; at the standard zoom and closer each line is drawn
//    with its words and arrowhead.
//  • Clustering: with more than 400 items in view, cards of one kind in one area become one bubble ("people ×37") that
//    opens on a click (a CaseMapGroup, opened through the map's toggleCollapse).
//  • A geometry cache (per line and the two ends' positions, emptied for an item when it moves) and a grid index over the
//    drawn curves for hit-testing (CaseMapEdgeIndex), so hovering stays quick at 1,500 lines.
//  A bundle, a merged line and a bubble state nothing new: each counts records the case already holds, and the list, the
//  hover card and VoiceOver reach every one of them.
//

import Foundation

/// The order lines are kept in when there are more than the map draws (lower first).
public nonisolated enum CaseMapLinkPriority: Int, Sendable, Comparable, CaseIterable {
    case focus, contradiction, money, suggestion, evidence, work, structure
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One line drawn for several: between two areas (outline zoom), or to a cluster bubble.
public nonisolated struct CaseMapBundle: Equatable, Sendable, Identifiable {
    public let id: String
    /// The two areas' ids (see `CaseMapScale.scene`), lower first.
    public let from: String
    public let to: String
    /// The lines it stands for (each a record of the case), in id order.
    public let links: [String]
    public var count: Int { links.count }
    /// "×12"
    public var label: String { "×\(count)" }
}

/// A cluster bubble: cards of one kind in one area, shown as one card that opens on a click.
public nonisolated struct CaseMapClusterCard: Equatable, Sendable, Identifiable {
    public let group: CaseMapGroup
    public let at: CaseMapPoint
    public let area: String
    public var id: String { group.id }
}

/// What the map draws of its lines at one zoom.
public nonisolated struct CaseMapLinkScene: Equatable, Sendable {
    /// Lines drawn one by one (after merging and the cap), in their original order.
    public var lines: [CaseMapLink] = []
    /// For a merged line (compact zoom): how many lines of its kind between the same two cards it stands for (≥ 2).
    public var merged: [String: Int] = [:]
    /// Lines drawn as bundles.
    public var bundles: [CaseMapBundle] = []
    /// Lines in view the cap held back (drawn when the person zooms in, and in the list).
    public var heldBack: Int = 0
    /// Lines in view (before merging, bundling and the cap).
    public var inView: Int = 0
}

public nonisolated enum CaseMapScale {
    /// At most this many lines are drawn in the visible area (§3.7).
    public static let linkDrawCap = 1_500
    /// More items than this in view: cards of one kind in one area cluster.
    public static let clusterThreshold = 400
    /// A bubble holds at least this many cards (two cards stay two cards).
    public static let minClusterSize = 3
    /// Outside the Story, an "area" is a square of the map this wide (world units): cards cluster with their neighbours.
    public static let areaSize = 1_200.0
    public static let clusterPrefix = "cluster:"

    // MARK: Priority and the cap

    /// Where a line stands when lines are held back.
    public static func priority(_ l: CaseMapLink, focus: Set<String> = []) -> CaseMapLinkPriority {
        if focus.contains(l.id) { return .focus }
        if l.type == .challenges || l.from.kind == .contradiction || l.to.kind == .contradiction { return .contradiction }
        if l.type.family == .financial { return .money }
        if l.suggestion != nil { return .suggestion }
        switch l.type.family {
        case .work: return .work
        case .arrangement: return .structure
        case .evidence, .identity, .event, .people, .financial: return .evidence
        }
    }

    /// At most `cap` lines, the most important first (ties by id, so the same lines are kept every time); the kept lines keep
    /// their original order. Returns how many were held back.
    public static func capLinks(_ links: [CaseMapLink], cap: Int = linkDrawCap, focus: Set<String> = []) -> (kept: [CaseMapLink], heldBack: Int) {
        guard links.count > cap else { return (links, 0) }
        let ranked = links.indices.sorted { a, b in
            let pa = priority(links[a], focus: focus), pb = priority(links[b], focus: focus)
            return pa != pb ? pa < pb : links[a].id < links[b].id
        }
        let keep = Set(ranked.prefix(max(0, cap)))
        return (links.indices.filter { keep.contains($0) }.map { links[$0] }, links.count - keep.count)
    }

    // MARK: Level of detail

    /// Lines of one kind between the same two cards (the same direction, when the kind has one) become one line; returns the
    /// lines to draw (the first by id of each set) and how many each stands for. Money lines are counted, never summed.
    public static func mergeParallels(_ links: [CaseMapLink]) -> (lines: [CaseMapLink], merged: [String: Int]) {
        var first: [String: Int] = [:]
        var count: [String: Int] = [:]
        var keyOf: [Int: String] = [:]
        for (i, l) in links.enumerated() {
            let (a, b) = l.type.directed || l.from < l.to ? (l.from, l.to) : (l.to, l.from)
            let key = l.type.rawValue + "|" + a.key + "|" + b.key + (l.suggestion == nil ? "" : "|s")
            keyOf[i] = key
            count[key, default: 0] += 1
            if let j = first[key] { if l.id < links[j].id { first[key] = i } } else { first[key] = i }
        }
        let keepers = Set(first.values)
        var merged: [String: Int] = [:]
        var out: [CaseMapLink] = []
        for (i, l) in links.enumerated() where keepers.contains(i) {
            out.append(l)
            if let k = keyOf[i], let n = count[k], n > 1 { merged[l.id] = n }
        }
        return (out, merged)
    }

    /// One bundle per pair of areas the lines join (lines inside one area are not bundled: at this zoom they would be a dot).
    /// `area`: the area an end belongs to (nil: the line is not drawn — its end is not in view).
    public static func bundles(_ links: [CaseMapLink], area: (CaseMapNodeID) -> String?) -> [CaseMapBundle] {
        var byPair: [String: (String, String, [String])] = [:]
        for l in links {
            guard let a = area(l.from), let b = area(l.to), a != b else { continue }
            let (lo, hi) = a < b ? (a, b) : (b, a)
            let key = lo + "|" + hi
            var e = byPair[key] ?? (lo, hi, [])
            e.2.append(l.id)
            byPair[key] = e
        }
        return byPair.keys.sorted().compactMap { k in
            guard let e = byPair[k] else { return nil }
            return CaseMapBundle(id: "bundle:" + k, from: e.0, to: e.1, links: e.2.sorted())
        }
    }

    /// The lines of the view at one zoom. `links`: the lines whose two ends are in view (drawn, or held in a bubble).
    /// `clusterOf`: the bubble an item is held in. `area`: an item's area for the outline zoom's bundles. `focus`: the selected
    /// or hovered lines (always drawn, first in line for the cap).
    public static func scene(_ links: [CaseMapLink], detail: CaseMapZoomDetail, clusterOf: [CaseMapNodeID: String] = [:],
                             area: (CaseMapNodeID) -> String?, focus: Set<String> = [], cap: Int = linkDrawCap) -> CaseMapLinkScene {
        var s = CaseMapLinkScene()
        s.inView = links.count
        if detail == .outline {
            // Only bundles between areas; a selected or hovered line is still drawn on its own.
            s.lines = links.filter { focus.contains($0.id) }
            s.bundles = bundles(links.filter { !focus.contains($0.id) }) { id in clusterOf[id] ?? area(id) }
            return s
        }
        var single: [CaseMapLink] = []
        var toBubbles: [CaseMapLink] = []
        for l in links { if clusterOf[l.from] != nil || clusterOf[l.to] != nil { toBubbles.append(l) } else { single.append(l) } }
        s.bundles = bundles(toBubbles) { id in clusterOf[id] ?? "item:" + id.key }
        if detail == .compact {
            let m = mergeParallels(single)
            single = m.lines
            s.merged = m.merged
        }
        let capped = capLinks(single, cap: cap, focus: focus)
        s.lines = capped.kept
        // A merged line held back holds back every line it stands for.
        let keptIDs = Set(capped.kept.map(\.id))
        s.heldBack = single.filter { !keptIDs.contains($0.id) }.reduce(0) { $0 + (s.merged[$1.id] ?? 1) }
        s.merged = s.merged.filter { keptIDs.contains($0.key) }
        return s
    }

    // MARK: Clustering

    /// The area outside the Story: the square of the map a point lies in.
    public static func gridArea(_ p: CaseMapPoint) -> String {
        "near:\(Int((p.x / areaSize).rounded(.down))):\(Int((p.y / areaSize).rounded(.down)))"
    }

    /// The word a bubble uses for its kind ("people ×37").
    public static func clusterWord(_ k: CaseMapNodeKind) -> String {
        switch k {
        case .question: return "questions"
        case .person: return "people"
        case .organisation: return "organisations"
        case .event: return "events"
        case .evidence: return "documents"
        case .statement: return "statements"
        case .hypothesis: return "leads"
        case .contradiction: return "contradictions"
        case .action: return "tasks"
        case .finding: return "findings"
        case .note: return "notes"
        case .group: return "groups"
        case .money: return "money items"
        case .approval: return "approvals"
        }
    }

    /// With more than `threshold` items in view, cards of one kind in one area (the Story's lane they are in, else their
    /// square of the map) become one bubble, unless the person opened it (`expanded`) or the card is one to keep (the case's
    /// question, what is selected, hovered or chosen). The bubble sits on the member nearest the members' middle.
    public static func clusters(_ inView: [CaseMapNodeID], in p: CaseMapProjection, positions: [CaseMapNodeID: CaseMapPlacement],
                                area laneOf: [CaseMapNodeID: String] = [:], keep: Set<CaseMapNodeID> = [], expanded: Set<String> = [],
                                threshold: Int = clusterThreshold, minSize: Int = minClusterSize) -> (shown: [CaseMapNodeID], clusters: [CaseMapClusterCard]) {
        guard inView.count > threshold else { return (inView, []) }
        var buckets: [String: (area: String, kind: CaseMapNodeKind, members: [CaseMapNodeID])] = [:]
        for id in inView where !keep.contains(id) && id.kind != .caseFile {
            guard let n = p.node(id), let pt = positions[id]?.point else { continue }
            let a = laneOf[id] ?? gridArea(pt)
            let key = clusterPrefix + a + ":" + n.kind.rawValue
            var b = buckets[key] ?? (a, n.kind, [])
            b.members.append(id)
            buckets[key] = b
        }
        var held = Set<CaseMapNodeID>()
        var out: [CaseMapClusterCard] = []
        for key in buckets.keys.sorted() {
            guard let b = buckets[key], b.members.count >= minSize, !expanded.contains(key) else { continue }
            let members = b.members.sorted()
            let pts = members.compactMap { positions[$0]?.point }
            let cx = pts.reduce(0) { $0 + $1.x } / Double(max(1, pts.count)), cy = pts.reduce(0) { $0 + $1.y } / Double(max(1, pts.count))
            let centre = CaseMapPoint(x: cx, y: cy)
            let at = members.compactMap { m in positions[m].map { (m, $0.point) } }
                .min { a, b in
                    let da = a.1.distance(to: centre), db = b.1.distance(to: centre)
                    return da != db ? da < db : a.0 < b.0
                }?.1 ?? centre
            let group = CaseMapGroup(id: key, title: "\(clusterWord(b.kind)) ×\(members.count)", kind: b.kind, members: members)
            out.append(CaseMapClusterCard(group: group, at: at, area: b.area))
            held.formUnion(members)
        }
        return (inView.filter { !held.contains($0) }, out)
    }
}

// MARK: - Hit-testing over many lines

/// A uniform grid over the drawn curves (in the caller's coordinates): each curve is entered in the cells its sampled
/// segments cross, so a point is tested only against the curves near it. Built once per drawing; read on every hover.
public nonisolated struct CaseMapEdgeIndex: Sendable {
    public let cell: Double
    private let curves: [(id: String, curve: CaseMapCurve)]
    private var cells: [Int64: [Int32]] = [:]

    private static func key(_ x: Int, _ y: Int) -> Int64 { (Int64(x) << 32) ^ Int64(UInt32(bitPattern: Int32(truncatingIfNeeded: y))) }

    public init(_ curves: [(id: String, curve: CaseMapCurve)], cell: Double = 64) {
        self.cell = max(8, cell)
        self.curves = curves
        for (i, c) in curves.enumerated() {
            let s = c.curve.samples(12)
            var seen = Set<Int64>()
            for k in 0..<(s.count - 1) {
                // Each segment's box, a point wider on each side (the curve bows slightly off its chord between samples).
                let x0 = Int(((min(s[k].x, s[k + 1].x) - 1) / self.cell).rounded(.down)), x1 = Int(((max(s[k].x, s[k + 1].x) + 1) / self.cell).rounded(.down))
                let y0 = Int(((min(s[k].y, s[k + 1].y) - 1) / self.cell).rounded(.down)), y1 = Int(((max(s[k].y, s[k + 1].y) + 1) / self.cell).rounded(.down))
                // A runaway line far off the screen is entered at most 64 × 64 cells per segment.
                guard x1 - x0 < 64, y1 - y0 < 64 else { continue }
                for x in x0...x1 { for y in y0...y1 {
                    let key = Self.key(x, y)
                    if seen.insert(key).inserted { cells[key, default: []].append(Int32(i)) }
                } }
            }
        }
    }

    public var count: Int { curves.count }

    /// The nearest curve within `tolerance` of the point (ties: the later one, drawn on top), nil when none is that close.
    public func nearest(_ p: CaseMapPoint, tolerance: Double = 6) -> String? {
        let x0 = Int(((p.x - tolerance) / cell).rounded(.down)), x1 = Int(((p.x + tolerance) / cell).rounded(.down))
        let y0 = Int(((p.y - tolerance) / cell).rounded(.down)), y1 = Int(((p.y + tolerance) / cell).rounded(.down))
        var tried = Set<Int32>()
        var best: (d: Double, i: Int32)?
        for x in x0...x1 { for y in y0...y1 {
            for i in cells[Self.key(x, y)] ?? [] where tried.insert(i).inserted {
                let d = CaseMapEdgeGeometry.distance(p, to: curves[Int(i)].curve)
                guard d <= tolerance else { continue }
                if let b = best, d > b.d || (d == b.d && i < b.i) { continue }
                best = (d, i)
            }
        } }
        return best.map { curves[Int($0.i)].id }
    }
}

// MARK: - The geometry cache

/// Each line's curve in WORLD units, kept per (line, the two ends' positions, its bend, the card size): panning reuses every
/// curve; a move changes the ends' positions (a new key) and empties that item's entries. Bounded: emptied when it holds
/// more than `limit` curves. Used on the main actor by the map's model only.
public nonisolated final class CaseMapEdgeCache {
    struct Key: Hashable {
        let link: String
        let a: CaseMapPoint
        let b: CaseMapPoint
        let offset: Double
        let hw: Double
        let hh: Double
    }
    private var store: [Key: CaseMapCurve] = [:]
    private var byItem: [CaseMapNodeID: Set<Key>] = [:]
    public let limit: Int
    public private(set) var hits = 0
    public private(set) var misses = 0

    public init(limit: Int = 20_000) { self.limit = limit }

    public var count: Int { store.count }

    /// The line's curve between two card centres (world units), from the cache when the same line, ends and bend were drawn.
    public func curve(_ l: CaseMapLink, from a: CaseMapPoint, to b: CaseMapPoint, halfWidth hw: Double, halfHeight hh: Double, offset: Double) -> CaseMapCurve {
        let k = Key(link: l.id, a: a, b: b, offset: offset, hw: hw, hh: hh)
        if let c = store[k] { hits += 1; return c }
        misses += 1
        if store.count >= limit { removeAll() }
        let c = CaseMapEdgeGeometry.curve(from: a, to: b, halfWidth: hw, halfHeight: hh, offset: offset)
        store[k] = c
        byItem[l.from, default: []].insert(k)
        byItem[l.to, default: []].insert(k)
        return c
    }

    /// An item moved: every curve touching it is computed again.
    public func invalidate(_ item: CaseMapNodeID) {
        guard let keys = byItem.removeValue(forKey: item) else { return }
        for k in keys { store[k] = nil }
    }

    public func removeAll() { store = [:]; byItem = [:] }
}
