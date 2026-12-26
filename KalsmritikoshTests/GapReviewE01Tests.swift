//
//  GapReviewE01Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E01 (P0) — keep case searches inside the case. A search or question asked in case A carries A;
//  a failed read, a missing case or a case switch while it is on its way HOLDS it (kept, not run) with Retry / Choose case /
//  Search whole library; the search widens only by the person's choice; a plain library search without a case is unchanged.
//  Model and navigation level (the Search area's state, the open-case read, the keyboard / menu / Ask-sheet routes).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E01 — case searches stay in the case")
struct GapReviewE01Tests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func source(_ path: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    let a = UUID(), b = UUID()
    /// A query only case B's documents could answer (the supplier's unique amount).
    let query = "Harbour Supplies 48,215.07"

    @Test("A failed read holds the query in case A: nothing runs in the library or anywhere else until the person chooses")
    func failedRead() {
        for mode in SearchMode.allCases {
            var s = SearchAreaState(activeCase: a)
            s.receive(SearchHandoff(caseID: a, query: query, mode: mode))
            #expect(s.release(mode: mode) == nil, "ran before the case was read")
            s.caseLoadFailed(a, missing: false)
            #expect(s.hold == .unreadable)
            #expect(s.scope == .activeCase(a), "a failed read widened the search")
            #expect(s.release(mode: mode) == nil && s.waiting?.query == query, "the query was not kept unsubmitted")
            // Retry → the case reads → the query runs in A.
            #expect(s.retry() == a)
            #expect(s.release(mode: mode) == nil, "ran while the case was read again")
            s.caseLoaded(a)
            let ran = s.release(mode: mode)
            #expect(ran?.query == query && s.scope == .activeCase(a))
        }
    }

    @Test("A missing case holds; only “Search whole library” widens, and then the kept query runs there")
    func missingCase() {
        var s = SearchAreaState(activeCase: a)
        s.receive(SearchHandoff(caseID: a, query: query, mode: .find))
        s.caseLoadFailed(a, missing: true)
        #expect(s.hold == .missing && s.scope == .activeCase(a))
        #expect(s.release(mode: .find) == nil)
        s.widen()
        #expect(s.hold == nil && s.scope == .library)
        #expect(s.release(mode: .find)?.query == query)
    }

    @Test("Case switched while the query was on its way: held for the case it was asked in, never run in the other")
    func caseSwitch() {
        var s = SearchAreaState(activeCase: a)
        s.receive(SearchHandoff(caseID: a, query: query, mode: .ask))
        s.caseChanged(b)                    // B opened before A was read
        #expect(s.hold == .caseSwitched(intended: a))
        s.caseLoaded(b)
        #expect(s.release(mode: .ask) == nil, "A's question ran in B")
        // A handoff for A arriving when B is already open is held the same way.
        var t = SearchAreaState(activeCase: b)
        t.caseLoaded(b)
        t.receive(SearchHandoff(caseID: a, query: query, mode: .find))
        #expect(t.hold == .caseSwitched(intended: a) && t.release(mode: .find) == nil)
        // Retry opens the case it was asked in; there it runs.
        #expect(s.retry() == a)
        s.caseChanged(a)
        #expect(s.hold == nil && s.release(mode: .ask) == nil)
        s.caseLoaded(a)
        #expect(s.release(mode: .ask)?.query == query)
    }

    @Test("“Choose case…”: the next case the person opens is where the kept query runs")
    func chooseCase() {
        let c = UUID()
        var s = SearchAreaState(activeCase: a)
        s.receive(SearchHandoff(caseID: a, query: query, mode: .find))
        s.caseLoadFailed(a, missing: true)
        s.chooseCase()
        s.caseChanged(c)
        #expect(s.hold == nil && s.waiting?.caseID == c)
        s.caseLoaded(c)
        let ran = s.release(mode: .find)
        #expect(ran?.query == query && s.scope == .activeCase(c))
    }

    @Test("A query from the case after the person widened runs back in the case; a plain library search is unchanged")
    func plainLibraryUnchanged() {
        // No case open: the library, at once, no hold.
        var lib = SearchAreaState(activeCase: nil)
        lib.receive(SearchHandoff(caseID: nil, query: query, mode: .find))
        #expect(lib.hold == nil && lib.scope == .library)
        #expect(lib.release(mode: .find)?.query == query)
        // The person widened in A, then "Open in Search" from A: back to A, never the library.
        var s = SearchAreaState(activeCase: a)
        s.caseLoaded(a)
        s.widen()
        s.receive(SearchHandoff(caseID: a, query: query, mode: .ask))
        #expect(s.scope == .activeCase(a))
        #expect(s.release(mode: .ask)?.query == query)
        // A plain query (no case named) in a case scope runs in the case, as before.
        var p = SearchAreaState(activeCase: a)
        p.caseLoaded(a)
        p.receive(SearchHandoff(caseID: nil, query: query, mode: .find))
        #expect(p.release(mode: .find) != nil && p.scope == .activeCase(a))
        // The existing scope rules stand: closing the case is the library.
        p.caseChanged(nil)
        #expect(p.scope == .library && p.hold == nil)
    }

    actor Gate {
        var started = false
        func start() { started = true }
        func isStarted() -> Bool { started }
    }

    @Test("The open-case read: an earlier slow read finishing last is discarded; a failure or a missing case shows no case facts")
    @MainActor func openCaseRead() async {
        let m = ActiveCaseModel()
        let gate = Gate()
        let factsA = ContextLabel.CaseFacts(title: "A", inScope: 3, excluded: 0)
        let factsB = ContextLabel.CaseFacts(title: "B", inScope: 5, excluded: 1)
        let wsA = UUID(), wsB = UUID()
        let slow = Task { @MainActor in
            await m.load(raw: a.uuidString) { _ in
                await gate.start()
                try await Task.sleep(for: .milliseconds(300))
                return ActiveCaseModel.Read(workspaceID: wsA, facts: factsA)
            }
        }
        while !(await gate.isStarted()) { await Task.yield() }
        await m.load(raw: b.uuidString) { _ in ActiveCaseModel.Read(workspaceID: wsB, facts: factsB) }
        await slow.value
        #expect(m.caseID == b && m.facts == factsB && m.workspaceID == wsB && m.outcome == .ready(b), "the slow read of A landed last")
        // A failed read: no facts of any case, the outcome says unreadable.
        struct Broken: Error {}
        await m.load(raw: a.uuidString) { _ in throw Broken() }
        #expect(m.caseID == nil && m.facts == nil && m.outcome == .unreadable(a))
        await m.load(raw: a.uuidString) { _ in nil }
        #expect(m.caseID == nil && m.missing && m.outcome == .missing(a))
        await m.load(raw: "") { _ in nil }
        #expect(m.outcome == nil && !m.missing)
    }

    @Test("Routes carry the case: the Ask sheet's Open in Search, the header box (keyboard) and the menu bar")
    func routesCarryTheCase() {
        let file = Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(file.contains("appState.pendingSearchHandoff = SearchHandoff(caseID: s.caseHeader.id, query: askDraft, mode: .ask)"))
        #expect(file.contains("onDraftChange: { askDraft = $0 }"))
        let root = Self.source("Kalsmritikosh/UI/RootView.swift")
        #expect(root.contains("appState.pendingSearchHandoff = SearchHandoff(caseID: ActiveCaseContext.caseID(), query: q, mode: .find)"))
        let menu = Self.source("Kalsmritikosh/UI/MenuBarAskView.swift")
        #expect(menu.contains("SearchHandoff(caseID: ActiveCaseContext.caseID(), query: text, mode: .ask)"))
        #expect(menu.contains("SearchHandoff(caseID: ActiveCaseContext.caseID(), query: text, mode: .find)"))
        // The Search area never hands a held query to the library, and shows the hold panel instead of any results.
        let areas = Self.source("Kalsmritikosh/UI/NavigationAreas.swift")
        #expect(!areas.contains("if let q = caseSeed { caseSeed = nil; appState.pendingSearchQuery = q }"))
        #expect(!areas.contains("state.caseChanged(nil)"))
        #expect(areas.contains("if let hold = state.hold {\n            SearchHoldPanel("))
        // The hold's words come from the catalogue, in every interface language.
        #expect(SearchHoldText.line(.unreadable, mode: .find).contains("Nothing was searched"))
    }

    /// Follow-up 2026-12-15: with a case open, the header box searches that case — the library's empty screen says so
    /// instead of "Type in the search box at the top"; without a case the wording is unchanged. Both from the catalogue,
    /// translated into the ten languages.
    @Test("The library's empty screen says the top search box searches the open case when one is open; unchanged without a case")
    func emptyScreenWordingFollowsTheOpenCase() throws {
        let view = Self.source("Kalsmritikosh/UI/SearchView.swift")
        let caseWords = "With a case open, the search box at the top searches that case. The examples below search every document; a word search answers at once, without waiting for AI."
        let libraryWords = "Type in the search box at the top; a word search answers at once, without waiting for AI."
        #expect(view.contains("@AppStorage(ActiveCaseContext.key, store: AppDefaults.store) private var activeCaseRaw"))
        let branch = try #require(view.range(of: "if ActiveCaseContext.caseID(raw: activeCaseRaw) != nil {"))
        let caseLine = try #require(view.range(of: "String(localized: \"\(caseWords)\", bundle: L10n.bundle)"))
        let libraryLine = try #require(view.range(of: "String(localized: \"\(libraryWords)\", bundle: L10n.bundle)"))
        #expect(branch.upperBound < caseLine.lowerBound && caseLine.upperBound < libraryLine.lowerBound)
        #expect(view.contains("Text([PersonaEveryday.searchHint(persona), boxHint].joined(separator: \" \"))"))
        // In the catalogue with all ten translations.
        let data = try Data(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/Localizable.xcstrings"))
        struct Unit: Decodable { let value: String }
        struct Loc: Decodable { let stringUnit: Unit? }
        struct Entry: Decodable { let localizations: [String: Loc]? }
        struct Catalogue: Decodable { let strings: [String: Entry] }
        let catalogue = try JSONDecoder().decode(Catalogue.self, from: data)
        for key in [caseWords, libraryWords] {
            let entry = try #require(catalogue.strings[key], "\(key) not in the catalogue")
            for lang in ["de", "es", "fr", "hi", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"] {
                let value = entry.localizations?[lang]?.stringUnit?.value ?? ""
                #expect(!value.isEmpty, "\(lang): \(key)")
            }
        }
    }
}
