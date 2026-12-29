//
//  AppThemeScreensTests.swift
//  KalsmritikoshTests
//
//  App theme 2026-12-20 — evidence pictures of the one theme (blue, white, cream, ocean) in Light and Dark, drawn
//  off-screen on a temporary ledger (never the person's own): the window shell (sidebar + Home), the case list, an open
//  case and the 3D map (the real Metal renderer). Each picture is written to the test host's temporary folder and also
//  printed base64 ("THEME-SHOT-B64 name n data") so a script can rebuild it into docs/evidence/app-theme-2026-12-20/.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import ImageIO
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("App theme pictures, Light and Dark", .serialized)
struct AppThemeScreensTests {

    static let outDir = FileManager.default.temporaryDirectory.appendingPathComponent("app-theme", isDirectory: true)

    static func emit(_ name: String, _ png: Data) throws {
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        try png.write(to: outDir.appendingPathComponent(name + ".png"))
        Attachment.record(png, named: name + ".png")
        let b64 = png.base64EncodedString()
        var i = b64.startIndex, n = 0
        while i < b64.endIndex {
            let end = b64.index(i, offsetBy: 4_000, limitedBy: b64.endIndex) ?? b64.endIndex
            print("THEME-SHOT-B64 \(name) \(n) \(b64[i..<end])")
            i = end; n += 1
        }
    }

    /// Draw `view` in an off-screen window of the given appearance; returns the share of non-background pixels drawn.
    static func draw<V: View>(_ name: String, _ view: V, state: AppState, dark: Bool, width: CGFloat, height: CGFloat) async throws -> Int {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.environment(state).defaultAppStorage(AppDefaults.store)
            .environment(\.colorScheme, dark ? .dark : .light)
            .frame(width: width, height: height, alignment: .topLeading))
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        host.appearance = appearance
        window.contentView = host
        host.frame = frame
        for _ in 0..<12 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(250))
        }
        host.layoutSubtreeIfNeeded()
        var drawn = 0
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            appearance?.performAsCurrentDrawingAppearance {
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? Self.emit(name, png)
                        drawn = png.count
                    }
                }
            }
            done.resume()
        }
        window.contentView = nil
        window.close()
        return drawn
    }

    @Test("Window shell, case list and an open case in Light and Dark")
    func screens() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("theme-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp); PersonaWalkShellTests.clear() }
        PersonaWalkShellTests.choose(.investigator)
        let state = try await PersonaWalkShellTests.boot(.investigator, in: temp)
        let cases = try #require(state.investigationCases)
        let wsRepo = try #require(state.workspaces)
        let ws = Workspace(title: "Supplier payments")
        try await wsRepo.upsert(ws)
        let open = try await cases.createCase(workspaceID: ws.id, title: "Was the supplier paid twice, and who approved it?", actor: "Ada", at: Date())
        for dark in [false, true] {
            let tag = dark ? "dark" : "light"
            #expect(try await Self.draw("mac-window-home-\(tag)", RootView(), state: state, dark: dark, width: 1240, height: 820) > 20_000)
            #expect(try await Self.draw("mac-cases-\(tag)", CasesView(), state: state, dark: dark, width: 1000, height: 640) > 10_000)
            #expect(try await Self.draw("mac-case-\(tag)", CaseFileView(caseID: open.id, workspaceID: open.workspaceID, onBack: {}),
                                        state: state, dark: dark, width: 1240, height: 820) > 10_000)
        }
        await state.shutdown()
    }

    @Test("The 3D map (INV-2041 received; glyphs and high detail) in Light and Dark")
    func spatial() throws {
        let r = try SpatialStudioSceneTests.renderer()
        let lib = SpatialStudioLibrary.bundled()
        let file = try SpatialFixture.load()
        let vp = SpatialViewport(width: 1280, height: 720)
        let snap = try SpatialFixture.snapshot(file, compact: false, state: .received, typed: true)
        let cam = SpatialArrange.framing(snap.nodes, spread: 1, in: vp)
        for (name, studio) in [("glyphs", nil), ("high-detail", lib)] as [(String, SpatialStudioLibrary?)] {
            for appearance in [SpatialAppearance.light, .dark] {
                let scene = SpatialScene.build(snap, compact: false, spread: 1, generation: 900, studio: studio, appearance: appearance)
                let image = try #require(r.image(scene: scene, camera: cam, viewport: vp, scale: 2))
                let data = NSMutableData()
                let dest = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
                CGImageDestinationAddImage(dest, image, nil)
                #expect(CGImageDestinationFinalize(dest))
                try Self.emit("3d-map-\(name)-\(appearance)", data as Data)
            }
        }
    }
}

#endif