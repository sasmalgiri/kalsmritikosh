//
//  ProcedureRegisterText.swift
//  Kalsmritikosh
//
//  Form standards §B1 (owner instructions 2026-12-12) — the England-and-Wales enquiry register as a reviewer reads it
//  from the issued file alone:
//    * a compact overview: each enquiry and each of its actions under a stable printed reference (ENQ-…, ACT-…, made
//      from the record's id, so two actions with the same title stay apart and a reference never shifts);
//    * the action-return annex: per action its parent enquiry, when and by whom it was raised, every allocation, the
//      instructions and expected result, the reviewer, every return (the work performed and result, the exhibits
//      examined) with every review of it (sent back for revision with the reason, or accepted), what is still missing
//      and the action's final disposition;
//    * for an internal investigation, the investigation report: mandate, evidence basis, limitations, findings,
//      remedial owner and follow-up (from the enquiries' dispositions).
//  Management decisions and their rationale are not here: they are the decision log, a separate output. A reference
//  printed in the annex is resolved back to its record by CaseProcedureService.resolveReference.
//

import Foundation

nonisolated enum RegisterText {

    static func day(_ d: Date) -> String { ProcedureOutputService.day(d) }

    static func line(_ label: String, _ value: String) -> String { "- " + label + ": " + value + "\n" }

    static func notRecorded() -> String { CaseContextText.text("procout.notRecorded", "not recorded") }

    // MARK: Overview

    static func overview(_ e: CaseEnquiry) -> String {
        var o = "\n## " + e.reference + " — " + e.question + "\n"
        o += line(CaseContextText.text("procout.why", "Why it matters"), e.whyItMatters)
        if let r = e.responsible { o += line(CaseContextText.text("procedure.ew.field.responsible", "Responsible person"), r) }
        let state = e.isOpen ? CaseContextText.text("procout.open", "Open") : CaseContextText.text("procout.closed", "Closed")
        let count = String(format: CaseContextText.text("procout.openActions", "%lld open action(s)"), e.openActionCount)
        o += "- " + state + " · " + count + "\n"
        for a in e.actions {
            var row = "  - " + a.reference + " · " + a.title + " — " + a.stage.label
            if let who = a.assignee { row += " · " + who }
            if !a.missingItems.isEmpty {
                row += " · " + CaseContextText.text("procout.missing", "still missing") + ": " + a.missingItems.joined(separator: ", ")
            }
            o += row + "\n"
        }
        return o
    }

    // MARK: Annex

    static func annex(_ reg: [CaseEnquiry]) -> String {
        var o = "\n# " + CaseContextText.text("procout.annex", "Annex — action returns") + "\n"
        o += "_" + CaseContextText.text("procout.annex.note", "Each action under its reference: its enquiry, allocation, instructions, every return and review, what is still missing and its final disposition. Management decisions are in the decision log.") + "_\n"
        for e in reg {
            for a in e.actions { o += action(a, of: e) }
        }
        return o
    }

    static func action(_ a: CaseEnquiryAction, of e: CaseEnquiry) -> String {
        var o = "\n## " + a.reference + " — " + a.title + "\n"
        o += line(CaseContextText.text("procout.annex.enquiry", "Enquiry"), e.reference + " — " + e.question)
        if let at = a.raisedAt {
            let raised = String(format: CaseContextText.text("procout.annex.raisedOn", "%1$@ by %2$@"), day(at), a.raisedBy ?? notRecorded())
            o += line(CaseContextText.text("procout.annex.raised", "Raised"), raised)
        }
        if a.allocations.isEmpty {
            o += line(CaseContextText.text("procout.annex.allocated", "Allocated"), a.assignee ?? notRecorded())
        }
        for al in a.allocations {
            let text = String(format: CaseContextText.text("procout.annex.allocatedTo", "%1$@ to %2$@"), day(al.at), al.person)
            o += line(CaseContextText.text("procout.annex.allocated", "Allocated"), text)
        }
        o += line(CaseContextText.text("procout.annex.instructions", "Instructions"), a.instructions ?? notRecorded())
        o += line(CaseContextText.text("procout.annex.expected", "Expected result"), a.expectedResult ?? notRecorded())
        o += line(CaseContextText.text("procout.annex.reviewer", "Reviewer"), a.reviewer ?? notRecorded())
        if a.returns.isEmpty { o += line(CaseContextText.text("procout.annex.returns", "Returns"), CaseContextText.text("procout.annex.noReturn", "none yet")) }
        for r in a.returns { o += returned(r, reviews: a.reviews.filter { $0.resultID == r.id }) }
        if !a.missingItems.isEmpty {
            o += line(CaseContextText.text("procout.annex.missing", "Still missing"), a.missingItems.joined(separator: ", "))
        }
        o += line(CaseContextText.text("procout.annex.final", "Final disposition"), disposition(a))
        return o
    }

    static func returned(_ r: CaseActionResult, reviews: [CaseActionResultReview]) -> String {
        let head = String(format: CaseContextText.text("procout.annex.return", "Return %1$lld — %2$@ by %3$@"), r.revision, day(r.recordedAt), r.recordedBy)
        var o = "- " + head + "\n"
        o += "  - " + CaseContextText.text("procout.annex.work", "Work performed and result") + ": " + outcome(r.outcome) + " — " + r.summary + "\n"
        let exhibits = r.inputs.filter { $0.kind == "sourceVersion" }.map { $0.label ?? $0.id }
        let exhibitText = exhibits.isEmpty ? CaseContextText.text("procout.annex.noExhibit", "none named") : exhibits.joined(separator: "; ")
        o += "  - " + CaseContextText.text("procout.annex.exhibits", "Exhibits examined") + ": " + exhibitText + "\n"
        if reviews.isEmpty { o += "  - " + CaseContextText.text("procout.annex.notReviewed", "Not yet reviewed") + "\n" }
        for v in reviews {
            let verdict = v.accepted ? CaseContextText.text("procout.annex.accepted", "Accepted")
                                     : CaseContextText.text("procedure.ew.stage.revision", "Sent back for revision")
            let by = String(format: CaseContextText.text("procout.annex.reviewedBy", "%1$@ by %2$@"), day(v.reviewedAt), v.reviewer)
            o += "  - " + CaseContextText.text("procout.annex.review", "Review") + ": " + verdict + " — " + by + " — " + v.rationale + "\n"
        }
        return o
    }

    static func outcome(_ k: CaseResultOutcomeKind) -> String {
        switch k {
        case .successful: return CaseContextText.text("procout.outcome.successful", "Done as asked")
        case .partial: return CaseContextText.text("procout.outcome.partial", "Partly done")
        case .unsuccessful: return CaseContextText.text("procout.outcome.unsuccessful", "Unsuccessful")
        case .inconclusive: return CaseContextText.text("procout.outcome.inconclusive", "Inconclusive")
        }
    }

    static func disposition(_ a: CaseEnquiryAction) -> String {
        switch a.status {
        case .completed?: return CaseContextText.text("procout.final.completed", "Completed — accepted on review")
        case .cancelled?: return CaseContextText.text("procout.final.cancelled", "Cancelled")
        case .superseded?: return CaseContextText.text("procout.final.superseded", "Superseded by another action")
        case .archived?: return CaseContextText.text("procout.final.archived", "Archived")
        default: return CaseContextText.text("procout.final.open", "Open") + " — " + a.stage.label
        }
    }

    // MARK: Internal investigation

    static func internalReport(_ reg: [CaseEnquiry], mandate: String?) -> String {
        var o = "\n# " + CaseContextText.text("procout.internal.title", "Internal investigation report") + "\n"
        let m = mandate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        o += line(CaseContextText.text("procout.internal.mandate", "Mandate"), m.isEmpty ? notRecorded() : m)
        for e in reg { o += finding(e) }
        return o
    }

    static func finding(_ e: CaseEnquiry) -> String {
        var o = "\n## " + e.reference + " — " + e.question + "\n"
        let d = e.disposition
        let outcome = d?.field("outcome").flatMap(CaseEnquiryOutcome.init(rawValue:))
        var finding = outcome?.label ?? CaseContextText.text("procout.internal.noFinding", "No finding yet — the enquiry is open")
        if let why = d?.reason { finding += " — " + why }
        o += line(CaseContextText.text("procout.internal.findings", "Findings"), finding)
        var basis = d?.field("materialReviewed").map { [$0] } ?? []
        for a in e.actions {
            for r in a.returns { basis += r.inputs.filter { $0.kind == "sourceVersion" }.map { "\(a.reference): " + ($0.label ?? $0.id) } }
        }
        o += line(CaseContextText.text("procout.internal.basis", "Evidence basis"), basis.isEmpty ? notRecorded() : basis.joined(separator: "; "))
        var limits = d?.field("remainingUncertainty").map { [$0] } ?? []
        let missing = e.actions.flatMap(\.missingItems)
        if !missing.isEmpty { limits.append(CaseContextText.text("procout.missing", "still missing") + ": " + missing.joined(separator: ", ")) }
        let open = e.actions.filter(\.isOpen).map(\.reference)
        if !open.isEmpty { limits.append(CaseContextText.text("procout.internal.openActions", "actions still open") + ": " + open.joined(separator: ", ")) }
        o += line(CaseContextText.text("procout.internal.limitations", "Limitations"), limits.isEmpty ? CaseContextText.text("procout.internal.noLimits", "none recorded") : limits.joined(separator: "; "))
        o += line(CaseContextText.text("procout.internal.owner", "Remedial owner"), d?.field("remedialOwner") ?? notRecorded())
        o += line(CaseContextText.text("procout.internal.followUp", "Follow-up"), d?.field("followUp") ?? notRecorded())
        return o
    }
}
