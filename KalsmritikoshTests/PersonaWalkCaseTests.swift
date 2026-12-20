//
//  PersonaWalkCaseTests.swift
//  KalsmritikoshTests
//
//  Persona walk 2026-12-07 (owner: "think yourself as each persona … is it look like any persona daily environment they
//  used to work? check each page and each ui and fix it"). One case — two documents, two people, an issue, chronology
//  entries, a task, an exhibit and a bank statement — opened under each of the nine offered personas on a temporary
//  ledger, and every case screen drawn off-screen (the map, each section, the case tools). The most telling screens are
//  attached to the test result (`xcrun xcresulttool export attachments`, 860 px on white) and kept in
//  docs/evidence/persona-walk-2026-12-07/case/. The off-screen accessibility tree carries almost none of the text, so the
//  words are checked where they are made (CaseOverviewTab.worded / tabName, CasePlanTab.planTitle, CaseLogTab.plainAction).
//  The persona is set per case only (PersonaJobsModel.rememberPersona, the test host's own preferences) and removed
//  afterwards; the person's own preferences, ledger and Keychain are never touched.
//

import Foundation
import SwiftUI
import AppKit
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Persona walk — each case screen as each profession sees it", .serialized)
struct PersonaWalkCaseTests {

    static let personas: [WorkPersona] = WorkProfile.offered(contentCreator: false)

    /// The screens kept as pictures: the one that tells most about each persona's day (at most two each).
    static let kept: [WorkPersona: Set<String>] = [
        .investigator: ["map", "overview"], .lawyer: ["overview", "log"], .journalist: ["evidence", "plan"],
        .researcher: ["chronology"], .siu: ["money"], .forensicAccountant: ["tools"], .compliance: ["people"],
        .genealogist: ["overview", "log"], .individual: ["plan", "evidence"],
    ]

    /// Draw `view` off-screen (as CaseScreensRenderTests.render does) and return its ink; when `attach`, the picture is
    /// kept with the test result at 860 px on white (the console of the test host is not always captured).
    static func draw<V: View>(_ name: String, _ view: V, state: AppState, height: CGFloat = 1000, attach: Bool) async throws -> Int {
        let width: CGFloat = 860
        let host = NSHostingView(rootView: view.defaultAppStorage(AppDefaults.store).environment(state).frame(width: width, height: height, alignment: .topLeading))
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = frame
        for _ in 0..<14 {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(250))
        }
        host.layoutSubtreeIfNeeded()
        var ink = 0
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            if let cg = rep.cgImage { ink = S17.inked(cg) }
            if attach, let flat = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0),
               let ctx = NSGraphicsContext(bitmapImageRep: flat) {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = ctx
                NSColor.white.setFill()
                NSRect(x: 0, y: 0, width: width, height: height).fill()
                rep.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
                NSGraphicsContext.restoreGraphicsState()
                if let png = flat.representation(using: .png, properties: [:]) { Attachment.record(png, named: name + ".png") }
            }
        }
        window.contentView = nil
        window.close()
        return ink
    }

    /// A case with what an ordinary working day holds.
    struct Rig {
        let state: AppState
        let caseID: UUID
        let workspaceID: UUID
        let temp: URL
    }

    static func makeCase(_ persona: WorkPersona) async throws -> Rig {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("persona-walk-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        let db = try #require(state.database)
        let cases = try #require(state.investigationCases)
        let svc = try #require(state.caseFiles)
        let ws = UUID(), now = Date()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Supplier payments"), .date(now), .date(now)])
        let c = try await cases.createCase(workspaceID: ws, title: "Was the supplier paid twice for invoice INV-2041?", actor: "Ada", at: now).id
        PersonaJobsModel.rememberPersona(persona.applicationID, for: c)
        let stmt = try await CaseFileTestSources.seedPassage(db, cases: cases, caseID: c, name: "bank-statement-7718-march.md",
                                                             text: "Statement 7718. 5 March 2026: debit INR 10,000 to Dalvoria Traders, ref INV-2041. 19 March 2026: refund INR 2,000.")
        let witness = try await CaseFileTestSources.seedPassage(db, cases: cases, caseID: c, name: "statement-asha-rao.md",
                                                                text: "Asha Rao said Vikram Rao approved the second payment on 9 March 2026.")
        let file = svc.file
        _ = try await file.addPerson(caseID: c, name: "Vikram Rao", role: .subject, entityID: nil, contact: nil, notes: "approver of payments", actor: "Ada")
        _ = try await file.addPerson(caseID: c, name: "Asha Rao", role: .witness, entityID: nil, contact: nil, notes: "accounts clerk", actor: "Ada")
        _ = try await file.addAllegation(caseID: c, text: "Invoice INV-2041 was paid twice to Dalvoria Traders.", actor: "Ada")
        _ = try await file.addJournal(caseID: c, kind: .chronology, text: "First payment of INR 10,000 to Dalvoria Traders (INV-2041).",
                                      eventDate: Self.day("2026-03-05"), evidenceRef: stmt.version.uuidString, actor: "Ada")
        _ = try await file.addJournal(caseID: c, kind: .chronology, text: "Vikram Rao approved the second payment.",
                                      eventDate: Self.day("2026-03-09"), evidenceRef: witness.version.uuidString, actor: "Ada")
        _ = try await file.addJournal(caseID: c, kind: .note, text: "Ask the bank for the April statement.", eventDate: nil, evidenceRef: nil, actor: "Ada")
        _ = try await file.addExhibit(caseID: c, number: nil, description: "Bank statement 7718, March 2026", sourceRef: stmt.version.uuidString, sha256: nil,
                                      collectedBy: "Ada", collectedAt: now, collectedWhere: nil, actor: "Ada")
        _ = try await svc.addTask(caseID: c, workspaceID: ws, title: "Request the April statement", assignee: "Ada", due: now.addingTimeInterval(5 * 86_400), actor: "Ada")
        let acct = try await file.addMoneyAccount(caseID: c, identifier: "7718", institution: "City Bank", actor: "Ada")
        let st = try await file.addMoneyStatement(caseID: c, accountID: acct, periodStart: "2026-03-01", periodEnd: "2026-03-31", opening: nil, closing: nil,
                                                  currency: "INR", actor: "Ada")
        _ = try await file.importStatementRows(caseID: c, statementID: st, text: "Date,Description,Reference,Debit,Credit\n2026-03-05,Dalvoria Traders,INV-2041,\"10,000.00\",\n2026-03-12,Dalvoria Traders,INV-2041,\"10,000.00\",\n2026-03-19,Refund,INV-2041,,\"2,000.00\"\n", actor: "Ada")
        return Rig(state: state, caseID: c, workspaceID: ws, temp: temp)
    }

    static func day(_ s: String) -> Date? {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); return f.date(from: s)
    }

    static func forget(_ caseID: UUID) {
        var map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String] ?? [:]
        map[caseID.uuidString] = nil
        AppDefaults.store.set(map, forKey: "kalsmritikosh.matterPersona")
        CaseWorkspaceStore.forget(caseID: caseID, defaults: AppDefaults.store)
    }

    /// Opens the case on a section (or the map) the next time a CaseFileView is made for it.
    static func preset(_ rig: Rig, tab: CaseFileTab?) {
        let pre = CaseFileModel(caseID: rig.caseID, workspaceID: rig.workspaceID)
        var m = pre.workspace.state.map ?? CaseMapWorkspaceMemory()
        m.showsSections = tab != nil
        pre.workspace.state.map = m
        if let tab { pre.tab = tab }
    }

    @Test("Each persona's case: the map, every section and the case tools draw, in that profession's words", arguments: personas)
    func walk(_ persona: WorkPersona) async throws {
        let rig = try await Self.makeCase(persona)
        defer { Self.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        let p = persona.rawValue, keep = Self.kept[persona] ?? []
        var ink: [String: Int] = [:]

        Self.preset(rig, tab: nil)
        ink["map"] = try await Self.draw("case-\(p)-map", CaseFileView(caseID: rig.caseID, workspaceID: rig.workspaceID, onBack: {}),
                                         state: rig.state, height: 820, attach: keep.contains("map"))
        for tab in CaseFileTab.allCases {
            let name = String(describing: tab)
            Self.preset(rig, tab: tab)
            ink[name] = try await Self.draw("case-\(p)-\(name)", CaseFileView(caseID: rig.caseID, workspaceID: rig.workspaceID, onBack: {}),
                                            state: rig.state, height: 1300, attach: keep.contains(name))
        }
        let model = CaseFileModel(caseID: rig.caseID, workspaceID: rig.workspaceID)
        await model.load(rig.state)
        let first = CaseMapTool.everyday(for: persona).first ?? .found
        ink["tools"] = try await Self.draw("case-\(p)-tools", CaseMapToolsPanel(model: model, projection: nil, service: nil, tool: first, close: {}).environment(model),
                                           state: rig.state, height: 600, attach: keep.contains("tools"))
        if CaseMapTool.everyday(for: persona).contains(.money) {
            ink["money"] = try await Self.draw("case-\(p)-money", CaseMapToolsPanel(model: model, projection: nil, service: nil, tool: .money, close: {}).environment(model),
                                               state: rig.state, height: 600, attach: keep.contains("money"))
        }
        for (name, n) in ink { #expect(n > 2_000, "\(p) \(name) drew almost nothing (\(n))") }
        // Map story P1 (2026-12-09): the map draws lines for this case — the issue and the task belong to it, the chronology
        // and the exhibit come from their documents, the payments from their account.
        let mapLoad = await CaseMapServiceFactory.map(rig.state)?.load(caseID: rig.caseID, generation: 1)
        let lines = mapLoad?.projection?.links ?? []
        #expect(lines.contains { $0.type == .partOfCase } && lines.count >= 5, "\(p): the map draws \(lines.count) line(s)")

        // The words, where they are made, for this case's persona.
        let lang = PersonaLanguage.for(persona)
        #expect(CaseOverviewTab.tabName(.plan, caseID: rig.caseID) == lang.planTab, "\(p): a next step names the tab as the tab bar does")
        #expect(CaseOverviewTab.tabName(.people, caseID: rig.caseID) == lang.peopleTab)
        let triage = CaseOverviewTab.worded(CaseNextStep(id: "triage", text: "Rate the complaint and decide whether to investigate, decline or refer it.", place: .overview),
                                            caseID: rig.caseID)
        if persona == .investigator || persona == .compliance {
            #expect(triage.contains("complaint"))
        } else {
            #expect(!triage.contains("complaint") && triage.contains(persona.caseWord), "\(p): \(triage)")
        }
        let plain = CaseLogTab.plainAction("allegationAdded", lang: lang)
        #expect(plain.lowercased() == "\(lang.issue) added" && plain.first?.isUppercase == true, "\(p): \(plain)")
        #expect(CasePlanTab.planTitle(persona) != "Investigation plan" || [.investigator, .compliance, .siu].contains(persona))
        await rig.state.shutdown()
    }

    @Test("Follow-up 2026-12-08: the case's buttons, stage, triage and intake, task dates and Money in the persona's words and order")
    func caseWordsFollowUp() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        // The case's Search / Ask / Auto-fill say the persona's word; the investigator's are the names Help quotes.
        let inv = ShellWords.for(.investigator)
        #expect(inv.searchCaseLabel == "Search case evidence" && inv.askCaseLabel == "Ask about this case" && inv.autoFillLabel == "Auto-fill this case")
        let lawyer = ShellWords.for(.lawyer)
        #expect(lawyer.searchCaseLabel == "Search matter evidence" && lawyer.askCaseLabel == "Ask about this matter" && lawyer.autoFillLabel == "Auto-fill this matter")
        #expect(ShellWords.for(.journalist).searchCaseLabel == "Search the story's sources")
        #expect(ShellWords.for(.individual).askCaseLabel == "Ask about my file" && ShellWords.for(.individual).autoFillLabel == "Auto-fill my file")
        for p in Self.personas {
            let w = ShellWords.for(p)
            for label in [w.searchCaseLabel, w.askCaseLabel, w.autoFillLabel] {
                if !p.caseWord.contains("case") { #expect(!label.lowercased().contains("case"), "\(p): \(label)") }
                #expect(EvidenceWords.engineWordsIn(label).isEmpty, "\(p): \(label)")
            }
        }
        let view = try src("Kalsmritikosh/UI/CaseFileView.swift")
        for used in ["Label(caseWords.autoFillLabel", "Label(caseWords.searchCaseLabel", "Label(caseWords.askCaseLabel", "Label(words.autoFillLabel",
                     "StageChip(stage: s.caseHeader.status == .closed ? .closed : s.profile.stage, words: caseWords)",
                     "Button(\"Move to \\(words.stageLabel(next))\")"] {
            #expect(view.contains(used), "\(used)")
        }
        // Triage and intake: as they are for work that takes in reports; worded and folded (still one click away) otherwise.
        #expect(view.contains("FoldedUnless(open: words.takesInReports, title: \"Whether to take it on (optional)\""))
        #expect(view.contains("FoldedUnless(open: words.takesInReports, title: \"Where it started (optional)\""))
        #expect(view.contains("Picker(words.severityTitle, selection: $triage.severity)"))
        // Case toolbar 2026-12-20: searching the case's documents is the case window's toolbar button, in the persona's word.
        #expect(try src("Kalsmritikosh/UI/CaseFileView.swift").contains("Button { searchingEvidence = true } label: { Label(caseWords.searchCaseLabel"))
        // Task dates: the same neutral words for every profession.
        #expect(CaseDateBasis.target.label == "Your target (not a legal deadline)")
        // Money: the figures first, the entry form below them.
        let tools = try src("Kalsmritikosh/UI/CaseMapToolsPanel.swift")
        let money = try #require(tools.range(of: "struct CaseMoneyTool: View"))
        let body = String(tools[money.lowerBound...].prefix(6_000))
        let figures = try #require(body.range(of: "if let l = ledger { figures(l) }"))
        let form = try #require(body.range(of: "Text(\"Record one amount\")"))
        #expect(figures.lowerBound < form.lowerBound)
    }

    @Test("The case log shows each recorded action as words; the recorded code is kept for the export")
    func plainActions() {
        #expect(CaseLogTab.plainAction("moneyStatementRecorded", lang: .investigation) == "Money statement recorded")
        #expect(CaseLogTab.plainAction("viewed", lang: .investigation) == "Viewed")
        #expect(CaseLogTab.plainAction("allegationAdded", lang: .investigation) == "Allegation added")
        #expect(CaseLogTab.plainAction("allegationAdded", lang: PersonaLanguage.for(.journalist)) == "Claim added")
        #expect(CaseLogTab.plainAction("already words", lang: .investigation) == "already words")
    }
}
