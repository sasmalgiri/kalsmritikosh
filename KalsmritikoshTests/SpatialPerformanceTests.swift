//
//  SpatialPerformanceTests.swift
//  KalsmritikoshTests
//
//  3D kit (owner instructions 2026-12-15) §7 stage 7, "Performance" — measured on this Mac, offscreen, with the real
//  renderer (the app's default Metal library), the real scene build and the real label layout, for the 9/11 fixture and
//  synthetic graphs of 100/200, 500/1,000 and 2,000/4,000 records/connections:
//    • first usable frame: from the snapshot being available to the first frame drawn with its labels laid out (scene
//      build + upload + frame + labels);
//    • orbit frame time while moving (p50 / p95): each frame = the label layout for the new camera (CPU) + the encoded
//      frame until the GPU finished (renderFrame: kept targets, no read-back) — taken in sequence, so an upper bound of
//      what a pipelined on-screen frame costs; the overlay's text drawing is sampled separately (ImageRenderer);
//    • selection latency: a pick patch at a record + resolution in the scene + the next frame with the selection's labels;
//    • memory: the process footprint and the Metal allocation before and after;
//    • 20 enter/exit cycles (a renderer and scene made and dropped) without growth.
//  Budgets (§7 proposed goals) for the 100/200 view: p95 ≤ 33 ms, first usable frame ≤ 1 s, selection ≤ 100 ms. Larger
//  graphs: the shell shows a focused subset when the whole graph is over SpatialMapBudget (explicit counts, Show more,
//  List) — measured here too. Budgets are asserted on a physical GPU only; a paravirtual GPU (hosted CI) records the
//  numbers without judging them. Each result is printed as "SPATIAL-PERF {json}" for docs/3d/PERFORMANCE.md.
//  Synthetic graphs only.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Darwin
import Foundation
import Metal
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("3D map performance on this Mac (offscreen, synthetic graphs)", .serialized)
struct SpatialPerformanceTests {

    static let viewport = SpatialViewport(width: 1036, height: 615)
    static let scope = ScopeToken(caseID: "perf", revision: "r1", permissionEpoch: 1, filterGeneration: 1)

    // MARK: Synthetic graphs

    static let kinds: [SpatialKind] = [.document, .person, .organisation, .event, .debit, .credit, .account, .evidencePart, .question, .location]

    static func id(_ i: Int) -> SpatialID { SpatialID(caseID: "perf", originType: "record", recordID: "r\(i)") }

    /// `n` records and `m` connections: a spanning chain plus deterministic cross links (no self-links, no duplicates),
    /// placed as the phone places a board (radial from the first record, separation pass, depth lanes per source family).
    /// `typed`: the host's typed hints of the high-detail path (INR debits, statement pages, every third credit a supported
    /// reversal) so the studio models are drawn where the rules allow.
    static func graph(_ n: Int, _ m: Int, typed: Bool = false) throws -> (SpatialSnapshot, placeSeconds: Double) {
        // Built in typed steps: the one-expression closure timed out the type checker on hosted CI (run 49828082009).
        func node(_ i: Int) -> SpatialNode {
            let state: SpatialNodeState = i % 23 == 0 ? .missing : .established
            let origin = OriginKey(type: "record", recordID: "r\(i)")
            let radius: Double = 30 + Double(i % 5) * 2
            let kind = kinds[i % kinds.count]
            var detail: SpatialNodeDetail?
            if typed && kind == .evidencePart { detail = .statementPage }
            if typed && kind == .credit && i % 3 == 0 { detail = .supportedReversal }
            let currency: String? = typed && (kind == .debit || kind == .credit) ? "INR" : nil
            return SpatialNode(id: id(i), kind: kind, title: "Record \(i)", subtitle: "Source \(i % 17)",
                               state: state, origins: [origin], placement: SpatialPlacement(u: 0, v: 0, depth: 0),
                               radius: radius, sourceGroup: "family\(i % 12)", currency: currency, detail: detail)
        }
        let nodes: [SpatialNode] = (0..<n).map(node)
        var pairs = Set<[Int]>(), links: [SpatialLink] = []
        func add(_ a: Int, _ b: Int) {
            guard a != b, links.count < m, pairs.insert([a, b]).inserted else { return }
            let k = links.count
            let state: SpatialLinkState = k % 19 == 0 ? .unresolved : .established
            let linkID = SpatialID(caseID: "perf", originType: "link", recordID: "l\(k)")
            let basis = OriginKey(type: "citation", recordID: "c\(k)")
            links.append(SpatialLink(id: linkID, from: id(a), to: id(b), relation: "Records", directed: true, state: state, basis: [basis]))
        }
        for i in 1..<max(n, 1) { add((i - 1) / 2, i) }
        // Cross links: each round joins every record to the one `d` places on (d = 2, 3, …), so pairs never repeat.
        var k = 0
        while links.count < m && k < n * n { let a = k % n; add(a, (a + 2 + k / n) % n); k += 1 }
        let t0 = Self.clock()
        let placed = ViewerSpatialAdapter.place(nodes, links: links, focus: nodes.first?.id)
        let place = Self.clock() - t0
        return (try SpatialSnapshot(scope: scope, nodes: placed, links: links), place)
    }

    // MARK: Measuring

    static func clock() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    static func percentile(_ v: [Double], _ p: Double) -> Double {
        guard !v.isEmpty else { return .nan }
        let s = v.sorted()
        return s[min(s.count - 1, Int((Double(s.count - 1) * p).rounded()))]
    }

    /// The production label layout with an approximate text width (the overlay measures with the real font).
    static func labels(_ scene: SpatialScene, _ camera: OrbitCamera, selected: SpatialID?) -> Int {
        SpatialLabelLayout.layout(scene: scene, camera: camera, viewport: viewport, selected: selected, showAll: true) { text, title in
            Double(text.count) * (title ? 7.6 : 6.2)
        }.count
    }

    static func renderer() throws -> SpatialRenderer {
        switch SpatialRenderer.make() {
        case .success(let r): return r
        case .failure(let f): throw f
        }
    }

    /// A physical GPU (budgets judged) or a paravirtual one (hosted CI: recorded only).
    static func physicalGPU(_ r: SpatialRenderer) -> Bool { !r.device.name.localizedCaseInsensitiveContains("paravirtual") }

    struct Result: Codable {
        var graph: String; var gpu: String; var shownNodes: Int; var shownLinks: Int
        var placeMs: Double; var firstFrameMs: Double; var frames: Int; var orbitSeconds: Double
        var frameP50Ms: Double; var frameP95Ms: Double; var gpuP95Ms: Double; var labelsP95Ms: Double
        var overlayDrawP95Ms: Double; var selectionMs: Double; var footprintDeltaMB: Double; var metalMB: Double
        var path = "baseline"; var studioItems = 0; var studioTrianglesP95 = 0; var studioDraws = 0
    }

    /// Measure one snapshot as the shell would show it (after SpatialMapBudget's focused subset when over budget).
    static func measure(_ name: String, _ full: SpatialSnapshot, placeSeconds: Double, orbitSeconds: Double,
                        studio: SpatialStudioLibrary? = nil) throws -> Result {
        let r = try renderer()
        let snap = SpatialMapBudget.shown(full, focus: full.nodes.first?.id, limit: SpatialMapBudget.initialLimit).snapshot
        let mem0 = footprintMB()
        // First usable frame: scene build + upload + one frame + its labels.
        let t0 = clock()
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1, studio: studio)
        _ = try #require(r.renderFrame(scene: scene, camera: .home, viewport: viewport))
        _ = labels(scene, .home, selected: nil)
        let first = (clock() - t0) * 1000
        var studioTriangles: [Double] = []
        r.moving = true
        // Orbit: one camera step per frame (the §5 drag rate), labels re-laid out each frame.
        var frame: [Double] = [], gpu: [Double] = [], lab: [Double] = []
        var cam = OrbitCamera.home
        let end = clock() + orbitSeconds
        while clock() < end || frame.count < 30 {
            cam.yaw += 0.02
            let a = clock()
            _ = labels(scene, cam, selected: nil)
            let b = clock()
            let g = try #require(r.renderFrame(scene: scene, camera: cam, viewport: viewport))
            let c = clock()
            frame.append((c - a) * 1000); lab.append((b - a) * 1000); gpu.append(g)
            studioTriangles.append(Double(r.lastStudioTriangles))
        }
        r.moving = false
        // The overlay's text drawing (SwiftUI Canvas through ImageRenderer, 2×): a sample of frames.
        var overlay: [Double] = []
        for k in 0..<12 {
            var oc = OrbitCamera.home; oc.yaw = Double(k) * 0.5
            let view = SpatialOverlay(scene: scene, camera: oc, selected: nil, showLabels: true).frame(width: viewport.width, height: viewport.height)
            let ir = ImageRenderer(content: view); ir.scale = 2
            let a = clock(); _ = ir.cgImage; overlay.append((clock() - a) * 1000)
        }
        // Selection: pick at a record's projected centre, resolve in this scene, then the next frame with its labels.
        // The record drawn nearest the middle of the view (a glyph in front, inside the viewport).
        let mid = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        let onScreen = snap.nodes.compactMap { n in scene.centres[n.id].flatMap { OrbitCamera.home.project($0, in: viewport) } }
        let centre = try #require(onScreen.min { hypot($0.x - mid.x, $0.y - mid.y) < hypot($1.x - mid.x, $1.y - mid.y) })
        let s0 = clock()
        let patch = try #require(r.pickPatch(scene: scene, camera: .home, viewport: viewport, at: CGPoint(x: centre.x, y: centre.y)))
        let outcome = SpatialPicking.resolve(patch, sceneGeneration: scene.generation, sceneIdentity: scene.identity) { scene.id(forPick: $0) }
        _ = try #require(r.renderFrame(scene: scene, camera: .home, viewport: viewport))
        var chosen: SpatialID?
        switch outcome {
        case .hit(let id): chosen = id
        case .choose(let ids): chosen = ids.first
        case .nothing: chosen = nil
        }
        _ = labels(scene, .home, selected: chosen)
        let selection = (clock() - s0) * 1000
        #expect(chosen != nil, "\(name): a tap on a record's centre selects something")
        let result = Result(graph: name, gpu: r.device.name, shownNodes: snap.nodes.count, shownLinks: snap.links.count,
                            placeMs: placeSeconds * 1000, firstFrameMs: first, frames: frame.count, orbitSeconds: orbitSeconds,
                            frameP50Ms: percentile(frame, 0.5), frameP95Ms: percentile(frame, 0.95), gpuP95Ms: percentile(gpu, 0.95),
                            labelsP95Ms: percentile(lab, 0.95), overlayDrawP95Ms: percentile(overlay, 0.95), selectionMs: selection,
                            footprintDeltaMB: footprintMB() - mem0, metalMB: Double(r.device.currentAllocatedSize) / 1_048_576,
                            path: studio == nil ? "baseline" : "enhanced", studioItems: scene.studio.count,
                            studioTrianglesP95: Int(percentile(studioTriangles, 0.95)), studioDraws: r.lastStudioDraws)
        if let json = try? JSONEncoder().encode(result), let line = String(data: json, encoding: .utf8) { print("SPATIAL-PERF \(line)") }
        return result
    }

    static func judge(_ x: Result, physical: Bool) {
        guard physical else { return }
        #expect(x.frameP95Ms <= 33, "\(x.graph): p95 frame \(x.frameP95Ms) ms")
        #expect(x.overlayDrawP95Ms <= 33, "\(x.graph): overlay draw p95 \(x.overlayDrawP95Ms) ms")
        #expect(x.firstFrameMs <= 1000, "\(x.graph): first usable frame \(x.firstFrameMs) ms")
        #expect(x.selectionMs <= 100, "\(x.graph): selection \(x.selectionMs) ms")
    }

    // MARK: Tests

    @Test("9/11 fixture and 100/200: within the budgets (30 s of orbit on 100/200)")
    func smallGraphs() throws {
        let physical = Self.physicalGPU(try Self.renderer())
        let fixture = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false, state: .missing)
        #expect(fixture.nodes.count == 9 && fixture.links.count == 11)
        Self.judge(try Self.measure("9/11", fixture, placeSeconds: 0, orbitSeconds: 3), physical: physical)
        let (g, place) = try Self.graph(100, 200)
        #expect(g.nodes.count == 100 && g.links.count == 200)
        let x = try Self.measure("100/200", g, placeSeconds: place, orbitSeconds: physical ? 30 : 2)
        #expect(x.shownNodes == 100 && x.shownLinks == 200, "100/200 is shown whole")
        Self.judge(x, physical: physical)
    }

    @Test("500/1,000 and 2,000/4,000: the shown subset stays within the budgets; counts are explicit")
    func largeGraphs() throws {
        let physical = Self.physicalGPU(try Self.renderer())
        for (n, m) in [(500, 1_000), (2_000, 4_000)] {
            let (g, place) = try Self.graph(n, m)
            #expect(g.nodes.count == n && g.links.count == m)
            let x = try Self.measure("\(n)/\(m)", g, placeSeconds: place, orbitSeconds: 3)
            let budget = SpatialMapBudget.shown(g, focus: g.nodes.first?.id, limit: SpatialMapBudget.initialLimit)
            #expect(budget.totalNodes == n && budget.totalLinks == m && budget.isPartial == (n > SpatialMapBudget.initialLimit))
            #expect(x.shownNodes == budget.snapshot.nodes.count && x.shownLinks == budget.snapshot.links.count)
            Self.judge(x, physical: physical)
        }
    }

    @Test("High-detail path (switch on): 9/11 typed, 100/200 and 500/1,000 within the same budgets; triangles within the budget")
    func enhancedPath() throws {
        let physical = Self.physicalGPU(try Self.renderer())
        let lib = try #require(SpatialStudioLibrary.bundled())
        let fixture = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: false, state: .received, typed: true)
        let f = try Self.measure("9/11 enhanced", fixture, placeSeconds: 0, orbitSeconds: 3, studio: lib)
        #expect(f.studioItems >= 7)
        Self.judge(f, physical: physical)
        for (n, m, seconds) in [(100, 200, physical ? 30.0 : 2.0), (500, 1_000, 3.0)] {
            let (g, place) = try Self.graph(n, m, typed: true)
            let x = try Self.measure("\(n)/\(m) enhanced", g, placeSeconds: place, orbitSeconds: seconds, studio: lib)
            #expect(x.studioItems > 0 && x.studioTrianglesP95 <= 600_000, "\(x.graph): \(x.studioTrianglesP95) studio triangles")
            Self.judge(x, physical: physical)
        }
    }

    @Test("The collision pass with its grid gives exactly the every-pair result (crowded, coincident and spread positions)")
    func separationUnchanged() {
        var rng = SystemRandomNumberGenerator()
        for (n, spreadOut) in [(60, 40.0), (300, 400.0), (400, 4_000.0)] {
            var positions: [SpatialID: SIMD2<Double>] = [:], radii: [SpatialID: Double] = [:]
            for i in 0..<n {
                let coincident = i % 9 == 0
                positions[Self.id(i)] = coincident ? SIMD2(0, 0) : SIMD2(Double.random(in: -spreadOut...spreadOut, using: &rng),
                                                                        Double.random(in: -spreadOut...spreadOut, using: &rng))
                radii[Self.id(i)] = 26 + Double(i % 7) * 3
            }
            let fast = SpatialLayout.separate(positions, radii: radii)
            let every = SpatialLayout.separatePairwise(positions, radii: radii)
            #expect(fast == every, "n=\(n), spread \(spreadOut): grid and pairwise passes differ")
        }
    }

    @Test("20 enter/exit cycles of 100/200: renderer and scene made and dropped, no growth")
    func enterExitCycles() throws {
        let (g, _) = try Self.graph(100, 200)
        var marks: [Double] = [], metal: [Double] = []
        let device = try #require(MTLCreateSystemDefaultDevice())
        for k in 0..<20 {
            weak var gone: SpatialRenderer?
            try autoreleasepool {
                let r = try #require(try? SpatialRenderer.make(device: device).get())
                gone = r
                let scene = SpatialScene.build(g, compact: false, spread: 1, generation: k + 1)
                _ = try #require(r.renderFrame(scene: scene, camera: .home, viewport: Self.viewport))
            }
            #expect(gone == nil, "cycle \(k): the renderer is released on exit")
            marks.append(Self.footprintMB())
            metal.append(Double(device.currentAllocatedSize) / 1_048_576)
        }
        let growth = (marks.last ?? 0) - marks[4], metalGrowth = (metal.last ?? 0) - metal[4]
        print("SPATIAL-PERF {\"graph\":\"enter-exit 100/200\",\"cycles\":20,\"footprintGrowthMBAfterWarmup\":\(growth),\"metalGrowthMBAfterWarmup\":\(metalGrowth),\"footprint\":\(marks),\"metal\":\(metal)}")
        #expect(metalGrowth < 16, "Metal allocations grew \(metalGrowth) MB over 15 cycles after warm-up")
        #expect(growth < 64, "footprint grew \(growth) MB over 15 cycles after warm-up")
    }
}

#endif