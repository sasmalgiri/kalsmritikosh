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
    /// The high-detail path (owner 2026-12-17; empty with the switch off): records drawn with a studio model instead of
    /// their glyph, and caution markers beside glyphs. Their detail level is chosen per frame by the renderer.
    public let studio: [SpatialStudioItem]
    /// The checked studio meshes the items refer to (nil with the switch off).
    public let library: SpatialStudioLibrary?
    /// The app appearance the colours were made for (owner 2026-12-18).
    public var appearance: SpatialAppearance = .dark

    public var meshScale: Double { compact ? 0.78 : 1 }

    public func id(forPick n: UInt32) -> SpatialID? {
        n == 0 || Int(n) > pickIDs.count ? nil : pickIDs[Int(n) - 1]
    }

    public func pick(for id: SpatialID) -> UInt32? {
        pickIDs.firstIndex(of: id).map { UInt32($0 + 1) }
    }

    public static func build(_ snapshot: SpatialSnapshot, compact: Bool, spread: Double, generation: Int,
                             studio library: SpatialStudioLibrary? = nil, appearance: SpatialAppearance = .dark) -> SpatialScene {
        let meshScale = compact ? 0.78 : 1.0
        let pickIDs = snapshot.nodes.map(\.id) + snapshot.links.map(\.id)
        var pickOf: [SpatialID: UInt32] = [:]
        for (i, id) in pickIDs.enumerated() { pickOf[id] = UInt32(i + 1) }

        var parts: [(key: SpatialMeshKey, instance: SpatialInstance)] = []
        var centres: [SpatialID: SIMD3<Double>] = [:]
        var studio: [SpatialStudioItem] = []
        for n in snapshot.nodes {
            let c = SpatialLayout.world(n.placement, spread: spread)
            centres[n.id] = c
            let pick = pickOf[n.id] ?? 0
            if let library {
                if let asset = SpatialStudioAsset.of(n), let item = SpatialStudioItem.make(asset, node: n, centre: c, pick: pick,
                                                                                            meshScale: meshScale, library: library,
                                                                                            appearance: appearance) {
                    studio.append(item)
                } else {
                    appendGlyph(n, centre: c, pick: pick, meshScale: meshScale, appearance: appearance, to: &parts)
                }
                if SpatialStudioAsset.needsCaution(n),
                   let marker = SpatialStudioItem.caution(node: n, centre: c, pick: pick, meshScale: meshScale, library: library,
                                                          appearance: appearance) {
                    studio.append(marker)
                }
            } else {
                appendGlyph(n, centre: c, pick: pick, meshScale: meshScale, appearance: appearance, to: &parts)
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
            let base = SpatialPalette.link(l, from: a.kind, to: b.kind)
            let color = SpatialBrand.tone(base, like: base, appearance: appearance)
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
                            tubes: tubes, tubeBase: ordered.count, pickIDs: pickIDs, studio: studio,
                            library: studio.isEmpty ? nil : library, appearance: appearance)
    }

    /// The existing glyph of a record: every part an instance of a canonical mesh.
    static func appendGlyph(_ n: SpatialNode, centre c: SIMD3<Double>, pick: UInt32, meshScale: Double,
                            appearance: SpatialAppearance = .dark,
                            to parts: inout [(key: SpatialMeshKey, instance: SpatialInstance)]) {
        let base = SpatialTransform.translate(c) * SpatialGlyphs.groupRotation(n) * SpatialTransform.scale(SIMD3(repeating: meshScale))
        let record = SpatialPalette.node(n)
        for p in SpatialGlyphs.parts(n) {
            // Owner 2026-12-18: every part in the record's shade of the app's family, keeping its own lightness.
            let color = SpatialBrand.tone(p.color, like: record, appearance: appearance)
            parts.append((p.mesh, SpatialInstance(model: base * p.transform, color: color, unlit: p.unlit, pick: pick)))
        }
    }
}

/// One studio model in a scene: the record it stands for (its pick number), its model matrix, its world centre and
/// radius (for the detail level and culling) and one material instance per material group of LOD0 (every lower level
/// uses a subset of the same groups).
public nonisolated struct SpatialStudioItem: Sendable {
    public let id: SpatialID
    public let asset: SpatialStudioAsset
    /// True for the caution marker beside a record (its level follows the record's, one coarser).
    public let marker: Bool
    public let centre: SIMD3<Double>
    public let worldRadius: Double
    public let pick: UInt32
    /// Material group number → the instance drawn for it.
    public let instances: [Int: SpatialInstance]

    static func make(_ asset: SpatialStudioAsset, node n: SpatialNode, centre: SIMD3<Double>, pick: UInt32, meshScale: Double,
                     library: SpatialStudioLibrary, appearance: SpatialAppearance = .dark) -> SpatialStudioItem? {
        guard let l0 = library.level(asset, 0) else { return nil }
        let m = SpatialStudioPose.model(asset, centre: centre, radius: n.radius, boundingRadius: l0.boundingRadius, meshScale: meshScale)
        return SpatialStudioItem(id: n.id, asset: asset, marker: false, centre: centre, worldRadius: n.radius * meshScale, pick: pick,
                                 instances: instances(l0, model: m, pick: pick, like: SpatialPalette.node(n), appearance: appearance))
    }

    static func caution(node n: SpatialNode, centre: SIMD3<Double>, pick: UInt32, meshScale: Double,
                        library: SpatialStudioLibrary, appearance: SpatialAppearance = .dark) -> SpatialStudioItem? {
        guard let l0 = library.level(.reviewRequired, 0) else { return nil }
        let m = SpatialStudioPose.caution(centre: centre, radius: n.radius, boundingRadius: l0.boundingRadius, meshScale: meshScale)
        let at = centre + SpatialStudioPose.cautionOffset(radius: n.radius * meshScale)
        return SpatialStudioItem(id: n.id, asset: .reviewRequired, marker: true, centre: at,
                                 worldRadius: n.radius * SpatialStudioPose.cautionScale * meshScale, pick: pick,
                                 instances: instances(l0, model: m, pick: pick, like: SpatialBrand.attentionPink, appearance: appearance))
    }

    /// One material instance per group, each material in the record's shade of the app's family (owner 2026-12-18).
    static func instances(_ level: SpatialStudioLevel, model: simd_double4x4, pick: UInt32, like record: SpatialColor,
                          appearance: SpatialAppearance) -> [Int: SpatialInstance] {
        var out: [Int: SpatialInstance] = [:]
        for g in level.groups {
            let color = SpatialBrand.toneLinear(g.color, like: record, appearance: appearance)
            out[g.group] = SpatialInstance(model: model, linear: color, metallic: g.metallic, roughness: g.roughness, pick: pick)
        }
        return out
    }
}

/// One frame's studio draw list (pure): for each (asset, level, material group) a contiguous run of instances, so each
/// run is one instanced draw. Built only when the chosen levels change.
public nonisolated struct SpatialStudioPlan: Sendable {
    public struct Draw: Sendable, Equatable {
        public let asset: SpatialStudioAsset
        public let lod: Int
        public let firstIndex: Int
        public let indexCount: Int
        public let range: Range<Int>
    }
    public let instances: [SpatialInstance]
    public let draws: [Draw]
    /// Item index → the level it is drawn at (items culled this frame are absent).
    public let levels: [Int: Int]
    public var triangles: Int { draws.reduce(0) { $0 + $1.indexCount / 3 * $1.range.count } }

    public static func make(_ items: [SpatialStudioItem], levels: [Int: Int], library: SpatialStudioLibrary) -> SpatialStudioPlan {
        struct Key: Hashable, Comparable {
            let asset: SpatialStudioAsset, lod: Int, group: Int
            static func < (a: Key, b: Key) -> Bool { (a.asset, a.lod, a.group) < (b.asset, b.lod, b.group) }
        }
        var runs: [Key: [SpatialInstance]] = [:]
        var spans: [Key: (Int, Int)] = [:]
        for (i, item) in items.enumerated() {
            guard let lod = levels[i], let level = library.level(item.asset, lod) else { continue }
            for g in level.groups {
                guard let inst = item.instances[g.group] else { continue }
                let k = Key(asset: item.asset, lod: lod, group: g.group)
                runs[k, default: []].append(inst)
                spans[k] = (g.firstIndex, g.indexCount)
            }
        }
        var instances: [SpatialInstance] = []
        var draws: [Draw] = []
        for k in runs.keys.sorted() {
            guard let run = runs[k], let span = spans[k] else { continue }
            let start = instances.count
            instances += run
            draws.append(Draw(asset: k.asset, lod: k.lod, firstIndex: span.0, indexCount: span.1, range: start..<instances.count))
        }
        return SpatialStudioPlan(instances: instances, draws: draws, levels: levels)
    }
}
