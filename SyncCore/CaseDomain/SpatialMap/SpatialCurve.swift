//
//  SpatialCurve.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.4 — a directed connection as a quadratic curve lifted off the home plane,
//  trimmed so it starts and ends at the glyphs' surfaces, and the geometry drawn along it: a 32-segment, 7-sided tube,
//  a cone at 61 % for directed established links, or 18 dashes (52 % of each interval, no arrowhead) for an unresolved
//  one. Self-links are loops; a near-zero cross product takes a perpendicular fallback axis. A visual crossing never
//  creates a relation — this is drawing only. Pure value code; no I/O.
//

import Foundation
import simd

public nonisolated struct SpatialCurve: Hashable, Sendable {
    /// The trimmed, reparameterised quadratic: u = 0 at the source glyph's surface, u = 1 at the target's.
    public let start: SIMD3<Double>
    public let control: SIMD3<Double>
    public let end: SIMD3<Double>

    public init(start: SIMD3<Double>, control: SIMD3<Double>, end: SIMD3<Double>) {
        self.start = start; self.control = control; self.end = end
    }

    // MARK: Constants

    /// Lift along the depth axis: 58 for a featured link (the reference's reversal), 18 otherwise.
    public static func lift(featured: Bool) -> Double { featured ? 58 : 18 }
    /// Tube radius: 2.8 featured, 1.85 otherwise.
    public static func tubeRadius(featured: Bool) -> Double { featured ? 2.8 : 1.85 }
    public static let tubeSegments = 32
    public static let tubeSides = 7
    public static let arrowAt = 0.61
    public static let arrowRadius = 6.2
    public static let arrowHeight = 16.0
    public static let dashCount = 18
    public static let dashFill = 0.52
    public static let dashRadius = 1.55

    /// The clearance around a glyph: (radius − 8) for an account, (radius − 2) for the others, times the mesh scale.
    public static func margin(radius: Double, kind: SpatialKind, meshScale: Double) -> Double {
        meshScale * (radius - (kind == .account ? 8 : 2))
    }

    // MARK: Construction

    /// The curve from A to B: control C = (A+B)/2 + side·bend·1.8 + basis·lift·spread, trimmed from t = 0 and t = 1 in
    /// 0.005 steps until it clears each endpoint's margin (stopping at 0.35 and 0.65), then reparameterised.
    public static func make(from a: SIMD3<Double>, to b: SIMD3<Double>, bend: Double, lift: Double, spread: Double,
                            fromMargin: Double, toMargin: Double) -> SpatialCurve {
        let basis = SpatialFrame.basis
        if simd_distance(a, b) < 1e-9 {
            return loop(at: a, margin: max(fromMargin, toMargin), lift: lift * spread + 24)
        }
        let side = sideAxis(from: a, to: b)
        let c = (a + b) / 2 + side * (bend * 1.8) + basis * (lift * spread)
        let q = { (t: Double) in quadratic(a, c, b, t) }
        var t0 = 0.0, t1 = 1.0
        // The same accumulation as the reference (repeated + 0.005), so the trim lands on the same step.
        while t0 < 0.35, simd_distance(a, q(t0)) < fromMargin { t0 += 0.005 }
        while t1 > 0.65, simd_distance(b, q(t1)) < toMargin { t1 -= 0.005 }
        let head = q(t0), tail = q(t1), mid = q((t0 + t1) / 2)
        // The exact sub-curve: a quadratic through head, mid (at u = 0.5) and tail.
        return SpatialCurve(start: head, control: 2 * mid - (head + tail) / 2, end: tail)
    }

    /// side = normalize(cross(normalize(B − A), basis)); when the direction runs along the depth axis the cross product
    /// vanishes and the plane's right axis is used instead.
    static func sideAxis(from a: SIMD3<Double>, to b: SIMD3<Double>) -> SIMD3<Double> {
        let dir = simd_normalize(b - a)
        let s = simd_cross(dir, SpatialFrame.basis)
        if simd_length(s) > 1e-6 { return simd_normalize(s) }
        let alt = simd_cross(dir, SpatialFrame.vertical)
        return simd_length(alt) > 1e-6 ? simd_normalize(alt) : SIMD3(1, 0, 0)
    }

    /// A self-link: a loop leaving the glyph on one side and returning on the other, lifted towards the viewer.
    static func loop(at p: SIMD3<Double>, margin: Double, lift: Double) -> SpatialCurve {
        let r = max(margin, 4)
        let out = p + SpatialFrame.vertical * r * 0.6
        let side = SIMD3<Double>(r * 0.7, 0, 0)
        let top = out + SpatialFrame.vertical * r * 1.6 + SpatialFrame.basis * lift
        return SpatialCurve(start: out - side, control: top, end: out + side)
    }

    static func quadratic(_ a: SIMD3<Double>, _ c: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> {
        let s = 1 - t
        return s * s * a + 2 * s * t * c + t * t * b
    }

    // MARK: Sampling

    public func point(at u: Double) -> SIMD3<Double> { Self.quadratic(start, control, end, u) }

    public func tangent(at u: Double) -> SIMD3<Double> {
        let d = 2 * (1 - u) * (control - start) + 2 * u * (end - control)
        let l = simd_length(d)
        return l > 1e-12 ? d / l : simd_normalize(end - start + SIMD3(1e-9, 0, 0))
    }

    /// The point labels and the checker's midpoints use.
    public var midpoint: SIMD3<Double> { point(at: 0.5) }

    /// The arrowhead's base position and direction (directed, established links only).
    public var arrow: (position: SIMD3<Double>, direction: SIMD3<Double>) {
        (point(at: Self.arrowAt), tangent(at: Self.arrowAt))
    }

    /// The 18 dash segments (u ranges) of an unresolved link, each filling 52 % of its interval.
    public static var dashes: [ClosedRange<Double>] {
        (0..<dashCount).map { i in
            let s = Double(i) / Double(dashCount)
            return s...(s + dashFill / Double(dashCount))
        }
    }

    /// Centre-line frames for a tube of `segments` intervals: position, tangent and a stable normal (parallel transport),
    /// so the tube does not twist.
    public func frames(segments: Int = SpatialCurve.tubeSegments) -> [(p: SIMD3<Double>, t: SIMD3<Double>, n: SIMD3<Double>)] {
        var out: [(p: SIMD3<Double>, t: SIMD3<Double>, n: SIMD3<Double>)] = []
        out.reserveCapacity(segments + 1)
        var normal = SIMD3<Double>(0, 0, 0)
        for i in 0...segments {
            let u = Double(i) / Double(segments)
            let t = tangent(at: u)
            if i == 0 {
                let seed = abs(t.y) < 0.9 ? SIMD3<Double>(0, 1, 0) : SIMD3<Double>(1, 0, 0)
                normal = simd_normalize(simd_cross(simd_cross(t, seed), t))
            } else {
                let projected = normal - simd_dot(normal, t) * t
                let l = simd_length(projected)
                normal = l > 1e-9 ? projected / l : normal
            }
            out.append((point(at: u), t, normal))
        }
        return out
    }
}
