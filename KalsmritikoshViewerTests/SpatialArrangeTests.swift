//
//  SpatialArrangeTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Owner 2026-12-17 (3D editing): the record menu and carrying, without a GPU — the gesture machine's hold, carry,
//  release, secondary click and cancellation; the screen ray and the drop placement on the record's own depth lane (the
//  exact inverse of the projection); the drop target (nearest reachable record, never the carried one); the planar fit's
//  inverse that turns a 3D drop back into a 2D position; the camera untouched by the new actions.
//

import Foundation
import simd
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map editing: hold, carry, menu, drop geometry")
struct SpatialArrangeTests {

    // MARK: Gestures

    @Test("Hold then move carries; letting go drops (moved), letting go in place opens the menu; the camera never moves")
    func holdCarryRelease() {
        var m = SpatialGestureMachine()
        #expect(m.handle(.down(x: 100, y: 100, mode: .orbit)) == [.began])
        #expect(m.handle(.hold(x: 100, y: 100)) == [.began, .hold(x: 100, y: 100)])
        #expect(m.handle(.moved(x: 102, y: 101)).isEmpty, "a trembling finger does not carry")
        #expect(m.handle(.moved(x: 140, y: 120)) == [.carry(x: 140, y: 120)])
        #expect(m.handle(.moved(x: 141, y: 120)) == [.carry(x: 141, y: 120)], "once carried, every move carries")
        #expect(m.handle(.up(x: 141, y: 120)) == [.release(x: 141, y: 120, moved: true)])
        #expect(m.phase == .idle)

        _ = m.handle(.down(x: 10, y: 10, mode: .orbit))
        _ = m.handle(.hold(x: 10, y: 10))
        #expect(m.handle(.up(x: 11, y: 10)) == [.release(x: 11, y: 10, moved: false)], "let go in place: the menu")

        // iPhone/iPad: the long press reports a hold without a separate press.
        #expect(m.handle(.hold(x: 50, y: 60)) == [.began, .hold(x: 50, y: 60)])
        #expect(m.handle(.moved(x: 90, y: 60)) == [.carry(x: 90, y: 60)])
        #expect(m.handle(.up(x: 90, y: 60)) == [.release(x: 90, y: 60, moved: true)])

        var v = SpatialViewState()
        let before = v.camera
        for a in [SpatialGestureAction.hold(x: 1, y: 1), .carry(x: 5, y: 5), .release(x: 5, y: 5, moved: true), .context(x: 1, y: 1), .carryCancelled] {
            v.apply(a, viewport: SpatialViewport(width: 1036, height: 615))
        }
        #expect(v.camera == before, "picking up, carrying and menus change no camera")
    }

    @Test("A drag is never picked up; a pinch, two-finger pan or cancel while carrying drops the carry and moves nothing")
    func holdRules() {
        var m = SpatialGestureMachine()
        _ = m.handle(.down(x: 0, y: 0, mode: .orbit))
        _ = m.handle(.moved(x: 20, y: 0))
        #expect(m.handle(.hold(x: 20, y: 0)).isEmpty, "a press already orbiting is not a hold")
        _ = m.handle(.up(x: 20, y: 0))

        _ = m.handle(.down(x: 0, y: 0, mode: .orbit)); _ = m.handle(.hold(x: 0, y: 0)); _ = m.handle(.moved(x: 30, y: 0))
        #expect(m.handle(.pinch(scale: 1.2)) == [.carryCancelled, .began, .pinch(scale: 1.2)])
        #expect(m.handle(.up(x: 30, y: 0)).isEmpty, "the spoiled press drops nothing")
        _ = m.handle(.multiTouchEnded)

        _ = m.handle(.hold(x: 5, y: 5)); _ = m.handle(.moved(x: 40, y: 5))
        #expect(m.handle(.twoFingerPan(dx: 1, dy: 1)) == [.carryCancelled, .began, .pan(dx: 1, dy: 1)])
        _ = m.handle(.multiTouchEnded)
        #expect(m.handle(.hold(x: 6, y: 5)).isEmpty, "the spoiled press is not picked up again until it is released")
        #expect(m.handle(.up(x: 40, y: 5)).isEmpty)

        _ = m.handle(.hold(x: 5, y: 5))
        #expect(m.handle(.cancelled) == [.carryCancelled])
        #expect(m.phase == .idle)
    }

    @Test("A secondary click in place asks for the menu; a secondary drag pans; a secondary press is never picked up")
    func secondaryClick() {
        var m = SpatialGestureMachine()
        #expect(m.handle(.down(x: 30, y: 40, mode: .secondary)) == [.began])
        #expect(m.handle(.up(x: 31, y: 40)) == [.context(x: 31, y: 40)])
        _ = m.handle(.down(x: 30, y: 40, mode: .secondary))
        #expect(m.handle(.hold(x: 30, y: 40)).isEmpty)
        #expect(m.handle(.moved(x: 30, y: 60)) == [.pan(dx: 0, dy: 20)])
        #expect(m.handle(.up(x: 30, y: 60)).isEmpty)
    }

    // MARK: Geometry

    static let cameras: [OrbitCamera] = {
        var a = OrbitCamera.home
        var b = OrbitCamera.home; b.orbit(dx: 140, dy: -40); b.distance = 700
        var c = OrbitCamera.home; c.orbit(dx: -380, dy: 90); c.target = SIMD3(40, -20, 15); c.spread = 0.5
        return [a, b, c]
    }()

    @Test("The drop placement is the exact inverse of the projection, on the record's own depth lane (desktop and compact)")
    func dropIsInverseOfProjection() throws {
        let placements = [SpatialPlacement(u: 0, v: 0, depth: 0), SpatialPlacement(u: -210, v: 130, depth: 0.24),
                          SpatialPlacement(u: 330, v: -90, depth: -0.18)]
        for vp in [SpatialViewport(width: 1036, height: 615), SpatialViewport(width: 390, height: 700)] {
            for cam in Self.cameras {
                for p in placements {
                    let world = SpatialLayout.world(p, spread: cam.spread)
                    let s = try #require(cam.project(world, in: vp))
                    let back = try #require(SpatialArrange.placement(dropAt: s.x, s.y, depth: p.depth, spread: cam.spread, camera: cam, in: vp))
                    #expect(abs(back.u - p.u) < 1e-6 && abs(back.v - p.v) < 1e-6 && back.depth == p.depth,
                            "\(vp) \(cam.yaw): \(p) → \(back)")
                }
            }
        }
        #expect(SpatialArrange.placement(dropAt: 10, 10, depth: 0, spread: 1, camera: .home, in: SpatialViewport(width: 0, height: 0)) == nil)
    }

    @Test("The drop target is the nearest reachable record, never the carried one; empty space is a move")
    func dropTarget() throws {
        let vp = SpatialViewport(width: 1036, height: 615), cam = OrbitCamera.home
        let a = SpatialID(caseID: "c", originType: "person", recordID: "a")
        let b = SpatialID(caseID: "c", originType: "person", recordID: "b")
        let far = SpatialID(caseID: "c", originType: "person", recordID: "far")
        let centres = [a: SIMD3<Double>(0, 0, 0), b: SIMD3<Double>(60, 0, 0), far: SIMD3<Double>(400, 0, 0)]
        let radii = [a: 34.0, b: 34.0, far: 34.0]
        let pb = try #require(cam.project(SIMD3<Double>(60, 0, 0), in: vp))
        #expect(SpatialArrange.dropTarget(x: pb.x + 3, y: pb.y, carried: a, centres: centres, radii: radii, camera: cam, in: vp) == b)
        let pa = try #require(cam.project(SIMD3<Double>(0, 0, 0), in: vp))
        #expect(SpatialArrange.dropTarget(x: pa.x, y: pa.y, carried: a, centres: centres, radii: radii, camera: cam, in: vp) != a,
                "the carried record is never its own target")
        #expect(SpatialArrange.dropTarget(x: 5, y: 5, carried: a, centres: centres, radii: radii, camera: cam, in: vp) == nil)
    }

    @Test("The planar fit's inverse gives back the 2D position (and works for a single position)")
    func planarInverse() throws {
        let ids = (0..<4).map { SpatialID(caseID: "c", originType: "person", recordID: "p\($0)") }
        let pts: [SpatialID: SIMD2<Double>] = [ids[0]: SIMD2(120, 80), ids[1]: SIMD2(980, 410), ids[2]: SIMD2(400, 700), ids[3]: SIMD2(-60, 15)]
        let fit = try #require(SpatialLayout.planarFit(pts))
        #expect(SpatialLayout.fromPlanar(pts) == pts.mapValues(fit.plane), "fromPlanar is the fit")
        for (_, p) in pts {
            let q = fit.plane(p)
            let back = fit.planar(u: q.x, v: q.y)
            #expect(abs(back.x - p.x) < 1e-9 && abs(back.y - p.y) < 1e-9)
        }
        let one = try #require(SpatialLayout.planarFit([ids[0]: SIMD2(300, 200)]))
        let moved = one.planar(u: 25, v: -10)
        #expect(moved == SIMD2(325, 210), "one record: the plane is read at scale 1 around it")
    }

    @Test("A framed Home shows every record on a phone screen; Fit returns to it; the person's own move is never overridden")
    func framedHome() throws {
        let vp = SpatialViewport(width: 402, height: 700)
        let nodes = (0..<6).map { i in
            SpatialNode(id: SpatialID(caseID: "c", originType: "record", recordID: "r\(i)"), kind: .document, title: "R\(i)", subtitle: "",
                        state: .established, origins: [], placement: SpatialPlacement(u: Double(i) * 160 - 80, v: Double(i % 2) * 120, depth: 0),
                        radius: 34)
        }
        let bounds = SpatialBounds.scene(radius: SpatialLayout.sceneRadius(nodes, spread: 1))
        let home = SpatialArrange.framing(nodes, spread: 1, in: vp, limits: bounds.distance)
        for n in nodes {
            let p = try #require(home.project(SpatialLayout.world(n.placement, spread: 1), in: vp))
            #expect(p.x > 0 && p.x < vp.width && p.y > 0 && p.y < vp.height, "\(n.title) on screen at \(p.x),\(p.y)")
        }
        var v = SpatialViewState(bounds: bounds)
        v.frame(home)
        #expect(v.camera == home, "an untouched view goes to the framing")
        v.apply(.orbit(dx: 200, dy: 0), viewport: vp)
        v.frame(SpatialArrange.framing(Array(nodes.prefix(2)), spread: 1, in: vp, limits: bounds.distance))
        #expect(v.camera != v.home, "a view the person moved is not taken back by a new framing")
        v.fit(now: 0); _ = v.tick(now: 5, dt: 5)
        #expect(abs(v.camera.distance - v.home.distance) < 1e-9 && v.camera.target == v.home.target, "Fit goes to the framed Home")
        #expect(SpatialViewState().home == .home, "without a framing, Home is the standard Home (the Mac)")
    }
}
