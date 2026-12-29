//
//  LocalizationLayoutRenderTests.swift
//  KalsmritikoshTests
//
//  CS3 part A (owner instructions 2026-12-10, Language and Country §5.5; Deep Engineering §8.4): the case workspace — the
//  case header with its context line, the map toolbar, the map and its footer — and the inspector of a selected item, drawn
//  off-screen at the recorded 1,100 × 720-point window size in English, German (long labels), Hindi (Devanagari) and both
//  Chinese scripts, at the default text size and a larger one. Drawn as PersonaWalkCaseTests / CaseMapStoryRenderTests
//  draw (an NSHostingView in a borderless window that is never shown), with the interface language set the way a render
//  can set it: SwiftUI's locale for the literal texts and the task-local `L10n.withLanguage` for the words the models
//  build. The run loop is turned inside that scope, so every update of the view speaks the language being drawn, and the
//  case map is read inside it (its lane titles, kinds and states are made when it is read). Limit: the case window's own
//  map loader runs on the main actor, which the scoped render holds, so the "workspace" pictures show the header, the
//  context line and the case buttons over a map that is still loading; the map, its toolbar, footer and inspector are in
//  the "inspector" pictures. Each picture is attached to the result (export with
//  `xcrun xcresulttool export attachments`); the copies kept in docs/evidence/localization-2026-12-10/ were looked at.
//  A lawyer's matter on a synthetic temporary ledger; nothing of the person's.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("CS3 — the case workspace and inspector in long German, Devanagari and CJK, at two text sizes", .serialized)
struct LocalizationLayoutRenderTests {

    static let width: CGFloat = 1100, height: CGFloat = 720
    static let languages: [AppLanguage] = [.en, .de, .hi, .zhHans, .zhHant]
    /// The recorded size at the default text size, the same at a larger Dynamic Type size, and a narrower window (900 pt).
    /// On macOS the larger Dynamic Type size did not change the drawn text in the 2026-12-10 renders (SwiftUI's macOS text
    /// styles do not follow the environment's size), so the narrow window is what puts long labels under pressure.
    static let variants: [(String, DynamicTypeSize, CGFloat)] = [("default", .large, 1100), ("larger", .xxxLarge, 1100), ("narrow", .large, 900)]

    /// Draws `view` at `width` × `height` (default 1100 × 720) in `lang` and `size`; attaches NAME.png; returns the picture's ink (non-white pixels).
    static func draw<V: View>(_ name: String, _ view: V, lang: AppLanguage, size: DynamicTypeSize, width: CGFloat = width, height: CGFloat = height,
                              settle: Int = 16, state: AppState) throws -> Int {
        try L10n.withLanguage(lang) {
            let root = view
                .defaultAppStorage(AppDefaults.store)
                .environment(state)
                .environment(\.locale, lang.locale)
                .environment(\.dynamicTypeSize, size)
                .frame(width: width, height: height, alignment: .topLeading)
            let host = NSHostingView(rootView: root)
            let frame = NSRect(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.frame = frame
            // Turn the run loop here, inside the language's scope, so the view's updates and its loading task speak it.
            for _ in 0..<settle {
                host.layoutSubtreeIfNeeded()
                let until = Date().addingTimeInterval(0.2)
                while Date() < until { _ = RunLoop.main.run(mode: .default, before: until) }
            }
            host.layoutSubtreeIfNeeded()
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.contentView = nil
            window.close()
            let flat = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(frame.width), pixelsHigh: Int(height), bitsPerSample: 8,
                                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                     bytesPerRow: 0, bitsPerPixel: 0))
            let ctx = try #require(NSGraphicsContext(bitmapImageRep: flat))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = ctx
            NSColor.white.setFill()
            frame.fill()
            rep.draw(in: frame)
            NSGraphicsContext.restoreGraphicsState()
            if let png = flat.representation(using: .png, properties: [:]) { Attachment.record(png, named: name + ".png") }
            var ink = 0
            for y in stride(from: 0, to: flat.pixelsHigh, by: 3) {
                for x in stride(from: 0, to: flat.pixelsWide, by: 3) {
                    if let c = flat.colorAt(x: x, y: y), c.redComponent + c.greenComponent + c.blueComponent < 2.85 { ink += 1 }
                }
            }
            return ink
        }
    }

    @Test("The matter's workspace (header, context line, map toolbar, map, footer) and the inspector draw in 5 languages × 2 text sizes, in each language's own words")
    func workspaceAndInspector() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.lawyer)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        // The matter's professional context: an Indian court-linked matter (the owner's pilot example).
        if let cases = rig.state.caseContexts {
            _ = try? await cases.confirmLegacy(caseID: rig.caseID, proposal: CaseContextTests.contextA, actor: "Ada")
        }
        PersonaWalkCaseTests.preset(rig, tab: nil)
        // The inspector: a model loaded the way the case window loads it, with one item selected.
        let model = CaseFileModel(caseID: rig.caseID, workspaceID: rig.workspaceID)
        await model.load(rig.state)
        let service = try #require(CaseMapServiceFactory.map(rig.state))
        await model.map.refresh(service)
        let snapshot = try #require(model.snapshot)
        let first = try #require(model.map.projection?.nodes.first?.id)
        var drawn: [String: Int] = [:]
        for lang in Self.languages {
            for (variant, size, width) in Self.variants {
                let tag = "\(lang.rawValue)-\(variant)"
                // The map's words (lanes, kinds, states) are made when it is read: read it in the language being drawn.
                await L10n.withLanguage(lang) { await model.map.refresh(service) }
                model.map.select(.node(first))
                drawn["workspace-\(tag)"] = try Self.draw("cs3-workspace-\(tag)",
                                                          CaseFileView(caseID: rig.caseID, workspaceID: rig.workspaceID, onBack: {}),
                                                          lang: lang, size: size, width: width, settle: 30, state: rig.state)
                drawn["inspector-\(tag)"] = try Self.draw("cs3-inspector-\(tag)",
                                                          CaseMapWorkspaceView.pinned(model: model, s: snapshot).environment(model),
                                                          lang: lang, size: size, width: width, state: rig.state)
            }
        }
        for (name, ink) in drawn { #expect(ink > 4_000, "\(name) drew almost nothing (\(ink))") }
        #expect(drawn.count == 30)
        // The words the models build follow the language drawn (spot check against the catalogue).
        for lang in Self.languages where lang != .en {
            let words = L10n.withLanguage(lang) { ShellWords.for(.lawyer) }
            #expect(words.casesTitle != "Matters" && words.searchCaseLabel != "Search matter evidence", "\(lang)")
        }
    }
}

#endif