//
//  CaseMapStoryRenderP8Tests.swift
//  KalsmritikoshTests
//
//  Map story P8 pictures, drawn off-screen as CaseMapStoryRenderTests draws P1–P7 (the AppState the app boots on a temporary
//  ledger, the live map service, the real CaseMapCanvas in a window that is never shown; attached at 860 px, composited on
//  white — `xcrun xcresulttool export attachments`):
//  • map-story-p8-family — a genealogist's research case: the Family tree it opens on, three generations from parent and
//    spouse lines drawn by hand with the register entries they rest on, and a third parent named by a census shown with a red ✕;
//  • map-story-p8-family-hover — the same, with a parent line's card (its source) beside the pointer;
//  • map-story-p8-outline-bundles — the investigator's Story zoomed right out: one line between lanes, with how many (×n).
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P8 — the family tree and the zoomed-out bundles, off-screen", .serialized)
struct CaseMapStoryRenderP8Tests {

    typealias R = CaseMapStoryRenderTests

    struct FamilyCase {
        let state: AppState
        let caseID: UUID
        let temp: URL
        let people: [String: CaseMapNodeID]
    }

    static let register = "Baptisms 1871. 2 April: John, son of Thomas Mills and Ann Reid, labourer, of Low Street. 9 June: Jane, daughter of Thomas Mills and Ann Reid. Marriages 1846: Thomas Mills, son of William Mills and Mary Mills, to Ann Reid. Marriages 1819: William Mills to Mary Hart."
    static let census = "Census 1881, Low Street. John Mills, 10, son of Arthur Pike, head of household."

    /// A research case: seven people, parent and spouse lines with the entries they rest on, a census naming another father.
    static func familyCase() async throws -> FamilyCase {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("map-story-p8-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        let db = try #require(state.database), cases = try #require(state.investigationCases), file = try #require(state.caseFiles).file
        let ws = UUID(), now = Date()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("Research cases"), .date(now), .date(now)])
        let c = try await cases.createCase(workspaceID: ws, title: "Is John Mills the son of Ann Reid?", actor: "Ada", at: now).id
        PersonaJobsModel.rememberPersona(WorkPersona.genealogist.applicationID, for: c)
        let reg = try await CaseFileTestSources.seedPassage(db, cases: cases, caseID: c, name: "baptism-register-st-marys-1871.pdf", text: register)
        let cen = try await CaseFileTestSources.seedPassage(db, cases: cases, caseID: c, name: "census-1881-low-street.pdf", text: census)
        var people: [String: CaseMapNodeID] = [:]
        for (key, name) in [("william", "William Mills"), ("mary", "Mary Mills"), ("thomas", "Thomas Mills"), ("ann", "Ann Reid"),
                            ("john", "John Mills"), ("jane", "Jane Mills"), ("arthur", "Arthur Pike")] {
            let id = try await file.addPerson(caseID: c, name: name, role: .other, entityID: nil, contact: nil, notes: nil, actor: "Ada")
            people[key] = CaseMapNodeID(caseID: c, kind: .person, id: id)
        }
        _ = try await file.addJournal(caseID: c, kind: .chronology, text: "John baptised at St Mary's", eventDate: StoryFixture.day("1871-04-02"),
                                      evidenceRef: reg.version.uuidString, quote: nil, actor: "Ada")
        let repo = CaseMapRepository(database: db)
        func src(_ doc: (version: UUID, object: UUID, blocks: [UUID]), _ name: String, _ quote: String) -> CaseMapSourceRef {
            CaseMapSourceRef(sourceVersionID: doc.version, objectID: doc.object, blockID: doc.blocks.first, documentName: name, quote: quote)
        }
        let regName = "baptism-register-st-marys-1871.pdf"
        for (t, a, b, q) in [(CaseMapLinkType.spouseOf, "william", "mary", "William Mills to Mary Hart"),
                             (.parentOf, "william", "thomas", "Thomas Mills, son of William Mills and Mary Mills"),
                             (.parentOf, "mary", "thomas", "Thomas Mills, son of William Mills and Mary Mills"),
                             (.spouseOf, "thomas", "ann", "Thomas Mills, son of William Mills and Mary Mills, to Ann Reid"),
                             (.parentOf, "thomas", "john", "John, son of Thomas Mills and Ann Reid"),
                             (.parentOf, "ann", "john", "John, son of Thomas Mills and Ann Reid"),
                             (.parentOf, "thomas", "jane", "Jane, daughter of Thomas Mills and Ann Reid"),
                             (.parentOf, "ann", "jane", "Jane, daughter of Thomas Mills and Ann Reid")] {
            _ = try await repo.addLink(caseID: c, type: t, from: try #require(people[a]), to: try #require(people[b]), rationale: "as the register records it",
                                       source: src(reg, regName, q), actor: "Ada")
        }
        _ = try await repo.addLink(caseID: c, type: .parentOf, from: try #require(people["arthur"]), to: try #require(people["john"]),
                                   rationale: "the 1881 census names another father", source: src(cen, "census-1881-low-street.pdf", "John Mills, 10, son of Arthur Pike"),
                                   actor: "Ada")
        return FamilyCase(state: state, caseID: c, temp: temp, people: people)
    }

    @Test("P8: the genealogist's Family tree — parents above children, spouses side by side, sources on the lines, the census's other father with a red ✕")
    func familyTree() async throws {
        let fc = try await Self.familyCase()
        defer { PersonaWalkCaseTests.forget(fc.caseID); try? FileManager.default.removeItem(at: fc.temp) }
        let model = try await R.model(fc.state, caseID: fc.caseID, story: true, height: R.storyHeight)
        #expect(model.isStoryView && model.storyKind == .familyTree, "the genealogist opens on the Family tree")
        let story = try #require(model.story)
        let p = try #require(model.projection)
        let family = try #require(story.lanes.first { $0.id == "lane:family" })
        #expect(family.title.contains(CaseMapStoryLayout.familyRule) && family.members.count == 7)
        let parents = p.links.filter { $0.type == .parentOf }
        #expect(parents.count == 7 && parents.allSatisfy { !$0.sources.isEmpty })
        for l in parents {
            let a = try #require(story.placements[l.from]?.point), b = try #require(story.placements[l.to]?.point)
            #expect(a.y < b.y, "\(p.node(l.from)?.title ?? "?") above \(p.node(l.to)?.title ?? "?")")
        }
        let john = try #require(fc.people["john"])
        #expect(story.badges[john] == "Parents conflict — both shown" && story.conflicts.map(\.item) == [john])
        let rep = try await R.draw("map-story-p8-family", model, state: fc.state, height: R.storyHeight)
        #expect(R.colouredPixels(rep) > 300)
        let withInk = parents.filter { R.linePixels(rep, model: model, $0) >= 3 }
        #expect(withInk.count * 2 >= parents.count, "\(withInk.count) of \(parents.count) parent lines have ink")
        let rows = Dictionary(grouping: family.members) { story.placements[$0]?.point.y ?? 0 }.keys.count
        let words = "genealogist: layout \(model.storyKind.title); \(p.nodes.count) items, \(p.links.count) lines; family lane \(family.members.count) people in \(rows) rows; "
            + "parent lines \(parents.count) (\(withInk.count) with ink), spouse lines \(p.links.filter { $0.type == .spouseOf }.count); conflicts \(story.conflicts.count); "
            + "lanes " + story.lanes.map { "\($0.title) (\($0.members.count))" }.joined(separator: ", ")
        print("MAP-STORY-P8 \(words)")
        Attachment.record(Data(words.utf8), named: "map-story-p8-family.txt")

        // The card of a parent line: where it is said (the register's words), beside the pointer.
        let line = try #require(parents.first { $0.from == fc.people["ann"] && $0.to == john })
        let card = CaseMapHoverCard.link(line, in: p)
        #expect(card.line("Sources")?.contains("John, son of Thomas Mills and Ann Reid") == true)
        model.hovered = .link(line.id)
        let a = try #require(model.displayPlacements[line.from]?.point), b = try #require(model.displayPlacements[line.to]?.point)
        let mid = model.viewport().toScreen(CaseMapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
        model.hoverPoint = CGPoint(x: mid.x, y: mid.y)
        let hover = try await R.draw("map-story-p8-family-hover", model, state: fc.state, height: R.storyHeight)
        #expect(R.colouredPixels(hover) > 100)
        await fc.state.shutdown()
    }

    @Test("P8: the investigator's Story zoomed right out — one line between lanes with how many (×n), no single lines")
    func outlineBundles() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        try await R.addDocumentPeople(rig)
        let model = try await R.model(rig.state, caseID: rig.caseID, story: true, height: R.storyHeight)
        let fit = model.viewport()
        // Zoomed out to the outline level, around the middle of the fitted picture.
        let scale = 0.26
        let cx = fit.originX + Double(R.width) / fit.scale / 2, cy = fit.originY + Double(R.storyHeight) / fit.scale / 2
        model.setViewport(CaseMapViewport(scale: scale, originX: cx - Double(R.width) / scale / 2, originY: cy - Double(R.storyHeight) / scale / 2))
        #expect(CaseMapZoomDetail.level(model.viewport().scale) == .outline)
        let p = try #require(model.projection), r = try #require(model.result), story = try #require(model.story)
        var laneOf: [CaseMapNodeID: String] = [:]
        for lane in story.lanes { for m in lane.members where laneOf[m] == nil { laneOf[m] = lane.id } }
        let links = r.links.compactMap { p.link($0) }
        let scene = CaseMapScale.scene(links, detail: .outline, area: { laneOf[$0] ?? "item:" + $0.key })
        #expect(!scene.bundles.isEmpty && scene.lines.isEmpty)
        #expect(scene.bundles.reduce(0) { $0 + $1.count } <= links.count)
        let rep = try await R.draw("map-story-p8-outline-bundles", model, state: rig.state, height: R.storyHeight)
        #expect(R.colouredPixels(rep) > 50)
        let words = "investigator Story at scale \(scale) (outline): \(links.count) lines in the view become \(scene.bundles.count) bundles — "
            + scene.bundles.map { "\($0.from) ↔ \($0.to) \($0.label)" }.joined(separator: "; ")
        print("MAP-STORY-P8 \(words)")
        Attachment.record(Data(words.utf8), named: "map-story-p8-outline-bundles.txt")
        await rig.state.shutdown()
    }
}

#endif