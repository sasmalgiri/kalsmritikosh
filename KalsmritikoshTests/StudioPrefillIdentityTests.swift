//
//  StudioPrefillIdentityTests.swift
//  KalsmritikoshTests
//
//  Nine-persona audit 2026-12-30: "Fill from case" matched documents by file name (a second document with the same name,
//  and every unnamed "Document" after the first, never reached the list), matched journalist claims by title, cut the
//  journalist and SIU lists at 40/20/60 without saying so, and took the SIU claimed amount from any amount.
//

import Testing
import Foundation
@testable import Kalsmritikosh

struct StudioPrefillIdentityTests {
    private let t0 = Date(timeIntervalSince1970: 1_780_000_000)

    private func doc(_ name: String) -> StudioCaseDocument {
        StudioCaseDocument(objectID: UUID(), sourceVersionID: UUID(), name: name, date: nil)
    }

    private func facts(documents: [StudioCaseDocument] = [], events: [StudioCaseEvent] = [], parties: [StudioCaseValue] = [],
                       allFacts: [StudioCaseValue] = []) -> StudioCaseFacts {
        StudioCaseFacts(caseTitle: "c", parties: parties, dates: [], amounts: [], identifiers: [], documents: documents,
                        events: events, allFacts: allFacts)
    }

    private func event(_ title: String, day: Int, object: UUID = UUID()) -> StudioCaseEvent {
        StudioCaseEvent(date: t0.addingTimeInterval(Double(day) * 86_400), title: title,
                        refs: [StudioEvidenceRef(sourceVersionID: UUID(), objectID: object, quote: "\(title), day \(day)")])
    }

    @Test("Two different documents with the same file name, and several unnamed documents, each get their own row; a second fill adds none again")
    func documentsByIdentity() {
        let docs = [doc("invoice.pdf"), doc("invoice.pdf"), doc("Document"), doc("Document"), doc("Document")]
        var hr = WorkplaceInvestigation(title: "x", now: t0)
        hr.prefill(from: facts(documents: docs))
        #expect(hr.evidence.count == 5)
        hr.prefill(from: facts(documents: docs))
        #expect(hr.evidence.count == 5, "a re-fill adds nothing already on the list")

        var log = PrivilegeLog(title: "x", now: t0)
        log.prefill(from: facts(documents: docs)); log.prefill(from: facts(documents: docs))
        #expect(log.entries.count == 5)
        var fa = ForensicEngagement(title: "x", now: t0)
        fa.prefill(from: facts(documents: docs)); fa.prefill(from: facts(documents: docs))
        #expect(fa.materials.count == 5)
        var rs = ResearchReview(title: "x", now: t0)
        rs.prefill(from: facts(documents: docs)); rs.prefill(from: facts(documents: docs))
        #expect(rs.studies.count == 5)
        var gn = ProofArgument(title: "x", now: t0)
        gn.prefill(from: facts(documents: docs)); gn.prefill(from: facts(documents: docs))
        #expect(gn.searches.count == 5)
    }

    @Test("A row typed by hand still stands for the document it names")
    func typedRowByName() {
        var hr = WorkplaceInvestigation(title: "x", now: t0)
        hr.evidence.append(WIEvidence(descriptionText: "Typed", source: "memo.docx"))
        hr.prefill(from: facts(documents: [doc("memo.docx"), doc("other.pdf")]))
        #expect(hr.evidence.map(\.source) == ["memo.docx", "other.pdf"])
    }

    @Test("Journalist: two events with the same title are two claims, and editing a filled claim does not bring it back")
    func claimsByEvent() {
        let evs = [event("Payment made", day: 1), event("Payment made", day: 9)]
        var memo = FactCheckMemo(title: "x", now: t0)
        memo.prefill(from: facts(events: evs))
        #expect(memo.claims.count == 2)
        memo.claims[0].text = "Payment made (checked against the bank statement)"
        memo.prefill(from: facts(events: evs))
        #expect(memo.claims.count == 2)
    }

    @Test("Journalist and SIU batches say what they left, and the next fill adds it")
    func batchesAreSaid() {
        let evs = (0..<50).map { event("Event \($0)", day: $0) }
        let people = (0..<25).map { StudioCaseValue(value: "Person \($0)", label: "witness", refs: []) }
        var memo = FactCheckMemo(title: "x", now: t0)
        memo.prefill(from: facts(events: evs, parties: people))
        #expect(memo.claims.count == 40 && memo.replies.count == 20)
        let said = memo.prefillShortfall(from: facts(events: evs, parties: people))
        #expect(said.count == 2 && said[0].hasPrefix("10 more") && said[1].hasPrefix("5 more"))
        memo.prefill(from: facts(events: evs, parties: people))
        #expect(memo.claims.count == 50 && memo.replies.count == 25)
        #expect(memo.prefillShortfall(from: facts(events: evs, parties: people)).isEmpty)

        let many = (0..<70).map { event("Loss step \($0)", day: $0) }
        var siu = SIUReferral(title: "x", now: t0)
        siu.prefill(from: facts(events: many))
        #expect(siu.chronology.count == 60)
        #expect(siu.prefillShortfall(from: facts(events: many)).first?.hasPrefix("10 more") == true)
        siu.prefill(from: facts(events: many))
        #expect(siu.chronology.count == 70)
    }

    @Test("SIU: the same day and title from two documents are two chronology rows")
    func siuSameDayTwoDocuments() {
        let evs = [event("Vehicle inspected", day: 3), event("Vehicle inspected", day: 3)]
        var siu = SIUReferral(title: "x", now: t0)
        siu.prefill(from: facts(events: evs)); siu.prefill(from: facts(events: evs))
        #expect(siu.chronology.count == 2)
    }

    @Test("SIU: the claimed amount is filled only from an amount the case names as the claim")
    func claimedAmountOnlyFromTheClaim() {
        let estimate = StudioCaseValue(value: "$4,200", label: "amount", refs: [StudioEvidenceRef(objectID: UUID(), quote: "repair estimate $4,200")])
        var siu = SIUReferral(title: "x", now: t0)
        siu.prefill(from: facts(allFacts: [estimate]))
        #expect(siu.claimedAmount.isEmpty, "a bare amount (an estimate, a cover limit) is not the claim")
        let claim = StudioCaseValue(value: "$6,900", label: "claimed amount", refs: [StudioEvidenceRef(objectID: UUID(), quote: "claimed amount $6,900")])
        siu.prefill(from: facts(allFacts: [estimate, claim]))
        #expect(siu.claimedAmount == "$6,900")
    }

    @MainActor @Test("Every job whose work product is made in a studio leads to that studio from Professional Jobs")
    func studioJobsLeadToTheirStudio() {
        let studioJobs = JobContracts.all.filter { $0.status == .studio }.map(\.job)
        #expect(studioJobs.count == 20)
        for job in studioJobs where job != "law.production" {
            #expect(JobStudioLink.destination(for: job) != nil, "\(job) has no studio to open")
        }
        #expect(JobStudioLink.destination(for: "jrn.right-of-reply") == .jnStudio)
        #expect(JobStudioLink.destination(for: "res.screening") == .rsStudio)
        #expect(JobStudioLink.destination(for: "fa.tracing-schedule") == .faStudio)
        #expect(JobStudioLink.destination(for: "jrn.chronology") == nil, "a job with its own result opens that, not a studio")
    }
}
