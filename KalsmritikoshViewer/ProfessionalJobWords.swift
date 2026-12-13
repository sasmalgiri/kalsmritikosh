//
//  ProfessionalJobWords.swift
//  KalsmritikoshViewer
//
//  The words for the professions' jobs (CaseJobCatalog): titles (the mobile titles of Appendix A), field labels by stable
//  field ID, choices by stable value, rule messages by stable rule ID and the procedure-coverage line — in the interface
//  language on the screens, in the chosen output language in a report. Every literal is in the Viewer catalogue (ten
//  machine-draft translations, needs_review). Changing the language never changes a stored value.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum ProfessionalJobWords {

    /// The interface language (the screens); reports pass their output language.
    static var ui: String { Bundle.main.preferredLocalizations.first ?? "en" }

    static func title(_ jobID: String, language l: String = ui) -> String {
        switch jobID {
        case "inv.case-intake": return ViewerText.text("job.inv.case-intake", "Open investigation", language: l)
        case "inv.evidence-custody": return ViewerText.text("job.inv.evidence-custody", "Exhibit register and continuity record", language: l)
        case "inv.ask": return ViewerText.text("job.inv.ask", "Search case material", language: l)
        case "inv.contradiction-gap": return ViewerText.text("job.inv.contradiction-gap", "Outstanding enquiries", language: l)
        case "inv.findings": return ViewerText.text("job.inv.findings", "Investigation report", language: l)
        case "inv.closure": return ViewerText.text("job.inv.closure", "Close or reopen investigation", language: l)
        case "law.matter-intake": return ViewerText.text("job.law.matter-intake", "Open matter", language: l)
        case "law.deadlines": return ViewerText.text("job.law.deadlines", "Key dates", language: l)
        case "law.privilege": return ViewerText.text("job.law.privilege", "Privilege log", language: l)
        case "law.ask": return ViewerText.text("job.law.ask", "Search matter documents", language: l)
        case "law.redaction": return ViewerText.text("job.law.redaction", "Check redactions", language: l)
        case "law.production": return ViewerText.text("job.law.production", "Production sets", language: l)
        case "law.matter-closure": return ViewerText.text("job.law.matter-closure", "Close or reopen matter", language: l)
        default: return jobID
        }
    }

    static func field(_ id: String, language l: String = ui) -> String {
        switch id {
        // Shared by the search jobs
        case "question": return ViewerText.text("jobfield.question", "Question", language: l)
        case "words": return ViewerText.text("jobfield.words", "Words searched", language: l)
        case "answer": return ViewerText.text("jobfield.answer", "Answer", language: l)
        case "notSearched": return ViewerText.text("jobfield.notSearched", "Not (fully) searched", language: l)
        case "coverageRevision": return ViewerText.text("jobfield.coverageRevision", "Coverage record", language: l)
        case "unanswered": return ViewerText.text("jobfield.unanswered", "Still unanswered", language: l)
        // Common
        case "recipient": return ViewerText.text("jobfield.recipient", "Recipient", language: l)
        case "owner": return ViewerText.text("jobfield.owner", "Owner", language: l)
        case "status": return ViewerText.text("jobfield.status", "Status", language: l)
        case "basis": return ViewerText.text("jobfield.basis", "Basis", language: l)
        case "reason": return ViewerText.text("jobfield.reason", "Reason", language: l)
        case "description": return ViewerText.text("jobfield.description", "Description", language: l)
        case "dueDay": return ViewerText.text("jobfield.dueDay", "Due date", language: l)
        case "item": return ViewerText.text("jobfield.item", "Evidence item", language: l)
        case "items": return ViewerText.text("jobfield.items", "Evidence items", language: l)
        // Lawyer
        case "clientInstructions": return ViewerText.text("jobfield.clientInstructions", "Client's instructions", language: l)
        case "forum": return ViewerText.text("jobfield.forum", "Forum", language: l)
        case "workRequested": return ViewerText.text("jobfield.workRequested", "Work requested", language: l)
        case "custodians": return ViewerText.text("jobfield.custodians", "Authorised custodians", language: l)
        case "handlingRestrictions": return ViewerText.text("jobfield.handlingRestrictions", "Handling restrictions", language: l)
        case "preservation": return ViewerText.text("jobfield.preservation", "Material to preserve", language: l)
        case "trigger": return ViewerText.text("jobfield.trigger", "Trigger (order, agreement or letter)", language: l)
        case "calculation": return ViewerText.text("jobfield.calculation", "How the date was worked out", language: l)
        case "document": return ViewerText.text("jobfield.document", "Document", language: l)
        case "partOf": return ViewerText.text("jobfield.partOf", "Attachment of", language: l)
        case "classification": return ViewerText.text("jobfield.classification", "Classification", language: l)
        case "disposition": return ViewerText.text("jobfield.disposition", "Disposition", language: l)
        case "copyOf": return ViewerText.text("jobfield.copyOf", "Copy of", language: l)
        case "terms": return ViewerText.text("jobfield.terms", "Words to withhold (one per line)", language: l)
        case "setName": return ViewerText.text("jobfield.setName", "Production set", language: l)
        case "privilegeChecked": return ViewerText.text("jobfield.privilegeChecked", "Privilege dispositions checked", language: l)
        case "finalFile": return ViewerText.text("jobfield.finalFile", "Final file delivered", language: l)
        case "remainingDates": return ViewerText.text("jobfield.remainingDates", "Dates still running", language: l)
        case "handlingInstructions": return ViewerText.text("jobfield.handlingInstructions", "Handling instructions", language: l)
        case "reopenTrigger": return ViewerText.text("jobfield.reopenTrigger", "What would reopen it", language: l)
        default: return id
        }
    }

    static func choice(_ v: String, language l: String = ui) -> String {
        switch v {
        case "yes": return ViewerText.text("jobchoice.yes", "Yes", language: l)
        case "no": return ViewerText.text("jobchoice.no", "No", language: l)
        case "found": return ViewerText.text("jobchoice.found", "Found", language: l)
        case "noneWithinLimits": return ViewerText.text("jobchoice.noneWithinLimits", "Not found in what could be searched", language: l)
        case "confirmedNone": return ViewerText.text("jobchoice.confirmedNone", "Not found; every source was read", language: l)
        case "open": return ViewerText.text("jobchoice.open", "Open", language: l)
        case "acknowledged": return ViewerText.text("jobchoice.acknowledged", "Acknowledged", language: l)
        case "resolved": return ViewerText.text("jobchoice.resolved", "Resolved", language: l)
        case "withheldInFull": return ViewerText.text("jobchoice.withheldInFull", "Withheld in full", language: l)
        case "producedRedacted": return ViewerText.text("jobchoice.producedRedacted", "Produced with redactions", language: l)
        case "produced": return ViewerText.text("jobchoice.produced", "Produced", language: l)
        case "in.professional": return ViewerText.text("jobchoice.in.professional", "Lawyer–client professional communication (India pilot)", language: l)
        case "in.litigation": return ViewerText.text("jobchoice.in.litigation", "Prepared for the litigation (India pilot)", language: l)
        case "in.settlement": return ViewerText.text("jobchoice.in.settlement", "Settlement communication (India pilot)", language: l)
        case "gen.legalAdvice": return ViewerText.text("jobchoice.gen.legalAdvice", "Withheld: legal advice", language: l)
        case "gen.confidential": return ViewerText.text("jobchoice.gen.confidential", "Confidential — not claimed as privileged", language: l)
        case "none": return ViewerText.text("jobchoice.none", "Not withheld", language: l)
        default: return PrivilegeBasis.allCases.first { $0.code == v }.map { $0.label } ?? v
        }
    }

    static func rule(_ r: String, language l: String = ui) -> String {
        switch r {
        case "required": return ViewerText.text("jobrule.required", "Required.", language: l)
        case "day": return ViewerText.text("jobrule.day", "A date as YYYY-MM-DD.", language: l)
        case "money": return ViewerText.text("jobrule.money", "One exact amount with its currency code (for example 600000.00 EUR).", language: l)
        case "choice": return ViewerText.text("jobrule.choice", "Choose one of the offered values.", language: l)
        case "member": return ViewerText.text("jobrule.member", "Choose a person who has a role in this case.", language: l)
        case "notInCase": return ViewerText.text("jobrule.notInCase", "Only items and records of this case can be linked.", language: l)
        case "passages": return ViewerText.text("jobrule.passages", "Link at least one passage of the source.", language: l)
        case "privilege.basisRequired": return ViewerText.text("jobrule.privilege.basisRequired", "Give the basis on which it is withheld.", language: l)
        case "privilege.withheldButProduced": return ViewerText.text("jobrule.privilege.withheldButProduced", "A withheld document cannot be produced unredacted.", language: l)
        case "privilege.withheldWithoutClaim": return ViewerText.text("jobrule.privilege.withheldWithoutClaim", "A document nobody claims cannot be withheld in full.", language: l)
        case "production.withheldItem": return ViewerText.text("jobrule.production.withheldItem", "An item in the set is withheld in full in the privilege log.", language: l)
        case "production.privilegePending": return ViewerText.text("jobrule.production.privilegePending", "An item's privilege decision is not yet accepted.", language: l)
        case "production.privilegeNotChecked": return ViewerText.text("jobrule.production.privilegeNotChecked", "Check the privilege dispositions before release.", language: l)
        case "report.recipientMismatch": return ViewerText.text("jobrule.report.recipientMismatch", "The record names another recipient.", language: l)
        default: return r
        }
    }

    /// The field-level problem as the screens show it ("Basis: Give the basis on which it is withheld.").
    static func problem(_ p: CaseJobProblem) -> String { field(p.field) + ": " + rule(p.rule) }

    /// A refusal's `intended` ("field:rule") in words.
    static func refusal(_ intended: String?) -> String? {
        guard let i = intended, let colon = i.firstIndex(of: ":") else { return nil }
        return problem(CaseJobProblem(String(i[..<colon]), String(i[i.index(after: colon)...])))
    }

    /// How the case's procedure is covered — said plainly, never as validated.
    static func coverage(_ c: CaseProcedureCoverage) -> String {
        switch c {
        case .pilot(let id, let v):
            return ViewerText.format("procedure.pilot", "Pilot procedure %1$@ (%2$@) — not yet reviewed by a practitioner.", id, v)
        case .general(let reason):
            let why: String
            switch reason {
            case "countryNotStated": why = ViewerText.text("procedure.why.country", "the case's country is not stated")
            case "assignmentNotStated": why = ViewerText.text("procedure.why.assignment", "the assignment is not stated")
            case "international": why = ViewerText.text("procedure.why.international", "the case is international")
            case "jurisdictionNeeded": why = ViewerText.text("procedure.why.jurisdiction", "the jurisdiction inside the country is not stated")
            case "outOfScope": why = ViewerText.text("procedure.why.outOfScope", "the stated jurisdiction is outside the pilot")
            default: why = ViewerText.text("procedure.why.noPack", "no local procedure has been validated for it")
            }
            return ViewerText.format("procedure.general", "General workflow — %1$@. No local deadlines, form numbers or approvals are applied.", why)
        }
    }
}
