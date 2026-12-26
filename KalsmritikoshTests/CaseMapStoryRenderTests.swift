//
//  CaseMapStoryRenderTests.swift
//  KalsmritikoshTests
//
//  Map story P1–P3 pictures (docs/MAP_STORY_DESIGN_2026-12-09.md, "Render" under P1, P2 and P3): the real case-map canvas
//  drawn off-screen, as CaseScreensRenderTests / PersonaWalkCaseTests do — the AppState the app boots on a temporary ledger,
//  the live map service, an NSHostingView in a borderless window that is never shown — and attached to the test result at
//  860 px, composited on white (`xcrun xcresulttool export attachments`). Each picture must have ink, colour (not only
//  grey) and line pixels between the cards a line joins (a pixel probe along the line). Cases: the walked matter
//  (P1), a lawyer's matter and an investigator's case with money, an approval and people read from the documents (P1–P2),
//  and the investigator's case with a hover card shown (P3, the hover set on the model — no launch argument).
//

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P1–P3 — the map drawn off-screen", .serialized)
struct CaseMapStoryRenderTests {

    static let width: CGFloat = 860, height: CGFloat = 620

    /// The canvas drawn at 860 × `height`, composited on white, attached as NAME.png; returns the flattened bitmap.
    /// `reduceMotion`: drawn as a person with Reduce Motion on sees it.
    static func draw(_ name: String, _ model: CaseMapWorkspaceModel, state: AppState, height: CGFloat = height,
                     reduceMotion: Bool = false) async throws -> NSBitmapImageRep {
        let p = try #require(model.projection), r = try #require(model.result)
        var canvas = CaseMapCanvas(map: model, projection: p, result: r, repository: nil, actor: "Ada")
        canvas.stillPicture = reduceMotion
        let view = canvas.defaultAppStorage(AppDefaults.store).environment(state).frame(width: width, height: height)
        let host = NSHostingView(rootView: view)
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.frame = frame
        for _ in 0..<6 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(200)) }
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        window.contentView = nil
        window.close()
        let flat = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let ctx = try #require(NSGraphicsContext(bitmapImageRep: flat))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        rep.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        if let png = flat.representation(using: .png, properties: [:]) { Attachment.record(png, named: name + ".png") }
        return flat
    }

    /// Pixels that are clearly coloured (not white, grey or black).
    static func colouredPixels(_ rep: NSBitmapImageRep) -> Int {
        var n = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let hi = max(c.redComponent, c.greenComponent, c.blueComponent), lo = min(c.redComponent, c.greenComponent, c.blueComponent)
                if hi - lo > 0.18 { n += 1 }
            }
        }
        return n
    }

    static func inked(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int, radius: Int = 2) -> Bool {
        for dy in -radius...radius {
            for dx in -radius...radius {
                guard let c = rep.colorAt(x: x + dx, y: y + dy)?.usingColorSpace(.sRGB) else { continue }
                if c.redComponent + c.greenComponent + c.blueComponent < 2.7 { return true }
            }
        }
        return false
    }

    /// How many probes along the line between two items' card edges (avoiding its label in the middle) find ink.
    static func linePixels(_ rep: NSBitmapImageRep, model: CaseMapWorkspaceModel, _ l: CaseMapLink) -> Int {
        guard let a = model.displayPlacements[l.from]?.point, let b = model.displayPlacements[l.to]?.point else { return 0 }
        let vp = model.viewport()
        let sa = vp.toScreen(a), sb = vp.toScreen(b)
        let c = CaseMapEdgeGeometry.curve(from: CaseMapPoint(x: sa.x, y: sa.y), to: CaseMapPoint(x: sb.x, y: sb.y),
                                          halfWidth: model.cardSize.width / 2 * vp.scale, halfHeight: model.cardSize.height / 2 * vp.scale)
        var hits = 0
        for t in [0.15, 0.22, 0.29, 0.36, 0.64, 0.71, 0.78, 0.85] {
            let p = c.point(t)
            if inked(rep, Int(p.x.rounded()), Int(p.y.rounded())) { hits += 1 }
        }
        return hits
    }

    /// The map model for a case, loaded through the live service, fitted to the picture: in the Overview (the P1–P3 pictures,
    /// kept as they were), or in the Story the case opens on (P6–P7).
    static func model(_ state: AppState, caseID: UUID, story: Bool = false, height: CGFloat = height) async throws -> CaseMapWorkspaceModel {
        let defaults = try #require(UserDefaults(suiteName: "map-story-render-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: caseID, workspace: CaseWorkspaceHolder(caseID: caseID, defaults: defaults))
        if !story { model.startOnOverview() }
        let service = try #require(CaseMapServiceFactory.map(state))
        await model.refresh(service)
        let r = try #require(model.result)
        let fit = try #require(CaseMapCanvas.fitAll(model, result: r, width: Double(width), height: Double(height)))
        model.setViewport(fit)
        return model
    }

    /// People read from the documents for the persona walk's case: Vikram Rao and Asha Rao linked to names in the documents,
    /// a stated relationship, an email from one to the other, a dated event, and a supplier named only in the documents.
    static func addDocumentPeople(_ rig: PersonaWalkCaseTests.Rig) async throws {
        let db = try #require(rig.state.database)
        let file = try #require(rig.state.caseFiles).file
        let objects = try await db.query("""
            SELECT ko.id, sv.filename FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id
            JOIN investigation_case_sources s ON s.source_ref = sv.id WHERE s.case_id = ?;
            """, [.uuid(rig.caseID)])
        let statement = try #require(objects.first { $0.string(1)?.contains("statement-asha") == true }?.uuid(0))
        let bank = try #require(objects.first { $0.string(1)?.contains("bank-statement") == true }?.uuid(0))
        let vikram = UUID(), asha = UUID(), dalvoria = UUID()
        for (id, kind, name, object) in [(vikram, "person", "Vikram Rao", statement), (asha, "person", "Asha Rao", statement), (dalvoria, "organization", "Dalvoria Traders", bank)] {
            try await db.exec("INSERT INTO entities (id, kind, value, normalized, source_object_id) VALUES (?,?,?,?,?);",
                              [.uuid(id), .text(kind), .text(name), .text(name.lowercased()), .uuid(object)])
        }
        for (e, o, s) in [(vikram, statement, "Vikram Rao"), (asha, statement, "Asha Rao"), (dalvoria, bank, "Dalvoria Traders")] {
            try await db.exec("INSERT INTO entity_mentions (id, entity_id, kind, surface, normalized, source_object_id) VALUES (?,?,?,?,?,?);",
                              [.uuid(UUID()), .uuid(e), .text("person"), .text(s), .text(s.lowercased()), .uuid(o)])
        }
        try await db.exec("INSERT INTO relationships (id, kind, from_entity_id, to_entity_id, source_object_id) VALUES (?,?,?,?,?);",
                          [.uuid(UUID()), .text("manages"), .uuid(vikram), .uuid(asha), .uuid(statement)])
        let event = UUID()
        try await db.exec("INSERT INTO events (id, kind, date, title, source_object_id) VALUES (?,?,?,?,?);",
                          [.uuid(event), .text("approval"), .real(1_773_014_400), .text("Vikram Rao approved the second payment"), .uuid(statement)])
        try await db.exec("INSERT INTO event_entities (event_id, entity_id) VALUES (?,?);", [.uuid(event), .uuid(vikram)])
        for (e, role) in [(asha, "from"), (vikram, "to")] {
            try await db.exec("INSERT INTO email_participant_occurrences (id, source_ko_id, entity_id, role, raw_address, created_at) VALUES (?,?,?,?,?,?);",
                              [.uuid(UUID()), .uuid(statement), .uuid(e), .text(role), .text("x@example.com"), .real(0)])
        }
        for p in try await file.people(caseID: rig.caseID) {
            var q = p
            q.entityID = p.name == "Vikram Rao" ? vikram : p.name == "Asha Rao" ? asha : nil
            if q.entityID != nil { try await file.updatePerson(q, actor: "Ada") }
        }
        // Who approved the second payment, as the witness statement says.
        let ledger = try await file.moneyLedger(caseID: rig.caseID)
        let second = try #require(ledger.records.first { $0.date == "2026-03-12" })
        let version = try #require(try await db.query("""
            SELECT sv.id FROM source_versions sv JOIN investigation_case_sources s ON s.source_ref = sv.id WHERE s.case_id = ? AND sv.filename LIKE 'statement-asha%';
            """, [.uuid(rig.caseID)]).first?.uuid(0))
        var input = CaseApprovalInput(subjectKind: .payment, moneyRecordID: second.id, subject: "Second payment to Dalvoria Traders", approver: "Vikram Rao")
        input.approverRole = "director"; input.approvedText = "9 March 2026"
        input.sourceVersionID = version; input.sourceName = "statement-asha-rao.md"; input.quote = "Vikram Rao approved the second payment"
        _ = try await file.recordApproval(caseID: rig.caseID, input, actor: "Ada")
    }

    @Test("P1: the walked matter — six faint “belongs to this matter” lines from the question to A1 and the five tasks")
    func walkedMatter() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("map-story-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        let db = try #require(state.database), cases = try #require(state.investigationCases), svc = try #require(state.caseFiles)
        let ws = UUID(), now = Date()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("Matters"), .date(now), .date(now)])
        let c = try await cases.createCase(workspaceID: ws, title: "Was the supplier paid twice, and who approved it", actor: "Ada", at: now).id
        PersonaJobsModel.rememberPersona(WorkPersona.lawyer.applicationID, for: c)
        defer { PersonaWalkCaseTests.forget(c) }
        _ = try await svc.file.addAllegation(caseID: c, text: "[Party] [breached / did] [what] on [date].", actor: "Ada")
        for t in CaseMapStoryRulesTests.templateTasks { _ = try await svc.addTask(caseID: c, workspaceID: ws, title: t, assignee: nil, due: nil, actor: "Ada") }
        let model = try await Self.model(state, caseID: c)
        let p = try #require(model.projection)
        #expect(p.links.count == 6 && model.result?.links.count == 6)
        let rep = try await Self.draw("map-story-p1-walked-matter", model, state: state)
        #expect(Self.colouredPixels(rep) > 400, "the cards carry their kind's colour")
        for l in p.links { #expect(Self.linePixels(rep, model: model, l) >= 3, "a line from the question to \(p.node(l.to)?.title ?? "?") is drawn") }
        await state.shutdown()
    }

    @Test("P1–P2: a lawyer's matter and an investigator's case — money lines with amounts, the approval's ✓ line, people from the documents, a faded name")
    func lawyerAndInvestigator() async throws {
        for persona in [WorkPersona.lawyer, .investigator] {
            let rig = try await PersonaWalkCaseTests.makeCase(persona)
            defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
            try await Self.addDocumentPeople(rig)
            let model = try await Self.model(rig.state, caseID: rig.caseID)
            let p = try #require(model.projection)
            #expect(p.links.contains { $0.type == .approved }, "\(persona): the approval line")
            #expect(p.links.contains { $0.type == .relatedAs && $0.verb == "manages" } && p.links.contains { $0.type == .communicated })
            #expect(p.nodes.contains { $0.id.kind == .ledgerEntity && $0.title == "Dalvoria Traders" }, "a name found only in the documents")
            #expect(p.links.contains { $0.type == .partOfCase }, "the issue and the task belong to the matter")
            let r = try #require(model.result)
            let rep = try await Self.draw("map-story-p1-\(persona.rawValue)", model, state: rig.state)
            #expect(Self.colouredPixels(rep) > 800, "\(persona): colour")
            let drawn = p.links.filter { r.links.contains($0.id) && ($0.type == .approved || $0.type == .communicated || $0.type == .partOfCase) }
            #expect(!drawn.isEmpty)
            let withInk = drawn.filter { Self.linePixels(rep, model: model, $0) >= 3 }
            #expect(withInk.count * 2 >= drawn.count, "\(persona): \(withInk.count) of \(drawn.count) probed lines have ink")
            let counts = "\(persona.rawValue): \(p.nodes.count) items, \(p.links.count) lines — "
                + Dictionary(grouping: p.links, by: \.type).map { "\($0.key.rawValue) \($0.value.count)" }.sorted().joined(separator: ", ")
            print("MAP-STORY-COUNTS \(counts)")
            Attachment.record(Data(counts.utf8), named: "map-story-\(persona.rawValue)-counts.txt")
            await rig.state.shutdown()
        }
    }

    @Test("P3: the hover card beside an item and the rest of the map dimmed (hover set on the model)")
    func hover() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        try await Self.addDocumentPeople(rig)
        let model = try await Self.model(rig.state, caseID: rig.caseID)
        let p = try #require(model.projection)
        let approval = try #require(p.nodes.first { $0.kind == .approval })
        model.hovered = .node(approval.id)
        let at = model.viewport().toScreen(try #require(model.displayPlacements[approval.id]?.point))
        model.hoverPoint = CGPoint(x: at.x, y: at.y)
        let card = CaseMapHoverCard.node(approval, in: p)
        #expect(card.line("Sources")?.contains("statement-asha-rao.md") == true)
        let rep = try await Self.draw("map-story-p3-hover", model, state: rig.state)
        #expect(Self.colouredPixels(rep) > 300)
        // The card sits 12 points from the pointer (flipped at the edges) and carries its words: dark text pixels in its box.
        // (Everything else is dimmed to 35 %, so only the card's words are this dark.)
        var x = at.x + 12
        if x + 320 > Double(Self.width) { x = max(4, at.x - 332) }
        var text = 0
        for py in stride(from: 0, to: Int(Self.height), by: 2) {
            for px in stride(from: Int(x), to: min(Int(Self.width), Int(x) + 300), by: 2) {
                if let c = rep.colorAt(x: px, y: py)?.usingColorSpace(.sRGB), c.redComponent + c.greenComponent + c.blueComponent < 1.2 { text += 1 }
            }
        }
        #expect(text > 150, "the card's words are drawn beside the item (\(text) dark pixels)")
        await rig.state.shutdown()
    }

    // MARK: Map story P6–P7 — the Story each profession opens on, and a replay half-way

    static let storyHeight: CGFloat = 700

    /// For each money line drawn, whether its amount finds a free place (covering no card) at the picture's zoom.
    static func moneyLabelsPlaced(_ model: CaseMapWorkspaceModel) -> (placed: Int, lines: Int) {
        guard let p = model.projection, let r = model.result else { return (0, 0) }
        let vp = model.viewport()
        let w = model.cardSize.width * vp.scale, h = model.cardSize.height * vp.scale
        let cards: [CaseMapRect] = r.shown.compactMap { id in
            model.displayPlacements[id].map { let c = vp.toScreen($0.point); return CaseMapRect(minX: c.x - w / 2, minY: c.y - h / 2, maxX: c.x + w / 2, maxY: c.y + h / 2) }
        }
        var placed: [CaseMapRect] = []
        var lines = 0
        for lid in r.links {
            guard let l = p.link(lid), CaseMapStyle.isMoney(l.type), let a = model.displayPlacements[l.from]?.point, let b = model.displayPlacements[l.to]?.point else { continue }
            lines += 1
            let sa = vp.toScreen(a), sb = vp.toScreen(b)
            let c = CaseMapEdgeGeometry.curve(from: CaseMapPoint(x: sa.x, y: sa.y), to: CaseMapPoint(x: sb.x, y: sb.y), halfWidth: w / 2, halfHeight: h / 2)
            // "INR 10,000.00" over "12 Mar 2026": about 90 × 30 points in the caption style.
            if let at = CaseMapEdgeGeometry.labelPlacement(c, width: 92, height: 30, avoiding: cards, labels: placed) {
                placed.append(CaseMapRect(minX: at.x - 46, minY: at.y - 15, maxX: at.x + 46, maxY: at.y + 15))
            }
        }
        return (placed.count, lines)
    }

    @Test("P6: the Story each profession opens on — investigator, lawyer, forensic accountant, genealogist — laid out without overlap, lanes named, amounts with room")
    func storyPerProfession() async throws {
        let expected: [WorkPersona: CaseMapStoryLayout.Kind] = [.investigator: .storyAtAGlance, .lawyer: .issueTree,
                                                                 .forensicAccountant: .moneyFlow, .genealogist: .familyTree]
        for persona in [WorkPersona.investigator, .lawyer, .forensicAccountant, .genealogist] {
            let rig = try await PersonaWalkCaseTests.makeCase(persona)
            defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
            try await Self.addDocumentPeople(rig)
            let model = try await Self.model(rig.state, caseID: rig.caseID, story: true, height: Self.storyHeight)
            #expect(model.view == .builtIn(.story) && model.isStoryView, "\(persona): the case opens on its Story")
            #expect(model.storyKind == expected[persona], "\(persona): its own layout")
            let story = try #require(model.story)
            let p = try #require(model.projection), r = try #require(model.result)
            // Every shown item has a story place; no card lies on another.
            #expect(r.shown.allSatisfy { story.placements[$0] != nil })
            let pts = r.shown.compactMap { story.placements[$0]?.point }
            var overlaps = 0
            for i in pts.indices { for j in pts.indices where j > i && CaseMapStoryLayout.overlaps(pts[i], pts[j], margin: 0) { overlaps += 1 } }
            #expect(overlaps == 0, "\(persona): \(overlaps) overlapping card(s)")
            #expect(!story.lanes.isEmpty && story.lanes.allSatisfy { !$0.title.isEmpty })
            #expect(story.spine != nil || persona == .lawyer, "\(persona): the dated items are on the timeline")
            let money = Self.moneyLabelsPlaced(model)
            if persona == .investigator || persona == .forensicAccountant {
                #expect(money.lines > 0 && money.placed * 3 >= money.lines * 2, "\(persona): \(money.placed) of \(money.lines) amounts have room")
            }
            let rep = try await Self.draw("map-story-p6-\(persona.rawValue)", model, state: rig.state, height: Self.storyHeight)
            #expect(Self.colouredPixels(rep) > 800, "\(persona): colour")
            let drawn = p.links.filter { r.links.contains($0.id) && !CaseMapStyle.link($0).quiet }
            let withInk = drawn.filter { Self.linePixels(rep, model: model, $0) >= 3 }
            #expect(withInk.count * 2 >= drawn.count, "\(persona): \(withInk.count) of \(drawn.count) probed lines have ink")
            let words = "\(persona.rawValue): layout \(model.storyKind.title); \(r.shown.count) items; lanes "
                + story.lanes.map { "\($0.title) (\($0.members.count))" }.joined(separator: ", ")
                + "; money amounts with room \(money.placed) of \(money.lines); timeline marks \(story.spine?.marks.count ?? 0)"
            print("MAP-STORY-P6 \(words)")
            Attachment.record(Data(words.utf8), named: "map-story-p6-\(persona.rawValue).txt")
            await rig.state.shutdown()
        }
    }

    @Test("P7: Replay the story half-way — only what has happened by that date is drawn, the step's items lit, the playhead on its date")
    func replayMidpoint() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        try await Self.addDocumentPeople(rig)
        let model = try await Self.model(rig.state, caseID: rig.caseID, story: true, height: Self.storyHeight)
        let viewport = model.viewport()
        // As a person with Reduce Motion on gets it: a step-through, never playing by itself.
        model.startReplay(reduceMotion: true)
        var replay = try #require(model.replay)
        #expect(!replay.playing && replay.index == -1)
        let dated = replay.steps.filter { $0.day != nil }.count
        #expect(dated >= 3, "the case has dated steps to replay (\(dated))")
        let middle = max(0, dated / 2)
        for _ in 0...middle { model.replay?.next() }
        replay = try #require(model.replay)
        #expect(replay.index == middle)
        let now = try #require(replay.current?.day)
        let marks = Dictionary(uniqueKeysWithValues: (model.story?.spine?.marks ?? []).map { ($0.id, $0.day) })
        for id in replay.visible.subtracting(replay.stage) { #expect((marks[id] ?? .max) <= now, "\(id.key) is not from the future") }
        #expect(model.viewport() == viewport, "replaying never moved the view")
        let rep = try await Self.draw("map-story-p7-replay-midpoint", model, state: rig.state, height: Self.storyHeight, reduceMotion: true)
        #expect(Self.colouredPixels(rep) > 400)
        let caption = replay.caption
        print("MAP-STORY-P7 \(caption)")
        Attachment.record(Data(caption.utf8), named: "map-story-p7-replay-midpoint.txt")
        await rig.state.shutdown()
    }
}

extension CaseMapWorkspaceModel {
    /// Tests that exercise the hand layout open the case on the Overview (the Story is the default since map story P6),
    /// without a Back step.
    func startOnOverview() {
        var m = memory
        m.view = CaseMapViewKind.overview.rawValue
        memory = m
        syncStory()
    }
}
