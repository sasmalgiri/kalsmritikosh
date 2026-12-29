//
//  SpatialInteractionTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §4.5 and §5, stage 3 — the interaction rules without a GPU: the one gesture state
//  machine (a pinch, pan, drag, scroll or cancel never ends as a tap), the view state (Focus / Back / Fit math, the
//  675 ms smoothstep on the shortest arc, isolate and restore in one action, depth and zoom clamps, auto-orbit stops,
//  Reduce Motion, the first-use sweep), pick resolution from a pick patch (the exact pixel's visible surface wins, an
//  occluded item never steals the tap, thin links found in the neighbourhood, several candidates offered, a late patch
//  ignored, labels first), the stable reading order and keyboard steps, and the facts of a selected connection.
//

import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map interaction: gestures, view state, picking, navigation")
struct SpatialInteractionTests {

    // MARK: Gesture state machine

    @Test("A press released in place is a tap; a drag beyond 4 points orbits (or pans) and never taps")
    func tapVersusDrag() {
        var m = SpatialGestureMachine()
        #expect(m.handle(.down(x: 100, y: 100, mode: .orbit)) == [.began])
        #expect(m.handle(.moved(x: 102, y: 101)).isEmpty, "inside the slop nothing moves")
        #expect(m.handle(.up(x: 102, y: 101)) == [.tap(x: 102, y: 101)])

        #expect(m.handle(.down(x: 100, y: 100, mode: .orbit)) == [.began])
        #expect(m.handle(.moved(x: 110, y: 100)) == [.orbit(dx: 10, dy: 0)])
        #expect(m.handle(.moved(x: 115, y: 103)) == [.orbit(dx: 5, dy: 3)])
        #expect(m.handle(.moved(x: 100, y: 100)) == [.orbit(dx: -15, dy: -3)], "back to the start is still a drag")
        #expect(m.handle(.up(x: 100, y: 100)).isEmpty, "a drag never ends as a tap")

        #expect(m.handle(.down(x: 0, y: 0, mode: .pan)) == [.began])
        #expect(m.handle(.moved(x: 0, y: 8)) == [.pan(dx: 0, dy: 8)])
        #expect(m.handle(.up(x: 0, y: 8)).isEmpty)
        #expect(m.phase == .idle)
    }

    @Test("Pinch, two-finger pan, scroll and cancel during a press: no tap; the machine recovers")
    func spoiledTaps() {
        var m = SpatialGestureMachine()
        _ = m.handle(.down(x: 50, y: 50, mode: .orbit))
        #expect(m.handle(.pinch(scale: 1.1)) == [.began, .pinch(scale: 1.1)])
        #expect(m.handle(.moved(x: 80, y: 80)).isEmpty, "the spoiled press does not orbit")
        _ = m.handle(.multiTouchEnded)
        #expect(m.handle(.up(x: 50, y: 50)).isEmpty, "a pinch never ends as a tap")

        _ = m.handle(.down(x: 50, y: 50, mode: .orbit))
        #expect(m.handle(.twoFingerPan(dx: 3, dy: -2)) == [.began, .pan(dx: 3, dy: -2)])
        #expect(m.handle(.up(x: 50, y: 50)).isEmpty)

        _ = m.handle(.down(x: 50, y: 50, mode: .orbit))
        #expect(m.handle(.scroll(delta: 40)) == [.began, .wheel(delta: 40)])
        #expect(m.handle(.up(x: 50, y: 50)).isEmpty, "a scroll during a press spoils the tap")

        _ = m.handle(.down(x: 50, y: 50, mode: .orbit))
        #expect(m.handle(.cancelled).isEmpty)
        #expect(m.handle(.up(x: 50, y: 50)).isEmpty, "a cancelled gesture never ends as a tap")

        // A trackpad pinch with no press returns to idle at its end; the next click is a tap again.
        #expect(m.handle(.pinch(scale: 0.9)) == [.began, .pinch(scale: 0.9)])
        _ = m.handle(.multiTouchEnded)
        #expect(m.phase == .idle)
        _ = m.handle(.down(x: 5, y: 5, mode: .orbit))
        #expect(m.handle(.up(x: 5, y: 5)) == [.tap(x: 5, y: 5)])
        // A scroll alone is a zoom, not a tap.
        #expect(m.handle(.scroll(delta: -20)) == [.began, .wheel(delta: -20)])
        #expect(m.phase == .idle)
    }

    // MARK: View state

    static let vp = SpatialViewport(width: 1036, height: 615)

    @Test("Gestures through the view state follow §5 rates and clamps")
    func gestureRates() {
        var s = SpatialViewState()
        s.apply(.orbit(dx: 100, dy: 50), viewport: Self.vp)
        #expect(abs(s.camera.yaw - -0.7) < 1e-12 && abs(s.camera.tilt - (0.36 + 0.3)) < 1e-12)
        s.apply(.orbit(dx: 0, dy: 1000), viewport: Self.vp)
        #expect(s.camera.tilt == 1.36)
        for _ in 0..<40 { s.apply(.wheel(delta: 500), viewport: Self.vp) }
        #expect(s.camera.distance == 2120)
        for _ in 0..<40 { s.apply(.pinch(scale: 2), viewport: Self.vp) }
        #expect(s.camera.distance == 340)
        for _ in 0..<200 { s.apply(.pan(dx: -500, dy: 0), viewport: Self.vp) }
        #expect(abs(simd_length(s.camera.target) - 590) < 1e-9, "the reference target limit")
        s.zoom(closer: false)
        #expect(abs(s.camera.distance - 340 * 1.24) < 1e-9)
        s.setSpread(3); #expect(s.camera.spread == 1.65)
        s.setSpread(-1); #expect(s.camera.spread == 0)
    }

    @Test("Focus: 675 ms smoothstep to the centre at 590; Back returns; Fit restores Home and 100 % depth keeping whole turns")
    func focusBackFit() {
        var s = SpatialViewState()
        s.setSpread(1.4)
        let centre = SIMD3<Double>(120, -40, 30)
        s.focus(on: centre, now: 10)
        #expect(s.isMoving && s.canGoBack)
        s.tick(now: 10 + 0.675 / 2, dt: 0.3375)
        // Half-way in time is half-way in smoothstep (t²(3−2t) at 0.5 = 0.5).
        #expect(abs(s.camera.distance - (1000 + 590) / 2) < 1e-9)
        #expect(simd_distance(s.camera.target, centre / 2) < 1e-9)
        s.tick(now: 11, dt: 0.6)
        #expect(!s.isMoving && s.camera.target == centre && s.camera.distance == 590)
        #expect(s.camera.spread == 1.4, "Focus keeps the depth")
        s.goBack(now: 12); s.tick(now: 13, dt: 1)
        #expect(s.camera.target == .zero && s.camera.distance == 1000 && !s.canGoBack)

        // Fit after two whole turns plus a quarter: back to Home's angle without spinning round.
        s.apply(.orbit(dx: -(4 * .pi + .pi / 2) / 0.007, dy: 0), viewport: Self.vp)
        s.fit(now: 20); s.tick(now: 21, dt: 1)
        #expect(abs(s.camera.yaw - 4 * .pi) < 1e-9 && s.camera.tilt == 0.36 && s.camera.distance == 1000)
        #expect(s.camera.spread == 1 && s.camera.target == .zero)

        // The shortest arc: from yaw 3.5 to Home (0) goes forward through 2π (2.78 rad), not back 3.5 rad.
        let a = OrbitCamera(yaw: 3.5, tilt: 0.36, distance: 1000, target: .zero, spread: 1)
        let mid = OrbitCamera.travel(from: a, to: .home, fraction: 0.5)
        #expect(abs(mid.yaw - (3.5 + (2 * .pi - 3.5) / 2)) < 1e-9, "the shortest way from 3.5 rad to Home is upward")
        let b = OrbitCamera(yaw: 3, tilt: 0.36, distance: 1000, target: .zero, spread: 1)
        #expect(abs(OrbitCamera.travel(from: b, to: .home, fraction: 0.5).yaw - 1.5) < 1e-9, "from 3 rad it is downward")
    }

    @Test("Input cancels travel at once; selection-only paths never move the camera")
    func inputCancels() {
        var s = SpatialViewState()
        s.focus(on: SIMD3(100, 0, 0), now: 0)
        s.tick(now: 0.1, dt: 0.1)
        let mid = s.camera
        s.apply(.began, viewport: Self.vp)
        #expect(!s.isMoving && s.camera == mid, "the camera stays where it was when the person took control")
        s.tick(now: 5, dt: 1)
        #expect(s.camera == mid)
    }

    @Test("Isolate a trace saves the view; restore returns to it in one action")
    func isolateRestore() {
        var s = SpatialViewState()
        s.apply(.orbit(dx: 50, dy: 20), viewport: Self.vp)
        s.focus(on: SIMD3(10, 20, 30), now: 0); s.tick(now: 1, dt: 1)
        let before = s.camera
        let root = SpatialFixture.id("b")
        s.isolate(root: root, ids: [root, SpatialFixture.id("acct")], now: 2); s.tick(now: 3, dt: 1)
        #expect(s.isolation?.root == root && s.isolation?.ids.count == 2 && !s.canGoBack)
        s.restore(now: 4); s.tick(now: 5, dt: 1)
        #expect(s.isolation == nil && s.camera == before && s.canGoBack, "the prior framing and its Back stack are back")
    }

    @Test("Reduce Motion lands every move at once and refuses the sweep and auto-orbit; auto-orbit turns at 0.28 rad/s and stops on input")
    func motion() {
        var s = SpatialViewState(reduceMotion: true)
        s.focus(on: SIMD3(50, 0, 0), now: 0)
        #expect(!s.isMoving && s.camera.distance == 590)
        s.openingSweep(now: 0)
        #expect(!s.isMoving && s.camera.distance == 590, "no sweep under Reduce Motion")
        s.setAutoOrbit(true)
        #expect(!s.autoOrbit)

        var m = SpatialViewState()
        m.openingSweep(now: 0)
        #expect(m.camera == SpatialViewState.sweepStart && m.isMoving)
        m.tick(now: 1.7, dt: 1.7)
        #expect(m.camera == .home && !m.isMoving, "the sweep ends at Home after 1.7 s")
        m.setAutoOrbit(true)
        m.tick(now: 2, dt: 0.1)
        #expect(abs(m.camera.yaw - 0.028) < 1e-12)
        m.apply(.began, viewport: Self.vp)
        #expect(!m.autoOrbit)
        m.setAutoOrbit(true)
        m.reduceMotion = true
        #expect(!m.autoOrbit && !m.isMoving, "turning Reduce Motion on stops auto-orbit")
    }

    // MARK: Picking

    static let ids = (1...5).map { SpatialID(caseID: "c", originType: "t", recordID: "\($0)") }
    static func idFor(_ n: UInt32) -> SpatialID? { n >= 1 && Int(n) <= ids.count ? ids[Int(n) - 1] : nil }

    /// A 13×13 patch (scale 1, radius 6) filled by `f(dx, dy)` around the centre.
    static func patch(generation: Int = 7, _ f: (Int, Int) -> UInt32) -> SpatialPickPatch {
        var v: [UInt32] = []
        for y in 0..<13 { for x in 0..<13 { v.append(f(x - 6, y - 6)) } }
        return SpatialPickPatch(generation: generation, width: 13, height: 13, centreX: 6, centreY: 6, values: v, scale: 1)
    }

    @Test("The exact pixel's visible surface wins: an occluded or neighbouring item cannot steal the tap")
    func exactPixelWins() {
        // A near glyph (1) covers the centre; a link (2) shows two pixels away. The depth-tested buffer holds only what is
        // visible, so the occluded far glyph (3) is not in it at all.
        let p = Self.patch { dx, dy in abs(dx) <= 3 && abs(dy) <= 3 ? 1 : (dx == 5 ? 2 : 0) }
        #expect(SpatialPicking.resolve(p, sceneGeneration: 7, idForPick: Self.idFor) == .hit(Self.ids[0]))
    }

    @Test("Empty exact pixel: a thin link in the neighbourhood is selected; several items become a nearest-first list")
    func neighbourhood() {
        let thin = Self.patch { dx, _ in dx == 3 ? 2 : 0 }
        #expect(SpatialPicking.resolve(thin, sceneGeneration: 7, idForPick: Self.idFor) == .hit(Self.ids[1]))
        let two = Self.patch { dx, dy in dx == 4 && dy == 0 ? 2 : (dx == -2 && dy == 0 ? 4 : 0) }
        #expect(SpatialPicking.resolve(two, sceneGeneration: 7, idForPick: Self.idFor) == .choose([Self.ids[3], Self.ids[1]]))
        let far = Self.patch { dx, dy in dx == 6 && dy == 6 ? 2 : 0 }
        #expect(SpatialPicking.resolve(far, sceneGeneration: 7, idForPick: Self.idFor) == .nothing, "outside the round neighbourhood")
        let none = Self.patch { _, _ in 0 }
        #expect(SpatialPicking.resolve(none, sceneGeneration: 7, idForPick: Self.idFor) == .nothing)
    }

    @Test("A patch drawn for another scene generation (a late GPU callback) selects nothing; labels are tested first")
    func lateAndLabels() {
        let p = Self.patch(generation: 6) { _, _ in 1 }
        #expect(SpatialPicking.resolve(p, sceneGeneration: 7, idForPick: Self.idFor) == .nothing)
        // A caller that reused the generation: the scene identity still has to match (an unstated identity does not).
        let same = Self.patch(generation: 7) { _, _ in 1 }
        #expect(SpatialPicking.resolve(same, sceneGeneration: 7, sceneIdentity: 42, idForPick: Self.idFor) == .nothing)
        let named = SpatialPickPatch(generation: 7, width: 1, height: 1, centreX: 0, centreY: 0, values: [1], scale: 1, sceneIdentity: 42)
        #expect(SpatialPicking.resolve(named, sceneGeneration: 7, sceneIdentity: 42, idForPick: Self.idFor) == .hit(Self.ids[0]))
        #expect(SpatialPicking.resolve(named, sceneGeneration: 7, sceneIdentity: 43, idForPick: Self.idFor) == .nothing)
        let labels = [SpatialLabelHit(id: Self.ids[2], x: 10, y: 10, width: 50, height: 20, highlighted: false),
                      SpatialLabelHit(id: Self.ids[4], x: 40, y: 15, width: 50, height: 20, highlighted: true)]
        #expect(SpatialPicking.label(at: 20, 20, in: labels) == Self.ids[2])
        #expect(SpatialPicking.label(at: 45, 20, in: labels) == Self.ids[4], "the selected callout is on top")
        #expect(SpatialPicking.label(at: 200, 20, in: labels) == nil)
    }

    // MARK: Navigation, traces, facts

    @Test("Stable reading order: records by title then connections; Next/Previous wrap; the same snapshot reads the same")
    func readingOrder() throws {
        let file = try SpatialFixture.load()
        let s = try SpatialFixture.snapshot(file, compact: false, state: .received)
        let o = SpatialNavigation.order(s)
        #expect(o.count == 20 && Set(o).count == 20)
        #expect(o.prefix(9).allSatisfy { s.node($0) != nil } && o.suffix(11).allSatisfy { s.link($0) != nil })
        let titles = o.prefix(9).compactMap { s.node($0)?.title }
        #expect(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
        let shuffled = try SpatialSnapshot(scope: s.scope, nodes: s.nodes.reversed(), links: s.links.reversed(), selected: s.selected)
        #expect(SpatialNavigation.order(shuffled) == o)
        // Next from the last wraps to the first; Previous from nothing is the last.
        #expect(SpatialNavigation.step(from: o.last, by: 1, in: s) == o.first)
        #expect(SpatialNavigation.step(from: nil, by: -1, in: s) == o.last)
        // Every item is reachable by stepping (keyboard).
        var seen = Set<SpatialID>(), cur: SpatialID? = nil
        for _ in 0..<o.count { cur = SpatialNavigation.step(from: cur, by: 1, in: s); if let c = cur { seen.insert(c) } }
        #expect(seen.count == 20)
    }

    @Test("The default trace is the record and its neighbours; the fixture's own trace keeps only links with both ends")
    func traces() throws {
        let file = try SpatialFixture.load()
        let s = try SpatialFixture.snapshot(file, compact: false, state: .received)
        let b = SpatialFixture.id("b")
        let n = SpatialNavigation.neighbourhood(of: b, in: s)
        #expect(n == Set(["b", "acct", "inv", "s2", "r"].map(SpatialFixture.id)))
        #expect(SpatialNavigation.neighbourhood(of: SpatialFixture.id("e10"), in: s) == [SpatialFixture.id("r"), b])
        let trace = s.restricted(to: Set(file.traceIDs.map(SpatialFixture.id)))
        #expect(trace.nodes.count == 6)
        #expect(trace.links.allSatisfy { Set(file.traceIDs).contains($0.from.rawValue.components(separatedBy: "/").last!) })
        #expect(SpatialNavigation.related(to: b, in: s).count == 4)
    }

    @Test("A selected connection states from, verb, to, basis, source version, status and reason")
    func linkFacts() throws {
        let file = try SpatialFixture.load()
        let s = try SpatialFixture.snapshot(file, compact: false, state: .received)
        let e10 = try #require(s.link(SpatialFixture.id("e10")))
        let f = SpatialLinkFacts.of(e10, in: s)
        #expect(f.from == "R-19  ·  ₹10,000 13 Mar" || f.from.hasPrefix("R-19"))
        #expect(f.verb == "Reverses" && f.to.hasPrefix("P-42") && f.directed && f.state == .established)
        #expect(f.basis == ["fixture e10"] && f.sourceVersions.isEmpty)
        let versioned = SpatialLink(id: SpatialID("x"), from: e10.from, to: e10.to, relation: "Records", directed: true, state: .failed,
                                    basis: [OriginKey(type: "citation", recordID: "c1", version: "v7", locator: "page 3 line 1")],
                                    reason: "The copy's digest does not match", basisText: "Statement line names P-42")
        let g = SpatialLinkFacts.of(versioned, in: s)
        #expect(g.basis == ["Statement line names P-42", "citation c1 · page 3 line 1"])
        #expect(g.sourceVersions == ["v7"] && g.reason == "The copy's digest does not match" && g.state == .failed)
    }
}
