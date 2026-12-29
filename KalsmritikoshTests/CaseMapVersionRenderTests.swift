//
//  CaseMapVersionRenderTests.swift
//  KalsmritikoshTests
//
//  Map history (owner 2026-12-10) — the on-map diff drawn off-screen, as CaseMapStoryRenderTests does (the AppState the app
//  boots on a temporary ledger, the live map service, the real canvas in a borderless window never shown), attached to the
//  result at 860 × 620 px. The investigator's walked case gets a version, then a burst of work — a question added, a line
//  withdrawn, a note retracted, the first question decided, two cards moved — and a second version; the second is opened with
//  what changed from the first drawn on it. The picture must carry green (added), red (withdrawn ghosts) and amber (changed).
//  Also measured: how big a version is (its recorded JSON), on this case and on a case with 300 more items.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map history — the changes drawn on the map, and how big a version is", .serialized)
struct CaseMapVersionRenderTests {

    /// Pixels close to a colour (sRGB components 0…1), sampled every other pixel.
    static func pixels(_ rep: NSBitmapImageRep, _ test: (Double, Double, Double) -> Bool) -> Int {
        var n = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if test(c.redComponent, c.greenComponent, c.blueComponent) { n += 1 }
            }
        }
        return n
    }

    @Test("The diff on the map: a version opened with what changed since the one before — green added, red withdrawn ghosts, amber changed, moved cards with an arrow, and the legend")
    func diffOnTheMap() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        try await CaseMapStoryRenderTests.addDocumentPeople(rig)
        let db = try #require(rig.state.database), file = try #require(rig.state.caseFiles).file
        let service = try #require(CaseMapServiceFactory.map(rig.state))
        let history = CaseHistoryService(database: db, map: service)
        let c = rig.caseID
        let model = try await CaseMapStoryRenderTests.model(rig.state, caseID: c)
        let p0 = try #require(model.projection)
        let question = try #require(p0.nodes.first { $0.id.kind == .allegation })
        let person = try #require(p0.nodes.first { $0.id.kind == .person && $0.title == "Vikram Rao" })
        let note = try #require(p0.nodes.first { $0.id.kind == .journal && $0.title.contains("April statement") })
        let link = try await service.repository.addLink(caseID: c, type: .supports, from: person.id, to: question.id, rationale: "He approved the second payment", actor: "Ada")
        _ = await service.load(caseID: c, generation: 2)
        let v1 = try await history.record(caseID: c, kind: .manual, actor: "Ada")
        // The burst of work.
        _ = try await file.addAllegation(caseID: c, text: "Who approved the second payment?", actor: "Ada")
        try await service.repository.withdrawLink(caseID: c, id: link, reason: "He signed, he did not approve", actor: "Ada")
        try await file.retractJournal(caseID: c, id: try #require(UUID(uuidString: note.id.recordID)), actor: "Ada")
        try await file.decide(allegationID: try #require(UUID(uuidString: question.id.recordID)), caseID: c, disposition: .inconclusive, rationale: "Waiting for the April statement", actor: "Ada")
        let layout = try await service.repository.layout(caseID: c)
        var moves: [CaseMapNodeID: CaseMapPlacement] = [:]
        // Two cards that are drawn on their own (not inside a collapsed group): the other person and the task.
        let shown = Set(model.result?.shown ?? [])
        let movable = p0.nodes.filter { shown.contains($0.id) && ($0.title == "Asha Rao" || $0.id.kind == .task) }.map(\.id)
        for id in movable.prefix(2) {
            if let p = layout[id] { moves[id] = CaseMapPlacement(point: CaseMapPoint(x: p.point.x + 160, y: p.point.y + 150), pinned: p.pinned) }
        }
        #expect(moves.count == 2, "two cards drawn on their own to move")
        try await service.repository.savePlacements(caseID: c, moves, actor: "Ada")
        let v2 = try #require(await history.recordAutomaticIfChanged(caseID: c, actor: "Ada"))
        #expect(v2.parentID == v1.id)
        // Open the second version with its changes on the map.
        model.versions = try await history.versions(caseID: c)
        let i = try #require(model.versions.firstIndex { $0.id == v2.id })
        await model.openVersion(i, history: history)
        model.diffBase = .parent
        model.showDiff(model.diffFor(i))
        let d = try #require(model.diff)
        #expect(d.count(.added) >= 1 && d.count(.withdrawn) >= 2 && d.count(.changed) >= 1 && d.count(.moved) == moves.count, "\(d.summary)")
        let r = try #require(model.result)
        if let fit = CaseMapCanvas.fitAll(model, result: r, width: Double(CaseMapStoryRenderTests.width), height: Double(CaseMapStoryRenderTests.height)) {
            model.setViewport(fit)
        }
        let rep = try await CaseMapStoryRenderTests.draw("map-history-diff", model, state: rig.state)
        let green = Self.pixels(rep) { r, g, b in g > 0.4 && g > r + 0.18 && g > b + 0.1 }
        let red = Self.pixels(rep) { r, g, b in r > 0.6 && r > g + 0.3 && r > b + 0.3 }
        let amber = Self.pixels(rep) { r, g, b in r > 0.6 && g > 0.25 && g < 0.6 && b < 0.25 }
        #expect(green > 40 && red > 20 && amber > 20, "green \(green), red \(red), amber \(amber)")
        let words = "diff: \(d.summary); version trigger: \(v2.trigger?.summary ?? "-"); pixels green \(green), red \(red), amber \(amber)"
        print("MAP-HISTORY-RENDER \(words)")
        Attachment.record(Data(words.utf8), named: "map-history-diff.txt")
        // How big a version is on this case.
        for v in [v1, v2] {
            let bytes = try #require(try await db.query("SELECT length(payload_json), length(manifest_json), length(coalesce(trigger_json, '')) FROM case_checkpoints WHERE id = ?;", [.uuid(v.id)]).first)
            let line = "version \(v.id.uuidString.prefix(8)): \(v.nodeCount) items, \(v.linkCount) lines — content \(bytes.int(0) ?? 0) bytes, manifest \(bytes.int(1) ?? 0), trigger \(bytes.int(2) ?? 0)"
            print("MAP-HISTORY-SIZE investigator case \(line)")
            Attachment.record(Data(line.utf8), named: "map-history-size-\(v.id.uuidString.prefix(8)).txt")
        }
        await rig.state.shutdown()
    }

    @Test("How big a version is with 300 more items (notes and chronology entries): the recorded JSON per version and per item")
    func versionSize() async throws {
        let r = try await CaseMapVersionHistoryTests.make()
        let small = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        for i in 0..<150 {
            _ = try await r.f.file.addJournal(caseID: r.caseID, kind: .note, text: "Note \(i): the supplier's second invoice was discussed with the accounts team.",
                                              eventDate: nil, evidenceRef: nil, actor: "Ada")
            _ = try await r.f.file.addJournal(caseID: r.caseID, kind: .chronology, text: "Payment \(i) of INR 10,000 recorded on the statement.",
                                              eventDate: Date(timeIntervalSince1970: 1_772_000_000 + Double(i) * 86_400), evidenceRef: r.rig.a.version.uuidString, actor: "Ada")
        }
        let big = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        var lines: [String] = []
        for v in [small, big] {
            let bytes = Int(try await r.db.query("SELECT length(payload_json) FROM case_checkpoints WHERE id = ?;", [.uuid(v.id)]).first?.int(0) ?? 0)
            lines.append("\(v.nodeCount) items, \(v.linkCount) lines: \(bytes) bytes (\(bytes / max(1, v.nodeCount + v.linkCount)) per item or line)")
        }
        let words = "MAP-HISTORY-SIZE synthetic case — " + lines.joined(separator: "; ")
        print(words)
        Attachment.record(Data(words.utf8), named: "map-history-size-synthetic.txt")
        #expect(big.nodeCount >= small.nodeCount + 300)
    }
}

#endif