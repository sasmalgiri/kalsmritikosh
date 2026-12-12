//
//  CaseMethodsRowsTests.swift
//  KalsmritikoshTests
//
//  Case-methods tracker rows still "built only" (docs/SMART_MAP_COMPLETION_MATRIX.json, 2026-12-09): the focused checks
//  that move them to the tested level.
//  - CHANGE-07: a job run that finishes for a closed case does not replace the case's current result; it waits as a late
//    contribution (kind result) — the Accept clause "background work cannot silently modify a closed case or discard a late
//    contribution" for the job-result writer, which wrote straight through before.
//  - SEARCH-15: a recorded "Check this claim" query, run again with AI off on unchanged material, gives the same documents,
//    the same receipt (what was not searched and why) and the same scope — the check is reproducible.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Case-methods rows — closed-case job results, reproducible claim checks", .serialized)
struct CaseMethodsRowsTests {

    static func content(_ title: String) -> JobResultContent {
        JobResultContent(rows: [JobResultRow(title: title, detail: "From the statement")], limitations: [], nextActions: [])
    }

    @Test("CHANGE-07: a job run on a closed case waits as a late contribution and leaves the case's current result as it was; an open case's run is saved")
    func closedCaseJobRunIsQueued() async throws {
        let f = try await CaseFileTests.fixture(title: "Was the supplier paid twice?")
        let c = f.caseID
        let results = JobResultRepository(database: f.db)
        // Open: saved as the current result.
        let first = try await results.saveOrQueue(caseID: c, jobID: "inv.chronology", family: .chronologyLinkage, state: .draft,
                                                  content: Self.content("5 March: debit INR 50,000"), actor: "Ada")
        guard case .saved(let savedID) = first else { Issue.record("an open case's run was not saved: \(first)"); return }
        #expect(try await results.latest(caseID: c, jobID: "inv.chronology")?.id == savedID)

        // Closed: nothing replaces the current result; the run is kept, waiting for a person.
        try await f.file.markClosed(caseID: c, reopened: false, actor: "Ada")
        let late = try await results.saveOrQueue(caseID: c, jobID: "inv.chronology", family: .chronologyLinkage, state: .draft,
                                                 content: Self.content("12 March: debit INR 50,000"), actor: "Ada")
        guard case .queued(let lateID) = late else { Issue.record("a closed case's run was written: \(late)"); return }
        let current = try #require(try await results.latest(caseID: c, jobID: "inv.chronology"))
        #expect(current.id == savedID && current.content.rows.map(\.title) == ["5 March: debit INR 50,000"], "the closed case's result is unchanged")
        let waiting = try await f.file.lateContributions(caseID: c)
        let entry = try #require(waiting.first { $0.id == lateID })
        #expect(entry.kind == .result && entry.state == .queued && entry.softwareActor == "job inv.chronology")
        #expect(entry.description.contains("after the case was closed") && entry.description.contains("run the job again"))

        // Reopened: the next run is saved again, and the queued one is still there to decide.
        try await f.file.markClosed(caseID: c, reopened: true, actor: "Ada")
        let again = try await results.saveOrQueue(caseID: c, jobID: "inv.chronology", family: .chronologyLinkage, state: .draft,
                                                  content: Self.content("12 March: debit INR 50,000"), actor: "Ada")
        guard case .saved(let newID) = again else { Issue.record("a reopened case's run was not saved: \(again)"); return }
        let nowCurrent = try await results.latest(caseID: c, jobID: "inv.chronology")?.id
        #expect(newID != savedID && nowCurrent == newID)
        #expect(try await f.file.lateContributions(caseID: c).contains { $0.id == lateID && $0.state == .queued })

        // The job service writes every generated run through it (source check: no direct save left in persist).
        let src = NavigationMergeTests.source("Kalsmritikosh/Personas/PersonaJobService.swift")
        let persist = src.components(separatedBy: "private func persist(").last?.components(separatedBy: "private func askLaunch").first ?? ""
        #expect(persist.contains("results.saveOrQueue(") && !persist.contains("results.save("), "PersonaJobService.persist writes through saveOrQueue")
        #expect(persist.contains("Case tools ▸ Closing and reopening"), "the run's summary says where it waits")
    }

    @Test("SEARCH-15: a recorded claim check, run again with AI off on unchanged material, finds the same documents with the same receipt and scope")
    func claimCheckIsReproducible() async throws {
        let f = try await CaseFileTests.fixture(title: "Was Kestrova Supplies paid twice for invoice INV-104?")
        let c = f.caseID
        _ = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: c, name: "bank-statement-3391.txt", text:
            "Statement 3391. 5 March 2026: debit INR 50,000 to Kestrova Supplies, ref KS-77120. 12 March 2026: debit INR 50,000 to Kestrova Supplies, ref KS-77985.")
        _ = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: c, name: "witness-meera.txt", text:
            "Meera Shah said Kestrova Supplies was paid once for the March invoice.")
        _ = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: c, name: "canteen-menu.txt", text: "Lunch is served at noon.")
        let question = try await f.file.addAllegation(caseID: c, text: "Kestrova Supplies was paid INR 50,000 twice for invoice INV-104", actor: "Ada")
        let item = CaseMapNodeID(caseID: c, kind: .allegation, id: question)
        let plan = CaseClaimCheck.plan(claim: "Kestrova Supplies was paid INR 50,000 twice for invoice INV-104")
        let p = try #require(await caseMapLoad(f).projection)
        let contraryText = try #require(plan.contrary)
        _ = try await f.file.recordClaimCheck(caseID: c, item: item, plan: plan, ran: contraryText, projection: p, actor: "Ada")
        let record = try #require(try await f.file.claimChecks(caseID: c).first)
        #expect(record.ranQuery == contraryText && record.supportingQuery == plan.supporting && record.contraryQuery == plan.contrary)

        // The stored queries, run twice each from the record (not from the plan), give identical results.
        let search = CaseSearchService(sources: .live(database: f.db))
        let options = CaseSearchOptions(timeZoneID: "UTC")
        for text in [record.supportingQuery, try #require(record.contraryQuery)] {
            let a = try #require(await search.run(caseID: c, text: text, options: options).run, "\(text)")
            let b = try #require(await search.run(caseID: c, text: text, options: options).run, "\(text)")
            #expect(a.hits.map(\.name) == b.hits.map(\.name) && a.hits.map(\.objectID) == b.hits.map(\.objectID), "\(text)")
            #expect(a.receipt == b.receipt, "the same documents are reported not searched, for the same reasons")
            #expect(a.scopeFingerprint == b.scopeFingerprint && a.scopeVersionIDs == b.scopeVersionIDs && a.indexRevision == b.indexRevision)
            #expect(a.query == b.query && a.stoppedEarly == nil)
        }
        let supporting = try #require(await search.run(caseID: c, text: record.supportingQuery, options: options).run)
        #expect(supporting.hits.map(\.name) == ["bank-statement-3391.txt"], "\(supporting.hits.map(\.name))")
        let contrary = try #require(await search.run(caseID: c, text: record.ranQuery, options: options).run)
        #expect(contrary.hits.map(\.name) == ["witness-meera.txt"], "a candidate to read, never a contradiction: \(contrary.hits.map(\.name))")
    }
}
