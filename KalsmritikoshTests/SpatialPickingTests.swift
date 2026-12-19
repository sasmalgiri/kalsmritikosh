//
//  SpatialPickingTests.swift
//  KalsmritikoshTests
//
//  3D kit (owner instructions 2026-12-15) §4.5 item 5 and §7 stage 3 gate — real GPU picking (the depth-tested r32Uint
//  pick pass of the production renderer, from the app's default Metal library) resolved by the production rule:
//    • every visible fixture node AND every link is individually reachable by a tap, in the missing and received states,
//      at the regular and compact widths;
//    • an occluded item cannot steal a tap: a glyph hidden behind a nearer one, and a link passing behind a glyph, are
//      never selected through it;
//    • an isolated trace's pick table holds only its records (a hidden record cannot be tapped).
//  Synthetic fixture data only.
//

import CoreGraphics
import Foundation
import simd
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("3D map picking on the GPU (fixture only)", .serialized)
struct SpatialPickingTests {

    static func renderer() throws -> SpatialRenderer {
        switch SpatialRenderer.make() {
        case .success(let r): return r
        case .failure(let f): throw f
        }
    }

    /// What a tap at `p` selects (the production path: pick patch → SpatialPicking.resolve).
    static func tap(_ r: SpatialRenderer, _ scene: SpatialScene, _ cam: OrbitCamera, _ vp: SpatialViewport, _ p: CGPoint) -> SpatialPickOutcome {
        guard let patch = r.pickPatch(scene: scene, camera: cam, viewport: vp, at: p) else { return .nothing }
        return SpatialPicking.resolve(patch, sceneGeneration: scene.generation, sceneIdentity: scene.identity, idForPick: scene.id(forPick:))
    }

    /// A screen point where a tap selects exactly `id` (a node's centre; a link: points along its curve), or nil.
    static func reachingPoint(_ id: SpatialID, _ r: SpatialRenderer, _ scene: SpatialScene, _ cam: OrbitCamera,
                              _ vp: SpatialViewport) -> CGPoint? {
        var candidates: [SIMD3<Double>] = []
        if let c = scene.centres[id] { candidates.append(c) }
        if let curve = scene.curves[id] {
            // Dash centres first (an unresolved link is drawn only there), then the rest of the curve.
            for k in 0..<SpatialCurve.dashCount { candidates.append(curve.point(at: (Double(k) + 0.26) / Double(SpatialCurve.dashCount))) }
            for t in stride(from: 0.05, through: 0.95, by: 0.02) { candidates.append(curve.point(at: t)) }
        }
        // A glyph seen edge-on may be open at its exact centre (sheets with gaps): try points around it too.
        let offsets: [(Double, Double)] = scene.centres[id] == nil ? [(0, 0)]
            : [(0, 0), (0.3, 0), (-0.3, 0), (0, 0.3), (0, -0.3), (0.3, 0.3), (-0.3, -0.3), (0.3, -0.3), (-0.3, 0.3)]
        let radius = scene.snapshot.node(id).map { $0.radius * vp.meshScale } ?? 0
        for c in candidates {
            guard let p = cam.project(c, in: vp) else { continue }
            let r2 = radius * cam.focal(vp) / max(p.depth, 10)
            for (ox, oy) in offsets {
                let pt = CGPoint(x: p.x + ox * r2, y: p.y + oy * r2)
                guard pt.x > 1, pt.y > 1, pt.x < vp.width - 1, pt.y < vp.height - 1 else { continue }
                if tap(r, scene, cam, vp, pt) == .hit(id) { return pt }
            }
        }
        return nil
    }

    @Test("Every visible fixture node and link is individually reachable by a tap (missing and received; regular and compact)")
    func everyItemReachable() throws {
        let r = try Self.renderer()
        let file = try SpatialFixture.load()
        let views: [(SpatialViewport, Bool)] = [(SpatialViewport(width: 1036, height: 615), false), (SpatialViewport(width: 380, height: 410), true)]
        var generation = 30
        for (vp, compact) in views {
            for state in [SpatialFixture.CaseState.missing, .received] {
                let snap = try SpatialFixture.snapshot(file, compact: compact, state: state)
                // Each scene its own generation (as the shell does); the renderer uploads by the scene's unique identity.
                generation += 1
                let scene = SpatialScene.build(snap, compact: compact, spread: 1, generation: generation)
                for id in snap.nodes.map(\.id) + snap.links.map(\.id) {
                    #expect(Self.reachingPoint(id, r, scene, .home, vp) != nil, "\(id) not reachable (\(state), compact \(compact))")
                }
            }
        }
    }

    @Test("An occluded glyph cannot steal a tap; a link passing behind a glyph is not selected through it")
    func occlusion() throws {
        let r = try Self.renderer()
        let vp = SpatialViewport(width: 1036, height: 615)
        let scope = ScopeToken(caseID: "occ", revision: "1", permissionEpoch: 1, filterGeneration: 1)
        func node(_ id: String, u: Double, v: Double, depth: Double) -> SpatialNode {
            SpatialNode(id: SpatialID(caseID: "occ", originType: "t", recordID: id), kind: .document, title: id, subtitle: "",
                        state: .established, origins: [], placement: SpatialPlacement(u: u, v: v, depth: depth), radius: 34)
        }
        // "far" sits straight behind "near" along the home view; "left" and "right" are joined by a link that passes
        // behind "near" (the link is lifted toward the viewer only 18 units, the glyph is 200 units nearer).
        let near = node("near", u: 0, v: 0, depth: 0.2)
        let far = node("far", u: 0, v: 0, depth: -0.2)
        let left = node("left", u: -300, v: 0, depth: -0.2), right = node("right", u: 300, v: 0, depth: -0.2)
        let link = SpatialLink(id: SpatialID(caseID: "occ", originType: "link", recordID: "lr"), from: left.id, to: right.id,
                               relation: "Records", directed: true, state: .established, basis: [], bend: 0)
        let snap = try SpatialSnapshot(scope: scope, nodes: [near, far, left, right], links: [link])
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 9)
        let cam = OrbitCamera.home
        let cFar = try #require(scene.centres[far.id]), cNear = try #require(scene.centres[near.id])
        let pFar = try #require(cam.project(cFar, in: vp))
        let pNear = try #require(cam.project(cNear, in: vp))
        #expect(hypot(pFar.x - pNear.x, pFar.y - pNear.y) < 34 * cam.focal(vp) / pNear.depth * 0.8, "the far glyph is behind the near one")
        #expect(Self.tap(r, scene, cam, vp, CGPoint(x: pFar.x, y: pFar.y)) == .hit(near.id), "the far glyph's centre selects the near glyph")
        // Where the link's curve passes behind the near glyph, the tap selects the glyph, not the link.
        let curve = try #require(scene.curves[link.id])
        let mid = try #require(cam.project(curve.midpoint, in: vp))
        #expect(Self.tap(r, scene, cam, vp, CGPoint(x: mid.x, y: mid.y)) == .hit(near.id))
        // The link itself is still reachable where it is visible.
        #expect(Self.reachingPoint(link.id, r, scene, cam, vp) != nil)
        // From the side (yaw 0.8 rad) the far glyph is no longer hidden and is reachable on its own.
        var side = cam; side.yaw = 0.8
        #expect(Self.reachingPoint(far.id, r, scene, side, vp) != nil)
    }

    @Test("An isolated trace can be tapped only on its own records; records outside it are not in the pick table")
    func isolatedTracePicking() throws {
        let r = try Self.renderer()
        let file = try SpatialFixture.load()
        let vp = SpatialViewport(width: 1036, height: 615)
        let full = try SpatialFixture.snapshot(file, compact: false, state: .missing)
        let trace = full.restricted(to: Set(file.traceIDs.map(SpatialFixture.id)))
        let scene = SpatialScene.build(trace, compact: false, spread: 1, generation: 4)
        #expect(Set(scene.pickIDs) == Set(trace.nodes.map(\.id) + trace.links.map(\.id)))
        let a = try #require(full.node(SpatialFixture.id("a")))
        let pa = try #require(OrbitCamera.home.project(SpatialLayout.world(a.placement, spread: 1), in: vp))
        let outcome = Self.tap(r, scene, .home, vp, CGPoint(x: pa.x, y: pa.y))
        if case .hit(let id) = outcome { #expect(trace.node(id) != nil || trace.link(id) != nil) }
        if case .choose(let ids) = outcome { #expect(ids.allSatisfy { trace.node($0) != nil || trace.link($0) != nil }) }
        #expect(outcome != .hit(a.id), "P-41 is outside the P-42 trace and cannot be tapped")
    }

    @Test("A reused generation cannot pick against a stale scene: the renderer re-uploads by identity and a patch resolves only in its own scene")
    func reusedGenerationIsGuarded() throws {
        let r = try Self.renderer()
        let vp = SpatialViewport(width: 1036, height: 615)
        let scope = ScopeToken(caseID: "gen", revision: "1", permissionEpoch: 1, filterGeneration: 1)
        func node(_ id: String, u: Double) -> SpatialNode {
            SpatialNode(id: SpatialID(caseID: "gen", originType: "t", recordID: id), kind: .document, title: id, subtitle: "",
                        state: .established, origins: [], placement: SpatialPlacement(u: u, v: 0, depth: 0), radius: 34)
        }
        // Two different scenes built by careless callers with the SAME generation number.
        let a = SpatialScene.build(try SpatialSnapshot(scope: scope, nodes: [node("left", u: -300)], links: []), compact: false, spread: 1, generation: 5)
        let b = SpatialScene.build(try SpatialSnapshot(scope: scope, nodes: [node("right", u: 300)], links: []), compact: false, spread: 1, generation: 5)
        #expect(a.generation == b.generation && a.identity != b.identity)
        let centre = try #require(b.centres[b.pickIDs[0]])
        let right = try #require(OrbitCamera.home.project(centre, in: vp))
        let pt = CGPoint(x: right.x, y: right.y)
        // Draw A, then B: B's buffers are uploaded although the generation did not change, so B's glyph is hit.
        _ = r.pickPatch(scene: a, camera: .home, viewport: vp, at: pt)
        #expect(r.preparedIdentity == a.identity)
        #expect(Self.tap(r, b, .home, vp, pt) == .hit(b.pickIDs[0]))
        #expect(r.preparedIdentity == b.identity)
        // A patch drawn from B is refused by A's table (same generation, other identity) — never resolved as A's pick 1.
        let patch = try #require(r.pickPatch(scene: b, camera: .home, viewport: vp, at: pt))
        #expect(patch.value(patch.centreX, patch.centreY) == 1)
        #expect(SpatialPicking.resolve(patch, sceneGeneration: a.generation, sceneIdentity: a.identity, idForPick: a.id(forPick:)) == .nothing)
        // The shell's generation counter never repeats.
        let g1 = SpatialSceneCounter.nextGeneration(), g2 = SpatialSceneCounter.nextGeneration()
        #expect(g2 > g1)
    }
}
