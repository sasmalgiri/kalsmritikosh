//
//  GapReviewE02E03Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E02 (keep people, dates and draft reports current) and E03 ("nothing outstanding" vs "couldn't
//  check"). The names and dates a case's documents state are read again whenever the permitted versions, their readings or
//  the privilege decisions change; a restricting change hides them at once; an earlier slow read finishing last is dropped.
//  Every overview count has a visible state; a count that could not be checked is never a zero and never an all-clear;
//  recovery updates the overview, the next step and the report drawn from it.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E02/E03 — current facts, and counts that say when they could not be checked")
struct GapReviewE02E03Tests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func source(_ path: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("A read's states: first failure is “couldn't check” (—), a later failure keeps the earlier count with its time; a refresh is “Updating…”")
    func readStates() {
        let first = CaseReadState.loading.failed("disk error")
        #expect(first == .unavailable(reason: "disk error") && first.countText(0) == "—" && !first.isCurrent)
        #expect(first.qualifier()?.contains("disk error") == true)
        let ok = CaseReadState.current(at: Self.t0)
        #expect(ok.qualifier() == nil && ok.countText(4) == "4")
        #expect(ok.refreshing() == .updating(previousAt: Self.t0))
        let stale = ok.refreshing().failed("timeout")
        #expect(stale == .previous(at: Self.t0, reason: "timeout"))
        #expect(stale.countText(4) == "4" && stale.qualifier(at: { _ in "10:00" })?.contains("10:00") == true, "an old count presented as current")
        #expect(CaseReadState.loading.countText(0) == "…" && CaseReadState.loading.refreshing() == .loading)
    }

    @Test("The overview: no false zero, no old count as current, no all-clear until every check succeeded; recovery updates it")
    func overviewStates() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        func glance(_ reads: CaseGlanceReads) -> CaseGlance {
            CaseGlance.compute(snap, contradictions: [], requests: [], resultRowsUndecided: 0, aiPermittedDocuments: nil,
                               unresolvedReferences: 0, custodyReadFailed: false, reads: reads, now: Self.t0)
        }
        // Launch: the requests read fails before any success.
        var reads = CaseGlanceReads.allCurrent(at: Self.t0)
        reads.requests = CaseReadState.loading.failed("the database is busy")
        let failed = glance(reads)
        #expect(failed.reads.requests.countText(failed.openRequests) == "—", "a failed read shown as zero")
        #expect(failed.limitations.contains { $0.contains("Evidence requests") && $0.contains("the database is busy") })
        #expect(failed.nextStep?.id == "reads-unchecked" && failed.nextStep?.text.contains("evidence requests") == true)
        #expect(!failed.nothingOutstanding)
        // After a success, the results read fails: the earlier count stays, with its time, and is not an all-clear.
        reads.requests = .current(at: Self.t0)
        reads.results = CaseReadState.current(at: Self.t0).refreshing().failed("timeout")
        let stale = glance(reads)
        #expect(stale.reads.results.qualifier()?.contains("Couldn't refresh") == true)
        #expect(stale.limitations.contains { $0.contains("Results waiting for review") })
        #expect(stale.nextStep?.id == "reads-unchecked" && !stale.nothingOutstanding)
        // The references and money checks count too.
        reads.results = .current(at: Self.t0)
        reads.references = .unavailable(reason: "x"); reads.money = .previous(at: Self.t0, reason: "y")
        #expect(glance(reads).reads.unchecked.count == 2)
        // Recovery: every read current — no limitation, the next step is the case's own, the all-clear may be said.
        let recovered = glance(.allCurrent(at: Self.t0))
        #expect(!recovered.limitations.contains { $0.contains("Couldn't") })
        #expect(recovered.nextStep?.id != "reads-unchecked")
        #expect(recovered.reads.allCurrent)
    }

    @Test("The report drawn from the overview says what could not be checked, in its own words; once recovered it says nothing")
    func reportStates() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        var reads = CaseGlanceReads.allCurrent(at: Self.t0)
        reads.requests = .unavailable(reason: "the database is busy")
        let failed = CaseFileDocuments.caseFileReport(snap, by: "Ada", reads: CaseReportReads(glance: reads, named: .previous(at: Self.t0, reason: "timeout")))
        #expect(failed.contains("Not checked when this report was drawn"))
        #expect(failed.contains("Evidence requests: could not be checked (the database is busy). This report does not say that nothing is outstanding."))
        #expect(failed.contains("Names and dates in the documents: could not be refreshed (timeout)"))
        let recovered = CaseFileDocuments.caseFileReport(snap, by: "Ada", reads: CaseReportReads(glance: .allCurrent(at: Self.t0), named: .current(at: Self.t0)))
        #expect(!recovered.contains("Not checked when this report was drawn"))
    }

    static func facts(_ names: [String], dates: [String] = []) -> StudioCaseFacts {
        StudioCaseFacts(caseTitle: "C", parties: [], dates: [], amounts: [], identifiers: [], documents: [], events: [], allFacts: [],
                        named: names.map { StudioCaseValue(value: $0, label: "person", refs: []) },
                        statedDates: dates.map { StudioCaseEvent(date: Self.t0, title: $0, refs: []) })
    }

    actor Gate {
        var started = false
        func start() { started = true }
        func isStarted() -> Bool { started }
    }

    @MainActor static func model() -> CaseFileModel {
        let defaults = UserDefaults(suiteName: "gap-e02-\(UUID().uuidString)")!
        return CaseFileModel(caseID: UUID(), workspaceID: UUID(), defaults: defaults)
    }

    @Test("People and dates: an added document is read without reopening; a restriction hides at once; a slow earlier read landing last is dropped")
    @MainActor func derivedFactsStayCurrent() async {
        let m = Self.model()
        let v1 = UUID(), v2 = UUID(), o1 = UUID(), o2 = UUID()
        let one = CaseDerivedKey(versions: [v1], objects: [o1], privileged: [])
        await m.refreshNamed(key: one) { Self.facts(["Asha Rao"]) }
        #expect(m.named?.named.map(\.value) == ["Asha Rao"] && m.namedState.isCurrent)
        // The same versions and decisions: not read again.
        var reads = 0
        await m.refreshNamed(key: one) { reads += 1; return Self.facts([]) }
        #expect(reads == 0)
        // A document naming a second person and a new date is added: read again; meanwhile the earlier list shows "Updating…".
        let two = CaseDerivedKey(versions: [v1, v2], objects: [o1, o2], privileged: [])
        await m.refreshNamed(key: two) {
            #expect(m.named?.named.count == 1)
            if case .updating = m.namedState {} else { Issue.record("not shown as updating: \(m.namedState)") }
            return Self.facts(["Asha Rao", "Vikram Rao"], dates: ["9 March 2026"])
        }
        #expect(m.named?.named.map(\.value) == ["Asha Rao", "Vikram Rao"] && m.named?.statedDates.count == 1)
        // The second source is restricted (privileged): what was read is hidden at once, before the new read returns.
        let restricted = CaseDerivedKey(versions: [v1, v2], objects: [o1, o2], privileged: [v2])
        #expect(restricted.restricts(two) && !two.restricts(one))
        await m.refreshNamed(key: restricted) {
            #expect(m.named == nil, "material no longer permitted was still shown while reading")
            return Self.facts(["Asha Rao"])
        }
        #expect(m.named?.named.map(\.value) == ["Asha Rao"])
        // An earlier slow read finishing last is dropped.
        let gate = Gate()
        let slow = Task { @MainActor in
            await m.refreshNamed(key: two) {
                await gate.start()
                try? await Task.sleep(for: .milliseconds(300))
                return Self.facts(["Asha Rao", "Vikram Rao"])
            }
        }
        while !(await gate.isStarted()) { await Task.yield() }
        await m.refreshNamed(key: restricted) { Self.facts(["Asha Rao"]) }
        await slow.value
        #expect(m.named?.named.map(\.value) == ["Asha Rao"], "the earlier slow read landed last")
        // A privilege decision being made hides at once; a read on its way is dropped.
        m.hideDerivedFacts()
        #expect(m.named == nil && m.namedState == .loading)
    }

    @Test("A failed read: “couldn't refresh” with the earlier list's time; never read: “couldn't check”; Retry reads again")
    @MainActor func derivedFactsFailure() async {
        let m = Self.model()
        let k = CaseDerivedKey(versions: [UUID()], objects: [], privileged: [])
        await m.refreshNamed(key: k, now: { Self.t0 }) { nil }
        if case .unavailable = m.namedState {} else { Issue.record("not unavailable: \(m.namedState)") }
        await m.refreshNamed(key: k, now: { Self.t0 }) { Self.facts(["Asha Rao"]) }
        #expect(m.namedState == .current(at: Self.t0))
        let k2 = CaseDerivedKey(versions: k.versions.union([UUID()]), objects: [], privileged: [])
        await m.refreshNamed(key: k2) { nil }
        #expect(m.namedState == .previous(at: Self.t0, reason: "the documents' names and dates could not be read"))
        #expect(m.named?.named.count == 1, "the earlier list is kept, marked")
        #expect(m.reportReads.lines.contains { $0.contains("could not be refreshed") })
    }

    @Test("Source: the case reads names and dates on every change (not once per window), and a failed count read says so")
    func sourceWiring() {
        let file = Self.source("Kalsmritikosh/UI/CaseFileView.swift")
        #expect(!file.contains("if named == nil, let title = snapshot?.caseHeader.title"))
        #expect(file.contains("await refreshNamed(key: key) { await app.studioCaseFacts(choice, includePrivileged: false) }"))
        #expect(file.contains("reads.requests = reads.requests.failed(error.localizedDescription)"))
        #expect(file.contains("reads.results = reads.results.failed(error.localizedDescription)"))
        #expect(file.contains("reads.references = reads.references.failed(error.localizedDescription)"))
        #expect(file.contains("reads.money = reads.money.failed(error.localizedDescription)"))
        #expect(file.contains("guard loadGeneration.isLatest(gen) else { return }"))
        #expect(file.contains("hideDerivedFacts()"))
        // Every report route carries the reads.
        #expect(file.components(separatedBy: "reads: reportReads)").count - 1 == 3)
        #expect(Self.source("Kalsmritikosh/UI/CaseMapWorkspaceView.swift").contains("reads: reportReads)"))
    }
}
