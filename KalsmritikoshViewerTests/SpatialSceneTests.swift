//
//  SpatialSceneTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §4.2/§4.4 — the scene the renderer draws, checked on the CPU: GPU layouts match
//  the shader structs, every fixture glyph is a solid with real thickness on all three axes (not a flat icon), canonical
//  meshes are shared and instanced, established links have a tube and (directed) one arrow, unresolved links have 18
//  dashes and no arrow, and the pick table holds exactly the snapshot's IDs.
//

import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map scene: glyphs, instancing, links and pick table")
struct SpatialSceneTests {

    @Test("CPU layouts match SpatialShaders.metal")
    func layouts() {
        #expect(MemoryLayout<SpatialVertex>.stride == 28)
        #expect(MemoryLayout<SpatialInstance>.stride == 144)
        #expect(MemoryLayout<SpatialUniforms>.stride == 304)   // 256 + stage base, glow and grid colour (owner 2026-12-18)
        #expect(MemoryLayout<SpatialGridVertex>.stride == 16)
    }

    /// The extent of everything drawn for one pick number, in scene units.
    static func extent(_ scene: SpatialScene, pick: UInt32) -> SIMD3<Double> {
        var lo = SIMD3<Double>(repeating: .infinity), hi = SIMD3<Double>(repeating: -.infinity)
        for b in scene.batches {
            let mesh = SpatialMeshes.data(b.mesh)
            for i in b.range where scene.instances[i].pick == pick {
                let f = scene.instances[i].model
                let m = simd_double4x4(SIMD4<Double>(f.columns.0), SIMD4<Double>(f.columns.1),
                                       SIMD4<Double>(f.columns.2), SIMD4<Double>(f.columns.3))
                for v in mesh.vertices {
                    let p = m * SIMD4(v.position, 1)
                    lo = simd_min(lo, SIMD3(p.x, p.y, p.z)); hi = simd_max(hi, SIMD3(p.x, p.y, p.z))
                }
            }
        }
        return hi - lo
    }

    @Test("Every fixture glyph is a solid with thickness on all three axes, in both width classes")
    func glyphsHaveThickness() throws {
        let file = try SpatialFixture.load()
        for compact in [false, true] {
            for state in [SpatialFixture.CaseState.missing, .received] {
                let snap = try SpatialFixture.snapshot(file, compact: compact, state: state)
                let scene = SpatialScene.build(snap, compact: compact, spread: 1, generation: 1)
                for n in snap.nodes {
                    let e = Self.extent(scene, pick: try #require(scene.pick(for: n.id)))
                    #expect(e.x > 20 && e.y > 20 && e.z > 8, "\(n.id) \(n.kind) extent \(e)")
                }
            }
        }
    }

    @Test("Canonical meshes are shared: a handful of meshes, many instances, one draw per mesh")
    func instancing() throws {
        let snap = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false)
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
        #expect(Set(scene.batches.map(\.mesh)).count == scene.batches.count)
        #expect(scene.batches.count < 30)
        #expect(scene.tubeBase > 100)
        #expect(scene.batches.map(\.range.count).reduce(0, +) == scene.tubeBase)
    }

    @Test("Links: established → tube + arrow; unresolved → 18 dashes and no arrow; the pick table is the snapshot's IDs")
    func links() throws {
        let file = try SpatialFixture.load()
        for (state, unresolved) in [(SpatialFixture.CaseState.missing, 3), (.received, 0)] {
            let snap = try SpatialFixture.snapshot(file, compact: false, state: state)
            let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
            #expect(scene.pickIDs == snap.nodes.map(\.id) + snap.links.map(\.id))
            #expect(scene.instances.count - scene.tubeBase == 11 - unresolved)
            let cones = scene.batches.first { $0.mesh == .cone(segments: 10) }?.range.count ?? 0
            #expect(cones == 11 - unresolved)
            for l in snap.links where l.state != .established {
                let pick = try #require(scene.pick(for: l.id))
                let rods = scene.batches.filter { $0.mesh == .cylinder(segments: 8) }
                    .flatMap { Array($0.range) }.filter { scene.instances[$0].pick == pick }
                #expect(rods.count == 18)
                #expect(!scene.instances[scene.tubeBase...].contains { $0.pick == pick })
            }
            #expect(scene.id(forPick: 0) == nil && scene.id(forPick: UInt32(scene.pickIDs.count + 1)) == nil)
            #expect(scene.tubes.vertices.count == (11 - unresolved) * 33 * 7)
        }
    }

    @Test("Zero depth spread collapses depth but keeps every mesh")
    func flatDepth() throws {
        let snap = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false)
        let full = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
        let flat = SpatialScene.build(snap, compact: false, spread: 0, generation: 2)
        #expect(flat.instances.count == full.instances.count)
        for c in flat.centres.values { #expect(abs(simd_dot(c, SpatialFrame.basis)) < 1e-9) }
    }

    @Test("Other domain kinds get their own solid glyphs; unknown kinds a neutral solid")
    func otherKinds() throws {
        let kinds: [SpatialKind] = [.person, .organisation, .event, .location, .document, .unknown, .credit, .gap, .question]
        let nodes = kinds.enumerated().map { i, k in
            SpatialNode(id: SpatialID("k\(i)"), kind: k, title: k.rawValue, subtitle: "", state: .established, origins: [],
                        placement: SpatialPlacement(u: Double(i) * 120 - 480, v: 0, depth: 0), radius: SpatialGlyphs.radius(k))
        }
        let snap = try SpatialSnapshot(scope: SpatialFixture.scope, nodes: nodes, links: [])
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
        for n in nodes {
            let e = Self.extent(scene, pick: try #require(scene.pick(for: n.id)))
            #expect(e.x > 15 && e.y > 15 && e.z > 8, "\(n.kind) extent \(e)")
        }
    }
}
