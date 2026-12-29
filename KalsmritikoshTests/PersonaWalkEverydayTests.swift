//
//  PersonaWalkEverydayTests.swift
//  KalsmritikoshTests
//
//  Persona walk 2026-12-07 (owner: "think yourself as each persona … is it look like any persona daily environment they
//  used to work?"). Search, Ask, Settings, Help, Everything else and Professional Jobs in each profession's words: the
//  searches they would type (each one a valid case search), the question in Ask's composer, the screens they open most
//  first in Everything else, their profession first on Professional Jobs, their working day and recipe first in Help.
//  Presentation only — the same search runs and the same answer is given whoever asks. The screens are drawn off-screen
//  on a temporary ledger, with the persona chosen in the test host's own preferences (AppDefaults.store) and passed to
//  the views as `personaOverride`; the pictures are attached to the test result on white, 860 px wide, and kept in
//  docs/evidence/persona-walk-2026-12-07/everyday/. The generated help documents are attached too (the sandboxed host
//  cannot write into the repository), so docs/ is regenerated from the result.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import Foundation
import SwiftUI
import AppKit
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Persona walk — Search, Ask, Settings, Help, Everything else and Professional Jobs as each persona sees them", .serialized)
struct PersonaWalkEverydayTests {

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }

    // MARK: - Words

    @Test("Each persona's searches are valid case searches; examples, hints, tools and the working day use plain words")
    func everydayWords() {
        for p in WorkPersona.allCases {
            let examples = PersonaEveryday.searchExamples(p)
            #expect(examples.count == 3, "\(p)")
            for ex in examples {
                let parse = CaseSearchParser.parse(ex.caseQuery)
                #expect(parse.isValid, "\(p): “\(ex.caseQuery)” is not a valid case search: \(parse.errors)")
                #expect(!ex.words.trimmingCharacters(in: .whitespaces).isEmpty && !ex.say.isEmpty, "\(p)")
            }
            let asks = PersonaEveryday.askExamples(p)
            #expect(asks.count == 3 && Set(asks).count == 3, "\(p)")
            // The working day names a search and then a question: not the same words twice.
            #expect(asks[0] != examples[0].say && asks.allSatisfy { $0.hasSuffix("?") }, "\(p)")
            #expect(PersonaEveryday.askPrompt(p, inCase: true).contains("this \(p.caseWord)") && PersonaEveryday.askPrompt(p, inCase: true).hasSuffix(asks[0]), "\(p)")
            #expect(PersonaEveryday.askPrompt(p, inCase: false).contains("your documents"), "\(p)")
            let tools = PersonaEveryday.dailyTools(p)
            #expect((5...6).contains(tools.count) && Set(tools.map(\.destination)).count == tools.count, "\(p)")
            for t in tools {
                #expect(HelpRegistry.screenTopic(for: t.destination) != nil, "\(p): \(t.destination) has no help")
                #expect(t.destination.requiredPack == nil, "\(p): \(t.destination) needs a pack")
            }
            let day = PersonaEveryday.workingDay(p)
            #expect(day.hasPrefix("A working day:") && day.contains(examples[0].say) && day.contains(asks[0]), "\(p)")
            var text = [PersonaEveryday.searchHint(p), day, PersonaEveryday.settingsLead(p), PersonaEveryday.jobsLead(p)]
            text += examples.map(\.say) + asks + tools.flatMap { [$0.name, $0.what] }
            let all = text.joined(separator: " ")
            #expect(EvidenceWords.engineWordsIn(all).isEmpty, "\(p): \(EvidenceWords.engineWordsIn(all))")
            for word in [#"\bpersonas?\b"#, "knowledge base", #"\bpassages?\b"#, "on-device model"] {
                #expect(all.range(of: word, options: [.regularExpression, .caseInsensitive]) == nil, "\(p): \(word)")
            }
        }
        #expect(PersonaEveryday.oneCase(.forensicAccountant) == "an engagement" && PersonaEveryday.oneCase(.lawyer) == "a matter")
        #expect(PersonaEveryday.oneCase(.investigator) == "an investigation")
        #expect(PersonaEveryday.dailyTools(.lawyer).first?.destination == .privilegeStudio)
        #expect(PersonaEveryday.dailyTools(.forensicAccountant).first?.name == "Where the money went")
    }

    @Test("Help: each recipe opens with the profession's working day and its own New label; the person's recipe is listed first")
    func helpFollowsPersona() {
        let recipes = HelpRegistry.topics(of: .persona)
        for entry in HelpRegistry.personaOrder {
            guard let p = WorkPersona(applicationID: entry.applicationID), let r = recipes.first(where: { $0.persona == entry.label }) else {
                Issue.record("\(entry.label)"); continue
            }
            #expect(r.notes.first == PersonaEveryday.workingDay(p), "\(entry.label)")
            #expect(r.steps.first?.contains("press “\(ShellWords.for(p).newLabel)”") == true, "\(entry.label)")
            #expect(PersonaEveryday.recipeID(p) == r.id, "\(entry.label)")
            let ordered = PersonaEveryday.recipesFirst(recipes, persona: p)
            #expect(ordered.first?.id == r.id && ordered.count == recipes.count && Set(ordered.map(\.id)) == Set(recipes.map(\.id)), "\(entry.label)")
        }
        #expect(HelpRegistry.topics(of: .persona).first { $0.persona == "Lawyer / Professional Reviewer" }?.steps.first?.contains("“New matter…”") == true)
        #expect(PersonaEveryday.recipeID(.contentCreator) == nil)
        #expect(PersonaEveryday.recipesFirst(recipes, persona: .contentCreator).map(\.id) == recipes.map(\.id))
        #expect(HelpRegistry.screenTopic(for: .moreTools)?.summary.hasPrefix("Your everyday tools first") == true)
        #expect(HelpRegistry.screenTopic(for: .work)?.summary.contains("“Other professions…”") == true)
    }

    @Test("Follow-up 2026-12-08: Get started says the persona's own buttons; Help's buttons wrap; Ask in plain words; Everything else once each")
    func followUpWords() throws {
        // Get started (and every topic) in the persona's own button names; the investigator's help is unchanged.
        let start = HelpRegistry.getStarted
        #expect(start.steps[1].contains("Press “New case…”") && start.controls.contains("New case…"))
        let lawyer = PersonaEveryday.personalised(start, .lawyer)
        #expect(lawyer.steps[1].hasPrefix("Start a matter. Press “New matter…”"), "\(lawyer.steps[1])")
        #expect(lawyer.steps[4].contains("“Ask about this matter”") && !lawyer.steps.joined().contains("“New case…”"))
        #expect(lawyer.id == start.id && lawyer.controls == start.controls)
        #expect(PersonaEveryday.personalised(start, .investigator) == start && PersonaEveryday.personalised(start, .compliance) == start)
        let own = PersonaEveryday.personalised(start, .individual)
        #expect(own.steps[1].hasPrefix("Start my file. Press “New file…”") && own.steps[1].contains("Guided steps") && !own.steps[1].contains("Professional Jobs"))
        let fill = try #require(HelpRegistry.topic("task-case-auto-fill"))
        #expect(PersonaEveryday.personalised(fill, .genealogist).steps.joined().contains("“Auto-fill this research case”"))
        // Help's header: the buttons go onto two lines rather than being cut off.
        let guide = try Self.src("Kalsmritikosh/UI/GuideView.swift")
        #expect(guide.contains("ViewThatFits(in: .horizontal)") && guide.contains("PersonaEveryday.personalised(topic, persona)"))
        // Ask's popover in plain words.
        let ask = try Self.src("Kalsmritikosh/UI/AskView.swift")
        #expect(!ask.contains("The engine retrieves") && !ask.contains("domain experts") && !ask.contains("Answering intelligence"))
        // Everything else: plain names in the full list, and a screen already in "Your everyday tools" is not listed again.
        for (dest, name) in MoreToolsView.plainNames {
            #expect(EvidenceWords.engineWordsIn(name).isEmpty, "\(dest): \(name)")
            #expect(PaletteCatalog.entries().first { $0.id == "go.\(dest.rawValue)" }?.keywords.contains(name.lowercased()) == true, "\(dest) not found by “\(name)”")
        }
        #expect(MoreToolsView.listName(.matrix, .for(.lawyer)) == "One question to every document" && MoreToolsView.listName(.work, .for(.individual)) == "Guided steps")
        let all = Destination.Group.allCases.flatMap(\.items)
        for p in WorkPersona.allCases {
            let mine = Set(PersonaEveryday.dailyTools(p).map(\.destination))
            let full = MoreToolsView.fullList(all, showAll: true, everyday: mine)
            #expect(Set(full).isDisjoint(with: mine), "\(p)")
            // Track B (2026-12-09): a screen merged into another is reached through the merged screen listed in its place.
            let shown = Set(full).union(mine)
            for d in all { #expect(MoreToolsView.reachable(d, in: shown), "\(p): \(d) is neither in the everyday list nor the full list") }
        }
        // Every screen is still one palette search away.
        let palette = Set(PaletteCatalog.entries().map(\.id))
        for d in Destination.allCases { #expect(palette.contains("go.\(d.rawValue)"), "\(d)") }
    }

    @Test("The screens read the persona's words: Search, case search, Ask, Settings, Help, Everything else, Professional Jobs")
    func screensUseTheWords() throws {
        let search = try Self.src("Kalsmritikosh/UI/SearchView.swift")
        #expect(search.contains("PersonaEveryday.searchExamples(persona)") && !search.contains("Search your knowledge base"))
        let caseSearch = try Self.src("Kalsmritikosh/UI/CaseSearchPanel.swift")
        #expect(caseSearch.contains("Button(ex.say) { model.text = ex.caseQuery }"))   // fills the text; runs only on Search
        let ask = try Self.src("Kalsmritikosh/UI/AskView.swift")
        #expect(ask.contains("PersonaEveryday.askPrompt(persona, inCase: caseScope != nil)") && !ask.contains("\"Message Investigations Made Easy…\""))
        #expect(ask.contains("SHIP_DECISIONS / P8.3 — Ask opens BLANK"))   // still no suggestion grid
        let settings = try Self.src("Kalsmritikosh/UI/SettingsView.swift")
        #expect(settings.contains("PersonaEveryday.settingsLead(") && !settings.contains("picks the best on-device model"))
        let guide = try Self.src("Kalsmritikosh/UI/GuideView.swift")
        #expect(guide.contains("PersonaEveryday.recipesFirst(") && guide.contains("PersonaEveryday.workingDay(persona)"))
        let more = try Self.src("Kalsmritikosh/UI/NavigationAreas.swift")
        #expect(more.contains("PersonaEveryday.dailyTools(persona)") && more.contains("Text(\"Your everyday tools\")"))
        let jobs = try Self.src("Kalsmritikosh/UI/PersonaJobsView.swift")
        #expect(jobs.contains("Button(\"Other professions…\")") && jobs.contains("Label(words.newLabel, systemImage: \"plus\")"))
        #expect(jobs.contains("Text(\"Choose a professional focus\")"))   // every profession stays one click away
    }

    // MARK: - Pictures

    static let keys = PersonaWalkShellTests.keys + [MoreToolsView.showAllKey]

    /// Boot a temporary ledger with one of the persona's own cases opened from its usual subject; returns the case.
    static func boot(_ p: WorkPersona, in temp: URL) async throws -> (AppState, AskCaseScope) {
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("ledger.sqlite"))
        let cases = try #require(state.investigationCases)
        let svc = try #require(state.caseFiles)
        let title = PersonaWalkShellTests.cases(for: p)[0]
        let ws = Workspace(title: title)
        try await #require(state.workspaces).upsert(ws)
        let opened = Date().addingTimeInterval(-9 * 86_400)
        let c = try await cases.createCase(workspaceID: ws.id, title: title, actor: "Ada", at: opened)
        if let t = CaseTemplate.template(id: p.defaultSubject) {
            try await svc.applyTemplate(t, caseID: c.id, workspaceID: ws.id, actor: "Ada", at: opened)
        }
        return (state, AskCaseScope(caseID: c.id, workspaceID: ws.id, title: title))
    }

    /// The picture on white, at most 860 px wide (an off-screen draw has no window behind it).
    static func onWhite(_ data: Data, width: Int = 860) -> Data? {
        guard let cg = NSBitmapImageRep(data: data)?.cgImage else { return nil }
        let scale = min(1, Double(width) / Double(cg.width))
        let w = Int(Double(cg.width) * scale), h = Int(Double(cg.height) * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])
    }

    static func draw<V: View>(_ name: String, _ p: WorkPersona, _ view: V, state: AppState, width: CGFloat = 860, height: CGFloat = 640) async throws -> Int {
        let framed = view
            .environment(\.personaOverride, p)
            .defaultAppStorage(AppDefaults.store)
            .environment(\.colorScheme, .light)
            .background(Color.white)
        let n = try await CaseScreensRenderTests.render(name, framed, state: state, width: width, height: height)
        if let png = try? Data(contentsOf: CaseScreensRenderTests.outDir.appendingPathComponent(name + ".png")), let white = onWhite(png) {
            Attachment.record(white, named: name + ".png")
        }
        return n
    }

    /// Which screens are drawn for whom: the most telling ones, about twenty pictures in all.
    static let shots: [WorkPersona: [String]] = [
        .investigator: ["search", "tools"],
        .lawyer: ["caseSearch", "askCase", "tools", "help", "jobs"],
        .forensicAccountant: ["search", "tools"],
        .journalist: ["ask"],
        .researcher: ["ask"],
        .siu: ["caseSearch", "jobs"],
        .compliance: ["settings"],
        .genealogist: ["search", "help", "settings"],
        .individual: ["search", "tools", "jobs"],
    ]

    @Test("Each persona's everyday screens, drawn with one of their own cases", arguments: WorkProfile.offered(contentCreator: false))
    func drawEveryday(_ p: WorkPersona) async throws {
        let wanted = Self.shots[p] ?? []
        guard !wanted.isEmpty else { return }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("persona-everyday-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp); for k in Self.keys { AppDefaults.store.removeObject(forKey: k) } }
        PersonaWalkShellTests.choose(p)
        #expect(WorkProfile.persona(AppDefaults.store) == p)
        let (state, scope) = try await Self.boot(p, in: temp)
        let tag = p.rawValue
        var ink: [String: Int] = [:]
        for shot in wanted {
            let name = "everyday-\(shot)-\(tag)"
            switch shot {
            case "search": ink[shot] = try await Self.draw(name, p, SearchView(), state: state, height: 620)
            case "caseSearch":
                ink[shot] = try await Self.draw(name, p, CaseSearchPanel(caseID: scope.caseID, actor: "Ada", embedded: true) {}, state: state, height: 560)
            case "ask": ink[shot] = try await Self.draw(name, p, AskView(), state: state, height: 600)
            case "askCase": ink[shot] = try await Self.draw(name, p, AskView(caseScope: scope), state: state, height: 600)
            case "tools": ink[shot] = try await Self.draw(name, p, MoreToolsView { _ in }, state: state, height: 760)
            case "help": ink[shot] = try await Self.draw(name, p, GuideView { _ in }, state: state, height: 900)
            case "settings": ink[shot] = try await Self.draw(name, p, SettingsView(), state: state, height: 640)
            case "jobs": ink[shot] = try await Self.draw(name, p, PersonaJobsView(), state: state, height: 640)
            default: Issue.record("unknown shot \(shot)")
            }
        }
        for (screen, n) in ink.sorted(by: { $0.key < $1.key }) { #expect(n > 2_000, "\(tag) \(screen) drew almost nothing (\(n))") }
        await state.shutdown()
    }

    // MARK: - Generated help documents

    /// The generated help documents, attached to the result: the test host cannot write into the repository, and its
    /// console is not always captured; docs/ is refreshed from these attachments (HelpRegistryTests checks they match).
    @Test("The generated help documents are attached to the result")
    func attachGeneratedDocs() {
        let docs: [(String, String)] = [("USER_MANUAL.md", HelpDocsRenderer.manual()), ("HELP_COVERAGE_MATRIX.md", HelpDocsRenderer.coverageMatrix()),
                                        ("BEGINNER_GUIDE.md", HelpDocsRenderer.beginnerGuide()), ("INTEROP_CONTRACTS.md", InteropContracts.markdown())]
        for (name, text) in docs {
            #expect(!text.isEmpty, "\(name)")
            Attachment.record(Data(text.utf8), named: name)
        }
    }
}

#endif