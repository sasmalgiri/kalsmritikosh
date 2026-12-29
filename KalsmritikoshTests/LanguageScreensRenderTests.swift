//
//  LanguageScreensRenderTests.swift
//  KalsmritikoshTests
//
//  GUI walk 2026-12-12 (LOVABLE_PROGRAM L1/L8 re-walks and the CS1–CS6 screens in English, German, Hindi and Simplified
//  Chinese). The on-screen walk could not run — this Mac's screen was locked, so the app opened no window — so the new
//  screens are drawn off-screen here, in the four languages, the way LocalizationLayoutRenderTests draws the workspace: the
//  real views on the app's own AppState and a temporary ledger, in a borderless window that is never shown, with SwiftUI's
//  locale and the task-local `L10n.withLanguage` set to the language. Each view's own loading (`.task`) is let run, inside
//  the language's scope, before the picture is taken (see the limit in `draw`). Pictures are attached to the result (export with
//  `xcrun xcresulttool export attachments`); the copies in docs/evidence/gui-walk-2026-12-12/ were looked at. Every name in
//  them is a fixture ("Ada", "Asha Rao", "Vikram Rao"); nothing of this Mac's.
//
//  Screens: the first-run profession chooser; the plan sheet opened by a new person's first "Add documents…" (with its
//  reason); the case's professional context (change sheet); the investigator's procedure panel; the lawyer's slice sheet;
//  the output dialog (Issue); the map's history ("Changes over time"); the map's hover card.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("GUI walk 2026-12-12 — the new screens in English, German, Hindi and Simplified Chinese", .serialized)
struct LanguageScreensRenderTests {

    static let languages: [AppLanguage] = [.en, .de, .hi, .zhHans]

    /// Draws `view` at `width` × `height` in `lang`, letting its loading tasks run inside the language's scope; attaches
    /// NAME.png and returns the flattened picture.
    static func draw<V: View>(_ name: String, _ view: V, lang: AppLanguage, state: AppState, width: CGFloat, height: CGFloat,
                              settle: Int = 15) async throws -> NSBitmapImageRep {
        try await L10n.withLanguage(lang) {
            let root = view
                .defaultAppStorage(AppDefaults.store)
                .environment(state)
                .environment(\.locale, lang.locale)
                .frame(width: width, height: height, alignment: .topLeading)
            let host = NSHostingView(rootView: root)
            let frame = NSRect(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            host.frame = frame
            // The view's own loading (`.task`) runs while this task sleeps. Limit (measured 2026-12-12): SwiftUI lays the
            // loaded view out from the run loop, outside this task, so words a view body looks up through `L10n.bundle` (the
            // CaseContext and Shell catalogue lookups) are drawn in English here even in a German picture; SwiftUI's own
            // `Text("…")` literals (which follow the locale) and words made while loading follow the language. Every
            // catalogue key is translated (docs/localization/COVERAGE.md), so English in such a place is this limit, not
            // a missing translation; English that is in no catalogue is a real gap (RESULT.md lists what was found).
            for _ in 0..<settle { host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(200)) }
            host.layoutSubtreeIfNeeded()
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            window.contentView = nil
            window.close()
            let flat = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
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
            return flat
        }
    }

    @Test("L1: the profession chooser and the plan sheet a new person sees on their first Add documents…, with its reason, in four languages")
    func firstFifteenMinutes() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        // A new person: no plan; the case's "Add documents…" asks for one (LovableProgramTests.plansOnFirstOwnDocuments).
        let center = PurchaseCenter(talksToStore: false)
        center.apply(.notStarted)
        #expect(!center.allowPaidAction("add documents", importing: true))
        #expect(center.paywallRequested == "add documents")
        for lang in Self.languages {
            let chooser = try await Self.draw("w-l1-chooser-\(lang.rawValue)", WorkProfileSheet {}, lang: lang, state: rig.state, width: 700, height: 600)
            #expect(CaseWorkflowRenderTests.inked(chooser) > 3000)
            let plans = try await Self.draw("w-l1-plan-sheet-\(lang.rawValue)", PurchaseScreen(store: center, presentedAsSheet: true),
                                            lang: lang, state: rig.state, width: 560, height: 640)
            #expect(CaseWorkflowRenderTests.inked(plans) > 1500)
            // The reason names the step tried, in the language drawn.
            let reason = L10n.withLanguage(lang) { PurchaseScreen.requestReason(center.paywallRequested, entitlement: center.entitlement) }
            #expect(reason == L10n.withLanguage(lang) { PaywallWords.neededSentence("add documents") })
            if lang != .en { #expect(reason != "A subscription is needed to add documents.", "\(lang.rawValue)") }
        }
        // Someone whose plan ended has the step in the title already; Settings' own "See plans" names no refused step.
        #expect(PurchaseScreen.requestReason("add documents", entitlement: .lapsed(reason: .expired)) == nil)
        #expect(PurchaseScreen.requestReason("subscribe", entitlement: .notStarted) == nil)
        #expect(PurchaseScreen.requestReason(nil, entitlement: .notStarted) == nil)
        await rig.state.shutdown()
    }

    @Test("CS2/CS4/CS5: the case's professional context, the investigator's procedure panel, the lawyer's slice and the output dialog in four languages")
    func contextProcedureSliceIssue() async throws {
        // The investigator's case on the England and Wales pack (PersonaSliceScreenTests.investigator's record).
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let cases = try #require(rig.state.investigationCases)
        let procedures = try #require(rig.state.caseProcedures)
        let p = ProcedureLoader.pinned(ProcedurePackTests.ew("GB-ENG"), at: Date())
        let inv = try await cases.createCase(workspaceID: rig.workspaceID, title: "Invoice date dispute", context: p, actor: "Ada", at: Date()).id
        defer { PersonaWalkCaseTests.forget(inv) }
        let ledger = try #require(rig.state.database)
        let contradiction = try await CaseFileTestSources.seedContradiction(ledger, cases: InvestigationCaseRepository(database: ledger), caseID: inv)
        let e = try await procedures.openEnquiry(caseID: inv, question: "Which invoice date is right: 3 or 13 March?", whyItMatters: "The witness and the invoice disagree",
                                                 competingAccount: "The clerk says the invoice was issued on 13 March", responsible: "Ada", fromContradiction: contradiction, actor: "Ada")
        _ = try await procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain the original invoice", purpose: "Trace",
                                             expectedResult: "The original invoice", allocateTo: "DC Patel", actor: "Ada")
        // The lawyer's matter with the owner's pilot context (India, High Court of Delhi) and a privilege review saved.
        let law = try await PersonaWalkCaseTests.makeCase(.lawyer)
        defer { PersonaWalkCaseTests.forget(law.caseID); try? FileManager.default.removeItem(at: law.temp) }
        if let ctx = law.state.caseContexts { _ = try? await ctx.confirmLegacy(caseID: law.caseID, proposal: CaseContextTests.contextA, actor: "Ada") }
        let store = try #require(law.state.personaWorkStore)
        var review = PrivilegeReview(caseID: law.caseID, title: "Harbour v Wells — privilege", scheme: .indiaPilot,
                                     items: [PrivilegeReviewItem(documentName: "Board minutes 2 March", preview: "Minutes of the board meeting."),
                                             PrivilegeReviewItem(documentName: "Letter to the auditor", preview: "Dear Sirs, we enclose…")])
        try? review.classifyAndAdvance(classification: "none", reason: "", furtherReview: false, by: "Ada")
        try await store.save(review, actor: "Ada")
        let request = CaseIssueRequest(format: .pdf, name: "Case file - Harbour v Wells", deliverable: .caseFileReport) { _ in "" }
        // The Template row names the template, never its identifier; a pack's or slice's document keeps the label it was asked with.
        #expect(L10n.withLanguage(.en) { request.templateLabel } == "Case file report")
        #expect(L10n.withLanguage(.de) { request.templateLabel } != "Case file report" && request.templateLabel != "caseFileReport")
        #expect(CaseIssueRequest(format: .docx, name: "Decision log", deliverable: CaseDeliverable(templateID: "ew.decisionLog", version: "1")) { _ in "" }.templateLabel == "Decision log")
        for lang in Self.languages {
            let l = lang.rawValue
            let context = try await Self.draw("w-cs2-context-\(l)", CaseContextChangeSheet(caseID: law.caseID) {}, lang: lang, state: law.state, width: 720, height: 760)
            let panel = try await Self.draw("w-cs4-procedure-\(l)", CaseProcedurePanel(caseID: inv, done: {}, startingResponsible: "Ada"),
                                            lang: lang, state: rig.state, width: 860, height: 1500)
            let slice = try await Self.draw("w-cs5-slice-lawyer-\(l)", PersonaSliceSheet(caseID: law.caseID, slice: .lawyer, actorName: "Ada") {},
                                            lang: lang, state: law.state, width: 940, height: 1200)
            let issue = try await Self.draw("w-cs5-issue-\(l)", CaseIssueSheet(request: request, caseID: law.caseID, onIssue: { _ in }, onCancel: {}),
                                            lang: lang, state: law.state, width: 560, height: 520)
            for (name, rep) in [("context", context), ("procedure", panel), ("slice", slice), ("issue", issue)] {
                #expect(CaseWorkflowRenderTests.inked(rep) > 1500, "\(name) \(l) drew almost nothing")
            }
        }
        await law.state.shutdown()
        await rig.state.shutdown()
    }

    @Test("Map: the hover card and the map history (“Changes over time”) in four languages")
    func mapHoverAndHistory() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        try await CaseMapStoryRenderTests.addDocumentPeople(rig)
        let db = try #require(rig.state.database)
        let service = try #require(CaseMapServiceFactory.map(rig.state))
        let history = CaseHistoryService(database: db, map: service)
        _ = try await history.record(caseID: rig.caseID, kind: .manual, actor: "Ada")
        _ = try await rig.state.caseFiles?.file.addAllegation(caseID: rig.caseID, text: "Who approved the second payment?", actor: "Ada")
        _ = await service.load(caseID: rig.caseID, generation: 2)
        let second = try await history.record(caseID: rig.caseID, kind: .manual, actor: "Ada")
        // The version's words on screen follow the interface language, made from its stored kind, counts and baseline; the
        // stored English and the comparison of two versions do not change with the language.
        let versions = try await history.versions(caseID: rig.caseID)
        let latest = try #require(versions.last { $0.summary.id == second.id }?.summary ?? versions.first?.summary)
        let trigger = try #require(latest.trigger)
        let baseline = try await history.baseline(caseID: rig.caseID)
        #expect(L10n.withLanguage(.en) { latest.kind.displayLabel } == latest.kind.label && latest.kind.label == "Recorded on request")
        #expect(L10n.withLanguage(.de) { latest.kind.displayLabel } == "Auf Wunsch erfasst")
        #expect(L10n.withLanguage(.de) { latest.displayTitle }.hasPrefix("Auf Wunsch erfasst — "))
        let deSummary = L10n.withLanguage(.de) { trigger.displaySummary }
        #expect(!trigger.lines.isEmpty && deSummary != trigger.summary && !deSummary.contains("recorded or decided"), "\(deSummary)")
        #expect(L10n.withLanguage(.en) { trigger.displayLines } == trigger.lines, "English on screen is the record's own words")
        #expect(L10n.withLanguage(.de) { baseline.displayLabel }.hasPrefix("Der vollständige Kartenstand"))
        #expect(L10n.withLanguage(.zhHans) { CaseVersionTrigger(counts: ["cardsMoved": 3]).displaySummary } == "已移动 3 张卡片")
        #expect(L10n.withLanguage(.de) { CaseVersionTrigger(counts: ["cardsMoved": 1]).displaySummary } == "1 Karte verschoben")
        // Nothing stored is in another language: the summary, the title and the comparison read the same in any language.
        let stored = try #require(versions.first { $0.summary.id == second.id }?.summary)
        #expect(L10n.withLanguage(.de) { stored.title } == stored.title && L10n.withLanguage(.de) { trigger.summary } == trigger.summary)
        if versions.count >= 2 {
            let a = try await history.open(id: versions[0].summary.id, caseID: rig.caseID), b = try await history.open(id: versions[1].summary.id, caseID: rig.caseID)
            // What changed (which item, added / withdrawn / changed / moved) is the same in any language; only the words
            // that describe an entry are the interface's.
            func what(_ c: CaseHistoryComparison) -> [String] { c.entries.map { "\($0.id) \($0.change) \($0.isLink)" } }
            let en = what(CaseHistoryComparison.compare(a.payload, b.payload))
            let de = what(L10n.withLanguage(.de) { CaseHistoryComparison.compare(a.payload, b.payload) })
            #expect(!en.isEmpty && en == de, "comparing two versions does not depend on the language")
            #expect(a.payload == (try await history.open(id: versions[0].summary.id, caseID: rig.caseID)).payload, "the stored version is unchanged")
        }
        for lang in Self.languages {
            let l = lang.rawValue
            // The map is read in the language drawn (its lanes, kinds and states are made when it is read).
            let model = try await L10n.withLanguage(lang) { try await CaseMapStoryRenderTests.model(rig.state, caseID: rig.caseID) }
            let p = try #require(model.projection), r = try #require(model.result)
            let approval = try #require(p.nodes.first { $0.kind == .approval })
            // The map story's recorded sentences: on screen in the interface language, recorded in English.
            let card = L10n.withLanguage(lang) { CaseMapHoverCard.node(approval, in: p) }
            #expect(approval.status.text == "As the source states it — not a finding that it was proper", "the record keeps its English")
            if lang == .en {
                #expect(card.line(L10n.withLanguage(.en) { String(localized: "map.card.state", defaultValue: "State", table: "Shell", bundle: L10n.bundle) })?.contains(approval.status.text) == true)
                #expect(CaseMapStoredText.display(approval.wording ?? "") == approval.wording ?? "", "English on screen is the record's words")
            } else {
                let all = card.lines.map(\.text).joined(separator: "\n") + card.heading
                #expect(!all.contains("not a finding that it was proper") && !all.contains("Approved by") && !all.contains("Where it is said"), "\(lang.rawValue): \(all)")
                #expect(all.contains("Vikram Rao") && all.contains("statement-asha-rao.md"), "names and documents stay as recorded")
            }
            if lang == .de {
                #expect(L10n.withLanguage(.de) { CaseMapStoredText.display("Approved by Vikram Rao (director), 9 March 2026") } == "Genehmigt von Vikram Rao (director), 9 March 2026")
                #expect(L10n.withLanguage(.de) { CaseMapStoredText.display("“9 March 2026” (as written; not placed in order)") } == "„9 March 2026“ (wie geschrieben; nicht zeitlich eingeordnet)")
                #expect(L10n.withLanguage(.de) { CaseMapStoredText.display("Something a person wrote") } == "Something a person wrote", "other recorded text is shown as recorded")
            }
            model.hovered = .node(approval.id)
            let at = model.viewport().toScreen(try #require(model.displayPlacements[approval.id]?.point))
            model.hoverPoint = CGPoint(x: at.x, y: at.y)
            let canvas = CaseMapCanvas(map: model, projection: p, result: r, repository: nil, actor: "Ada")
            let hover = try await Self.draw("w-map-hover-\(l)", canvas, lang: lang, state: rig.state,
                                            width: CaseMapStoryRenderTests.width, height: CaseMapStoryRenderTests.height, settle: 6)
            #expect(CaseMapStoryRenderTests.colouredPixels(hover) > 300)
            let panel = CaseHistoryPanel(map: model, history: history, caseID: rig.caseID, actor: "Ada") {}
            let hist = try await Self.draw("w-map-history-\(l)", panel, lang: lang, state: rig.state, width: 820, height: 680)
            #expect(CaseWorkflowRenderTests.inked(hist) > 1500)
        }
        await rig.state.shutdown()
    }
}

#endif