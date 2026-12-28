//
//  GUIWalkFixes20261209Tests.swift
//  KalsmritikoshTests
//
//  The defects the on-screen walk of 2026-12-09 recorded (docs/evidence/gui-walk-2026-12-09/README.md, "Defects found"),
//  each with the check that would have caught it. Defect 2 (the AI-off search results badged "AI reading") is tested in
//  AnswerPresentationTests.offlineSearchResultsAreBadgedAsRules.
//

import Foundation
import SwiftUI
import Testing
@testable import Kalsmritikosh

@Suite("GUI walk 2026-12-09 — the walk's defects", .serialized)
struct GUIWalkFixes20261209Tests {

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: 1 — the Online bar and the screens' headers

    @Test("1: the Online bar is the first row of the detail's own stack, above the header — never a safe-area inset (the split view and its NavigationStack ignored one)")
    func onlineBarAboveTheDetail() throws {
        let app = try Self.source("Kalsmritikosh/KalsmritikoshApp.swift")
        let rootView = try Self.source("Kalsmritikosh/UI/RootView.swift")
        #expect(!app.contains("OnlineStatusBar()"), "a window-level inset: NavigationSplitView laid every header under the bar")
        #expect(!rootView.contains("{ OnlineStatusBar()"), "no inset carries the bar")
        // iOS port 2026-12-28: the header search steps aside on iPhone while the keyboard is up (showsAppHeader; always on the Mac).
        let bar = try #require(rootView.range(of: "OnlineStatusBar().environment(appState)\n                    if showsAppHeader {\n                        appHeader\n                        Divider()\n                    }\n                    detail"))
        let stack = try #require(rootView.range(of: "private var detailStack: some View {"))
        #expect(stack.upperBound < bar.lowerBound, "inside detailStack, every screen's header below it")
        #expect(rootView.contains(".modifier(BelowWindowToolbar())"), "the stack starts below the window's toolbar")
        // The measure: a stack starting 52 pt above the content layout rect's top (under the toolbar) is pushed down by 52;
        // one already below it is not moved.
        #expect(BelowWindowToolbar.overlap(viewTop: 720, layoutTop: 668) == 52)
        #expect(BelowWindowToolbar.overlap(viewTop: 668, layoutTop: 668) == 0)
        #expect(BelowWindowToolbar.overlap(viewTop: 600, layoutTop: 668) == 0)
    }

    // MARK: 3 — Investigate without AI

    @Test("3: a failed plan stops the spinner; the sheet gives one next step; the other phases are unchanged")
    func investigationStateMachine() {
        var inv: Investigation? = Investigation(question: "Who approved the payment?")
        var inFlight = true
        var error: String?
        #expect(InvestigationProgress.phase(of: inv!, inFlight: inFlight, error: error) == .planning)
        #expect(InvestigationProgress.Phase.planning.isWorking)

        // Without AI the runner fails at once — before the fix the sheet still drew "Planning sub-questions…" (no steps).
        InvestigationProgress.apply(.failed(reason: "No reasoning provider available, or the planner could not decompose the question."),
                                    investigation: &inv, inFlight: &inFlight, error: &error)
        #expect(!inFlight && error != nil)
        let failed = InvestigationProgress.phase(of: inv!, inFlight: inFlight, error: error)
        #expect(failed == .failed && !failed.isWorking, "nothing spins under a failure")
        #expect(InvestigationProgress.nextStepAfterFailure.hasPrefix("Next step:"))
        #expect(InvestigationProgress.nextStepAfterFailure.contains("Send") && !InvestigationProgress.nextStepAfterFailure.contains("provider"))

        // A stream that ends with neither a result nor a failure (cancelled) stops too.
        let open = Investigation(question: "q")
        #expect(InvestigationProgress.phase(of: open, inFlight: false, error: nil) == .stopped)

        // The working path: plan → answering → synthesizing → finished.
        var run: Investigation? = Investigation(question: "q")
        var running = true
        var none: String?
        let s1 = InvestigationStep(question: "a?"), s2 = InvestigationStep(question: "b?")
        InvestigationProgress.apply(.planReady(Investigation(id: run!.id, question: "q", steps: [s1, s2])), investigation: &run, inFlight: &running, error: &none)
        #expect(InvestigationProgress.phase(of: run!, inFlight: running, error: none) == .answering)
        let answer = VerifiedAnswer(body: "x", answerText: "x", citations: [], confidence: Confidence(0.5), refused: false, report: nil)
        InvestigationProgress.apply(.stepCompleted(stepID: s1.id, answer: answer), investigation: &run, inFlight: &running, error: &none)
        InvestigationProgress.apply(.stepCompleted(stepID: s2.id, answer: answer), investigation: &run, inFlight: &running, error: &none)
        #expect(InvestigationProgress.phase(of: run!, inFlight: running, error: none) == .synthesizing)
        var done = run!; done.synthesis = "Both."
        InvestigationProgress.apply(.finished(done), investigation: &run, inFlight: &running, error: &none)
        #expect(!running && InvestigationProgress.phase(of: run!, inFlight: running, error: none) == .finished)

        // Both sheets draw the planning spinner from the phase, not from "no steps yet".
        for path in ["Kalsmritikosh/UI/AskView.swift", "Kalsmritikosh/UI/SavedQueriesView.swift"] {
            let text = (try? Self.source(path)) ?? ""
            #expect(text.contains("InvestigationProgress.phase(of: investigation, inFlight: inFlight, error: error) == .planning"), "\(path)")
            #expect(!text.contains("if investigation.steps.isEmpty {"), "\(path)")
            #expect(text.contains("InvestigationProgress.nextStepAfterFailure"), "\(path)")
        }
    }

    // MARK: 4 — the studio gate

    @Test("4: the gate names fields by their rows' own words, never by path or UUID")
    func gateFieldNames() {
        let w = WorkplaceInvestigation.sample(now: Date(timeIntervalSince1970: 1_800_000_000))
        let values = w.gateValues
        let leave = try? #require(w.evidence.first { $0.source == "leave-record.xlsx" })
        let id = leave?.id.uuidString ?? ""
        #expect(StudioExportGate.fieldName("evidence.\(id).date", values: values) == "Evidence \u{201C}Leave record for the respondent\u{201D} — date")
        #expect(StudioExportGate.fieldName("evidence.\(id).description", values: values) == "Evidence \u{201C}leave-record.xlsx\u{201D} — description")
        let party = w.parties[0]
        #expect(StudioExportGate.fieldName("parties.\(party.id.uuidString).name", values: values) == "Parties \u{201C}P. Complainant\u{201D} — name")
        #expect(StudioExportGate.fieldName("methodologyNote", values: values) == "Methodology note")
        #expect(StudioExportGate.fieldName("entries.\(UUID().uuidString).docType", values: [:]) == "Entries — document type")
        for path in StudioExportGate.unsupportedFields(values, provenance: w.provenance) {
            let name = StudioExportGate.fieldName(path, values: values)
            #expect(name.range(of: #"[0-9A-F]{8}-[0-9A-F]{4}"#, options: .regularExpression) == nil, "\(name)")
            #expect(!name.hasPrefix("evidence.") && !name.hasPrefix("parties."), "\(name)")
        }
    }

    @MainActor
    final class Box<M> { var value: M; init(_ v: M) { value = v } }

    @MainActor
    private func settle(_ gate: StudioProvenanceGate) async {
        for _ in 0..<400 where gate.checking { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("4: \"Mark as my entries and continue\" is asked once per draft and field in a session; the fields are still marked each time")
    @MainActor func gateRemembersTheDecision() async throws {
        let box = Box(WorkplaceInvestigation.sample(now: Date(timeIntervalSince1970: 1_800_000_000)))
        let binding = Binding(get: { @MainActor in box.value }, set: { @MainActor in box.value = $0 })
        let gate = StudioProvenanceGate()
        var ran = 0
        gate.run(binding) { _ in ran += 1 }
        await settle(gate)
        #expect(gate.isPresented && ran == 0, "the worked example's fields have no source: the gate asks")
        #expect(gate.explanation.range(of: #"(evidence|parties)\.[0-9A-F]{8}-"#, options: .regularExpression) == nil,
                "the alert names the fields, not their paths: \(gate.explanation)")
        #expect(gate.explanation.contains("Evidence \u{201C}"))
        let asked = gate.fields
        gate.confirm()
        #expect(ran == 1 && !gate.isPresented)
        let marked = box.value.provenance ?? [:]
        #expect(asked.allSatisfy { marked[$0]?.investigatorEntry == true })

        // The same draft again — nothing to ask.
        gate.run(binding) { _ in ran += 1 }
        await settle(gate)
        #expect(!gate.isPresented && ran == 2)

        // Even if the marks were lost (the walk saw the question again on every Copy / Export / Print), the decision made in
        // this session covers the same fields: they are marked again and recorded, and the action runs.
        box.value.provenance = nil
        let historyBefore = box.value.history?.count ?? 0
        gate.run(binding) { _ in ran += 1 }
        await settle(gate)
        #expect(!gate.isPresented && ran == 3)
        #expect(asked.allSatisfy { box.value.provenance?[$0]?.investigatorEntry == true }, "still printed as the investigator's entries")
        #expect((box.value.history?.count ?? 0) == historyBefore + 1)
        #expect(box.value.history?.last?.action.contains("decided earlier in this session") == true)

        // A new row's field was never accepted: the gate asks.
        box.value.evidence.append(WIEvidence(descriptionText: "New note", source: "note.txt"))
        gate.run(binding) { _ in ran += 1 }
        await settle(gate)
        #expect(gate.isPresented && ran == 3)
        gate.clear()

        // Another draft: asks.
        let other = Box(WorkplaceInvestigation.sample(now: Date(timeIntervalSince1970: 1_800_000_000)))
        gate.run(Binding(get: { @MainActor in other.value }, set: { @MainActor in other.value = $0 })) { _ in ran += 1 }
        await settle(gate)
        #expect(gate.isPresented && ran == 3)
        gate.clear()

        var decisions = StudioGateDecisions()
        let draft = UUID()
        #expect(!decisions.covers(["a"], for: draft))
        decisions.record(["a", "b"], for: draft)
        #expect(decisions.covers(["a"], for: draft) && decisions.covers(["b", "a"], for: draft))
        #expect(!decisions.covers(["a", "c"], for: draft) && !decisions.covers(["a"], for: UUID()) && !decisions.covers([], for: draft))
    }

    // MARK: 5 — the export read-back

    @Test("5: the read-back waits for a write that lands after the exporter reported success; a file that never matches still fails")
    func readBackWaitsForTheWrite() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("readback-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let report = Data("# Report\nprepared 10:05\n".utf8), previous = Data("# Report\nprepared 9:05\n".utf8)
        let expected = StudioRecordRepository.sha256(report)

        // A replaced file: the previous export's bytes are there when the exporter reports success; the new ones land later.
        let replaced = dir.appendingPathComponent("replaced.txt")
        try previous.write(to: replaced)
        let late = Task.detached { try? await Task.sleep(for: .milliseconds(400)); try? report.write(to: replaced, options: .atomic) }
        #expect(await StudioStorage.readBack(replaced, expectedSHA256: expected, attempts: 12, pause: .milliseconds(100)) == .matches)
        await late.value
        // Read once (the old check), the same moment fails.
        try previous.write(to: replaced)
        #expect(await StudioStorage.readBack(replaced, expectedSHA256: expected, attempts: 1) == .differs)

        // A new file not there yet, then written.
        let fresh = dir.appendingPathComponent("fresh.txt")
        let write = Task.detached { try? await Task.sleep(for: .milliseconds(300)); try? report.write(to: fresh, options: .atomic) }
        #expect(await StudioStorage.readBack(fresh, expectedSHA256: expected, attempts: 12, pause: .milliseconds(100)) == .matches)
        await write.value

        // Never the prepared bytes: differs; never there: unreadable.
        try Data("tampered".utf8).write(to: replaced)
        #expect(await StudioStorage.readBack(replaced, expectedSHA256: expected, attempts: 3, pause: .milliseconds(20)) == .differs)
        #expect(await StudioStorage.readBack(dir.appendingPathComponent("none.txt"), expectedSHA256: expected, attempts: 2, pause: .milliseconds(20)) == .unreadable)
    }

    @Test("5: an export whose file lands late is recorded, not reported as a mismatch")
    @MainActor func lateWriteIsRecorded() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let repo = StudioRecordRepository(database: db)
        let storage = StudioStorage(studio: "workplace", legacyKey: "test.gw1209.\(UUID().uuidString)")
        storage.repositoryOverride = repo
        let m = WorkplaceInvestigation.sample(now: Date(timeIntervalSince1970: 1_800_000_000))
        storage.persist([m], app: nil)
        await storage.flush()
        let pkg = try #require(await storage.package(m, app: nil, render: { _ in "HR report for \(m.title)\n" }))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gw1209-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("the previous export\n".utf8).write(to: url)
        let text = pkg.text
        let late = Task.detached { try? await Task.sleep(for: .milliseconds(500)); try? Data(text.utf8).write(to: url, options: .atomic) }
        storage.exported(pkg, format: "markdown", writtenTo: url, app: nil)
        await storage.flush()
        await late.value
        #expect(storage.problem == nil, "\(storage.problem ?? "")")
        #expect(try await repo.exports(recordID: m.id).count == 1)
    }

    // MARK: 6 — Knowledge ▸ People

    @Test("6: the Knowledge list fills its column with a sensible minimum and ideal width; names come before the space beside them")
    func knowledgeListWidth() throws {
        let text = try Self.source("Kalsmritikosh/UI/KnowledgeView.swift")
        #expect(text.contains("static let listMinWidth: CGFloat = 360, listIdealWidth: CGFloat = 560"))
        #expect(text.contains(".frame(minWidth: Self.listMinWidth, idealWidth: Self.listIdealWidth, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)"))
        // No split view inside the window's split view (its detail drew the list at its right edge): two plain columns.
        #expect(!text.contains("NavigationSplitView {"), "Knowledge nests no split view")
        #expect(text.contains("HStack(spacing: 0) {") && text.contains(".frame(width: Self.kindsColumnWidth)"))
        #expect(text.contains(".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)"))
        #expect(text.contains(".layoutPriority(1)"))
    }

    // MARK: 7 — the legacy ACH store

    @Test("7: a throwaway ledger (--ui-test, --acceptance-case) and the test host never read this Mac's old ACH store")
    func legacyACHStoreIsTheOwnersOnly() throws {
        #expect(!ACHRepository.mayReadLegacyStore(arguments: ["app", "--ui-test", "--acceptance-case"], isTestHost: false))
        #expect(!ACHRepository.mayReadLegacyStore(arguments: ["app", "--acceptance-case"], isTestHost: false))
        #expect(!ACHRepository.mayReadLegacyStore(arguments: ["app", "--ui-test"], isTestHost: false))
        #expect(!ACHRepository.mayReadLegacyStore(arguments: ["app"], isTestHost: true))
        #expect(ACHRepository.mayReadLegacyStore(arguments: ["app"], isTestHost: false), "the person's own install still imports it")
        // This host: nothing is read, whatever the store holds.
        #expect(ACHRepository.mayReadLegacyStore() == false)
        let name = "gw1209.ach.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("[{\"old\":1}]", forKey: ACHRepository.legacyAppStorageKey)
        #expect(ACHRepository.legacyStoreBlob(defaults: defaults) == nil)
        #expect(ACHRepository.legacyStoreBlob(arguments: ["app", "--ui-test", "--acceptance-case"], isTestHost: false, defaults: defaults) == nil)
        #expect(ACHRepository.legacyStoreBlob(arguments: ["app"], isTestHost: false, defaults: defaults) == "[{\"old\":1}]")
        #expect(defaults.string(forKey: ACHRepository.legacyAppStorageKey) == "[{\"old\":1}]", "read only, never changed")
        // The view reads it only through that policy (no @AppStorage on the owner's defaults).
        let view = try Self.source("Kalsmritikosh/UI/ACHMatrixView.swift")
        #expect(!view.contains("@AppStorage(ACHRepository.legacyAppStorageKey)"))
        #expect(view.contains("guard let blob = ACHRepository.legacyStoreBlob() else { return }"))
    }

    // MARK: 8 — Review's empty state

    @Test("8: Review tells only an empty library to add files; with documents read it says how many were checked")
    func reviewEmptyState() {
        let none = ReviewView.emptyNote(documentsRead: 0)
        #expect(none.offersAddFiles && none.text.contains("empty archive"))
        #expect(ReviewView.emptyNote(documentsRead: nil).offersAddFiles)
        let ten = ReviewView.emptyNote(documentsRead: 10)
        #expect(!ten.offersAddFiles && !ten.text.contains("empty archive") && ten.text.contains("10 documents read"))
        #expect(ReviewView.emptyNote(documentsRead: 1).text.contains("1 document read"))
    }
}
