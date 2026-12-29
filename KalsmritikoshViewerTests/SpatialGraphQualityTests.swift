//
//  SpatialGraphQualityTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15), production test matrix row "Graph quality": an empty case, one record,
//  disconnected groups, parallel links, cycles, self-links, coincident endpoints, long names, unknown kinds and collapsed
//  groups — no crash, no false relation, no unstable identity. Each graph goes through the production snapshot, the
//  phone adapter's placement (radial, components, depth lanes, collision pass), the scene build (CPU: instances, curves,
//  pick table) and the reading order. Synthetic graphs only.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map graph quality — empty, single, disconnected, parallel, cycles, self-links, coincident, long names, unknown kinds, groups")
struct SpatialGraphQualityTests {

    static let scope = ScopeToken(caseID: "gq", revision: "r1", permissionEpoch: 1, filterGeneration: 1)

    static func node(_ id: String, kind: SpatialKind = .document, title: String? = nil, u: Double = 0, v: Double = 0, group: String? = nil) -> SpatialNode {
        SpatialNode(id: SpatialID(caseID: "gq", originType: "t", recordID: id), kind: kind, title: title ?? id, subtitle: "", state: .established,
                    origins: [OriginKey(type: "t", recordID: id)], placement: SpatialPlacement(u: u, v: v, depth: 0), radius: 34, sourceGroup: group)
    }

    static func link(_ id: String, _ a: String, _ b: String, state: SpatialLinkState = .established) -> SpatialLink {
        SpatialLink(id: SpatialID(caseID: "gq", originType: "link", recordID: id), from: SpatialID(caseID: "gq", originType: "t", recordID: a),
                    to: SpatialID(caseID: "gq", originType: "t", recordID: b), relation: "Records", directed: true, state: state, basis: [])
    }

    /// Placement as the phone places a board without coordinates, then the scene; checks every invariant.
    @discardableResult
    static func check(_ nodes: [SpatialNode], _ links: [SpatialLink], sourceLocation: SourceLocation = #_sourceLocation) throws -> (SpatialSnapshot, SpatialScene) {
        let placed = ViewerSpatialAdapter.place(nodes, links: links, focus: nodes.first?.id)
        let snap = try SpatialSnapshot(scope: scope, nodes: placed, links: links)
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
        // Identity: one pick number per item, the table is exactly the snapshot's IDs.
        #expect(Set(scene.pickIDs).count == scene.pickIDs.count, sourceLocation: sourceLocation)
        #expect(Set(scene.pickIDs) == Set(snap.nodes.map(\.id) + snap.links.map(\.id)), sourceLocation: sourceLocation)
        // Geometry: every centre and every curve point finite.
        for c in scene.centres.values { #expect(c.x.isFinite && c.y.isFinite && c.z.isFinite, sourceLocation: sourceLocation) }
        for curve in scene.curves.values {
            for t in stride(from: 0.0, through: 1.0, by: 0.25) {
                let p = curve.point(at: t)
                #expect(p.x.isFinite && p.y.isFinite && p.z.isFinite, sourceLocation: sourceLocation)
            }
        }
        // No false relation: the only links are the snapshot's own; the reading order holds every item once.
        #expect(scene.curves.count == snap.links.count, sourceLocation: sourceLocation)
        let order = SpatialNavigation.order(snap)
        #expect(order.count == snap.nodes.count + snap.links.count && Set(order).count == order.count, sourceLocation: sourceLocation)
        // Stable: the same inputs in another order give the same snapshot and layout.
        let again = ViewerSpatialAdapter.place(nodes.reversed(), links: links.reversed(), focus: nodes.first?.id)
        #expect(try SpatialSnapshot(scope: scope, nodes: again, links: links.reversed()) == snap, sourceLocation: sourceLocation)
        return (snap, scene)
    }

    @Test("Empty case and a single record")
    func emptyAndSingle() throws {
        let (empty, scene) = try Self.check([], [])
        #expect(empty.nodes.isEmpty && scene.instances.isEmpty && scene.pickIDs.isEmpty)
        #expect(SpatialSnapshot.empty(Self.scope).nodes.isEmpty)
        let (one, _) = try Self.check([Self.node("a")], [])
        #expect(one.nodes.count == 1 && SpatialLayout.sceneRadius(one.nodes, spread: 1).isFinite)
        // The phone adapter on an empty board.
        let b = ViewerSpatialAdapterTests.board(nodes: [], edges: [])
        #expect(try ViewerSpatialAdapter.mapping(b, role: .viewer, epoch: 1, focus: nil).snapshot.nodes.isEmpty)
    }

    @Test("Disconnected groups are placed apart; nothing joins them")
    func disconnected() throws {
        let nodes = ["a", "b", "c", "x", "y"].map { Self.node($0) }
        let (s, scene) = try Self.check(nodes, [Self.link("ab", "a", "b"), Self.link("bc", "b", "c"), Self.link("xy", "x", "y")])
        #expect(s.links.count == 3)
        // The two components do not overlap on the home plane.
        let left = ["a", "b", "c"].compactMap { scene.centres[SpatialID(caseID: "gq", originType: "t", recordID: $0)]?.x }
        let right = ["x", "y"].compactMap { scene.centres[SpatialID(caseID: "gq", originType: "t", recordID: $0)]?.x }
        #expect((left.max() ?? 0) < (right.min() ?? 0) || (right.max() ?? 0) < (left.min() ?? 0))
    }

    @Test("Parallel links stay separate (stable signed lanes), both directions; each its own pick")
    func parallel() throws {
        let links = [Self.link("p1", "a", "b"), Self.link("p2", "a", "b"), Self.link("p3", "b", "a")]
        let (s, scene) = try Self.check([Self.node("a"), Self.node("b")], links)
        let mids = s.links.compactMap { scene.curves[$0.id]?.midpoint }
        #expect(mids.count == 3)
        for i in 0..<mids.count { for k in (i + 1)..<mids.count { #expect(simd_distance(mids[i], mids[k]) > 1, "parallel links drawn apart") } }
        // Stable lanes: the same links in another order get the same bends (the reversed link's sign follows its direction).
        #expect(SpatialLayout.parallelBends(s.links) == SpatialLayout.parallelBends(s.links.reversed()))
    }

    @Test("Cycles, self-links and coincident endpoints: finite curves, no crash, separated glyphs")
    func cyclesSelfLinksCoincident() throws {
        try Self.check(["a", "b", "c"].map { Self.node($0) }, [Self.link("ab", "a", "b"), Self.link("bc", "b", "c"), Self.link("ca", "c", "a")])
        let (selfLinked, scene) = try Self.check([Self.node("a")], [Self.link("aa", "a", "a")])
        let loop = try #require(scene.curves[selfLinked.links[0].id])
        #expect(simd_distance(loop.point(at: 0.5), scene.centres[selfLinked.nodes[0].id] ?? .zero) > 10, "a self-link is a visible loop")
        // Two records at the same 2D point: the collision pass separates them, the link between them is still finite.
        let placed = SpatialLayout.separate([SpatialID("p"): .zero, SpatialID("q"): .zero], radii: [SpatialID("p"): 34, SpatialID("q"): 34])
        #expect(simd_distance(placed[SpatialID("p")] ?? .zero, placed[SpatialID("q")] ?? .zero) >= 68)
        let a = Self.node("a", u: 10, v: 10), b = Self.node("b", u: 10, v: 10)
        let snap = try SpatialSnapshot(scope: Self.scope, nodes: [a, b], links: [Self.link("ab", "a", "b")])
        let coincident = SpatialScene.build(snap, compact: true, spread: 0, generation: 1)
        let c = try #require(coincident.curves[snap.links[0].id])
        #expect(c.point(at: 0.5).x.isFinite && c.arrow.direction.x.isFinite)
    }

    @Test("Long names, unknown kinds and collapsed groups: no crash; identity never comes from a title")
    func longNamesUnknownKindsGroups() throws {
        let long = String(repeating: "Ledger extract with a very long name ", count: 40)
        let (s, _) = try Self.check([Self.node("a", title: long), Self.node("b", kind: .unknown, title: long), Self.node("g", kind: .unknown, title: "Group (12)")],
                                    [Self.link("ab", "a", "b")])
        #expect(s.node(SpatialID(caseID: "gq", originType: "t", recordID: "a"))?.title == long, "the name is kept whole; labels clip it on screen")
        // Same titles, different records: two items, never merged.
        let (twins, _) = try Self.check([Self.node("t1", title: "Same"), Self.node("t2", title: "Same")], [])
        #expect(twins.nodes.count == 2)
        // Duplicate IDs and dangling ends are refused, never drawn.
        #expect(throws: SpatialSnapshotError.self) { try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a"), Self.node("a")], links: []) }
        #expect(throws: SpatialSnapshotError.self) { try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a")], links: [Self.link("ax", "a", "x")]) }
        // Unknown kinds get the neutral solid, as on the phone for an unsupported record type.
        let b = ViewerSpatialAdapterTests.board(nodes: [BoardMapNode(id: UUID(), kind: .flag, label: long)], edges: [])
        let m = try ViewerSpatialAdapter.mapping(b, role: .viewer, epoch: 1, focus: nil)
        #expect(m.snapshot.nodes.first?.kind == .unknown && m.snapshot.nodes.first?.title == long)
    }
}
#endif
