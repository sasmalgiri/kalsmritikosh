//
//  SpatialLayout.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.3/§4.4 — deterministic placement. The same inputs always give the same
//  layout (stable ID order everywhere, no randomness, no hash ordering).
//    • World position of a home-plane point (u, v) at depth z: P = (u,0,0) + vertical·v + basis·(1000·z·spread).
//    • The reference fixture's (x, y, z) tuples convert with origin (261, 329) compact or (505, 297) otherwise — used by
//      tests only; live data never carries fixture coordinates.
//    • Mac: the visible graph's saved 2D placements are normalised into a centred usable rectangle with margins.
//    • Mobile without coordinates: the focus at the centre, each permitted hop on a ring in stable ID order; disconnected
//      components side by side.
//    • Depth lanes per source family within ±0.24 (sorted), a page near its parent, a neutral lane without a basis, then a
//      bounded deterministic collision pass. Depth separates objects for viewing only: it means no time, distance,
//      credibility, guilt or strength of evidence.
//    • Parallel links between the same two nodes get stable signed lanes.
//  Pure value code; no I/O.
//

import Foundation
import simd

public nonisolated enum SpatialLayout {

    // MARK: World positions

    public static func world(_ p: SpatialPlacement, spread: Double) -> SIMD3<Double> {
        SIMD3(p.u, 0, 0) + SpatialFrame.vertical * p.v + SpatialFrame.basis * (1000 * p.depth * spread)
    }

    /// A reference tuple (viewport-point x, y and depth z) as a home-plane placement.
    public static func reference(x: Double, y: Double, depth z: Double, compact: Bool) -> SpatialPlacement {
        let ox = compact ? 261.0 : 505.0, oy = compact ? 329.0 : 297.0
        return SpatialPlacement(u: (x - ox) * (1 - z), v: (oy - y) * (1 - z), depth: z)
    }

    // MARK: Live placement

    /// The usable home-plane rectangle (scene units) live layouts are fitted into, and the margin kept for glyphs/labels.
    public static let planeWidth = 1000.0
    public static let planeHeight = 602.0
    public static let planeMargin = 70.0

    /// Normalise saved 2D positions (screen-style: y grows downwards) into the centred usable rectangle, keeping the
    /// aspect ratio and the arrangement the person chose. Depth comes from `depthLanes`.
    public static func fromPlanar(_ points: [SpatialID: SIMD2<Double>]) -> [SpatialID: SIMD2<Double>] {
        guard let fit = planarFit(points) else { return [:] }
        var out: [SpatialID: SIMD2<Double>] = [:]
        for (id, p) in points { out[id] = fit.plane(p) }
        return out
    }

    /// How saved 2D positions were fitted into the home plane: their centre and scale (0 when there is one position).
    /// Owner 2026-12-17 (3D editing): its inverse turns a record carried in 3D back into a 2D position, so both maps move.
    public struct PlanarFit: Equatable, Sendable {
        public let centreX: Double
        public let centreY: Double
        public let scale: Double
        /// A 2D position (y downwards) on the home plane.
        public func plane(_ p: SIMD2<Double>) -> SIMD2<Double> { SIMD2((p.x - centreX) * scale, (centreY - p.y) * scale) }
        /// A home-plane (u, v) as a 2D position. With one position (scale 0) the plane is read at scale 1 around it.
        public func planar(u: Double, v: Double) -> SIMD2<Double> {
            let s = scale > 1e-9 ? scale : 1
            return SIMD2(u / s + centreX, centreY - v / s)
        }
    }

    public static func planarFit(_ points: [SpatialID: SIMD2<Double>]) -> PlanarFit? {
        guard !points.isEmpty else { return nil }
        let xs = points.values.map(\.x), ys = points.values.map(\.y)
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0, minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        let w = max(maxX - minX, 1e-9), h = max(maxY - minY, 1e-9)
        let availW = planeWidth - 2 * planeMargin, availH = planeHeight - 2 * planeMargin
        let single = maxX - minX < 1e-9 && maxY - minY < 1e-9
        let s = single ? 0 : min(availW / w, availH / h, 1.5)
        return PlanarFit(centreX: (minX + maxX) / 2, centreY: (minY + maxY) / 2, scale: s)
    }

    /// Placement without coordinates: each connected component around its anchor (the focus for its component, else the
    /// smallest ID), hops on rings in stable ID order; components side by side left to right in order of their anchors.
    public static func radial(nodes: [SpatialID], links: [(SpatialID, SpatialID)], focus: SpatialID?,
                              ringStep: Double = 150) -> [SpatialID: SIMD2<Double>] {
        let ids = nodes.sorted()
        var adj: [SpatialID: Set<SpatialID>] = [:]
        for id in ids { adj[id] = [] }
        for (a, b) in links where adj[a] != nil && adj[b] != nil && a != b {
            adj[a]?.insert(b); adj[b]?.insert(a)
        }
        var seen = Set<SpatialID>()
        var components: [[SpatialID: Int]] = []   // node → hop
        var anchors: [SpatialID] = []
        var order = ids
        if let f = focus, let i = order.firstIndex(of: f) { order.remove(at: i); order.insert(f, at: 0) }
        for start in order where !seen.contains(start) {
            var hops: [SpatialID: Int] = [start: 0]
            var frontier = [start]
            seen.insert(start)
            while !frontier.isEmpty {
                var next: [SpatialID] = []
                for n in frontier {
                    for m in (adj[n] ?? []).sorted() where !seen.contains(m) {
                        seen.insert(m); hops[m] = (hops[n] ?? 0) + 1; next.append(m)
                    }
                }
                frontier = next
            }
            components.append(hops); anchors.append(start)
        }
        var out: [SpatialID: SIMD2<Double>] = [:]
        var cursor = 0.0
        for hops in components {
            let maxHop = hops.values.max() ?? 0
            let radius = Double(maxHop) * ringStep
            let cx = cursor + radius
            for hop in 0...maxHop {
                let ring = hops.filter { $0.value == hop }.map(\.key).sorted()
                for (k, id) in ring.enumerated() {
                    if hop == 0 { out[id] = SIMD2(cx, 0); continue }
                    let angle = 2 * Double.pi * Double(k) / Double(ring.count) + Double(hop) * 0.37
                    out[id] = SIMD2(cx + cos(angle) * Double(hop) * ringStep, sin(angle) * Double(hop) * ringStep)
                }
            }
            cursor = cx + radius + ringStep * 1.4
        }
        // Centre the whole arrangement on the origin.
        let xs = out.values.map(\.x)
        let mid = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        for (id, p) in out { out[id] = SIMD2(p.x - mid, p.y) }
        return out
    }

    /// Depth per node: one lane per source family in sorted order, spread evenly over ±0.24; a node without a family is
    /// in the neutral lane (0) unless it has a parent, whose lane it shares. Deterministic.
    public static func depthLanes(_ nodes: [SpatialNode]) -> [SpatialID: Double] {
        let families = Array(Set(nodes.compactMap(\.sourceGroup))).sorted()
        var lane: [String: Double] = [:]
        for (i, f) in families.enumerated() {
            lane[f] = families.count == 1 ? 0.12 : -0.24 + 0.48 * Double(i) / Double(families.count - 1)
        }
        let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        var out: [SpatialID: Double] = [:]
        for n in nodes.sorted(by: { $0.id < $1.id }) {
            if let g = n.sourceGroup, let d = lane[g] { out[n.id] = d; continue }
            if let p = n.parent, let g = byID[p]?.sourceGroup, let d = lane[g] { out[n.id] = d; continue }
            out[n.id] = 0
        }
        return out
    }

    /// Bounded, deterministic collision pass on the home plane: in stable ID order, a node closer than the two radii plus
    /// `gap` to an earlier one is pushed away along the line between them (or along +u when they coincide).
    /// Stage 7 (performance): the same pairs in the same order, but only pairs that can be closer than the largest
    /// possible separation are examined (a grid of the current positions, cell = that separation; a pushed node moves to
    /// its new cell at once) — the result is identical to testing every pair (SpatialPerformanceTests compares them).
    public static func separate(_ positions: [SpatialID: SIMD2<Double>], radii: [SpatialID: Double], gap: Double = 12,
                                passes: Int = 8) -> [SpatialID: SIMD2<Double>] {
        let ids = positions.keys.sorted()
        guard ids.count > 1 else { return positions }
        var pos = ids.map { positions[$0] ?? .zero }
        let rad = ids.map { radii[$0] ?? 30 }
        let reach = 2 * (rad.max() ?? 30) + gap
        guard reach.isFinite, reach > 0, pos.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else {
            return separatePairwise(positions, radii: radii, gap: gap, passes: passes)
        }
        func cell(_ v: SIMD2<Double>) -> SIMD2<Int64> {
            SIMD2(Int64((v.x / reach).rounded(.down)), Int64((v.y / reach).rounded(.down)))
        }
        var grid: [SIMD2<Int64>: [Int]] = [:]
        var at = pos.map(cell)
        for (i, c) in at.enumerated() { grid[c, default: []].append(i) }
        for _ in 0..<passes {
            var moved = false
            for i in 0..<ids.count {
                let pa = pos[i], ca = cell(pa)
                var near: [Int] = []
                for dx in -1...1 {
                    for dy in -1...1 { near.append(contentsOf: (grid[SIMD2(ca.x + Int64(dx), ca.y + Int64(dy))] ?? []).filter { $0 > i }) }
                }
                near.sort()
                for j in near {
                    let need = rad[i] + rad[j] + gap
                    let d = pos[j] - pa
                    let len = simd_length(d)
                    guard len < need else { continue }
                    let dir = len > 1e-9 ? d / len : SIMD2<Double>(1, 0)
                    pos[j] = pa + dir * need
                    let c = cell(pos[j])
                    if c != at[j] {
                        grid[at[j]]?.removeAll { $0 == j }
                        grid[c, default: []].append(j)
                        at[j] = c
                    }
                    moved = true
                }
            }
            if !moved { break }
        }
        var out: [SpatialID: SIMD2<Double>] = [:]
        for (k, id) in ids.enumerated() { out[id] = pos[k] }
        return out
    }

    /// Every pair in ID order (the definition `separate` follows; used when positions are not finite).
    static func separatePairwise(_ positions: [SpatialID: SIMD2<Double>], radii: [SpatialID: Double], gap: Double = 12,
                                 passes: Int = 8) -> [SpatialID: SIMD2<Double>] {
        var p = positions
        let ids = positions.keys.sorted()
        for _ in 0..<passes {
            var moved = false
            for (i, a) in ids.enumerated() {
                for b in ids[(i + 1)...] {
                    guard let pa = p[a], let pb = p[b] else { continue }
                    let need = (radii[a] ?? 30) + (radii[b] ?? 30) + gap
                    let d = pb - pa
                    let len = simd_length(d)
                    guard len < need else { continue }
                    let dir = len > 1e-9 ? d / len : SIMD2<Double>(1, 0)
                    p[b] = pa + dir * need
                    moved = true
                }
            }
            if !moved { break }
        }
        return p
    }

    /// Stable signed lanes for parallel links: links joining the same two nodes (either direction) are spread as
    /// (i − (n−1)/2)·step in ID order, signed by the canonical direction so the two directions do not cross. A single
    /// link keeps bend 0. A link that already carries a bend keeps it.
    public static func parallelBends(_ links: [SpatialLink], step: Double = 22) -> [SpatialID: Double] {
        var groups: [String: [SpatialLink]] = [:]
        for l in links {
            let key = l.from < l.to ? "\(l.from.rawValue)\u{1}\(l.to.rawValue)" : "\(l.to.rawValue)\u{1}\(l.from.rawValue)"
            groups[key, default: []].append(l)
        }
        var out: [SpatialID: Double] = [:]
        for key in groups.keys.sorted() {
            let g = (groups[key] ?? []).sorted { $0.id < $1.id }
            for (i, l) in g.enumerated() {
                if let b = l.bend { out[l.id] = b; continue }
                let lane = (Double(i) - Double(g.count - 1) / 2) * step
                out[l.id] = l.from < l.to ? lane : -lane
            }
        }
        return out
    }

    /// The radius around the origin that holds every node (for live pan limits and zoom range).
    public static func sceneRadius(_ nodes: [SpatialNode], spread: Double) -> Double {
        nodes.map { simd_length(world($0.placement, spread: spread)) + $0.radius }.max() ?? 0
    }
}
