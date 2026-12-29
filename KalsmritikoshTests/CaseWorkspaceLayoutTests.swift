//
//  CaseWorkspaceLayoutTests.swift
//  KalsmritikoshTests
//
//  CS6 (owner instructions 2026-12-10, Deep Engineering §8): the visible case workspace, tested at real window sizes.
//    • One case title and status (the map's header names the map only); the procedure compactly beside the context line.
//    • "Search case records" and "Find on this map" told apart (icons, places, VoiceOver words, identifiers); the count of
//      files not read stays visible, their names and reasons behind one accessible action.
//    • The details (inspector) anchored to the height they are given, with Close / Open source / Link to another item… in
//      a footer that keeps its keys; the explicit link command and the drag open the same editor and record the same line.
//    • The hover card fits the map's height ("N more" when cut).
//    • Found names are candidates: ordinary words set aside, "Not a name" recorded append-only and shown again on request.
//    • Keyboard-only link, undo and replay.
//    • Off-screen pictures of the whole workspace (header, map, details, footer) at 1,100 × 720 pt in five languages.
//  Synthetic temporary ledgers only; the pictures act as "Ada".
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

private func cs6Source(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

// MARK: - One title, two searches, the notice, the footer

@MainActor
@Suite("CS6 — the case workspace's header, searches, notice and footer")
struct CaseWorkspaceChromeTests {

    @Test("One case title and status: the case header has them; the map's header names the map, not the case, and shows no second stage")
    func oneTitle() throws {
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        let header = try #require(map.range(of: "private var header: some View {"))
        let end = try #require(map.range(of: "private var workspaceIsShort", range: header.upperBound..<map.endIndex))
        let body = String(map[header.upperBound..<end.lowerBound])
        #expect(!body.contains("Text(s.caseHeader.title)") && !body.contains("StageChip("), "the map header repeats neither title nor stage")
        #expect(body.contains("workspace.map.heading") && body.contains("accessibilityIdentifier(\"case.map.heading\")"))
        #expect(body.contains("if !compactChrome {"), "the Preview note is with the case details, not in the folded row")
        let file = try cs6Source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(file.contains("accessibilityIdentifier(\"case.title\")") && file.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(file.contains("CaseProcedureLine(caseID: model.caseID, compact: true, showsOpenButton: false)"), "the procedure, compactly, on the context line")
        // Case toolbar 2026-12-20: Change…, History and Procedure… are items of the header's Case menu.
        #expect(file.contains("CaseContextStrip(caseID: model.caseID, showsActions: false)"))
        #expect(file.contains("accessibilityIdentifier(\"case.menu.case\")") && file.contains("accessibilityIdentifier(\"caseContext.change\")")
                && file.contains("accessibilityIdentifier(\"caseProcedure.open\")"))
    }

    @Test("Search case records and Find on this map: different icons, places, identifiers and VoiceOver hints")
    func twoSearches() throws {
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(map.contains("Image(systemName: \"scope\")") && map.contains("accessibilityIdentifier(\"case.map.find\")"))
        #expect(map.contains("workspace.find.a11y.hint"))
        let file = try cs6Source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(file.contains("systemImage: \"doc.text.magnifyingglass\"") && file.contains("accessibilityIdentifier(\"case.search.open\")"))
        #expect(file.contains("workspace.search.a11y.hint"))
    }

    @Test("Add documents: the notice keeps the counts; the names and reasons are behind “Which files, and why…”")
    func addNotice() {
        var r = CaseDocumentsAddReceipt()
        r.added = (1...9).map { "doc-\($0).pdf" }
        r.notRead = [.init(name: "scan-receipt-unreadable.pdf", reason: "reading failed (no text could be read from it)")]
        r.included = 10
        let short = L10n.withLanguage(.en) { r.shortSummary }
        #expect(short == "10 documents added to the case · 1 not read")
        #expect(!short.contains("scan-receipt-unreadable.pdf"), "the file name is behind the action, not in the line")
        #expect(r.hasDetails)
        let groups = L10n.withLanguage(.en) { CaseAddNoticeDetails.groups(r) }
        #expect(groups.count == 1 && groups[0].lines == ["scan-receipt-unreadable.pdf — reading failed (no text could be read from it)"])
        #expect(r.summary.contains("1 not read: scan-receipt-unreadable.pdf"), "the full receipt is unchanged")
        let de = L10n.withLanguage(.de) { r.shortSummary }
        #expect(de != short && de.contains("10") && de.contains("1"))
        var none = CaseDocumentsAddReceipt(); none.added = ["a.pdf"]
        #expect(!none.hasDetails)
    }

    @Test("The footer: the counts keep their line (beside the commands, else above them), Coverage and Legend fall back to icons last; one anchor per popover")
    func footer() throws {
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(map.contains("countsLine(wraps: false).fixedSize(horizontal: true, vertical: false)"))
        #expect(map.contains("countsLine(wraps: true)") && map.contains("footerControls(iconOnly: true)"))
        #expect(map.components(separatedBy: "popover(isPresented: $showCoverage)").count == 2)
        #expect(map.components(separatedBy: "popover(isPresented: $showLegend)").count == 2)
    }
}

// MARK: - The details, the link paths and the keyboard

@MainActor
@Suite("CS6 — the details' footer, the two link paths and the keyboard", .serialized)
struct CaseWorkspaceLinkPathTests {

    @Test("The explicit link command and the drag open the same editor (a new line) and record the same line; Undo withdraws each", arguments: ["drag", "command"])
    func bothPaths(_ path: String) async throws {
        let r = try await CaseMapP4Rig.make()
        let (model, service) = try await r.model()
        if path == "drag" {
            #expect(model.startLinkFromDrag(from: r.person, to: r.payment, anchor: CGPoint(x: 40, y: 40)))
        } else {
            #expect(model.startLinkFromCommand(r.person))
        }
        let request = try #require(model.linkEditor)
        #expect(request.mode == .new && request.draft.from == r.person)
        var draft = request.draft
        if path == "command" {
            #expect(draft.to == nil && request.anchor == nil, "the command chooses the other item in the editor (a sheet, not a popover)")
            draft.to = r.payment
        } else {
            #expect(draft.to == r.payment && request.anchor != nil)
        }
        draft.type = .approved
        draft.rationale = "The board minutes say he approved it"
        draft.source = r.passage
        #expect(draft.problem == nil)
        await model.saveFromEditor(draft, mode: request.mode, repository: service.repository, actor: "Ada")
        #expect(model.linkEditor == nil && model.canUndo && model.undoChangesLink)
        await model.refresh(service)
        let line = try #require(model.projection?.links.first { $0.type == .approved && $0.origins.first?.kind == .investigatorLink })
        #expect(line.from == r.person && line.to == r.payment && line.sources.first?.quote == CaseMapP4Rig.quote)
        await model.undo(repository: service.repository, actor: "Ada")
        await model.refresh(service)
        #expect(model.projection?.links.contains { $0.id == line.id } == false)
    }

    @Test("No link is started from an item that cannot be linked, the same item, or a recorded (read-only) state")
    func linkGuards() async throws {
        let r = try await CaseMapP4Rig.make()
        let (model, _) = try await r.model()
        #expect(!model.startLinkFromDrag(from: r.person, to: r.person, anchor: .zero))
        let missing = CaseMapNodeID(caseID: r.caseID, kind: .person, id: UUID())
        #expect(!model.startLinkFromCommand(missing) && model.linkEditor == nil)
        let event = CaseMapNodeID(caseID: r.caseID, kind: .ledgerEvent, id: UUID())
        #expect(!model.canStartLink(from: event))
    }

    @Test("Keyboard-only: L and ⌃⌘L link, ⌃⌘O opens the source, ⌃⌘W closes the details, ⌃⌘Z undoes, ⌃⌘R replays, ⌃⌘I shows the details in a narrow window")
    func keyboard() throws {
        let inspector = try cs6Source("Kalsmritikosh/UI/CaseMapInspector.swift")
        #expect(inspector.contains(".keyboardShortcut(\"l\", modifiers: [.command, .control])") && inspector.contains("map.startLinkFromCommand(linkFrom)"))
        #expect(inspector.contains(".keyboardShortcut(\"o\", modifiers: [.command, .control])") && inspector.contains("accessibilityIdentifier(\"case.map.inspector.openSource\")"))
        #expect(inspector.contains(".keyboardShortcut(\"w\", modifiers: [.command, .control])") && inspector.contains("accessibilityIdentifier(\"case.map.inspector.close\")"))
        #expect(inspector.contains("Button(\"Link to another item…\") { map.startLinkFromCommand(n.id) }"), "the actions' button takes the same path")
        #expect(!inspector.contains("linkSheet("), "no second, separate link sheet")
        // The body scrolls; the footer is outside it.
        let body = try #require(inspector.range(of: "var body: some View {"))
        let rest = String(inspector[body.upperBound...])
        let scroll = try #require(rest.range(of: "ScrollView {")), footer = try #require(rest.range(of: "footerBar"))
        #expect(scroll.lowerBound < footer.lowerBound)
        let canvas = try cs6Source("Kalsmritikosh/UI/CaseMapCanvas.swift")
        #expect(canvas.contains(".onKeyPress(\"l\") { linkFromKeyboard(vp: vp) }") && canvas.contains("map.startLinkFromCommand(id, anchor:"))
        #expect(canvas.contains("map.startLinkFromDrag(from: from, to: to, anchor: v.location)"))
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(map.contains(".keyboardShortcut(\"z\", modifiers: [.command, .control])"))
        // Case toolbar 2026-12-20: ⌃⌘I (the details) is the case window's toolbar switch.
        #expect(try cs6Source("Kalsmritikosh/UI/CaseFileView.swift").contains(".keyboardShortcut(\"i\", modifiers: [.command, .control])"))
        let replay = try cs6Source("Kalsmritikosh/UI/CaseMapStoryViews.swift")
        #expect(replay.components(separatedBy: ".keyboardShortcut(\"r\", modifiers: [.command, .control])").count == 3, "start and stop")
        // No other control takes the new keys.
        let ui = try FileManager.default.contentsOfDirectory(atPath: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Kalsmritikosh/UI").path).filter { $0.hasSuffix(".swift") }
        for key in ["\"l\"", "\"o\"", "\"w\""] {
            let uses = try ui.reduce(0) { n, f in
                n + (try cs6Source("Kalsmritikosh/UI/" + f)).components(separatedBy: ".keyboardShortcut(\(key), modifiers: [.command, .control])").count - 1
            }
            #expect(uses == 1, "\(key) is bound once")
        }
    }

    @Test("The first openable source of an item is the one ⌃⌘O opens; none when no source has a document")
    func firstSource() async throws {
        let r = try await CaseMapP4Rig.make()
        let (model, _) = try await r.model()
        let p = try #require(model.projection)
        let withSource = p.nodes.first { $0.sources.contains { $0.objectID != nil } }
        if let n = withSource {
            #expect(CaseMapInspector.firstOpenableSource(.node(n.id), in: p)?.objectID != nil)
        }
        #expect(CaseMapInspector.firstOpenableSource(.node(r.question), in: p) == nil || withSource != nil)
    }
}

// MARK: - The hover card fits the map

@MainActor
@Suite("CS6 — the hover card never runs past the map")
struct CaseWorkspaceHoverCardTests {

    static func card(lines: Int) -> CaseMapHoverCard {
        CaseMapHoverCard(symbol: "questionmark.circle", heading: "Question: A1 — first issue: write it in Plan",
                         lines: (0..<lines).map { CaseMapHoverCard.Line(title: "Line \($0)", text: "Still the template's wording: “[Person] [did what] between [date] and [date].” \($0)") },
                         hint: "Click to open it in the details. Space shows this card for the selected item.")
    }

    /// The card's height once it has measured its forms (the run loop turned a few times), in a box of the given height.
    static func height(_ view: some View, width: CGFloat = 320, proposed: CGFloat) -> CGFloat {
        var measured: CGFloat = 0
        let root = view.frame(width: width, alignment: .topLeading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured = $0 }
            .frame(width: width, height: proposed, alignment: .topLeading)
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: proposed), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: width, height: proposed)
        for _ in 0..<6 {
            host.layoutSubtreeIfNeeded()
            let until = Date().addingTimeInterval(0.05)
            while Date() < until { _ = RunLoop.main.run(mode: .default, before: until) }
        }
        window.contentView = nil
        window.close()
        return measured
    }

    @Test("A long card fits the height it is given and says how many lines are left out; a short card is unchanged")
    func fits() {
        let long = Self.card(lines: 14)
        let free = Self.height(CaseMapHoverCardView(card: long), proposed: 2000)
        #expect(free > 400, "the long card needs more than the map gives it (\(free))")
        for limit: CGFloat in [420, 300, 220] {
            let h = Self.height(CaseMapHoverCardView(card: long, maxHeight: limit), proposed: limit)
            #expect(h <= limit + 0.5, "fits \(limit): \(h)")
        }
        let short = Self.card(lines: 2)
        #expect(abs(Self.height(CaseMapHoverCardView(card: short, maxHeight: 600), proposed: 600) - Self.height(CaseMapHoverCardView(card: short), proposed: 2000)) < 1)
        #expect(L10n.withLanguage(.en) { CaseMapHoverCardView.moreLine(9) } == "9 more — select the item to see them all in its details.")
        #expect(CaseMapHoverCardView.chosenStep([-1, 12, 8, 5], heights: [-1: 900, 12: 700, 8: 380, 5: 260], maxHeight: 400) == 8)
        #expect(CaseMapHoverCardView.chosenStep([-1, 1, 0], heights: [-1: 900, 1: 300, 0: 200], maxHeight: 100) == 0, "the shortest when none fits")
        #expect(CaseMapHoverCardView.chosenStep([-1], heights: [:], maxHeight: nil) == -1)
    }
}

// MARK: - Found names are candidates

@MainActor
@Suite("CS6 — found names: candidates, ordinary words set aside, “Not a name” recorded", .serialized)
struct CaseFoundNameReviewTests {

    @Test("Ordinary words are not names; one real name word keeps a name", arguments: [
        ("Bank transfer", true), ("Bill", true), ("Invoice INV", true), ("bank transfer", true), ("March", true), ("Re: Payment", true),
        ("2041", true), ("City Bank", false), ("Bill Evans", false), ("Asha Rao", false), ("Dalvoria Traders", false), ("Vikram", false),
        ("राजेश कुमार", false), ("王小明", false),
    ])
    func ordinaryWords(_ c: (String, Bool)) {
        #expect(CaseMapFoundNameReview.isOrdinaryWords(c.0) == c.1, "\(c.0)")
    }

    static func facts(_ r: CaseMapStoryRulesTests.PeopleRig, extra: [(UUID, String)]) -> CaseMapLedgerFacts {
        var f = CaseMapStoryRulesTests.facts(r)
        for (id, name) in extra {
            f.entities[id] = .init(id: id, name: name, kind: "person")
            f.mentions.append(.init(id: UUID(), entityID: id, objectID: r.email.object, surface: name))
        }
        return f
    }

    @Test("“Bank transfer” and “Bill” are set aside and counted, not drawn; a real name stays a faded candidate, never a person of the case")
    func setAside() async throws {
        let r = try await CaseMapStoryRulesTests.peopleRig()
        let facts = Self.facts(r, extra: [(UUID(), "Bank transfer"), (UUID(), "Bill")])
        let p = try #require(await CaseMapStoryRulesTests.load(r, facts: facts))
        #expect(p.foundNamesTotal == 1 && p.foundNamesSetAside == 2)
        #expect(!p.nodes.contains { $0.title == "Bank transfer" || $0.title == "Bill" })
        #expect(p.ledgerNotes.contains { $0.contains("“Bank transfer”") && $0.contains("“Bill”") })
        let carla = try #require(p.node(CaseMapNodeID(caseID: r.f.caseID, kind: .ledgerEntity, id: r.stranger)))
        #expect(carla.status.text == CaseMapStoryRules.foundText && carla.review == .pendingReview && CaseMapStoryRules.isFoundName(carla.id))
        #expect(p.nodes.filter { $0.id.kind == .person }.count == 2)
    }

    @Test("“Not a name” is recorded append-only with who and why; the card is not drawn; “Show again” draws it again; the ledger's entity is untouched")
    func notAName() async throws {
        let r = try await CaseMapStoryRulesTests.peopleRig()
        let facts = CaseMapStoryRulesTests.facts(r)
        var sources = caseMapSources(r.f)
        sources.ledger = { _, _, _ in facts }
        let defaults = try #require(UserDefaults(suiteName: "cs6-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: r.f.caseID, workspace: CaseWorkspaceHolder(caseID: r.f.caseID, defaults: defaults))
        let service = CaseMapService(sources: sources)
        await model.refresh(service)
        let carla = CaseMapNodeID(caseID: r.f.caseID, kind: .ledgerEntity, id: r.stranger)
        #expect(model.projection?.node(carla) != nil)
        model.select(.node(carla))
        let failed = await model.markNotAName(carla, repository: service.repository, actor: "Ada")
        #expect(failed == nil && model.selection == nil)
        await model.refresh(service)
        let p = try #require(model.projection)
        #expect(p.node(carla) == nil && p.foundNamesTotal == 0 && p.notANames.count == 1)
        #expect(p.notANames.first?.described == "Not a name: Carla Ruiz" && p.notANames.first?.recordedBy == "Ada")
        #expect(p.dismissedLines.isEmpty, "not counted as a dismissed line")
        // The person rows are untouched; a person card cannot be marked.
        let ada = CaseMapNodeID(caseID: r.f.caseID, kind: .person, id: r.ada)
        await #expect(throws: CaseMapError.self) {
            try await service.repository.markNotAName(caseID: r.f.caseID, entity: ada, name: "Ada Shah", reason: "x", actor: "Ada")
        }
        // Show again: a second row, the first kept.
        await model.restoreName(try #require(p.notANames.first), repository: service.repository, actor: "Ada")
        await model.refresh(service)
        #expect(model.projection?.node(carla) != nil && model.projection?.notANames.isEmpty == true)
        let rows = try await service.repository.dismissals(caseID: r.f.caseID)
        #expect(rows.count == 2 && rows.map(\.action) == [.dismissed, .restored])
        // Restoring twice is refused.
        await #expect(throws: CaseMapError.self) {
            try await service.repository.restoreName(caseID: r.f.caseID, rows[0], reason: "again", actor: "Ada")
        }
    }
}

// MARK: - Pictures of the whole workspace

@MainActor
@Suite("CS6 — the whole case workspace drawn at 1,100 × 720 pt in five languages", .serialized)
struct CaseWorkspaceRenderTests {

    /// The walk's case (an investigator's supplier-payment case), read once, with the notice of an "Add documents…" that had
    /// one unreadable file, an item selected, and a notice from the map (the "alert" of the walk's picture).
    @Test("Header, map strip, map, details with their footer, and the footer's counts — en, de, hi, zh-Hans, zh-Hant × default, larger text, narrow (900 pt); and the hover card over a short map")
    func workspace() async throws {
        let rig = try await PersonaWalkCaseTests.makeCase(.investigator)
        defer { PersonaWalkCaseTests.forget(rig.caseID); try? FileManager.default.removeItem(at: rig.temp) }
        PersonaWalkCaseTests.preset(rig, tab: nil)
        let model = CaseFileModel(caseID: rig.caseID, workspaceID: rig.workspaceID)
        await model.load(rig.state)
        let service = try #require(CaseMapServiceFactory.map(rig.state))
        await model.map.refresh(service)
        let question = try #require(model.map.projection?.nodes.first { $0.id.kind == .allegation }?.id)
        var receipt = CaseDocumentsAddReceipt()
        receipt.added = ["bank-statement-7718-march.md", "statement-asha-rao.md"]
        receipt.notRead = [.init(name: "scan-receipt-unreadable.pdf", reason: "reading failed (no text could be read from it)")]
        receipt.included = 3
        var drawn: [String: Int] = [:]
        for lang in LocalizationLayoutRenderTests.languages {
            for (variant, size, width) in LocalizationLayoutRenderTests.variants {
                let tag = "\(lang.rawValue)-\(variant)"
                await L10n.withLanguage(lang) { await model.map.refresh(service) }
                L10n.withLanguage(lang) {
                    model.outputNotice = receipt.shortSummary
                    model.addNotice = CaseAddNotice(text: receipt.shortSummary, receipt: receipt)
                }
                model.map.select(.node(question))
                model.map.quickLook = false
                model.map.notice = L10n.withLanguage(lang) { CaseContextText.text("workspace.found.notAName.restored", "The name is drawn again as a candidate. Its marking stays in the case record.") }
                drawn["cs6-workspace-\(tag)"] = try LocalizationLayoutRenderTests.draw("cs6-workspace-\(tag)", CaseFileView(model: model, onBack: {}),
                                                                                    lang: lang, size: size, width: width, settle: 20, state: rig.state)
            }
            // The hover card of the selected question (Space), over the map of the recorded window.
            model.map.quickLook = true
            drawn["cs6-hovercard-\(lang.rawValue)"] = try LocalizationLayoutRenderTests.draw("cs6-hovercard-\(lang.rawValue)", CaseFileView(model: model, onBack: {}),
                                                                                         lang: lang, size: .large, width: 1100, settle: 20, state: rig.state)
            model.map.quickLook = false
        }
        for (name, ink) in drawn { #expect(ink > 4_000, "\(name) drew almost nothing (\(ink))") }
        #expect(drawn.count == 20)
        await rig.state.shutdown()
    }
}

// MARK: - Case toolbar 2026-12-20 (owner: group the case's actions the way Apple apps do)

@MainActor
@Suite("Case toolbar 2026-12-20 — the window toolbar, the primary group and the menus")
struct CaseToolbarGroupingTests {

    @Test("The window toolbar holds the display modes, search, saved views and the inspector switch; each keeps its identifier and key")
    func toolbarHoldsTheViewControls() throws {
        let file = try cs6Source("Kalsmritikosh/UI/CaseFileView.swift")
        let start = try #require(file.range(of: "@ToolbarContentBuilder private var caseToolbar: some ToolbarContent {"))
        let end = try #require(file.range(of: "private var savedViewsMenu: some View", range: start.upperBound..<file.endIndex))
        let toolbar = String(file[start.upperBound..<end.lowerBound])
        for id in ["case.map.switch", "case.map.showAs", "case.search.open", "case.map.showDetails"] {
            #expect(toolbar.contains("accessibilityIdentifier(\"\(id)\")"), "\(id) is in the window toolbar")
        }
        #expect(toolbar.contains("savedViewsMenu") && file.contains("accessibilityIdentifier(\"case.map.savedViews\")"))
        #expect(toolbar.contains(".keyboardShortcut(\"i\", modifiers: [.command, .control])"), "⌃⌘I stays the inspector's key")
        // One display control each: the map's strip no longer has Show as / Save view…, the 3D region no longer has 2D / 3D.
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(!map.contains("Picker(\"Show as\"") && !map.contains("Button(\"Save view…\")"))
        #expect(!map.contains("accessibilityIdentifier(\"case.map.showDetails\")"), "no second inspector switch over the map")
        let spatial = try cs6Source("Kalsmritikosh/UI/MacSpatialAdapter.swift")
        #expect(!spatial.contains("selection: $mode"), "the 2D / 3D Orbit choice is the toolbar's")
        #expect(spatial.contains("accessibilityIdentifier(\"map3d.fullScreen\")"), "Full screen stays with the 3D stage")
    }

    @Test("Add documents…, Auto-fill and Ask stay visible together; the Case and Tools menus hold the rest; keys kept")
    func primaryGroupAndMenus() throws {
        let file = try cs6Source("Kalsmritikosh/UI/CaseFileView.swift")
        let start = try #require(file.range(of: "private func primaryActions(iconOnly: Bool) -> some View {"))
        let end = try #require(file.range(of: "private var caseMenu: some View {", range: start.upperBound..<file.endIndex))
        let group = String(file[start.upperBound..<end.lowerBound])
        for id in ["case.addDocuments", "case.autoFill", "case.ask.open"] { #expect(group.contains("accessibilityIdentifier(\"\(id)\")")) }
        let menuEnd = try #require(file.range(of: "private var toolsMenu: some View {", range: end.upperBound..<file.endIndex))
        let caseMenu = String(file[end.upperBound..<menuEnd.lowerBound])
        for id in ["case.returnToSource", "caseContext.change", "caseContext.history", "caseProcedure.open", "case.map.preview", "case.menu.case"] {
            #expect(caseMenu.contains("accessibilityIdentifier(\"\(id)\")"), "\(id) is in the Case menu")
        }
        #expect(file.contains(".keyboardShortcut(\"[\", modifiers: [.command, .option])"), "⌥⌘[ back to the list is kept")
        let map = try cs6Source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift")
        #expect(map.contains(".keyboardShortcut(\"t\", modifiers: [.command, .control])"), "⌃⌘T still opens the case tools")
        #expect(map.contains(".keyboardShortcut(\"u\", modifiers: [.command, .control])"))
    }

    @Test("2D / 3D Orbit / List / Table / Timeline: one choice over the map's presentation and drawing; no 3D without the 3D map")
    func displayChoice() {
        #expect(CaseDisplayChoice.offered(spatial: true) == [.flat, .orbit, .list, .table, .timeline])
        #expect(CaseDisplayChoice.offered(spatial: false) == [.flat, .list, .table, .timeline], "List works without the 3D map (no Metal)")
        #expect(CaseDisplayChoice.current(.map, orbit: true) == .orbit && CaseDisplayChoice.current(.map, orbit: false) == .flat)
        #expect(CaseDisplayChoice.current(.list, orbit: true) == .list && CaseDisplayChoice.current(.timeline, orbit: false) == .timeline)
        #expect(CaseDisplayChoice.orbit.presentation == .map && CaseDisplayChoice.orbit.spatialMode == .orbit)
        #expect(CaseDisplayChoice.list.spatialMode == nil, "choosing List keeps the drawing for the next time the map shows")
        L10n.withLanguage(.en) {
            #expect(CaseDisplayChoice.flat.title(spatial: true) == "2D" && CaseDisplayChoice.orbit.title(spatial: true) == "3D Orbit")
            #expect(CaseDisplayChoice.flat.title(spatial: false) == "Map")
        }
    }

    @Test("The inspector switch: hides the details column (selection kept), or opens the drawer in a narrow window")
    func inspectorSwitch() {
        let holder = CaseWorkspaceHolder(caseID: UUID(), defaults: UserDefaults(suiteName: "case-toolbar-\(UUID().uuidString)")!)
        let map = CaseMapWorkspaceModel(caseID: holder.caseID, workspace: holder)
        #expect(map.inspectorShown)
        map.toggleInspector()
        #expect(map.inspectorHidden && !map.inspectorShown)
        map.toggleInspector()
        #expect(map.inspectorShown)
        map.inspectorIsDrawer = true
        #expect(!map.inspectorShown, "the drawer starts closed")
        map.toggleInspector()
        #expect(map.drawerOpen && map.inspectorShown && !map.inspectorHidden)
    }
}

#endif