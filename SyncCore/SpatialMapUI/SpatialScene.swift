//
//  SpatialScene.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4 — what the renderer draws for one snapshot at one width class and depth
//  spread: every glyph part as an instance of a cached canonical mesh (batched by mesh), the links' tubes in one combined
//  mesh, arrows and dashes as instances, and the frame-local pick table (pick number → the snapshot's own ID; 0 is
//  nothing). Built on the CPU from the snapshot only — nothing outside the snapshot can be drawn or picked. Rebuilt only
//  when the snapshot, the width class or the spread changes; camera motion only changes uniforms.
//

import Foundation
import os
import simd

/// Process-wide monotonic counters: scene identities (one per build) and scene generations (one per shell request). Every
/// caller asks here, so no two scenes in the process share a generation from the shell or an identity from a build.
public nonisolated enum SpatialSceneCounter {
    private static let identities = OSAllocatedUnfairLock<UInt64>(initialState: 0)
    private static let generations = OSAllocatedUnfairLock<Int>(initialState: 0)

    /// A new scene identity (never 0, never reused in this process).
    public static func next() -> UInt64 { identities.withLock { $0 += 1; return $0 } }

    /// A new generation for a scene request (never reused in this process).
    public static func nextGeneration() -> Int { generations.withLock { $0 += 1; return $0 } }
}

public nonisolated struct SpatialScene: Sendable {

    public struct Batch: Sendable, Equatable {
        public let mesh: SpatialMeshKey
        public let range: Range<Int>
    }

    public let generation: Int
    /// Unique per build in this process (never reused, whatever generation a caller passes): the renderer uploads by it
    /// and a pick patch carries it, so a reused generation can never upload late or pick against another scene.
    public let identity: UInt64
    public let snapshot: SpatialSnapshot
    public let compact: Bool
    public let spread: Double
    /// Scene-unit centres of the nodes, and the trimmed curves of the links.
    public let centres: [SpatialID: SIMD3<Double>]
    public let curves: [SpatialID: SpatialCurve]
    /// Canonical-mesh instances (sorted by mesh), then one instance per tube at `tubeBase`.
    public let instances: [SpatialInstance]
    public let batches: [Batch]
    public let tubes: SpatialMeshData
    public let tubeBase: Int
    /// pickIDs[n − 1] is the ID drawn with pick number n.
    public let pickIDs: [SpatialID]

    public var meshScale: Double { compact ? 0.78 : 1 }

    public func id(forPick n: UInt32) -> SpatialID? {
        n == 0 || Int(n) > pickIDs.count ? nil : pickIDs[Int(n) - 1]
    }

    public func pick(for id: SpatialID) -> UInt32? {
        pickIDs.firstIndex(of: id).map { UInt32($0 + 1) }
    }

    public static func build(_ snapshot: SpatialSnapshot, compact: Bool, spread: Double, generation: Int) -> SpatialScene {
        let meshScale = compact ? 0.78 : 1.0
        let pickIDs = snapshot.nodes.map(\.id) + snapshot.links.map(\.id)
        var pickOf: [SpatialID: UInt32] = [:]
        for (i, id) in pickIDs.enumerated() { pickOf[id] = UInt32(i + 1) }

        var parts: [(key: SpatialMeshKey, instance: SpatialInstance)] = []
        var centres: [SpatialID: SIMD3<Double>] = [:]
        for n in snapshot.nodes {
            let c = SpatialLayout.world(n.placement, spread: spread)
            centres[n.id] = c
            let base = SpatialTransform.translate(c) * SpatialGlyphs.groupRotation(n)
                * SpatialTransform.scale(SIMD3(repeating: meshScale))
            let pick = pickOf[n.id] ?? 0
            for p in SpatialGlyphs.parts(n) {
                parts.append((p.mesh, SpatialInstance(model: base * p.transform, color: p.color, unlit: p.unlit, pick: pick)))
            }
        }

        let bends = SpatialLayout.parallelBends(snapshot.links)
        var curves: [SpatialID: SpatialCurve] = [:]
        var tubes = SpatialMeshData()
        var tubeInstances: [SpatialInstance] = []
        for l in snapshot.links {
            guard let a = snapshot.node(l.from), let b = snapshot.node(l.to),
                  let ca = centres[l.from], let cb = centres[l.to] else { continue }
            let curve = SpatialCurve.make(from: ca, to: cb, bend: bends[l.id] ?? 0,
                                          lift: SpatialCurve.lift(featured: l.featured), spread: spread,
                                          fromMargin: SpatialCurve.margin(radius: a.radius, kind: a.kind, meshScale: meshScale),
                                          toMargin: SpatialCurve.margin(radius: b.radius, kind: b.kind, meshScale: meshScale))
            curves[l.id] = curve
            let color = SpatialPalette.link(l, from: a.kind, to: b.kind)
            let pick = pickOf[l.id] ?? 0
            if l.state == .established {
                SpatialMeshes.appendTube(curve, radius: SpatialCurve.tubeRadius(featured: l.featured),
                                         part: UInt32(tubeInstances.count), to: &tubes)
                tubeInstances.append(SpatialInstance(model: matrix_identity_double4x4, color: color, unlit: true, pick: pick))
                if l.directed {
                    let arrow = curve.arrow
                    let m = SpatialTransform.translate(arrow.position) * SpatialTransform.align(arrow.direction)
                        * SpatialTransform.scale(SIMD3(SpatialCurve.arrowRadius, SpatialCurve.arrowHeight, SpatialCurve.arrowRadius))
                    parts.append((.cone(segments: 10), SpatialInstance(model: m, color: color, unlit: true, pick: pick)))
                }
            } else {
                // Unresolved: 18 dashes, no definitive arrowhead.
                for d in SpatialCurve.dashes {
                    let m = SpatialTransform.rod(curve.point(at: d.lowerBound), curve.point(at: d.upperBound), SpatialCurve.dashRadius)
                    parts.append((.cylinder(segments: 8), SpatialInstance(model: m, color: color, unlit: true, pick: pick)))
                }
            }
        }

        // Stable sort by mesh (then by original order) so each mesh is one instanced draw.
        let ordered = parts.enumerated().sorted { x, y in
            x.element.key != y.element.key ? x.element.key < y.element.key : x.offset < y.offset
        }.map(\.element)
        var batches: [Batch] = []
        var start = 0
        for i in 0..<ordered.count where i == ordered.count - 1 || ordered[i + 1].key != ordered[i].key {
            batches.append(Batch(mesh: ordered[i].key, range: start..<(i + 1)))
            start = i + 1
        }
        let instances = ordered.map(\.instance) + tubeInstances
        return SpatialScene(generation: generation, identity: SpatialSceneCounter.next(), snapshot: snapshot, compact: compact, spread: spread,
                            centres: centres, curves: curves, instances: instances, batches: batches,
                            tubes: tubes, tubeBase: ordered.count, pickIDs: pickIDs)
    }
}
