//
//  SpatialGlyphPickTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Owner 2026-12-17 (simulator walk): a tap on a record's glyph must select it on the iPhone as on the Mac. The GPU pick
//  path (pick patch → SpatialPicking.resolve) at a phone's pixel scale (3×) and a compact viewport, on a small live-like
//  snapshot (no fixture file), framed as the phone frames it.
//

import CoreGraphics
#if os(iOS)
import MetalKit
import UIKit
#endif
import Foundation
import simd
import SwiftUI
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@MainActor
@Suite("3D map: a tap on a record's glyph selects it (GPU pick, phone scale)", .serialized)
struct SpatialGlyphPickTests {

    @Test("Each record's glyph centre selects that record at 3× in a compact viewport, framed as on the phone")
    func glyphCentreSelects() throws {
        let renderer: SpatialRenderer
        switch SpatialRenderer.make() {
        case .success(let r): renderer = r
        case .failure(let f): throw f
        }
        let kinds: [SpatialKind] = [.document, .question, .person, .event]
        let nodes = kinds.enumerated().map { i, k in
            SpatialNode(id: SpatialID(caseID: "c", originType: "record", recordID: "r\(i)"), kind: k, title: "Record \(i)", subtitle: "",
                        state: .established, origins: [], placement: SpatialPlacement(u: Double(i) * 150 - 225, v: Double(i % 2) * 90, depth: 0),
                        radius: 34)
        }
        let snap = try SpatialSnapshot(scope: ScopeToken(caseID: "c", revision: "r", permissionEpoch: 1, filterGeneration: 1), nodes: nodes, links: [])
        let vp = SpatialViewport(width: 402, height: 700)
        let scene = SpatialScene.build(snap, compact: true, spread: 1, generation: 4242)
        let cam = SpatialArrange.framing(nodes, spread: 1, in: vp)
        var missed: [String] = []
        for n in nodes {
            let c = try #require(scene.centres[n.id])
            let p = try #require(cam.project(c, in: vp))
            let patch = try #require(renderer.pickPatch(scene: scene, camera: cam, viewport: vp, at: CGPoint(x: p.x, y: p.y), scale: 3))
            let got = SpatialPicking.resolve(patch, sceneGeneration: scene.generation, sceneIdentity: scene.identity, idForPick: scene.id(forPick:))
            if got != .hit(n.id) { missed.append("\(n.title) at \(Int(p.x)),\(Int(p.y)): \(got); nonzero \(patch.values.filter { $0 != 0 }.count)") }
        }
        #expect(missed.isEmpty, "\(missed)")
    }

    @Test("The record menu opens beside the point, on screen, and never over the record's own label (iPhone walk 2026-12-17)")
    func menuAvoidsLabel() {
        typealias V = SpatialMapView<EmptyView>
        let area = CGSize(width: 402, height: 760), menu = CGSize(width: 260, height: 240)
        let free = V.menuOrigin(point: CGPoint(x: 100, y: 100), menu: menu, in: area, avoiding: nil)
        #expect(free == CGPoint(x: 108, y: 108))
        let label = CGRect(x: 90, y: 120, width: 160, height: 30)
        let moved = V.menuOrigin(point: CGPoint(x: 100, y: 100), menu: menu, in: area, avoiding: label)
        #expect(!CGRect(origin: moved, size: menu).intersects(label))
        #expect(CGRect(origin: moved, size: menu).maxY <= area.height - 8 && moved.y >= 8)
        // Near the bottom: the menu goes above the label instead.
        let low = CGRect(x: 90, y: 600, width: 160, height: 30)
        let up = V.menuOrigin(point: CGPoint(x: 100, y: 590), menu: menu, in: area, avoiding: low)
        #expect(!CGRect(origin: up, size: menu).intersects(low) && up.y + menu.height <= low.minY)
    }

    #if os(iOS)
    @Test("The live surface (coordinator + Metal view in a window) answers a glyph tap with that record")
    func surfacePathSelects() throws {
        let nodes = [SpatialKind.document, .question].enumerated().map { i, k in
            SpatialNode(id: SpatialID(caseID: "c", originType: "record", recordID: "s\(i)"), kind: k, title: "S\(i)", subtitle: "",
                        state: .established, origins: [], placement: SpatialPlacement(u: Double(i) * 200 - 100, v: 0, depth: 0), radius: 34)
        }
        let snap = try SpatialSnapshot(scope: ScopeToken(caseID: "c", revision: "r", permissionEpoch: 1, filterGeneration: 2), nodes: nodes, links: [])
        let scene = SpatialScene.build(snap, compact: true, spread: 1, generation: 4343)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 700))
        let co = OrbitSurfaceCoordinator(content: OrbitSurfaceContent(scene: scene, camera: .home), onFailure: { _ in }, onEvent: { _ in })
        let view = co.makeView()
        view.frame = window.bounds
        window.addSubview(view)
        window.makeKeyAndVisible()
        view.layoutIfNeeded()
        co.update(view, content: OrbitSurfaceContent(scene: scene, camera: .home))
        let vp = SpatialViewport(width: Double(view.bounds.width), height: Double(view.bounds.height))
        var report: [String] = ["bounds \(view.bounds.size) drawable \(view.drawableSize) scaleFactor \(view.contentScaleFactor)"]
        for n in nodes {
            let c = try #require(scene.centres[n.id])
            let p = try #require(OrbitCamera.home.project(c, in: vp))
            let patch = co.pickPatch(at: CGPoint(x: p.x, y: p.y))
            let got = patch.map { SpatialPicking.resolve($0, sceneGeneration: scene.generation, sceneIdentity: scene.identity, idForPick: scene.id(forPick:)) }
            report.append("\(n.title) → \(String(describing: got)) scale \(patch?.scale ?? -1) nonzero \(patch?.values.filter { $0 != 0 }.count ?? -1)")
            #expect(got == .hit(n.id), "\(report)")
        }
        print("GLYPH-PICK \(report)")
    }
    #endif
}
