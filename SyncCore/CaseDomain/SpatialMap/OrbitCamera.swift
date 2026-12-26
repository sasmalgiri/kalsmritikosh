//
//  OrbitCamera.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.3 and §5 — the normative camera. Right-handed, Y up, radians, logical scene
//  units; projections are in VIEWPORT POINTS from the top left of the map area (chrome excluded). Pixel scale is applied
//  once, by the renderer, for GPU attachments and picking — never here. The same camera feeds the meshes (clipMatrix) and
//  the overlay labels (project), so they cannot drift apart. Camera state is view state only: never case data, never
//  persisted in the ledger. Pure value code; no I/O.
//

import Foundation
import simd

/// The fixed home-plane frame: the plane is tilted by a = 0.36 rad; depth runs along `basis`.
public nonisolated enum SpatialFrame {
    public static let a = 0.36
    public static let basis = SIMD3<Double>(0, sin(a), cos(a))
    public static let vertical = SIMD3<Double>(0, cos(a), -sin(a))
}

/// The map area in points. Width below 620 points is compact (`phone`) even in a narrow Mac window.
public nonisolated struct SpatialViewport: Hashable, Sendable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) { self.width = width; self.height = height }

    public var isCompact: Bool { width < 620 }
    /// Glyphs are drawn at 0.78 on compact widths, otherwise 1.
    public var meshScale: Double { isCompact ? 0.78 : 1 }
    /// An empty or transiently tiny viewport is never projected into.
    public var isUsable: Bool { width >= 1 && height >= 1 && width.isFinite && height.isFinite }
}

/// A projected point in viewport points, with its view depth Z (distance along the view axis).
public nonisolated struct SpatialProjection: Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let depth: Double
}

public nonisolated struct OrbitCamera: Hashable, Sendable {
    public var yaw: Double
    public var tilt: Double
    public var distance: Double
    public var target: SIMD3<Double>
    /// Depth spread 0…1.65 (0–165 %); 0 collapses depth while keeping the meshes.
    public var spread: Double

    public init(yaw: Double, tilt: Double, distance: Double, target: SIMD3<Double>, spread: Double) {
        self.yaw = yaw; self.tilt = tilt; self.distance = distance; self.target = target; self.spread = spread
    }

    /// Home: yaw 0, tilt 0.36, distance 1000, target at the origin, spread 100 %.
    public static let home = OrbitCamera(yaw: 0, tilt: 0.36, distance: 1000, target: .zero, spread: 1)
    public static let near = 3.0
    public static let far = 6000.0

    // MARK: Projection (§4.3)

    /// D: the distance grows a little with sideways yaw and with tilt away from the home tilt.
    public func effectiveDistance(_ vp: SpatialViewport) -> Double {
        let side = abs(sin(yaw)) * (vp.isCompact ? 81 : 125)
        let lean = abs(sin(tilt - SpatialFrame.a)) * 245
        return distance + min(1, distance / 1000) * (side + lean)
    }

    /// f: the focal length in points.
    public func focal(_ vp: SpatialViewport) -> Double {
        let c = vp.isCompact
        let byWidth = vp.width / (c ? 520 : 1000)
        let byHeight = (vp.height - (c ? 37 : 0)) / (c ? 695 : 602)
        return 1000 * min(byWidth, byHeight)
    }

    public var back: SIMD3<Double> { SIMD3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt)) }
    public var right: SIMD3<Double> { SIMD3(cos(yaw), 0, -sin(yaw)) }
    public var up: SIMD3<Double> { simd_cross(back, right) }

    /// The eye position in scene units.
    public func eye(_ vp: SpatialViewport) -> SIMD3<Double> { target + effectiveDistance(vp) * back }

    /// The compact layout shifts the picture up by 17 points (room for the bottom sheet's handle).
    static func compactShift(_ vp: SpatialViewport) -> Double { vp.isCompact ? 17 : 0 }

    /// Project a scene point to viewport points. Nil when the viewport is unusable or the point is not between the near
    /// and far planes (clipped before dividing). Points off screen are returned (not culled).
    public func project(_ p: SIMD3<Double>, in vp: SpatialViewport) -> SpatialProjection? {
        guard vp.isUsable else { return nil }
        let q = p - target
        let z = effectiveDistance(vp) - simd_dot(q, back)
        guard z > Self.near, z < Self.far else { return nil }
        let f = focal(vp)
        let x = vp.width / 2 + f * simd_dot(q, right) / z
        let y = vp.height / 2 - Self.compactShift(vp) - f * simd_dot(q, up) / z
        return SpatialProjection(x: x, y: y, depth: z)
    }

    /// The world → clip matrix for Metal, the same calculation as `project`: clip W = Z, clip X = 2f·dot(q,right)/W,
    /// clip Y = 2f·dot(q,up)/H (+ 34Z/H when compact), clip Z = far·(Z − near)/(far − near).
    public func clipMatrix(_ vp: SpatialViewport) -> simd_float4x4 {
        let f = focal(vp), d = effectiveDistance(vp)
        let r = right, u = up, b = back, t = target
        // Z = d − dot(p − t, b) = dot(p, −b) + (d + dot(t, b))
        let zRow = SIMD4<Double>(-b.x, -b.y, -b.z, d + simd_dot(t, b))
        let sx = 2 * f / vp.width, sy = 2 * f / vp.height
        let xRow = sx * SIMD4<Double>(r.x, r.y, r.z, -simd_dot(r, t))
        let shift = vp.isCompact ? 34 / vp.height : 0
        let yRow = sy * SIMD4<Double>(u.x, u.y, u.z, -simd_dot(u, t)) + shift * zRow
        let a = Self.far / (Self.far - Self.near)
        let depthRow = a * zRow + SIMD4<Double>(0, 0, 0, -a * Self.near)
        return simd_float4x4(rows: [SIMD4<Float>(xRow), SIMD4<Float>(yRow), SIMD4<Float>(depthRow), SIMD4<Float>(zRow)])
    }

    // MARK: Interaction (§5) — pure state changes; the gesture state machine lives in the UI.

    public static let tiltLimit = 1.36
    /// The reference case's limits; live data passes its own scene bounds.
    public static let referenceDistance: ClosedRange<Double> = 340...2120
    public static let referenceTargetLimit = 590.0

    /// Drag: yaw −0.007·Δx, tilt +0.006·Δy (clamped to ±1.36); full yaw allowed.
    public mutating func orbit(dx: Double, dy: Double) {
        yaw -= 0.007 * dx
        tilt = Self.clampTilt(tilt + 0.006 * dy)
    }

    /// Arrow keys: 0.47 rad of yaw per left/right step, 0.24 rad of tilt per up/down step.
    public mutating func step(yawSteps: Int, tiltSteps: Int) {
        yaw += 0.47 * Double(yawSteps)
        tilt = Self.clampTilt(tilt + 0.24 * Double(tiltSteps))
    }

    /// Pan: the target moves by (−Δx·right + Δy·up)·d/f, kept within `limit` of the origin.
    public mutating func pan(dx: Double, dy: Double, in vp: SpatialViewport, limit: Double = referenceTargetLimit) {
        let f = focal(vp)
        guard f > 0 else { return }
        var t = target + (-dx * right + dy * up) * (distance / f)
        let len = simd_length(t)
        if len > limit { t *= limit / len }
        target = t
    }

    /// Pinch: the distance is divided by the incremental scale.
    public mutating func pinch(scale: Double, limits: ClosedRange<Double> = referenceDistance) {
        guard scale > 0, scale.isFinite else { return }
        distance = Self.clamp(distance / scale, limits)
    }

    /// Wheel or trackpad scroll: × exp(0.0016 · Δ), Δ clamped to ±130.
    public mutating func wheel(delta: Double, limits: ClosedRange<Double> = referenceDistance) {
        let d = min(130, max(-130, delta))
        distance = Self.clamp(distance * exp(0.0016 * d), limits)
    }

    /// The + and − buttons: × 0.81 (closer) or × 1.24 (farther).
    public mutating func zoomButton(closer: Bool, limits: ClosedRange<Double> = referenceDistance) {
        distance = Self.clamp(distance * (closer ? 0.81 : 1.24), limits)
    }

    static func clampTilt(_ t: Double) -> Double { min(tiltLimit, max(-tiltLimit, t)) }
    static func clamp(_ x: Double, _ r: ClosedRange<Double>) -> Double { min(r.upperBound, max(r.lowerBound, x)) }

    // MARK: Travel (focus and home): 675 ms smoothstep t²(3 − 2t) on the shortest yaw arc.

    public static let travelSeconds = 0.675

    /// The camera `fraction` (0…1 of the travel time) of the way from `a` to `b`.
    public static func travel(from a: OrbitCamera, to b: OrbitCamera, fraction: Double) -> OrbitCamera {
        let t = min(1, max(0, fraction))
        let s = t * t * (3 - 2 * t)
        var dy = (b.yaw - a.yaw).truncatingRemainder(dividingBy: 2 * .pi)
        if dy > .pi { dy -= 2 * .pi } else if dy < -.pi { dy += 2 * .pi }
        return OrbitCamera(yaw: a.yaw + dy * s, tilt: a.tilt + (b.tilt - a.tilt) * s,
                           distance: a.distance + (b.distance - a.distance) * s,
                           target: a.target + (b.target - a.target) * s, spread: a.spread + (b.spread - a.spread) * s)
    }

    /// Home keeping the number of whole turns already made (so Home never spins the scene round).
    public func homed() -> OrbitCamera {
        var h = Self.home
        h.yaw = yaw - atan2(sin(yaw), cos(yaw))
        return h
    }
}
