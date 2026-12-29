//
//  ProfessionalExpansionTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  iOS completion instructions 2026-12-13 §8 "Job completion evidence" for Appendix A's expansion jobs: per profession,
//  every expansion job on the phone's encrypted case store, offline, with plain-text sources read for real (no AI) — each
//  refused for a viewer (a disallowed role) and for its broken field rules (negative cases), saved with its exact values,
//  decided by a reviewer, the interrupted entry kept as a draft, an amended source marking the records that cite it with
//  both versions kept, every record reopened after a relaunch exactly as saved, the open ones listed on closing, and the
//  local result each job produces (a worked-out note, an issued output) checked to the character.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import PDFKit
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

extension PilotFixture {

    /// One job's record: a viewer is refused, each broken variant is refused with its `field:rule`, then it is saved.
    func exercise(_ job: String, _ fields: [String: String], citing: [CaseCitationInput] = [], broken: [([String: String], String)] = [],
                  in caseID: UUID, as actor: CaseActor? = nil, on store: CaseStore? = nil) async throws -> CaseJobRecord {
        let s = store ?? self.store
        let by = actor ?? worker
        #expect(await s.saveJobRecord(job, fields: fields, citing: citing, in: caseID, as: viewer).unavailable?.reason == .notPermitted, "\(job): a viewer cannot record it")
        for (change, expected) in broken {
            var v = fields
            for (k, x) in change { v[k] = x.isEmpty ? nil : x }
            let got = await s.saveJobRecord(job, fields: v, citing: citing, in: caseID, as: by).unavailable?.intended
            #expect(got == expected, "\(job): \(change) → \(String(describing: got)), expected \(expected)")
        }
        let saved = await s.saveJobRecord(job, fields: fields, citing: citing, in: caseID, as: by)
        let r = try #require(saved.value, "\(job): \(String(describing: saved.unavailable))")
        #expect(r.fields == fields.filter { !$0.value.isEmpty } && r.revision == 1 && r.status == .draft)
        return r
    }

    /// Every record reopened from a relaunched store with exactly the values it was saved with (newest revision).
    func reopened(_ records: [CaseJobRecord], on store: CaseStore) async {
        for r in records {
            let again = await store.jobRecord(r.id, as: owner).value
            #expect(again?.fields == r.fields && again?.jobID == r.jobID, "\(r.jobID) reopened exactly")
        }
    }
}

@Suite("Professional expansion jobs — §8 job completion evidence on the phone", .serialized)
struct ProfessionalExpansionTests {

    @Test("Catalogue: the expansion jobs of each profession in Appendix A's professional order, each with the Mac's completion rule, after the pilot jobs")
    func catalogue() throws {
        let counts = Dictionary(grouping: CaseJobCatalog.expansion, by: { String($0.id.split(separator: ".")[0]) }).mapValues(\.count)
        #expect(counts["inv"] == 10)
        #expect(counts["law"] == 15)
        #expect(counts["hr"] == 10)
        #expect(counts["fa"] == 9)
        #expect(counts["siu"] == 9)
        #expect(counts["jrn"] == 14)
        #expect(counts["res"] == 12)
        #expect(counts["gen"] == 8)
        #expect(counts["ind"] == 16)
        #expect(CaseJobCatalog.expansion.count == 103)
        #expect(CaseJobCatalog.all.count == 168, "65 pilot + 103 expansion")
        #expect(Set(CaseJobCatalog.all.map(\.id)).count == CaseJobCatalog.all.count, "job IDs are unique")
        for p in ["investigator", "lawyer", "compliance", "forensicAccountant", "siu", "journalist", "researcher", "genealogist", "individual"] {
            let jobs = CaseJobCatalog.jobs(forPersona: p)
            let further = jobs.filter { $0.pilotOrder == 0 }
            #expect(further.map(\.order) == further.map(\.order).sorted(), "\(p): professional order")
            #expect(Array(jobs.prefix(jobs.count - further.count)) == CaseJobCatalog.pilot(forPersona: p), "\(p): pilot jobs first")
        }
        for d in CaseJobCatalog.expansion {
            #expect(!d.fields.isEmpty && d.field(d.titleField) != nil, "\(d.id) has fields and a title field")
            #expect(d.operation.hasPrefix(d.id + "."))
            for f in d.fields where f.type == .choice { #expect(!f.choices.isEmpty, "\(d.id).\(f.id) offers choices") }
            // Every title, field and choice has its words (no stable ID shown raw).
            #expect(ProfessionalJobWords.title(d.id, language: "en") != d.id, "\(d.id) title")
            for f in d.fields {
                #expect(ProfessionalJobWords.field(f.id, language: "en") != f.id, "\(d.id).\(f.id) label")
                for c in f.choices { #expect(ProfessionalJobWords.choice(c, language: "en") != c, "\(d.id).\(f.id) choice \(c)") }
            }
        }
        // The moved Mac rules.
        #expect(WorkflowEffectivenessAssessment.allCases.filter(\.needsFurtherAction) == [.partiallyEffective, .ineffective, .inconclusive])
        #expect(IdentityDecisionKind.allCases.filter { !$0.keepsSeparate } == [.mergeConfirmed])
        #expect(SourceReliabilityGrade.b.letter + String(InformationCredibilityGrade.two.number) == "B2")
    }

    #if !os(iOS)
    @Test("Catalogue reconciliation (Mac): every expansion job is a Work Center job with the same completion rule (document type and posting operation)")
    func expansionReconcilesWithWorkCenter() throws {
        let root = try #require(try JSONSerialization.jsonObject(with: Data(WCJobDefinitionsData.json.utf8)) as? [String: Any])
        let jobs = try #require(root["jobs"] as? [[String: Any]])
        var rule: [String: (String, String)] = [:]
        for j in jobs {
            guard let id = j["job"] as? String, let cur = j["currentRevision"] as? Int, let revs = j["revisions"] as? [[String: Any]],
                  revs.indices.contains(cur - 1), let c = revs[cur - 1]["completion"] as? [String: Any] else { continue }
            rule[id] = ((c["docType"] as? String) ?? "", (c["operation"] as? String) ?? "")
        }
        for d in CaseJobCatalog.expansion {
            let r = try #require(rule[d.id], "\(d.id) is a Work Center job")
            #expect(r.0 == d.docType && r.1 == d.operation, "\(d.id): \(r) vs \(d.docType) \(d.operation)")
        }
        // The Mac's own Admiralty mapping still reads the moved grades.
        #expect(SourceReliabilityGrade.b.coarseRating == .high && AdmiraltyCode(reliability: .b, credibility: .two).code == "B2")
    }
    #endif

    @Test("Investigator (10 expansion jobs): investigation plan → people and organisations → identity match → evidence schedules → chronology and links → assess a source → test an explanation → contributing factors → corrective actions → review action outcomes")
    func investigatorExpansion() async throws {
        let f = try await PilotFixture.make("invx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Approvals bypass review", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let log = try await f.source("Approvals log Q1", ["2026-02-03 PO-118 approved by J. Park 48,000 GBP", "2026-02-03 PO-119 approved by J. Park 48,000 GBP",
                                                         "2026-02-10 PO-131 approved by A. Lee 12,500"], in: c.id)
        let lee = try await f.source("Interview — Ms Lee", ["Jin Park approved orders while the second approver was on leave.", "Payroll number 44817 is Jin Park."], in: c.id)
        _ = try await f.source("HR record — J. Park", ["James Park, payroll 44817, buyer since 2021."], in: c.id)
        let audit = try await f.source("Internal audit memo", ["The two-approver control was switched off in January for the system upgrade."], in: c.id)

        // inv.analysis — one record per competing explanation; the conclusion stays open.
        let plan = ["question": "Why were orders approved by one person in February?", "explanation": "The control was switched off for the upgrade",
                    "wouldSupport": "Change ticket disabling the rule", "couldDisprove": "Approvals by two people during the same days",
                    "seekFirst": "System change log", "workingAssumptions": "The log is complete for February"]
        let analysis = try await f.exercise("inv.analysis", plan, broken: [(["couldDisprove": ""], "couldDisprove:required")], in: c.id)
        #expect(CaseJobRules.isOpen(analysis.definition!, analysis.fields), "no conclusion yet")

        // inv.subject-dossier — the reported action stays attributable; it rests on the passage.
        let dossierFields = ["name": "Jin Park", "subjectKind": "person", "role": "Buyer", "roleDates": "since 2021",
                             "reportedActions": "Approved orders while the second approver was on leave", "reportedBy": "Ms Lee (interview)"]
        let leeSays = [try await f.cite("second approver was on leave", in: c.id)]
        let dossier = try await f.exercise("inv.subject-dossier", dossierFields, citing: leeSays,
                                           broken: [(["reportedBy": ""], "reportedBy:dossier.attributionRequired")], in: c.id)
        #expect(await store.saveJobRecord("inv.subject-dossier", fields: dossierFields, in: c.id, as: f.worker).unavailable?.intended == "passages:required")

        // inv.identity-resolution — both records shown; a name is not an identifier; a match is reviewed and reversible.
        let both = [try await f.cite("Payroll number 44817", .accountA, in: c.id), try await f.cite("payroll 44817, buyer", .accountB, in: c.id)]
        var idf = ["candidateA": "Jin Park", "candidateB": "James Park", "identifiersCompared": "Payroll number in the interview and the HR record",
                   "decision": "mergeProposed", "reasons": "Same surname and role; payroll number not yet compared"]
        let identity = try await f.exercise("inv.identity-resolution", idf, citing: both, broken: [
            (["decision": "mergeConfirmed"], "independentIdentifier:identity.independentIdentifierRequired"),
            (["decision": "mergeConfirmed", "independentIdentifier": "James Park"], "independentIdentifier:identity.nameIsNotIdentifier"),
        ], in: c.id)
        #expect(await store.saveJobRecord("inv.identity-resolution", fields: idf, citing: [both[0]], in: c.id, as: f.worker).unavailable?.intended == "passages:bothRecords")
        idf["decision"] = "mergeConfirmed"; idf["independentIdentifier"] = "Payroll 44817"; idf["reasons"] = "Payroll 44817 in both records"
        let matched = try #require(await store.saveJobRecord("inv.identity-resolution", fields: idf, citing: both, revising: identity.id, in: c.id, as: f.worker).value)
        #expect(matched.revision == 2 && !CaseJobRules.isOpen(matched.definition!, matched.fields))
        #expect(await store.decideJobRecord(matched.id, accept: true, note: "Payroll checked", as: f.reviewer).value?.status == .accepted)

        // inv.data-lab — rows rest on their source row; a missing date and a duplicate flagged.
        let rowCite = [try await f.cite("PO-118", in: c.id)]
        let row1 = try await f.exercise("inv.data-lab", ["scheduleName": "Single-approver orders", "rowRef": "S1", "item": log.id.uuidString,
                                                        "day": "2026-02-03", "value": "48000.00", "unit": "GBP", "quality": "complete"],
                                        citing: rowCite, broken: [(["day": ""], "quality:datalab.missingDate"), (["unit": ""], "quality:datalab.missingUnit")], in: c.id)
        let row2 = try await f.exercise("inv.data-lab", ["scheduleName": "Single-approver orders", "rowRef": "S2", "item": log.id.uuidString, "day": "2026-02-03",
                                                        "value": "48000.00", "unit": "GBP", "quality": "duplicate", "duplicateOf": row1.id.uuidString],
                                        citing: [try await f.cite("PO-119", in: c.id)], broken: [(["duplicateOf": ""], "duplicateOf:required")], in: c.id)
        #expect(row1.citations.first?.quote == "2026-02-03 PO-118 approved by J. Park 48,000 GBP", "the row reopens at its source row")
        let row3 = try await f.exercise("inv.data-lab", ["scheduleName": "Single-approver orders", "rowRef": "S3", "item": log.id.uuidString,
                                                        "value": "12500", "quality": "missingUnit"], citing: [try await f.cite("PO-131", in: c.id)], in: c.id)

        // inv.linkage — a transfer needs its counterpart; an exact time its date; a suggested relationship stays open.
        let link = try await f.exercise("inv.linkage", ["event": "PO-118 approved without a second approver", "dateAsWritten": "2026-02-03",
                                                       "day": "2026-02-03", "certainty": "exact", "timeZone": "Europe/London", "linkKind": "transfer",
                                                       "who": "Jin Park", "counterpart": "Supplier Orbis", "relationshipStatus": "established"],
                                         citing: rowCite, broken: [(["day": ""], "day:siu.exactNeedsDay"), (["counterpart": ""], "counterpart:required")], in: c.id)
        let suggested = try await f.exercise("inv.linkage", ["event": "Jin Park and the Orbis director may be related", "dateAsWritten": "early 2026",
                                                            "certainty": "uncertain", "timeZone": "Europe/London", "linkKind": "relationship", "who": "Jin Park",
                                                            "counterpart": "Orbis director", "relationshipStatus": "suggested"],
                                             citing: [try await f.cite("upgrade", in: c.id)], in: c.id)

        // inv.source-reliability — the Admiralty grades; "confirmed by other sources" needs other sources.
        var grade = ["item": lee.id.uuidString, "authorship": "Ms Lee, approver", "accessToEvent": "Second approver; saw the queue",
                     "completeness": "Covers February only", "dependence": "Independent of the audit memo", "reliability": "b", "credibility": "one",
                     "corroboratedBy": audit.id.uuidString, "reasons": "The audit memo independently records the control switched off"]
        let source = try await f.exercise("inv.source-reliability", grade, broken: [
            (["corroboratedBy": ""], "corroboratedBy:required"), (["corroboratedBy": lee.id.uuidString], "corroboratedBy:source.corroborationNotIndependent"),
        ], in: c.id)
        #expect(await store.jobRecordNotes(source.id, as: f.owner).value == ["Grading: B1"])
        grade["credibility"] = "two"; grade["corroboratedBy"] = nil
        let regraded = try #require(await store.saveJobRecord("inv.source-reliability", fields: grade, revising: source.id, in: c.id, as: f.worker).value)
        #expect(await store.jobRecordNotes(regraded.id, as: f.owner).value == ["Grading: B2"])
        #expect(await store.jobRecord(source.id, revision: 1, as: f.owner).value?.fields["credibility"] == "one", "the earlier grade is kept")

        // inv.methods — rival hypotheses against the same evidence; what would change the ranking.
        let method = try await f.exercise("inv.methods", ["question": "Control switched off, or deliberate bypass?", "method": "competingHypotheses",
                                                          "whyThisMethod": "Two explanations fit the same orders",
                                                          "hypotheses": "Upgrade switched the control off\nThe buyer bypassed the control",
                                                          "evidenceConsidered": [log.id, audit.id].map(\.uuidString).joined(separator: ","),
                                                          "ranking": "1. Upgrade 2. Bypass", "whatWouldChange": "Approvals by two people on 3 February"],
                                          broken: [(["hypotheses": "Upgrade switched the control off"], "hypotheses:methods.twoHypotheses")], in: c.id)

        // inv.causal-analysis — nothing established while a link is unresolved; an inconclusive result says where the evidence ends.
        var cause = ["problem": "Orders approved by one person", "causeLevel": "underlying", "proposedCause": "Upgrade plan did not keep the control",
                     "mechanism": "The rule was disabled for migration", "sequence": "Disabled in January; orders in February",
                     "alternatives": "Deliberate bypass by the buyer", "unresolvedLinks": "Who approved the change", "determination": "inconclusive",
                     "whereEvidenceRunsOut": "No change ticket was found"]
        let causal = try await f.exercise("inv.causal-analysis", cause, citing: [try await f.cite("switched off in January", in: c.id)], broken: [
            (["determination": "established"], "determination:causal.unresolvedLinks"), (["whereEvidenceRunsOut": ""], "whereEvidenceRunsOut:required"),
        ], in: c.id)
        cause["determination"] = nil
        #expect(CaseJobRules.isOpen(causal.definition!, cause), "no determination yet is open")

        // inv.capa-register and inv.effectiveness-review — the failed outcome recorded by someone other than the owner, after the due date.
        let capa = try await f.exercise("inv.capa-register", ["task": "Restore the two-approver rule", "owner": "Joe", "dueDay": "2026-06-30", "status": "acknowledged",
                                                              "basis": "Finding 2", "expectedEvidence": "Sample of 25 approvals in July", "measureKind": "corrective",
                                                              "successTest": "No single-approver order above 10,000 GBP"],
                                        broken: [(["status": "resolved"], "completionEvidence:required"), (["owner": "Somebody"], "owner:member")], in: c.id)
        let reviewFields = ["actionReviewed": capa.id.uuidString, "reviewDay": "2026-07-31", "reviewedBy": "Ravi",
                            "evidenceInspected": "25 approvals sampled from July", "assessment": "ineffective", "recurrence": "recurred",
                            "furtherAction": "Escalate to the IT owner; re-test in September"]
        let review = try await f.exercise("inv.effectiveness-review", reviewFields, broken: [
            (["reviewedBy": "Joe"], "reviewedBy:review.notIndependent"), (["reviewDay": "2026-06-01"], "reviewDay:review.beforeDueDate"),
            (["furtherAction": ""], "furtherAction:required"),
        ], in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(review.id, as: f.owner).value == ["Reviews: Restore the two-approver rule — owner Joe, due 2026-06-30"])
        #expect(await store.decideJobRecord(review.id, accept: true, note: "Failed outcome recorded", as: f.reviewer).value?.fields["assessment"] == "ineffective")

        // Interrupted work: a half-filled form is kept per case and job, and offered again after a relaunch.
        _ = await store.saveJobDraft("inv.methods", record: nil, fields: ["question": "Half-written"], in: c.id, as: f.worker)

        // An amended interview: the records citing it are marked; the first version's passage is kept; not accepted until looked at.
        _ = try await f.amend(lee, ["Jin Park approved orders while the second approver was on leave.", "Payroll number 44817 is Jin Park.",
                                    "Correction: leave was from 1 to 14 February."], reason: "Ms Lee added her leave dates")
        #expect(await store.jobRecord(dossier.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(matched.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.decideJobRecord(dossier.id, accept: true, note: "", as: f.reviewer).unavailable?.reason == .incomplete)
        #expect(await store.jobRecord(dossier.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Jin Park approved orders while the second approver was on leave.")
        #expect(await store.jobRecord(row1.id, as: f.owner).value?.status == .draft, "records that do not cite it are untouched")

        // A reversal is a new revision; the reviewed match stays readable.
        idf["decision"] = "mergeReversed"; idf["reasons"] = "HR confirms two employees share payroll prefix 448; numbers differ in full"
        let bothNow = [try await f.cite("Payroll number 44817", .accountA, in: c.id), try await f.cite("payroll 44817, buyer", .accountB, in: c.id)]
        let reversed = try #require(await store.saveJobRecord("inv.identity-resolution", fields: idf, citing: bothNow, revising: identity.id, in: c.id, as: f.worker).value)
        #expect(reversed.revision == 3 && reversed.fields["decision"] == "mergeReversed")
        #expect(await store.jobRecord(identity.id, revision: 2, as: f.owner).value?.fields["decision"] == "mergeConfirmed")

        // Relaunch: everything reopens exactly; the draft is still there; the viewer reads but cannot change.
        store = await f.relaunch()
        await f.reopened([analysis, row1, row2, row3, link, suggested, regraded, method, capa, review, reversed], on: store)
        #expect(await store.jobDraft("inv.methods", record: nil, in: c.id, as: f.worker).value == ["question": "Half-written"])
        #expect(await store.jobRecords("inv.data-lab", in: c.id, as: f.viewer).value?.count == 3)

        // Closing: open records are listed (no conclusion, a suggested relationship, an acknowledged action), reopening kept.
        let closed = try #require(await store.closeCase(c.id, reason: "Reported", recipient: "Audit committee", reopenConditions: "New evidence", as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("inv.analysis: The control was switched off for the upgrade") })
        #expect(closed.unresolved.contains("inv.linkage: Jin Park and the Orbis director may be related — suggested"))
        #expect(closed.unresolved.contains("inv.capa-register: Restore the two-approver rule — acknowledged"))
        #expect(await store.reopenCase(c.id, reason: "Re-test in September", as: f.owner).value != nil)
    }

    @Test("Lawyer (15 expansion jobs): parties and issues → party names → contract obligations → document review → assess a source → chronology → issues and evidence → witness summaries → case theory → causation → damages → examination outline → exhibit index and bundle → outstanding obligations → verify compliance")
    func lawyerExpansion() async throws {
        let f = try await PilotFixture.make("lawx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Orion v. Kappa — late delivery", .lawyer, country: "GB", assignment: "lawyer.litigation", jurisdiction: nil, recipients: ["Counsel"])
        let agreement = try await f.source("Supply agreement v2", ["Between Orion GmbH and Kappa Components Ltd (company no. 0451).",
                                                                   "Clause 7.2: The supplier shall deliver 500 units by 31 March 2026.",
                                                                   "Clause 7.4: Delay caused by force majeure excuses performance."], in: c.id)
        let email = try await f.source("Email from Kappa, 2 April 2026", ["From Kappa Ltd, company no. 0451.", "The trucks were held at the border.",
                                                                          "We will deliver the 500 units in May."], in: c.id)
        let rao = try await f.source("Witness note — Ms Rao", ["I saw the empty loading bay on 1 April.", "Mr Singh told me the line stopped for six days."], in: c.id)
        let invoice = try await f.source("Overtime invoice", ["Overtime for six days 18,000.00 EUR", "Insurance recovery 3,000.00 EUR"], in: c.id)

        // law.parties-issues — an unclear issue has its follow-up; the issue reopens with what must be established.
        let issue = try await f.exercise("law.parties-issues", ["issue": "Late delivery", "parties": "Orion (client); Kappa (counterparty); Ms Rao (witness)",
                                                               "claim": "Breach of clause 7.2", "mustEstablish": "Delivery was due by 31 March and not made",
                                                               "issueStatus": "disputed", "followUp": "Ask Kappa for border records"],
                                         broken: [(["followUp": ""], "followUp:required")], in: c.id)

        // law.party-resolution — trading name against the registered name: both records shown, an identifier, a reviewer.
        let both = [try await f.cite("Kappa Components Ltd", .accountA, in: c.id), try await f.cite("From Kappa Ltd", .accountB, in: c.id)]
        let party = try await f.exercise("law.party-resolution", ["candidateA": "Kappa Components Ltd", "candidateB": "Kappa Ltd",
                                                                 "identifiersCompared": "Company number in the agreement and the email",
                                                                 "independentIdentifier": "Company no. 0451", "decision": "mergeConfirmed",
                                                                 "reasons": "Same company number", "relatedEntity": "Kappa Ltd is the trading name"],
                                         citing: both, broken: [(["independentIdentifier": ""], "independentIdentifier:identity.independentIdentifierRequired")], in: c.id)
        #expect(await store.decideJobRecord(party.id, accept: true, note: "Registry checked", as: f.reviewer).value?.status == .accepted)

        // law.obligations — the clause at its passage; performance needs its evidence; a disputed obligation stays open.
        let clause = [try await f.cite("deliver 500 units by 31 March", in: c.id)]
        let obligation = try await f.exercise("law.obligations", ["agreement": "Supply agreement", "operativeVersion": "v2 (signed 4 January 2026)",
                                                                  "clause": "7.2", "obligation": "Deliver 500 units", "obligationTrigger": "31 March 2026",
                                                                  "exception": "Force majeure (7.4)", "performance": "disputed"], citing: clause,
                                              broken: [(["performance": "performed"], "performanceEvidence:required")], in: c.id)
        #expect(await store.saveJobRecord("law.obligations", fields: obligation.fields, in: c.id, as: f.worker).unavailable?.intended == "passages:required")

        // law.document-coding — a family member coded differently from its parent says why.
        let parent = try await f.exercise("law.document-coding", ["document": "Email 2 April", "item": email.id.uuidString, "custodian": "Orion procurement",
                                                                  "documentDay": "2026-04-02", "issues": issue.id.uuidString, "responsiveness": "responsive",
                                                                  "sensitivity": "noSensitivity"], in: c.id)
        let attachment = try await f.exercise("law.document-coding", ["document": "Email 2 April — attachment (canteen menu)", "item": email.id.uuidString,
                                                                      "custodian": "Orion procurement", "responsiveness": "notResponsive", "sensitivity": "noSensitivity",
                                                                      "familyOf": parent.id.uuidString, "reasons": "Unrelated attachment; produced with the family"],
                                              broken: [(["reasons": ""], "familyOf:law.familySplitNeedsReason")], in: c.id)

        // law.source-desk — a secondhand account needing its context confirmed stays open.
        let desk = try await f.exercise("law.source-desk", ["item": rao.id.uuidString, "authorship": "Ms Rao, shift lead", "firsthand": "secondhand",
                                                            "consistency": "Matches the email's border delay", "needsConfirmation": "context",
                                                            "reasons": "The six days come from Mr Singh"], broken: [(["reasons": ""], "reasons:required")], in: c.id)

        // law.fact-chronology — the event date apart from when somebody later described it.
        let event = try await f.exercise("law.fact-chronology", ["event": "Loading bay empty; line stopped", "dateAsWritten": "1 April", "day": "2026-04-01",
                                                                 "certainty": "exact", "timeZone": "Europe/Berlin", "describedOn": "2026-04-05", "describedBy": "Ms Rao"],
                                         citing: [try await f.cite("empty loading bay", in: c.id)],
                                         broken: [(["describedOn": "2026-03-30"], "describedOn:chron.describedBeforeEvent")], in: c.id)

        // law.fact-evidence — a proposition with its exhibit (or its gap), contrary passage and next action.
        let matrix = try await f.exercise("law.fact-evidence", ["proposition": "Kappa did not deliver by 31 March", "issues": issue.id.uuidString,
                                                                "supportingExhibits": email.id.uuidString, "contrary": "Force majeure claimed (border hold)",
                                                                "witnessLeads": "Mr Singh", "nextAction": "Obtain border records"],
                                          citing: [try await f.cite("deliver the 500 units in May", in: c.id), try await f.cite("held at the border", .contradicts, in: c.id)],
                                          broken: [(["supportingExhibits": ""], "gaps:law.propositionNeedsSupportOrGap")], in: c.id)

        // law.witness-profiles — how the witness knows; what she was told is attributed.
        let witness = try await f.exercise("law.witness-profiles", ["name": "Ms Rao", "personalKnowledge": "Saw the empty loading bay on 1 April",
                                                                    "knowledgeBasis": "sawOrHeard", "earlierStatements": rao.id.uuidString, "issues": issue.id.uuidString],
                                           citing: [try await f.cite("empty loading bay", in: c.id)],
                                           broken: [(["knowledgeBasis": "toldBySomeone"], "toldBy:required")], in: c.id)

        // law.methods and law.causation — counsel's questions kept; nothing established while a link is open.
        let theory = try await f.exercise("law.methods", ["question": "Was the delay excused?", "clientAccount": "No force majeure: other suppliers crossed",
                                                          "competingAccount": "A border closure held every truck", "evidenceConsidered": email.id.uuidString,
                                                          "unresolvedQuestions": "Was the border closed to all freight?"],
                                          broken: [(["unresolvedQuestions": ""], "unresolvedQuestions:required")], in: c.id)
        let causation = try await f.exercise("law.causation", ["allegedAct": "Late delivery", "claimedConsequence": "Six days of overtime",
                                                               "interveningEvents": "Machine fault on 3 April (unconfirmed)", "proposedCause": "No parts, line stopped",
                                                               "mechanism": "Line idles without parts", "sequence": "Due 31 March; line stopped 1 April",
                                                               "alternatives": "Machine fault", "unresolvedLinks": "Maintenance log for 3 April",
                                                               "determination": "inconclusive", "whereEvidenceRunsOut": "No maintenance log"],
                                             broken: [(["determination": "established"], "determination:causal.unresolvedLinks")], in: c.id)

        // law.damages — one currency; offsets and the disputed part within the amount; what remains after offsets worked out exactly.
        let costs = [try await f.cite("Overtime for six days", in: c.id)]
        let damages = try await f.exercise("law.damages", ["component": "Overtime", "periodFrom": "2026-04-01", "periodTo": "2026-04-06", "amount": "18000.00 EUR",
                                                           "offsets": "3000.00 EUR", "disputed": "yes", "disputedAmount": "6000.00 EUR",
                                                           "workingAssumptions": "Overtime rate per the works agreement", "workings": "6 days × 3,000.00 EUR"],
                                           citing: costs, broken: [(["offsets": "20000.00 EUR"], "offsets:law.offsetsExceedAmount"),
                                                                   (["offsets": "3000.00 USD"], "disputedAmount:fa.currencyMismatch"),
                                                                   (["disputedAmount": ""], "disputedAmount:required"), (["periodTo": "2026-03-01"], "periodTo:hr.periodOrder")], in: c.id)
        #expect(await store.jobRecordNotes(damages.id, as: f.owner).value == ["After offsets: EUR 15,000.00"])

        // law.deposition — once conducted: the responses and the matrix entries it was reconciled with.
        let depo = try await f.exercise("law.deposition", ["interviewee": "Mr Singh", "topics": "The stoppage", "questions": "What did you see on 1 April?",
                                                           "exhibits": rao.id.uuidString, "interviewStatus": "conducted", "conductedOn": "2026-06-10",
                                                           "responses": "Line stopped from 1 to 6 April; no machine fault", "conductedBy": "Counsel (K. Shah)",
                                                           "matrix": matrix.id.uuidString],
                                         broken: [(["responses": ""], "responses:required"), (["matrix": ""], "matrix:required")], in: c.id)

        // law.exhibit-binder — one identifier per exhibit, versions checked, issued; a later version of an exhibit stops reissue.
        var bundle = ["recipient": "Counsel", "exhibits": [agreement.id, email.id].map(\.uuidString).joined(separator: ","), "exhibitNumbers": "E-1\nE-2",
                      "versionsChecked": "yes"]
        let binder = try await f.exercise("law.exhibit-binder", bundle, broken: [(["exhibitNumbers": "E-1"], "exhibitNumbers:law.exhibitNumbersCount"),
                                                                                (["exhibitNumbers": "E-1\nE-1"], "exhibitNumbers:law.exhibitNumbersDuplicate"),
                                                                                (["versionsChecked": "no"], "versionsChecked:law.versionsNotChecked")], in: c.id)
        _ = await store.decideJobRecord(binder.id, accept: true, note: "Bundle checked", as: f.reviewer)
        let draft = CaseReportDraft(recipient: "Counsel", language: "en", template: "law.exhibit-binder", findingIDs: [], jobRecordIDs: [binder.id])
        let (issue1, text1, check1) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check1.passed)
        #expect(text1.contains(PilotFixture.flat("E-1 — Supply agreement v2 (version 1)")) && text1.contains(PilotFixture.flat("E-2 — Email from Kappa, 2 April 2026 (version 1)")))
        #expect(issue1.receipt?.findings.contains(CaseReportFindingRef(id: binder.id, revision: 1)) == true)

        // law.remediation and law.remediation-review — a shortfall reported to counsel.
        let remedy = try await f.exercise("law.remediation", ["task": "Kappa to deliver the 500 units", "owner": "Joe", "dueDay": "2026-07-31", "status": "acknowledged",
                                                              "basis": "Settlement term 2", "expectedEvidence": "Signed delivery notes"], in: c.id)
        let check = try await f.exercise("law.remediation-review", ["actionReviewed": remedy.id.uuidString, "reviewDay": "2026-08-05", "reviewedBy": "Ravi",
                                                                    "evidenceInspected": "Delivery notes for 300 units", "assessment": "partiallyEffective",
                                                                    "recurrence": "noRecurrence", "furtherAction": "Demand the remaining 200 units",
                                                                    "shortfall": "200 units not delivered", "reportedTo": "Counsel"],
                                         broken: [(["shortfall": ""], "shortfall:required"), (["reviewedBy": "Joe"], "reviewedBy:review.notIndependent")], in: c.id, as: f.owner)

        _ = await store.saveJobDraft("law.damages", record: nil, fields: ["component": "Lost profit"], in: c.id, as: f.worker)

        // The amended agreement: the clause-based record is marked; the bundle cannot be reissued until its index is revised.
        _ = try await f.amend(agreement, ["Between Orion GmbH and Kappa Components Ltd (company no. 0451).", "Clause 7.2: The supplier shall deliver 500 units by 31 March 2026.",
                                          "Clause 7.4: Delay caused by force majeure excuses performance.", "Schedule 1: delivery address Werk 2."], reason: "Signed copy with schedule")
        #expect(await store.jobRecord(obligation.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(obligation.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Clause 7.2: The supplier shall deliver 500 units by 31 March 2026.")
        #expect(try #require(await store.previewReport(draft, in: c.id, as: f.owner).value).problems.contains(.professional("law.exhibitChangedSinceIndexed")))
        bundle["objections"] = "None"
        let binder2 = try #require(await store.saveJobRecord("law.exhibit-binder", fields: bundle, revising: binder.id, in: c.id, as: f.worker).value)
        _ = await store.decideJobRecord(binder2.id, accept: true, note: "Re-checked against version 2", as: f.reviewer)
        let (_, text2, _) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(text2.contains(PilotFixture.flat("E-1 — Supply agreement v2 (version 2)")))

        store = await f.relaunch()
        await f.reopened([issue, party, parent, attachment, desk, event, matrix, witness, theory, causation, damages, depo, binder2, remedy, check], on: store)
        #expect(await store.jobDraft("law.damages", record: nil, in: c.id, as: f.worker).value == ["component": "Lost profit"])
        #expect(await store.jobRecord(binder.id, revision: 1, as: f.owner).value?.fields["objections"] == nil, "the issued revision is kept as it was")
        _ = invoice

        let closed = try #require(await store.closeWithJobRecord("law.matter-closure", fields: ["finalFile": "Bundle v2 to counsel", "handlingInstructions": "Hold",
                                                                                                 "reopenTrigger": "Kappa's reply"],
                                                                 reason: "Stage complete", recipient: "Counsel", reopenConditions: "New delivery", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("law.damages: Overtime — open"), "a disputed amount stays open")
        #expect(closed.unresolved.contains("law.source-desk: Ms Rao, shift lead — context"))
        #expect(closed.unresolved.contains { $0.hasPrefix("law.obligations: 7.2 — needs review") })
    }

    @Test("HR / compliance (10 expansion jobs): people involved → confirm identity → document register → incident chronology → interviews → assess an account → endorsement disclosure review → contributing factors → action plan → review action outcomes")
    func complianceExpansion() async throws {
        let f = try await PilotFixture.make("hrx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Warehouse conduct and endorsement", .compliance, country: "GB", assignment: "compliance.complaintInvestigation",
                                     jurisdiction: nil, recipients: ["Head of People"])
        let roster = try await f.source("Shift roster March", ["4 March early shift: P. Shah, D. Kerr (employee ID 2231), W1.", "Supervisor on duty: D. Kerr."], in: c.id)
        let chat = try await f.source("Team chat export", ["jkerr: you are useless, all of you", "Account jkerr belongs to employee ID 2231."], in: c.id)
        let post = try await f.source("Social post by D. Kerr", ["Loving my new Vantor boots! #workwear", "Posted 2 May 2026."], in: c.id)
        let contract = try await f.source("Vantor ambassador agreement", ["Vantor supplies free boots to D. Kerr for posts about the brand."], in: c.id)

        // hr.parties — what each could personally know; what was only told is attributed.
        let party = try await f.exercise("hr.parties", ["name": "W1", "partyRole": "witness", "reportsTo": "D. Kerr", "couldKnow": "Was on the 4 March shift",
                                                        "knowledgeBasis": "sawOrHeard"], broken: [(["knowledgeBasis": "toldBySomeone"], "toldBy:required")], in: c.id)

        // hr.name-resolution — a username tied to a person only on an independent identifier, both records shown.
        let both = [try await f.cite("employee ID 2231), W1", .accountA, in: c.id), try await f.cite("Account jkerr belongs", .accountB, in: c.id)]
        let name = try await f.exercise("hr.name-resolution", ["candidateA": "D. Kerr", "candidateB": "jkerr", "identifiersCompared": "Employee ID in roster and chat admin record",
                                                               "independentIdentifier": "Employee ID 2231", "decision": "mergeConfirmed", "reasons": "Same employee ID",
                                                               "organisationalChange": "Username unchanged since 2024"], citing: both,
                                        broken: [(["independentIdentifier": "jkerr"], "independentIdentifier:identity.nameIsNotIdentifier")], in: c.id)

        // hr.evidence-register — held documents linked; requests tracked and open.
        let held = try await f.exercise("hr.evidence-register", ["document": "Shift roster March", "docKind": "roster", "requestStatus": "held",
                                                                 "item": roster.id.uuidString, "periodCovered": "March 2026"],
                                        broken: [(["item": ""], "item:required")], in: c.id)
        let asked = try await f.exercise("hr.evidence-register", ["document": "CCTV", "docKind": "businessDocument", "requestStatus": "requested",
                                                                  "requestedFrom": "Site security", "missingPeriods": "4 March 13:00–15:00"],
                                         broken: [(["requestedFrom": ""], "requestedFrom:required")], in: c.id)

        // hr.incident-timeline — a reconstructed date is never exact and says how it was reconstructed.
        let event = try await f.exercise("hr.incident-timeline", ["event": "Insult posted in team chat", "dateAsWritten": "the day of the early shift",
                                                                  "day": "2026-03-04", "certainty": "approximate", "timeZone": "Europe/London", "eventKind": "incident",
                                                                  "reconstructed": "yes", "reconstructionBasis": "Roster shows the early shift on 4 March"],
                                         citing: [try await f.cite("you are useless", in: c.id)],
                                         broken: [(["certainty": "exact"], "certainty:chron.reconstructedNotExact"), (["reconstructionBasis": ""], "reconstructionBasis:required")], in: c.id)

        // hr.interview-prep — interviewed separately (or why not); once conducted, the responses.
        let interview = try await f.exercise("hr.interview-prep", ["interviewee": "D. Kerr", "topics": "Chat message of 4 March", "questions": "What did you write on 4 March?",
                                                                   "exhibits": chat.id.uuidString, "interviewStatus": "conducted", "conductedOn": "2026-03-20",
                                                                   "responses": "Accepts writing it; says it was a joke", "corrections": "Time corrected to 14:10",
                                                                   "interviewedSeparately": "yes"],
                                             broken: [(["interviewedSeparately": "no"], "reasons:required"), (["responses": ""], "responses:required")], in: c.id)

        // hr.credibility — "supported" needs an independent record; the assessment rests on the assertion's passage.
        let account = [try await f.cite("you are useless", in: c.id)]
        let cred = try await f.exercise("hr.credibility", ["assertion": "He called the team useless", "speaker": "P. Shah", "opportunityToObserve": "On the same shift",
                                                           "consistency": "Matches the chat export", "independentRecords": chat.id.uuidString,
                                                           "credibilityAssessment": "supported", "reasons": "The chat export records the words"],
                                        citing: account, broken: [(["independentRecords": ""], "independentRecords:hr.supportNeedsRecord")], in: c.id)
        #expect(await store.saveJobRecord("hr.credibility", fields: cred.fields, in: c.id, as: f.worker).unavailable?.intended == "passages:required")

        // hr.disclosure-review — what was shown and when; the question referred to a responsible reviewer, open until they answer.
        let disclosure = try await f.exercise("hr.disclosure-review", ["item": post.id.uuidString, "shownOn": "2026-05-02", "whereShown": "Public social profile",
                                                                       "sponsorshipTerms": contract.id.uuidString, "connection": "Free boots under the ambassador agreement",
                                                                       "disclosureFound": "notDisclosed", "questionReferred": "Does the post meet the advertising disclosure policy?",
                                                                       "referredTo": "Ravi"],
                                              citing: [try await f.cite("Vantor boots", in: c.id)],
                                              broken: [(["disclosureFound": "disclosed"], "disclosureWhereWhen:required"), (["referredTo": "Legal team"], "referredTo:member")], in: c.id)

        // hr.root-cause — only for a supported breach.
        let decided = try #require(await store.saveJobRecord("hr.allegations", fields: ["allegation": "Insulting language", "conduct": "Called the team useless",
            "policyVersion": "Dignity at Work v3", "periodFrom": "2026-03-04", "periodTo": "2026-03-04", "question": "Did he insult the team?", "response": "responded",
            "outcome": "substantiated", "standard": "balanceOfProbabilities", "reasoning": "Admitted; chat export"], in: c.id, as: f.worker).value)
        let pending = try #require(await store.saveJobRecord("hr.allegations", fields: ["allegation": "Undisclosed endorsement", "conduct": "Sponsored post",
            "policyVersion": "Outside activities policy 2025", "periodFrom": "2026-05-01", "periodTo": "2026-05-31", "question": "Was the connection disclosed?",
            "response": "notYetPut"], in: c.id, as: f.worker).value)
        let factors = try await f.exercise("hr.root-cause", ["breach": decided.id.uuidString, "factor": "supervision", "proposedCause": "No second supervisor on early shifts",
                                                             "mechanism": "Conduct unchecked on the shift", "sequence": "Early shifts since January",
                                                             "alternatives": "Individual conduct only", "determination": "established"],
                                           broken: [(["breach": pending.id.uuidString], "breach:hr.breachNotSupported")], in: c.id)

        // hr.corrective-actions and hr.action-review.
        let action = try await f.exercise("hr.corrective-actions", ["task": "Second supervisor on early shifts", "owner": "Joe", "dueDay": "2026-06-30",
                                                                    "status": "resolved", "basis": "Root-cause finding", "expectedEvidence": "June rosters",
                                                                    "completionEvidence": roster.id.uuidString, "approvedBy": "Asha"],
                                          broken: [(["approvedBy": ""], "approvedBy:required")], in: c.id)
        let review = try await f.exercise("hr.action-review", ["actionReviewed": action.id.uuidString, "reviewDay": "2026-07-15", "reviewedBy": "Ravi",
                                                               "evidenceInspected": "June and July rosters", "assessment": "effective", "recurrence": "noRecurrence",
                                                               "followUpConcerns": "None raised"],
                                          broken: [(["reviewDay": "2026-06-15"], "reviewDay:review.beforeDueDate")], in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(review.id, as: f.owner).value == ["Reviews: Second supervisor on early shifts — owner Joe, due 2026-06-30"])
        for r in [party, name, cred, factors, review] { #expect(await store.decideJobRecord(r.id, accept: true, note: "Reviewed", as: f.reviewer).value?.status == .accepted) }

        _ = await store.saveJobDraft("hr.credibility", record: nil, fields: ["assertion": "Second account"], in: c.id, as: f.worker)

        // The chat export corrected: the identity and the assessment citing it are marked; the first passage kept.
        _ = try await f.amend(chat, ["jkerr: you are useless, all of you (edited 4 March 14:12)", "Account jkerr belongs to employee ID 2231."], reason: "Export with edit history")
        #expect(await store.jobRecord(name.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(cred.id, revision: 1, as: f.owner).value?.citations.first?.quote == "jkerr: you are useless, all of you")
        #expect(await store.jobRecord(held.id, as: f.owner).value?.status == .draft)

        store = await f.relaunch()
        await f.reopened([party, name, held, asked, event, interview, cred, disclosure, factors, action, review], on: store)
        #expect(await store.jobDraft("hr.credibility", record: nil, in: c.id, as: f.worker).value == ["assertion": "Second account"])

        let closed = try #require(await store.closeWithJobRecord("hr.closure", fields: ["authorisedBy": "Asha", "permittedCommunications": "Outcome letters",
                                                                                         "reopenCriteria": "CCTV received", "retention": "Restricted HR file"],
                                                                 reason: "Decided", recipient: "Head of People", reopenConditions: "CCTV", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("hr.evidence-register: CCTV — requested"))
        #expect(closed.unresolved.contains { $0.hasPrefix("hr.disclosure-review: Public social profile") })
        #expect(closed.unresolved.contains { $0.hasPrefix("hr.name-resolution: D. Kerr — needs review") })
    }

    @Test("Forensic accountant (9 expansion jobs): reconcile source records → counterparty profile → match accounts and entities → trace funds → test an explanation → select a method → control failures → recovery schedule → reconcile recoveries")
    func forensicExpansion() async throws {
        let f = try await PilotFixture.make("fax"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Orion outflows to Lumen", .forensicAccountant, country: "DE", assignment: "forensicAccountant.investigativeAccounting",
                                     jurisdiction: nil, recipients: ["Audit committee"])
        let bank = try await f.source("Statement Operating 0042, September 2026", ["Opening balance 1,000,000.00 EUR", "2026-09-14 Transfer to Kappa Ltd -600,000.00 EUR",
                                                                                   "2026-09-20 Transfer to Lumen AG -100,000.00 EUR", "Closing balance 300,000.00 EUR"], in: c.id)
        let kappa = try await f.source("Statement Kappa Ltd 7781", ["Account holder Kappa Ltd, VAT DE123456789", "2026-09-14 Credit from Orion 600,000.00 EUR",
                                                                    "2026-09-15 Onward transfer to Lumen AG -550,000.00 EUR"], in: c.id)
        let register = try await f.source("Register extract Lumen AG", ["Lumen AG, registered 2025, director M. Varga."], in: c.id)
        _ = try await f.source("Invoice INV-77", ["Kappa Components Ltd, VAT DE123456789, invoice INV-77"], in: c.id)

        // fa.doc-reliability — the balances reconcile to the cent; a difference to the control total needs its explanation and stays open.
        let stmt = ["item": bank.id.uuidString, "account": "Operating 0042", "periodFrom": "2026-09-01", "periodTo": "2026-09-30",
                    "openingBalance": "1000000.00 EUR", "totalDebits": "700000.00 EUR", "totalCredits": "0.00 EUR", "closingBalance": "300000.00 EUR",
                    "controlTotal": "300000.00 EUR", "continuity": "Pages 1–3 of 3, numbered", "provenance": "Downloaded from the bank portal by the client"]
        let statement = try await f.exercise("fa.doc-reliability", stmt, broken: [
            (["closingBalance": "350000.00 EUR", "controlTotal": ""], "differenceExplanation:fa.differenceNeedsExplanation"),
            (["totalCredits": "0.00 USD"], "controlTotal:fa.currencyMismatch"), (["periodTo": "2026-08-31"], "periodTo:hr.periodOrder"),
        ], in: c.id)
        #expect(await store.jobRecordNotes(statement.id, as: f.owner).value == ["Opening − debits + credits − closing: EUR 0.00"])
        var second = stmt; second["account"] = "Kappa Ltd 7781"; second["item"] = kappa.id.uuidString; second["openingBalance"] = "0.00 EUR"
        second["totalDebits"] = "550000.00 EUR"; second["totalCredits"] = "600000.00 EUR"; second["closingBalance"] = "50000.00 EUR"; second["controlTotal"] = "40000.00 EUR"
        second["differenceExplanation"] = "Control total from the client's ledger; EUR 10,000.00 not explained yet"
        let unreconciled = try await f.exercise("fa.doc-reliability", second, in: c.id)
        #expect(CaseJobRules.isOpen(unreconciled.definition!, unreconciled.fields) && !CaseJobRules.isOpen(statement.definition!, statement.fields))

        // fa.payee-workup
        let payee = try await f.exercise("fa.payee-workup", ["name": "Lumen AG", "partyKind": "beneficiary", "registration": "Registered 2025",
                                                             "relationships": "Director M. Varga", "supportingRecords": register.id.uuidString],
                                         citing: [try await f.cite("director M. Varga", in: c.id)], broken: [(["supportingRecords": ""], "supportingRecords:required")], in: c.id)

        // fa.entity-resolution — the vendor alias matched on its VAT number, both records shown.
        let both = [try await f.cite("Account holder Kappa Ltd", .accountA, in: c.id), try await f.cite("Kappa Components Ltd, VAT", .accountB, in: c.id)]
        let entity = try await f.exercise("fa.entity-resolution", ["candidateA": "Kappa Ltd", "candidateB": "Kappa Components Ltd", "identifiersCompared": "VAT numbers",
                                                                   "independentIdentifier": "VAT DE123456789", "decision": "mergeConfirmed", "reasons": "Same VAT number",
                                                                   "ownershipChange": "None recorded"], citing: both,
                                          broken: [(["independentIdentifier": ""], "independentIdentifier:identity.independentIdentifierRequired")], in: c.id)

        // The tracing schedule rows (pilot job) the hops rest on.
        func row(_ id: String, _ day: String, _ acct: String, _ dir: String, _ amt: String, _ words: String) async throws -> CaseJobRecord {
            try #require(await store.saveJobRecord("fa.tracing-schedule", fields: ["rowID": id, "day": day, "account": acct, "direction": dir, "amount": amt,
                                                                                   "reference": id + "-ref", "purpose": "Under review"],
                                                   citing: [try await f.cite(words, in: c.id)], in: c.id, as: f.worker).value)
        }
        let r1 = try await row("R1", "2026-09-14", "Operating 0042", "debit", "600000.00 EUR", "Transfer to Kappa Ltd")
        let r2 = try await row("R2", "2026-09-14", "Kappa Ltd 7781", "credit", "600000.00 EUR", "Credit from Orion")
        let r3 = try await row("R3", "2026-09-15", "Kappa Ltd 7781", "debit", "550000.00 EUR", "Onward transfer")
        _ = try await row("R4", "2026-09-20", "Operating 0042", "debit", "100000.00 EUR", "Transfer to Lumen AG -100")

        // fa.funds-tracing — debit into credit, never the same debit twice.
        let hop1 = try await f.exercise("fa.funds-tracing", ["fromAccount": "Operating 0042", "toAccount": "Kappa Ltd 7781", "outRow": r1.id.uuidString,
                                                             "inRow": r2.id.uuidString, "tracingMethod": "specificIdentification", "lastEvidenced": "no"],
                                        broken: [(["outRow": r2.id.uuidString], "outRow:fa.outRowNotDebit"), (["inRow": r3.id.uuidString], "inRow:fa.inRowNotCredit")], in: c.id)
        #expect(await store.jobRecordNotes(hop1.id, as: f.owner).value == ["Traced into Kappa Ltd 7781: EUR 600,000.00; not yet traced: EUR 0.00"])
        #expect(await store.saveJobRecord("fa.funds-tracing", fields: hop1.fields, in: c.id, as: f.worker).unavailable?.intended == "outRow:fa.rowAlreadyTraced")
        let hop2 = try await f.exercise("fa.funds-tracing", ["fromAccount": "Kappa Ltd 7781", "toAccount": "Lumen AG", "outRow": r3.id.uuidString,
                                                             "tracingMethod": "specificIdentification", "lastEvidenced": "yes",
                                                             "gaps": "Lumen AG's own statement not obtained"], in: c.id)
        #expect(await store.jobRecordNotes(hop2.id, as: f.owner).value == ["Traced into Lumen AG: EUR 0.00; not yet traced: EUR 550,000.00"])

        // fa.analysis — an exception's alternative explanation; no result yet is open.
        let exception = try #require(await store.saveJobRecord("fa.discrepancies", fields: ["exception": "unmatchedTotal",
            "description": "Kappa ledger control total differs by EUR 10,000.00"], in: c.id, as: f.worker).value)
        let analysis = try await f.exercise("fa.analysis", ["exceptionRecord": exception.id.uuidString, "explanationKind": "timingDifference",
                                                            "test": "Compare the October opening balance"],
                                            broken: [(["result": "supported"], "reasons:required")], in: c.id)

        // fa.methods — a sample reproduced by someone other than who prepared it.
        let method = try await f.exercise("fa.methods", ["question": "Where did the September outflows go?", "method": "fullTrace", "whyThisMethod": "Few, large movements",
                                                         "inputs": [r1, r2, r3].map(\.id.uuidString).joined(separator: ","), "sample": "R1–R3",
                                                         "preparedBy": "Joe", "reproduction": "matched", "reproducedBy": "Ravi"],
                                          broken: [(["reproducedBy": "Joe"], "reproducedBy:methods.reproducedBySamePerson"), (["reproducedBy": ""], "reproducedBy:required")], in: c.id)

        // fa.root-cause — only established movements; sensitivity written down.
        let rootCause = try await f.exercise("fa.root-cause", ["controlWeakness": "Single approval for transfers above EUR 100,000", "movements": r1.id.uuidString,
                                                               "assumptionSensitivity": "If R1 was approved by two people the link fails", "proposedCause": "No dual approval",
                                                               "mechanism": "Payment released by one user", "sequence": "Rule disabled in August; R1 in September",
                                                               "alternatives": "Approval outside the system", "determination": "established"],
                                             broken: [(["movements": ""], "movements:required")], in: c.id)

        // fa.recovery and fa.recovery-review — receipts reconciled to the schedule in one currency.
        let recovery = try await f.exercise("fa.recovery", ["task": "Claim against Lumen AG", "owner": "Joe", "dueDay": "2026-12-31", "status": "acknowledged",
                                                            "basis": "Hop R3", "expectedEvidence": "Bank credit", "responsibleParty": "Lumen AG",
                                                            "expectedAmount": "550000.00 EUR"], in: c.id)
        let received = try await f.exercise("fa.recovery-review", ["actionReviewed": recovery.id.uuidString, "reviewDay": "2027-01-05", "reviewedBy": "Ravi",
                                                                   "evidenceInspected": "January statement", "assessment": "partiallyEffective", "recurrence": "noRecurrence",
                                                                   "furtherAction": "Pursue the balance", "amountReceived": "200000.00 EUR"],
                                            broken: [(["amountReceived": "200000.00 USD"], "amountReceived:fa.currencyMismatch")], in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(received.id, as: f.owner).value?.contains("Expected less received: EUR 350,000.00") == true)
        for r in [statement, entity, hop1, method] { #expect(await store.decideJobRecord(r.id, accept: true, note: "Reviewed", as: f.reviewer).value?.status == .accepted) }

        _ = await store.saveJobDraft("fa.funds-tracing", record: nil, fields: ["fromAccount": "Lumen AG"], in: c.id, as: f.worker)

        // The register extract amended: the profile citing it is marked, its first passage kept.
        _ = try await f.amend(register, ["Lumen AG, registered 2025, director M. Varga.", "Beneficial owner: J. Park."], reason: "Full extract")
        #expect(await store.jobRecord(payee.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(payee.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Lumen AG, registered 2025, director M. Varga.")

        store = await f.relaunch()
        await f.reopened([statement, unreconciled, payee, entity, hop1, hop2, analysis, method, rootCause, recovery, received], on: store)
        #expect(await store.jobDraft("fa.funds-tracing", record: nil, in: c.id, as: f.worker).value == ["fromAccount": "Lumen AG"])
        #expect(await store.jobRecordNotes(hop2.id, as: f.owner).value == ["Traced into Lumen AG: EUR 0.00; not yet traced: EUR 550,000.00"])

        let closed = try #require(await store.closeWithJobRecord("fa.closure", fields: ["signedOffBy": "Ravi", "handedOver": "Schedules", "reopenTrigger": "Lumen statement"],
                                                                 reason: "Reported", recipient: "Audit committee", reopenConditions: "New records", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("fa.doc-reliability: Kappa Ltd 7781 — open"))
        #expect(closed.unresolved.contains("fa.analysis: Compare the October opening balance — "))
    }

    @Test("Insurance SIU (9 expansion jobs): indicators and alternative explanations → claimant details → confirm party identity → prior claims → verify supporting records → plan interview or examination → cause of loss → referrals and recoveries → review referral outcomes; a reviewed identity match lets the SIU report call the identity confirmed")
    func siuExpansion() async throws {
        let f = try await PilotFixture.make("siux"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Claim 26-0042 water damage", .siu, country: "GB", assignment: "siu.investigation", jurisdiction: nil, recipients: ["Claims manager"])
        _ = try await f.source("Claim form", ["Claimant: Mara Lind, 12 Elm Road.", "Water damage from a burst pipe on 3 January 2026, kitchen ruined."], in: c.id)
        let invoice = try await f.source("Plumber invoice", ["Repair of burst pipe at 12 Elm Road, 4 January 2026, invoice 5521 from AquaFix."], in: c.id)
        _ = try await f.source("Policy register", ["Policyholder M. Lind, date of birth 1984-05-02, 12 Elm Road."], in: c.id)
        _ = try await f.source("Prior claims (local records)", ["Claim C-2024-118: water damage, 12 Elm Road, 2024-11-02."], in: c.id)
        let engineer = try await f.source("Engineer report", ["The pipe failed from corrosion.", "Damage consistent with a slow leak over weeks."], in: c.id)

        // siu.red-flags — an indicator beside its ordinary explanations, cited, open until tested.
        let flag = try await f.exercise("siu.red-flags", ["indicator": "Second water claim at the address in 14 months",
                                                          "ordinaryExplanations": "Old pipework; a genuine recurrence",
                                                          "distinguishingEvidence": "Repair records of the 2024 claim", "weight": "notYetTested"],
                                        citing: [try await f.cite("C-2024-118", in: c.id)], broken: [(["weight": "explained"], "reasons:required")], in: c.id)
        #expect(await store.saveJobRecord("siu.red-flags", fields: flag.fields, in: c.id, as: f.worker).unavailable?.intended == "passages:required")

        // siu.claimant-workup — each person's connection to the loss from a permitted record.
        let claimant = try await f.exercise("siu.claimant-workup", ["name": "Mara Lind", "partyRole": "claimant", "connectionToLoss": "Occupier of 12 Elm Road",
                                                                    "insuredProperty": "12 Elm Road", "recordBasis": "Claim form and policy register"],
                                            citing: [try await f.cite("Claimant: Mara Lind", in: c.id)], broken: [(["recordBasis": ""], "recordBasis:required")], in: c.id)

        // siu.identity — the claimant and the policyholder linked on the date of birth, by a reviewer; until then the report keeps it tentative.
        let both = [try await f.cite("Claimant: Mara Lind", .accountA, in: c.id), try await f.cite("Policyholder M. Lind", .accountB, in: c.id)]
        let identity = try await f.exercise("siu.identity", ["candidateA": "Mara Lind", "candidateB": "M. Lind", "identifiersCompared": "Address and date of birth",
                                                             "independentIdentifier": "Date of birth 1984-05-02 with the same address", "decision": "mergeConfirmed",
                                                             "reasons": "Same address and date of birth on the policy", "linksTo": "Prior claim C-2024-118"],
                                             citing: both, broken: [(["independentIdentifier": "M. Lind"], "independentIdentifier:identity.nameIsNotIdentifier")], in: c.id)
        let report = ["recipient": "Claims manager", "searchKind": "localRecords", "searchSource": "Insurer's claim system", "searchResult": "One prior claim at the address",
                      "establishedFacts": "Second water claim in 14 months", "unresolvedIndicators": "Slow leak against a burst", "alternativeExplanations": "Old pipework",
                      "identityStatus": "confirmed", "identityBasis": "Reviewed identity match (siu.identity)", "disposition": "returnToClaims"]
        #expect(await store.saveJobRecord("siu.referral-report", fields: report, in: c.id, as: f.worker).unavailable?.intended == "identityStatus:siu.identityNotDecided")
        #expect(await store.decideJobRecord(identity.id, accept: true, note: "Date of birth checked", as: f.reviewer).value?.status == .accepted)
        #expect(await store.saveJobRecord("siu.referral-report", fields: report, in: c.id, as: f.worker).value != nil, "a reviewed match is a decision")

        // siu.prior-claims — an outside search names its authority (the shared SIUSearchKind rule).
        let prior = try await f.exercise("siu.prior-claims", ["priorClaim": "C-2024-118", "lossDay": "2024-11-02", "property": "12 Elm Road", "overlap": "sameProperty",
                                                              "relevance": "Same kitchen pipework, 14 months earlier", "searchKind": "localRecords"],
                                          broken: [(["searchKind": "authorizedExternalSearch"], "authority:siu.authorityRequired")], in: c.id)

        // siu.source-vetting — a record that is not independent is confirmed with its maker; pending stays open.
        let vetting = try await f.exercise("siu.source-vetting", ["item": invoice.id.uuidString, "originality": "copy", "contemporary": "yes", "independent": "no",
                                                                  "confirmationSought": "AquaFix office", "confirmationStatus": "confirmationPending",
                                                                  "reasons": "Invoice supplied by the claimant"],
                                           broken: [(["confirmationStatus": "notSought"], "confirmationStatus:siu.confirmationNeeded")], in: c.id)

        // siu.euo-prep — an examination under oath only through an authorised professional; planned stays open.
        let euo = try await f.exercise("siu.euo-prep", ["interviewee": "Mara Lind", "topics": "Discovery of the leak", "questions": "When did you first notice water?",
                                                        "exhibits": engineer.id.uuidString, "interviewStatus": "planned", "underOath": "yes",
                                                        "authorisedProfessional": "Panel solicitor"],
                                       broken: [(["authorisedProfessional": ""], "authorisedProfessional:required")], in: c.id)

        // siu.causation — the proposed cause against the specialist evidence; not established while a link is open.
        let cause = try await f.exercise("siu.causation", ["extentOfLoss": "Kitchen floor and units", "specialistEvidence": "Engineer: corrosion, slow leak",
                                                           "proposedCause": "Sudden burst pipe", "mechanism": "Pipe split under pressure", "sequence": "Burst 3 January, repair 4 January",
                                                           "alternatives": "Slow leak over weeks", "determination": "notEstablished"],
                                         citing: [try await f.cite("slow leak over weeks", .contradicts, in: c.id)],
                                         broken: [(["determination": "established", "unresolvedLinks": "Age of the water staining"], "determination:causal.unresolvedLinks")], in: c.id)

        // siu.recovery-actions and siu.action-review — approved, acknowledged on a date; the actual recovery reconciled.
        let recovery = try await f.exercise("siu.recovery-actions", ["task": "Recovery request to AquaFix's insurer", "owner": "Joe", "dueDay": "2026-04-30",
                                                                     "status": "acknowledged", "basis": "Faulty earlier repair", "expectedEvidence": "Payment received",
                                                                     "actionKind": "recoveryRequest", "sentTo": "AquaFix's liability insurer", "approvedBy": "Asha",
                                                                     "acknowledgedOn": "2026-03-02", "expectedAmount": "4000.00 EUR"],
                                            broken: [(["acknowledgedOn": ""], "acknowledgedOn:required"), (["approvedBy": "Claims desk"], "approvedBy:member")], in: c.id)
        let outcome = try await f.exercise("siu.action-review", ["actionReviewed": recovery.id.uuidString, "reviewDay": "2026-05-10", "reviewedBy": "Ravi",
                                                                 "evidenceInspected": "Remittance of 5 May", "assessment": "partiallyEffective", "recurrence": "noRecurrence",
                                                                 "furtherAction": "Chase the balance", "referralResponse": "Liability accepted in part",
                                                                 "amountReceived": "2500.00 EUR", "assessmentChanged": "yes",
                                                                 "fileUpdate": "Engineer's slow-leak finding added to the red-flag worksheet"],
                                         broken: [(["amountReceived": "2500.00 USD"], "amountReceived:fa.currencyMismatch"), (["fileUpdate": ""], "fileUpdate:required")],
                                         in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(outcome.id, as: f.owner).value == ["Reviews: Recovery request to AquaFix's insurer — owner Joe, due 2026-04-30",
                                                                              "Expected less received: EUR 1,500.00"])

        _ = await store.saveJobDraft("siu.red-flags", record: nil, fields: ["indicator": "Late notification"], in: c.id, as: f.worker)

        // The engineer's report amended: the cause assessment citing it is marked; its first passage kept.
        _ = try await f.amend(engineer, ["The pipe failed from corrosion.", "Damage consistent with a slow leak over weeks.", "Addendum: staining at least six weeks old."],
                              reason: "Engineer's addendum")
        #expect(await store.jobRecord(cause.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(cause.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Damage consistent with a slow leak over weeks.")
        #expect(await store.jobRecord(identity.id, as: f.owner).value?.status == .accepted, "records that do not cite it are untouched")

        store = await f.relaunch()
        await f.reopened([flag, claimant, identity, prior, vetting, euo, cause, recovery, outcome], on: store)
        #expect(await store.jobDraft("siu.red-flags", record: nil, in: c.id, as: f.worker).value == ["indicator": "Late notification"])

        let closed = try #require(await store.closeWithJobRecord("siu.closure", fields: ["disposition": "returnToClaims", "authorisedBy": "Asha",
                                                                                          "retention": "SIU file", "reopenTrigger": "AquaFix confirms the invoice"],
                                                                 reason: "Returned to claims", recipient: "Claims manager", reopenConditions: "New evidence", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("siu.red-flags: Second water claim at the address in 14 months — notYetTested"))
        #expect(closed.unresolved.contains("siu.source-vetting: Invoice supplied by the claimant — confirmationPending"))
        #expect(closed.unresolved.contains("siu.euo-prep: Mara Lind — planned"))
        #expect(closed.unresolved.contains { $0.hasPrefix("siu.causation: Sudden burst pipe — needs review") })
    }

    @Test("Journalist (14 expansion jobs): sources and contacts → identity and affiliation → source knowledge → interview plan → transcript against recording → reporting data → story chronology → test the premise → causal claim → reporting still to do → editorial decision → corrections log → issue a correction → check corrected versions; a protected source is never named and nothing is published while a paragraph must be checked again")
    func journalistExpansion() async throws {
        let f = try await PilotFixture.make("jrnx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Harbour authority contracts", .journalist, country: "GB", assignment: "journalist.investigativeReporting",
                                     jurisdiction: nil, recipients: ["Night editor"])
        let t0 = Date(timeIntervalSince1970: 1_790_000_000)
        let interview = try await f.source("Interview recording transcript — source A", ["00:01 I saw the director sign the contract himself.",
                                                                                         "00:45 It was signed in 2024.", "01:10 Prices went up after that."], in: c.id)
        let register = try await f.source("Harbour contract register 2024–2026", ["296 contracts awarded; 37 without advertisement; 41 to Rao Marine."], in: c.id)
        _ = try await f.source("Companies register — Rao Marine", ["Director: Kiran Rao, director number 0981.", "Kiran Rao sits on the harbour authority board."], in: c.id)
        _ = try await f.source("Board minutes", ["Director K. Rao (director number 0981) declared no interest.", "Contract signed on the morning of 3 March 2025."], in: c.id)

        // The pilot's records the expansion links to: the protected source, a claim, a paragraph and the filed package.
        let vault = try #require(await store.saveJobRecord("jrn.source-vault", fields: ["item": interview.id.uuidString, "identity": "Meera Iyer",
            "permission": "confidential", "publicAttribution": "a former finance officer", "attributionAgreement": "Not to be named."],
            in: c.id, as: f.worker, at: t0).value)
        let claim = try #require(await store.saveJobRecord("jrn.claim-board", fields: ["claim": "The director signed the contract himself.",
            "verification": "partiallyVerified", "owner": "Joe", "framedAsAlleged": "yes"], citing: [try await f.cite("sign the contract", in: c.id)],
            in: c.id, as: f.worker, at: t0).value)
        let paragraph = ["paragraph": "¶3", "sentence": "The director is alleged to have signed the contract himself.", "verification": "partiallyVerified",
                         "framedAsAlleged": "yes", "claims": claim.id.uuidString]
        let para = try #require(await store.saveJobRecord("jrn.fact-verification", fields: paragraph, in: c.id, as: f.worker, at: t0).value)
        let pkg = try #require(await store.saveJobRecord("jrn.publication-package", fields: ["recipient": "Night editor", "draft": "Harbour contracts draft",
            "attributionNotes": "Source A: a former finance officer.", "paragraphs": para.id.uuidString], in: c.id, as: f.worker, at: t0).value)

        // jrn.source-map — the protected source appears only under the agreed description; a suggested link stays open.
        let map = try await f.exercise("jrn.source-map", ["name": "a former finance officer", "sourceRole": "firsthandSource", "relationship": "Saw the contract signed",
                                                          "connectedTo": "Finance department", "relationshipStatus": "suggested", "source": vault.id.uuidString],
                                       citing: [try await f.cite("sign the contract", in: c.id)],
                                       broken: [(["name": "Meera Iyer, finance"], "name:jrn.mapNamesProtectedSource")], in: c.id)
        #expect(CaseJobRules.isOpen(map.definition!, map.fields), "a suggested relationship waits for review")

        // jrn.whos-who — both records shown; a name is not an identifier; the reviewed match is reversed by a new revision.
        let both = [try await f.cite("Director: Kiran Rao", .accountA, in: c.id), try await f.cite("Director K. Rao", .accountB, in: c.id)]
        var who = ["candidateA": "Kiran Rao", "candidateB": "Director K. Rao", "identifiersCompared": "Director number in the register and the minutes",
                   "independentIdentifier": "Director number 0981", "decision": "mergeConfirmed", "reasons": "Same director number",
                   "affiliation": "Harbour authority board; director of Rao Marine", "affiliationSource": "Companies register"]
        let whos = try await f.exercise("jrn.whos-who", who, citing: both,
                                        broken: [(["independentIdentifier": "Kiran Rao"], "independentIdentifier:identity.nameIsNotIdentifier"),
                                                 (["affiliationSource": ""], "affiliationSource:required")], in: c.id)
        #expect(await store.decideJobRecord(whos.id, accept: true, note: "Number checked", as: f.reviewer).value?.status == .accepted)
        who["decision"] = "mergeReversed"; who["reasons"] = "The minutes' number was a typing error"
        let reversed = try #require(await store.saveJobRecord("jrn.whos-who", fields: who, citing: both, revising: whos.id, in: c.id, as: f.worker).value)
        #expect(reversed.revision == 2)
        #expect(await store.jobRecord(whos.id, revision: 1, as: f.owner).value?.fields["decision"] == "mergeConfirmed", "the reversed match is kept")

        // jrn.source-reliability — how the source knows; a possibly shared origin stays open.
        let reliability = try await f.exercise("jrn.source-reliability", ["source": vault.id.uuidString, "fact": "The director signed the contract",
                                                                          "knowledgeBasis": "sawOrHeard", "incentives": "Left after a dispute with the director",
                                                                          "sharedOrigin": "originUnknown", "reasons": "Present at the signing"],
                                               citing: [try await f.cite("sign the contract", in: c.id)],
                                               broken: [(["sharedOrigin": "sharedOrigin"], "originNote:required"), (["knowledgeBasis": "toldBySomeone"], "toldBy:required")],
                                               in: c.id)
        #expect(CaseJobRules.isOpen(reliability.definition!, reliability.fields), "a possibly shared origin stays open")

        // jrn.interview-plan — agreed terms; an unanswered point needs a next action and stays open.
        let plan = try await f.exercise("jrn.interview-plan", ["interviewee": "Former finance officer", "topics": "The signing", "questions": "Who was in the room?",
                                                               "exhibits": interview.id.uuidString, "interviewStatus": "conducted", "conductedOn": "2026-09-10",
                                                               "responses": "The director and the chief executive", "agreedTerms": "confidential",
                                                               "unansweredPoints": "Who approved the payment", "nextAction": "Ask the chief executive's office"],
                                        broken: [(["nextAction": ""], "nextAction:jrn.unansweredNeedsNextAction"), (["responses": ""], "responses:required")], in: c.id)

        // jrn.transcript — the wording as it was kept beside the correction, at its timecode.
        let transcript = try await f.exercise("jrn.transcript", ["recording": interview.id.uuidString, "timecode": "00:45", "speakerAttribution": "Source A",
                                                                 "before": "It was signed in 2023.", "after": "It was signed in 2024.", "correctionKind": "numberCorrection",
                                                                 "checkedAgainstRecording": "yes", "reasons": "Year misheard in the first transcript"],
                                              citing: [try await f.cite("signed in 2024", in: c.id)],
                                              broken: [(["after": "It was signed in 2023."], "after:correction.unchanged")], in: c.id)

        // jrn.data-desk — the share worked out again; a stated figure that does not match keeps the row open.
        var row = ["figure": "Contracts not advertised", "dataset": "Harbour contract register 2024–2026", "item": register.id.uuidString,
                   "definition": "Awarded without public advertisement", "numerator": "37", "denominator": "296", "exclusions": "Emergency repairs",
                   "statedPercent": "12.5", "workings": "37 of 296 awarded contracts"]
        let share = try await f.exercise("jrn.data-desk", row, broken: [(["denominator": "0"], "denominator:jrn.denominatorZero"),
                                                                        (["numerator": "about 37"], "numerator:jrn.notANumber")], in: c.id)
        #expect(await store.jobRecordNotes(share.id, as: f.owner).value == ["Worked out: 37 ÷ 296 = 12.50 %"])
        row["figure"] = "Share to Rao Marine"; row["numerator"] = "41"; row["statedPercent"] = "14.2"
        let rao = try await f.exercise("jrn.data-desk", row, in: c.id)
        #expect(await store.jobRecordNotes(rao.id, as: f.owner).value == ["Worked out: 41 ÷ 296 = 13.85 %", "The stated figure (14.2 %) does not match."])

        // jrn.chronology — nobody knew before the event; a disputed time is open.
        let tick = try await f.exercise("jrn.chronology", ["event": "Contract signed", "dateAsWritten": "the morning of 3 March 2025", "day": "2025-03-03",
                                                           "certainty": "approximate", "timeZone": "Europe/London", "actor": "Chief executive",
                                                           "couldHaveKnownOn": "2025-03-03", "timeDisputed": "yes", "disputedBy": "Press office says afternoon"],
                                        citing: [try await f.cite("morning of 3 March", in: c.id)],
                                        broken: [(["couldHaveKnownOn": "2025-03-01"], "couldHaveKnownOn:jrn.knewBeforeEvent"), (["disputedBy": ""], "disputedBy:required")],
                                        in: c.id)

        // jrn.methods — a conclusion from outside the original source chain.
        let premise = try await f.exercise("jrn.methods", ["question": "Who signed the contract?", "method": "alternateAccounts",
                                                           "whyThisMethod": "Two accounts of the signing", "accounts": "Source A: the director; press office: the chief executive",
                                                           "outsideEvidence": register.id.uuidString, "conclusion": "The director signed as a witness"],
                                           broken: [(["outsideEvidence": ""], "outsideEvidence:jrn.outsideChainOrLimits")], in: c.id)

        // jrn.causal — only timing established: never "established", and the wording is narrowed.
        let causal = try await f.exercise("jrn.causal", ["draftWording": "The contract caused the price rise", "onlyTiming": "yes",
                                                         "narrowedWording": "Prices rose after the contract was signed", "proposedCause": "The contract terms",
                                                         "mechanism": "Fees passed on to users", "sequence": "Signed March 2025; prices up April 2025",
                                                         "alternatives": "Fuel costs", "determination": "notEstablished"],
                                          citing: [try await f.cite("Prices went up", in: c.id)],
                                          broken: [(["determination": "established"], "determination:jrn.timingNotCause"),
                                                   (["narrowedWording": "The contract caused the price rise"], "narrowedWording:jrn.wordingNotNarrowed")], in: c.id)

        // jrn.reporting-gap — an owner in the case; a qualified claim keeps its qualified wording.
        let gap = try await f.exercise("jrn.reporting-gap", ["question": "Who approved the payment?", "claims": claim.id.uuidString, "owner": "Joe",
                                                             "dueDay": "2026-10-01", "opposingOrMissing": "No approval record", "nextAction": "Request the approval log",
                                                             "gapOutcome": "qualified", "qualifiedWording": "It is not known who approved the payment"],
                                       broken: [(["qualifiedWording": ""], "qualifiedWording:required"), (["owner": "News desk"], "owner:member")], in: c.id)

        // jrn.publication — held first; a reply received since the paragraph stops "publish" until the paragraph is revised.
        var decision = ["story": "Harbour contracts", "package": pkg.id.uuidString, "editor": "Ravi", "verificationWeighed": "Two sources and the register",
                        "publicInterest": "Public money", "sourceSafety": "Source A described only", "publicationDecision": "hold",
                        "reasons": "Waiting for the director's reply", "reopenTrigger": "The reply arrives"]
        let held = try await f.exercise("jrn.publication", decision, broken: [(["reopenTrigger": ""], "reopenTrigger:required")], in: c.id)
        _ = try #require(await store.saveJobRecord("jrn.right-of-reply", fields: ["party": "The director", "allegationsPut": "That he signed himself.",
            "claims": claim.id.uuidString, "sentDay": "2026-09-20", "replyBy": "2026-09-23", "contactAttempts": "Email 20 Sep", "outcome": "replied",
            "reply": "I signed only as a witness.", "replyDay": "2026-09-22"], in: c.id, as: f.worker, at: t0.addingTimeInterval(3600)).value)
        decision["publicationDecision"] = "publish"; decision["reasons"] = "Reply included"; decision["publishedVersion"] = "Web v1, 2026-10-02 06:00"
        decision["reopenTrigger"] = nil
        #expect(await store.saveJobRecord("jrn.publication", fields: decision, in: c.id, as: f.worker).unavailable?.intended == "package:jrn.publishWithParagraphToRecheck")
        var revised = paragraph; revised["sentence"] = paragraph["sentence"]! + " He says he signed only as a witness."; revised["verification"] = "disputed"
        _ = try #require(await store.saveJobRecord("jrn.fact-verification", fields: revised, revising: para.id, in: c.id, as: f.worker, at: t0.addingTimeInterval(7200)).value)
        let published = try await f.exercise("jrn.publication", decision, broken: [(["publishedVersion": ""], "publishedVersion:required")], in: c.id)

        // jrn.correction-history — against the published version only.
        var challenge = ["publication": published.id.uuidString, "challenge": "The contract was signed in the afternoon", "raisedBy": "Press office",
                         "raisedOn": "2026-10-03", "errorStatus": "verifiedError", "material": "no", "reasons": "Minutes confirm the afternoon"]
        let error = try await f.exercise("jrn.correction-history", challenge, broken: [(["publication": held.id.uuidString], "publication:jrn.notPublished"),
                                                                                       (["material": ""], "material:required")], in: c.id)
        #expect(await store.jobRecordNotes(error.id, as: f.owner).value == ["Against the published version: Web v1, 2026-10-02 06:00"])
        challenge["challenge"] = "Rao Marine is not a harbour contractor"; challenge["errorStatus"] = "notAnError"; challenge["material"] = nil
        challenge["reasons"] = "The register lists 41 contracts"
        let rejected = try await f.exercise("jrn.correction-history", challenge, in: c.id)

        // jrn.correction-actions and jrn.correction-review — only a verified error is corrected; the review closes only an effective one.
        let fix = try await f.exercise("jrn.correction-actions", ["task": "Correct the signing time", "owner": "Joe", "dueDay": "2026-10-05", "status": "resolved",
                                                                  "basis": "Board minutes", "expectedEvidence": "Corrected web version", "completionEvidence": register.id.uuidString,
                                                                  "error": error.id.uuidString, "correctionText": "The contract was signed in the afternoon",
                                                                  "affectedVersions": "Web v1; newsletter", "readersTold": "Correction note under the story"],
                                       broken: [(["error": rejected.id.uuidString], "error:jrn.correctionWithoutVerifiedError"), (["readersTold": ""], "readersTold:required")],
                                       in: c.id)
        let check = try await f.exercise("jrn.correction-review", ["actionReviewed": fix.id.uuidString, "reviewDay": "2026-10-09", "reviewedBy": "Ravi",
                                                                   "evidenceInspected": "Web v2 and the newsletter archive", "assessment": "effective",
                                                                   "recurrence": "noRecurrence", "channelsChecked": "Web, newsletter, syndication feed",
                                                                   "issueOutcome": "closeIssue"],
                                         broken: [(["assessment": "partiallyEffective", "furtherAction": "Fix the feed", "missedChannels": "Syndication feed"],
                                                   "issueOutcome:jrn.closeNeedsEffective"), (["reviewedBy": "Joe"], "reviewedBy:review.notIndependent")],
                                         in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(check.id, as: f.owner).value == ["Reviews: Correct the signing time — owner Joe, due 2026-10-05"])

        _ = await store.saveJobDraft("jrn.reporting-gap", record: nil, fields: ["question": "Was the tender advertised abroad?"], in: c.id, as: f.worker)

        // The corrected recording transcript: the transcript row citing it is marked; its first passage kept.
        _ = try await f.amend(interview, ["00:01 I saw the director sign the contract himself.", "00:45 It was signed in 2024.", "01:10 Prices went up after that.",
                                          "01:30 Speaker B: that was the chief executive."], reason: "Second speaker identified")
        #expect(await store.jobRecord(transcript.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(transcript.id, revision: 1, as: f.owner).value?.citations.first?.quote == "00:45 It was signed in 2024.")
        #expect(await store.jobRecord(share.id, as: f.owner).value?.status == .draft, "records that do not cite it are untouched")

        store = await f.relaunch()
        await f.reopened([map, reversed, reliability, plan, transcript, share, rao, tick, premise, causal, gap, held, published, error, rejected, fix, check], on: store)
        #expect(await store.jobDraft("jrn.reporting-gap", record: nil, in: c.id, as: f.worker).value == ["question": "Was the tender advertised abroad?"])
        #expect(await store.jobRecord(vault.id, as: f.viewer).value?.fields["identity"] == nil, "a viewer never sees the protected identity")

        let open = try #require(await store.closeCase(c.id, reason: "Published and corrected", recipient: "Night editor", reopenConditions: "A new challenge",
                                                      as: f.owner).value?.unresolved)
        // The map and the reliability assessment cite the amended recording: looked at again first.
        #expect(open.contains("jrn.source-map: a former finance officer — needs review"))
        #expect(open.contains("jrn.source-reliability: The director signed the contract — needs review"))
        #expect(open.contains("jrn.interview-plan: Former finance officer — open"))
        #expect(open.contains("jrn.data-desk: Share to Rao Marine — open"))
        #expect(open.contains("jrn.chronology: Contract signed — yes"))
        #expect(open.contains("jrn.publication: Harbour contracts — hold"))
        #expect(open.contains { $0.hasPrefix("jrn.transcript: 00:45 — needs review") })
    }

    @Test("Researcher / historian (12 expansion jobs): selection and exclusion log → source criticism → name and place authorities → extract and code → methods → chronology and periodisation → collective biography → alternative reconstructions → causation → annotated edition → errata → effects of corrections; the edition is issued with each folio's shelf mark and stopped while a transcription in it must be checked again")
    func researcherExpansion() async throws {
        let f = try await PilotFixture.make("resx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Calcutta port petitions, 1857", .researcher, country: "IN", assignment: "researcher.archival", jurisdiction: nil,
                                     recipients: ["Journal editor"])
        let folio = try await f.source("Folio 12r — petition draft", ["Wee the undersign'd merchants of the port", "humbly pray that the duty be remitted"], in: c.id)
        let copy = try await f.source("Fair copy, folio 14r", ["We the undersigned merchants of the port humbly pray that the duty be remitted"], in: c.id)
        let letters = try await f.source("Port letters 1857", ["Collector R. Hughes to the Board, 9 March 1857: the petition was received.",
                                                               "Duty receipts fell from 4,200 to 3,100 rupees in 1857.", "R. Hewes, Collector, Calcutta."], in: c.id)

        // The pilot's archival reference and transcription the expansion links to.
        let ref = try #require(await store.saveJobRecord("res.metadata", fields: ["item": folio.id.uuidString, "creator": "Unknown clerk",
            "repository": "West Bengal State Archives", "shelfMark": "BoR/Cus/1857/4", "folio": "12r", "dateAsWritten": "the 3d day of March 1857",
            "language": "en", "provenance": "Board of Revenue transfer, 1902"], in: c.id, as: f.worker).value)
        let tr = ["reference": ref.id.uuidString, "folio": "12r", "transcription": "Wee the undersign'd merchants of the port humbly pray that the duty be remitted"]
        let t1 = try #require(await store.saveJobRecord("res.transcription", fields: tr, citing: [try await f.cite("undersign", in: c.id)], in: c.id, as: f.worker).value)
        let cat = try #require(await store.saveJobRecord("res.corpus-catalogue", fields: ["collection": "Board of Revenue, Customs", "repository": "West Bengal State Archives",
            "kind": "archive", "accessLimits": "Reading room only"], in: c.id, as: f.worker).value)

        // res.screening — the tally is worked out from the log; an exclusion says why; an item not yet screened is open.
        let s1 = try await f.exercise("res.screening", ["screenedItem": "Petition draft, folio 12r", "catalogue": cat.id.uuidString, "item": folio.id.uuidString,
                                                        "inclusionRule": "Drafts and fair copies", "screeningDecision": "included"], in: c.id)
        let s2 = try await f.exercise("res.screening", ["screenedItem": "Customs ledger 1857", "inclusionRule": "Drafts and fair copies", "screeningDecision": "excluded",
                                                        "reasons": "An account book, not a draft"], broken: [(["reasons": ""], "reasons:required")], in: c.id)
        let s3 = try await f.exercise("res.screening", ["screenedItem": "1856 volume", "inclusionRule": "Drafts and fair copies", "screeningDecision": "inaccessible",
                                                        "reasons": "Missing from the volume series", "accessAttempt": "Asked the archivist on 2 June"],
                                      broken: [(["accessAttempt": ""], "accessAttempt:required")], in: c.id)
        let s4 = try await f.exercise("res.screening", ["screenedItem": "Port letters 1857", "inclusionRule": "Drafts and fair copies", "screeningDecision": "pendingScreening"],
                                      in: c.id)
        #expect(await store.jobRecordNotes(s1.id, as: f.owner).value == ["Screened so far: 1 included, 1 excluded, 1 inaccessible, 1 waiting"])

        // res.source-criticism — the fair copy copied from the draft (not from itself), revised later.
        let crit = try await f.exercise("res.source-criticism", ["item": copy.id.uuidString, "producedBy": "Board clerk", "producedFor": "The Board of Revenue",
                                                                 "producedWhen": "March 1857", "sourcePurpose": "Submission copy of the petition",
                                                                 "copiedFrom": folio.id.uuidString, "laterRevision": "yes", "revisionNote": "Spelling normalised",
                                                                 "reasons": "Same wording; corrected spelling"],
                                        broken: [(["copiedFrom": copy.id.uuidString], "copiedFrom:res.copiedFromItself"), (["revisionNote": ""], "revisionNote:required")],
                                        in: c.id)

        // res.authority-control — two spellings of the collector, both records shown; a name is not an identifier; a proposal stays separate.
        let both = [try await f.cite("Collector R. Hughes", .accountA, in: c.id), try await f.cite("R. Hewes, Collector", .accountB, in: c.id)]
        let authority = try await f.exercise("res.authority-control", ["candidateA": "R. Hughes", "candidateB": "R. Hewes",
                                                                       "identifiersCompared": "Office and year in both letters", "decision": "mergeProposed",
                                                                       "reasons": "Same office in 1857; spelling varies", "authorityKind": "personName",
                                                                       "preferredForm": "Hughes, R. (Collector of Calcutta, fl. 1857)", "variantForms": "Hewes"],
                                             citing: both, broken: [(["decision": "mergeConfirmed"], "independentIdentifier:identity.independentIdentifierRequired"),
                                                                    (["preferredForm": ""], "preferredForm:required")], in: c.id)

        // res.extraction — a reported result linked to its data, or the gap open.
        let coded = try await f.exercise("res.extraction", ["codingTable": "Petition grievances", "code": "DUTY-RELIEF", "observation": "Asks for the duty to be remitted",
                                                            "sourceTranscription": t1.id.uuidString, "reportedResult": "Receipts fell after the petition",
                                                            "linkStatus": "linkedToData", "supportingData": letters.id.uuidString],
                                          citing: [try await f.cite("duty be remitted", in: c.id)],
                                          broken: [(["linkStatus": "noReportedResult", "supportingData": ""], "linkStatus:res.resultNeedsLink"),
                                                   (["supportingData": ""], "supportingData:required")], in: c.id)

        // res.methods — a rerun only where permissions were checked; a differing rerun records its discrepancies.
        let method = try await f.exercise("res.methods", ["question": "Did receipts fall after the petition?", "method": "reproduction",
                                                          "whyThisMethod": "An earlier article reports the fall", "inputs": coded.id.uuidString, "permissionsChecked": "yes",
                                                          "rerunResult": "differed", "discrepancies": "The article gives 3,000 rupees; the letters give 3,100"],
                                          broken: [(["permissionsChecked": "no"], "permissionsChecked:res.rerunWithoutPermission"),
                                                   (["rerunResult": ""], "rerunResult:required"), (["discrepancies": ""], "discrepancies:required")], in: c.id)

        // res.chronology — the event apart from its later description; a period boundary justified.
        let event = try await f.exercise("res.chronology", ["event": "Petition received by the Board", "dateAsWritten": "9 March 1857", "day": "1857-03-09",
                                                            "certainty": "exact", "timeZone": "Asia/Kolkata", "describedOn": "1857-03-09", "describedBy": "Collector R. Hughes",
                                                            "periodBoundary": "yes", "boundaryJustification": "Duty policy changes after the petition"],
                                         citing: [try await f.cite("petition was received", in: c.id)],
                                         broken: [(["describedOn": "1857-03-01"], "describedOn:chron.describedBeforeEvent"),
                                                  (["boundaryJustification": ""], "boundaryJustification:required")], in: c.id)

        // res.prosopography — comparable biographies counted per group; a suggested relationship open.
        let p1 = try await f.exercise("res.prosopography", ["name": "R. Hughes", "group": "Customs officers 1857", "role": "Collector",
                                                            "comparableAttributes": "Office, years in post, correspondence", "relationshipStatus": "established",
                                                            "selectionBias": "Only officers whose letters survive"],
                                      citing: [try await f.cite("Collector R. Hughes", in: c.id)], broken: [(["selectionBias": ""], "selectionBias:required")], in: c.id)
        let p2 = try await f.exercise("res.prosopography", ["name": "Unknown clerk", "group": "Customs officers 1857", "role": "Clerk",
                                                            "comparableAttributes": "Hand, office", "relationships": "Wrote for the Collector?",
                                                            "relationshipStatus": "suggested", "selectionBias": "Only officers whose letters survive"],
                                      citing: [try await f.cite("undersign", in: c.id)], in: c.id)
        #expect(await store.jobRecordNotes(p2.id, as: f.owner).value == ["Group Customs officers 1857: 2 people recorded"])

        // res.alternative — open until tested; a tested reconstruction gives its reasons.
        let alt = try await f.exercise("res.alternative", ["question": "Who drafted the petition?", "reconstruction": "The Collector's clerk drafted it",
                                                           "distinguishingEvidence": "The clerk's hand in other petitions", "testResult": "notYetTested"],
                                       citing: [try await f.cite("undersign", in: c.id)], broken: [(["testResult": "weakened"], "reasons:required")], in: c.id)

        // res.causal — causes with contextual conditions, confounders and the limits of inference.
        let cause = try await f.exercise("res.causal", ["proposedCause": "The petition led to lower duty", "mechanism": "Board remitted part of the duty",
                                                        "sequence": "Petition March 1857; receipts fell in 1857", "alternatives": "Trade fell in 1857",
                                                        "contextualConditions": "The 1857 uprising", "confounders": "Lower trade volumes",
                                                        "limitsOfInference": "No Board minute on the remission survives", "determination": "inconclusive",
                                                        "whereEvidenceRunsOut": "The Board's decision is not in the series"],
                                        citing: [try await f.cite("Duty receipts fell", in: c.id)],
                                        broken: [(["whereEvidenceRunsOut": ""], "whereEvidenceRunsOut:required")], in: c.id)

        // res.edition — issued with each folio's shelf mark.
        let ed = ["recipient": "Journal editor", "editionKind": "annotatedEdition", "methods": "Diplomatic transcription; interventions noted",
                  "editedTranscriptions": t1.id.uuidString, "sourceNotes": "Folio 12r, draft hand", "counterevidence": "The fair copy is in another hand",
                  "openQuestions": "Who drafted it"]
        let edition = try await f.exercise("res.edition", ed, broken: [(["editedTranscriptions": cat.id.uuidString], "editedTranscriptions:notInCase")], in: c.id)
        for r in [t1, edition] { _ = await store.decideJobRecord(r.id, accept: true, note: "Checked against the folio", as: f.reviewer) }
        let draft = CaseReportDraft(recipient: "Journal editor", language: "en", template: "res.edition", findingIDs: [], jobRecordIDs: [edition.id])
        let (issue1, text1, check1) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(check1.passed && text1.contains(PilotFixture.flat("Folio 12r — shelf mark BoR/Cus/1857/4")))
        #expect(issue1.receipt?.findings.contains(CaseReportFindingRef(id: edition.id, revision: 1)) == true)

        // res.errata and res.errata-review — the issued reading kept beside the correction; effective only once linked passages are updated.
        let erratum = try await f.exercise("res.errata", ["task": "Correct the reading of line 1", "owner": "Joe", "dueDay": "2026-07-01", "status": "resolved",
                                                          "basis": "Better image of 12r", "expectedEvidence": "Revised transcription", "completionEvidence": folio.id.uuidString,
                                                          "edition": edition.id.uuidString, "issuedVersion": "Version 1", "correctionKind": "correctedReading",
                                                          "before": "undersign'd", "after": "undersigned"],
                                           broken: [(["after": "undersign'd"], "after:correction.unchanged"), (["completionEvidence": ""], "completionEvidence:required")],
                                           in: c.id)
        let effect = try await f.exercise("res.errata-review", ["actionReviewed": erratum.id.uuidString, "reviewDay": "2026-07-05", "reviewedBy": "Ravi",
                                                                "evidenceInspected": "Transcription revision 2 and the edition annotations", "assessment": "effective",
                                                                "recurrence": "noRecurrence", "affects": "annotations", "linkedPassagesUpdated": "yes",
                                                                "updateNote": "Annotation 3 revised"],
                                          broken: [(["linkedPassagesUpdated": "no", "updateNote": ""], "linkedPassagesUpdated:res.passagesNotUpdated"),
                                                   (["reviewedBy": "Joe"], "reviewedBy:review.notIndependent")], in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(effect.id, as: f.owner).value == ["Reviews: Correct the reading of line 1 — owner Joe, due 2026-07-01"])

        _ = await store.saveJobDraft("res.alternative", record: nil, fields: ["question": "Was there a second draft?"], in: c.id, as: f.worker)

        // The amended folio: the transcription is marked, so the edition cannot be reissued until it is looked at again.
        _ = try await f.amend(folio, ["Wee the undersigned merchants of the port", "humbly pray that the duty be remitted"], reason: "Better image of 12r")
        #expect(await store.jobRecord(t1.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(alt.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Wee the undersign'd merchants of the port")
        #expect(try #require(await store.previewReport(draft, in: c.id, as: f.owner).value).problems.contains(.professional("res.transcriptionNeedsReview")))
        var tr2 = tr; tr2["transcription"] = "Wee the undersigned merchants of the port humbly pray that the duty be remitted"
        let t2 = try #require(await store.saveJobRecord("res.transcription", fields: tr2, citing: [try await f.cite("undersigned merchants", in: c.id)],
                                                        revising: t1.id, in: c.id, as: f.worker).value)
        _ = await store.decideJobRecord(t2.id, accept: true, note: "Re-read", as: f.reviewer)
        let (issue2, text2, _) = try await f.issueAndRead(draft, in: c.id, on: store)
        #expect(issue2.version == issue1.version + 1 && text2.contains(PilotFixture.flat("Folio 12r — shelf mark BoR/Cus/1857/4")))

        store = await f.relaunch()
        await f.reopened([s1, s2, s3, s4, crit, authority, coded, method, event, p1, p2, alt, cause, edition, erratum, effect], on: store)
        #expect(await store.jobDraft("res.alternative", record: nil, in: c.id, as: f.worker).value == ["question": "Was there a second draft?"])

        let closing = ["corpusDescription": "Board of Revenue customs volumes 1855–1858", "permittedMaterials": "Transcriptions only", "searchLog": "res.ask records",
                       "issuedWork": "Edition v2 to the journal", "reopenTrigger": "The 1856 volume is found"]
        let closed = try #require(await store.closeWithJobRecord("res.matter-closure", fields: closing, reason: "Edition issued", recipient: "Journal editor",
                                                                 reopenConditions: "The 1856 volume is found", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("res.screening: Port letters 1857 — pendingScreening"))
        #expect(closed.unresolved.contains("res.authority-control: R. Hughes — mergeProposed"))
        #expect(closed.unresolved.contains { $0.hasPrefix("res.alternative: The Collector's clerk drafted it — needs review") }, "it cites the amended folio")
        #expect(closed.unresolved.contains { $0.hasPrefix("res.prosopography: Unknown clerk — needs review") })
        #expect(closed.unresolved.contains("res.methods: Did receipts fall after the petition? — "))
    }
    @Test("Genealogist (8 expansion jobs): person profile → evaluate a source → family relationships and timeline → correlate evidence → search strategy → migration → next searches → review the proof conclusion; tradition stays attributed, a mistaken match is separated again, an event after a recorded death is refused, a question with a conflict or search gap stays unresolved")
    func genealogistExpansion() async throws {
        let f = try await PilotFixture.make("genx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Parentage of John Hale (b. c. 1842)", .genealogist, country: "GB", assignment: "genealogist.relationship",
                                     jurisdiction: "GB-WLS", recipients: ["Client"])
        let census = try await f.source("1851 census, Newport, folio 14", ["John Hale, son, 9, scholar, born Mon. Newport", "Thomas Hale, head, 41, collier"], in: c.id)
        let bap = try await f.source("Llanover baptism register 1842", ["1842 March 6 John son of Thomas and Ann Hale, collier"], in: c.id)
        let death = try await f.source("Death certificate 1891", ["1891 May 2 John Hale, 49, collier, Glamorgan; informant Mary Hale, widow"], in: c.id)
        let letter = try await f.source("Letter of Thomas Hale 1860", ["We go to Merthyr for the iron works pay better"], in: c.id)
        let wages = try await f.source("Dowlais works wage book 1860", ["Dowlais works, 1860: colliers paid four shillings a day"], in: c.id)

        // The pilot's question, a logged search, the citations and a conflict the expansion links to.
        let plan = try #require(await store.saveJobRecord("gen.research-plan", fields: ["question": "Who were the parents of John Hale?", "person": "John Hale",
            "place": "Monmouthshire", "period": "1835–1895", "jurisdictionsToSearch": "Monmouthshire; Glamorgan", "recordTypes": "Baptisms, census, deaths"],
            in: c.id, as: f.owner).value)
        let search = try #require(await store.saveJobRecord("gen.research-log", fields: ["repository": "Glamorgan Archives", "collection": "Merthyr 1861 census",
            "searchVariants": "Hale, Hail", "outcome": "negative", "coverage": "Merthyr enumeration districts 1–12"], in: c.id, as: f.worker).value)
        let o1 = try #require(await store.saveJobRecord("gen.originals", fields: ["item": census.id.uuidString, "fullCitation": "1851 census, HO 107/2460, f. 14",
            "collectionContext": "HO 107", "page": "21"], citing: [try await f.cite("son, 9", in: c.id)], in: c.id, as: f.worker).value)
        let o3 = try #require(await store.saveJobRecord("gen.originals", fields: ["item": bap.id.uuidString, "fullCitation": "Llanover baptisms 1842, entry 112",
            "collectionContext": "Parish register", "page": "14"], citing: [try await f.cite("son of Thomas and Ann", in: c.id)], in: c.id, as: f.worker).value)
        let samePairs = ["candidateA": "John Hale, son of Thomas, Newport 1851", "candidateB": "John, baptised Llanover 1842",
                         "comparison": "Same father and age; Llanover lies next to Newport", "decision": "samePerson", "reasons": "Father and age agree"]
        let same = try #require(await store.saveJobRecord("gen.same-person", fields: samePairs, in: c.id, as: f.worker).value)
        let apart = try #require(await store.saveJobRecord("gen.same-person", fields: ["candidateA": "John Hale, son of Thomas", "candidateB": "John Hale, lodger, Abergavenny",
            "comparison": "Different households", "decision": "keptDistinct", "reasons": "No shared associates"], in: c.id, as: f.worker).value)
        let conflict = try #require(await store.saveJobRecord("gen.conflicts", fields: ["point": "Birthplace of John", "evidenceA": "1851: born Newport",
            "evidenceB": "1842: baptised Llanover", "informantKnowledge": "The census informant is unknown"], in: c.id, as: f.worker).value)

        // gen.ancestor-profile — tradition attributed; the match it rests on must be reviewed and never a kept-apart pair.
        var profile = ["name": "John Hale (b. c. 1842)", "datedFacts": "1842-03-06 baptised, Llanover\n1851 son in Thomas Hale's household, Newport",
                       "residences": "Newport (1851)", "occupation": "Collier", "relatives": "Thomas Hale (father); Ann Hale (mother)",
                       "sources": [o1, o3].map(\.id.uuidString).joined(separator: ","), "matches": same.id.uuidString,
                       "familyTradition": "Descended from a Breton sailor", "traditionToldBy": "Aunt Mary (family letter, 1950)",
                       "uncertainty": "Birthplace: Newport in the census, Llanover in the baptism", "profileStatus": "reviewedProfile"]
        let son = [try await f.cite("son, 9", in: c.id)]
        #expect(await store.saveJobRecord("gen.ancestor-profile", fields: profile, citing: son, in: c.id, as: f.worker).unavailable?.intended == "matches:gen.matchNotReviewed")
        #expect(await store.decideJobRecord(same.id, accept: true, note: "Agree", as: f.viewer).unavailable?.reason == .notPermitted, "a viewer cannot review")
        _ = await store.decideJobRecord(same.id, accept: true, note: "Agree: one person", as: f.reviewer)
        let person = try await f.exercise("gen.ancestor-profile", profile, citing: son, broken: [
            (["traditionToldBy": ""], "traditionToldBy:gen.traditionNeedsAttribution"), (["matches": apart.id.uuidString], "matches:gen.matchKeptDistinct"),
            (["sources": ""], "sources:required")], in: c.id)
        #expect(await store.saveJobRecord("gen.ancestor-profile", fields: profile, in: c.id, as: f.worker).unavailable?.intended == "passages:required")
        #expect(await store.jobRecordNotes(person.id, as: f.owner).value == [
            "Family tradition, attributed to Aunt Mary (family letter, 1950) — not proven by a record",
            "Rests on the match John Hale, son of Thomas, Newport 1851 / John, baptised Llanover 1842 — The same person (reviewed match)"])
        // The match was a mistake: the comparison is revised, the profile can no longer rest on it and is separated (revision 2).
        var apartAgain = samePairs; apartAgain["decision"] = "keptDistinct"; apartAgain["reasons"] = "The Llanover John died in 1843"
        _ = try #require(await store.saveJobRecord("gen.same-person", fields: apartAgain, revising: same.id, in: c.id, as: f.worker).value)
        #expect(await store.jobRecordNotes(person.id, as: f.owner).value?.last == "Rests on the match John Hale, son of Thomas, Newport 1851 / John, baptised Llanover 1842 — Kept as two people")
        #expect(await store.saveJobRecord("gen.ancestor-profile", fields: profile, citing: son, revising: person.id, in: c.id, as: f.worker).unavailable?.intended == "matches:gen.matchKeptDistinct")
        profile["matches"] = nil; profile["profileStatus"] = "candidateProfile"; profile["sources"] = o1.id.uuidString
        let person2 = try #require(await store.saveJobRecord("gen.ancestor-profile", fields: profile, citing: son, revising: person.id, in: c.id, as: f.worker).value)
        #expect(person2.revision == 2)
        #expect(await store.jobRecord(person.id, revision: 1, as: f.owner).value?.fields["matches"] == same.id.uuidString, "the joined revision is kept")

        // gen.source-analysis — the informant and timing of one assertion; a derivative names another record.
        let sa = try await f.exercise("gen.source-analysis", ["item": death.id.uuidString, "assertion": "John Hale was born about 1842 (aged 49 in 1891)",
                                                              "sourceClass": "original", "informant": "Mary Hale, widow", "informationClass": "secondary",
                                                              "day": "1842-03-06", "describedOn": "1891-05-02", "reasons": "The widow knew his age only from him"],
                                      citing: [try await f.cite("informant Mary Hale", in: c.id)],
                                      broken: [(["describedOn": "1841-01-01"], "describedOn:chron.describedBeforeEvent"), (["sourceClass": "derivative"], "repeats:required"),
                                               (["sourceClass": "derivative", "repeats": death.id.uuidString], "repeats:gen.repeatsItself")], in: c.id)
        #expect(await store.jobRecordNotes(sa.id, as: f.owner).value == ["Recorded 49 years after the event"])
        let sa2 = try await f.exercise("gen.source-analysis", ["item": census.id.uuidString, "assertion": "Born Newport", "sourceClass": "original",
                                                               "informant": "Not marked by the enumerator", "informationClass": "undetermined",
                                                               "reasons": "The household head is the likely informant"],
                                       citing: [try await f.cite("born Mon. Newport", in: c.id)], in: c.id)

        // gen.family-lines — a lifeline; nothing after the recorded death (a burial may be) or before the birth.
        let fl1 = try await f.exercise("gen.family-lines", ["event": "John baptised", "dateAsWritten": "1842 March 6", "day": "1842-03-06", "certainty": "exact",
                                                            "timeZone": "Europe/London", "person": "John Hale", "eventKind": "baptism", "place": "Llanover",
                                                            "jurisdictionThen": "Monmouthshire", "relationship": "Son of Thomas and Ann", "relationshipStatus": "established"],
                                       citing: [try await f.cite("son of Thomas and Ann", in: c.id)], broken: [(["day": ""], "day:siu.exactNeedsDay")], in: c.id)
        let fl2 = try await f.exercise("gen.family-lines", ["event": "In Thomas Hale's household", "dateAsWritten": "30 March 1851", "day": "1851-03-30",
                                                            "certainty": "exact", "timeZone": "Europe/London", "person": "John Hale", "eventKind": "residence",
                                                            "place": "Newport", "relationshipStatus": "established"],
                                       citing: [try await f.cite("son, 9", in: c.id)], in: c.id)
        let fl3 = try await f.exercise("gen.family-lines", ["event": "John Hale died", "dateAsWritten": "1891 May 2", "day": "1891-05-02", "certainty": "exact",
                                                            "timeZone": "Europe/London", "person": "John Hale", "eventKind": "death", "place": "Glamorgan",
                                                            "relationshipStatus": "established"],
                                       citing: [try await f.cite("1891 May 2", in: c.id)], in: c.id)
        let fl4 = try await f.exercise("gen.family-lines", ["event": "Marriage to Mary", "dateAsWritten": "about 1865", "certainty": "approximate",
                                                            "timeZone": "Europe/London", "person": "John Hale", "eventKind": "marriage", "place": "Merthyr Tydfil",
                                                            "relationship": "Husband of Mary", "relationshipStatus": "suggested"],
                                       citing: [try await f.cite("Mary Hale, widow", in: c.id)],
                                       broken: [(["day": "1895-04-01"], "day:gen.eventAfterDeath"), (["day": "1840-01-01"], "day:gen.eventBeforeBirth")], in: c.id)
        #expect(await store.jobRecordNotes(fl3.id, as: f.owner).value == ["John Hale: 3 dated events, 1842-03-06 to 1891-05-02; longest gap 1851-03-30 to 1891-05-02 (40 years)"])

        // gen.evidence-notes — the correlation table for the exact question, worked out on the device.
        let q = "Who were John Hale's parents?"
        let en1 = try await f.exercise("gen.evidence-notes", ["question": q, "item": bap.id.uuidString, "pageOrTimecode": "entry 112", "saidBy": "Parish clerk",
                                                              "excerpt": "John son of Thomas and Ann Hale", "bearsOn": "Names both parents", "bearing": "supportsAnswer",
                                                              "independence": "independentRecord"], in: c.id)
        let en2 = try await f.exercise("gen.evidence-notes", ["question": q, "item": census.id.uuidString, "pageOrTimecode": "folio 14, schedule 88",
                                                              "saidBy": "Thomas Hale (head)", "excerpt": "John Hale, son, 9", "bearsOn": "Names Thomas as father",
                                                              "bearing": "supportsAnswer", "independence": "independentRecord"], in: c.id)
        let en3 = try await f.exercise("gen.evidence-notes", ["question": q, "item": death.id.uuidString, "pageOrTimecode": "entry 77", "saidBy": "Mary Hale, widow",
                                                              "excerpt": "John Hale, 49, collier", "bearsOn": "Age agrees; parents not named",
                                                              "bearing": "neutralToAnswer", "independence": "unknownIndependence"],
                                       broken: [(["independence": "sharesInformant"], "sharesWith:required"), (["pageOrTimecode": ""], "pageOrTimecode:required")], in: c.id)
        #expect(await store.jobRecordNotes(en1.id, as: f.owner).value == ["For this question: 2 independent records (2 support, 0 contradict), 0 sharing an informant, 1 not yet known"])

        // gen.methods — an incomplete result is kept open; a conclusion needs its searches.
        let method = try await f.exercise("gen.methods", ["question": "Where was John between 1851 and 1891?", "method": "clusterResearch",
                                                          "whyThisMethod": "No direct record after 1851", "peopleInvestigated": "Neighbours at 4 Mill Street; Thomas's workmates",
                                                          "searches": search.id.uuidString, "reasoningLog": "Thomas's workmates moved to Merthyr in 1860"],
                                          broken: [(["conclusion": "Lived in Merthyr", "searches": ""], "searches:gen.conclusionNeedsSearches"),
                                                   (["searches": plan.id.uuidString], "searches:notInCase")], in: c.id)

        // gen.migration — an intention only from the person's own words; the move kept as written.
        let move = try await f.exercise("gen.migration", ["proposedCause": "Better pay at the Merthyr iron works", "mechanism": "The family followed the work",
                                                          "sequence": "Newport 1851; Merthyr by 1865", "alternatives": "Eviction; relatives in Merthyr",
                                                          "determination": "established", "fromPlace": "Newport", "toPlace": "Merthyr Tydfil",
                                                          "dateAsWritten": "about 1860", "certainty": "approximate", "timeZone": "Europe/London",
                                                          "localEvidence": wages.id.uuidString, "motiveKind": "personalIntention", "ownWords": letter.id.uuidString,
                                                          "intentionsUncertainty": "The letter speaks for Thomas, not for John"],
                                        broken: [(["ownWords": ""], "ownWords:gen.intentionNeedsOwnWords"), (["certainty": "exact"], "day:siu.exactNeedsDay"),
                                                 (["unresolvedLinks": "Whether John went with them"], "determination:causal.unresolvedLinks")], in: c.id)
        #expect(await store.jobRecordNotes(move.id, as: f.owner).value == ["Moved from Newport to Merthyr Tydfil (about 1860, Approximate)"])

        // gen.to-do and gen.to-do-review — a stop says why; the question stays unresolved while a conflict or a gap remains.
        let todo = try await f.exercise("gen.to-do", ["task": "Search the 1861 census for Merthyr", "owner": "Joe", "dueDay": "2026-08-01", "status": "open",
                                                      "basis": "The letter points to Merthyr", "expectedEvidence": "A household with Thomas and John",
                                                      "researchQuestion": plan.id.uuidString, "target": "archiveToVisit", "priority": "firstPriority"],
                                        broken: [(["owner": "Nobody"], "owner:member")], in: c.id)
        let todo2 = try await f.exercise("gen.to-do", ["task": "Find John's marriage", "owner": "Joe", "dueDay": "2026-08-15", "status": "resolved",
                                                       "basis": "A marriage entry would name his father", "expectedEvidence": "Marriage entry",
                                                       "completionEvidence": letter.id.uuidString, "researchQuestion": plan.id.uuidString, "target": "missingRecord",
                                                       "priority": "nextPriority", "stopReason": "accessLimit",
                                                       "accessLimitNote": "The Merthyr registers are closed for conservation"],
                                         broken: [(["stopReason": ""], "stopReason:required"), (["accessLimitNote": ""], "accessLimitNote:required")], in: c.id)
        #expect(await store.jobRecordNotes(todo.id, as: f.owner).value == ["To-dos for this question: 1 open, 0 acknowledged, 1 resolved"])
        let verdict = try await f.exercise("gen.to-do-review", ["actionReviewed": todo2.id.uuidString, "reviewDay": "2026-08-20", "reviewedBy": "Ravi",
                                                                "evidenceInspected": "The archive's closure notice", "assessment": "inconclusive",
                                                                "recurrence": "notYetKnown", "furtherAction": "Ask the archive for a reopening date",
                                                                "researchQuestion": plan.id.uuidString, "answerStatus": "unresolved",
                                                                "openConflicts": conflict.id.uuidString, "searchGaps": "Merthyr marriages 1860–1870",
                                                                "whatWouldChangeIt": "A marriage entry naming John's father"],
                                           broken: [(["answerStatus": "answered"], "answerStatus:gen.searchGapRemains"),
                                                    (["answerStatus": "answered", "searchGaps": ""], "openConflicts:gen.answerWithOpenConflict"),
                                                    (["reviewedBy": "Joe"], "reviewedBy:review.notIndependent"),
                                                    (["reviewDay": "2026-08-01"], "reviewDay:review.beforeDueDate")], in: c.id, as: f.owner)
        #expect(await store.jobRecordNotes(verdict.id, as: f.owner).value == ["Reviews: Find John's marriage — owner Joe, due 2026-08-15"])
        #expect(await store.decideJobRecord(verdict.id, accept: true, note: "Unresolved, as recorded", as: f.reviewer).value?.fields["answerStatus"] == "unresolved")

        _ = await store.saveJobDraft("gen.methods", record: nil, fields: ["question": "Did Ann remarry?"], in: c.id, as: f.worker)

        // The amended census: what cites it is marked, the earlier passage kept.
        _ = try await f.amend(census, ["John Hale, son, 9, scholar, born Mon. Llanover", "Thomas Hale, head, 41, collier"], reason: "Birthplace re-read")
        #expect(await store.jobRecord(person.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(fl2.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(sa2.id, revision: 1, as: f.owner).value?.citations.first?.quote == "John Hale, son, 9, scholar, born Mon. Newport")

        store = await f.relaunch()
        await f.reopened([person2, sa, sa2, fl1, fl2, fl3, fl4, en1, en2, en3, method, move, todo, todo2, verdict], on: store)
        #expect(await store.jobDraft("gen.methods", record: nil, in: c.id, as: f.worker).value == ["question": "Did Ann remarry?"])
        #expect(await store.jobRecord(person.id, as: f.viewer).value?.fields["traditionToldBy"] == "Aunt Mary (family letter, 1950)", "a viewer reads it")

        let closed = try #require(await store.closeWithJobRecord("gen.close-question", fields: ["conclusion": "Unresolved: Thomas Hale is the likely father",
            "remainingLeads": "Merthyr marriages", "revisionTrigger": "A marriage entry naming John's father"], reason: "Access limit reached", recipient: "Client",
            reopenConditions: "The Merthyr registers reopen", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains { $0.hasPrefix("gen.ancestor-profile: John Hale (b. c. 1842) — needs review") })
        #expect(closed.unresolved.contains("gen.family-lines: Marriage to Mary — suggested"))
        #expect(closed.unresolved.contains("gen.evidence-notes: John Hale, 49, collier — unknownIndependence"))
        #expect(closed.unresolved.contains("gen.methods: Where was John between 1851 and 1891? — "))
        #expect(closed.unresolved.contains("gen.to-do: Search the 1861 census for Merthyr — open"))
        #expect(closed.unresolved.contains("gen.to-do-review: The archive's closure notice — notYetKnown"))
    }
    @Test("Individual / family (16 expansion jobs): document versions → work and education → family papers → property → insurance → health papers and access → applications → names on documents → check a document → what happened when → what is missing → compare requirements → why declined → check the outcome → emergency binder → family handover binder; health papers and sensitive family papers stay restricted and leave only when chosen, to an allowed recipient; a binder stops when a paper in it changed")
    func individualExpansion() async throws {
        let f = try await PilotFixture.make("indx"); defer { f.cleanUp() }
        var store = f.store
        let c = try await f.openCase("Deposit kept after the damp flat", .individual, country: "IN", assignment: "individual.refund", jurisdiction: "IN-KA",
                                     recipients: ["Rent authority", "Priya Rao"])
        let lease1 = try await f.source("Lease agreement 2024", ["Lease for Flat 4B Lake View, version 1, from 2024-04-01", "Security deposit forty-five thousand rupees"], in: c.id)
        let lease2 = try await f.source("Lease agreement 2025 (renewed)", ["Lease for Flat 4B Lake View, version 2, from 2025-04-01", "Deposit carried over"], in: c.id)
        let receipt = try await f.source("Deposit receipt", ["Received INR 45,000 deposit for Flat 4B Lake View on 2024-03-28"], in: c.id)
        let photo = try await f.source("Photo of the kitchen wall", ["Photo dated 2026-03-30: damp patch on the kitchen wall"], in: c.id)
        let appt = try await f.source("Appointment letter — Pinewood School", ["Pinewood School appoints Asha Rao as teacher from 2024-06-01"], in: c.id)
        let payslip = try await f.source("Payslip March 2026 — Pinewood School", ["Pinewood School payslip March 2026 net INR 52,000.00"], in: c.id)
        let birth = try await f.source("Birth certificate — Meera", ["Meera Rao born 2015-08-12, daughter of Asha Rao"], in: c.id)
        let policy = try await f.source("Home insurance policy schedule", ["Policy HP-7781 schedule version 3 effective 2025-04-01"], in: c.id)
        let claimCopy = try await f.source("Claim form copy", ["Claim CLM-221 for water damage INR 25,000.00 sent 2026-04-02"], in: c.id)
        let advice = try await f.source("Insurer payment advice", ["Payment on claim CLM-221: INR 18,000.00 on 2026-05-10"], in: c.id)
        let clinic = try await f.source("Clinic letter — asthma", ["Dr Iyer, 2026-04-05: Meera's asthma worsened by damp at home"], in: c.id)
        let landlord = try await f.source("Landlord's email (forwarded)", ["Forwarded: deposit withheld for wall damage, R. Mehta 2026-04-20",
                                                                           "Your deposit was only forty thousand rupees"], in: c.id)
        let ack = try await f.source("Rent authority acknowledgement", ["Complaint RA-552 received 2026-04-25",
                                                                        "Please send the lease, the deposit receipt and photographs"], in: c.id)
        let passbook = try await f.source("Bank passbook", ["Account holder: A. Rao, customer ID 99-1203"], in: c.id)
        let pan = try await f.source("Tax card", ["Asha Rao Kulkarni, customer ID 99-1203 linked"], in: c.id)

        // ind.document-versions — the version in force on the disputed day; one current version at a time.
        let dv1 = try await f.exercise("ind.document-versions", ["document": "Lease, Flat 4B", "item": lease1.id.uuidString, "versionLabel": "Version 1",
                                                                 "issuedBy": "R. Mehta", "periodFrom": "2024-04-01", "periodTo": "2025-03-31",
                                                                 "versionState": "supersededVersion", "disputedEventDay": "2024-09-15"],
                                       broken: [(["periodTo": ""], "periodTo:required"), (["periodTo": "2024-01-01"], "periodTo:hr.periodOrder")], in: c.id)
        let current = ["document": "Lease, Flat 4B", "item": lease2.id.uuidString, "versionLabel": "Version 2", "issuedBy": "R. Mehta",
                       "periodFrom": "2025-04-01", "versionState": "currentVersion", "disputedEventDay": "2026-03-30"]
        let dv2 = try await f.exercise("ind.document-versions", current, broken: [(["versionState": "correctedVersion"], "correctionNote:required")], in: c.id)
        var third = current; third["versionLabel"] = "Version 3 (draft)"
        #expect(await store.saveJobRecord("ind.document-versions", fields: third, in: c.id, as: f.worker).unavailable?.intended == "versionState:ind.twoCurrentVersions")
        #expect(await store.jobRecordNotes(dv1.id, as: f.owner).value == ["In force on 2024-09-15: Version 1 (from 2024-04-01)"])
        #expect(await store.jobRecordNotes(dv2.id, as: f.owner).value == ["In force on 2026-03-30: Version 2 (from 2025-04-01)"])

        // ind.career-education — grouped by employer, each dated with its passage.
        let ce1 = try await f.exercise("ind.career-education", ["organisation": "Pinewood School", "recordKind": "appointmentLetter", "item": appt.id.uuidString,
                                                                "day": "2024-06-01", "whatItShows": "Appointed as a teacher"],
                                       citing: [try await f.cite("appoints Asha Rao", in: c.id)], in: c.id)
        let ce2 = try await f.exercise("ind.career-education", ["organisation": "Pinewood School", "recordKind": "payslip", "item": payslip.id.uuidString,
                                                                "day": "2026-03-31", "whatItShows": "March salary", "amount": "52000.00 INR"],
                                       citing: [try await f.cite("payslip March", in: c.id)], broken: [(["day": "31/03/2026"], "day:day")], in: c.id)
        #expect(await store.saveJobRecord("ind.career-education", fields: ce1.fields, in: c.id, as: f.worker).unavailable?.intended == "passages:required")
        #expect(await store.jobRecordNotes(ce2.id, as: f.owner).value == ["Pinewood School: 2 records, 2024-06-01 to 2026-03-31"])

        // ind.family-records — a sensitive paper says who may receive it and is kept restricted.
        let fr = try await f.exercise("ind.family-records", ["person": "Meera Rao", "relationship": "Daughter", "item": birth.id.uuidString,
                                                             "recordKind": "birthRecord", "sensitive": "yes", "authorisedRecipients": "School office",
                                                             "authorityBasis": "Needed for admission"],
                                      broken: [(["authorisedRecipients": ""], "authorisedRecipients:required")], in: c.id)
        #expect(fr.restricted, "a sensitive family paper is restricted although the form did not ask")
        #expect(await store.jobRecord(fr.id, as: f.viewer).unavailable?.reason == .notPermitted)
        #expect(await store.jobRecordNotes(fr.id, as: f.owner).value == ["Papers for Meera Rao (Daughter): 1"])

        // ind.property — tied to the property; a photograph says where its date comes from; receipts added up.
        let pr1 = try await f.exercise("ind.property", ["property": "Flat 4B Lake View", "recordKind": "receipt", "item": receipt.id.uuidString, "day": "2024-03-28",
                                                        "whatItShows": "Deposit paid", "amount": "45000.00 INR"],
                                       broken: [(["amount": ""], "amount:required")], in: c.id)
        let pr2 = try await f.exercise("ind.property", ["property": "Flat 4B Lake View", "recordKind": "photograph", "item": photo.id.uuidString, "day": "2026-03-30",
                                                        "dateSource": "takenOnCamera", "whatItShows": "Damp patch on the kitchen wall"],
                                       broken: [(["dateSource": ""], "dateSource:required")], in: c.id)
        #expect(await store.jobRecordNotes(pr2.id, as: f.owner).value == ["Flat 4B Lake View: 2 records; receipts total INR 45,000.00"])

        // ind.insurance — the policy version, the claim and a payment against it, in its currency.
        let in1 = try await f.exercise("ind.insurance", ["policyNumber": "HP-7781", "policyVersion": "Schedule version 3", "entryKind": "policyDocument",
                                                         "item": policy.id.uuidString, "day": "2025-04-01", "whatItShows": "Covers water damage"], in: c.id)
        let in2 = try await f.exercise("ind.insurance", ["policyNumber": "HP-7781", "policyVersion": "Schedule version 3", "claimNumber": "CLM-221",
                                                         "entryKind": "claimSubmitted", "item": claimCopy.id.uuidString, "day": "2026-04-02",
                                                         "whatItShows": "Claim for the damp damage", "amount": "25000.00 INR"],
                                       broken: [(["claimNumber": ""], "claimNumber:required"), (["amount": ""], "amount:required")], in: c.id)
        let in3 = try await f.exercise("ind.insurance", ["policyNumber": "HP-7781", "policyVersion": "Schedule version 3", "claimNumber": "CLM-221",
                                                         "entryKind": "payment", "item": advice.id.uuidString, "day": "2026-05-10",
                                                         "whatItShows": "Part payment", "amount": "18000.00 INR"],
                                       broken: [(["claimNumber": "CLM-999"], "claimNumber:ind.paymentWithoutClaim"), (["amount": "18000.00 EUR"], "amount:fa.currencyMismatch")],
                                       in: c.id)
        #expect(await store.jobRecordNotes(in3.id, as: f.owner).value == ["Claim CLM-221: paid INR 18,000.00 of INR 25,000.00 claimed"])

        // ind.health-scope — always restricted: hidden from a viewer, never in an output.
        let hs = try await f.exercise("ind.health-scope", ["person": "Meera Rao", "whyNeeded": "Shows the damp harmed her health", "periodFrom": "2026-03-01",
                                                           "periodTo": "2026-04-30", "healthDocuments": clinic.id.uuidString, "leftOut": "Older vaccination records",
                                                           "whoMaySee": "Rent authority", "accessAuthority": "I am her parent; she agreed"],
                                      broken: [(["periodTo": "2026-02-01"], "periodTo:hr.periodOrder"), (["whoMaySee": ""], "whoMaySee:required")], in: c.id)
        #expect(hs.restricted)
        #expect(await store.jobRecords("ind.health-scope", in: c.id, as: f.viewer).value?.isEmpty == true, "a viewer does not see health papers")
        #expect(await store.jobRecord(hs.id, as: f.viewer).unavailable?.reason == .notPermitted)
        #expect(await store.jobRecord(hs.id, as: f.reviewer).value?.fields["whoMaySee"] == "Rent authority")

        // ind.applications — acknowledged after it was sent.
        let ap = try await f.exercise("ind.applications", ["application": "Deposit refund complaint", "applicationKind": "complaint", "referenceNumber": "RA-552",
                                                           "recipient": "Rent authority", "submittedDay": "2026-04-22", "submittedHow": "Online form",
                                                           "submissionProof": ack.id.uuidString, "applicationStatus": "acknowledged", "acknowledgedDay": "2026-04-25"],
                                      broken: [(["acknowledgedDay": "2026-04-20"], "acknowledgedDay:ind.acknowledgedBeforeSent"), (["acknowledgedDay": ""], "acknowledgedDay:required")],
                                      in: c.id)
        #expect(await store.jobRecordNotes(ap.id, as: f.owner).value == ["Acknowledged 3 days after it was sent"])

        // ind.name-resolution — both papers shown; a name is not an identifier; a match reversed keeps the match it undoes.
        let both = [try await f.cite("Account holder", .accountA, in: c.id), try await f.cite("Asha Rao Kulkarni", .accountB, in: c.id)]
        var names = ["candidateA": "A. Rao (bank passbook)", "candidateB": "Asha Rao Kulkarni (tax card)", "identifiersCompared": "Customer ID on both papers",
                     "independentIdentifier": "Customer ID 99-1203", "decision": "mergeConfirmed", "reasons": "The same customer ID", "nameKind": "formerName"]
        let nr = try await f.exercise("ind.name-resolution", names, citing: both,
                                      broken: [(["independentIdentifier": "A. Rao (bank passbook)"], "independentIdentifier:identity.nameIsNotIdentifier"),
                                               (["independentIdentifier": ""], "independentIdentifier:identity.independentIdentifierRequired")], in: c.id)
        #expect(await store.saveJobRecord("ind.name-resolution", fields: names, citing: [both[0]], in: c.id, as: f.worker).unavailable?.intended == "passages:bothRecords")
        names["decision"] = "mergeReversed"; names["reasons"] = "The customer ID is her mother's joint account"
        let nr2 = try #require(await store.saveJobRecord("ind.name-resolution", fields: names, citing: both, revising: nr.id, in: c.id, as: f.worker).value)
        #expect(nr2.revision == 2)
        #expect(await store.jobRecord(nr.id, revision: 1, as: f.owner).value?.fields["decision"] == "mergeConfirmed")

        // ind.doc-reliability — a forwarded copy is not relied on before its sender and version are checked.
        let dr = try await f.exercise("ind.doc-reliability", ["item": landlord.id.uuidString, "copyKind": "forwardedMessage", "sender": "R. Mehta (landlord)",
                                                              "dateOnDocument": "2026-04-20", "versionChecked": "yes", "reliance": "needsOriginal",
                                                              "reasons": "Only a forward; asked for the original email"],
                                      citing: [try await f.cite("deposit withheld", in: c.id)],
                                      broken: [(["reliance": "relyOnIt"], "senderVerifiedHow:ind.verifySenderFirst"),
                                               (["reliance": "relyOnIt", "senderVerifiedHow": "Phoned him", "versionChecked": "no"], "versionChecked:ind.checkVersionFirst")],
                                      in: c.id)

        // ind.personal-chronology — what was asked, sent and answered, each with its paper.
        let pc1 = try await f.exercise("ind.personal-chronology", ["event": "Asked for the deposit back", "dateAsWritten": "15 April 2026", "day": "2026-04-15",
                                                                   "certainty": "exact", "timeZone": "Asia/Kolkata", "exchange": "requested", "who": "Asha"],
                                       citing: [try await f.cite("Received INR", in: c.id)], broken: [(["day": ""], "day:siu.exactNeedsDay")], in: c.id)
        let pc2 = try await f.exercise("ind.personal-chronology", ["event": "Landlord kept the deposit", "dateAsWritten": "2026-04-20", "day": "2026-04-20",
                                                                   "certainty": "exact", "timeZone": "Asia/Kolkata", "exchange": "responseReceived", "who": "R. Mehta"],
                                       citing: [try await f.cite("deposit withheld", in: c.id)], in: c.id)
        let pc3 = try await f.exercise("ind.personal-chronology", ["event": "Complaint to the rent authority", "dateAsWritten": "22 April 2026", "day": "2026-04-22",
                                                                   "certainty": "exact", "timeZone": "Asia/Kolkata", "exchange": "sent", "who": "Asha"],
                                       citing: [try await f.cite("Complaint RA-552", in: c.id)], in: c.id)
        #expect(await store.jobRecordNotes(pc3.id, as: f.owner).value == ["So far: 1 requested, 1 sent, 1 responses received"])

        // ind.conflicts-gaps — a discrepancy shows both papers; a missing paper says what to ask for.
        let disagree = [try await f.cite("Received INR", .accountA, in: c.id), try await f.cite("only forty thousand", .accountB, in: c.id)]
        let gap1 = ["concern": "Deposit amount", "issueKind": "discrepancy", "statementA": "Receipt: INR 45,000", "statementB": "Landlord: INR 40,000",
                    "askFor": "writtenExplanation", "requestedFrom": "R. Mehta", "nextAction": "Email asking for the basis of the lower figure"]
        let cg1 = try await f.exercise("ind.conflicts-gaps", gap1, citing: disagree, broken: [(["requestedFrom": ""], "requestedFrom:required")], in: c.id)
        #expect(await store.saveJobRecord("ind.conflicts-gaps", fields: gap1, citing: [disagree[0]], in: c.id, as: f.worker).unavailable?.intended == "passages:bothRecords")
        let cg2 = try await f.exercise("ind.conflicts-gaps", ["concern": "Move-in inspection report", "issueKind": "somethingMissing",
                                                              "whatIsMissing": "No inspection report was given at move-in", "askFor": "otherRequest",
                                                              "requestedFrom": "R. Mehta", "nextAction": "Ask for the move-in report"],
                                       broken: [(["whatIsMissing": ""], "whatIsMissing:required")], in: c.id)

        // ind.methods — the checklist worked out on the device.
        let m1 = try await f.exercise("ind.methods", ["requirement": "Copy of the lease", "requirementSource": ack.id.uuidString, "whatWasSent": "Lease version 2",
                                                      "sentItem": lease2.id.uuidString, "requirementMet": "metInFull"],
                                      broken: [(["sentItem": ""], "sentItem:ind.metNeedsWhatWasSent")], in: c.id)
        let m2 = try await f.exercise("ind.methods", ["requirement": "Deposit receipt", "requirementSource": ack.id.uuidString, "whatWasSent": "Receipt",
                                                      "sentItem": receipt.id.uuidString, "requirementMet": "metInFull"], in: c.id)
        let m3 = try await f.exercise("ind.methods", ["requirement": "Photographs", "requirementSource": ack.id.uuidString, "requirementMet": "notSent",
                                                      "gapNote": "Only one photo so far"], broken: [(["gapNote": ""], "gapNote:required")], in: c.id)
        #expect(await store.jobRecordNotes(m3.id, as: f.owner).value == ["Checklist: 3 requirements — 2 met, 0 partly met, 1 not sent"])

        // ind.why — the reason given against other reasons; nothing established while something needs confirming.
        let why = try await f.exercise("ind.why", ["proposedCause": "Landlord says we damaged the wall", "mechanism": "Deduction for repairs",
                                                   "sequence": "Damp reported in March; deposit withheld in April", "alternatives": "A leak from the flat above",
                                                   "documentedReason": "Deposit withheld for wall damage", "reasonSource": landlord.id.uuidString,
                                                   "stillToConfirm": "Whether the leak was reported before we moved in", "determination": "inconclusive",
                                                   "whereEvidenceRunsOut": "No move-in inspection report"],
                                       broken: [(["determination": "established", "whereEvidenceRunsOut": ""], "determination:ind.confirmFirst")], in: c.id)

        // ind.fix-review — the actual result checked by someone other than the step's owner, after its due date.
        let fix = try #require(await store.saveJobRecord("ind.fix-it", fields: ["action": "Ask for the deposit back in writing", "recipient": "R. Mehta",
            "dueDay": "2026-05-01", "owner": "Asha", "expectedProof": "Deposit credited", "theirState": "replied", "myOutcome": "pending",
            "amountRequested": "45000.00 INR"], in: c.id, as: f.owner).value)
        let outcome = try await f.exercise("ind.fix-review", ["actionReviewed": fix.id.uuidString, "reviewDay": "2026-05-15", "reviewedBy": "Ravi",
                                                              "evidenceInspected": "Bank statement May 2026", "assessment": "partiallyEffective",
                                                              "recurrence": "notYetKnown", "furtherAction": "Ask the rent authority to decide the rest",
                                                              "resultSeen": "partlyReceived", "amountReceived": "30000.00 INR", "followUp": "Complaint RA-552"],
                                           broken: [(["assessment": "effective", "furtherAction": ""], "assessment:ind.acknowledgementIsNotFix"),
                                                    (["amountReceived": "30000.00 EUR"], "amountReceived:fa.currencyMismatch"),
                                                    (["reviewedBy": "Asha"], "reviewedBy:review.notIndependent"), (["followUp": ""], "followUp:required")], in: c.id)
        #expect(await store.jobRecordNotes(outcome.id, as: f.owner).value == ["Reviews: Ask for the deposit back in writing — owner Asha, due 2026-05-01",
                                                                              "Expected less received: INR 15,000.00"])

        // A health paper leaves the case only when chosen, and only to someone allowed to see it.
        var share = ["recipient": "Rent authority", "documents": [receipt.id, clinic.id].map(\.uuidString).joined(separator: ","),
                     "purpose": "Show the deposit and the health effect", "inspected": "yes"]
        #expect(await store.saveJobRecord("ind.secure-share", fields: share, in: c.id, as: f.owner).unavailable?.intended == "documents:ind.healthNotChosen")
        share["healthRecordsIncluded"] = "yes"
        let packet = try #require(await store.saveJobRecord("ind.secure-share", fields: share, in: c.id, as: f.owner).value)
        _ = await store.decideJobRecord(packet.id, accept: true, note: "Checked", as: f.reviewer)
        let (_, shared, sharedCheck) = try await f.issueAndRead(CaseReportDraft(recipient: "Rent authority", language: "en", template: "ind.secure-share",
                                                                                findingIDs: [], jobRecordIDs: [packet.id]), in: c.id, on: store)
        #expect(sharedCheck.passed && shared.contains(PilotFixture.flat("Clinic letter — asthma")))
        #expect(!shared.contains(PilotFixture.flat("Older vaccination records")), "the restricted health record itself never goes out")

        // ind.emergency-pack — issued with each paper's version; stopped when a paper changed since it was checked.
        let pack = ["recipient": "Priya Rao", "contacts": "Priya Rao (sister); Dr Iyer (clinic)", "essentials": [policy.id, appt.id].map(\.uuidString).joined(separator: ","),
                    "whereKept": "Blue folder, top shelf; Priya has a key", "checkedOn": "2026-05-20"]
        let withHealth = [policy.id, clinic.id].map(\.uuidString).joined(separator: ",")
        // The sensitive birth certificate is for the school office only: not in Priya's binder, even when chosen.
        let withSensitive = [policy.id, birth.id].map(\.uuidString).joined(separator: ",")
        let ep = try await f.exercise("ind.emergency-pack", pack, broken: [(["essentials": withHealth], "essentials:ind.healthNotChosen"),
                                                                           (["essentials": withHealth, "healthRecordsIncluded": "yes"], "recipient:ind.healthRecipientNotAllowed"),
                                                                           (["essentials": withSensitive], "essentials:ind.sensitiveNotChosen"),
                                                                           (["essentials": withSensitive, "healthRecordsIncluded": "yes"], "recipient:ind.sensitiveRecipientNotAllowed")],
                                      in: c.id, as: f.owner)
        _ = await store.decideJobRecord(ep.id, accept: true, note: "Looked at it", as: f.reviewer)
        let binder = CaseReportDraft(recipient: "Priya Rao", language: "en", template: "ind.emergency-pack", findingIDs: [], jobRecordIDs: [ep.id])
        let (b1, t1, k1) = try await f.issueAndRead(binder, in: c.id, on: store)
        #expect(k1.passed && t1.contains(PilotFixture.flat("Home insurance policy schedule (version 1)")) && t1.contains(PilotFixture.flat("Appointment letter — Pinewood School (version 1)")))
        _ = try await f.amend(policy, ["Policy HP-7781 schedule version 4 effective 2026-04-01"], reason: "Renewed schedule")
        #expect(try #require(await store.previewReport(binder, in: c.id, as: f.owner).value).problems.contains(.professional("ind.binderOutOfDate")))
        var pack2 = pack; pack2["checkedOn"] = "2026-06-01"
        let ep2 = try #require(await store.saveJobRecord("ind.emergency-pack", fields: pack2, revising: ep.id, in: c.id, as: f.owner).value)
        _ = await store.decideJobRecord(ep2.id, accept: true, note: "Checked again", as: f.reviewer)
        let (b2, t2, _) = try await f.issueAndRead(binder, in: c.id, on: store)
        #expect(b2.version == b1.version + 1 && t2.contains(PilotFixture.flat("Home insurance policy schedule (version 2)")))

        // ind.legacy-archive — the handover index, no health paper unless chosen for an allowed person.
        let la = try await f.exercise("ind.legacy-archive", ["recipient": "Priya Rao", "keyRecords": [lease2.id, receipt.id].map(\.uuidString).joined(separator: ","),
                                                             "locations": "Lease and receipt in the blue folder", "intendedRecipients": "Priya: everything",
                                                             "updatedOn": "2026-05-20"],
                                      broken: [(["keyRecords": [lease2.id, clinic.id].map(\.uuidString).joined(separator: ",")], "keyRecords:ind.healthNotChosen"),
                                               (["updatedOn": "2026-13-01"], "updatedOn:day")], in: c.id, as: f.owner)
        _ = await store.decideJobRecord(la.id, accept: true, note: "Fine", as: f.reviewer)
        let (_, t3, k3) = try await f.issueAndRead(CaseReportDraft(recipient: "Priya Rao", language: "en", template: "ind.legacy-archive", findingIDs: [],
                                                                   jobRecordIDs: [la.id]), in: c.id, on: store)
        #expect(k3.passed && t3.contains(PilotFixture.flat("Deposit receipt (version 1)")) && !t3.contains(PilotFixture.flat("Clinic letter")))

        _ = await store.saveJobDraft("ind.why", record: nil, fields: ["proposedCause": "The leak upstairs"], in: c.id, as: f.owner)

        // The landlord's full email arrives: what cites it is marked, the forwarded passage kept.
        _ = try await f.amend(landlord, ["From R. Mehta 2026-04-20: deposit withheld for wall damage", "Your deposit was only forty thousand rupees"],
                              reason: "Original email received")
        #expect(await store.jobRecord(dr.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(cg1.id, as: f.owner).value?.status == .needsReview)
        #expect(await store.jobRecord(pc2.id, revision: 1, as: f.owner).value?.citations.first?.quote == "Forwarded: deposit withheld for wall damage, R. Mehta 2026-04-20")

        store = await f.relaunch()
        await f.reopened([dv1, dv2, ce1, ce2, fr, pr1, pr2, in1, in2, in3, hs, ap, nr2, dr, pc1, pc2, pc3, cg1, cg2, m1, m2, m3, why, outcome, ep2, la], on: store)
        #expect(await store.jobDraft("ind.why", record: nil, in: c.id, as: f.owner).value == ["proposedCause": "The leak upstairs"])
        #expect(await store.jobRecord(hs.id, as: f.viewer).unavailable?.reason == .notPermitted, "still restricted after the relaunch")

        let closed = try #require(await store.closeWithJobRecord("ind.close-matter", fields: ["finalResponse": "Part of the deposit returned",
            "outcome": "partlyReceived", "packetKept": "Issued copies in the app", "futureReminders": "Rent authority hearing"],
            reason: "Waiting for the rent authority", recipient: "Priya Rao", reopenConditions: "The rent authority decides", in: c.id, as: f.owner).value)
        #expect(closed.unresolved.contains("ind.applications: Deposit refund complaint — acknowledged"))
        #expect(closed.unresolved.contains { $0.hasPrefix("ind.doc-reliability: R. Mehta (landlord) — needs review") })
        #expect(closed.unresolved.contains("ind.conflicts-gaps: Move-in inspection report — "))
        #expect(closed.unresolved.contains("ind.methods: Photographs — notSent"))
        #expect(closed.unresolved.contains("ind.fix-review: Bank statement May 2026 — notYetKnown"))
        _ = (photo, pan, passbook)
    }
}
#endif
