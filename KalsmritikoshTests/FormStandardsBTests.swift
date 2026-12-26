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

    // MARK: B2 Lawyer

    static func savedLog() -> PrivilegeLog {
        var log = PrivilegeLog(title: "Doe v Acme", now: Date())
        var email = PLEntry()
        email.date = "2026-01-14"; email.docType = "Email"; email.author = "R. Manager"; email.recipients = "A. Counsel; HR Director"; email.cc = "J. Smith"
        email.privilege = .attorneyClient; email.descriptionText = "Email seeking legal advice on the termination"; email.bates = "ACME-PRIV-0001"
        var a1 = PLEntry()
        a1.date = "2026-01-14"; a1.docType = "Attachment"; a1.author = "R. Manager"; a1.recipients = "A. Counsel; HR Director"; a1.cc = "J. Smith"
        a1.privilege = .attorneyClient; a1.descriptionText = "Draft letter attached to ACME-PRIV-0001"; a1.bates = "ACME-PRIV-0002"
        var a2 = PLEntry()
        a2.date = "2026-01-15"; a2.docType = "Attachment"; a2.author = "A. Counsel"; a2.recipients = "R. Manager; HR Director"; a2.cc = ""
        a2.privilege = .workProduct; a2.descriptionText = "Counsel's notes attached to ACME-PRIV-0001"; a2.bates = "ACME-PRIV-0003"
        log.entries = [email, a1, a2]
        return log
    }

    @Test("B2: an email and two attachments migrated from the saved log keep date, type, author, recipients, CC and control number")
    func b2() throws {
        let log = Self.savedLog()
        let review = PrivilegeReview.fromSavedLog(log, caseID: UUID())
        let md = review.markdown()
        for words in ["ACME-PRIV-0001", "ACME-PRIV-0003", "2026-01-15", "Attachment", "R. Manager", "J. Smith", "Counsel's notes attached to ACME-PRIV-0001"] {
            #expect(md.contains(words), "the migrated log keeps “\(words)”")
        }
        // Every field of every source entry is accounted for: all retained after the migration.
        var r = review
        let before = r.reconcile(with: log)
        #expect(before.count == 3 * 6 + 6 + 2, "date, type, author, control, description, basis per entry; 6 recipients; 2 CC")
        #expect(before.allSatisfy { $0.status == .retained })
        // One attachment restricted (its recipient HR Director withheld): suppressed with the reason, nowhere in its row.
        r.items[2].recipients[1].restricted = true
        let after = r.reconcile(with: log)
        let suppressed = after.filter { if case .suppressed = $0.status { return true } else { return false } }
        #expect(suppressed.count == 1 && suppressed.first?.entry == 3 && suppressed.first?.sourceValue == "HR Director")
        #expect(suppressed.first?.status == .suppressed("person withheld from the log"))
        let rows = r.markdown().components(separatedBy: "\n").filter { $0.hasPrefix("| ") }
        let row3 = try #require(rows.first { $0.contains("ACME-PRIV-0003 |") && $0.hasPrefix("| 3 ") })
        #expect(!row3.contains("HR Director") && row3.contains("1 recipient(s) withheld") && rows[1].contains("HR Director"))
        #expect(rows[0].contains("| CC |") && rows[0].contains("| Author (role) |") && rows[0].contains("| Control no. |"))
        // Configurable columns: without CC, the CC values are suppressed as not printed.
        r.columns = [.number, .control, .date, .type, .author, .recipients, .description, .basis, .disposition]
        #expect(!r.markdown().contains("| CC |") && !r.markdown().contains("J. Smith"))
        #expect(r.reconcile(with: log).filter { $0.field == .cc }.allSatisfy { $0.status == .suppressed("column not printed for this matter") })
        // A category agreed for the matter, a neutral description that may not name a withheld person.
        let joint = try r.agreeCategory(label: "Common-interest material", agreedWith: "Claimant's solicitors", agreedOn: "2026-12-03")
        #expect(r.classifications.contains { $0.id == joint.id })
        #expect(throws: PersonaWorkError.self) { _ = try r.agreeCategory(label: "x", agreedWith: " ", agreedOn: "2026-12-03") }
        r.items[2].classification = joint.id
        let md2 = r.markdown()
        #expect(md2.contains("Categories agreed for this matter") && md2.contains("agreed with Claimant's solicitors on 2026-12-03") && md2.contains("| Common-interest material"))
        r.items[2].neutralDescription = "Notes sent to HR Director"
        #expect(r.descriptionLeaks.count == 1)
    }

    @Test("B2: India — an incomplete section 63 certificate worksheet stays a draft; a checksum or the app's export receipt cannot execute it; completed and evidenced, it is executed; another scheme has none")
    func b2Certificate() throws {
        var review = PrivilegeReview(caseID: UUID(), title: "Harbour v Wells", scheme: .indiaPilot, items: [])
        var c = BSAElectronicRecordCertificate(record: "WhatsApp export of 14 March 2026 (phone of A. Rao)")
        c.partA.suppliedBy = "A. Rao (party)"; c.partA.deviceOrSource = "Mobile phone, make and model as on the box"
        c.partA.hashAlgorithm = "SHA-256"; c.partA.hashValue = "9f2c…"
        c.appExportReceipt = "Receipt sha256 4be1…"
        #expect(throws: PersonaWorkError.self) { try c.recordExecuted(evidence: "9f2c…", by: "Adv. Rao") }
        #expect(throws: PersonaWorkError.self) { try c.recordExecuted(evidence: "Receipt sha256 4be1…", by: "Adv. Rao") }
        #expect(c.status == .draft)
        review.certificates = [c]
        let text = try review.certificateWorksheets()
        #expect(text.contains("DRAFT — not executed") && text.contains("not reviewed by a practitioner; check the current official form before filing"))
        #expect(text.contains("Part B: who supplied it") && text.contains("not signed") && text.contains("it is not this certificate"))
        // Completed by both signatories, the hash report enclosed: still refused with a checksum; executed with evidence.
        for kp in [\BSAElectronicRecordCertificate.partA, \BSAElectronicRecordCertificate.partB] {
            c[keyPath: kp].suppliedBy = "x"; c[keyPath: kp].deviceOrSource = "Mobile phone"; c[keyPath: kp].declarationsAsPrinted = "As printed"
            c[keyPath: kp].hashAlgorithm = "SHA-256"; c[keyPath: kp].hashValue = "9f2c…"; c[keyPath: kp].signedBy = "Signer"
            c[keyPath: kp].signedOn = "2026-12-12"; c[keyPath: kp].signedAt = "New Delhi"; c[keyPath: kp].signatureEvidence = "Signed page scan"
        }
        c.hashReportEnclosed = true; c.hashReportReference = "Hash report annex 1"
        #expect(throws: PersonaWorkError.self) { try c.recordExecuted(evidence: "9f2c…", by: "Adv. Rao") }
        try c.recordExecuted(evidence: "Certificate as filed with the reply, diary no. 4411", by: "Adv. Rao")
        #expect(c.status == .executed && c.markdown().contains("EXECUTED — evidence recorded"))
        let us = PrivilegeReview(caseID: UUID(), title: "t", scheme: .usFRCP, items: [])
        #expect(throws: PersonaWorkError.self) { _ = try us.certificateWorksheets() }
    }

    // MARK: B3 HR

    @Test("B3: the process record prints each event's date")
    func b3() throws {
        var rec = WorkplaceProcessRecord(caseID: UUID(), title: "Grievance", standard: .balanceOfProbabilities,
                                         allegations: [WIAllegationResult(allegation: "Shouted at a colleague", response: .responded)])
        _ = try rec.add(.reportDelivered, person: "HR Director", recordedBy: "HR Director", summary: "Report sent", at: ProcedurePack.day(2026, 11, 2))
        #expect(rec.markdown().contains("2026-11-02"))
        #expect(rec.markdown().contains("Standard of proof applied: Balance of probabilities") && rec.markdown().contains("Response: Responded"))
    }

    @Test("B3: two allegations, one unresolved fact and an appeal — the investigator's report stays frozen when the appeal arrives; the restricted record shows who did what and when; the employee's summary leaves out unrelated witnesses; recommendations only when authorised; decision-makers per the procedure's rule")
    func b3Appeal() throws {
        var a1 = WIAllegationResult(allegation: "Shouted at Ana Ruiz", response: .responded)
        a1.parties = ["Sam Lee", "Ana Ruiz"]; a1.establishedFacts = ["Voice raised in the 3 March meeting"]
        a1.unestablishedFacts = ["Whether the words were aimed at Ana"]; a1.mitigation = "First incident in nine years"
        a1.evidenceRefs = ["Meeting notes 3 March"]; a1.respondentTreatment = "Told in writing; shown the notes; accompanied by a colleague"
        var a2 = WIAllegationResult(allegation: "Changed Tom Hill's rota without notice", response: .responded)
        a2.parties = ["Sam Lee", "Tom Hill"]; a2.establishedFacts = ["Rota changed on 5 March"]
        var rec = WorkplaceProcessRecord(caseID: UUID(), title: "Night shift", standard: .balanceOfProbabilities, allegations: [a1, a2])
        rec.mandate = "Investigate two grievances against Sam Lee"
        rec.witnesses = [WIWitnessNote(name: "Priya Shah", allegationIDs: [a1.id], summary: "Heard the raised voice"),
                         WIWitnessNote(name: "Dev Patel", allegationIDs: [a2.id], summary: "Saw the rota change")]
        rec.recommendations = ["Mediation between the teams"]
        try rec.decide(allegation: a1.id, outcome: .partlySubstantiated, reasoning: "Raised voice established; target unclear")
        try rec.decide(allegation: a2.id, outcome: .substantiated, reasoning: "Rota log shows the change")
        var report = rec.investigationReport()
        for words in ["Mandate: Investigate two grievances against Sam Lee", "Standard of proof applied: Balance of probabilities", "Response: Responded",
                      "Facts established:", "Voice raised in the 3 March meeting", "Facts not established:", "Whether the words were aimed at Ana",
                      "Mitigating circumstances: First incident in nine years", "Meeting notes 3 March", "Respondent's treatment: Told in writing", "Priya Shah", "Dev Patel"] {
            #expect(report.contains(words), "the report holds “\(words)”")
        }
        #expect(!report.contains("Mediation between the teams"), "recommendations only when authorised")
        rec.recommendationsAuthorisedBy = "Head of People (terms of reference)"
        report = rec.investigationReport()
        #expect(report.contains("Recommendations authorised by Head of People (terms of reference).") && report.contains("Mediation between the teams"))
        // Decision-makers: the report recipient cannot decide the hearing — unless the procedure permits it, with independence documented.
        _ = try rec.add(.reportDelivered, person: "Ops Manager", recordedBy: "Ops Manager", summary: "Report sent", at: ProcedurePack.day(2026, 11, 2))
        #expect(throws: PersonaWorkError.self) { _ = try rec.add(.hearingDecision, person: "Ops Manager", recordedBy: "Ops Manager", summary: "x") }
        rec.decisionMakerRule = WIDecisionMakerRule(procedure: "Disciplinary procedure 2025 §4", permittedException: "Fewer than 10 staff: the manager may hear it")
        #expect(throws: PersonaWorkError.self) { _ = try rec.add(.hearingDecision, person: "Ops Manager", recordedBy: "Ops Manager", summary: "x") }
        _ = try rec.add(.hearingDecision, person: "Ops Manager", recordedBy: "HR Advisor", authorityEvidence: "Delegation 2026-01", summary: "Final written warning",
                        independence: "Not involved in either incident; exception §4 relied on", at: ProcedurePack.day(2026, 11, 10))
        // The appeal arrives: the report freezes; later findings are refused and later edits do not reach it.
        _ = try rec.add(.appealLodged, person: "Sam Lee", recordedBy: "HR Advisor", summary: "Appeal against the warning", at: ProcedurePack.day(2026, 11, 14))
        #expect(rec.isReportFrozen)
        #expect(throws: PersonaWorkError.self) { try rec.decide(allegation: a1.id, outcome: .substantiated, reasoning: "Changed") }
        rec.allegations[0].establishedFacts = ["Edited after the appeal"]
        let frozen = rec.investigationReport()
        #expect(frozen.hasPrefix(report) && !frozen.contains("Edited after the appeal") && frozen.contains("Frozen on 2026-11-14 when an appeal by Sam Lee arrived"))
        _ = try rec.add(.appealReview, person: "Regional Director", recordedBy: "Regional Director", summary: "Warning upheld",
                        independence: "Senior to and outside the Ops line", at: ProcedurePack.day(2026, 11, 28))
        // The restricted record: who did what and when.
        let process = rec.processRecord()
        for words in ["2026-11-02 · Report delivered to Ops Manager", "2026-11-10 · Hearing decision by Ops Manager", "recorded by HR Advisor",
                      "evidence of authority: Delegation 2026-01", "Independence: Not involved in either incident", "2026-11-14 · Appeal lodged by Sam Lee",
                      "2026-11-28 · Appeal reviewed by Regional Director", "Investigation report frozen on 2026-11-14", "permitted exception: Fewer than 10 staff"] {
            #expect(process.contains(words), "the process record holds “\(words)”")
        }
        // The employee-facing summary for Tom Hill: his allegation and its witness only.
        #expect(throws: PersonaWorkError.self) { _ = try rec.outcomeSummary() }
        rec.summaryRecipient = "Tom Hill"
        let summary = try rec.outcomeSummary()
        #expect(summary.contains("Changed Tom Hill's rota without notice") && summary.contains("Dev Patel"))
        #expect(!summary.contains("Ana") && !summary.contains("Priya Shah") && !summary.contains("Heard the raised voice"))
        rec.summaryRecipient = "Someone Else"
        #expect(throws: PersonaWorkError.self) { _ = try rec.outcomeSummary() }
        // An older record (no new fields) still decodes.
        let old = #"{"id":"7C0A5E8E-1111-4C2B-9F0A-000000000001","caseID":"7C0A5E8E-1111-4C2B-9F0A-000000000002","title":"t","standard":"balanceOfProbabilities","allegations":[{"id":"7C0A5E8E-1111-4C2B-9F0A-000000000003","allegation":"a","reasoning":"","response":"responded"}],"terms":[],"events":[],"decisions":[]}"#
        let decoded = try JSONDecoder().decode(WorkplaceProcessRecord.self, from: Data(old.utf8))
        #expect(decoded.allegations.first?.parties == nil && !decoded.isReportFrozen)
    }

    // MARK: B4 Forensic

    @Test("B4: the schedule prints a row ID and the reversal reference")
    func b4() throws {
        let p = FormStandardsATests.usd("100.00"), refund = FormStandardsATests.usd("-30.00", "Acme refund")
        var fa = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, refund])
        try fa.resolve(lineID: refund.id, reversalOf: p.id)
        let md = fa.markdown(locale: Locale(identifier: "en_US"))
        #expect(md.contains("Row") && md.contains("R1") && md.contains("Reverses R1"))
        #expect(!md.contains("statement of truth"))
    }

    @Test("B4: an external reviewer re-adds each total from the schedule's rows alone; the control difference is printed; correcting a reversal invalidates the review; conclusions need exhibits; the ordinary workpaper carries no expert declaration; the Part 35 report exists only when commissioned and keeps signing status apart from the typed name")
    func b4Workpaper() throws {
        var p = FAScheduleLine(date: "2026-03-04", payee: "Acme", amountAsWritten: "100.00", statedCurrency: "USD", sourceRef: "Bank statement March")
        p.account = "Client a/c 1234"; p.counterAccount = "Acme Ltd"; p.sourcePage = "p.2"
        let refund = FormStandardsATests.usd("-30.00", "Acme refund"), other = FormStandardsATests.usd("25.00", "Beta")
        let wrong = FormStandardsATests.usd("-10.00", "Beta credit")
        var fa = ForensicScheduleRecord(caseID: UUID(), title: "Tracing", lines: [p, refund, other, wrong], expectsPairing: [other.id])
        fa.scheduleNumber = "Schedule 3"; fa.signConvention = .positiveIsDebit
        fa.controlTotals = ["USD": FAControlTotal(amount: Decimal(string: "60")!, source: "Statement closing figure, p.4")]
        try fa.resolve(lineID: refund.id, reversalOf: p.id)
        fa.preparedBy = FASignOff(typedName: "Ada Clerk", role: "Senior", signatureEvidence: nil)
        fa.reviewSignOff = FASignOff(typedName: "Rita Review", role: "Manager", signatureEvidence: "Initialled workpaper scan")
        let md = fa.markdown(locale: Locale(identifier: "en_US"))
        // The reviewer's reconstruction: the rows marked in the selected total, re-added, equal the printed total.
        let rows = md.components(separatedBy: "\n").filter { $0.range(of: #"^\| R\d+ \|"#, options: .regularExpression) != nil }
        #expect(rows.count == 4)
        var sum = Decimal(0)
        for r in rows {
            let cells = r.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells[9].hasPrefix("Yes") else { continue }
            sum += try #require(Decimal(string: cells[6].replacingOccurrences(of: "USD ", with: "")))
        }
        #expect(sum == fa.totals["USD"] && sum == Decimal(string: "60"), "100 − 30 − 10 (25 unpaired is left out)")
        #expect(md.contains("- USD: 60.00") && md.contains("USD: control 60.00 (Statement closing figure, p.4) − selected 60.00 = difference 0.00"))
        #expect(md.contains("Schedule no.: Schedule 3") && md.contains("| R1 | 2026-03-04 | Acme | Client a/c 1234 → Acme Ltd |") && md.contains("| Dr |"))
        #expect(md.contains("Reversed by R2") && md.contains("Reverses R1") && md.contains("Bank statement March, p.2"))
        #expect(md.contains("Prepared by: typed name: Ada Clerk (Senior) · signature: not signed") && md.contains("Reviewed by: typed name: Rita Review (Manager) · signature: signed"))
        // Correcting a reversal invalidates the review.
        try fa.resolve(lineID: wrong.id, reversalOf: p.id)
        #expect(fa.reviewSignOff == nil && fa.invalidatedReviews?.count == 1)
        let md2 = fa.markdown(locale: Locale(identifier: "en_US"))
        #expect(md2.contains("Reviewed by: not signed off") && md2.contains("Review by Rita Review of") && md2.contains("invalidated"))
        // Conclusions tied to exhibits.
        #expect(throws: PersonaWorkError.self) { try fa.addOpinion("Funds were diverted", exhibits: []) }
        #expect(throws: PersonaWorkError.self) { try fa.addOpinion("Funds were diverted", exhibits: ["R9"]) }
        try fa.addOpinion("Net 60 left the client account to Acme", exhibits: ["R1", "R2", "Bank statement March p.2"])
        let md3 = fa.markdown(locale: Locale(identifier: "en_US"))
        #expect(md3.contains("Net 60 left the client account to Acme — exhibits: R1, R2, Bank statement March p.2"))
        // The ordinary workpaper: no expert declaration.
        for words in ["statement of truth", "Statement of truth", "duty to the court", "contempt of court"] { #expect(!md3.contains(words)) }
        #expect(throws: PersonaWorkError.self) { _ = try fa.expertReport(locale: Locale(identifier: "en_US")) }
        // Commissioned in England and Wales: the PD 35 structure; typed name without signature stays a draft.
        try fa.commissionExpert(forum: .englandWalesPart35, instructedBy: "Mays & Kerr LLP for the claimant", instructionsReference: "Letter of instruction 2 Dec 2026")
        fa.expertEngagement?.court = "High Court, Business and Property Courts"
        fa.expertEngagement?.assumptions = ["The statements supplied are complete"]
        fa.expertEngagement?.contributors = [FAContributor(name: "B. Analyst", qualifications: "ACA", work: "Re-performed the bank reconciliation", underSupervision: true)]
        fa.expertEngagement?.signature = FASignOff(typedName: "Dr Expert", role: "FCA")
        fa.expertEngagement?.truthConfirmed = true; fa.expertEngagement?.dutyConfirmed = true
        var report = try fa.expertReport(locale: Locale(identifier: "en_US"))
        for words in ["Addressed to the court: High Court", "The expert's qualifications", "Literature and other material relied on",
                      "The substance of the material facts and instructions", "Facts within the expert's own knowledge", "The statements supplied are complete",
                      "B. Analyst (ACA) — Re-performed the bank reconciliation — under the expert's supervision", "Range of opinion", "Summary of conclusions",
                      "Qualification of the opinion", "I understand my duty to the court", FAExpertEngagement.pd35StatementOfTruth,
                      "Net 60 left the client account to Acme — exhibits: R1, R2", "DRAFT — not signed", "typed name: Dr Expert (FCA) · signature: not signed",
                      "not reviewed by a practitioner"] {
            #expect(report.contains(words), "the expert report holds “\(words)”")
        }
        fa.expertEngagement?.signature?.signatureEvidence = "Wet-ink signature page, scanned"
        report = try fa.expertReport(locale: Locale(identifier: "en_US"))
        #expect(report.contains("**Status:** Signed") && report.contains("signature: signed — Wet-ink signature page"))
    }

    // MARK: B5 SIU

    @Test("B5: the official submission is pending until its confirmation is recorded")
    func b5() throws {
        var rec = SIUReferralRecord(caseID: UUID(), title: "Claim 77", claimNumber: "C-77",
                                    origin: SIUReferralOrigin(originatingHandler: "M. Lopez", externalReportSource: nil, referredOn: "2026-11-01", scope: "Invoices", response: nil),
                                    scheme: .us, claimStatusAsReported: nil)
        let s = try rec.addSearch(.localRecords, source: "Claims system", date: "2026-11-02", result: "Two prior claims")
        rec.priorClaims = [SIUPriorClaim(claimRef: "INV-1 duplicate", foundBy: s.id, explanation: "Same invoice resubmitted after a portal error"),
                           SIUPriorClaim(claimRef: "Prior claim C-12", foundBy: s.id, explanation: nil)]
        #expect(rec.markdown().contains("Official submission: pending"))
        // The explained duplicate invoice is closed; the unexplained prior claim survives.
        #expect(rec.closedIndicators.map(\.claimRef) == ["INV-1 duplicate"] && rec.indicators.map(\.claimRef) == ["Prior claim C-12"])
        let back = rec.returnToHandler()
        #expect(back.contains("Indicators closed (explained)\n- INV-1 duplicate — Same invoice resubmitted after a portal error"))
        #expect(back.contains("Indicators still unresolved (for review, not findings)\n- Prior claim C-12") && back.contains("The decision on the claim stays with the claims handler"))
        // The California eFD-1 worksheet: the five questions mapped to supported answers; the unresolved indicator only.
        #expect(throws: PersonaWorkError.self) { _ = try rec.submissionWorksheet() }
        var sub = SIUSubmission(form: .californiaEFD1)
        sub.allegationSource = "Two claims for the same repair; match report from the industry database"
        sub.allegedMisrepresentation = "Repair invoice claimed twice"; sub.attributedTo = "The insured, J. Doe"
        sub.materialEffect = "Would increase the payment by USD 4,200"; sub.witnessesAndDocuments = "Body shop manager; invoices 1 and 2"
        sub.competingExplanation = "The insured says the second claim covers a later repair"; sub.reportingContact = "M. Lopez, SIU, 555-0100"
        sub.reviewDate = "2026-12-12"; sub.investigationComplete = false
        sub.deadline = SIUFilingDeadline(dueDate: "2027-01-30", rule: "Within the period the regulation sets after the suspicion is formed",
                                         authority: "The insurer's SIU manual, chapter 7", version: "SIU manual 2026-2", enteredBy: "M. Lopez")
        rec.submission = sub
        let ws = try rec.submissionWorksheet()
        for words in ["What facts caused the reporting party to believe insurance fraud occurred or may have occurred?", "Repair invoice claimed twice — attributed to The insured, J. Doe",
                      "How is the alleged misrepresentation(s) material", "Would increase the payment by USD 4,200", "The investigation is not complete.",
                      "Competing explanation\nThe insured says", "Reporting contact: M. Lopez", "Review date: 2026-12-12",
                      "Filing deadline: 2027-01-30 — Within the period", "version SIU manual 2026-2; entered by M. Lopez", "Unresolved indicator: Prior claim C-12",
                      "Official submission: pending — no confirmation recorded", "not reviewed by a practitioner; check the current official form before filing", "read 2026-12-13"] {
            #expect(ws.contains(words), "the worksheet holds “\(words)”")
        }
        #expect(!ws.contains("INV-1 duplicate"), "an explained indicator is closed and stays out of the referral")
        // Filing is logged only when evidenced.
        #expect(throws: PersonaWorkError.self) { try rec.submission?.recordFiling(acknowledgment: "CDI 2026-55", evidence: " ", by: "M. Lopez") }
        #expect(rec.submission?.isFiled == false && rec.markdown().contains("Official submission: pending"))
        try rec.submission?.recordFiling(acknowledgment: "CDI case 2026-55871", evidence: "Portal confirmation email of 14 Dec 2026", by: "M. Lopez",
                                         at: ProcedurePack.day(2026, 12, 14))
        #expect(rec.markdown().contains("Official submission: submitted — acknowledgment CDI case 2026-55871 (evidence: Portal confirmation email of 14 Dec 2026; recorded by M. Lopez, 2026-12-14)"))
    }
}
