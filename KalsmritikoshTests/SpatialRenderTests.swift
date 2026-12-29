//
//  SpatialRenderTests.swift
//  KalsmritikoshTests
//
//  3D kit (owner instructions 2026-12-15) §4.1 and §7 stage 2 — the real Metal renderer, offscreen, on the synthetic
//  INV-2041 fixture only. The renderer is made from the app's DEFAULT Metal library (SpatialShaders.metal compiled into
//  the app), draws the reference home pose at yaw 0°, 90°, 180°, 270° and 360° at 1036×615 points (2× pixels), with
//  labels on (the production overlay rendered with the same camera) and off. Checks: frames are not blank, the
//  revolution returns the identical picture, different yaws differ, and picking returns the glyph under a point (0 on
//  empty space). PNGs are attached and printed to the console (base64 lines "SPATIAL-PNG name n data") so
//  scripts/3d/pngs-from-console.py can write them to docs/3d/evidence/ — the sandboxed test host cannot write there.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("3D map renderer offscreen (fixture only)", .serialized)
struct SpatialRenderTests {

    static let viewport = SpatialViewport(width: 1036, height: 615)

    static func renderer() throws -> SpatialRenderer {
        switch SpatialRenderer.make() {
        case .success(let r): return r
        case .failure(let f): throw f
        }
    }

    static func scene(compact: Bool = false, state: SpatialFixture.CaseState = .missing) throws -> SpatialScene {
        let snap = try SpatialFixture.snapshot(try SpatialFixture.load(), compact: compact, state: state)
        return SpatialScene.build(snap, compact: compact, spread: 1, generation: 1)
    }

    static func camera(yawDegrees: Double) -> OrbitCamera {
        var c = OrbitCamera.home
        c.yaw = yawDegrees * .pi / 180
        return c
    }

    /// The labels overlay drawn by the production SwiftUI view with the same camera, composited over the Metal frame.
    static func composite(_ frame: CGImage, scene: SpatialScene, camera: OrbitCamera, selected: SpatialID?) -> CGImage? {
        let vp = viewport
        let overlay = SpatialOverlay(scene: scene, camera: camera, selected: selected, showLabels: true)
            .frame(width: vp.width, height: vp.height)
        let r = ImageRenderer(content: overlay)
        r.scale = Double(frame.width) / vp.width
        guard let labels = r.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: frame.width, height: frame.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        ctx.draw(frame, in: rect)
        ctx.draw(labels, in: rect)
        return ctx.makeImage()
    }

    static func png(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    static func pixels(_ image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var out = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return out }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return out
    }

    /// Share of pixels clearly brighter than the background glow (geometry, tubes, labels).
    static func ink(_ px: [UInt8]) -> Double {
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where Int(px[i]) + Int(px[i + 1]) + Int(px[i + 2]) > 260 { n += 1 }
        return Double(n) / Double(px.count / 4)
    }

    static func record(_ name: String, _ data: Data) {
        Attachment.record(data, named: name + ".png")
        let b64 = data.base64EncodedString()
        var i = b64.startIndex, n = 0
        while i < b64.endIndex {
            let end = b64.index(i, offsetBy: 4_000, limitedBy: b64.endIndex) ?? b64.endIndex
            print("SPATIAL-PNG \(name) \(n) \(b64[i..<end])")
            i = end; n += 1
        }
    }

    @Test("The default Metal library holds the 3D shaders and every pipeline builds")
    func pipelinesFromDefaultLibrary() throws {
        _ = try Self.renderer()
    }

    @Test("Fixture at yaw 0°, 90°, 180°, 270°, 360°: real frames, identical after one revolution, labels on and off")
    func orbitFrames() throws {
        let r = try Self.renderer()
        let scene = try Self.scene()
        let selected = scene.snapshot.selected
        var frames: [Double: [UInt8]] = [:]
        for yaw in [0.0, 90, 180, 270, 360] {
            let cam = Self.camera(yawDegrees: yaw)
            let frame = try #require(r.image(scene: scene, camera: cam, viewport: Self.viewport, scale: 2))
            #expect(frame.width == 2072 && frame.height == 1230)
            let px = Self.pixels(frame)
            frames[yaw] = px
            #expect(Self.ink(px) > 0.01, "yaw \(yaw): blank frame (ink \(Self.ink(px)))")
            if let data = Self.png(frame) { Self.record("orbit-\(Int(yaw))-labels-off", data) }
            let labelled = try #require(Self.composite(frame, scene: scene, camera: cam, selected: selected))
            #expect(Self.ink(Self.pixels(labelled)) > Self.ink(px), "yaw \(yaw): labels added nothing")
            if let data = Self.png(labelled) { Self.record("orbit-\(Int(yaw))-labels-on", data) }
        }
        // One revolution returns the same picture (float noise at most in a few edge pixels).
        let a = frames[0] ?? [], b = frames[360] ?? []
        var differing = 0
        for i in stride(from: 0, to: min(a.count, b.count), by: 4) where abs(Int(a[i]) - Int(b[i])) > 8 { differing += 1 }
        #expect(differing < a.count / 4 / 1000, "\(differing) pixels differ after one revolution")
        var turned = 0
        let side = frames[90] ?? []
        for i in stride(from: 0, to: min(a.count, side.count), by: 4) where abs(Int(a[i]) - Int(side[i])) > 8 { turned += 1 }
        #expect(turned > a.count / 4 / 20, "the 90° frame barely differs from 0°")
    }

    @Test("Empty stage (no snapshot): the grid and background only, never a crash")
    func emptyStage() throws {
        let r = try Self.renderer()
        let frame = try #require(r.image(scene: nil, camera: .home, viewport: Self.viewport, scale: 1))
        #expect(Self.ink(Self.pixels(frame)) < 0.01)
        #expect(r.image(scene: nil, camera: .home, viewport: SpatialViewport(width: 0, height: 10)) == nil)
    }

    @Test("Picking returns the glyph under the point (frame-local number → the snapshot's ID), 0 on empty space")
    func picking() throws {
        let r = try Self.renderer()
        let scene = try Self.scene()
        let cam = OrbitCamera.home
        for n in scene.snapshot.nodes {
            let centre = try #require(scene.centres[n.id])
            let p = try #require(cam.project(centre, in: Self.viewport))
            let hit = r.pick(scene: scene, camera: cam, viewport: Self.viewport, at: CGPoint(x: p.x, y: p.y))
            // The centre of a wire glyph is its small centre sphere; every glyph is solid at its centre.
            #expect(scene.id(forPick: hit) == n.id, "\(n.id): picked \(scene.id(forPick: hit)?.rawValue ?? "nothing")")
        }
        #expect(r.pick(scene: scene, camera: cam, viewport: Self.viewport, at: CGPoint(x: 3, y: 3)) == 0)
        #expect(r.pick(scene: scene, camera: cam, viewport: Self.viewport, at: CGPoint(x: -5, y: 3)) == 0)
    }

    @Test("The compact (iPhone) width class and the received state render too")
    func compactAndReceived() throws {
        let r = try Self.renderer()
        let vp = SpatialViewport(width: 380, height: 410)
        let scene = try Self.scene(compact: true, state: .received)
        let frame = try #require(r.image(scene: scene, camera: .home, viewport: vp, scale: 3))
        #expect(Self.ink(Self.pixels(frame)) > 0.01)
        if let data = Self.png(frame) { Self.record("iphone-home-received", data) }
    }

    // MARK: Case map UI 2026-12-20

    @Test("Labels stay 10 points inside the edges and keep off the compass and the touch buttons where the scoring allows")
    func labelsAvoidReservedControls() throws {
        let scene = try Self.scene()
        let vp = Self.viewport
        let measure: (String, Bool) -> Double = { t, title in Double(t.count) * (title ? 8 : 6.5) }
        func overlap(_ labels: [SpatialLabel], _ reserved: [CGRect]) -> Double {
            labels.filter { !$0.highlighted }.reduce(0) { sum, l in
                sum + reserved.reduce(0) { $0 + SpatialLabelLayout.area($1.intersection(l.rect)) }
            }
        }
        for drop in [0.0, SpatialMapView<EmptyView>.touchCompassDrop] {
            let reserved = SpatialOverlay.reserved(vp, compassDrop: drop)
            #expect(reserved.contains { $0.minX == vp.width - 88 && $0.minY == drop && $0.width == 88 })
            #expect(reserved.count == (drop > 0 ? 2 : 1))
            for yaw in [0.0, 90, 180, 270] {
                let cam = Self.camera(yawDegrees: yaw)
                let before = SpatialLabelLayout.layout(scene: scene, camera: cam, viewport: vp, selected: nil, showAll: true, measure: measure)
                let after = SpatialLabelLayout.layout(scene: scene, camera: cam, viewport: vp, selected: nil, showAll: true,
                                                      reserved: reserved, measure: measure)
                #expect(!after.isEmpty, "yaw \(yaw): labels drawn")
                #expect(overlap(after, reserved) <= overlap(before, reserved), "yaw \(yaw), drop \(drop): labels moved under the controls")
                for l in after {
                    #expect(l.rect.minX >= SpatialLabelLayout.edgeInset - 0.001 && l.rect.maxX <= vp.width - SpatialLabelLayout.edgeInset + 0.001,
                            "yaw \(yaw): \(l.title) at \(l.rect)")
                    #expect(l.rect.minY >= SpatialLabelLayout.edgeInset - 0.001 && l.rect.maxY <= vp.height - SpatialLabelLayout.edgeInset + 0.001,
                            "yaw \(yaw): \(l.title) at \(l.rect)")
                }
            }
        }
        // A compact (phone) view has no compass: nothing reserved unless the touch buttons are.
        #expect(SpatialOverlay.reserved(SpatialViewport(width: 380, height: 600), compassDrop: 0).isEmpty)
    }

    @Test("A full-window Mac map shows the selection beside the scene from 940 points; never in a case window or on touch")
    func inspectorBesideThreshold() {
        typealias V = SpatialMapView<EmptyView>
        #expect(V.inspectorMinWidth == 940)
        #expect(!V.showsInspectorBeside(fullWindow: true, width: 939, chrome: .standard))
        #expect(V.showsInspectorBeside(fullWindow: true, width: 940, chrome: .standard))
        #expect(!V.showsInspectorBeside(fullWindow: false, width: 1600, chrome: .standard))
        #expect(!V.showsInspectorBeside(fullWindow: true, width: 1600, chrome: .touch))
    }
}

#endif