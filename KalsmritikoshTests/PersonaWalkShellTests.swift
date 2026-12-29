//
//  PersonaWalkShellTests.swift
//  KalsmritikoshTests
//
//  Persona walk 2026-12-07 (owner: "think yourself as each persona … is it look like any persona daily environment they
//  used to work?"). The window shell — the sidebar, Home, the list of cases and New case — drawn off-screen for each of the
//  nine professions offered, on a temporary ledger holding two of that person's own cases with tasks due. The persona is
//  chosen in the test host's own preference suite (AppDefaults.store) and the views are drawn with it as their
//  @AppStorage store, so nothing reads or writes the owner's preferences, ledger or Keychain. The pictures go to the test
//  log ("CASE-SCREEN-B64 name n data", CaseScreensRenderTests.render) and are attached to the test result
//  (`xcrun xcresulttool export attachments`); they are kept in docs/evidence/persona-walk-2026-12-07/shell/.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import Foundation
import SwiftUI
import AppKit
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Persona walk — the window shell as each persona sees it", .serialized)
struct PersonaWalkShellTests {

    /// The preference keys a persona choice writes (and the introduction flag), cleared after each render.
    static let keys = [WorkProfile.personaKey, WorkProfile.subjectKey, WorkProfile.focusKey, WorkProfile.professionKey,
                       WorkProfile.jobsProfessionKey, "kalsmritikosh.onboarding.shown", "kalsmritikosh.recentDestinations"]

    /// Two cases from the persona's own day, each opened from its usual subject (so it has tasks with due dates).
    static func cases(for p: WorkPersona) -> [String] {
        switch p {
        case .investigator: return ["Who approved the second payment to Supplier ABC?", "Complaint against the night-shift supervisor"]
        case .lawyer: return ["Harbour v Wells — delivery terms", "Estate of R. Mills — will challenge"]
        case .journalist: return ["Is the mayor's budget claim true?", "Hospital waiting-list figures"]
        case .researcher: return ["Figure 3 integrity question", "Survey data replication"]
        case .siu: return ["Claim 4471 — vehicle theft", "Claim 5120 — water damage"]
        case .forensicAccountant: return ["Missing funds — FY2026", "Supplier rebate review"]
        case .compliance: return ["Harassment complaint — warehouse", "Expense policy breach — sales team"]
        case .genealogist: return ["Is John Mills the son of Ann Reid?", "Reid family emigration 1880s"]
        case .individual: return ["Flat deposit dispute", "Car insurance claim after the hailstorm"]
        case .contentCreator: return ["Documentary research — river pollution"]
        }
    }

    /// Choose `p` in the test host's own suite (never the owner's preferences).
    static func choose(_ p: WorkPersona) {
        let d = AppDefaults.store
        WorkProfile.choose(persona: p, subject: p.defaultSubject, d)
        d.set(true, forKey: "kalsmritikosh.onboarding.shown")
    }

    static func clear() { for k in keys { AppDefaults.store.removeObject(forKey: k) } }

    /// Boot a temporary ledger and open the persona's two cases from their usual subject.
    static func boot(_ p: WorkPersona, in temp: URL) async throws -> AppState {
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        let cases = try #require(state.investigationCases)
        let svc = try #require(state.caseFiles)
        let wsRepo = try #require(state.workspaces)
        for (i, title) in Self.cases(for: p).enumerated() {
            let opened = Date().addingTimeInterval(Double(-(12 + i * 9)) * 86_400)
            let ws = Workspace(title: title)
            try await wsRepo.upsert(ws)
            let c = try await cases.createCase(workspaceID: ws.id, title: title, actor: "Ada", at: opened)
            if let t = CaseTemplate.template(id: p.defaultSubject) {
                try await svc.applyTemplate(t, caseID: c.id, workspaceID: ws.id, actor: "Ada", at: opened)
            }
            try await svc.file.recordTriage(caseID: c.id, CaseTriage(), actor: "Ada", at: opened)
        }
        return state
    }

    static func draw<V: View>(_ name: String, _ view: V, state: AppState, width: CGFloat, height: CGFloat) async throws -> Int {
        let n = try await CaseScreensRenderTests.render(name, view.defaultAppStorage(AppDefaults.store), state: state, width: width, height: height)
        // Also kept with the test result (xcresulttool export attachments), for when the console is not captured.
        if let png = try? Data(contentsOf: CaseScreensRenderTests.outDir.appendingPathComponent(name + ".png")) {
            Attachment.record(png, named: name + ".png")
        }
        return n
    }

    // MARK: - Words

    @Test("The list, Home's buttons and New are in each persona's own word; only work that takes in reports sees triage and holds")
    func shellWords() {
        for p in WorkPersona.allCases {
            let w = ShellWords.for(p)
            #expect(w.caseWord == p.caseWord && w.newLabel == "New \(p.caseWord)…", "\(p)")
            #expect(w.resumeLabel.hasSuffix(p.caseWord) && !w.casesLead.isEmpty, "\(p)")
            #expect(EvidenceWords.engineWordsIn(w.casesTitle + " " + w.casesLead + " " + w.startLabel).isEmpty, "\(p)")
        }
        #expect(ShellWords.for(.lawyer).casesTitle == "Matters" && ShellWords.for(.lawyer).startLabel == "Start a matter")
        #expect(ShellWords.for(.forensicAccountant).resumeLabel == "Resume an engagement")
        #expect(ShellWords.for(.genealogist).casesTitle == "Research cases" && ShellWords.for(.individual).casesTitle == "My files")
        #expect(ShellWords.for(.investigator).startLabel == "Start an investigation" && ShellWords.for(nil) == ShellWords.for(.investigator))
        for p in [WorkPersona.individual, .genealogist, .researcher, .journalist, .contentCreator] { #expect(!ShellWords.for(p).takesInReports, "\(p)") }
        for p in [WorkPersona.investigator, .siu, .compliance, .lawyer, .forensicAccountant] { #expect(ShellWords.for(p).takesInReports, "\(p)") }
    }

    @Test("Follow-up 2026-12-08: the list's columns and stages, Professional Jobs and the lawyer's Home cards in the persona's words")
    func listAndHomeWords() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        // Columns: the persona's word for one case; severity is "Priority" where no reports are rated.
        #expect(ShellWords.for(.investigator).caseColumn == "Case" && ShellWords.for(.lawyer).caseColumn == "Matter")
        #expect(ShellWords.for(.genealogist).caseColumn == "Research case" && ShellWords.for(.individual).caseColumn == "My file")
        #expect(ShellWords.for(.siu).severityTitle == "Severity" && ShellWords.for(.journalist).severityTitle == "Priority")
        // Stages: intake and triage are said so only by those who take in reports; the stored stage is the same.
        for p in WorkPersona.allCases {
            let w = ShellWords.for(p)
            for stage in CaseStage.allCases where ![.intake, .triage].contains(stage) { #expect(w.stageLabel(stage) == stage.label, "\(p) \(stage)") }
            if w.takesInReports {
                #expect(w.stageLabel(.intake) == "Intake" && w.stageLabel(.triage) == "Triage", "\(p)")
            } else {
                #expect(w.stageLabel(.intake) == "Just started" && w.stageLabel(.triage) == "Deciding", "\(p)")
            }
        }
        let list = try src("Kalsmritikosh/UI/CasesView.swift")
        #expect(list.contains("TableColumn(w.caseColumn)") && list.contains("TableColumn(w.severityTitle)") && list.contains("StageChip(stage: r.stage, words: w)"))
        #expect(!list.contains("TableColumn(\"Case\")") && !list.contains("TableColumn(\"Severity\")"))
        // Professional Jobs: "Guided steps" for someone with their own dispute; the destination is the same screen.
        #expect(ShellWords.for(.individual).jobsTitle == "Guided steps" && ShellWords.for(.lawyer).jobsTitle == "Professional Jobs")
        #expect(Destination.work.personaTitle(.for(.individual)) == "Guided steps" && Destination.work.title == "Professional Jobs")
        #expect(Destination.cases.personaTitle(.for(.lawyer)) == "Matters" && Destination.timeline.personaTitle(.for(.individual)) == "Timeline")
        let rootView = try src("Kalsmritikosh/UI/RootView.swift")
        #expect(rootView.contains("labelOverride: dest == .work ? shellWords.jobsTitle : nil"))
        #expect(PaletteCatalog.entries().first { $0.id == "go.work" }?.keywords.contains("guided steps") == true)
        // The lawyer's Home cards: matters, not cases.
        let legal = PersonaWorkCatalog.works(for: "legal").map(\.title)
        #expect(legal.contains("Build a matter chronology") && legal.contains("Open a matter workspace") && legal.contains("Add matter documents"))
        #expect(!legal.contains { $0.localizedCaseInsensitiveContains("case") }, "\(legal)")
    }

    @Test("Sidebar and menus: the profession is not cut off; one thing is called Tools; menus use everyday words")
    func sidebarAndMenus() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        #expect(Destination.moreTools.title == "Everything else")
        let rootView = try src("Kalsmritikosh/UI/RootView.swift")
        #expect(rootView.contains("Text(\"YOUR WORK\")") && rootView.contains("labelOverride: dest == .cases ? shellWords.casesTitle"))
        // GUI walk 2026-12-08: the window watches the chosen profession, so its title and rows change at once.
        #expect(rootView.contains("@AppStorage(WorkProfile.personaKey, store: AppDefaults.store) private var workPersonaRaw")
                && rootView.contains(".navigationTitle(selection?.personaTitle(shellWords)"))
        let app = try src("Kalsmritikosh/KalsmritikoshApp.swift")
        for gone in ["CommandMenu(\"Screens\")", "Button(\"Evidence Bar Chart", "Button(\"Claim Canvas", "Button(\"Graph Explorer", "Button(\"Table Workbench"] { #expect(!app.contains(gone), "\(gone)") }
        let review = try src("Kalsmritikosh/UI/CaseContradictionsSection.swift")
        #expect(review.contains("CommandMenu(\"Contradictions\")") && !review.contains("CommandMenu(\"Case Review\")"))
        #expect(!HelpRegistry.all.contains { $0.steps.joined().contains("Case Review menu") })
    }

    // MARK: - GUI walk 2026-12-08

    @Test("GUI walk 2026-12-08: the window fits a laptop screen, every detail screen is pinned, and New matter never waits on the notification prompt")
    func guiWalkFixes() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        // The window grew to 1,909 pt on a 956 pt screen: the chooser sheet had no largest height, the clamp took SwiftUI's
        // inflated contentMinSize as its floor, and Outputs was not pinned to the viewport.
        #expect(try src("Kalsmritikosh/UI/WorkProfilePicker.swift").contains("idealHeight: 600, maxHeight: 680"))
        let rootView = try src("Kalsmritikosh/UI/RootView.swift")
        #expect(rootView.contains("ViewportPinned { detailStack }"))
        #expect(rootView.contains("static let declaredMinimum = NSSize(width: 1040, height: 640)")
                && !rootView.contains("size: window.contentMinSize"))
        #expect(WindowFrameClamp.ClampView.declaredMinimum == NSSize(width: 1040, height: 640))
        // Create matter waited for the answer to macOS's notification prompt: the sheet stayed open, its button grey.
        let cases = try src("Kalsmritikosh/UI/CasesView.swift"), file = try src("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(!cases.contains("await CaseReminders.schedule(") && !file.contains("await CaseReminders.schedule("))
        #expect(cases.contains("CaseReminders.scheduleSoon(svc: svc, caseID: c.id"))
        // The sheet and the window title in the person's word; Outputs' Export on its own row; Ask's real place.
        #expect(cases.contains(".navigationTitle(open?.title ?? words.casesTitle)") && !cases.contains("that is all a case needs"))
        #expect(!(try src("Kalsmritikosh/UI/AnswersView.swift")).contains("in the Ask tab"))
        // macOS reported the profession cards and Settings' group headers as unnamed elements (VoiceOver read "button").
        let picker = try src("Kalsmritikosh/UI/WorkProfilePicker.swift"), settings = try src("Kalsmritikosh/UI/SettingsView.swift")
        #expect(picker.contains(".accessibilityLabel(p.title)") && picker.contains(".accessibilityHint(p.everyday)"))
        #expect(settings.contains(".accessibilityLabel(title)") && settings.contains(".accessibilityIdentifier(\"settings.group.\\(anchor)\")"))
        // The automatic GUI walk (no Automation Mode needed) finds them by those identifiers.
        let walk = try src("scripts/gui-walk.sh")
        #expect(walk.contains("click_id workProfile.persona.lawyer") && walk.contains("click_id settings.group.online"))
    }

    // MARK: - Window clamp

    @Test("A window whose minimum is larger than the screen is fitted once, never below its minimum (CI lost the host drawing RootView)")
    func clampStopsAtTheMinimum() async throws {
        let visible = try #require(NSScreen.main?.visibleFrame)
        let minimum = NSSize(width: visible.width + 200, height: visible.height + 120)
        let content = NavigationSplitView { List { Text("Home") } } detail: { Color.clear }
            .frame(minWidth: minimum.width, minHeight: minimum.height)
            .background(WindowFrameClamp())
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: minimum.width + 100, height: minimum.height + 100),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        for _ in 0..<6 {
            host.layoutSubtreeIfNeeded()
            WindowFrameClamp.ClampView.fit(window)
            try await Task.sleep(for: .milliseconds(100))
        }
        // Before the fix the host died here ("needing another Update Constraints in Window pass") — fit shrank the
        // window to the screen, the split view pushed it back to its minimum, and the resize fitted it again.
        #expect(window.frame.width >= minimum.width && window.frame.height >= minimum.height, "\(window.frame)")
        window.contentView = nil
        window.close()
    }

    // MARK: - Pictures

    @Test("Each persona's window, Home, list and New case, drawn with their own cases", arguments: WorkProfile.offered(contentCreator: false))
    func drawShell(_ p: WorkPersona) async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("persona-shell-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp); Self.clear() }
        Self.choose(p)
        #expect(WorkProfile.persona(AppDefaults.store) == p)
        let state = try await Self.boot(p, in: temp)
        var ink: [String: Int] = [:]
        let tag = p.rawValue
        // Kept few: the window (sidebar and Home together) for everyone; the list and New case where the words differ most.
        ink["window"] = try await Self.draw("shell-window-\(tag)", RootView(), state: state, width: 1240, height: 820)
        if [.lawyer, .genealogist, .individual].contains(p) {
            ink["cases"] = try await Self.draw("shell-cases-\(tag)", CasesView(), state: state, width: 860, height: 560)
            ink["newcase"] = try await Self.draw("shell-newcase-\(tag)", NewCaseSheet { _ in }, state: state, width: 560, height: 640)
        }
        for (screen, n) in ink.sorted(by: { $0.key < $1.key }) { #expect(n > 2_000, "\(tag) \(screen) drew almost nothing (\(n))") }
        await state.shutdown()
    }
}

#endif