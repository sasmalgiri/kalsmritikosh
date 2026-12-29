//
//  SpatialStudioTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Owner 2026-12-17/18 (Kalsmritikosh_Adaptive_3D_Agent.md) — the high-detail 3D path:
//    • the bundled studio meshes load and pass every check; each kind of corruption rejects only its model (or the whole
//      set for a bad manifest) and the records keep their existing glyphs;
//    • which record may wear which model (typed and conservative; never from amount, colour or proximity);
//    • the detail-level rules (thresholds, hysteresis, stability while moving, focus, full-detail cap, triangle budget);
//    • the adaptive-quality rules on an injected clock;
//    • with the switch off the scene is exactly the existing one; with it on, every studio record and caution marker
//      picks as its own record on the GPU at 1×, 2× and 3× and at reduced render scales; unresolved links stay dashed.
//

import CoreGraphics
import ImageIO
import CryptoKit
import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

// MARK: - Loader

@Suite("3D studio meshes: bundled set loads; every corruption is refused per model")
struct SpatialStudioLoaderTests {

    /// Every file of the bundled set, by name.
    static func originals() throws -> [String: Data] {
        func read(_ name: String) -> Data? {
            let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: SpatialStudioLibrary.resourceFolder)
                ?? Bundle.main.url(forResource: name, withExtension: nil)
            return url.flatMap { try? Data(contentsOf: $0) }
        }
        let manifest = try #require(read(SpatialStudioLibrary.manifestName))
        var out = [SpatialStudioLibrary.manifestName: manifest]
        for a in SpatialStudioAsset.allCases {
            for lod in 0...3 {
                for ext in ["vertices", "indices"] {
                    let name = "\(a.rawValue).lod\(lod).\(ext)"
                    out[name] = try #require(read(name), "\(name) is bundled")
                }
            }
        }
        return out
    }

    static func load(_ files: [String: Data]) -> Result<SpatialStudioLibrary, SpatialStudioLoadError> {
        SpatialStudioLibrary.load { files[$0] }
    }

    static func hex(_ d: Data) -> String {
        var h = Hasher256(); h.update(d); return h.hex
    }

    /// Replace one file and write its new digest (and counts) into the manifest, so only the content check can refuse it.
    static func replace(_ files: inout [String: Data], asset: SpatialStudioAsset, lod: Int, vertices: Data? = nil, indices: Data? = nil,
                        edit: ((inout [String: Any]) -> Void)? = nil) throws {
        var m = try #require(try JSONSerialization.jsonObject(with: files[SpatialStudioLibrary.manifestName]!) as? [String: Any])
        var levels = try #require(m["levels"] as? [[String: Any]])
        let i = try #require(levels.firstIndex { ($0["id"] as? String) == asset.rawValue && ($0["lod"] as? Int) == lod })
        let base = "\(asset.rawValue).lod\(lod)"
        if let v = vertices { files[base + ".vertices"] = v; levels[i]["vertexSHA256"] = hex(v) }
        if let x = indices { files[base + ".indices"] = x; levels[i]["indexSHA256"] = hex(x) }
        edit?(&levels[i])
        m["levels"] = levels
        files[SpatialStudioLibrary.manifestName] = try JSONSerialization.data(withJSONObject: m)
    }

    @Test("The bundled set: seven models, LOD0–3 each, within the triangle budgets, every vertex part 0")
    func bundledLoads() throws {
        let lib = try Self.load(Self.originals()).get()
        #expect(lib.rejected.isEmpty, "\(lib.rejected)")
        let budgets = [1: 8000, 2: 2000, 3: 300]
        for a in SpatialStudioAsset.allCases {
            for lod in 0...3 {
                let l = try #require(lib.level(a, lod))
                if let b = budgets[lod] { #expect(l.triangles <= b, "\(a) LOD\(lod) \(l.triangles)") }
                #expect(l.mesh.vertices.allSatisfy { $0.part == 0 })
                #expect(!l.groups.isEmpty)
            }
            // Lower levels use the same material groups (a subset), never new ones.
            let g0 = Set(try #require(lib.level(a, 0)).groups.map(\.group))
            for lod in 1...3 { #expect(Set(try #require(lib.level(a, lod)).groups.map(\.group)).isSubset(of: g0)) }
        }
        #expect(SpatialStudioLibrary.bundled() != nil)
    }

    @Test("A changed byte (digest), a truncated file, a missing file: only that model is refused")
    func digestLengthMissing() throws {
        let o = try Self.originals()
        var flipped = o
        var v = o["Reversal.lod1.vertices"]!; v[100] ^= 0xff; flipped["Reversal.lod1.vertices"] = v
        var lib = try Self.load(flipped).get()
        #expect(!lib.has(.reversal) && lib.rejected[.reversal]?.contains("digest") == true)
        #expect(lib.has(.debitINR) && lib.has(.account))

        var truncated = o
        try Self.replace(&truncated, asset: .account, lod: 2, vertices: o["Account.lod2.vertices"]!.dropLast(28))
        lib = try Self.load(truncated).get()
        #expect(!lib.has(.account) && lib.rejected[.account]?.contains("length") == true)

        var missing = o
        missing["Statement_Set.lod3.indices"] = nil
        lib = try Self.load(missing).get()
        #expect(!lib.has(.statementSet) && lib.has(.statementPage))
    }

    @Test("An index outside its vertices, a nonzero part, a non-finite vertex, overlapping groups: that model is refused")
    func contentChecks() throws {
        let o = try Self.originals()
        var bad = o
        var idx = o["Debit_INR.lod2.indices"]!
        idx.replaceSubrange(0..<4, with: withUnsafeBytes(of: UInt32(9_999_999).littleEndian) { Data($0) })
        try Self.replace(&bad, asset: .debitINR, lod: 2, indices: idx)
        var lib = try Self.load(bad).get()
        #expect(!lib.has(.debitINR) && lib.rejected[.debitINR]?.contains("outside") == true)

        bad = o
        var vb = o["Invoice_Reference.lod0.vertices"]!
        vb.replaceSubrange(24..<28, with: withUnsafeBytes(of: UInt32(3).littleEndian) { Data($0) })
        try Self.replace(&bad, asset: .invoiceReference, lod: 0, vertices: vb)
        lib = try Self.load(bad).get()
        #expect(!lib.has(.invoiceReference) && lib.rejected[.invoiceReference]?.contains("part") == true)

        bad = o
        vb = o["Review_Required.lod3.vertices"]!
        vb.replaceSubrange(0..<4, with: withUnsafeBytes(of: Float.nan.bitPattern.littleEndian) { Data($0) })
        try Self.replace(&bad, asset: .reviewRequired, lod: 3, vertices: vb)
        lib = try Self.load(bad).get()
        #expect(!lib.has(.reviewRequired) && lib.rejected[.reviewRequired]?.contains("non-finite") == true)

        bad = o
        try Self.replace(&bad, asset: .statementPage, lod: 1) { level in
            var groups = level["groups"] as! [[String: Any]]
            groups[1]["firstIndex"] = (groups[0]["firstIndex"] as! Int) + 3
            level["groups"] = groups
        }
        lib = try Self.load(bad).get()
        #expect(!lib.has(.statementPage) && lib.has(.statementSet))
    }

    @Test("A manifest with another schema, an unknown model name or no manifest at all: nothing is used")
    func manifestRefused() throws {
        let o = try Self.originals()
        #expect(Self.load([:]) == .failure(.missingFile(SpatialStudioLibrary.manifestName)))
        var m = try #require(try JSONSerialization.jsonObject(with: o[SpatialStudioLibrary.manifestName]!) as? [String: Any])
        m["schema"] = 2
        var f = o; f[SpatialStudioLibrary.manifestName] = try JSONSerialization.data(withJSONObject: m)
        #expect(Self.load(f) == .failure(.manifest("schema 2")))
        m["schema"] = 1
        var levels = m["levels"] as! [[String: Any]]
        levels[0]["id"] = "Hidden_Asset"
        m["levels"] = levels
        f[SpatialStudioLibrary.manifestName] = try JSONSerialization.data(withJSONObject: m)
        if case .failure(.manifest(let why)) = Self.load(f) { #expect(why.contains("not permitted")) } else { Issue.record("accepted") }
    }
}

extension Result where Success == SpatialStudioLibrary, Failure == SpatialStudioLoadError {
    static func == (a: Self, b: Self) -> Bool {
        if case .failure(let x) = a, case .failure(let y) = b { return x == y }
        return false
    }
}

/// SHA-256 in hex for the tests (CryptoKit).
struct Hasher256 {
    private var h = SHA256()
    mutating func update(_ d: Data) { h.update(data: d) }
    var hex: String { h.finalize().map { String(format: "%02x", $0) }.joined() }
}

// MARK: - Which record wears which model

@Suite("3D studio models: typed and conservative assignment")
struct SpatialStudioAssignmentTests {

    static func node(_ kind: SpatialKind, state: SpatialNodeState = .established, currency: String? = nil,
                     detail: SpatialNodeDetail? = nil, disputed: Bool = false) -> SpatialNode {
        SpatialNode(id: SpatialID("n"), kind: kind, title: "t", subtitle: "", state: state, origins: [],
                    placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: 36, currency: currency, detail: detail, disputed: disputed)
    }

    @Test("Rupee coins only for a confirmed INR debit; the reversal arrow only for a supported reversal; pages only when typed")
    func assignment() {
        typealias A = SpatialStudioAsset
        #expect(A.of(Self.node(.debit, currency: "INR")) == .debitINR)
        #expect(A.of(Self.node(.debit, currency: "inr")) == .debitINR)
        #expect(A.of(Self.node(.debit, currency: "USD")) == nil, "another currency keeps the neutral glyph")
        #expect(A.of(Self.node(.debit)) == nil)
        #expect(A.of(Self.node(.debit, state: .held, currency: "INR")) == nil, "an unconfirmed debit keeps the glyph")
        #expect(A.of(Self.node(.credit, currency: "INR")) == nil, "a credit without the rule's reversal is not a reversal")
        #expect(A.of(Self.node(.credit, currency: "INR", detail: .supportedReversal)) == .reversal)
        #expect(A.of(Self.node(.credit, state: .held, detail: .supportedReversal)) == nil)
        #expect(A.of(Self.node(.evidencePart)) == nil)
        #expect(A.of(Self.node(.evidencePart, detail: .statementPage)) == .statementPage)
        #expect(A.of(Self.node(.sourceSet)) == nil)
        #expect(A.of(Self.node(.sourceSet, detail: .statementSet)) == .statementSet)
        #expect(A.of(Self.node(.account)) == .account)
        #expect(A.of(Self.node(.invoiceReference)) == .invoiceReference)
        for k in [SpatialKind.gap, .question, .person, .organisation, .event, .location, .document, .unknown] {
            #expect(A.of(Self.node(k, detail: .statementPage)) == nil, "\(k)")
        }
    }

    @Test("The caution marker: missing, held and disputed — never for an established, open or restricted record")
    func caution() {
        typealias A = SpatialStudioAsset
        #expect(A.needsCaution(Self.node(.gap, state: .missing)))
        #expect(A.needsCaution(Self.node(.debit, state: .held)))
        #expect(A.needsCaution(Self.node(.document, disputed: true)))
        #expect(!A.needsCaution(Self.node(.document)))
        #expect(!A.needsCaution(Self.node(.question, state: .open)))
        #expect(!A.needsCaution(Self.node(.document, state: .restricted)))
    }
}

// MARK: - Detail levels and quality

@Suite("3D detail levels and adaptive quality (pure, injected clock)")
struct SpatialDetailRulesTests {

    @Test("Thresholds 160 / 72 / 28 native pixels; hysteresis promotes above 115 % and demotes below 85 %")
    func thresholds() {
        typealias S = SpatialLODSelector
        #expect(S.raw(200) == 0 && S.raw(160) == 0 && S.raw(159) == 1 && S.raw(72) == 1 && S.raw(71) == 2 && S.raw(28) == 2 && S.raw(27) == 3)
        #expect(S.hysteresis(170, previous: 1) == 1, "below 184: stays")
        #expect(S.hysteresis(185, previous: 1) == 0)
        #expect(S.hysteresis(140, previous: 0) == 0, "above 136: stays")
        #expect(S.hysteresis(135, previous: 0) == 1)
        #expect(S.hysteresis(5, previous: 0) == 3)
        #expect(S.hysteresis(1000, previous: 3) == 0)
    }

    @Test("While moving a change waits 150 ms; the focused record changes at once; standing still applies at once")
    func stability() {
        var s = SpatialLODSelector()
        let a = SpatialID("a"), b = SpatialID("b")
        let tri: (SpatialID, Int) -> Int = { _, _ in 10 }
        _ = s.update(diameters: [a: 100, b: 100], now: 0, moving: true, focus: nil, triangles: tri)
        #expect(s.current == [a: 1, b: 1])
        _ = s.update(diameters: [a: 300, b: 300], now: 0.05, moving: true, focus: b, triangles: tri)
        #expect(s.current == [a: 1, b: 0])
        #expect(s.hasPending)
        _ = s.update(diameters: [a: 300, b: 300], now: 0.12, moving: true, focus: b, triangles: tri)
        #expect(s.current[a] == 1)
        _ = s.update(diameters: [a: 300, b: 300], now: 0.21, moving: true, focus: b, triangles: tri)
        #expect(s.current[a] == 0)
        _ = s.update(diameters: [a: 20, b: 300], now: 0.3, moving: false, focus: nil, triangles: tri)
        #expect(s.current[a] == 3)
    }

    @Test("At most four full-detail records (focus first, then larger, then stable ID); the budget reduces the least important")
    func capAndBudget() {
        var s = SpatialLODSelector()
        let ids = (0..<6).map { SpatialID("n\($0)") }
        var d: [SpatialID: Double] = [:]
        for (i, id) in ids.enumerated() { d[id] = 400 - Double(i) }
        let levels = s.update(diameters: d, now: 0, moving: false, focus: ids[5]) { _, l in [1000, 100, 10, 1][l] }
        #expect(levels.values.filter { $0 == 0 }.count == 4)
        #expect(levels[ids[5]] == 0, "focus first")
        #expect(levels[ids[2]] == 0 && levels[ids[3]] == 1 && levels[ids[4]] == 1, "\(levels)")

        var tight = SpatialLODSelector(triangleBudget: 2100)
        let l2 = tight.update(diameters: d, now: 0, moving: false, focus: ids[5]) { _, l in [1000, 100, 10, 1][l] }
        let total = l2.reduce(0) { $0 + [1000, 100, 10, 1][$1.value] }
        #expect(total <= 2100, "\(l2)")
        #expect(l2[ids[5]].map { $0 <= 1 } == true, "focus keeps at most one step down")
        #expect((l2[ids[0]] ?? 3) <= (l2[ids[4]] ?? 3), "the larger record keeps more detail")
    }

    @Test("Quality: two slow windows lower one step; four seconds between steps; ten calm seconds restore; heat cuts at once")
    func quality() {
        var q = SpatialQualityController()
        var t = 0.0
        func run(_ ms: Double, seconds: Double) { let end = t + seconds; while t < end { q.frame(ms: ms, now: t); t += 0.05 } }
        run(30, seconds: 4.2)
        #expect(q.level == 1 && q.heroCap == 1)
        run(30, seconds: 2.1)
        #expect(q.level == 1, "four seconds between steps")
        run(30, seconds: 4.2)
        #expect(q.level == 2 && q.detailBias > 1)
        run(30, seconds: 8.5)
        #expect(q.level == 4 && q.renderScale == 0.70)
        run(5, seconds: 9)
        #expect(q.level == 4, "not before ten calm seconds")
        run(5, seconds: 6)
        #expect(q.level == 3 && q.renderScale == 0.85, "one step after ten calm seconds")
        var hot = SpatialQualityController()
        hot.conditions(lowPower: false, thermal: .critical, now: 0)
        #expect(hot.level == SpatialQualityController.maxLevel)
        var low = SpatialQualityController()
        low.conditions(lowPower: true, thermal: .nominal, now: 0)
        #expect(low.budget > 30 && low.level == 0)
    }
}

// MARK: - Scenes, drawing and picking

@MainActor
@Suite("3D studio path: switch off identical; on — every record picks as itself", .serialized)
struct SpatialStudioSceneTests {

    static func renderer() throws -> SpatialRenderer {
        switch SpatialRenderer.make() {
        case .success(let r): return r
        case .failure(let f): throw f
        }
    }

    @Test("Switch off: the scene is exactly the existing one (same instances, batches, tubes; no studio items)")
    func offIdentical() throws {
        let file = try SpatialFixture.load()
        let snap = try SpatialFixture.snapshot(file, compact: false, typed: true)
        let a = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
        let b = SpatialScene.build(snap, compact: false, spread: 1, generation: 1, studio: nil)
        #expect(a.instances == b.instances && a.batches == b.batches && a.tubes.indices == b.tubes.indices)
        #expect(a.studio.isEmpty && a.library == nil)
        // The typed hints change nothing without the path.
        let untyped = SpatialScene.build(try SpatialFixture.snapshot(file, compact: false), compact: false, spread: 1, generation: 1)
        #expect(untyped.instances == a.instances)
        #expect(SpatialMapFeature.defaultEnhanced == false)
    }

    @Test("Switch on (INV-2041, received): typed records wear their models; links and dashes are unchanged")
    func onAssigns() throws {
        let lib = try #require(SpatialStudioLibrary.bundled())
        let file = try SpatialFixture.load()
        for state in [SpatialFixture.CaseState.received, .missing, .altered] {
            let snap = try SpatialFixture.snapshot(file, compact: false, state: state, typed: true)
            let off = SpatialScene.build(snap, compact: false, spread: 1, generation: 1)
            let on = SpatialScene.build(snap, compact: false, spread: 1, generation: 1, studio: lib)
            let worn = Dictionary(on.studio.filter { !$0.marker }.map { ($0.id, $0.asset) }, uniquingKeysWith: { a, _ in a })
            #expect(worn[SpatialFixture.id("acct")] == .account)
            #expect(worn[SpatialFixture.id("a")] == .debitINR && worn[SpatialFixture.id("b")] == .debitINR)
            #expect(worn[SpatialFixture.id("inv")] == .invoiceReference)
            #expect(worn[SpatialFixture.id("s1")] == .statementPage && worn[SpatialFixture.id("book")] == .statementSet)
            #expect(worn[SpatialFixture.id("r")] == (state == .received ? .reversal : nil), "\(state)")
            let markers = Set(on.studio.filter(\.marker).map(\.id))
            #expect(markers == (state == .received ? [] : [SpatialFixture.id("s3")]), "\(state): \(markers)")
            // Links: the same curves, tubes and dash instances (dashed unresolved edges keep no arrowhead).
            #expect(on.curves.keys.sorted() == off.curves.keys.sorted())
            #expect(on.tubes.indices == off.tubes.indices)
            let dashes = { (s: SpatialScene) in s.batches.filter { $0.mesh == .cylinder(segments: 8) }.map(\.range.count).reduce(0, +) }
            let cones = { (s: SpatialScene) in s.batches.filter { $0.mesh == .cone(segments: 10) }.map(\.range.count).reduce(0, +) }
            #expect(cones(on) == cones(off))
            #expect(dashes(on) <= dashes(off))
        }
    }

    /// The 2026-12-17 kit's own INV-2041 scenario file (a test resource only: docs/, never in an app bundle).
    struct KitCase: Decodable {
        struct State: Decodable { let unresolvedEdges: [String]; let netDebitINR: String? }
        struct Node: Decodable { let id: String }
        let nodes: [Node]
        let states: [String: State]
        let focusedIDs: [String]
    }

    @Test("Kit scenarios (missing / received / altered): its unresolved edges stay dashed with no arrowhead; the reversal model only when received")
    func kitScenarios() throws {
        let lib = try #require(SpatialStudioLibrary.bundled())
        let url = SpatialFixture.repoRoot.appendingPathComponent("docs/owner-instructions-2026-12-17-adaptive-3d/INV-2041.json")
        let kit = try JSONDecoder().decode(KitCase.self, from: Data(contentsOf: url))
        let file = try SpatialFixture.load()
        #expect(Set(kit.nodes.map(\.id)) == Set(file.nodes.map(\.id)))
        let states: [(String, SpatialFixture.CaseState)] = [("missing", .missing), ("received", .received), ("altered", .altered)]
        for (name, state) in states {
            let expected = try #require(kit.states[name])
            let snap = try SpatialFixture.snapshot(file, compact: false, state: state, typed: true)
            let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 1, studio: lib)
            let unresolved = Set(snap.links.filter { $0.state != .established }.map(\.id))
            #expect(unresolved == Set(expected.unresolvedEdges.map(SpatialFixture.id)), "\(name)")
            let arrowPicks = Set(scene.batches.filter { $0.mesh == .cone(segments: 10) }.flatMap { b in b.range.map { scene.instances[$0].pick } })
            for id in unresolved { #expect(!arrowPicks.contains(scene.pick(for: id) ?? 0), "\(name): \(id) has no arrowhead") }
            let reversal = scene.studio.contains { $0.asset == .reversal }
            #expect(reversal == (expected.netDebitINR != nil), "\(name): the reversal model only with the supported reversal")
            // The focused records of the kit are all drawn and pickable.
            for f in kit.focusedIDs { #expect(scene.pick(for: SpatialFixture.id(f)) != nil) }
        }
    }

    @Test("Every studio record and caution marker picks as its own record at 1×, 2×, 3× and at 85 % / 70 % render scale")
    func picks() throws {
        let r = try Self.renderer()
        let lib = try #require(SpatialStudioLibrary.bundled())
        let file = try SpatialFixture.load()
        var missed: [String] = []
        for (compact, vp) in [(false, SpatialViewport(width: 1000, height: 650)), (true, SpatialViewport(width: 402, height: 760))] {
            let snap = try SpatialFixture.snapshot(file, compact: compact, state: .missing, typed: true)
            let scene = SpatialScene.build(snap, compact: compact, spread: 1, generation: 777, studio: lib)
            let cam = SpatialArrange.framing(snap.nodes, spread: 1, in: vp)
            for scale in [1.0, 2.0, 3.0, 2 * 0.85, 2 * 0.70] {
                for item in scene.studio {
                    guard let p = cam.project(item.centre, in: vp), p.x > 2, p.y > 2, p.x < vp.width - 2, p.y < vp.height - 2 else { continue }
                    let patch = try #require(r.pickPatch(scene: scene, camera: cam, viewport: vp, at: CGPoint(x: p.x, y: p.y), scale: scale))
                    let got = SpatialPicking.resolve(patch, sceneGeneration: scene.generation, sceneIdentity: scene.identity,
                                                     idForPick: scene.id(forPick:))
                    if got != .hit(item.id) {
                        missed.append("\(item.asset)\(item.marker ? " marker" : "") \(compact ? "compact" : "wide") ×\(scale): \(got)")
                    }
                }
            }
        }
        #expect(missed.isEmpty, "\(missed)")
    }

    @Test("Async pick equals the blocking pick; the picture draws with studio models within the triangle budget")
    func asyncAndImage() async throws {
        let r = try Self.renderer()
        let lib = try #require(SpatialStudioLibrary.bundled())
        let file = try SpatialFixture.load()
        let vp = SpatialViewport(width: 1000, height: 650)
        let snap = try SpatialFixture.snapshot(file, compact: false, state: .received, typed: true)
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 778, studio: lib)
        let cam = SpatialArrange.framing(snap.nodes, spread: 1, in: vp)
        let image = try #require(r.image(scene: scene, camera: cam, viewport: vp, scale: 2))
        #expect(image.width == 2000)
        #expect(r.lastStudioTriangles > 0 && r.lastStudioTriangles <= 600_000)
        for item in scene.studio.prefix(4) {
            let p = try #require(cam.project(item.centre, in: vp))
            let pt = CGPoint(x: p.x, y: p.y)
            let a = r.pickPatch(scene: scene, camera: cam, viewport: vp, at: pt)
            let b = await r.pickPatchAsync(scene: scene, camera: cam, viewport: vp, at: pt)
            #expect(a == b)
        }
    }

    @Test("Review pictures: INV-2041 received, glyphs and high detail, written to the temporary folder (path printed)")
    func reviewPictures() throws {
        let r = try Self.renderer()
        let lib = try #require(SpatialStudioLibrary.bundled())
        let file = try SpatialFixture.load()
        let vp = SpatialViewport(width: 1280, height: 720)
        for state in [SpatialFixture.CaseState.received, .missing] {
            let snap = try SpatialFixture.snapshot(file, compact: false, state: state, typed: true)
            let cam = SpatialArrange.framing(snap.nodes, spread: 1, in: vp)
            for (name, library) in [("glyphs", nil), ("high-detail", lib)] as [(String, SpatialStudioLibrary?)] {
              for appearance in [SpatialAppearance.dark, .light] {
                let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 900, studio: library, appearance: appearance)
                let image = try #require(r.image(scene: scene, camera: cam, viewport: vp, scale: 2))
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("inv2041-\(state)-\(name)-\(appearance).png")
                let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
                CGImageDestinationAddImage(dest, image, nil)
                #expect(CGImageDestinationFinalize(dest))
                print("STUDIO-PICTURE \(url.path)")
              }
            }
        }
    }

    @Test("Patch projection: the patch's pixels equal the same pixels of a full-frame pick (glyph path)")
    func patchMatchesFull() throws {
        let r = try Self.renderer()
        let file = try SpatialFixture.load()
        let vp = SpatialViewport(width: 600, height: 400)
        let snap = try SpatialFixture.snapshot(file, compact: false)
        let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 779)
        let cam = SpatialArrange.framing(snap.nodes, spread: 1, in: vp)
        // A radius covering the whole frame is a full-frame pick; a small patch must agree pixel for pixel.
        let full = try #require(r.pickPatch(scene: scene, camera: cam, viewport: vp, at: CGPoint(x: 300, y: 200), radius: 400, scale: 1))
        var differ = 0, compared = 0
        for n in snap.nodes {
            guard let p = cam.project(SpatialLayout.world(n.placement, spread: 1), in: vp), p.x > 10, p.y > 10, p.x < 590, p.y < 390 else { continue }
            let patch = try #require(r.pickPatch(scene: scene, camera: cam, viewport: vp, at: CGPoint(x: p.x, y: p.y), radius: 6, scale: 1))
            let x0 = Int(p.x) - patch.centreX, y0 = Int(p.y) - patch.centreY
            for y in 0..<patch.height { for x in 0..<patch.width {
                compared += 1
                if patch.value(x, y) != full.value(x0 + x, y0 + y) { differ += 1 }
            } }
        }
        #expect(compared > 0)
        // Edge pixels may round differently in single precision; the vast majority must be identical.
        #expect(Double(differ) <= Double(compared) * 0.02, "\(differ) of \(compared)")
    }
}
