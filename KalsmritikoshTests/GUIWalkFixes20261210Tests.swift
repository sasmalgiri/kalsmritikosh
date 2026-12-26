//
//  GUIWalkFixes20261210Tests.swift
//  KalsmritikoshTests
//
//  GUI walk 2026-12-10 (map story routes on the Debug build, 1,100 × 720 pt window): the map had about 250 pt under the
//  header, opened at outline zoom, carried up to six notes over its cards, replayed a case with nothing dated as one
//  step, drew a template's unwritten issue as a real question, drew one name twice, and printed narrow lanes' titles
//  over each other. These check the fixes that do not need a window.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("GUI walk 2026-12-10 — the map in a short window")
struct GUIWalkFixes20261210Tests {

    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test("The notes about the view: the display limits first, one id each; none when there is nothing to say")
    func viewNotes() {
        let notes = CaseMapCanvas.viewNotes(overCap: nil, heldBack: "held", clusters: "bubbles", bundles: "zoomed", offScreen: "outside",
                                            foundNames: "names", ledgerNotes: ["a", "b"])
        #expect(notes.map(\.id) == ["linesHeldBack", "clusters", "bundles", "offScreen", "foundNames", "ledgerNote0", "ledgerNote1"])
        #expect(notes.first?.isLimit == true)
        #expect(notes.dropFirst().allSatisfy { !$0.isLimit })
        #expect(CaseMapCanvas.viewNotes(overCap: nil, heldBack: nil, clusters: nil, bundles: nil, offScreen: nil, foundNames: nil, ledgerNotes: []).isEmpty)
    }

    @Test("The map opens no smaller than the zoom where cards show their titles and lines are drawn one by one")
    func openingZoomIsReadable() {
        #expect(CaseMapZoomDetail.level(CaseMapCanvas.openingMinScale) == .compact)
        #expect(CaseMapZoomDetail.level(CaseMapCanvas.openingMinScale - 0.2) == .outline)
    }

    @Test("A short window folds the map's header; Draw the story stays in the one row (Case tools is the case header's menu); the details open again")
    func shortWindowFoldsTheHeader() throws {
        let view = try Self.source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(CaseMapWorkspaceView.shortWorkspaceHeight >= 800)
        #expect(view.contains("if compactChrome {") && view.contains("drawStoryButton"))
        // Case toolbar 2026-12-20: one Tools menu, in the case header, at every window height.
        let file = try Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(file.contains("private var toolsMenu: some View") && file.contains("accessibilityIdentifier(\"case.map.tools\")"))
        #expect(!view.contains("accessibilityIdentifier(\"case.map.tools\")"), "no second Tools menu in the map's header")
        #expect(view.contains("\"Case details\"") && view.contains("accessibilityIdentifier(\"case.map.details\")"))
        #expect(view.contains("if firstUse && !compactChrome { firstUseCard }"))
    }

    @Test("Replay is unavailable, with its reason, when nothing on the map has a date; the link handle takes presses near it")
    func replayAndHandle() throws {
        let bar = try Self.source("Kalsmritikosh/UI/CaseMapStoryViews.swift")
        #expect(bar.contains("map.replayHasDates ? nil"))
        #expect(CaseMapCanvas.handleGrabRadius >= CaseMapCanvas.handleRadius * 2)
    }

    @Test("A template's unwritten issue is drawn as not written yet; one name found twice is one card; lane titles stay in their lane")
    func mapWords() throws {
        let projection = try Self.source("Kalsmritikosh/Investigate/CaseFile/CaseMapProjection.swift")
        #expect(projection.contains("CaseFileDocuments.isUnwrittenTemplateIssue(a, in: s)") && projection.contains("— first issue: write it in Plan"))
        let rules = try Self.source("Kalsmritikosh/Investigate/CaseFile/CaseMapStoryRules.swift")
        #expect(rules.contains("seenNames.insert(normalizedName($0.0.name)).inserted"))
        let canvas = try Self.source("Kalsmritikosh/UI/CaseMapCanvas.swift")
        #expect(canvas.contains("ctx.clip(to: Path(CGRect(x: r.minX, y: r.minY, width: max(0, r.width - 6 * s)"))
    }
}
