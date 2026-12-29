//
//  CaseWorkflowRenderTests.swift
//  KalsmritikoshTests
//
//  Case workflow (owner 2026-12-10) — pictures of the two new screens drawn off-screen, as CaseMapStoryRenderTests does (the
//  AppState the app boots on a temporary ledger, the real views in a borderless window that is never shown), attached to the
//  result: Case tools ▸ Way of working on the investigator's walked case after a built-in template, a reorder, a rename, a
//  new assignee and a moved due date; and Manage templates with a template saved from that case, edited to a second version
//  and compared with the first.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Case workflow — pictures of the way of working and the templates screen", .serialized)
struct CaseWorkflowRenderTests {

    /// Draw `view` at `width` × `height`, composited on white, attached as NAME.png; returns the bitmap. Waits for the view's
    /// own loading (`.task`) by laying it out several times.
    static func draw<V: View>(_ name: String, _ view: V, state: AppState, width: CGFloat, height: CGFloat) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view.defaultAppStorage(AppDefaults.store).environment(state).frame(width: width, height: height, alignment: .topLeading))
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.frame = frame
        for _ in 0..<15 { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(200)) }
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
        frame.fill()
        rep.draw(in: frame)
        NSGraphicsContext.restoreGraphicsState()
        if let png = flat.representation(using: .png, properties: [:]) { Attachment.record(png, named: name + ".png") }
        return flat
    }

    /// Pixels that are not near-white (something drawn), sampled every fourth pixel.
    static func inked(_ rep: NSBitmapImageRep) -> Int {
        var n = 0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 4) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 4) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if c.redComponent < 0.85 || c.greenComponent < 0.85 || c.blueComponent < 0.85 { n += 1 }
            }
        }
        return n
    }

    @Test("Way of working and Manage templates, drawn: the case's plan, questions and tasks in order with their history; a template's versions and what changed")
    func pictures() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let workflow = try #require(rig.state.caseWorkflow)
        let c = rig.caseID
        // A built-in template, then the person's own changes.
        let applied = try await workflow.apply(.builtIn("internal"), caseID: c, workspaceID: rig.workspaceID, actor: "Ada")
        var w = try await workflow.workflow(caseID: c)
        let ids = w.tasks.map(\.id)
        #expect(ids.count >= 5)
        try await workflow.reorderTasks(caseID: c, order: [ids[1], ids[0]] + ids.dropFirst(2), actor: "Ada")
        try await workflow.renameTask(caseID: c, taskID: ids[1], title: "Confirm the scope and who authorised the investigation", actor: "Ada")
        try await workflow.setTaskAssignee(caseID: c, taskID: ids[1], assignee: "Rita", actor: "Ada")
        try await rig.state.caseFiles!.setDue(caseID: c, taskID: ids[0], due: Date().addingTimeInterval(9 * 86_400), actor: "Ada")
        w = try await workflow.workflow(caseID: c)
        #expect(w.tasks.first?.id == ids[1] && w.uses.count == 1)
        let tool = ScrollView { CaseWorkflowTool(caseID: c, workspaceID: rig.workspaceID, actor: "Ada").padding(16) }
        let rep1 = try await Self.draw("case-workflow-way-of-working", tool, state: rig.state, width: 860, height: 1500)
        #expect(Self.inked(rep1) > 2000, "the way of working was drawn")
        // A template from the case, edited to a second version, compared.
        let saved = try await workflow.saveAsTemplate(caseID: c, name: "Supplier double payment", description: "Payments made twice to one supplier",
                                                      profession: "investigator", subject: "financial", storyLayout: "moneyFlow", actor: "Ada")
        var body = saved.version.body
        body.tasks.insert(WorkflowTemplateTask(title: "Ask the bank for the next month's statement", type: .evidenceRequest, dueAfterDays: 2, role: .investigator), at: 0)
        body.questions.append("Was the second payment approved by someone with authority?")
        let v2 = try await workflow.library.save(templateID: saved.version.templateID, name: saved.version.name, description: saved.version.description,
                                                 profession: "investigator", subject: "financial", body: body, origin: .edited, actor: "Ada")
        let screen = WorkflowTemplatesView(initialSelection: "user:\(v2.templateID.uuidString)", initialCompare: (saved.version.id, v2.id)) {}
        let rep2 = try await Self.draw("case-workflow-templates", screen, state: rig.state, width: 900, height: 620)
        #expect(Self.inked(rep2) > 2000, "the templates screen was drawn")
        let words = "applied: \(applied.sentence) | saved: \(saved.version.body.summary); \(WorkflowLeftOut.sentence(saved.leftOut) ?? "nothing left out") | "
            + "v1 → v2: " + (try await workflow.library.compare(saved.version.id, v2.id)).joined(separator: "; ")
        print("CASE-WORKFLOW-RENDER \(words)")
        Attachment.record(Data(words.utf8), named: "case-workflow-render.txt")
        await rig.state.shutdown()
    }
}

#endif