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

#if !(os(iOS) && KALS_APP_TESTS)   // the Field app's case store: run by the Field app's own tests, not in the app's iOS test bundle
import Foundation
import PDFKit
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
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
        let preview = try #require(await store.previewReport(draft, in: caseID, as: owner).value)
        #expect(preview.problems.isEmpty, "before issue: \(preview.problems)")
        let attempt = await store.issueReport(draft, in: caseID, as: owner)
        let issue = try #require(attempt.value, "issue: \(String(describing: attempt.unavailable))")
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
        // 65 pilot jobs: inv 6, law 7, hr 7, fa 7, siu 7, jrn 8, res 8, gen 8, ind 7 (§8 table), each with the Mac's rule.
        let counts = Dictionary(grouping: CaseJobCatalog.pilot, by: { String($0.id.split(separator: ".")[0]) }).mapValues(\.count)
        #expect(counts == ["inv": 6, "law": 7, "hr": 7, "fa": 7, "siu": 7, "jrn": 8, "res": 8, "gen": 8, "ind": 7])
        #expect(Set(CaseJobCatalog.pilot.map(\.id)).count == 65)
        for p in WorkPersona.allCases where p != .contentCreator {
            #expect(CaseJobCatalog.pilot(forPersona: p.rawValue).first?.id == CaseTemplateSuggestion.suggested(forPersona: p.rawValue), "\(p): the suggested template is the first pilot job")
            #expect(CaseJobCatalog.pilot(forPersona: p.rawValue).map(\.pilotOrder) == Array(1...CaseJobCatalog.pilot(forPersona: p.rawValue).count))
        }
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

    @Test("S7 with job records: a professional record, its revisions, decision and citation travel to another device once; revisions made differently on two devices while apart are both kept as a conflict")
    func jobRecordsTravel() async throws {
        let f = try await PilotFixture.make("jobsync"); defer { f.cleanUp() }
        let padRoot = try CaseStoreFixture.root("jobsync-pad"); defer { try? FileManager.default.removeItem(at: padRoot) }
        let pad = CaseStore(root: padRoot, keyring: MemoryCaseKeyring())
        #expect(await pad.open() == .ready)
        let c = try await f.openCase("Mehta v. Orion", .lawyer, country: "IN", assignment: "lawyer.litigation", jurisdiction: "IN-MH", recipients: ["Client"])
        _ = try await f.source("Email", ["Please call me about the shipment."], in: c.id)
        let entry = ["document": "Email of 2 March", "classification": "none", "disposition": "produced", "description": "Shipment email"]
        let r = try #require(await f.store.saveJobRecord("law.privilege", fields: entry, citing: [try await f.cite("shipment", in: c.id)], in: c.id, as: f.owner).value)
        _ = await f.store.decideJobRecord(r.id, accept: true, note: "Counsel", as: f.reviewer)
        let first = try await ContinuityFixture.deliver(f.store, c.id, to: pad, f.dir)
        #expect(first.refusal == nil && first.applied > 0)
        let there = try #require(await pad.jobRecord(r.id, as: f.owner).value)
        #expect(there.fields == entry && there.status == .accepted && there.citations.count == 1)
        let again = try await ContinuityFixture.deliver(f.store, c.id, to: pad, f.dir)
        #expect(again.refusal == nil)
        #expect(await pad.jobRecords("law.privilege", in: c.id, as: f.owner).value?.count == 1, "a second delivery adds no duplicate record")
        let padDecisions = await pad.jobRecord(r.id, as: f.owner).value?.decisions.count
        let padRevisions = await pad.jobRecordRevisionCount(r.id, as: f.owner).value
        #expect(padDecisions == 1 && padRevisions == 1)
        // Revision 2 written differently on each device while apart.
        var a = entry; a["description"] = "Shipment email (phone)"
        var b = entry; b["description"] = "Shipment email (iPad)"
        #expect(await f.store.saveJobRecord("law.privilege", fields: a, citing: [try await f.cite("shipment", in: c.id)], revising: r.id, in: c.id, as: f.owner).value?.revision == 2)
        let padHit = try #require(await pad.findPassages("shipment", in: c.id, as: f.owner).value?.hits.first)
        #expect(await pad.saveJobRecord("law.privilege", fields: b, citing: [CaseCitationInput(passageID: padHit.id, stance: .supports)], revising: r.id, in: c.id, as: f.owner).value?.revision == 2)
        let back = try await ContinuityFixture.deliver(pad, c.id, to: f.store, f.dir)
        #expect(back.conflicts >= 1, "the competing revision is kept and shown, never applied silently")
        #expect(await f.store.jobRecord(r.id, as: f.owner).value?.fields["description"] == "Shipment email (phone)")
    }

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

    @Test("Forensic accountant (7 jobs): open engagement → indexed workpapers → search → tracing schedule → exceptions and requests → engagement report → close; scenario: a September debit reconciled with a partial October credit — both as-of balances, the linked bank rows, the currency and the unresolved difference; currency precision; a duplicate invoice is not a duplicate payment")
    func forensicPilot() async throws {
        let f = try await PilotFixture.make("fa"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Orion supplier payments", .forensicAccountant, country: "DE", assignment: "forensicAccountant.investigativeAccounting",
                                     jurisdiction: nil, recipients: ["Audit committee"])

        // fa.engagement — the period runs forwards; a viewer cannot open it.
        var eng = ["question": "Was the September outflow to the supplier recovered?", "entities": "Orion GmbH; Supplier Kappa Ltd",
                   "periodFrom": "2026-10-31", "periodTo": "2026-09-01", "permittedRecords": "Bank statements Sep–Oct 2026, ledger",
                   "intendedUsers": "Audit committee", "assumptions": "Bank statements are complete unless a page is missing."]
        #expect(await store.saveJobRecord("fa.engagement", fields: eng, in: c.id, as: f.owner).unavailable?.intended == "periodTo:hr.periodOrder")
        eng["periodFrom"] = "2026-09-01"; eng["periodTo"] = "2026-10-31"
        #expect(await store.saveJobRecord("fa.engagement", fields: eng, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let engagement = try #require(await store.saveJobRecord("fa.engagement", fields: eng, in: c.id, as: f.owner).value)

        // fa.workpapers
        let bank = try await f.source("Bank statement Operating 0042, Sep–Oct 2026", [
            "2026-09-14 Transfer to Kappa Ltd INV-77 -600,000.00 EUR", "2026-10-02 Credit from Kappa Ltd 500,000.00 EUR",
            "2026-10-05 Payment to Hikari KK -250,000 JPY"], in: c.id)
        let wp = try #require(await store.saveJobRecord("fa.workpapers", fields: ["index": "WP-1", "item": bank.id.uuidString, "kind": "statement",
                                                                                  "periodCovered": "Sep–Oct 2026", "preparedBy": "Joe"], in: c.id, as: f.worker).value)
        #expect(await store.saveJobRecord("fa.workpapers", fields: ["index": "WP-2", "item": UUID().uuidString, "kind": "ledger", "preparedBy": "Joe"],
                                          in: c.id, as: f.worker).unavailable?.intended == "item:notInCase")

        // fa.ask — a scoped no-result for the missing remittance advice.
        let none = try #require(await store.findPassages("remittance", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("fa.ask", question: "Is there a remittance advice for the credit?", result: none,
                                            unanswered: "Purpose of the October credit", in: c.id, as: f.owner).value?.fields["answer"] == "confirmedNone")

        // fa.tracing-schedule — the debit, then the partial credit under the Mac's reversal rule.
        let r1 = try #require(await store.saveJobRecord("fa.tracing-schedule", fields: [
            "rowID": "R1", "day": "2026-09-14", "account": "Operating 0042", "direction": "debit", "amount": "600000.00 EUR",
            "reference": "TRF 0914-77", "openingBalance": "1000000.00 EUR", "purpose": "Payment of INV-77"],
            citing: [try await f.cite("Transfer to Kappa", in: c.id)], in: c.id, as: f.worker).value)
        var credit = ["rowID": "R2", "day": "2026-10-02", "account": "Operating 0042", "direction": "credit", "amount": "500000.00 USD",
                      "reference": "CR 1002-KAP", "reversalOf": r1.id.uuidString]
        let bankRow2 = [try await f.cite("Credit from Kappa", in: c.id)]
        #expect(await store.saveJobRecord("fa.tracing-schedule", fields: credit, citing: bankRow2, in: c.id, as: f.worker).unavailable?.intended == "reversalOf:fa.reversal.crossCurrency")
        credit["amount"] = "700000.00 EUR"
        #expect(await store.saveJobRecord("fa.tracing-schedule", fields: credit, citing: bankRow2, in: c.id, as: f.worker).unavailable?.intended == "reversalOf:fa.reversal.exceedsOutstanding")
        credit["amount"] = "500000.00 EUR"; credit["direction"] = "debit"
        #expect(await store.saveJobRecord("fa.tracing-schedule", fields: credit, citing: bankRow2, in: c.id, as: f.worker).unavailable?.intended == "reversalOf:fa.reversal.sameDirection")
        credit["direction"] = "credit"
        // The shared settlement rule (schedule reading): a return lands on the account it left.
        credit["account"] = "Kappa Ltd 7781"
        #expect(await store.saveJobRecord("fa.tracing-schedule", fields: credit, citing: bankRow2, in: c.id, as: f.worker).unavailable?.intended == "reversalOf:fa.reversal.otherAccount")
        credit["account"] = "Operating 0042"
        #expect(await store.saveJobRecord("fa.tracing-schedule", fields: credit, in: c.id, as: f.worker).unavailable?.intended == "passages:required", "a row rests on its bank row")
        let r2 = try #require(await store.saveJobRecord("fa.tracing-schedule", fields: credit, citing: bankRow2, in: c.id, as: f.worker).value)
        let r3 = try #require(await store.saveJobRecord("fa.tracing-schedule", fields: [
            "rowID": "R3", "day": "2026-10-05", "account": "Hikari settlement", "direction": "debit", "amount": "250000 JPY", "reference": "JP-1005",
            "openingBalance": "1000000 JPY", "purpose": "Supplier Hikari"], citing: [try await f.cite("Hikari", in: c.id)], in: c.id, as: f.worker).value)
        let n1 = await store.jobRecordNotes(r1.id, as: f.owner).value ?? []
        #expect(n1.contains("Balance on 2026-09-14 after this row: EUR 400,000.00"), "\(n1)")
        #expect(n1.contains("Unresolved difference after the rows that reverse it: EUR 100,000.00"))
        #expect(await store.jobRecordNotes(r2.id, as: f.owner).value?.contains("Balance on 2026-10-02 after this row: EUR 900,000.00") == true)
        #expect(await store.jobRecordNotes(r3.id, as: f.owner).value?.contains("Balance on 2026-10-05 after this row: JPY 750,000") == true, "JPY has no minor units")
        #expect(await store.jobRecord(r2.id, as: f.owner).value.map { CaseJobRules.isOpen($0.definition!, $0.fields) } == true, "the credit's purpose stays open")

        // fa.discrepancies — a duplicate invoice is recorded as such; a duplicate payment needs two unreversed debits.
        var ex = ["exception": "duplicatePayment", "description": "INV-77 received twice", "rows": r1.id.uuidString]
        #expect(await store.saveJobRecord("fa.discrepancies", fields: ex, in: c.id, as: f.worker).unavailable?.intended == "rows:fa.duplicatePaymentNeedsTwoDebits")
        ex["exception"] = "duplicateInvoice"; ex["request"] = "Remittance advice for the 2 October credit"; ex["requestedFrom"] = "Kappa Ltd"; ex["dueDay"] = "2026-11-15"
        let exception = try #require(await store.saveJobRecord("fa.discrepancies", fields: ex, in: c.id, as: f.worker).value)

        // fa.expert-report — gross flow, estimated loss and recoveries kept apart in one currency.
        var rep = ["recipient": "Audit committee", "schedules": [r1, r2].map(\.id.uuidString).joined(separator: ","), "exceptions": exception.id.uuidString,
                   "grossFlow": "600000.00 EUR", "estimatedLoss": "100000.00 USD",
                   "limitations": "The purpose of the 2 October credit is not established; no remittance advice was found."]
        #expect(await store.saveJobRecord("fa.expert-report", fields: rep, in: c.id, as: f.worker).unavailable?.intended == "estimatedLoss:fa.currencyMismatch")
        rep["estimatedLoss"] = "100000.00 EUR"
        let report = try #require(await store.saveJobRecord("fa.expert-report", fields: rep, in: c.id, as: f.worker).value)
        let draft = CaseReportDraft(recipient: "Audit committee", language: "en", template: "fa.expert-report", findingIDs: [], jobRecordIDs: [report.id])
        #expect(try #require(await store.previewReport(draft, in: c.id, as: f.owner).value).problems.contains(.recordNotAccepted(r1.id)), "the schedule rows go out reviewed")
        for r in [r1, r2, exception, report] { _ = await store.decideJobRecord(r.id, accept: true, note: "Reviewed", as: f.reviewer) }
        let (issue, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed)
        for line in ["Gross flow: EUR 600,000.00", "Estimated loss: EUR 100,000.00", "Amount: EUR 500,000.00", "Reverses row: R1",
                     "Balance on 2026-09-14 after this row: EUR 400,000.00", "Balance on 2026-10-02 after this row: EUR 900,000.00",
                     "Unresolved difference after the rows that reverse it: EUR 100,000.00", "Exception: Duplicate invoice", "Date: 2026-10-02"] {
            #expect(text.contains(PilotFixture.flat(line)), "\(line)")
        }
        #expect(!text.contains(PilotFixture.flat("Actual recoveries")), "no recovery is claimed")
        #expect(text.contains(PilotFixture.flat("“2026-10-02 Credit from Kappa Ltd 500,000.00 EUR”")), "the linked bank row is quoted with its reference")
        #expect(issue.receipt?.references.isEmpty == false)

        // An amended statement: the rows citing it are marked; both versions kept.
        _ = try await f.amend(bank, ["2026-09-14 Transfer to Kappa Ltd INV-77 -600,000.00 EUR", "2026-10-02 Credit from Kappa Ltd 500,000.00 EUR (refund of INV-77 overpayment)",
                                     "2026-10-05 Payment to Hikari KK -250,000 JPY"], reason: "Bank's annotated statement")
        #expect(await store.jobRecord(r2.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(r2.id, revision: 1, as: f.owner).value?.citations.first?.quote == "2026-10-02 Credit from Kappa Ltd 500,000.00 EUR")

        store = await f.relaunch()
        #expect(await store.jobRecord(engagement.id, as: f.owner).value?.fields == engagement.fields)
        #expect(await store.jobRecord(wp.id, as: f.owner).value?.fields["index"] == "WP-1")

        // fa.closure
        let closing = ["signedOffBy": "Ravi", "handedOver": "Report v1 and WP-1 to the audit committee", "outstandingDocuments": "Remittance advice",
                       "reopenTrigger": "The remittance advice arrives"]
        #expect(await store.closeWithJobRecord("fa.closure", fields: closing, reason: "Reported", recipient: "Audit committee", reopenConditions: "New documents",
                                               in: c.id, as: f.reviewer).unavailable?.reason == .notPermitted)
        let closed = try #require(await store.closeWithJobRecord("fa.closure", fields: closing, reason: "Reported", recipient: "Audit committee",
                                                                 reopenConditions: "New documents", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("fa.discrepancies: INV-77 received twice") }, "the open request stays listed")
        #expect(await store.reopenCase(c.id, reason: "Remittance advice arrived", as: f.owner).value != nil)
        #expect(await store.stageHistory(of: c.id, as: f.owner).value?.count == 2)
    }

    @Test("Insurance SIU (7 jobs): record referral → evidence register → search → loss chronology → compare accounts → SIU report and disposition → close; scenario: a loss record captured, a supplied report kept apart from an authorised check, a similar-name identity kept tentative before referral")
    func siuPilot() async throws {
        let f = try await PilotFixture.make("siu"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Claim 88-2041 warehouse fire", .siu, country: "IN", assignment: "siu.investigation", jurisdiction: "IN-KA",
                                     recipients: ["Claims manager"])
        #expect(!CaseProcedureScopeRule.coverage(country: "IN", assignmentID: "siu.investigation", jurisdictions: c.setup.jurisdictions).isPilot,
                "the India pilot covers litigation only — an SIU case runs the general workflow")

        // siu.claim-intake
        var intake = ["referredBy": "Claims handler P. Rao", "policyNumber": "POL-7731", "allegedLoss": "Stock destroyed by fire",
                      "lossAmount": "450000 $", "referralReason": "Policy started 20 days before the loss", "authorisedScope": "Claim file, loss site photos, statements"]
        #expect(await store.saveJobRecord("siu.claim-intake", fields: intake, in: c.id, as: f.owner).unavailable?.intended == "claimNumber:required")
        intake["claimNumber"] = "88-2041"
        #expect(await store.saveJobRecord("siu.claim-intake", fields: intake, in: c.id, as: f.owner).unavailable?.intended == "lossAmount:money", "a bare dollar is not a currency")
        intake["lossAmount"] = "450000.00 INR"
        #expect(await store.saveJobRecord("siu.claim-intake", fields: intake, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let opened = try #require(await store.saveJobRecord("siu.claim-intake", fields: intake, in: c.id, as: f.owner).value)

        // siu.custody — the loss record as received.
        let lossReport = try await f.source("Loss report (claimant)", ["Fire started around midnight on the night of 3rd.", "All stock lost; value INR 4,50,000."], in: c.id)
        let brigade = try await f.source("Fire brigade log", ["2026-11-03 23:40 call received, warehouse 12, Peenya."], in: c.id)
        let matchReport = try await f.source("Match report supplied by the claims handler", ["Possible match: Rahul Mehra, prior claim 2023 theft."], in: c.id)
        let custody = try #require(await store.saveJobRecord("siu.custody", fields: ["item": lossReport.id.uuidString, "source": "Claimant by email",
                                                                                     "receivedDay": "2026-11-06", "receiptDetails": "Email 6 Nov 2026 10:12 IST"],
                                                             in: c.id, as: f.worker).value)

        // siu.ask
        let found = try #require(await store.findPassages("midnight", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("siu.ask", question: "When did the claimant first say the fire started?", result: found, in: c.id, as: f.owner).value != nil)

        // siu.loss-chronology — the date as written, its certainty and zone; the independent record marked so.
        var claimantTime = ["event": "Fire starts (claimant's account)", "dateAsWritten": "around midnight on the night of 3rd", "timeZone": "Asia/Kolkata",
                            "certainty": "exact", "independent": "no"]
        #expect(await store.saveJobRecord("siu.loss-chronology", fields: claimantTime, citing: [try await f.cite("around midnight", in: c.id)],
                                          in: c.id, as: f.worker).unavailable?.intended == "day:siu.exactNeedsDay")
        claimantTime["certainty"] = "approximate"
        let e1 = try #require(await store.saveJobRecord("siu.loss-chronology", fields: claimantTime, citing: [try await f.cite("around midnight", in: c.id)],
                                                        in: c.id, as: f.worker).value)
        let e2 = try #require(await store.saveJobRecord("siu.loss-chronology", fields: ["event": "Call to the fire brigade", "dateAsWritten": "2026-11-03 23:40",
                                                                                         "day": "2026-11-03", "time": "23:40", "timeZone": "Asia/Kolkata",
                                                                                         "certainty": "exact", "independent": "yes"],
                                                        citing: [try await f.cite("call received", in: c.id)], in: c.id, as: f.worker).value)

        // siu.statements
        let stmt = try #require(await store.saveJobRecord("siu.statements", fields: ["point": "Time the fire started", "speakerA": "Claimant",
                                                                                     "speakerB": "Fire brigade log", "difference": "innocentInconsistency",
                                                                                     "nextAction": "Ask the claimant when he left the site"],
                                                          citing: [try await f.cite("around midnight", .accountA, in: c.id), try await f.cite("call received", .accountB, in: c.id)],
                                                          in: c.id, as: f.worker).value)

        // Similar names: two people, no decision → the identity stays tentative.
        let claimant = try #require(await store.addPerson("Rahul Mehra", description: "Claimant", to: c.id, as: f.owner).value)
        let prior = try #require(await store.addPerson("Rahul Mehra", description: "Named in the supplied match report (2023 theft claim)", to: c.id, as: f.owner).value)

        // siu.referral-report — an authorised check needs its authority; a confirmed identity needs a reviewer's decision.
        var ref = ["recipient": "Claims manager", "searchKind": "authorizedExternalSearch", "searchSource": "Industry claims database",
                   "searchResult": "Possible prior claim under a similar name", "establishedFacts": "Fire call logged 23:40 on 3 Nov; stock list supplied.",
                   "unresolvedIndicators": "Policy inception 20 days before the loss.", "alternativeExplanations": "New warehouse lease required cover at once.",
                   "identityStatus": "confirmed", "identityBasis": "Same name", "disposition": "referDOI",
                   "chronology": [e1, e2].map(\.id.uuidString).joined(separator: ",")]
        #expect(await store.saveJobRecord("siu.referral-report", fields: ref, in: c.id, as: f.worker).unavailable?.intended == "authority:siu.authorityRequired")
        ref["searchKind"] = "suppliedExternalReport"; ref["searchSource"] = "Claims handler P. Rao (match report supplied, not searched here)"
        #expect(await store.saveJobRecord("siu.referral-report", fields: ref, in: c.id, as: f.worker).unavailable?.intended == "identityStatus:siu.identityNotDecided")
        ref["identityStatus"] = "tentative"; ref["identityBasis"] = nil
        let referral = try #require(await store.saveJobRecord("siu.referral-report", fields: ref, citing: [try await f.cite("Possible match", .context, in: c.id)],
                                                              in: c.id, as: f.worker).value)
        for r in [e1, e2, referral] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked", as: f.reviewer) }
        let draft = CaseReportDraft(recipient: "Claims manager", language: "en", template: "siu.referral-report", findingIDs: [], jobRecordIDs: [referral.id])
        let (_, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed)
        for line in ["Kind of search: Supplied external match report (not searched here)", "Identity: Tentative — similar name, not confirmed",
                     "Disposition: Referred to the insurance regulator", "Date as written in the source: around midnight on the night of 3rd",
                     "Certainty: Approximate", "From an independent record: Yes", "Time zone: Asia/Kolkata", "Alternative explanations:"] {
            #expect(text.contains(PilotFixture.flat(line)), "\(line)")
        }
        // A reviewer later decides the two are the same person: only then may a record say "confirmed".
        #expect(await store.decideIdentity(claimant, prior, same: true, basis: "Same date of birth and address on both claims", in: c.id, as: f.reviewer).value != nil)
        ref["identityStatus"] = "confirmed"; ref["identityBasis"] = "Reviewer's identity decision: same date of birth and address"
        #expect(await store.saveJobRecord("siu.referral-report", fields: ref, revising: referral.id, in: c.id, as: f.worker).value?.revision == 2)
        #expect(await store.jobRecord(referral.id, revision: 1, as: f.owner).value?.fields["identityStatus"] == "tentative", "the issued revision stays as it was")

        // Amended source → the statement comparison is looked at again.
        _ = try await f.amend(brigade, ["2026-11-03 23:55 call received, warehouse 12, Peenya (corrected)."], reason: "Brigade corrected its log")
        #expect(await store.jobRecord(stmt.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(custody.id, as: f.owner).value?.status == .draft)

        store = await f.relaunch()
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields["lossAmount"] == "450000.00 INR")

        let closing = ["disposition": "referDOI", "authorisedBy": "Asha", "outstandingIssues": "Claimant's account of leaving the site",
                       "retention": "SIU file kept with the claim", "reopenTrigger": "Regulator asks for more"]
        #expect(await store.closeWithJobRecord("siu.closure", fields: ["disposition": "referNowhere"], reason: "Referred", recipient: "Claims manager",
                                               reopenConditions: "", in: c.id, as: f.owner).unavailable?.reason == .incomplete)
        let closed = try #require(await store.closeWithJobRecord("siu.closure", fields: closing, reason: "Referred to the regulator", recipient: "Claims manager",
                                                                 reopenConditions: "Regulator asks for more", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("siu.statements: Time the fire started — needs review") })
        #expect(await store.reopenCase(c.id, reason: "Regulator request", as: f.owner).value != nil)
        #expect(await store.stageHistory(of: c.id, as: f.owner).value?.map(\.closed) == [true, false])
    }

    @Test("Journalist (8 jobs): pitch → claims to check → source documents → search → quotes and attribution → verify copy → request for comment → file copy for editing; scenario: an interview excerpt linked to a claim, a reply added, the affected paragraph flagged, the shared draft free of protected source details")
    func journalistPilot() async throws {
        let f = try await PilotFixture.make("jrn"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Harbour authority contracts", .journalist, country: "GB", assignment: "journalist.investigativeReporting",
                                     jurisdiction: "GB-ENG", recipients: ["Night editor"])
        #expect(!CaseProcedureScopeRule.coverage(country: "GB", assignmentID: c.setup.assignmentID, jurisdictions: c.setup.jurisdictions).isPilot,
                "the England and Wales pilot is for investigations; a journalist's case stays general")
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)

        // jrn.story-intake — the editor is a member of the case.
        var pitch = ["question": "Did the harbour authority award contracts to a director's firm?", "reportingScope": "Contracts 2024–2026; no private lives",
                     "editor": "Someone else", "affected": "The director; the contractor's staff"]
        #expect(await store.saveJobRecord("jrn.story-intake", fields: pitch, in: c.id, as: f.owner, at: t0).unavailable?.intended == "editor:member")
        pitch["editor"] = "Ravi"
        let opened = try #require(await store.saveJobRecord("jrn.story-intake", fields: pitch, in: c.id, as: f.owner, at: t0).value)

        // jrn.source-vault — the interview recording; the source's identity is protected.
        let interview = try await f.source("Interview recording transcript — source A", [
            "00:01 I saw the director sign the contract himself.", "00:45 The tender was never advertised."], in: c.id)
        var vault = ["item": interview.id.uuidString, "identity": "Meera Iyer", "permission": "confidential", "publicAttribution": "Meera Iyer, a former finance officer",
                     "attributionAgreement": "Not to be named; may be described as a former finance officer."]
        #expect(await store.saveJobRecord("jrn.source-vault", fields: vault, in: c.id, as: f.worker, at: t0).unavailable?.intended == "publicAttribution:jrn.attributionNamesSource")
        vault["publicAttribution"] = "a former finance officer"
        let src = try #require(await store.saveJobRecord("jrn.source-vault", fields: vault, in: c.id, as: f.worker, at: t0).value)
        #expect(await store.jobRecord(src.id, as: f.viewer).value?.fields["identity"] == nil, "a viewer never sees the protected identity")
        #expect(await store.jobRecord(src.id, as: f.reviewer).value?.fields["identity"] == "Meera Iyer")

        // jrn.claim-board — not verified must be framed as alleged.
        var claim = ["claim": "The director signed the contract himself.", "verification": "partiallyVerified", "owner": "Joe", "framedAsAlleged": "no",
                     "adverseTo": "The director"]
        #expect(await store.saveJobRecord("jrn.claim-board", fields: claim, in: c.id, as: f.worker, at: t0).unavailable?.intended == "framedAsAlleged:jrn.mustBeAlleged")
        claim["framedAsAlleged"] = "yes"
        let k1 = try #require(await store.saveJobRecord("jrn.claim-board", fields: claim, citing: [try await f.cite("sign the contract", in: c.id)],
                                                        in: c.id, as: f.worker, at: t0).value)

        // jrn.ask
        let found = try #require(await store.findPassages("advertised", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("jrn.ask", question: "Was the tender advertised?", result: found, in: c.id, as: f.owner).value?.fields["answer"] == "found")

        // jrn.quote-book — the interview excerpt at its place, linked to the claim, with the agreed attribution.
        let quote = try #require(await store.saveJobRecord("jrn.quote-book", fields: [
            "quote": "I saw the director sign the contract himself.", "attribution": "a former finance officer", "context": "Asked who signed",
            "source": src.id.uuidString, "claims": k1.id.uuidString, "translated": "no", "checkedAgainstRecording": "yes"],
            citing: [try await f.cite("sign the contract", in: c.id)], in: c.id, as: f.worker, at: t0).value)
        #expect(quote.citations.first?.evidenceID == interview.id)

        // jrn.fact-verification — paragraph 3 rests on the claim and the quote.
        let para = try #require(await store.saveJobRecord("jrn.fact-verification", fields: [
            "paragraph": "¶3", "sentence": "The director is alleged to have signed the contract himself, a former finance officer said.",
            "verification": "partiallyVerified", "framedAsAlleged": "yes", "claims": k1.id.uuidString, "quotes": quote.id.uuidString],
            in: c.id, as: f.worker, at: t0).value)

        // jrn.right-of-reply — the reply arrives; the paragraph is flagged.
        var reply = ["party": "The director (via press office)", "allegationsPut": "That he signed the contract himself.", "claims": k1.id.uuidString,
                     "sentDay": "2026-09-20", "replyBy": "2026-09-23", "contactAttempts": "Email 20 Sep; phone 21 Sep", "outcome": "replied"]
        #expect(await store.saveJobRecord("jrn.right-of-reply", fields: reply, in: c.id, as: f.worker, at: t0).unavailable?.intended == "reply:required")
        reply["reply"] = "The director signed only as a witness; the chief executive approved the contract."; reply["replyDay"] = "2026-09-22"
        let rr = try #require(await store.saveJobRecord("jrn.right-of-reply", fields: reply, in: c.id, as: f.worker, at: t0.addingTimeInterval(3600)).value)
        #expect(await store.jobRecordNotes(para.id, as: f.owner).value == ["Affected by a reply received since: The director (via press office)"])
        #expect(await store.decideJobRecord(para.id, accept: true, note: "", as: f.reviewer).unavailable?.intended == "jrn.replyAffects")
        let para2 = try #require(await store.saveJobRecord("jrn.fact-verification", fields: [
            "paragraph": "¶3", "sentence": "The director is alleged to have signed the contract himself, a former finance officer said. He says he signed only as a witness.",
            "verification": "disputed", "framedAsAlleged": "yes", "claims": k1.id.uuidString, "quotes": quote.id.uuidString],
            revising: para.id, in: c.id, as: f.worker, at: t0.addingTimeInterval(7200)).value)
        #expect(await store.jobRecordNotes(para.id, as: f.owner).value == [])
        for r in [para2, rr, quote, k1] { #expect(await store.decideJobRecord(r.id, accept: true, note: "Checked", as: f.reviewer).value?.status == .accepted) }

        // jrn.publication-package — the protected identity is withheld from the shared copy even where the draft names her.
        let pkg = try #require(await store.saveJobRecord("jrn.publication-package", fields: [
            "recipient": "Night editor", "draft": "Harbour contracts: the director is alleged to have signed (source: Meera Iyer). He says he signed only as a witness.",
            "attributionNotes": "Source A: a former finance officer (confidential).", "paragraphs": para2.id.uuidString, "replies": rr.id.uuidString,
            "exhibits": interview.id.uuidString], in: c.id, as: f.worker, at: t0.addingTimeInterval(7300)).value)
        _ = await store.decideJobRecord(pkg.id, accept: true, note: "For the night editor", as: f.reviewer)
        let draft = CaseReportDraft(recipient: "Night editor", language: "en", template: "jrn.publication-package", findingIDs: [], jobRecordIDs: [pkg.id])
        let preview = try #require(await store.previewReport(draft, in: c.id, as: f.owner).value)
        #expect(preview.withheld.contains { $0.term == "Meera Iyer" }, "the preview shows the protected name before anything is made")
        let (_, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed && check.withheldAbsent)
        #expect(!text.contains("MeeraIyer") && !text.lowercased().contains("meera"), "no protected source detail in the shared copy")
        for line in ["Verification: Disputed", "Their reply, verbatim: The director signed only as a witness", "Party asked for comment: The director (via press office)",
                     "Paragraph: ¶3", "Framed as alleged in copy: Yes"] {
            #expect(text.contains(PilotFixture.flat(line)), "\(line)")
        }

        // Amended source → the claim and quote citing it are looked at again.
        _ = try await f.amend(interview, ["00:01 I saw the director sign the contract.", "00:45 The tender was never advertised."], reason: "Corrected transcript")
        #expect(await store.jobRecord(quote.id, as: f.owner).value?.status == .needsReview)

        store = await f.relaunch()
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields["editor"] == "Ravi")
        #expect(await store.jobRecords("jrn.claim-board", in: c.id, as: f.viewer).value?.first?.fields["verification"] == "partiallyVerified")
        #expect(await store.saveJobRecord("jrn.claim-board", fields: claim, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        #expect(await store.closeCase(c.id, reason: "Published", recipient: "Night editor", reopenConditions: "A correction", as: f.owner).value?.unresolved
                    .contains { $0.hasPrefix("jrn.claim-board: The director signed the contract himself.") } == true, "an unverified claim stays listed")
    }

    @Test("Researcher / historian (8 jobs): question and plan → source catalogue → archival references → transcriptions → search → compare interpretations → bibliography and citation check → archive the project; scenario: a folio captured with repository and shelf mark, readings compared, interpretation kept apart from the transcription in a cited extract")
    func researcherPilot() async throws {
        let f = try await PilotFixture.make("res"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Calcutta port petitions, 1857", .researcher, country: "IN", assignment: "researcher.archival", jurisdiction: nil,
                                     recipients: ["Journal editor"])
        let plan = ["question": "Who drafted the 1857 port petition?", "unitOfAnalysis": "Petition drafts", "period": "c. 1855–1858", "route": "archival",
                    "searchStrategy": "Board of Revenue proceedings; port letters", "inclusionRules": "Drafts and fair copies only", "intendedOutput": "Article"]
        #expect(await store.saveJobRecord("res.protocol", fields: plan, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        var noRoute = plan; noRoute["route"] = "meta-analysis"
        #expect(await store.saveJobRecord("res.protocol", fields: noRoute, in: c.id, as: f.owner).unavailable?.intended == "route:choice")
        let opened = try #require(await store.saveJobRecord("res.protocol", fields: plan, in: c.id, as: f.owner).value)
        #expect(ResearchRoute(rawValue: opened.fields["route"] ?? "")?.obligations.contains("shelfMark") == true, "the archival route asks for shelf mark and folio")

        // The folio (its typed reading stands for the image here) and its catalogue and archival reference.
        let folio = try await f.source("Folio 12r — petition draft", ["Wee the undersign'd merchants of the port", "humbly pray that the duty be remitted"], in: c.id)
        let cat = try #require(await store.saveJobRecord("res.corpus-catalogue", fields: ["collection": "Board of Revenue, Customs", "repository": "West Bengal State Archives",
                                                                                         "kind": "archive", "accessLimits": "Reading room only; photography by permit",
                                                                                         "knownGaps": "1856 volume missing", "item": folio.id.uuidString], in: c.id, as: f.worker).value)
        var meta = ["item": folio.id.uuidString, "creator": "Unknown clerk", "repository": "West Bengal State Archives", "shelfMark": "BoR/Cus/1857/4",
                    "dateAsWritten": "the 3d day of March 1857", "language": "en (period spelling)", "provenance": "Board of Revenue transfer, 1902"]
        #expect(await store.saveJobRecord("res.metadata", fields: meta, in: c.id, as: f.worker).unavailable?.intended == "folio:required")
        meta["folio"] = "12r"
        let ref = try #require(await store.saveJobRecord("res.metadata", fields: meta, in: c.id, as: f.worker).value)

        // res.transcription — exactly as read; an intervention must name a passage that is in it.
        var tr = ["reference": ref.id.uuidString, "folio": "12r", "transcription": "Wee the undersign'd merchants of the port humbly pray that the duty be remitted",
                  "uncertainReading": "undersign'd / undersigned", "interventionKind": "sic", "interventionAsInSource": "We the undersigned",
                  "annotation": "Hand matches folio 9v."]
        let lineCite = [try await f.cite("undersign", in: c.id)]
        #expect(await store.saveJobRecord("res.transcription", fields: tr, citing: lineCite, in: c.id, as: f.worker).unavailable?.intended
                == "interventionAsInSource:res.interventionNotInTranscription", "the transcription is never altered to fit a reading")
        tr["interventionAsInSource"] = "Wee"; tr["interventionReading"] = "We"
        let t1 = try #require(await store.saveJobRecord("res.transcription", fields: tr, citing: lineCite, in: c.id, as: f.worker).value)

        // res.ask
        let none = try #require(await store.findPassages("signature of the collector", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("res.ask", question: "Is the collector's signature on the draft?", result: none, unanswered: "Check the fair copy",
                                            in: c.id, as: f.owner).value?.fields["answer"] == "confirmedNone")

        // res.interpretation — two readings against the same transcription; the conclusion is open.
        let interp = try #require(await store.saveJobRecord("res.interpretation", fields: [
            "question": "Drafted by the merchants or the clerk?", "interpretationA": "The merchants drafted it (first person plural).",
            "explainsPoorlyA": "The clerk's hand throughout.", "interpretationB": "The clerk drafted it for them.",
            "explainsPoorlyB": "The merchants' own corrections in 12v.", "transcriptions": t1.id.uuidString],
            citing: [try await f.cite("humbly pray", .accountA, in: c.id)], in: c.id, as: f.worker).value)

        // res.bibliography — the cited extract: references and the transcription, never the interpretation.
        var bib = ["recipient": "Journal editor", "entries": ref.id.uuidString, "quotations": t1.id.uuidString, "checkResult": "discrepanciesFound"]
        #expect(await store.saveJobRecord("res.bibliography", fields: bib, in: c.id, as: f.worker).unavailable?.intended == "discrepancies:required")
        bib["checkResult"] = "allMatch"; bib["entries"] = cat.id.uuidString
        #expect(await store.saveJobRecord("res.bibliography", fields: bib, in: c.id, as: f.worker).unavailable?.intended == "entries:notInCase", "only archival references")
        bib["entries"] = ref.id.uuidString
        let extract = try #require(await store.saveJobRecord("res.bibliography", fields: bib, in: c.id, as: f.worker).value)
        for r in [ref, t1, extract] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked against the folio", as: f.reviewer) }
        let draft = CaseReportDraft(recipient: "Journal editor", language: "en", template: "res.bibliography", findingIDs: [], jobRecordIDs: [extract.id])
        let (_, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed)
        for line in ["Shelf mark: BoR/Cus/1857/4", "Repository: West Bengal State Archives", "Folio or page: 12r", "Date as written in the source: the 3d day of March 1857",
                     "Transcription (exactly as the source reads): Wee the undersign'd merchants", "Editorial intervention: Error kept (sic)", "Editor's reading: We",
                     "Annotation: Hand matches folio 9v.", "Check result: Every quotation matches its source"] {
            #expect(text.contains(PilotFixture.flat(line)), "\(line)")
        }
        #expect(!text.contains(PilotFixture.flat("The clerk drafted it")) && !text.contains(PilotFixture.flat("First interpretation")), "interpretation kept out of the extract")

        // An amended folio reading → the transcription and interpretation citing it are looked at again.
        _ = try await f.amend(folio, ["Wee the undersigned merchants of the port", "humbly pray that the duty be remitted"], reason: "Better image of 12r")
        #expect(await store.jobRecord(t1.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(interp.id, as: f.owner).value?.status == .needsReview)

        store = await f.relaunch()
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields == opened.fields)
        let closing = ["corpusDescription": "Board of Revenue customs volumes 1855–1858", "permittedMaterials": "Transcriptions; no images (permit)",
                       "searchLog": "Search log kept in res.ask records", "issuedWork": "Extract v1 to the journal", "reopenTrigger": "The 1856 volume is found"]
        let closed = try #require(await store.closeWithJobRecord("res.matter-closure", fields: closing, reason: "Article submitted", recipient: "Journal editor",
                                                                 reopenConditions: "The 1856 volume is found", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("res.interpretation: Drafted by the merchants or the clerk?") })
        #expect(await store.reopenCase(c.id, reason: "1856 volume found", as: f.owner).value != nil)
        #expect(await store.stageHistory(of: c.id, as: f.owner).value?.map(\.closed) == [true, false])
    }

    @Test("Genealogist (8 jobs): question and plan → research log → source citations → search → same-name candidates → conflicting evidence → proof argument → complete the question; scenario: two namesakes kept distinct, a negative register search with its coverage, a later matching record revising the proof without overwriting it")
    func genealogistPilot() async throws {
        let f = try await PilotFixture.make("gen"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Parentage of John Hale (b. c. 1842)", .genealogist, country: "GB", assignment: "genealogist.relationship",
                                     jurisdiction: "GB-WLS", recipients: ["Client"])
        let plan = ["question": "Who were the parents of John Hale, born about 1842 in Monmouthshire?", "person": "John Hale", "relationship": "Parents",
                    "place": "Monmouthshire", "period": "1835–1850", "jurisdictionsToSearch": "Monmouthshire parishes; Newport registration district",
                    "recordTypes": "Baptisms, civil births, 1851 census"]
        #expect(await store.saveJobRecord("gen.research-plan", fields: plan, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let opened = try #require(await store.saveJobRecord("gen.research-plan", fields: plan, in: c.id, as: f.owner).value)

        // gen.research-log — the negative search counts only with its coverage.
        var neg = ["repository": "Gwent Archives", "collection": "St Woolos baptism register", "searchVariants": "Hale, Hail, Hayle", "outcome": "negative"]
        #expect(await store.saveJobRecord("gen.research-log", fields: neg, in: c.id, as: f.worker).unavailable?.intended == "coverage:gen.coverageRequired")
        neg["coverage"] = "1838–1846 complete; 1840 pages 3–4 damaged"
        let negative = try #require(await store.saveJobRecord("gen.research-log", fields: neg, in: c.id, as: f.worker).value)

        // gen.originals
        let census = try await f.source("1851 census, Newport, folio 14", ["John Hale, son, 9, scholar, born Mon. Newport", "Thomas Hale, head, 41, collier"], in: c.id)
        let census2 = try await f.source("1851 census, Abergavenny, folio 3", ["John Hale, lodger, 9, born Mon. Llanover"], in: c.id)
        let o1 = try #require(await store.saveJobRecord("gen.originals", fields: ["item": census.id.uuidString, "fullCitation": "1851 census, HO 107/2460, f. 14, p. 21, Newport",
                                                                                  "collectionContext": "HO 107", "page": "21", "entryNumber": "schedule 88"],
                                                        citing: [try await f.cite("son, 9", in: c.id)], in: c.id, as: f.worker).value)
        let o2 = try #require(await store.saveJobRecord("gen.originals", fields: ["item": census2.id.uuidString, "fullCitation": "1851 census, HO 107/2461, f. 3, p. 5, Abergavenny",
                                                                                  "collectionContext": "HO 107", "page": "5"],
                                                        citing: [try await f.cite("lodger, 9", in: c.id)], in: c.id, as: f.worker).value)

        // gen.ask
        let found = try #require(await store.findPassages("John Hale", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("gen.ask", question: "Where is a John Hale aged 9 in 1851?", result: found, in: c.id, as: f.owner).value?.citations.count == 2)

        // gen.same-person — two namesakes kept distinct, with reasons; a reviewer accepts the decision.
        let namesakes = try #require(await store.saveJobRecord("gen.same-person", fields: [
            "candidateA": "John Hale, son of Thomas, Newport", "candidateB": "John Hale, lodger, Abergavenny",
            "comparison": "Same age; different birthplaces (Newport / Llanover); one with a father, one a lodger.", "decision": "keptDistinct",
            "reasons": "Birthplaces differ; no shared associates.", "sources": [o1, o2].map(\.id.uuidString).joined(separator: ",")],
            in: c.id, as: f.worker).value)
        #expect(await store.decideJobRecord(namesakes.id, accept: true, note: "Agree: two people", as: f.reviewer).value?.status == .accepted)

        // gen.conflicts — open until resolved; a proof cannot rely on it while open.
        let conflict = try #require(await store.saveJobRecord("gen.conflicts", fields: [
            "point": "Birthplace of John, son of Thomas", "evidenceA": "1851: born Newport", "evidenceB": "Family bible: born Caerleon",
            "informantKnowledge": "The census informant was the father; the bible entry was written decades later.",
            "sources": o1.id.uuidString], in: c.id, as: f.worker).value)

        // gen.proof-argument v1 — on the negative search, the census and the kept-apart namesake.
        var proof = ["recipient": "Client", "conclusion": "John Hale (b. c. 1842, Newport) was the son of Thomas Hale, collier.",
                     "searches": negative.id.uuidString, "sources": o1.id.uuidString, "candidates": namesakes.id.uuidString,
                     "conflicts": conflict.id.uuidString, "correlation": "The 1851 household names Thomas as head and John as son."]
        let p1 = try #require(await store.saveJobRecord("gen.proof-argument", fields: proof, in: c.id, as: f.worker).value)
        for r in [negative, o1, conflict, p1] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked", as: f.reviewer) }
        let draft = CaseReportDraft(recipient: "Client", language: "en", template: "gen.proof-argument", findingIDs: [], jobRecordIDs: [p1.id])
        #expect(try #require(await store.previewReport(draft, in: c.id, as: f.owner).value).problems.contains(.professional("gen.conflictUnresolved")))
        _ = await store.saveJobRecord("gen.conflicts", fields: [
            "point": "Birthplace of John, son of Thomas", "evidenceA": "1851: born Newport", "evidenceB": "Family bible: born Caerleon",
            "informantKnowledge": "The census informant was the father; the bible entry was written decades later.", "sources": o1.id.uuidString,
            "resolution": "Caerleon lies in Newport registration district; both describe the same place at different scales."], revising: conflict.id, in: c.id, as: f.worker)
        _ = await store.decideJobRecord(conflict.id, accept: true, note: "Resolved", as: f.reviewer)
        let (v1, text1, check1) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check1.passed)
        for line in ["Outcome: Searched; nothing found", "Coverage searched (years, places, volumes): 1838–1846 complete; 1840 pages 3–4 damaged",
                     "Decision: Kept as two people", "Candidate 2: John Hale, lodger, Abergavenny", "Full citation: 1851 census, HO 107/2460, f. 14, p. 21, Newport"] {
            #expect(text1.contains(PilotFixture.flat(line)), "\(line)")
        }

        // A later matching record: the baptism found; the proof revised (revision 2) and issued as version 2; version 1 kept.
        let bap = try await f.source("Llanover baptism register 1842", ["1842 March 6 John son of Thomas and Ann Hale, collier"], in: c.id)
        let o3 = try #require(await store.saveJobRecord("gen.originals", fields: ["item": bap.id.uuidString, "fullCitation": "Llanover baptisms 1842, entry 112",
                                                                                  "collectionContext": "Parish register", "page": "14", "entryNumber": "112"],
                                                        citing: [try await f.cite("son of Thomas and Ann", in: c.id)], in: c.id, as: f.worker).value)
        proof["sources"] = [o1, o3].map(\.id.uuidString).joined(separator: ",")
        proof["conclusion"] = "John Hale (bapt. 6 March 1842, Llanover) was the son of Thomas and Ann Hale."
        let p2 = try #require(await store.saveJobRecord("gen.proof-argument", fields: proof, revising: p1.id, in: c.id, as: f.worker).value)
        #expect(p2.revision == 2)
        #expect(await store.jobRecord(p1.id, revision: 1, as: f.owner).value?.fields["conclusion"]?.contains("Newport") == true, "revision 1 not overwritten")
        for r in [o3, p2] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked", as: f.reviewer) }
        let (v2, text2, check2) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check2.passed && v2.version == v1.version + 1 && v2.supersedes == v1.id)
        #expect(text2.contains(PilotFixture.flat("Full citation: Llanover baptisms 1842, entry 112")) && !text1.contains("Llanoverbaptisms"))
        #expect(await store.reportIssues(in: c.id, as: f.owner).value?.filter(\.issued).count == 2, "version 1 is kept beside version 2")
        #expect(v1.receipt?.findings.contains(CaseReportFindingRef(id: p1.id, revision: 1)) == true && v2.receipt?.findings.contains(CaseReportFindingRef(id: p1.id, revision: 2)) == true)

        // Amended source → the citation resting on it is looked at again.
        _ = try await f.amend(census2, ["John Hale, lodger, 19, born Mon. Llanover"], reason: "Age misread")
        #expect(await store.jobRecord(o2.id, as: f.owner).value?.status == .needsReview)

        store = await f.relaunch()
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields == opened.fields)
        let closed = try #require(await store.closeWithJobRecord("gen.close-question", fields: [
            "conclusion": "Parents: Thomas and Ann Hale.", "remainingLeads": "Ann's maiden name", "revisionTrigger": "A marriage record naming Ann's father"],
            reason: "Question answered", recipient: "Client", reopenConditions: "A marriage record naming Ann's father", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("gen.originals: 1851 census, HO 107/2461") })
        #expect(await store.reopenCase(c.id, reason: "Marriage record found", as: f.owner).value != nil)
    }

    @Test("Individual / family (7 jobs): start my file → original documents → dates and reminders → find an answer → my next steps → share a redacted copy → finish my file; scenario: a receipt and a complaint scanned, an acknowledgement kept apart from a refund, a reminder set, only the selected documents exported")
    func individualPilot() async throws {
        let f = try await PilotFixture.make("ind"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Refund for the broken washing machine", .individual, country: "IN", assignment: "individual.refund", jurisdiction: "IN-DL",
                                     recipients: ["Consumer helpline"])
        let start = ["problem": "Washing machine failed in a week; refund refused", "counterparty": "BrightHome Appliances", "remedyWanted": "Full refund of INR 32,500",
                     "recordsHeld": "Receipt, complaint email"]
        #expect(await store.saveJobRecord("ind.personal-records", fields: start, in: c.id, as: f.viewer).unavailable?.reason == .notPermitted)
        let opened = try #require(await store.saveJobRecord("ind.personal-records", fields: start, in: c.id, as: f.owner).value)

        // The receipt, the complaint, the company's acknowledgement and an unrelated household paper.
        let receipt = try await f.source("Receipt BH-5531", ["BrightHome Appliances receipt BH-5531", "Washing machine WM-7 INR 32,500.00 paid 2026-10-02"], in: c.id)
        let complaint = try await f.source("Complaint email", ["To BrightHome: the machine stopped on 2026-10-09; I ask for a full refund."], in: c.id)
        let ack = try await f.source("BrightHome acknowledgement", ["We acknowledge your complaint ref CMP-88. We will reply within 14 days."], in: c.id)
        let unrelated = try await f.source("Electricity bill October", ["Account 4471-99 Aadhaar 1234 5678 9012"], in: c.id)
        var v = ["item": ack.id.uuidString, "sentBy": "BrightHome Appliances", "receivedDay": "2026-10-11", "kind": "refund"]
        #expect(await store.saveJobRecord("ind.document-vault", fields: v, in: c.id, as: f.owner).unavailable?.intended == "kind:choice")
        v["kind"] = "acknowledgement"
        let vault = try #require(await store.saveJobRecord("ind.document-vault", fields: v, in: c.id, as: f.owner).value)
        _ = await store.saveJobRecord("ind.document-vault", fields: ["item": receipt.id.uuidString, "sentBy": "BrightHome Appliances", "receivedDay": "2026-10-02",
                                                                     "kind": "receipt", "originalKeptAt": "Blue folder, kitchen drawer"], in: c.id, as: f.owner)

        // ind.reminders — the promised reply date taken from the acknowledgement.
        let reminder = try #require(await store.saveJobRecord("ind.reminders", fields: [
            "what": "BrightHome's promised reply", "dueDay": "2026-10-25", "kind": "promisedReply", "basis": "Acknowledgement of 11 Oct: 'reply within 14 days'",
            "owner": "Asha", "status": "open"], citing: [try await f.cite("within 14 days", in: c.id)], in: c.id, as: f.owner).value)

        // ind.ask
        let found = try #require(await store.findPassages("paid 2026-10-02", in: c.id, as: f.owner).value)
        #expect(await store.recordJobSearch("ind.ask", question: "Which paper proves I paid?", result: found, in: c.id, as: f.owner).value?.citations.first?.evidenceID == receipt.id)

        // ind.fix-it — an acknowledgement is not a refund.
        var step = ["action": "Ask for the refund in writing", "recipient": "BrightHome customer care", "dueDay": "2026-10-26", "owner": "Asha",
                    "expectedProof": "Refund credited to the card", "theirState": "replied", "myOutcome": "remedyReceived",
                    "amountRequested": "32500.00 INR"]
        #expect(await store.saveJobRecord("ind.fix-it", fields: step, in: c.id, as: f.owner).unavailable?.intended == "myOutcome:ind.remedyNotReceived",
                "a reply acknowledging the complaint is not the refund")
        step["myOutcome"] = "pending"
        let fix = try #require(await store.saveJobRecord("ind.fix-it", fields: step, citing: [try await f.cite("acknowledge your complaint", in: c.id)], in: c.id, as: f.owner).value)
        step["theirState"] = "closedByThem"; step["myOutcome"] = "notReceived"
        let fix2 = try #require(await store.saveJobRecord("ind.fix-it", fields: step, citing: [try await f.cite("acknowledge your complaint", in: c.id)],
                                                          revising: fix.id, in: c.id, as: f.owner).value)
        #expect(await store.jobRecordNotes(fix2.id, as: f.owner).value == ["They closed it, but what was asked for has not been received — still open."])

        // ind.secure-share — only the selected documents, the account number withheld, inspected first.
        var share = ["recipient": "Consumer helpline", "documents": [receipt.id, complaint.id, ack.id].map(\.uuidString).joined(separator: ","),
                     "purpose": "Support my complaint", "terms": "BH-5531", "inspected": "no"]
        #expect(await store.saveJobRecord("ind.secure-share", fields: share, in: c.id, as: f.owner).unavailable?.intended == "inspected:ind.inspectFirst")
        share["inspected"] = "yes"
        let packet = try #require(await store.saveJobRecord("ind.secure-share", fields: share, in: c.id, as: f.owner).value)
        // One person on the device's own case: Ravi reviews it.
        _ = await store.decideJobRecord(packet.id, accept: true, note: "Looked at it", as: f.reviewer)
        let draft = CaseReportDraft(recipient: "Consumer helpline", language: "en", template: "ind.secure-share", findingIDs: [], jobRecordIDs: [packet.id])
        let (issue, text, check) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check.passed)
        #expect(text.contains(PilotFixture.flat("Complaint email")) && text.contains(PilotFixture.flat("BrightHome acknowledgement")))
        #expect(!text.contains(PilotFixture.flat("Electricity bill")) && !text.contains("4471-99"), "the unselected household paper is not in the copy")
        #expect(!text.contains("BH-5531"), "the withheld receipt number is not in the copy")
        #expect(text.contains(PilotFixture.flat("I looked at the copy before sharing: Yes")))
        #expect(issue.receipt?.redactionDigests.count == 1)

        // An amended acknowledgement → the next step citing it is looked at again.
        _ = try await f.amend(ack, ["We acknowledge your complaint ref CMP-88. A refund is not offered."], reason: "Full letter received")
        #expect(await store.jobRecord(fix.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(reminder.id, as: f.owner).value?.status == .needsReview)

        store = await f.relaunch()
        #expect(await store.jobRecord(opened.id, as: f.owner).value?.fields == opened.fields)
        #expect(await store.jobRecord(vault.id, as: f.owner).value?.fields["kind"] == "acknowledgement")

        // ind.close-matter — the open reminder stays listed and open after closing.
        let closed = try #require(await store.closeWithJobRecord("ind.close-matter", fields: [
            "finalResponse": "BrightHome closed the complaint without a refund", "outcome": "notReceived", "packetKept": "Issued copy v1 in the app",
            "futureReminders": "Consumer forum appeal window"], reason: "Taking it to the consumer forum", recipient: "Consumer helpline",
            reopenConditions: "BrightHome replies", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("ind.reminders: BrightHome's promised reply") })
        #expect(closed.unresolved.contains { $0.hasPrefix("ind.fix-it: Ask for the refund in writing") })
        #expect(await store.jobRecord(reminder.id, as: f.owner).value?.fields["status"] == "open", "the reminder stays active")
        #expect(await store.reopenCase(c.id, reason: "BrightHome replied", as: f.owner).value != nil)
        #expect(await store.stageHistory(of: c.id, as: f.owner).value?.map(\.closed) == [true, false])
        _ = unrelated
    }
}
#endif
