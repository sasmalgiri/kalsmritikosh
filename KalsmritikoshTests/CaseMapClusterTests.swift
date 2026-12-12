//
//  CaseMapClusterTests.swift
//  KalsmritikoshTests
//
//  Map story P8 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.7, "Tests" under P8): the map at scale — at most 1,500 lines in view,
//  the most important kept first and the rest counted; bundles between areas at the outline zoom, merged parallels at the
//  compact zoom, every line at the standard zoom; bubbles of one kind in one area when more than 400 items are in view, opened
//  through toggleCollapse; the geometry cache and the grid index give the same answers as computing everything again. Pure
//  (synthetic projections), plus the map model for the bubble's click; nothing here touches a ledger, a model or the network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Map story P8 — scale: the line cap, bundles, merged lines, bubbles, the geometry cache and the hit-test grid")
struct CaseMapClusterTests {
    let c = StoryFixture.c
    func id(_ k: CaseMapRecordKind, _ r: String) -> CaseMapNodeID { StoryFixture.id(k, r) }

    /// `people` people and `docs` documents, each document mentioning a person; a few contradictions, payments and tasks.
    func crowd(people: Int, docs: Int) -> CaseMapProjection {
        var nodes = [S3Synth.node(c, .caseFile, "case", .question, "Who was paid?")]
        var links: [CaseMapLink] = []
        for i in 0..<people { nodes.append(S3Synth.node(c, .person, String(format: "p%04d", i), .person, "Person \(i)")) }
        for i in 0..<docs {
            nodes.append(S3Synth.node(c, .document, String(format: "d%04d", i), .evidence, "Document \(i)"))
            links.append(S3Synth.link(c, .mentions, id(.document, String(format: "d%04d", i)), id(.person, String(format: "p%04d", i % max(1, people)))))
        }
        return S3Synth.projection(c, nodes, links)
    }

    /// Positions on a grid, 250 apart (all in one 1,200-wide square for the first 16; then spread).
    func grid(_ p: CaseMapProjection, columns: Int = 40) -> [CaseMapNodeID: CaseMapPlacement] {
        var out: [CaseMapNodeID: CaseMapPlacement] = [:]
        for (i, n) in p.nodes.enumerated() { out[n.id] = CaseMapPlacement(point: CaseMapPoint(x: Double(i % columns) * 250, y: Double(i / columns) * 120)) }
        return out
    }

    // MARK: Bubbles

    @Test("More than 400 items in view: cards of one kind in one area become one bubble (“people ×n”); 400 or fewer: none")
    func bubblesFormOverThreshold() throws {
        let p = crowd(people: 300, docs: 200)
        let pos = grid(p)
        let all = p.nodes.map(\.id)
        // Every item in one lane: one bubble per kind.
        let lane = Dictionary(uniqueKeysWithValues: all.map { ($0, "lane:everything") })
        let r = CaseMapScale.clusters(all, in: p, positions: pos, area: lane)
        #expect(r.clusters.count == 2)
        let people = try #require(r.clusters.first { $0.group.kind == .person })
        #expect(people.group.title == "people ×300" && people.group.members.count == 300)
        #expect(r.clusters.contains { $0.group.title == "documents ×200" })
        #expect(r.shown == [id(.caseFile, "case")], "the case's question is never in a bubble")
        // Every item is either shown or in exactly one bubble.
        let held = r.clusters.flatMap(\.group.members)
        #expect(Set(held).count == held.count && Set(held).union(r.shown) == Set(all))
        // The bubble sits on one of its members (no new place is invented).
        for cl in r.clusters { #expect(cl.group.members.contains { pos[$0]?.point == cl.at }) }
        // 400 or fewer in view: nothing clusters.
        let few = Array(all.prefix(CaseMapScale.clusterThreshold))
        #expect(CaseMapScale.clusters(few, in: p, positions: pos, area: lane).clusters.isEmpty)
    }

    @Test("Bubbles are per area: outside the Story, a square of the map; two cards stay two cards; what is selected stays a card")
    func bubblesPerArea() {
        let p = crowd(people: 450, docs: 0)
        let pos = grid(p)
        let all = p.nodes.map(\.id)
        let selected = id(.person, "p0007")
        let r = CaseMapScale.clusters(all, in: p, positions: pos, keep: [selected])
        #expect(r.clusters.count > 1, "people far apart are not one bubble")
        for cl in r.clusters {
            let areas = Set(cl.group.members.compactMap { pos[$0].map { CaseMapScale.gridArea($0.point) } })
            #expect(areas.count == 1 && areas.first == cl.area, "\(cl.id): one area")
            #expect(cl.group.members.count >= CaseMapScale.minClusterSize)
        }
        #expect(r.shown.contains(selected) && !r.clusters.contains { $0.group.members.contains(selected) })
        // Deterministic: the same items in another order give the same bubbles.
        let again = CaseMapScale.clusters(all.reversed(), in: p, positions: pos, keep: [selected])
        #expect(again.clusters == r.clusters && Set(again.shown) == Set(r.shown))
    }

    @MainActor
    @Test("A click on a bubble opens it (toggleCollapse); a second click closes it again; nothing about the case changes")
    func bubbleOpensThroughToggleCollapse() async throws {
        let p = crowd(people: 500, docs: 0)
        let pos = grid(p)
        let all = p.nodes.map(\.id)
        let lane = Dictionary(uniqueKeysWithValues: all.map { ($0, "lane:people") })
        let defaults = try #require(UserDefaults(suiteName: "map-p8-cluster-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: c, workspace: CaseWorkspaceHolder(caseID: c, defaults: defaults))
        let bubble = try #require(CaseMapScale.clusters(all, in: p, positions: pos, area: lane).clusters.first)
        await model.toggleCollapse(bubble.id, repository: nil, actor: "Ada")
        #expect(model.expandedClusters == [bubble.id])
        let opened = CaseMapScale.clusters(all, in: p, positions: pos, area: lane, expanded: model.expandedClusters)
        #expect(opened.clusters.isEmpty && opened.shown.count == all.count, "the opened bubble's cards are shown again")
        await model.toggleCollapse(bubble.id, repository: nil, actor: "Ada")
        #expect(model.expandedClusters.isEmpty)
        #expect(model.memory.collapsed == nil, "a bubble is not a saved group: the view's groups are untouched")
    }

    // MARK: The line cap

    @Test("At most 1,500 lines: what is selected first, then contradictions, money, suggestions, evidence, work, structure; the rest counted")
    func linkCapPriority() {
        var links: [CaseMapLink] = []
        func L(_ t: CaseMapLinkType, _ a: CaseMapNodeID, _ b: CaseMapNodeID) -> CaseMapLink { S3Synth.link(c, t, a, b) }
        for i in 0..<400 { links.append(L(.partOfCase, id(.caseFile, "case"), id(.task, "t\(i)"))) }
        for i in 0..<400 { links.append(L(.requestsEvidenceFor, id(.task, "t\(i)"), id(.allegation, "a"))) }
        for i in 0..<400 { links.append(L(.supports, id(.document, "d\(i)"), id(.allegation, "a"))) }
        for i in 0..<400 { links.append(L(.moneyTo, id(.moneyRecord, "m\(i)"), id(.person, "p"))) }
        for i in 0..<400 { links.append(L(.challenges, id(.document, "x\(i)"), id(.allegation, "a"))) }
        let focus = L(.partOfCase, id(.caseFile, "case"), id(.task, "chosen"))
        links.append(focus)
        let r = CaseMapScale.capLinks(links, focus: [focus.id])
        #expect(r.kept.count == CaseMapScale.linkDrawCap && r.heldBack == links.count - CaseMapScale.linkDrawCap)
        #expect(r.kept.contains(focus), "the selected line is always drawn")
        let kept = Dictionary(grouping: r.kept, by: \.type).mapValues(\.count)
        #expect(kept[.challenges] == 400 && kept[.moneyTo] == 400 && kept[.supports] == 400)
        #expect(kept[.requestsEvidenceFor] == 299 && kept[.partOfCase] == 1, "work before structure: \(kept)")
        #expect(CaseMapScale.priority(focus) == .structure && CaseMapScale.priority(focus, focus: [focus.id]) == .focus)
        #expect(CaseMapScale.priority(L(.derivedFrom, id(.contradiction, "x"), id(.document, "d"))) == .contradiction)
        // The kept lines keep their drawing order; the same lines are kept every time.
        let order = r.kept.compactMap { k in links.firstIndex(of: k) }
        #expect(order == order.sorted())
        #expect(CaseMapScale.capLinks(links.reversed(), focus: [focus.id]).kept.map(\.id).sorted() == r.kept.map(\.id).sorted())
        // Under the cap nothing is held back.
        #expect(CaseMapScale.capLinks(Array(links.prefix(10))).heldBack == 0)
        // The footer says it as the cards' limit does.
        let words = CaseMapCanvas.heldBackLine(drawn: 1_500, heldBack: 501)
        // CS3c: the numbers are formatted for the interface language ("1,500" in English).
        #expect(words.contains("display limit 1,500") || words.contains("display limit 1500"))
        #expect(words.contains("501 more are here") && words.contains("zoom in, or use the list"))
    }

    // MARK: Level of detail

    @Test("Outline zoom: one bundle per pair of areas with ×n (none inside an area); compact: parallels merged; standard: every line")
    func levelOfDetail() throws {
        var links: [CaseMapLink] = []
        let a = id(.allegation, "a")
        for i in 0..<5 { links.append(S3Synth.link(c, .supports, id(.document, "d\(i)"), a)) }
        for i in 0..<3 { links.append(S3Synth.link(c, .attributedTo, id(.interview, "s\(i)"), id(.person, "p"))) }
        // Three parallel lines of one kind between the same two cards (different origins), one the other way round.
        let x = id(.document, "x"), q = id(.allegation, "q")
        for o in 0..<3 {
            let l = CaseMapLink(id: "par-\(o)", caseID: c, from: x, to: q, type: .supports, origins: [CaseMapOrigin(.rule, "o\(o)")], sources: [],
                            assertedBy: .rule("t"), review: .notApplicable, status: .recorded("r"), basis: "b")
            links.append(l)
        }
        links.append(S3Synth.link(c, .supports, q, x))
        let area: (CaseMapNodeID) -> String? = { n in
            switch n.kind {
            case .document, .interview: return "lane:documents"
            case .person: return "lane:people"
            default: return "lane:questions"
            }
        }
        let outline = CaseMapScale.scene(links, detail: .outline, area: area)
        #expect(outline.lines.isEmpty)
        let byPair = Dictionary(uniqueKeysWithValues: outline.bundles.map { ("\($0.from)|\($0.to)", $0.count) })
        #expect(byPair["lane:documents|lane:questions"] == 9 && byPair["lane:documents|lane:people"] == 3)
        #expect(outline.bundles.first { $0.count == 9 }?.label == "×9")
        let compact = CaseMapScale.scene(links, detail: .compact, area: area)
        #expect(compact.bundles.isEmpty && compact.lines.count == links.count - 2, "three parallels became one")
        let merged = try #require(compact.merged.first)
        #expect(merged.value == 3 && merged.key == "par-0")
        #expect(compact.lines.contains { $0.from == q && $0.to == x }, "a line the other way round is not merged into them")
        let standard = CaseMapScale.scene(links, detail: .standard, area: area)
        #expect(standard.lines.count == links.count && standard.merged.isEmpty && standard.bundles.isEmpty)
        // A married couple's two lines (no direction) merge whichever way each was drawn.
        let m1 = S3Synth.link(c, .spouseOf, id(.person, "a"), id(.person, "b")), m2 = S3Synth.link(c, .spouseOf, id(.person, "b"), id(.person, "a"))
        #expect(CaseMapScale.mergeParallels([m1, m2]).lines.count == 1)
    }

    @Test("Lines to a bubble become one bundle per bubble and card; the cap counts the lines a merged line holds back")
    func bundlesToBubbles() {
        var links: [CaseMapLink] = []
        let q = id(.allegation, "q")
        for i in 0..<6 { links.append(S3Synth.link(c, .supports, id(.document, "d\(i)"), q)) }
        let inBubble = Dictionary(uniqueKeysWithValues: (0..<6).map { (id(.document, "d\($0)"), "cluster:lane:documents:evidence") })
        let s = CaseMapScale.scene(links, detail: .standard, clusterOf: inBubble, area: { _ in nil })
        #expect(s.lines.isEmpty && s.bundles.count == 1 && s.bundles[0].count == 6)
        #expect(s.bundles[0].from == "cluster:lane:documents:evidence" && s.bundles[0].to == "item:" + q.key)
        var many: [CaseMapLink] = []
        for i in 0..<20 { many.append(S3Synth.link(c, .supports, id(.document, "e\(i)"), q)) }
        let capped = CaseMapScale.scene(many, detail: .standard, area: { _ in nil }, cap: 5)
        #expect(capped.lines.count == 5 && capped.heldBack == 15 && capped.inView == 20)
    }

    // MARK: Geometry cache and the grid index

    @Test("The grid index finds the same nearest line as testing every line, and nothing far from every line")
    func edgeIndexMatchesBruteForce() {
        var curves: [(id: String, curve: CaseMapCurve)] = []
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
        for i in 0..<400 {
            let a = CaseMapPoint(x: next() * 1_400, y: next() * 900), b = CaseMapPoint(x: next() * 1_400, y: next() * 900)
            curves.append((String(format: "l%04d", i), CaseMapEdgeGeometry.curve(from: a, to: b, halfWidth: 40, halfHeight: 20, offset: (next() - 0.5) * 60)))
        }
        let index = CaseMapEdgeIndex(curves)
        #expect(index.count == 400)
        for _ in 0..<300 {
            let p = CaseMapPoint(x: next() * 1_400, y: next() * 900)
            var best: (d: Double, i: Int)?
            for (i, c) in curves.enumerated() {
                let d: Double = CaseMapEdgeGeometry.distance(p, to: c.curve)
                guard d <= 6 else { continue }
                if let b = best, d > b.d { continue }
                best = (d, i)   // ties: the later line (drawn on top)
            }
            let brute: String? = best.map { curves[$0.i].id }
            #expect(index.nearest(p, tolerance: 6) == brute)
        }
        // On a line's own middle, that line is found.
        let mid = curves[17].curve.point(0.5)
        #expect(index.nearest(mid, tolerance: 6) != nil)
        #expect(CaseMapEdgeIndex([]).nearest(mid) == nil)
    }

    @Test("The geometry cache returns the same curves, reuses them, and computes an item's lines again after it moves")
    func edgeCache() {
        let cache = CaseMapEdgeCache()
        let a = id(.person, "a"), b = id(.person, "b"), d = id(.document, "d")
        let l1 = S3Synth.link(c, .relatedAs, a, b), l2 = S3Synth.link(c, .mentions, d, b)
        let pa = CaseMapPoint(x: 0, y: 0), pb = CaseMapPoint(x: 400, y: 100), pd = CaseMapPoint(x: 200, y: 400)
        let c1 = cache.curve(l1, from: pa, to: pb, halfWidth: 110, halfHeight: 38, offset: 12)
        #expect(c1 == CaseMapEdgeGeometry.curve(from: pa, to: pb, halfWidth: 110, halfHeight: 38, offset: 12))
        _ = cache.curve(l2, from: pd, to: pb, halfWidth: 110, halfHeight: 38, offset: 0)
        _ = cache.curve(l1, from: pa, to: pb, halfWidth: 110, halfHeight: 38, offset: 12)
        #expect(cache.hits == 1 && cache.misses == 2 && cache.count == 2)
        // A moved... its lines are computed again; the other line is kept.
        cache.invalidate(a)
        #expect(cache.count == 1)
        let moved = cache.curve(l1, from: CaseMapPoint(x: 50, y: 0), to: pb, halfWidth: 110, halfHeight: 38, offset: 12)
        #expect(moved == CaseMapEdgeGeometry.curve(from: CaseMapPoint(x: 50, y: 0), to: pb, halfWidth: 110, halfHeight: 38, offset: 12))
        // Bounded: it empties itself when full.
        let small = CaseMapEdgeCache(limit: 3)
        for i in 0..<5 { _ = small.curve(S3Synth.link(c, .mentions, id(.document, "x\(i)"), b), from: pd, to: pb, halfWidth: 1, halfHeight: 1, offset: 0) }
        #expect(small.count <= 3)
    }

    @MainActor
    @Test("Moving an item on the map empties its cached curves")
    func moveInvalidatesCache() async throws {
        let p = crowd(people: 2, docs: 2)
        let defaults = try #require(UserDefaults(suiteName: "map-p8-cache-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: c, workspace: CaseWorkspaceHolder(caseID: c, defaults: defaults))
        model.startOnOverview()
        let l = try #require(p.links.first)
        _ = model.edgeCache.curve(l, from: CaseMapPoint(x: 0, y: 0), to: CaseMapPoint(x: 300, y: 0), halfWidth: 90, halfHeight: 27, offset: 0)
        #expect(model.edgeCache.count == 1)
        model.placements[l.from] = CaseMapPlacement(point: CaseMapPoint(x: 0, y: 0))
        await model.move(l.from, to: CaseMapPoint(x: 40, y: 0), repository: nil)
        #expect(model.edgeCache.count == 0)
    }
}
