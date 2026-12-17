//
//  SpatialArrange.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner 2026-12-17 (3D editing): the pure geometry of carrying a record in the 3D map.
//    • A screen point is a ray from the eye (the inverse of OrbitCamera.project).
//    • A carried record stays in its own depth lane: the ray meets the plane of that lane (the home plane moved along
//      `basis` by the lane's depth), and the meeting point is read back as a home-plane placement (u, v) at the same depth.
//      Depth is never changed by a carry: it separates objects for viewing only and is the host's to assign.
//    • Dropping on another record names it (the link editor opens); dropping elsewhere is a move. The drop target is the
//      nearest drawn record whose projected glyph contains the point (at least `minimumReach` points), never the carried one.
//  Pure value code; no I/O.
//

import Foundation
import simd

public nonisolated enum SpatialArrange {

    /// The ray through a viewport point: origin at the eye, unit direction into the scene. Nil for an unusable viewport.
    public static func ray(x: Double, y: Double, camera c: OrbitCamera, in vp: SpatialViewport) -> (origin: SIMD3<Double>, direction: SIMD3<Double>)? {
        guard vp.isUsable else { return nil }
        let f = c.focal(vp)
        guard f > 0 else { return nil }
        // project: x = w/2 + f·(q·right)/z, y = h/2 − shift − f·(q·up)/z, z = D − q·back (q = p − target). A point on the ray
        // at view depth s is eye + s·(a·right + b·up − back) with a = (x − w/2)/f, b = (h/2 − shift − y)/f.
        let a = (x - vp.width / 2) / f
        let b = (vp.height / 2 - OrbitCamera.compactShift(vp) - y) / f
        let d = a * c.right + b * c.up - c.back
        return (c.eye(vp), simd_normalize(d))
    }

    /// Where a record at `depth` lands when carried to the viewport point (x, y): the placement on its own depth lane.
    /// Nil when the ray runs parallel to the lane's plane or meets it behind the eye.
    public static func placement(dropAt x: Double, _ y: Double, depth: Double, spread: Double,
                                 camera: OrbitCamera, in vp: SpatialViewport) -> SpatialPlacement? {
        guard let r = ray(x: x, y: y, camera: camera, in: vp) else { return nil }
        let n = SpatialFrame.basis
        let k = 1000 * depth * spread           // the lane: dot(P, basis) = k
        let den = simd_dot(r.direction, n)
        guard abs(den) > 1e-9 else { return nil }
        let s = (k - simd_dot(r.origin, n)) / den
        guard s > OrbitCamera.near, s.isFinite else { return nil }
        let p = r.origin + s * r.direction
        return SpatialPlacement(u: p.x, v: simd_dot(p, SpatialFrame.vertical), depth: depth)
    }

    /// The smallest reach (points) of a drop target, so a far, small glyph can still be hit with a finger.
    public static let minimumReach = 22.0

    /// The record a carried item is dropped on: the nearest drawn record (not `carried`) whose projected glyph reaches the
    /// point. `centres` are the scene-unit centres the scene drew; `radii` the records' glyph radii.
    public static func dropTarget(x: Double, y: Double, carried: SpatialID, centres: [SpatialID: SIMD3<Double>],
                                  radii: [SpatialID: Double], camera: OrbitCamera, in vp: SpatialViewport) -> SpatialID? {
        let f = camera.focal(vp)
        var best: (SpatialID, Double)?
        for (id, c) in centres where id != carried {
            guard let p = camera.project(c, in: vp) else { continue }
            let reach = max(minimumReach, (radii[id] ?? 30) * vp.meshScale * f / p.depth)
            let d = hypot(p.x - x, p.y - y)
            guard d <= reach else { continue }
            if let (bid, bd) = best, bd < d || (bd == d && bid < id) { continue }
            best = (id, d)
        }
        return best?.0
    }

    /// A Home that shows every record (owner 2026-12-17, simulator walk: on an iPhone the radial layout ran off the screen
    /// and Fit returned to a Home that cut it off): the standard tilt and yaw, the target at the records' centre, and the
    /// distance at least 1000 and far enough for the farthest record (plus its glyph) to fit the viewport, within `limits`.
    public static func framing(_ nodes: [SpatialNode], spread: Double, in vp: SpatialViewport,
                               limits: ClosedRange<Double> = OrbitCamera.referenceDistance) -> OrbitCamera {
        var cam = OrbitCamera.home
        guard !nodes.isEmpty, vp.isUsable else { return cam }
        let points = nodes.map { SpatialLayout.world($0.placement, spread: spread) }
        let centre = points.reduce(SIMD3<Double>.zero, +) / Double(points.count)
        cam.target = centre
        let reach = zip(nodes, points).map { n, p in simd_length(p - centre) + n.radius * 1.6 }.max() ?? 0
        let f = cam.focal(vp)
        let half = min(vp.width / 2, (vp.height - (vp.isCompact ? 37 : 0)) / 2) * 0.82
        guard f > 0, half > 0 else { return cam }
        let needed = reach * f / half
        cam.distance = min(limits.upperBound, max(limits.lowerBound, max(1000, needed)))
        return cam
    }
}
