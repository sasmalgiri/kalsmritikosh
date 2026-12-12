//
//  FormStandardsBTests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-12, Form Standards Gap Audit §B items 1–5: for each persona, the audit's Test as a
//  regression test (each first confirmed failing on 9338120c).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Form standards §B1–B5 — what each recipient needs", .serialized)
struct FormStandardsBTests {

    static func ref(_ prefix: String, _ id: UUID) -> String { prefix + "-" + id.uuidString.prefix(8).uppercased() }

    // MARK: B1 Investigator

    @Test("B1: two actions with the same title, one returned twice, a requested item outstanding — the issued PDF alone gives each action's complete history under its own reference and the still-open enquiry; decisions stay in the decision log")
    func b1() async throws {
        let r = try await ProcedurePilotTests.rig()
        let inv = try await ProcedurePilotTests.ewInvestigation(r)
        let (svc, _, temp) = try ProcedureOutputTests.service(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        let doc = try await CaseFileTestSources.seedPassage(r.db, cases: r.cases, caseID: inv, name: "northbank-jan.pdf", text: "Statement for January 2026.")
        let analysis = InvestigationAnalysisRepository(database: r.db)
        let req = try await analysis.createRequest(caseID: inv, details: EvidenceRequestDetails(description: "Bank statements", custodian: "Northbank",
                                                   items: [EvidenceRequestItemSpec(label: "January 2026"), EvidenceRequestItemSpec(label: "February 2026")]),
                                                   actor: "DS Hart", at: Date())
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Where did the money go?", whyItMatters: "Payments", responsible: "DS Hart", actor: "DS Hart")
        let a1 = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain statements", purpose: "Trace the January payment",
                                                    expectedResult: "January statement", allocateTo: "DC Patel", actor: "DS Hart")
        let a2 = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain statements", purpose: "Trace the February payment",
                                                    expectedResult: "February statement", allocateTo: "DC Jones", actor: "DS Hart")
        try await r.procedures.linkRequest(caseID: inv, actionID: a2, requestID: req.id, actor: "DS Hart")
        let first = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .partial, summary: "Only a summary letter obtained",
                                                        examined: [.source(doc.version, "northbank-jan.pdf")], actor: "DC Patel")
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: first.revision, accept: false, rationale: "Need the full statement", actor: "DS Hart")
        let second = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .successful, summary: "Full January statement obtained",
                                                         examined: [.source(doc.version, "northbank-jan.pdf")], actor: "DC Patel")
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: second.revision, accept: true, rationale: "Complete and legible", actor: "DS Hart")
        _ = try await r.procedures.returnAction(caseID: inv, actionID: a2, outcome: .partial, summary: "February still with the bank", actor: "DC Jones")
        _ = try await r.procedures.recordDecision(caseID: inv, decision: "Interview the clerk before the bank", reason: "Clerk may leave", actor: "DS Hart")

        let url = temp.appendingPathComponent("register.pdf")
        let receipt = try await svc.issue(caseID: inv, templateID: "gb-ew.register", format: .pdf,
                                          choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer), language: .en),
                                          interface: .en, exportPreference: nil, actor: "DS Hart", to: url)
        #expect(receipt.status == .written, "\(receipt.summary)")
        let pdf = try #require(CaseReportDocumentRenderer.pdfText(try Data(contentsOf: url))).replacingOccurrences(of: "\n", with: " ")
        let r1 = Self.ref("ACT", a1), r2 = Self.ref("ACT", a2), er = Self.ref("ENQ", e)
        #expect(pdf.contains(r1) && pdf.contains(r2) && pdf.contains(er), "each action has its own printed reference, linked to its enquiry")
        for words in ["Trace the January payment", "Trace the February payment", "Only a summary letter obtained", "Need the full statement",
                      "Full January statement obtained", "Complete and legible", "February still with the bank", "February 2026", "DC Patel", "DC Jones",
                      "northbank-jan.pdf"] {
            #expect(pdf.contains(words), "the PDF holds “\(words)”")
        }
        #expect(!pdf.contains("Interview the clerk before the bank"), "management decisions stay in the decision log")
        // The annex gives each action's complete history under its own reference.
        let md = try await L10n.withLanguage(.en) { try await svc.render(caseID: inv, templateID: "gb-ew.register") }
        let annex = try #require(md.components(separatedBy: "# Annex — action returns").last)
        let sections = annex.components(separatedBy: "\n## ")
        let s1 = try #require(sections.first { $0.hasPrefix(r1) }), s2 = try #require(sections.first { $0.hasPrefix(r2) })
        #expect(s1.contains("Return 1") && s1.contains("Sent back for revision") && s1.contains("Need the full statement"))
        #expect(s1.contains("Return 2") && s1.contains("Accepted") && s1.contains("Complete and legible") && s1.contains("Completed — accepted on review"))
        #expect(s1.contains("Allocated: ") && s1.contains("to DC Patel") && s1.contains("Instructions: Trace the January payment") && s1.contains("Exhibits examined: northbank-jan.pdf"))
        #expect(!s1.contains("Trace the February payment"), "the second action of the same title is not mixed in")
        #expect(s2.contains("Return 1") && !s2.contains("Return 2") && s2.contains("Not yet reviewed") && s2.contains("Still missing: January 2026, February 2026"))
        #expect(s2.contains("Final disposition: Open") && s2.contains("Enquiry: \(er)"))
        #expect(md.contains("## \(er) — Where did the money go?") && md.contains("Open · 2 open action(s)") == false)
        #expect(md.contains("Open · 1 open action(s)"), "the enquiry is still open with the second action open")
        // From an annex reference back to its record.
        let back = try #require(try await r.procedures.resolveReference(caseID: inv, reference: r2.lowercased()))
        #expect(back.enquiryID == e && back.actionID == a2)
        #expect(try await r.procedures.resolveReference(caseID: inv, reference: "ACT-00000000") == nil)
        // The exhibit is a document of the case: cited in the issue's manifest at its version.
        let row = try await r.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(receipt.id)])
        let manifest = try #require(row.first?.string(0).flatMap(CaseOutputManifest.decode))
        #expect(manifest.sourceVersions.contains(doc.version.uuidString))
    }

    @Test("B1: an internal investigation's register adds the report — mandate, evidence basis, limitations, findings, remedial owner and follow-up")
    func b1Internal() async throws {
        let r = try await ProcedurePilotTests.rig()
        let p = ProcedureLoader.pinned(ProcedurePackTests.ew(assignment: "investigator.internal"), at: ProcedurePackTests.today)
        let c = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Expenses review", purpose: "Establish whether expense claims were inflated",
                                             context: p, actor: "J. Reid", at: Date()).id
        let (svc, _, temp) = try ProcedureOutputTests.service(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        let e = try await r.procedures.openEnquiry(caseID: c, question: "Were the taxi claims genuine?", whyItMatters: "Policy breach", responsible: "J. Reid", actor: "J. Reid")
        let a = try await r.procedures.raiseAction(caseID: c, enquiryID: e, title: "Compare receipts", purpose: "Match claims to receipts", expectedResult: "A comparison",
                                                   allocateTo: "K. Osei", actor: "J. Reid")
        let res = try await r.procedures.returnAction(caseID: c, actionID: a, outcome: .successful, summary: "Six claims had no receipt", actor: "K. Osei")
        try await r.procedures.reviewReturn(caseID: c, actionID: a, revision: res.revision, accept: true, rationale: "Checked", actor: "J. Reid")
        _ = try await r.procedures.recordDisposition(caseID: c, enquiryID: e, outcome: .supports, rationale: "Six claims unsupported", materialReviewed: "Expense system export",
                                                     remainingUncertainty: "Card statements not obtained", remedialOwner: "Finance Director",
                                                     followUp: "Re-audit in three months", actor: "J. Reid")
        let md = try await L10n.withLanguage(.en) { try await svc.render(caseID: c, templateID: "gb-ew.register") }
        for words in ["# Internal investigation report", "Mandate: Establish whether expense claims were inflated", "Findings: Supports the proposition — Six claims unsupported",
                      "Evidence basis: Expense system export", "Limitations: Card statements not obtained", "Remedial owner: Finance Director",
                      "Follow-up: Re-audit in three months"] {
            #expect(md.contains(words), "the internal report holds “\(words)”")
        }
        // A policing investigation gets the annex but not the internal report.
        let police = try await ProcedurePilotTests.ewInvestigation(r)
        _ = try await r.procedures.openEnquiry(caseID: police, question: "Q", whyItMatters: "W", responsible: "DS Hart", actor: "DS Hart")
        let pmd = try await L10n.withLanguage(.en) { try await svc.render(caseID: police, templateID: "gb-ew.register") }
        #expect(pmd.contains("# Annex — action returns") && !pmd.contains("Internal investigation report"))
    }
}
