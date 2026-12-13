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

import Foundation
import PDFKit
import Testing
#if os(iOS)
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
        #expect(Set(CaseJobCatalog.all.map(\.id)).count == CaseJobCatalog.all.count, "job IDs are unique")
        for p in ["investigator", "lawyer", "compliance", "forensicAccountant", "siu"] {
            let jobs = CaseJobCatalog.jobs(forPersona: p)
            let further = jobs.filter { $0.pilotOrder == 0 }
            #expect(further.map(\.order) == further.map(\.order).sorted(), "\(p): professional order")
            #expect(Array(jobs.prefix(jobs.count - further.count)) == CaseJobCatalog.pilot(forPersona: p), "\(p): pilot jobs first")
        }
        for d in CaseJobCatalog.expansion {
            #expect(!d.fields.isEmpty && d.field(d.titleField) != nil, "\(d.id) has fields and a title field")
            #expect(d.operation.hasPrefix(d.id + "."))
            for f in d.fields where f.type == .choice { #expect(!f.choices.isEmpty, "\(d.id).\(f.id) offers choices") }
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
}
