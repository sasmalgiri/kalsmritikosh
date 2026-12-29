//
//  CaseMapStoryRenderP45Tests.swift
//  KalsmritikoshTests
//
//  Map story P4–P5 pictures, drawn off-screen exactly as CaseMapStoryRenderTests draws P1–P3 and P6–P7 (the AppState the
//  app boots on a temporary ledger, the live map service, the real CaseMapCanvas in a window that is never shown; attached
//  at 860 px, composited on white — `xcrun xcresulttool export attachments`):
//  P4 — lines drawn by hand: one with the passage it rests on, one the person's own judgement (dotted), an automatic line
//       dismissed and counted, and the link handle on the hovered card.
//  P5 — "Draw the story" with a scripted AI reader (no network, no key, no model): the AI's suggestions violet and dashed with
//       a sparkle, the "What was drawn" sheet, and the same map after one suggestion is accepted (solid, its kind's colour).
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P4–P5 — drawn by hand, and Draw the story, off-screen", .serialized)
struct CaseMapStoryRenderP45Tests {

    typealias R = CaseMapStoryRenderTests

    /// Any view drawn at `width` × `height` on white, attached as NAME.png.
    static func render<V: View>(_ name: String, _ view: V, state: AppState, width: CGFloat, height: CGFloat) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view.defaultAppStorage(AppDefaults.store).environment(state).frame(width: width, height: height))
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.frame = frame
        for _ in 0..<5 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(200)) }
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

    /// The Overview with its groups open (the evidence is shown, not folded into a group card), fitted to the picture.
    static func openGroups(_ model: CaseMapWorkspaceModel) throws {
        var m = model.memory; var open = m.collapsed ?? [:]; open[model.view.key] = []; m.collapsed = open; model.memory = m
        let shown = try #require(model.result)
        model.setViewport(try #require(CaseMapCanvas.fitAll(model, result: shown, width: Double(R.width), height: Double(R.height))))
    }

    /// The persona-walk case's people, payments and documents.
    struct Records {
        let vikram: CaseMapNodeID, asha: CaseMapNodeID, second: CaseMapNodeID, allegation: CaseMapNodeID
        let witness: UUID, bank: UUID
    }

    static func records(_ rig: PersonaWalkCaseTests.Rig) async throws -> Records {
        let db = try #require(rig.state.database), file = try #require(rig.state.caseFiles).file
        let people = try await file.people(caseID: rig.caseID)
        let v = try #require(people.first { $0.name == "Vikram Rao" }), a = try #require(people.first { $0.name == "Asha Rao" })
        let second = try #require(try await file.moneyLedger(caseID: rig.caseID).records.first { $0.date == "2026-03-12" })
        let q = try #require(try await file.allegations(caseID: rig.caseID).first)
        func version(_ like: String) async throws -> UUID {
            try #require(try await db.query("""
                SELECT sv.id FROM source_versions sv JOIN investigation_case_sources s ON s.source_ref = sv.id WHERE s.case_id = ? AND sv.filename LIKE ?;
                """, [.uuid(rig.caseID), .text(like)]).first?.uuid(0))
        }
        let c = rig.caseID
        return Records(vikram: CaseMapNodeID(caseID: c, kind: .person, id: v.id), asha: CaseMapNodeID(caseID: c, kind: .person, id: a.id),
                       second: CaseMapNodeID(caseID: c, kind: .moneyRecord, id: second.id), allegation: CaseMapNodeID(caseID: c, kind: .allegation, id: q.id),
                       witness: try await version("statement-asha%"), bank: try await version("bank-statement%"))
    }

    @Test("P4: a line drawn by hand with its passage, one that is the person's own judgement (dotted), a dismissed automatic line counted, the link handle")
    func handDrawn() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let r = try await Self.records(rig)
        let repo = CaseMapRepository(database: try #require(rig.state.database))
        let quote = "Vikram Rao approved the second payment"
        let drawn = try await repo.addLink(caseID: rig.caseID, type: .approved, from: r.vikram, to: r.second, rationale: "Asha Rao's statement says so",
                                           source: CaseMapSourceRef(sourceVersionID: r.witness, objectID: nil, documentName: nil, quote: quote),
                                           label: "approved (Asha's statement)", actor: "Ada")
        let own = try await repo.addLink(caseID: rig.caseID, type: .relatedAs, from: r.asha, to: r.vikram, rationale: "Same surname; to ask",
                                         label: "family?", actor: "Ada")
        var model = try await R.model(rig.state, caseID: rig.caseID)
        let task = try #require(model.projection?.links.first { $0.type == .partOfCase && $0.to.kind == .task })
        _ = try await repo.dismissLine(caseID: rig.caseID, task, described: "The case — belongs to — the task", reason: "Not this case's work", actor: "Ada")
        model = try await R.model(rig.state, caseID: rig.caseID)
        let p = try #require(model.projection)
        let line = try #require(p.links.first { $0.origins.first?.recordID == drawn.uuidString.lowercased() })
        let dotted = try #require(p.links.first { $0.origins.first?.recordID == own.uuidString.lowercased() })
        #expect(line.sources.first?.quote == quote && CaseMapStyle.link(line).stroke == .solid && CaseMapStyle.link(line).color == .purple)
        #expect(CaseMapStyle.isOwnJudgement(dotted) && CaseMapStyle.link(dotted).stroke == .dotted)
        #expect(p.dismissedLines.count == 1 && p.link(task.id) == nil)
        try Self.openGroups(model)
        // The person's card selected: its link handle shows, and its lines are drawn with their words.
        model.select(.node(r.vikram))
        let rep = try await R.draw("map-story-p4-hand-drawn", model, state: rig.state)
        #expect(R.colouredPixels(rep) > 400)
        #expect(R.linePixels(rep, model: model, line) >= 3, "the hand-drawn line is drawn")
        let words = "P4: \(p.nodes.count) items, \(p.links.count) lines; hand-drawn: approved (with passage), relatedAs (own judgement, dotted); "
            + "dismissed automatic lines: \(p.dismissedLines.count)"
        print("MAP-STORY-P4 \(words)")
        Attachment.record(Data(words.utf8), named: "map-story-p4-hand-drawn.txt")
        await rig.state.shutdown()
    }

    /// The case's AI assistant over the rig's ledger with a scripted reader (as SmartMapS10Tests' S10Rig).
    static func assistant(_ rig: PersonaWalkCaseTests.Rig, reply: @escaping @Sendable (CaseReadSend) -> CaseReader.Reply) throws -> CaseAIAssistService {
        let db = try #require(rig.state.database), svc = try #require(rig.state.caseFiles)
        let objects = KnowledgeObjectRepository(database: db)
        let plan = CaseWholeReading(
            documents: { versions in
                let byObject = try await objects.sourceVersionsByObject(inSourceVersionIDs: versions)
                let names = try await objects.sourceFilenames(for: Set(byObject.keys))
                var out: [CaseReader.Document] = []
                for id in byObject.keys {
                    guard let text = try await objects.fetchContent(id: id), !text.isEmpty else { continue }
                    out.append(CaseReader.Document(objectID: id, sourceVersionID: byObject[id]?.sorted { $0.uuidString < $1.uuidString }.first,
                                                   fileName: names[id], text: text))
                }
                return out
            },
            gate: { CloudSourceGate(resolve: { _ in .resolved(ProtectionLabel(sensitivity: .internalLevel, privileged: false)) }, legacyPrivileged: { [] }) },
            reader: { CaseReader { send in reply(send) } },
            permissions: CaseReadPermissionStore.inMemory(account: { nil }),
            askConsent: { _ in true })
        return CaseAIAssistService(database: db, caseFiles: svc, plan: plan, search: CaseSearchService(sources: CaseSearchSources.live(database: db)),
                                   identity: { .init(provider: "test-provider", model: "configured-model-3") })
    }

    /// The number the reader gave the document holding `quote` ("[Document N]" before it in what was sent).
    nonisolated static func documentNumber(_ send: CaseReadSend, holding quote: String) -> Int {
        let text = send.prefix.joined(separator: "\n")
        guard let at = text.range(of: quote) else { return 0 }
        let before = String(text[..<at.lowerBound])
        guard let re = try? NSRegularExpression(pattern: #"\[Document (\d+)\]"#) else { return 0 }
        let ns = before as NSString
        guard let last = re.matches(in: before, range: NSRange(location: 0, length: ns.length)).last else { return 0 }
        return Int(ns.substring(with: last.range(at: 1))) ?? 0
    }

    @Test("P5: Draw the story — the AI's suggestions violet and dashed with a sparkle, the “What was drawn” sheet, and one accepted (solid)")
    func suggested() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let r = try await Self.records(rig)
        let approvedQuote = "Vikram Rao approved the second payment on 9 March 2026"
        let debitQuote = "5 March 2026: debit INR 10,000 to Dalvoria Traders, ref INV-2041"
        let vk = r.vikram.key, pay = r.second.key, q = r.allegation.key, ak = r.asha.key
        let ai = try Self.assistant(rig) { send in
            s10Reply(proposals: [
                ["kind": "link", "type": "approved", "from": vk, "to": pay, "reason": "Asha Rao says he approved the second payment",
                 "citations": [["document": Self.documentNumber(send, holding: approvedQuote), "quote": approvedQuote]], "uncertainty": "medium"],
                ["kind": "link", "type": "supports", "from": "doc:\(Self.documentNumber(send, holding: debitQuote))", "to": q,
                 "reason": "The first debit for INV-2041", "citations": [["document": Self.documentNumber(send, holding: debitQuote), "quote": debitQuote]]],
                ["kind": "link", "type": "relatedAs", "from": ak, "to": vk, "reason": "Perhaps relatives (same surname)"],
            ])
        }
        let model = try await R.model(rig.state, caseID: rig.caseID)
        model.ai = ai
        let service = try #require(CaseMapServiceFactory.map(rig.state))
        let before = Set(try #require(model.projection).links.map(\.id))
        let outcome = await CaseMapDrawStory.runAI(ai, caseID: rig.caseID, focus: [], actor: "Ada")
        guard case .ran(let n, _) = outcome else { Issue.record("the scripted assistant should run: \(outcome)"); await rig.state.shutdown(); return }
        #expect(n == 3)
        await model.refresh(service)
        try Self.openGroups(model)
        let p = try #require(model.projection)
        let suggestions = p.links.filter(CaseMapStyle.isSuggestion)
        #expect(suggestions.count == 3 && suggestions.filter { $0.suggestion?.cited == true }.count == 2)
        let approve = try #require(suggestions.first { $0.type == .approved })
        #expect(approve.sources.first?.quote == approvedQuote && approve.sources.first?.sourceVersionID == r.witness)
        #expect(CaseMapStyle.link(approve).color == .violet && CaseMapStyle.link(approve).stroke == .dashed && CaseMapStyle.link(approve).marker == .sparkle)
        let hypothesis = try #require(suggestions.first { $0.type == .relatedAs })
        #expect(model.result?.links.contains(hypothesis.id) == false, "a model hypothesis is drawn only on request")
        let summary = CaseMapDrawStory.summary(p, before: before, ai: outcome)
        let rep = try await R.draw("map-story-p5-suggested", model, state: rig.state)
        #expect(R.colouredPixels(rep) > 400)
        #expect(R.linePixels(rep, model: model, approve) >= 2, "the suggested line is drawn (dashed)")
        let supports = try #require(suggestions.first { $0.type == .supports })
        #expect(model.result?.links.contains(supports.id) == true, "the cited suggestion on the evidence is drawn too")
        let sheet = CaseMapDrawStorySheet(title: "Draw the story", phase: .done(summary), sendAndRun: {}, rulesOnly: {}, reviewOneByOne: {}, close: {})
        let sheetRep = try await Self.render("map-story-p5-what-was-drawn", sheet, state: rig.state, width: 520, height: 300)
        #expect(R.colouredPixels(sheetRep) >= 0)
        // Accept the approval suggestion: the person's line, solid purple with the same passage.
        await model.acceptSuggestion(approve, actor: "Ada")
        await model.refresh(service)
        let after = try #require(model.projection)
        let accepted = try #require(after.links.first { $0.type == .approved && $0.origins.first?.kind == .investigatorLink })
        #expect(CaseMapStyle.link(accepted).color == .purple && CaseMapStyle.link(accepted).stroke == .solid && accepted.sources.first?.quote == approvedQuote)
        let acceptedRep = try await R.draw("map-story-p5-accepted", model, state: rig.state)
        #expect(R.linePixels(acceptedRep, model: model, accepted) >= 3)
        let words = "P5: " + summary.lines.joined(separator: " | ") + " — after accepting: \(after.links.filter(CaseMapStyle.isSuggestion).count) suggestion(s) left"
        print("MAP-STORY-P5 \(words)")
        Attachment.record(Data(words.utf8), named: "map-story-p5-what-was-drawn.txt")
        await rig.state.shutdown()
    }
}

#endif