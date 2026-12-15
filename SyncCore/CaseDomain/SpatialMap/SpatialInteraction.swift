//
//  SpatialInteraction.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.5 item 5, §4.4 and §5 — what a tap, a key or a list row selects, decided
//  from the snapshot only:
//    • Picking. The renderer returns a small patch of its depth-tested r32Uint pick attachment around the tap (frame-
//      local pick numbers and the scene generation they were drawn for — never an ID). The exact pixel's surface wins:
//      it is the nearest VISIBLE surface, so an occluded record can never steal the tap and nothing is selected
//      "through" an opaque glyph. Only when the exact pixel is empty is the neighbourhood sampled (thin links, small
//      far glyphs); one candidate is selected, several are offered as an accessible candidate list (nearest first). A
//      tap on a drawn label selects that label's own record before any of this. A patch from another generation (a
//      late GPU callback after the scene changed) resolves to nothing.
//    • Keyboard and list order. One stable reading order (records, then connections) for Next/Previous, the equivalent
//      list and VoiceOver; a record's own connections in the same order.
//    • A trace. The host supplies a record's permitted trace; without one the trace is the record (or a connection's
//      two ends) and its direct neighbours in the snapshot. `SpatialSnapshot.restricted(to:)` keeps only links whose
//      two ends remain.
//    • What a selected connection says: from, verb, to, basis, source version, status and reason.
//  Pure value code; no I/O.
//

import Foundation
import simd

/// A rectangle of the pick attachment, row-major, in pixels, centred on the tapped pixel.
public nonisolated struct SpatialPickPatch: Sendable, Equatable {
    public let generation: Int
    public let width: Int
    public let height: Int
    public let centreX: Int
    public let centreY: Int
    public let values: [UInt32]
    /// Pixels per point (the radius below is in pixels).
    public let scale: Double
    /// The unique identity of the scene drawn (0: not stated). Checked as well as the generation, so a caller that reused a
    /// generation number still cannot resolve one scene's pick numbers in another scene's table.
    public let sceneIdentity: UInt64

    public init(generation: Int, width: Int, height: Int, centreX: Int, centreY: Int, values: [UInt32], scale: Double,
                sceneIdentity: UInt64 = 0) {
        self.generation = generation; self.width = width; self.height = height
        self.centreX = centreX; self.centreY = centreY; self.values = values; self.scale = scale
        self.sceneIdentity = sceneIdentity
    }

    public func value(_ x: Int, _ y: Int) -> UInt32 {
        guard x >= 0, y >= 0, x < width, y < height, y * width + x < values.count else { return 0 }
        return values[y * width + x]
    }
}

public nonisolated enum SpatialPickOutcome: Sendable, Equatable {
    case nothing
    case hit(SpatialID)
    /// Several items are under a small neighbourhood: the person chooses (nearest first).
    case choose([SpatialID])
}

public nonisolated enum SpatialPicking {

    /// The neighbourhood sampled when the exact point is empty, in points.
    public static let neighbourhood = 6.0

    /// Resolve a pick patch in the scene it was drawn for. `idForPick` is the scene's own table. With `sceneIdentity`, the
    /// patch must also name that exact scene (a reused generation, or an unstated identity, resolves to nothing).
    public static func resolve(_ patch: SpatialPickPatch, sceneGeneration: Int, sceneIdentity: UInt64? = nil,
                               idForPick: (UInt32) -> SpatialID?) -> SpatialPickOutcome {
        guard patch.generation == sceneGeneration else { return .nothing }
        if let sceneIdentity, patch.sceneIdentity != sceneIdentity { return .nothing }
        let exact = patch.value(patch.centreX, patch.centreY)
        if exact != 0 { return idForPick(exact).map { .hit($0) } ?? .nothing }
        let r = max(1, Int((neighbourhood * patch.scale).rounded()))
        var best: [UInt32: Double] = [:]
        for dy in -r...r {
            for dx in -r...r {
                let d = hypot(Double(dx), Double(dy))
                guard d <= Double(r) else { continue }
                let v = patch.value(patch.centreX + dx, patch.centreY + dy)
                guard v != 0 else { continue }
                if d < best[v] ?? .infinity { best[v] = d }
            }
        }
        let ordered = best.sorted { a, b in a.value != b.value ? a.value < b.value : a.key < b.key }.compactMap { idForPick($0.key) }
        switch ordered.count {
        case 0: return .nothing
        case 1: return .hit(ordered[0])
        default: return .choose(ordered)
        }
    }

    /// A drawn label under the point (labels are drawn over the meshes, so they are tested first). The selected callout
    /// is on top of the others.
    public static func label(at x: Double, _ y: Double, in labels: [SpatialLabelHit]) -> SpatialID? {
        let ordered = labels.sorted { a, b in a.highlighted != b.highlighted ? a.highlighted : a.id < b.id }
        return ordered.first { $0.contains(x, y) }?.id
    }
}

/// A drawn label's rectangle (viewport points), for label taps.
public nonisolated struct SpatialLabelHit: Sendable, Equatable {
    public let id: SpatialID
    public let x: Double, y: Double, width: Double, height: Double
    public let highlighted: Bool
    public init(id: SpatialID, x: Double, y: Double, width: Double, height: Double, highlighted: Bool) {
        self.id = id; self.x = x; self.y = y; self.width = width; self.height = height; self.highlighted = highlighted
    }
    public func contains(_ px: Double, _ py: Double) -> Bool { px >= x && px <= x + width && py >= y && py <= y + height }
}

// MARK: - Reading order, keyboard navigation, traces

public nonisolated enum SpatialNavigation {

    /// The stable reading order: records by title (then ID), then connections by their from-record's title, the verb, the
    /// to-record's title (then ID). The same snapshot always reads in the same order.
    public static func order(_ s: SpatialSnapshot) -> [SpatialID] {
        let nodes = s.nodes.sorted { a, b in
            let c = a.title.localizedStandardCompare(b.title)
            return c != .orderedSame ? c == .orderedAscending : a.id < b.id
        }
        return nodes.map(\.id) + linkOrder(s.links, in: s).map(\.id)
    }

    static func linkOrder(_ links: [SpatialLink], in s: SpatialSnapshot) -> [SpatialLink] {
        func key(_ l: SpatialLink) -> [String] { [s.node(l.from)?.title ?? "", l.relation, s.node(l.to)?.title ?? ""] }
        return links.sorted { a, b in
            let ka = key(a), kb = key(b)
            for (x, y) in zip(ka, kb) {
                let c = x.localizedStandardCompare(y)
                if c != .orderedSame { return c == .orderedAscending }
            }
            return a.id < b.id
        }
    }

    /// The next (or previous) item in reading order after `current`, wrapping; the first (or last) without one.
    public static func step(from current: SpatialID?, by delta: Int, in s: SpatialSnapshot) -> SpatialID? {
        let o = order(s)
        guard !o.isEmpty else { return nil }
        guard let c = current, let i = o.firstIndex(of: c) else { return delta >= 0 ? o.first : o.last }
        let n = o.count
        return o[((i + delta) % n + n) % n]
    }

    /// A record's connections (or a connection's two ends) in reading order.
    public static func related(to id: SpatialID, in s: SpatialSnapshot) -> [SpatialID] {
        if let l = s.link(id) { return [l.from, l.to] }
        return linkOrder(s.links.filter { $0.from == id || $0.to == id }, in: s).map(\.id)
    }

    /// The default trace: a record and its direct neighbours, or a connection's two ends (only what the snapshot holds).
    public static func neighbourhood(of id: SpatialID, in s: SpatialSnapshot) -> Set<SpatialID> {
        if let l = s.link(id) { return [l.from, l.to] }
        guard s.node(id) != nil else { return [] }
        var out: Set<SpatialID> = [id]
        for l in s.links where l.from == id || l.to == id { out.insert(l.from); out.insert(l.to) }
        return out
    }

    /// The scene point Focus moves to: a record's centre, or the middle of a connection's curve.
    public static func centre(of id: SpatialID, in scene: (centres: [SpatialID: SIMD3<Double>], curves: [SpatialID: SpatialCurve])) -> SIMD3<Double>? {
        scene.centres[id] ?? scene.curves[id]?.midpoint
    }
}

// MARK: - What a selected connection says

/// The facts shown for a selected connection: from, verb, to, basis, source version, status and reason. The host's own
/// words fill the text; nothing here is inferred.
public nonisolated struct SpatialLinkFacts: Sendable, Equatable {
    public let from: String
    public let verb: String
    public let to: String
    public let directed: Bool
    /// The basis in the host's words (the citation, account or item this edge rests on), then its records.
    public let basis: [String]
    /// The source versions the basis names (empty: none recorded).
    public let sourceVersions: [String]
    public let state: SpatialLinkState
    public let reason: String

    public static func of(_ l: SpatialLink, in s: SpatialSnapshot) -> SpatialLinkFacts {
        var basis: [String] = []
        if !l.basisText.isEmpty { basis.append(l.basisText) }
        basis += l.basis.map { k in k.locator.map { "\(k.type) \(k.recordID) · \($0)" } ?? "\(k.type) \(k.recordID)" }
        var versions: [String] = []
        for v in l.basis.compactMap(\.version) where !versions.contains(v) { versions.append(v) }
        return SpatialLinkFacts(from: s.node(l.from)?.title ?? "", verb: l.relation, to: s.node(l.to)?.title ?? "", directed: l.directed,
                                basis: basis, sourceVersions: versions, state: l.state, reason: l.reason)
    }
}
