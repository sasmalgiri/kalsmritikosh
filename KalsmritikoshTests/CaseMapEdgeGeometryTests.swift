//
//  CaseMapEdgeGeometryTests.swift
//  KalsmritikoshTests
//
//  Map story P1 acceptance 4–5 (docs/MAP_STORY_DESIGN_2026-12-09.md): arrowheads are visible on horizontal, vertical and
//  diagonal lines and lie on the target card's border (outside the card, which is drawn over the lines); two lines between
//  the same pair do not overlap; hit-testing follows the drawn curve; the arrow keys move to the nearest item.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Map story P1 — line geometry")
struct CaseMapEdgeGeometryTests {
    static let hw = CaseMapLayout.nodeWidth / 2, hh = CaseMapLayout.nodeHeight / 2

    static func inside(_ p: CaseMapPoint, card c: CaseMapPoint, slack: Double = 0) -> Bool {
        abs(p.x - c.x) < hw - slack && abs(p.y - c.y) < hh - slack
    }
    static func onBorder(_ p: CaseMapPoint, card c: CaseMapPoint) -> Bool {
        let dx = abs(abs(p.x - c.x) - hw), dy = abs(abs(p.y - c.y) - hh)
        return (dx < 0.01 && abs(p.y - c.y) <= hh + 0.01) || (dy < 0.01 && abs(p.x - c.x) <= hw + 0.01)
    }

    @Test("Arrowhead on the target card's border, outside the card, in all 8 directions")
    func arrowheadOnTheEdge() {
        let target = CaseMapPoint(x: 0, y: 0)
        for k in 0..<8 {
            let a = Double(k) / 8 * 2 * .pi
            let source = CaseMapPoint(x: cos(a) * 500, y: sin(a) * 300)
            let c = CaseMapEdgeGeometry.curve(from: source, to: target, halfWidth: Self.hw, halfHeight: Self.hh)
            #expect(Self.onBorder(c.end, card: target), "direction \(k): tip \(c.end)")
            #expect(Self.onBorder(c.start, card: source), "direction \(k): start \(c.start)")
            let head = CaseMapEdgeGeometry.arrowhead(c, length: 11, halfWidth: 5.5)
            #expect(head[0] == c.end)
            for corner in head.dropFirst() { #expect(!Self.inside(corner, card: target, slack: 0.01), "direction \(k): the arrowhead is hidden under the card") }
            // The old drawing put the tip 30 units from the centre — inside a 180×54 card on any mostly horizontal line.
            if k == 0 || k == 4 { #expect(Self.inside(CaseMapPoint(x: 30 * cos(a), y: 0), card: target)) }
        }
    }

    @Test("Two (or three) lines between the same two cards are bent apart and never overlap; a single line is straight")
    func parallelLinesSeparate() {
        let c = UUID()
        let a = CaseMapNodeID(caseID: c, kind: .document, recordID: "a"), b = CaseMapNodeID(caseID: c, kind: .person, recordID: "b")
        func link(_ t: CaseMapLinkType, _ f: CaseMapNodeID, _ to: CaseMapNodeID) -> CaseMapLink {
            CaseMapLink(id: CaseMapLink.makeID(type: t, from: f, to: to, origins: [CaseMapOrigin(.rule, t.rawValue)]), caseID: c, from: f, to: to, type: t,
                        origins: [CaseMapOrigin(.rule, t.rawValue)], sources: [], assertedBy: .rule("t"), review: .notApplicable, status: .recorded("r"), basis: "b")
        }
        let single = CaseMapEdgeGeometry.parallelOffsets([link(.mentions, a, b)])
        #expect(single.values.first == 0)
        let pair = [link(.mentions, a, b), link(.relatedAs, b, a)]
        let off = CaseMapEdgeGeometry.parallelOffsets(pair)
        let pa = CaseMapPoint(x: 0, y: 0), pb = CaseMapPoint(x: 500, y: 0)
        let curves = pair.map { l in
            CaseMapEdgeGeometry.curve(from: l.from == a ? pa : pb, to: l.to == a ? pa : pb, halfWidth: Self.hw, halfHeight: Self.hh, offset: off[l.id] ?? 0)
        }
        // The two middles are apart by the spacing, on opposite sides of the straight line, whichever way each line runs.
        let m0 = curves[0].point(0.5), m1 = curves[1].point(0.5)
        #expect(abs(m0.y - m1.y) >= CaseMapEdgeGeometry.parallelSpacing - 0.01)
        #expect((m0.y > 0) != (m1.y > 0))
        // No sample of one comes within 4 points of the other between the cards.
        for p in curves[0].samples().dropFirst(4).dropLast(4) { #expect(CaseMapEdgeGeometry.distance(p, to: curves[1]) > 4) }
        let three = CaseMapEdgeGeometry.parallelOffsets([link(.mentions, a, b), link(.supports, a, b), link(.challenges, a, b)])
        #expect(Set(three.values).count == 3 && three.values.contains(0))
    }

    @Test("Hit-testing follows the drawn curve, not the straight centre line; labels move along the curve when they would collide")
    func hitTestAndLabels() {
        let c = CaseMapEdgeGeometry.curve(from: CaseMapPoint(x: 0, y: 0), to: CaseMapPoint(x: 600, y: 0), halfWidth: Self.hw, halfHeight: Self.hh, offset: 40)
        let apex = c.point(0.5)
        #expect(abs(apex.y) > 35, "bent by the offset")
        #expect(CaseMapEdgeGeometry.hitTest(apex, c, tolerance: 2))
        #expect(!CaseMapEdgeGeometry.hitTest(CaseMapPoint(x: 300, y: 0), c, tolerance: 6), "the straight line between the centres is not the line")
        let first = CaseMapEdgeGeometry.labelAnchor(c, avoiding: [])
        #expect(first.t == 0.5)
        let second = CaseMapEdgeGeometry.labelAnchor(c, avoiding: [first.point])
        #expect(second.t == 0.35 && second.point.distance(to: first.point) >= 18)
    }

    @Test("Arrow keys: the nearest item in that direction, none when nothing is that way")
    func neighbours() {
        let c = UUID()
        func id(_ s: String) -> CaseMapNodeID { CaseMapNodeID(caseID: c, kind: .journal, recordID: s) }
        let pos: [CaseMapNodeID: CaseMapPlacement] = [id("o"): CaseMapPlacement(point: CaseMapPoint(x: 0, y: 0)),
                                                      id("r"): CaseMapPlacement(point: CaseMapPoint(x: 300, y: 20)),
                                                      id("far"): CaseMapPlacement(point: CaseMapPoint(x: 900, y: 0)),
                                                      id("d"): CaseMapPlacement(point: CaseMapPoint(x: 10, y: 200))]
        let ids = Array(pos.keys)
        #expect(CaseMapLayout.neighbour(of: id("o"), direction: .right, ids: ids, positions: pos) == id("r"))
        #expect(CaseMapLayout.neighbour(of: id("o"), direction: .down, ids: ids, positions: pos) == id("d"))
        #expect(CaseMapLayout.neighbour(of: id("o"), direction: .left, ids: ids, positions: pos) == nil)
        #expect(CaseMapLayout.neighbour(of: id("r"), direction: .left, ids: ids, positions: pos) == id("o"))
    }

    @Test("Weak spot 2026-12-12: a bundle between two lanes runs from one lane's border to the other's, not from inside them")
    func bundleEndsAtTheLanesBorders() {
        // Two lanes side by side, 300 wide and 600 tall; a card is 160 × 60.
        let a = CaseMapRect(minX: 0, minY: 0, maxX: 300, maxY: 600), b = CaseMapRect(minX: 400, minY: 0, maxX: 700, maxY: 600)
        let lanes = CaseMapEdgeGeometry.curve(from: a.center, half: (a.width / 2, a.height / 2), to: b.center, half: (b.width / 2, b.height / 2))
        #expect(lanes.start.x == a.maxX && lanes.end.x == b.minX, "it begins and ends on the lanes' borders")
        // Cut at a card's size from the lanes' middles (what was drawn), both ends lay inside the lanes, mid-lane.
        let old = CaseMapEdgeGeometry.curve(from: a.center, to: b.center, halfWidth: 80, halfHeight: 30)
        #expect(old.start.x < a.maxX && old.end.x > b.minX)
        // A lane to a card: the lane's own border at one end, the card's at the other; cards alone are unchanged.
        let card = CaseMapPoint(x: 1000, y: 300)
        let mixed = CaseMapEdgeGeometry.curve(from: a.center, half: (a.width / 2, a.height / 2), to: card, half: (80, 30))
        #expect(mixed.start.x == a.maxX && mixed.end.x == card.x - 80)
        #expect(CaseMapEdgeGeometry.curve(from: a.center, half: (80, 30), to: card, half: (80, 30)) == CaseMapEdgeGeometry.curve(from: a.center, to: card, halfWidth: 80, halfHeight: 30))
    }
}
