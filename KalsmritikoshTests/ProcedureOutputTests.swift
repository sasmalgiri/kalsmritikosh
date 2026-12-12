//
//  ProcedureOutputTests.swift
//  KalsmritikoshTests
//
//  CS5 (D) — the CS4 packs' output templates are produced through the frozen export path: the India chronology and dates
//  schedule, the England-and-Wales enquiry register and decision log; a general-workflow case gets none.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("CS5 D — procedure-pack outputs through the frozen export path", .serialized)
struct ProcedureOutputTests {

    static func service(_ r: ProcedurePilotTests.Rig) throws -> (ProcedureOutputService, CaseOutputService, URL) {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cs5-proc-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let outputs = CaseOutputService(database: r.db, caseFiles: r.files, custody: { _ in [] }, pendingDirectory: temp.appendingPathComponent("pending", isDirectory: true))
        return (ProcedureOutputService(database: r.db, procedures: r.procedures, outputs: outputs), outputs, temp)
    }

    @Test("India: the chronology and the dates schedule (supplied, calculated with its basis, confirmed by a person) issued in Hindi on A4 with the template id and version recorded")
    func indiaOutputs() async throws {
        let r = try await ProcedurePilotTests.rig()
        let matter = try await ProcedurePilotTests.indianMatter(r)
        let (svc, outputs, temp) = try Self.service(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        #expect(try await svc.offered(caseID: matter).map(\.id) == ["in.cl.chronology", "in.cl.dates"])
        let order = try await r.procedures.addOrder(caseID: matter, orderDate: ProcedurePilotTests.order, dateText: "03.12.2026", source: "Order sheet p.1",
                                                    summary: "Reply to be filed", actor: "Adv. Rao")
        let reminder = try await r.procedures.calculateReminder(caseID: matter, orderID: order, days: 30, actor: "Adv. Rao")
        _ = try await r.procedures.confirmDeadline(caseID: matter, subjectID: order, date: ProcedurePack.day(2027, 1, 2), authority: "Order of 03.12.2026", actor: "Adv. Rao")
        let chronology = try await L10n.withLanguage(.en) { try await svc.render(caseID: matter, templateID: "in.cl.chronology") }
        #expect(chronology.contains("03.12.2026") && chronology.contains("Reply to be filed") && chronology.contains("[Order sheet p.1]"))
        let url = temp.appendingPathComponent("dates.docx")
        let receipt = try await svc.issue(caseID: matter, templateID: "in.cl.dates", format: .docx,
                                          choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .client), language: .hi),
                                          interface: .en, exportPreference: nil, actor: "Adv. Rao", to: url)
        #expect(receipt.status == .written, "\(receipt.summary)")
        let text = try #require(CaseReportDocumentRenderer.docxText(try Data(contentsOf: url)))
        let hiConfirmed = L10n.withLanguage(.hi) { CaseProcedureDateKind.confirmed.label }
        #expect(text.contains(hiConfirmed) && text.contains("Order of 03.12.2026") && text.contains("03.12.2026"))
        #expect(reminder != order)
        let rec = try #require(try await outputs.outputs(caseID: matter).first { $0.status == .written })
        let issuance = try #require(try await outputs.issuance(outputID: rec.id))
        #expect(issuance.templateID == "in.cl.dates" && issuance.templateVersion == "1" && issuance.language == "hi" && issuance.paper == "a4")
        #expect(issuance.packID == ProcedurePacksBundled.indiaCourtLinkedID)
        // Form standards §A6 — the dates' sources are references the person recorded, not linked documents: marked manual.
        let row = try await r.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(rec.id)])
        let manifest = try #require(row.first?.string(0).flatMap(CaseOutputManifest.decode))
        #expect(manifest.sourceVersions.isEmpty && manifest.manualReferences?.contains("Order sheet p.1") == true)
    }

    @Test("England and Wales: the enquiry register and the decision log, issued in French; a general-workflow case is offered none")
    func ewOutputs() async throws {
        let r = try await ProcedurePilotTests.rig()
        let inv = try await ProcedurePilotTests.ewInvestigation(r)
        let (svc, _, temp) = try Self.service(r)
        defer { try? FileManager.default.removeItem(at: temp) }
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Where did the money go?", whyItMatters: "Payments", responsible: "DS Hart", actor: "DS Hart")
        _ = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain statements", purpose: "Trace", expectedResult: "Two statements", allocateTo: "DC Patel", actor: "DS Hart")
        _ = try await r.procedures.recordDecision(caseID: inv, decision: "Interview the clerk before the bank", reason: "Clerk may leave", decidedBy: "DCI Moss",
                                                  decisionSource: "Briefing note 4", actor: "DS Hart")
        let register = try await L10n.withLanguage(.en) { try await svc.render(caseID: inv, templateID: "gb-ew.register") }
        #expect(register.contains("Where did the money go?") && register.contains("Obtain statements") && register.contains("1 open action"))
        let url = temp.appendingPathComponent("log.pdf")
        let receipt = try await svc.issue(caseID: inv, templateID: "gb-ew.decisionLog", format: .pdf,
                                          choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer), language: .fr),
                                          interface: .en, exportPreference: nil, actor: "DS Hart", to: url)
        #expect(receipt.status == .written, "\(receipt.summary)")
        let text = try #require(CaseReportDocumentRenderer.pdfText(try Data(contentsOf: url))).replacingOccurrences(of: "\n", with: " ")
        #expect(text.contains("Interview the clerk before the bank") && text.contains("DCI Moss") && text.contains("Briefing note 4"))
        // A general-workflow case: no pack output.
        let fr = ProcedureLoader.pinned(CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "FR"), at: ProcedurePackTests.today)
        let c = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Dupont c. Martin", context: fr, actor: "Me Laurent", at: Date()).id
        #expect(try await svc.offered(caseID: c).isEmpty)
        await #expect(throws: ProcedureOutputError.self) { _ = try await svc.render(caseID: c, templateID: "in.cl.dates") }
    }
}
