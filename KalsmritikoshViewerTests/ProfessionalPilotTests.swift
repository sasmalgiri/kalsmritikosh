//
//  ProfessionalPilotTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13 §8 and Appendix A — each profession's pilot journey, in the §8 order, on the
//  phone's encrypted case store, offline, with plain-text sources read for real (no AI): every job saved and reopened
//  after a relaunch with its exact values, refused for a disallowed role and for a broken field rule, re-reviewed after
//  an amended source with both versions kept, decided by a reviewer, an output issued and read back (fields, dates,
//  currency precision, source references, page breaks, sign-off, recipient exclusions), a lookup kept as an answer and
//  as a scoped no-result record, closing and reopening — plus the profession's representative scenario from §8.
//

import Foundation
import PDFKit
import Testing
#if os(iOS)
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

/// A store, a folder for source files, the people of a pilot case and helpers.
nonisolated struct PilotFixture {
    let store: CaseStore
    let root: URL
    let dir: URL
    let keyring: MemoryCaseKeyring
    let owner = CaseActor(name: "Asha")
    let reviewer = CaseActor(name: "Ravi")
    let worker = CaseActor(name: "Joe")
    let viewer = CaseActor(name: "Vic")

    static func make(_ label: String) async throws -> PilotFixture {
        let (store, root, keyring) = try await SliceFixture.store(label)
        let dir = try CaseStoreFixture.root(label + "-in")
        return PilotFixture(store: store, root: root, dir: dir, keyring: keyring)
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: dir) }

    /// A case of the profession with the three other people given their roles on the phone.
    func openCase(_ title: String, _ persona: WorkPersona, country: String, assignment: String, jurisdiction: String?,
                  recipients: [String]) async throws -> StandaloneCase {
        var s = CaseStoreFixture.setup(title, persona: persona, country: country, owner: owner.name)
        s.assignmentID = assignment
        s.jurisdictions = jurisdiction.flatMap { CaseJurisdictionRef.typed($0, kind: "subdivision") }.map { [$0] } ?? []
        s.recipients = recipients
        let c = try #require(await store.createCase(s, by: owner).value)
        #expect(await store.grantRole(.reviewer, to: reviewer.name, in: c.id, as: owner).value != nil)
        #expect(await store.grantRole(.investigator, to: worker.name, in: c.id, as: owner).value != nil)
        #expect(await store.grantRole(.viewer, to: viewer.name, in: c.id, as: owner).value != nil)
        return c
    }

    /// A plain-text source admitted to the case and read on the device (one passage per line).
    func source(_ title: String, _ lines: [String], in caseID: UUID) async throws -> EvidenceRecord {
        let file = try SliceFixture.text(lines.joined(separator: "\n"), dir)
        let e = try #require(try await store.admit(CaseStoreFixture.input(.file, title, parts: [file]), to: caseID, as: owner).value)
        _ = await store.setEvidenceLanguage(e.id, "en", as: owner)
        _ = await store.readEvidence(e.id, with: CaseLocalReader(pages: nil, speech: nil), as: owner)
        return e
    }

    /// The first passage of the case containing the words.
    func passage(_ words: String, in caseID: UUID) async throws -> CasePassageHit {
        try #require(await store.findPassages(words, in: caseID, as: owner).value?.hits.first)
    }

    func cite(_ words: String, _ stance: CaseCitationStance = .supports, in caseID: UUID) async throws -> CaseCitationInput {
        CaseCitationInput(passageID: try await passage(words, in: caseID).id, stance: stance)
    }

    /// Replace a text source with a corrected version and read it again.
    func amend(_ e: EvidenceRecord, _ lines: [String], reason: String) async throws -> CaseRevisionResult {
        let file = try SliceFixture.text(lines.joined(separator: "\n"), dir)
        let r = try #require(await store.reviseSource(e.id, [.add(file)], reason: reason, as: owner).value)
        _ = await store.readEvidence(e.id, with: CaseLocalReader(pages: nil, speech: nil), as: owner)
        return r
    }

    /// The same store reopened as after a relaunch (same key).
    func relaunch() async -> CaseStore {
        await store.close()
        let again = CaseStore(root: root, keyring: keyring)
        _ = await again.open()
        return again
    }

    /// Issue, export and read the PDF back; the text with all whitespace removed (as PDFKit lays lines out).
    func issueAndRead(_ draft: CaseReportDraft, in caseID: UUID, on store: CaseStore) async throws -> (issue: CaseReportIssue, text: String, check: CaseReportCheck) {
        let issue = try #require(await store.issueReport(draft, in: caseID, as: owner).value)
        let out = dir.appendingPathComponent("issued-\(issue.version).pdf")
        let check = try #require(await store.exportIssued(issue.id, to: out, as: owner).value)
        let doc = try #require(PDFDocument(url: out))
        let text = (0..<doc.pageCount).map { doc.page(at: $0)?.string ?? "" }.joined(separator: "\n")
        return (issue, Self.flat(text), check)
    }

    static func flat(_ s: String) -> String { s.components(separatedBy: .whitespacesAndNewlines).joined() }
}

@Suite("Professional pilots — §8 journeys and Appendix A checks on the phone", .serialized)
struct ProfessionalPilotTests {

    @Test("Shared rules: pilot packs only where the case's explicit jurisdiction matches; field checks; the moved privilege rule")
    func sharedRules() throws {
        let mh = [CaseJurisdictionRef.typed("IN-MH", kind: "subdivision")].compactMap { $0 }
        #expect(CaseProcedureScopeRule.coverage(country: "IN", assignmentID: "lawyer.litigation", jurisdictions: mh)
                == .pilot(packID: "in.court-linked-matter", version: "2026.12-pilot.1"))
        #expect(CaseProcedureScopeRule.coverage(country: "GB", assignmentID: "lawyer.litigation", jurisdictions: []) == .general(reason: "noPack"))
        #expect(CaseProcedureScopeRule.coverage(country: "unspecified", assignmentID: "lawyer.litigation", jurisdictions: []) == .general(reason: "countryNotStated"))
        let sct = [CaseJurisdictionRef.typed("GB-SCT", kind: "subdivision")].compactMap { $0 }
        #expect(CaseProcedureScopeRule.coverage(country: "GB", assignmentID: "investigator.internal", jurisdictions: sct) == .general(reason: "outOfScope"))
        #expect(CaseProcedureScopeRule.coverage(country: "GB", assignmentID: "investigator.internal", jurisdictions: []) == .general(reason: "jurisdictionNeeded"))
        // Every pilot job of every profession is in the catalogue in the §8 order with the Mac's completion rule.
        #expect(CaseJobCatalog.pilot(forPersona: "lawyer").map(\.id) == ["law.matter-intake", "law.deadlines", "law.privilege", "law.ask",
                                                                          "law.redaction", "law.production", "law.matter-closure"])
        #expect(CaseJobCatalog.definition("law.production")?.workProductID == "law.production.PRD")
        #expect(CaseJobCatalog.definition("law.privilege")?.operation == "law.privilege.produce")
        let priv = try #require(CaseJobCatalog.definition("law.privilege"))
        #expect(CaseJobRules.choices(priv, priv.field("classification")!, country: "IN").contains("in.litigation"))
        #expect(CaseJobRules.choices(priv, priv.field("classification")!, country: "FR") == ["gen.legalAdvice", "gen.confidential", "none"])
        let p = CaseJobRules.check(priv, ["document": "x", "classification": "in.litigation", "disposition": "produced", "description": "d"], country: "IN")
        #expect(Set(p) == [CaseJobProblem("basis", "privilege.basisRequired"), CaseJobProblem("disposition", "privilege.withheldButProduced")])
        #expect(CaseJobRules.money("600000.00 EUR")?.value == Decimal(600000) && CaseJobRules.money("$500") == nil && CaseJobRules.money("500") == nil)
    }

    #if !os(iOS)
    @Test("Catalogue reconciliation (Mac): every phone pilot job is a Work Center job with the same completion rule (document type and posting operation); the nine *.ask lookups keep the newer Mac rule")
    func reconcilesWithWorkCenter() throws {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(WCJobDefinitionsData.json.utf8)) as? [String: Any])
        let jobs = try #require(root["jobs"] as? [[String: Any]])
        var rule: [String: (String, String)] = [:]
        for j in jobs {
            guard let id = j["job"] as? String, let cur = j["currentRevision"] as? Int, let revs = j["revisions"] as? [[String: Any]],
                  revs.indices.contains(cur - 1), let c = revs[cur - 1]["completion"] as? [String: Any] else { continue }
            rule[id] = ((c["docType"] as? String) ?? "", (c["operation"] as? String) ?? "")
        }
        for d in CaseJobCatalog.pilot {
            let r = try #require(rule[d.id], "\(d.id) is a Work Center job")
            #expect(r.0 == d.docType && r.1 == d.operation, "\(d.id): \(r) vs \(d.docType) \(d.operation)")
        }
    }
    #endif

    @Test("Schema v3 → v4: the citations table is rebuilt for job records with every citation and review flag kept, the rollback copy made, foreign keys intact")
    func migrationV4() async throws {
        let root = try CaseStoreFixture.root("v4"); defer { try? FileManager.default.removeItem(at: root) }
        let key = Data((0..<32).map { UInt8($0) })
        let path = root.appendingPathComponent(CaseStore.databaseName).path
        do {
            let db = try CaseSQL(path: path, key: key)
            for (v, script) in CaseStoreSchema.migrations where v <= 3 { try db.exec(script) }
            try db.exec("PRAGMA user_version = 3;")
            let c = UUID().uuidString, e = UUID().uuidString, cite = UUID().uuidString
            try db.exec("INSERT INTO cases (id, created_at, created_by, created_tz) VALUES (?, 1, 'Asha', 'UTC');", [.text(c)])
            try db.exec("""
                INSERT INTO evidence (id, case_id, kind, title, origin, collector, acquired_at, acquired_tz, raw_camera_original, capture_note, created_at)
                VALUES (?, ?, 'file', 'Old', 'o', 'Asha', 1, 'UTC', 0, '', 1);
                """, [.text(e), .text(c)])
            try db.exec("""
                INSERT INTO citations (id, case_id, owner_kind, owner_id, owner_revision, evidence_id, version, part, part_sha, locator, start, end, quote, stance, at)
                VALUES (?, ?, 'finding', ?, 1, ?, 1, 1, 'abc', 'row', 1, 1, 'kept quote', 'supports', 1);
                """, [.text(cite), .text(c), .text(UUID().uuidString), .text(e)])
            try db.exec("""
                INSERT INTO review_flags (id, case_id, owner_kind, owner_id, citation_id, evidence_id, old_version, new_version, old_text, raised_at)
                VALUES (?, ?, 'finding', ?, ?, ?, 1, 2, 'kept quote', 1);
                """, [.text(UUID().uuidString), .text(c), .text(UUID().uuidString), .text(cite), .text(e)])
        }
        let store = CaseStore(root: root, keyring: MemoryCaseKeyring(key))
        #expect(await store.open() == .ready)
        #expect(await store.lastRollbackCopy != nil, "a rollback copy before the change")
        let db = try #require(await store.database)
        #expect(try db.query("PRAGMA user_version;").first?.i(0) == CaseStoreSchema.latest)
        #expect(try db.query("SELECT quote FROM citations;").first?.s(0) == "kept quote")
        #expect(try db.query("SELECT COUNT(*) FROM review_flags f JOIN citations c ON c.id = f.citation_id;").first?.i(0) == 1)
        #expect(try db.query("PRAGMA foreign_key_check;").isEmpty && (try db.query("PRAGMA foreign_keys;").first?.i(0)) == 1)
        #expect(throws: (any Error).self) { try db.exec("DELETE FROM citations;") }
    }

    @Test("Lawyer (7 jobs): open matter → key dates → privilege log → search → check redactions → production set → close or reopen; scenario: an email and its disputed attachment reviewed separately, the attachment withheld, the recipient preview checked, the exact log entry reopened from the receipt")
    func lawyerPilot() async throws {
        let f = try await PilotFixture.make("law"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Mehta v. Orion Traders", .lawyer, country: "IN", assignment: "lawyer.litigation", jurisdiction: "IN-MH",
                                     recipients: ["Opposing counsel", "Client"])
        #expect(CaseProcedureScopeRule.coverage(country: c.setup.country, assignmentID: c.setup.assignmentID, jurisdictions: c.setup.jurisdictions).isPilot)

        // law.matter-intake — refused without the forum and for a viewer; saved; IMP posted.
        var intake = ["clientInstructions": "Defend the claim for unpaid goods.", "workRequested": "Review, privilege, production.",
                      "custodians": "Mr Mehta (sales); Ms Rao (accounts)", "preservation": "Mailbox of Mr Mehta, Jan–Mar 2026", "handlingRestrictions": "Client only"]
        #expect(await store.saveJobRecord("law.matter-intake", fields: intake, in: c.id, as: f.owner).unavailable?.intended == "forum:required")
        intake["forum"] = "Commercial Court, Mumbai"
        #expect(await store.saveJobRecord("law.matter-intake", fields: intake, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let opened = try #require(await store.saveJobRecord("law.matter-intake", fields: intake, in: c.id, as: f.owner).value)
        #expect(await store.setWorkProduct("law.matter-intake.IMP", .draft, note: "", in: c.id, as: f.owner).value != nil)

        // law.deadlines — the date and its basis are typed from the order; a stranger cannot own it; independent review is the reviewer's decision.
        var date = ["trigger": "Order of 3 March 2026", "dueDay": "2026-02-30", "owner": "Stranger", "status": "open",
                    "basis": "Paragraph 4 of the order (typed as written)", "calculation": "Date stated in the order; nothing calculated."]
        let dateProblems = await store.jobProblems("law.deadlines", date, in: c.id, as: f.owner).value ?? []
        #expect(Set(dateProblems) == [CaseJobProblem("dueDay", "day"), CaseJobProblem("owner", "member")])
        date["dueDay"] = "2026-04-17"; date["owner"] = "Joe"
        let deadline = try #require(await store.saveJobRecord("law.deadlines", fields: date, in: c.id, as: f.worker).value)
        #expect(await store.decideJobRecord(deadline.id, accept: true, note: "", as: f.worker).unavailable?.reason == .notPermitted, "an investigator does not review")

        // law.privilege — the email and the attachment separately, each tied to its source passage.
        let email = try await f.source("Email Mehta to Rao 2 March 2026", ["From: Mehta To: Rao", "Please call me on 98200 11111 about the shipment.",
                                                                             "Attachment: settlement draft"], in: c.id)
        let attachment = try await f.source("Attachment — settlement draft", ["Without prejudice settlement proposal", "Offer: INR 4,50,000"], in: c.id)
        let emailEntry = ["document": "Email of 2 March 2026", "item": email.id.uuidString, "classification": "none", "disposition": "produced",
                          "description": "Email between client staff about a shipment"]
        #expect(await store.saveJobRecord("law.privilege", fields: emailEntry, in: c.id, as: f.owner).unavailable?.intended == "passages:required")
        let emailLog = try #require(await store.saveJobRecord("law.privilege", fields: emailEntry, citing: [try await f.cite("shipment", in: c.id)],
                                                              in: c.id, as: f.owner).value)
        var attEntry = ["document": "Attachment to the email of 2 March 2026", "item": attachment.id.uuidString, "partOf": emailLog.id.uuidString,
                        "classification": "in.litigation", "disposition": "produced", "description": "Draft settlement proposal"]
        let attRefusal = await store.saveJobRecord("law.privilege", fields: attEntry, citing: [try await f.cite("Without prejudice", in: c.id)], in: c.id, as: f.owner)
        #expect(attRefusal.unavailable?.intended == "basis:privilege.basisRequired")
        attEntry["basis"] = "Prepared for the litigation at counsel's request"; attEntry["disposition"] = "withheldInFull"
        let attLog = try #require(await store.saveJobRecord("law.privilege", fields: attEntry, citing: [try await f.cite("Without prejudice", in: c.id)],
                                                            in: c.id, as: f.owner).value)
        #expect(attLog.fields["partOf"] == emailLog.id.uuidString && attLog.citations.first?.evidenceID == attachment.id)
        #expect(await store.decideJobRecord(attLog.id, accept: true, note: "", as: f.owner).unavailable?.intended == "another reviewer",
                "the author does not approve their own entry while a reviewer exists")
        for r in [emailLog, attLog] { #expect(await store.decideJobRecord(r.id, accept: true, note: "Counsel's decision", as: f.reviewer).value?.status == .accepted) }

        // law.ask — a scoped answer and a documented no-result search.
        let found = try #require(await store.findPassages("settlement", in: c.id, as: f.owner).value)
        let answer = try #require(await store.recordJobSearch("law.ask", question: "Was a settlement proposed?", result: found, in: c.id, as: f.owner).value)
        #expect(answer.fields["answer"] == "found" && !answer.citations.isEmpty)
        let none = try #require(await store.findPassages("arbitration", in: c.id, as: f.owner).value)
        let noResult = try #require(await store.recordJobSearch("law.ask", question: "Is there an arbitration clause?", result: none,
                                                                 unanswered: "Ask the client for the contract", in: c.id, as: f.owner).value)
        #expect(noResult.fields["answer"] == "confirmedNone" && noResult.fields["unanswered"] == "Ask the client for the contract" && noResult.citations.isEmpty)

        // law.production — the withheld attachment cannot be in the set; privilege must be checked.
        var set = ["setName": "Production 1", "recipient": "Opposing counsel", "items": [email.id, attachment.id].map(\.uuidString).joined(separator: ","),
                   "privilegeChecked": "yes"]
        #expect(await store.saveJobRecord("law.production", fields: set, in: c.id, as: f.owner).unavailable?.intended == "items:production.withheldItem")
        set["items"] = email.id.uuidString; set["privilegeChecked"] = "no"
        #expect(await store.saveJobRecord("law.production", fields: set, in: c.id, as: f.owner).unavailable?.intended == "privilegeChecked:production.privilegeNotChecked")
        set["privilegeChecked"] = "yes"
        let production = try #require(await store.saveJobRecord("law.production", fields: set, in: c.id, as: f.owner).value)

        // law.redaction — the mobile number withheld from the copy; a long reason runs over a page break.
        let longReason = Array(repeating: "Personal data unrelated to the issues in the claim is removed from the copy for the other side.", count: 70).joined(separator: " ")
        let redaction = try #require(await store.saveJobRecord("law.redaction", fields: ["copyOf": email.id.uuidString, "recipient": "Opposing counsel",
                                                                                        "terms": "98200 11111", "reason": longReason],
                                                               citing: [try await f.cite("98200", .context, in: c.id)], in: c.id, as: f.owner).value)
        // Not yet reviewed: the preview says so before anything is made.
        var draft = CaseReportDraft(recipient: "Opposing counsel", language: "en", template: "law.production", findingIDs: [],
                                    jobRecordIDs: [production.id, redaction.id])
        let early = try #require(await store.previewReport(draft, in: c.id, as: f.owner).value)
        #expect(early.problems.contains(.recordNotAccepted(production.id)) && early.problems.contains(.recordNotAccepted(redaction.id)))
        for r in [production, redaction] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked", as: f.reviewer) }
        let preview = try #require(await store.previewReport(draft, in: c.id, as: f.owner).value)
        #expect(preview.problems.isEmpty, "\(preview.problems)")
        #expect(preview.withheld.contains { $0.term == "98200 11111" }, "the recipient preview shows what is withheld")
        draft.recipient = "Client"
        #expect(try #require(await store.previewReport(draft, in: c.id, as: f.owner).value).problems.contains(.professional("report.recipientMismatch")))
        draft.recipient = "Opposing counsel"

        let (issue, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed && check.pageCount >= 2, "pagination over a page break, references and withheld words checked")
        #expect(text.contains(PilotFixture.flat("Production sets: Production 1")) && text.contains(PilotFixture.flat("Recipient: Opposing counsel")))
        #expect(text.contains(PilotFixture.flat("Privilege dispositions checked: Yes")))
        #expect(text.contains(PilotFixture.flat("Email Mehta to Rao 2 March 2026")), "the produced item is an exhibit")
        #expect(!text.contains("Withoutprejudice") && !text.contains("98200"), "the withheld attachment and the withheld number are not in the output")
        #expect(text.contains(PilotFixture.flat("Accepted by Ravi on")) && text.contains(PilotFixture.flat("Issued by Asha on")), "sign-off")
        // Reopen the exact log entry from the receipt.
        let receipt = try #require(issue.receipt)
        #expect(receipt.findings.contains(CaseReportFindingRef(id: production.id, revision: 1)))
        #expect(await store.jobRecord(production.id, revision: receipt.findings.first { $0.id == production.id }?.revision, as: f.owner).value?.fields == production.fields)

        // An amended source: only the email's entry is marked; it cannot be accepted until revised; both versions kept.
        let amended = try await f.amend(email, ["From: Mehta To: Rao", "Please call me about the delivery.", "Attachment: settlement draft"], reason: "Client sent the complete email")
        #expect(amended.flagged.count >= 1)
        let flagged = try #require(await store.jobRecord(emailLog.id, as: f.owner).value)
        #expect(flagged.status == .needsReview)
        #expect(await store.jobRecord(attLog.id, as: f.owner).value?.status == .accepted, "the attachment's entry does not depend on the email")
        #expect(await store.decideJobRecord(emailLog.id, accept: true, note: "", as: f.reviewer).unavailable?.intended == "review the changed source first")
        let revised = try #require(await store.saveJobRecord("law.privilege", fields: emailEntry, citing: [try await f.cite("delivery", in: c.id)],
                                                             revising: emailLog.id, in: c.id, as: f.owner).value)
        #expect(revised.revision == 2 && revised.status == .draft)
        #expect(await store.jobRecord(emailLog.id, revision: 1, as: f.owner).value?.citations.first?.quote.contains("shipment") == true, "the earlier revision as it was")

        // An interrupted entry is kept and offered again after a relaunch.
        #expect(await store.saveJobDraft("law.deadlines", record: nil, fields: ["trigger": "Letter of 9 March"], in: c.id, as: f.worker).value != nil)
        store = await f.relaunch()
        #expect(await store.jobDraft("law.deadlines", record: nil, in: c.id, as: f.worker).value??["trigger"] == "Letter of 9 March")
        let again = try #require(await store.openCase(c.id, as: f.owner).value)
        #expect(again.role == .owner && again.setup.scope == c.setup.scope && again.setup.assignmentID == "lawyer.litigation")
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields == opened.fields, "the intake record reopens exactly")
        #expect(await store.jobRecords("law.privilege", in: c.id, as: f.viewer).value?.count == 2, "a viewer reads the log")

        // law.matter-closure — a viewer cannot close; the closure record is required; open dates are listed; reopen kept.
        let closing = ["finalFile": "Pleadings, privilege log, production 1", "handlingInstructions": "Keep 7 years", "reopenTrigger": "An appeal"]
        #expect(await store.closeWithJobRecord("law.matter-closure", fields: closing, reason: "Matter settled", recipient: "Client", reopenConditions: "Appeal filed",
                                               in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        #expect(await store.closeWithJobRecord("law.matter-closure", fields: [:], reason: "Matter settled", recipient: "Client", reopenConditions: "Appeal filed",
                                               in: c.id, as: f.owner).unavailable?.intended == "finalFile:required")
        let closed = try #require(await store.closeWithJobRecord("law.matter-closure", fields: closing, reason: "Matter settled", recipient: "Client",
                                                                 reopenConditions: "Appeal filed", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("law.deadlines: Order of 3 March 2026") }, "the open date is listed")
        #expect(closed.unresolved.contains { $0.hasPrefix("law.privilege: Email of 2 March 2026") }, "the revised entry still waiting for review is listed")
        #expect(await store.saveJobRecord("law.deadlines", fields: date, in: c.id, as: f.owner).unavailable?.reason == .caseClosed)
        #expect(await store.reopenCase(c.id, reason: "Appeal filed", as: f.owner).value != nil)
        let history = try #require(await store.stageHistory(of: c.id, as: f.owner).value)
        #expect(history.map(\.closed) == [true, false] && history.first?.reason == "Matter settled")
        #expect(await store.jobRecords("law.matter-closure", in: c.id, as: f.owner).value?.first?.fields["reopenTrigger"] == "An appeal")
    }

    @Test("HR / compliance (7 jobs): record complaint → allegations and terms of reference → evidence register → search → compare accounts → investigation report → close complaint; scenario: two allegations and one response, the unresolved allegation kept apart, the witness note restricted, who made each decision shown")
    func hrPilot() async throws {
        let f = try await PilotFixture.make("hr"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Warehouse conduct complaint", .compliance, country: "GB", assignment: "compliance.complaintInvestigation",
                                     jurisdiction: nil, recipients: ["Head of People"])
        #expect(CaseProcedureScopeRule.coverage(country: "GB", assignmentID: c.setup.assignmentID, jurisdictions: []) == .general(reason: "noPack"))

        // hr.complaint-intake — the impartial reviewer is not the reporter; a viewer cannot record it.
        var intake = ["reportedBy": "Ravi", "reporterAccount": "My supervisor shouted at me on two shifts.", "conflicts": "None known",
                      "impartialReviewer": "Ravi", "supportNeeds": "Change of shift pattern"]
        #expect(await store.saveJobRecord("hr.complaint-intake", fields: intake, in: c.id, as: f.owner).unavailable?.intended == "impartialReviewer:hr.reviewerIsReporter")
        intake["reportedBy"] = "Priya Shah"
        #expect(await store.saveJobRecord("hr.complaint-intake", fields: intake, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let opened = try #require(await store.saveJobRecord("hr.complaint-intake", fields: intake, in: c.id, as: f.owner).value)

        // hr.allegations — the period runs forwards; no outcome before the respondent was asked; an outcome needs reasons and the standard.
        var a = ["allegation": "Shouting on 4 March", "conduct": "Raised voice and insults", "policyVersion": "Dignity at Work policy v3 (2025)",
                 "periodFrom": "2026-03-05", "periodTo": "2026-03-04", "question": "Did the supervisor shout insults on 4 March?",
                 "response": "notYetPut", "outcome": "substantiated"]
        let aProblems = Set(await store.jobProblems("hr.allegations", a, in: c.id, as: f.owner).value ?? [])
        #expect(aProblems.isSuperset(of: [CaseJobProblem("periodTo", "hr.periodOrder"), CaseJobProblem("outcome", "hr.responseFirst"),
                                         CaseJobProblem("standard", "required"), CaseJobProblem("reasoning", "required")]))
        a["periodFrom"] = "2026-03-04"; a["response"] = "responded"; a["standard"] = "balanceOfProbabilities"
        a["reasoning"] = "Two witnesses heard it; the respondent accepts raising his voice."
        let first = try #require(await store.saveJobRecord("hr.allegations", fields: a, in: c.id, as: f.worker).value)
        let b = ["allegation": "Exclusion from overtime", "conduct": "Overtime offered to others only", "policyVersion": "Overtime procedure 2024",
                 "periodFrom": "2026-02-01", "periodTo": "2026-03-31", "question": "Was overtime withheld because of the complaint?", "response": "notYetPut"]
        let second = try #require(await store.saveJobRecord("hr.allegations", fields: b, in: c.id, as: f.worker).value)

        // hr.evidence-custody and hr.ask
        let notes = try await f.source("Interview notes — Ms Shah", ["He shouted that I was useless in front of the team.", "This happened on 4 March at 14:00."], in: c.id)
        let resp = try await f.source("Interview notes — Mr Kerr", ["I raised my voice once about safety.", "I did not insult anyone."], in: c.id)
        let witness = try await f.source("Witness note — confidential", ["Witness W1 heard the word useless shouted."], in: c.id)
        let reg = try #require(await store.saveJobRecord("hr.evidence-custody", fields: ["item": witness.id.uuidString, "source": "W1 (identity withheld)",
                                                                                         "receivedDay": "2026-03-06", "access": "Investigator and reviewer only",
                                                                                         "transfers": "None"], restricted: true, in: c.id, as: f.owner).value)
        #expect(reg.restricted)
        let found = try #require(await store.findPassages("useless", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("hr.ask", question: "Was the word 'useless' used?", result: found, in: c.id, as: f.owner).value?.fields["answer"] == "found")

        // hr.statements — opposing accounts at their passages; a material disagreement names its allegation; the witness note restricted.
        var cmp = ["point": "Whether insults were used", "speakerA": "Ms Shah", "speakerB": "Mr Kerr", "difference": "material",
                   "nextAction": "Put W1's note to Mr Kerr"]
        let accounts = [try await f.cite("useless in front", .accountA, in: c.id), try await f.cite("did not insult", .accountB, in: c.id)]
        #expect(await store.saveJobRecord("hr.statements", fields: cmp, citing: accounts, in: c.id, as: f.worker).unavailable?.intended == "allegation:hr.materialNeedsAllegation")
        cmp["allegation"] = first.id.uuidString
        let statement = try #require(await store.saveJobRecord("hr.statements", fields: cmp, citing: accounts, in: c.id, as: f.worker).value)
        let note = try #require(await store.saveJobRecord("hr.statements", fields: ["point": "W1's account", "speakerA": "W1", "speakerB": "Mr Kerr",
                                                                                   "difference": "vantagePoint", "nextAction": "Keep confidential"],
                                                          citing: [try await f.cite("Witness W1", .accountA, in: c.id)], restricted: true, in: c.id, as: f.worker).value)
        #expect(await store.jobRecords("hr.statements", in: c.id, as: f.viewer).value?.map(\.id) == [statement.id], "a viewer does not see the restricted note")
        #expect(await store.jobRecord(note.id, as: f.viewer).unavailable?.reason == .notPermitted)
        #expect(await store.jobRecords("hr.statements", in: c.id, as: f.reviewer).value?.count == 2)

        // Decisions — each by the reviewer, recorded with who and when.
        for r in [first, second, statement, note] { #expect(await store.decideJobRecord(r.id, accept: true, note: "Reviewed", as: f.reviewer).value?.status == .accepted) }

        // hr.findings-memo — an allegation without an outcome cannot be decided in it; the restricted note cannot go out.
        let memoFields = ["recipient": "Head of People", "allegations": [first.id, second.id].map(\.uuidString).joined(separator: ","),
                          "standard": "balanceOfProbabilities", "respondentAccount": "Mr Kerr accepts raising his voice once about safety and denies insults.",
                          "uncertainty": "The overtime allegation has not yet been put to Mr Kerr."]
        let wide = try #require(await store.saveJobRecord("hr.findings-memo", fields: memoFields, in: c.id, as: f.worker).value)
        _ = await store.decideJobRecord(wide.id, accept: true, note: "OK", as: f.reviewer)
        let wideDraft = CaseReportDraft(recipient: "Head of People", language: "en", template: "hr.findings-memo", findingIDs: [], jobRecordIDs: [wide.id])
        #expect(try #require(await store.previewReport(wideDraft, in: c.id, as: f.owner).value).problems.contains(.professional("hr.allegationUndecided")))
        var narrow = memoFields; narrow["allegations"] = first.id.uuidString
        let memo = try #require(await store.saveJobRecord("hr.findings-memo", fields: narrow, revising: wide.id, in: c.id, as: f.worker).value)
        _ = await store.decideJobRecord(memo.id, accept: true, note: "Approved for issue", as: f.reviewer)
        let leaky = CaseReportDraft(recipient: "Head of People", language: "en", template: "hr.findings-memo", findingIDs: [], jobRecordIDs: [memo.id, note.id])
        #expect(try #require(await store.previewReport(leaky, in: c.id, as: f.owner).value).problems.contains(.restrictedRecord(note.id)))
        let draft = CaseReportDraft(recipient: "Head of People", language: "en", template: "hr.findings-memo", findingIDs: [], jobRecordIDs: [memo.id])
        let (issue, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed)
        #expect(text.contains(PilotFixture.flat("Outcome: Substantiated")) && text.contains(PilotFixture.flat("Standard of proof: Balance of probabilities")))
        #expect(text.contains(PilotFixture.flat("Not decided in this memo: Exclusion from overtime")), "the unresolved allegation kept apart")
        #expect(text.contains(PilotFixture.flat("Revision 1 written by Joe")) && text.contains(PilotFixture.flat("Accepted by Ravi on")), "who made each decision")
        #expect(text.contains(PilotFixture.flat("Period from: 2026-03-04")))
        #expect(!text.contains("WitnessW1") && !text.contains("identitywithheld"), "nothing from the restricted note or register")
        #expect(issue.receipt?.findings.contains(CaseReportFindingRef(id: memo.id, revision: 2)) == true)

        // An amended source marks the comparison that cites it; both versions kept.
        _ = try await f.amend(resp, ["I raised my voice once about safety.", "I may have said useless once."], reason: "Mr Kerr corrected his notes")
        #expect(await store.jobRecord(statement.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(first.id, as: f.owner).value?.status == .accepted, "records that do not cite it are untouched")

        // Relaunch: the same role, scope, assignment and records.
        store = await f.relaunch()
        #expect(await store.openCase(c.id, as: f.worker).value?.role == .investigator)
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields["impartialReviewer"] == "Ravi")

        // hr.closure — authorised by a member; the undecided allegation and the comparison to look at again stay listed; reopen kept.
        let closing = ["authorisedBy": "Asha", "permittedCommunications": "Outcome letter to both parties only", "reopenCriteria": "New evidence on overtime",
                       "retention": "Restricted HR file"]
        #expect(await store.closeWithJobRecord("hr.closure", fields: closing, reason: "Decided", recipient: "Head of People", reopenConditions: "Appeal",
                                               in: c.id, as: f.worker).unavailable?.reason == .notPermitted)
        let closed = try #require(await store.closeWithJobRecord("hr.closure", fields: closing, reason: "First allegation decided", recipient: "Head of People",
                                                                 reopenConditions: "Appeal or new evidence", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("hr.allegations: Exclusion from overtime") })
        #expect(closed.unresolved.contains { $0.hasPrefix("hr.statements: Whether insults were used — needs review") })
        #expect(await store.reopenCase(c.id, reason: "Appeal received", as: f.owner).value != nil)
        #expect(await store.stageHistory(of: c.id, as: f.owner).value?.map(\.closed) == [true, false])
    }
}
