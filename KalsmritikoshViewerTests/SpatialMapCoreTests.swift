//
//  SpatialMapCoreTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §3, §4.3, §4.4, §5 — the shared core, tested before any renderer: the snapshot
//  contract (stable scoped IDs, duplicates and dangling endpoints refused, traces), the normative camera (projection,
//  Metal clip matrix, gestures, travel), curves (trim, lift, dashes, loops, fallback axis) and deterministic layout.
//  Then the native capture: each of the 15 reference poses' INPUTS run through the production projection and curve code
//  at 1036×615, 810×444 and 380×410; the capture is attached as native-capture.json (for `python3 check_reference.py
//  native-capture.json`) and compared here with the same tolerances (2 pt nodes, 3 pt curve midpoints), so the check
//  repeats on every test run.
//

import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map core: snapshot, camera, curves, layout, native capture")
struct SpatialMapCoreTests {

    static let scope = ScopeToken(caseID: "c", revision: "r1", permissionEpoch: 1, filterGeneration: 1)

    static func node(_ id: String, u: Double = 0, v: Double = 0, group: String? = nil, parent: String? = nil) -> SpatialNode {
        SpatialNode(id: SpatialID(id), kind: .document, title: id, subtitle: "", state: .established, origins: [],
                    placement: SpatialPlacement(u: u, v: v, depth: 0), radius: 30, sourceGroup: group,
                    parent: parent.map(SpatialID.init))
    }

    static func link(_ id: String, _ a: String, _ b: String, bend: Double? = nil) -> SpatialLink {
        SpatialLink(id: SpatialID(id), from: SpatialID(a), to: SpatialID(b), relation: "r", directed: true,
                    state: .established, basis: [], bend: bend)
    }

    // MARK: Snapshot

    @Test("Snapshot refuses duplicate IDs, dangling endpoints and a selection it does not hold")
    func snapshotValidation() throws {
        #expect(throws: SpatialSnapshotError.duplicateID(SpatialID("a"))) {
            try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a"), Self.node("a")], links: [])
        }
        #expect(throws: SpatialSnapshotError.duplicateID(SpatialID("a"))) {
            try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a"), Self.node("b")], links: [Self.link("a", "a", "b")])
        }
        #expect(throws: SpatialSnapshotError.danglingEndpoint(link: SpatialID("e"), endpoint: SpatialID("z"))) {
            try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a")], links: [Self.link("e", "a", "z")])
        }
        #expect(throws: SpatialSnapshotError.unknownSelection(SpatialID("q"))) {
            try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a")], links: [], selected: SpatialID("q"))
        }
    }

    @Test("The same records in any order make the same snapshot; compound IDs cannot collide")
    func snapshotStableAndIDsScoped() throws {
        let ns = [Self.node("b"), Self.node("a"), Self.node("c")]
        let ls = [Self.link("e2", "b", "c"), Self.link("e1", "a", "b")]
        let one = try SpatialSnapshot(scope: Self.scope, nodes: ns, links: ls)
        let two = try SpatialSnapshot(scope: Self.scope, nodes: ns.reversed(), links: ls.reversed())
        #expect(one == two)
        #expect(one.nodes.map(\.id.rawValue) == ["a", "b", "c"])
        let x = SpatialID(caseID: "case", originType: "a/b", recordID: "c")
        let y = SpatialID(caseID: "case", originType: "a", recordID: "b/c")
        #expect(x != y)
        #expect(SpatialID(caseID: "1", originType: "link", recordID: "7", sub: "assertion-2")
                != SpatialID(caseID: "1", originType: "link", recordID: "7", sub: "assertion-3"))
    }

    @Test("Two distinct assertions between the same two nodes stay two links")
    func parallelAssertionsStayDistinct() throws {
        let s = try SpatialSnapshot(scope: Self.scope, nodes: [Self.node("a"), Self.node("b")],
                                    links: [Self.link("e1", "a", "b"), Self.link("e2", "a", "b"), Self.link("e3", "b", "a")])
        #expect(s.links.count == 3)
        let bends = SpatialLayout.parallelBends(s.links)
        // A reversed link's side axis is reversed too, so its physical lane is bend × −1: all three lanes differ.
        let physical = s.links.map { (bends[$0.id] ?? 0) * ($0.from < $0.to ? 1 : -1) }
        #expect(Set(physical).count == 3)
        #expect(bends == SpatialLayout.parallelBends(s.links.reversed()))
        #expect(SpatialLayout.parallelBends([Self.link("solo", "a", "b")])[SpatialID("solo")] == 0)
    }

    @Test("The fixture's six-item trace keeps only edges whose two endpoints remain")
    func traceRestriction() throws {
        let file = try SpatialFixture.load()
        let s = try SpatialFixture.snapshot(file, compact: false)
        #expect(s.nodes.count == 9 && s.links.count == 11)
        let trace = s.restricted(to: Set(file.traceIDs.map(SpatialFixture.id)))
        #expect(trace.nodes.count == 6)
        let kept = Set(trace.links.map(\.id))
        let expected = Set(file.links.filter { file.traceIDs.contains($0.from) && file.traceIDs.contains($0.to) }.map { SpatialFixture.id($0.id) })
        #expect(kept == expected)
        #expect(kept == Set(["e1", "e3", "e5", "e9", "e10"].map(SpatialFixture.id)))
        #expect(trace.selected == SpatialFixture.id("b"))
        #expect(s.restricted(to: [SpatialFixture.id("acct")]).selected == nil)
    }

    // MARK: Camera

    @Test("Home: the target projects to the centre (17 points higher when compact); behind the near plane is not projected")
    func cameraHome() {
        let mac = SpatialViewport(width: 1036, height: 615), phone = SpatialViewport(width: 380, height: 410)
        let c = OrbitCamera.home
        let m = c.project(.zero, in: mac)
        #expect(abs((m?.x ?? 0) - 518) < 1e-9 && abs((m?.y ?? 0) - 307.5) < 1e-9)
        let p = c.project(.zero, in: phone)
        #expect(abs((p?.y ?? 0) - (205 - 17)) < 1e-9)
        #expect(phone.isCompact && !mac.isCompact && phone.meshScale == 0.78)
        #expect(c.project(c.eye(mac) + c.back * 10, in: mac) == nil)
        #expect(c.project(.zero, in: SpatialViewport(width: 0, height: 400)) == nil)
    }

    @Test("The Metal clip matrix lands every point where the overlay projection does")
    func clipMatrixMatchesProjection() {
        let cams = [OrbitCamera.home,
                    OrbitCamera(yaw: 1.9, tilt: -0.4, distance: 700, target: SIMD3(40, -20, 15), spread: 1.4),
                    OrbitCamera(yaw: -3.0, tilt: 1.2, distance: 1500, target: .zero, spread: 0)]
        let vps = [SpatialViewport(width: 1036, height: 615), SpatialViewport(width: 380, height: 410)]
        let points: [SIMD3<Double>] = [SIMD3(0, 0, 0), SIMD3(-300, 120, 80), SIMD3(250, -90, -200), SIMD3(10, 300, 40)]
        for c in cams {
            for vp in vps {
                let m = c.clipMatrix(vp)
                for p in points {
                    guard let s = c.project(p, in: vp) else { continue }
                    let clip = m * SIMD4<Float>(Float(p.x), Float(p.y), Float(p.z), 1)
                    let ndc = SIMD3<Double>(Double(clip.x / clip.w), Double(clip.y / clip.w), Double(clip.z / clip.w))
                    let sx = (ndc.x + 1) * vp.width / 2, sy = (1 - ndc.y) * vp.height / 2
                    #expect(abs(sx - s.x) < 0.05 && abs(sy - s.y) < 0.05, "\(c) \(vp) \(p)")
                    #expect(abs(Double(clip.w) - s.depth) < 0.01)
                    #expect(ndc.z > 0 && ndc.z < 1)
                }
            }
        }
    }

    @Test("Gestures: drag, keys, pan, pinch, wheel and buttons follow §5 and clamp")
    func gestures() {
        var c = OrbitCamera.home
        c.orbit(dx: 100, dy: 50)
        #expect(abs(c.yaw - (-0.7)) < 1e-12 && abs(c.tilt - 0.66) < 1e-12)
        c.orbit(dx: 0, dy: 10_000)
        #expect(c.tilt == 1.36)
        c.step(yawSteps: 1, tiltSteps: -20)
        #expect(abs(c.yaw - (-0.23)) < 1e-12 && c.tilt == -1.36)
        var z = OrbitCamera.home
        z.zoomButton(closer: true); #expect(abs(z.distance - 810) < 1e-9)
        z.zoomButton(closer: false); #expect(abs(z.distance - 1004.4) < 1e-9)
        z.wheel(delta: 1_000); #expect(abs(z.distance - min(2120, 1004.4 * exp(0.0016 * 130))) < 1e-9)
        z.pinch(scale: 100); #expect(z.distance == 340)
        z.pinch(scale: 0.001); #expect(z.distance == 2120)
        var p = OrbitCamera.home
        let vp = SpatialViewport(width: 1036, height: 615)
        p.pan(dx: -10, dy: 0, in: vp)
        #expect(abs(p.target.x - 10 * 1000 / p.focal(vp)) < 1e-9)
        p.pan(dx: -1e6, dy: 3e5, in: vp)
        #expect(abs(simd_length(p.target) - 590) < 1e-6)
    }

    @Test("Travel: smoothstep over the shortest yaw arc; Home keeps whole turns and restores 100 % depth")
    func travel() {
        let a = OrbitCamera(yaw: 3.0, tilt: 0.2, distance: 800, target: .zero, spread: 0.5)
        var b = OrbitCamera.home; b.yaw = -3.0
        #expect(OrbitCamera.travel(from: a, to: b, fraction: 0) == a)
        let end = OrbitCamera.travel(from: a, to: b, fraction: 1)
        #expect(abs(end.yaw - (3.0 + (2 * .pi - 6.0))) < 1e-9)   // across ±π, not back through 0
        let half = OrbitCamera.travel(from: a, to: b, fraction: 0.5)
        #expect(abs(half.distance - 900) < 1e-9)
        let turned = OrbitCamera(yaw: 4 * .pi + 0.3, tilt: 1, distance: 500, target: SIMD3(1, 2, 3), spread: 1.6).homed()
        #expect(abs(turned.yaw - 4 * .pi) < 1e-9 && turned.tilt == 0.36 && turned.distance == 1000 && turned.spread == 1)
    }

    // MARK: Curves

    @Test("A curve is trimmed to clear both glyphs, lifted toward the viewer, and its midpoint is the sub-curve's middle")
    func curveTrim() {
        let a = SIMD3<Double>(-200, 0, 0), b = SIMD3<Double>(200, 50, 30)
        let c = SpatialCurve.make(from: a, to: b, bend: 24, lift: 18, spread: 1, fromMargin: 38, toMargin: 34)
        #expect(simd_distance(c.start, a) >= 38 && simd_distance(c.end, b) >= 34)
        #expect(simd_distance(c.start, a) < 38 + 10 && simd_distance(c.end, b) < 34 + 10)
        #expect(simd_dot(c.midpoint - (a + b) / 2, SpatialFrame.basis) > 0)
        let side = SpatialCurve.sideAxis(from: a, to: b)
        #expect(abs(simd_length(side) - 1) < 1e-12 && abs(simd_dot(side, SpatialFrame.basis)) < 1e-12)
        // Trimming stops at 0.35 / 0.65 even when the glyphs overlap.
        let tight = SpatialCurve.make(from: .zero, to: SIMD3(10, 0, 0), bend: 0, lift: 0, spread: 1, fromMargin: 500, toMargin: 500)
        #expect(tight.start.x.isFinite && tight.end.x.isFinite && tight.start.x < tight.end.x)
    }

    @Test("Self-links are loops, a link along the depth axis gets a fallback side, dashes and frames are well formed")
    func curveEdgeCases() {
        let loop = SpatialCurve.make(from: SIMD3(5, 5, 5), to: SIMD3(5, 5, 5), bend: 0, lift: 18, spread: 1, fromMargin: 30, toMargin: 30)
        #expect(simd_distance(loop.start, loop.end) > 1 && loop.midpoint.x.isFinite)
        let along = SpatialCurve.make(from: .zero, to: SpatialFrame.basis * 300, bend: 20, lift: 18, spread: 1, fromMargin: 30, toMargin: 30)
        #expect([along.start, along.control, along.end].allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        #expect(SpatialCurve.dashes.count == 18)
        #expect(SpatialCurve.dashes.allSatisfy { abs(($0.upperBound - $0.lowerBound) - 0.52 / 18) < 1e-12 })
        let frames = along.frames()
        #expect(frames.count == 33)
        #expect(frames.allSatisfy { abs(simd_dot($0.t, $0.n)) < 1e-9 && abs(simd_length($0.n) - 1) < 1e-9 })
    }

    // MARK: Layout

    @Test("Reference tuples become exactly the fixture's world positions (the checker's own formula)")
    func referenceWorld() throws {
        let file = try SpatialFixture.load()
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: SpatialFixture.jsonURL)) as? [String: Any]
        let poses = raw?["poses"] as? [[String: Any]] ?? []
        #expect(poses.count == 15)
        for pose in poses {
            let width = pose["width"] as? Double ?? 0, spread = pose["spread"] as? Double ?? 0
            let xyz = pose["nodeXYZ"] as? [String: [Double]] ?? [:]
            for n in file.nodes {
                let t = width < 620 ? n.phone : n.desk
                let w = SpatialLayout.world(SpatialLayout.reference(x: t[0], y: t[1], depth: t[2], compact: width < 620), spread: spread)
                let e = xyz[n.id] ?? []
                #expect(e.count == 3 && simd_distance(w, SIMD3(e[0], e[1], e[2])) < 1e-4, "\(n.id)")
            }
        }
    }

    @Test("Live placement is deterministic: radial hops, components apart, depth lanes within ±0.24, no overlaps")
    func liveLayout() {
        let ids = (0..<9).map { SpatialID("n\($0)") }
        let links: [(SpatialID, SpatialID)] = [(ids[0], ids[1]), (ids[0], ids[2]), (ids[2], ids[3]), (ids[5], ids[6]), (ids[7], ids[7])]
        let one = SpatialLayout.radial(nodes: ids, links: links, focus: ids[2])
        let two = SpatialLayout.radial(nodes: ids.reversed(), links: links.reversed(), focus: ids[2])
        #expect(one == two && one.count == 9)
        #expect(one.values.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        let nodes = [Self.node("set", group: "B-01"), Self.node("p1", group: "B-01", parent: "set"), Self.node("q"),
                     Self.node("m", group: "mail"), Self.node("page", parent: "set")]
        let lanes = SpatialLayout.depthLanes(nodes)
        #expect(lanes.values.allSatisfy { abs($0) <= 0.24 + 1e-12 })
        #expect(lanes[SpatialID("page")] == lanes[SpatialID("set")] && lanes[SpatialID("q")] == 0)
        #expect(lanes[SpatialID("set")] != lanes[SpatialID("m")])
        var stacked: [SpatialID: SIMD2<Double>] = [:]
        for id in ids { stacked[id] = SIMD2(0, 0) }
        let radii = Dictionary(uniqueKeysWithValues: ids.map { ($0, 30.0) })
        let apart = SpatialLayout.separate(stacked, radii: radii)
        #expect(apart == SpatialLayout.separate(stacked, radii: radii))
        for (i, a) in ids.enumerated() { for b in ids[(i + 1)...] {
            #expect(simd_distance(apart[a] ?? .zero, apart[b] ?? .zero) >= 60 - 1e-9)
        } }
        let planar = SpatialLayout.fromPlanar([ids[0]: SIMD2(100, 100), ids[1]: SIMD2(2100, 900)])
        #expect(planar.values.allSatisfy { abs($0.x) <= 430 + 1e-9 && abs($0.y) <= 231 + 1e-9 })
        #expect((planar[ids[1]]?.y ?? 0) < (planar[ids[0]]?.y ?? 0))   // screen y down → plane v up
        #expect(SpatialLayout.fromPlanar([ids[0]: SIMD2(7, 7)])[ids[0]] == SIMD2(0, 0))
    }

    // MARK: Native capture (§7 "Run the comparison")

    static let tolerance = (node: 2.0, curve: 3.0)
    static let viewports: [String: (Double, Double)] = ["mac": (1036, 615), "ipad": (810, 444), "iphone": (380, 410)]

    @Test("Native capture: 15 poses at 1036×615, 810×444 and 380×410 match the reference within 2 pt / 3 pt")
    func nativeCapture() throws {
        let file = try SpatialFixture.load()
        #expect(file.poses.count == 15 && Set(file.poses.map(\.id)).count == 15)
        for p in file.poses {
            let size = Self.viewports[String(p.id.prefix { $0 != "-" })]
            #expect(size.map { $0.0 == p.width && $0.1 == p.height } == true, "\(p.id) viewport")
        }
        let data = try SpatialFixture.captureJSON(file)
        Attachment.record(data, named: "native-capture.json")
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("native-capture.json")
        try data.write(to: out)
        print("NATIVE-CAPTURE \(out.path)")
        // The sandboxed test host's folder is not readable from a shell: the capture also goes to the console on one line
        // (scripts/3d/native-capture-check.sh cuts it out and runs the kit's checker on it).
        let line = try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: data), options: [.sortedKeys])
        print("NATIVE-CAPTURE-JSON " + String(decoding: line, as: UTF8.self))
        let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let captured = (parsed?["poses"] as? [[String: Any]]) ?? []
        #expect(captured.count == 15)
        var worst = (node: 0.0, curve: 0.0)
        for pose in file.poses {
            let mine = captured.first { $0["id"] as? String == pose.id }
            let nodes = mine?["projectedXY"] as? [String: [Double]] ?? [:]
            let edges = mine?["edgeMidXY"] as? [String: [Double]] ?? [:]
            #expect(Set(nodes.keys) == Set(pose.projectedXY.keys) && Set(edges.keys) == Set(pose.edgeMidXY.keys), "\(pose.id) ids")
            for (k, e) in pose.projectedXY {
                let d = Self.distance(e, nodes[k])
                worst.node = max(worst.node, d)
                #expect(d <= Self.tolerance.node, "\(pose.id) \(k) node off by \(d)")
            }
            for (k, e) in pose.edgeMidXY {
                let d = Self.distance(e, edges[k])
                worst.curve = max(worst.curve, d)
                #expect(d <= Self.tolerance.curve, "\(pose.id) \(k) curve midpoint off by \(d)")
            }
        }
        print("NATIVE-CAPTURE worst node error \(worst.node) pt, worst curve-midpoint error \(worst.curve) pt")
    }

    static func distance(_ a: [Double], _ b: [Double]?) -> Double {
        guard let b, a.count == 2, b.count == 2, b.allSatisfy(\.isFinite) else { return .infinity }
        return hypot(a[0] - b[0], a[1] - b[1])
    }
}
