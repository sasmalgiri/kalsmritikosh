//
//  JobCompletionTests.swift
//  KalsmritikoshTests
//
//  CS5 §6 — ran ≠ produced ≠ reviewed. Every matrix job has a declared completion rule; a work-product job is
//  resolved against its specific product (result id, revision, case); a lookup job finishes with a scoped answer
//  or a documented no-result search and is never asked for a document.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Job completion: ran, produced, reviewed (CS5 §6)", .serialized)
struct JobCompletionTests {

    static var repoRoot: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }

    /// The 168 matrix job ids (owner's CSV, "Stable job ID" column).
    static func matrixJobIDs() throws -> [String] {
        let url = repoRoot.appendingPathComponent("docs/owner-instructions-2026-12-10/Persona_Job_Change_Matrix.csv")
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.split(separator: "\n").dropFirst().compactMap { line in
            let cols = line.components(separatedBy: "\",\"")
            return cols.count > 2 ? cols[2] : nil
        }
    }

    @Test("Every one of the 168 matrix jobs declares its completion rule; lookups are exactly the case-scoped searches")
    func everyJobDeclared() throws {
        let ids = try Self.matrixJobIDs()
        #expect(ids.count == 168)
        var lookups: [String] = []
        for id in ids {
            let rule = try #require(JobCompletionRules.rule(forJob: id), "\(id) has no completion rule")
            if rule.isLookup { lookups.append(id) }
            if case .workProduct(let p) = rule {
                #expect(p.productID == "\(id).\(p.docType)")
                #expect(!p.name.isEmpty)
            }
        }
        #expect(Set(lookups) == ["inv.ask", "law.ask", "hr.ask", "fa.ask", "siu.ask", "jrn.ask", "res.ask", "gen.ask", "ind.ask"])
        #expect(JobCompletionRules.rule(forJob: "hr.disclosure-review").map { if case .workProduct = $0 { return true }; return false } == true)
        #expect(JobCompletionRules.rule(forJob: "no.such-job") == nil)
    }

    static func record(job: String, caseID: UUID, state: JobResultState, rows: [JobResultRow],
                       limitations: [String] = [], review: JobResultReview? = nil) -> JobResultRecord {
        JobResultRecord(id: UUID(), caseID: caseID, jobID: job, family: "x", state: state,
                        content: JobResultContent(rows: rows, limitations: limitations, review: review), createdBy: "Ana", createdAt: Date())
    }

    @Test("A work product moves Ready → Draft → Needs reconciliation → Reviewed; the ran marker alone is activity")
    func workProductStates() throws {
        let c = UUID()
        let rule = try #require(JobCompletionRules.rule(forJob: "fa.reconcile") ?? JobCompletionRules.rule(forJob: "fa.analysis"))
        guard case .workProduct(let p) = rule else { Issue.record("not a product"); return }
        let job = p.jobID
        // Nothing saved: activity only, or ready when evidence is eligible.
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: nil, revision: 0, ran: true, eligibleSources: nil, notApplicable: nil) == .readyToPrepare(product: p))
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: nil, revision: 0, ran: true, eligibleSources: 0, notApplicable: nil) == .waitingForEvidence(product: p))
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: nil, revision: 0, ran: false, eligibleSources: 3, notApplicable: nil) == .readyToPrepare(product: p))
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: nil, revision: 0, ran: true, eligibleSources: 3, notApplicable: nil).isFinished == false)
        // A saved row → draft of THAT product, revision 1.
        let draft = Self.record(job: job, caseID: c, state: .draft, rows: [JobResultRow(title: "Payment 1")])
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: draft, revision: 1, ran: true, eligibleSources: 3, notApplicable: nil)
                == .draft(product: p, resultID: draft.id, revision: 1))
        // Another case's or another job's result is never this product.
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: UUID(), rule: rule, current: draft, revision: 1, ran: true, eligibleSources: 3, notApplicable: nil) == .readyToPrepare(product: p))
        #expect(JobCompletionResolver.resolve(jobID: "inv.linkage", caseID: c, rule: rule, current: draft, revision: 1, ran: false, eligibleSources: 3, notApplicable: nil) == .readyToPrepare(product: p))
        // Exceptions remain → needs reconciliation.
        let open = Self.record(job: job, caseID: c, state: .draft, rows: [JobResultRow(title: "Payment 1", flags: ["unpaired — no matching receipt"]), JobResultRow(title: "Payment 2")])
        let s = JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: open, revision: 2, ran: true, eligibleSources: 3, notApplicable: nil)
        guard case .needsReconciliation(_, let rid, 2, let ex) = s else { Issue.record("\(s)"); return }
        #expect(rid == open.id && ex == ["row 1: unpaired — no matching receipt"])
        // The product's own blocking state.
        let blocked = Self.record(job: job, caseID: c, state: .blocked, rows: [], limitations: ["Unstated currency blocks totals"])
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: blocked, revision: 3, ran: true, eligibleSources: 3, notApplicable: nil)
                == .blocked(product: p, resultID: blocked.id, revision: 3, reason: "Unstated currency blocks totals"))
        // Reviewed only after the decision.
        let reviewed = Self.record(job: job, caseID: c, state: .completed, rows: [JobResultRow(title: "Payment 1", decision: .accepted)],
                                   review: JobResultReview(by: "Ravi", at: Date(), note: "Checked", completed: true))
        let r = JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: reviewed, revision: 4, ran: true, eligibleSources: 3, notApplicable: nil)
        #expect(r == .reviewed(product: p, resultID: reviewed.id, revision: 4, by: "Ravi") && r.isFinished)
        // A saved review with undecided rows is not reviewed.
        let partial = Self.record(job: job, caseID: c, state: .draft, rows: [JobResultRow(title: "a", decision: .accepted), JobResultRow(title: "b")],
                                  review: JobResultReview(by: "Ravi", at: Date(), note: nil, completed: false))
        guard case .needsReconciliation(_, _, _, let ex2) = JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: partial, revision: 5, ran: true, eligibleSources: 3, notApplicable: nil) else {
            Issue.record("undecided rows should need reconciliation"); return
        }
        #expect(ex2 == ["row 2: undecided"])
        #expect(JobCompletionResolver.resolve(jobID: job, caseID: c, rule: rule, current: nil, revision: 0, ran: true, eligibleSources: 3, notApplicable: "No money in this matter")
                == .notApplicable(reason: "No money in this matter"))
    }

    @Test("A lookup finishes with a scoped answer or a documented no-result search — no document required")
    func lookupStates() throws {
        let c = UUID()
        let rule = try #require(JobCompletionRules.rule(forJob: "inv.ask"))
        #expect(rule == .lookup)
        #expect(JobCompletionResolver.resolve(jobID: "inv.ask", caseID: c, rule: rule, current: nil, revision: 0, ran: true, eligibleSources: 2, notApplicable: nil) == .ran)
        let answer = Self.record(job: "inv.ask", caseID: c, state: .draft, rows: [JobResultRow(title: "Paid on 3 May", detail: "Question: when?")])
        let a = JobCompletionResolver.resolve(jobID: "inv.ask", caseID: c, rule: rule, current: answer, revision: 1, ran: true, eligibleSources: 2, notApplicable: nil)
        #expect(a == .answered(resultID: answer.id, revision: 1) && a.isFinished)
        let none = Self.record(job: "inv.ask", caseID: c, state: .blocked, rows: [JobResultRow(title: "Refused", detail: "Question: who?", flags: ["refused"])],
                               limitations: ["No supporting passage in the case's authorised sources."])
        let n = JobCompletionResolver.resolve(jobID: "inv.ask", caseID: c, rule: rule, current: none, revision: 2, ran: true, eligibleSources: 2, notApplicable: nil)
        #expect(n == .noResultDocumented(resultID: none.id, revision: 2) && n.isFinished)
    }

    @Test("Against the ledger: the product's id and revision follow each saved revision in its case")
    func againstTheLedger() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let repo = JobResultRepository(database: f.db)
        let rule = try #require(JobCompletionRules.rule(forJob: "inv.linkage"))
        func status() async throws -> JobCompletionStatus {
            let cur = try await repo.latest(caseID: f.caseA, jobID: "inv.linkage")
            let rev = try await repo.history(caseID: f.caseA, jobID: "inv.linkage").count
            return JobCompletionResolver.resolve(jobID: "inv.linkage", caseID: f.caseA, rule: rule, current: cur, revision: rev, ran: true, eligibleSources: 2, notApplicable: nil)
        }
        // The fixture saved one draft in each case.
        guard case .draft(_, let id1, 1) = try await status() else { Issue.record("expected draft r1"); return }
        let id2 = try await repo.save(caseID: f.caseA, jobID: "inv.linkage", family: .chronologyLinkage, state: .draft,
                                      content: JobResultContent(rows: [JobResultRow(title: "3 May", flags: ["disputed — both sources shown"])]), actor: "Tester")
        guard case .needsReconciliation(_, let rid, 2, _) = try await status() else { Issue.record("expected reconciliation r2"); return }
        #expect(rid == id2 && rid != id1)
        let base = try #require(try await repo.latest(caseID: f.caseA, jobID: "inv.linkage"))
        var rows = base.content.rows; rows[0].decision = .rejected; rows[0].note = "Not this matter"
        let id3 = try await repo.saveReview(of: base, rows: rows, complete: true, note: "Both dates kept", actor: "Reviewer")
        guard case .reviewed(_, let rid3, 3, "Reviewer") = try await status() else { Issue.record("expected reviewed r3"); return }
        #expect(rid3 == id3)
        // Case B's product is untouched by A's review.
        let curB = try await repo.latest(caseID: f.caseB, jobID: "inv.linkage")
        guard case .draft = JobCompletionResolver.resolve(jobID: "inv.linkage", caseID: f.caseB, rule: rule, current: curB, revision: 1, ran: false, eligibleSources: 1, notApplicable: nil) else {
            Issue.record("case B must stay draft"); return
        }
    }
}
