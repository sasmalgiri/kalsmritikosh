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
        case "hr.complaint-intake": return ViewerText.text("job.hr.complaint-intake", "Record complaint", language: l)
        case "hr.allegations": return ViewerText.text("job.hr.allegations", "Allegations and terms of reference", language: l)
        case "hr.evidence-custody": return ViewerText.text("job.hr.evidence-custody", "Evidence register", language: l)
        case "hr.ask": return ViewerText.text("job.hr.ask", "Search the investigation file", language: l)
        case "hr.statements": return ViewerText.text("job.hr.statements", "Compare accounts", language: l)
        case "hr.findings-memo": return ViewerText.text("job.hr.findings-memo", "Investigation report", language: l)
        case "hr.closure": return ViewerText.text("job.hr.closure", "Close complaint", language: l)
        case "fa.engagement": return ViewerText.text("job.fa.engagement", "Open engagement", language: l)
        case "fa.workpapers": return ViewerText.text("job.fa.workpapers", "Indexed workpapers", language: l)
        case "fa.ask": return ViewerText.text("job.fa.ask", "Search engagement records", language: l)
        case "fa.tracing-schedule": return ViewerText.text("job.fa.tracing-schedule", "Tracing schedules", language: l)
        case "fa.discrepancies": return ViewerText.text("job.fa.discrepancies", "Exceptions and document requests", language: l)
        case "fa.expert-report": return ViewerText.text("job.fa.expert-report", "Engagement report and exhibits", language: l)
        case "fa.closure": return ViewerText.text("job.fa.closure", "Close engagement", language: l)
        case "siu.claim-intake": return ViewerText.text("job.siu.claim-intake", "Record SIU referral", language: l)
        case "siu.custody": return ViewerText.text("job.siu.custody", "Evidence register", language: l)
        case "siu.ask": return ViewerText.text("job.siu.ask", "Search claim documents", language: l)
        case "siu.loss-chronology": return ViewerText.text("job.siu.loss-chronology", "Loss chronology", language: l)
        case "siu.statements": return ViewerText.text("job.siu.statements", "Compare accounts", language: l)
        case "siu.referral-report": return ViewerText.text("job.siu.referral-report", "SIU report and disposition", language: l)
        case "siu.closure": return ViewerText.text("job.siu.closure", "Close SIU investigation", language: l)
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
        case "reportedBy": return ViewerText.text("jobfield.reportedBy", "Reported by", language: l)
        case "reporterAccount": return ViewerText.text("jobfield.reporterAccount", "The reporter's own account", language: l)
        case "supportNeeds": return ViewerText.text("jobfield.supportNeeds", "Immediate support needs", language: l)
        case "conflicts": return ViewerText.text("jobfield.conflicts", "Conflicts of interest checked", language: l)
        case "impartialReviewer": return ViewerText.text("jobfield.impartialReviewer", "Impartial reviewer", language: l)
        case "allegation": return ViewerText.text("jobfield.allegation", "Allegation", language: l)
        case "conduct": return ViewerText.text("jobfield.conduct", "Conduct alleged", language: l)
        case "policyVersion": return ViewerText.text("jobfield.policyVersion", "Policy and version", language: l)
        case "periodFrom": return ViewerText.text("jobfield.periodFrom", "Period from", language: l)
        case "periodTo": return ViewerText.text("jobfield.periodTo", "Period to", language: l)
        case "response": return ViewerText.text("jobfield.response", "Respondent's response", language: l)
        case "outcome": return ViewerText.text("jobfield.outcome", "Outcome", language: l)
        case "standard": return ViewerText.text("jobfield.standard", "Standard of proof", language: l)
        case "reasoning": return ViewerText.text("jobfield.reasoning", "Reasons", language: l)
        case "source": return ViewerText.text("jobfield.source", "Source", language: l)
        case "receivedDay": return ViewerText.text("jobfield.receivedDay", "Received on", language: l)
        case "access": return ViewerText.text("jobfield.access", "Who may see it", language: l)
        case "transfers": return ViewerText.text("jobfield.transfers", "Transfers", language: l)
        case "point": return ViewerText.text("jobfield.point", "Point compared", language: l)
        case "speakerA": return ViewerText.text("jobfield.speakerA", "First account by", language: l)
        case "speakerB": return ViewerText.text("jobfield.speakerB", "Second account by", language: l)
        case "difference": return ViewerText.text("jobfield.difference", "Kind of difference", language: l)
        case "nextAction": return ViewerText.text("jobfield.nextAction", "Next action", language: l)
        case "allegations": return ViewerText.text("jobfield.allegations", "Allegations decided", language: l)
        case "respondentAccount": return ViewerText.text("jobfield.respondentAccount", "The respondent's account", language: l)
        case "uncertainty": return ViewerText.text("jobfield.uncertainty", "What remains uncertain", language: l)
        case "authorisedBy": return ViewerText.text("jobfield.authorisedBy", "Closure authorised by", language: l)
        case "permittedCommunications": return ViewerText.text("jobfield.permittedCommunications", "Permitted communications", language: l)
        case "reopenCriteria": return ViewerText.text("jobfield.reopenCriteria", "Reopening criteria", language: l)
        case "retention": return ViewerText.text("jobfield.retention", "Restricted record kept", language: l)
        case "entities": return ViewerText.text("jobfield.entities", "Entities", language: l)
        case "permittedRecords": return ViewerText.text("jobfield.permittedRecords", "Records we may use", language: l)
        case "intendedUsers": return ViewerText.text("jobfield.intendedUsers", "Intended users", language: l)
        case "assumptions": return ViewerText.text("jobfield.assumptions", "Reporting assumptions", language: l)
        case "index": return ViewerText.text("jobfield.index", "Workpaper index", language: l)
        case "kind": return ViewerText.text("jobfield.kind", "Kind of record", language: l)
        case "periodCovered": return ViewerText.text("jobfield.periodCovered", "Period covered", language: l)
        case "preparedBy": return ViewerText.text("jobfield.preparedBy", "Prepared by", language: l)
        case "derivedFrom": return ViewerText.text("jobfield.derivedFrom", "Derived from", language: l)
        case "rowID": return ViewerText.text("jobfield.rowID", "Row", language: l)
        case "day": return ViewerText.text("jobfield.day", "Date", language: l)
        case "account": return ViewerText.text("jobfield.account", "Account", language: l)
        case "direction": return ViewerText.text("jobfield.direction", "Direction", language: l)
        case "amount": return ViewerText.text("jobfield.amount", "Amount", language: l)
        case "reference": return ViewerText.text("jobfield.reference", "Bank reference", language: l)
        case "openingBalance": return ViewerText.text("jobfield.openingBalance", "Opening balance of the account", language: l)
        case "reversalOf": return ViewerText.text("jobfield.reversalOf", "Reverses row", language: l)
        case "treatment": return ViewerText.text("jobfield.treatment", "Treatment of a currency difference", language: l)
        case "purpose": return ViewerText.text("jobfield.purpose", "Purpose (open until established)", language: l)
        case "exception": return ViewerText.text("jobfield.exception", "Exception", language: l)
        case "rows": return ViewerText.text("jobfield.rows", "Schedule rows", language: l)
        case "request": return ViewerText.text("jobfield.request", "Document requested", language: l)
        case "requestedFrom": return ViewerText.text("jobfield.requestedFrom", "Requested from", language: l)
        case "schedules": return ViewerText.text("jobfield.schedules", "Schedule rows", language: l)
        case "exceptions": return ViewerText.text("jobfield.exceptions", "Exceptions", language: l)
        case "grossFlow": return ViewerText.text("jobfield.grossFlow", "Gross flow", language: l)
        case "estimatedLoss": return ViewerText.text("jobfield.estimatedLoss", "Estimated loss", language: l)
        case "offsets": return ViewerText.text("jobfield.offsets", "Offsets", language: l)
        case "recoveries": return ViewerText.text("jobfield.recoveries", "Actual recoveries", language: l)
        case "limitations": return ViewerText.text("jobfield.limitations", "Limitations", language: l)
        case "signedOffBy": return ViewerText.text("jobfield.signedOffBy", "Review sign-off by", language: l)
        case "handedOver": return ViewerText.text("jobfield.handedOver", "Report and workpapers handed over", language: l)
        case "outstandingBalances": return ViewerText.text("jobfield.outstandingBalances", "Outstanding balances", language: l)
        case "outstandingDocuments": return ViewerText.text("jobfield.outstandingDocuments", "Outstanding documents", language: l)
        case "referredBy": return ViewerText.text("jobfield.referredBy", "Referred by", language: l)
        case "policyNumber": return ViewerText.text("jobfield.policyNumber", "Policy number", language: l)
        case "claimNumber": return ViewerText.text("jobfield.claimNumber", "Claim number", language: l)
        case "allegedLoss": return ViewerText.text("jobfield.allegedLoss", "Alleged loss", language: l)
        case "lossAmount": return ViewerText.text("jobfield.lossAmount", "Amount claimed", language: l)
        case "referralReason": return ViewerText.text("jobfield.referralReason", "Reason for referral", language: l)
        case "authorisedScope": return ViewerText.text("jobfield.authorisedScope", "Authorised scope", language: l)
        case "receiptDetails": return ViewerText.text("jobfield.receiptDetails", "Receipt details", language: l)
        case "event": return ViewerText.text("jobfield.event", "Event", language: l)
        case "dateAsWritten": return ViewerText.text("jobfield.dateAsWritten", "Date as written in the source", language: l)
        case "time": return ViewerText.text("jobfield.time", "Time", language: l)
        case "timeZone": return ViewerText.text("jobfield.timeZone", "Time zone", language: l)
        case "certainty": return ViewerText.text("jobfield.certainty", "Certainty", language: l)
        case "independent": return ViewerText.text("jobfield.independent", "From an independent record", language: l)
        case "searchKind": return ViewerText.text("jobfield.searchKind", "Kind of search", language: l)
        case "searchSource": return ViewerText.text("jobfield.searchSource", "Searched or supplied by", language: l)
        case "authority": return ViewerText.text("jobfield.authority", "Authority for the search", language: l)
        case "searchResult": return ViewerText.text("jobfield.searchResult", "Result", language: l)
        case "establishedFacts": return ViewerText.text("jobfield.establishedFacts", "Established facts", language: l)
        case "unresolvedIndicators": return ViewerText.text("jobfield.unresolvedIndicators", "Unresolved indicators", language: l)
        case "alternativeExplanations": return ViewerText.text("jobfield.alternativeExplanations", "Alternative explanations", language: l)
        case "identityStatus": return ViewerText.text("jobfield.identityStatus", "Identity", language: l)
        case "identityBasis": return ViewerText.text("jobfield.identityBasis", "Basis for the identity", language: l)
        case "chronology": return ViewerText.text("jobfield.chronology", "Chronology entries", language: l)
        case "outstandingIssues": return ViewerText.text("jobfield.outstandingIssues", "Outstanding issues", language: l)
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
        case "notYetPut": return ViewerText.text("jobchoice.notYetPut", "Not yet put to the respondent", language: l)
        case "awaitingResponse": return ViewerText.text("jobchoice.awaitingResponse", "Put to them — awaiting a response", language: l)
        case "responded": return ViewerText.text("jobchoice.responded", "Responded", language: l)
        case "declined": return ViewerText.text("jobchoice.declined", "Given the chance; declined to respond", language: l)
        case "substantiated": return ViewerText.text("jobchoice.substantiated", "Substantiated", language: l)
        case "notSubstantiated": return ViewerText.text("jobchoice.notSubstantiated", "Not substantiated", language: l)
        case "partlySubstantiated": return ViewerText.text("jobchoice.partlySubstantiated", "Partly substantiated", language: l)
        case "inconclusive": return ViewerText.text("jobchoice.inconclusive", "Inconclusive", language: l)
        case "balanceOfProbabilities": return ViewerText.text("jobchoice.balanceOfProbabilities", "Balance of probabilities", language: l)
        case "preponderance": return ViewerText.text("jobchoice.preponderance", "Preponderance of the evidence", language: l)
        case "clearAndConvincing": return ViewerText.text("jobchoice.clearAndConvincing", "Clear and convincing evidence", language: l)
        case "beyondReasonableDoubt": return ViewerText.text("jobchoice.beyondReasonableDoubt", "Beyond reasonable doubt", language: l)
        case "material": return ViewerText.text("jobchoice.material", "Material disagreement", language: l)
        case "vantagePoint": return ViewerText.text("jobchoice.vantagePoint", "Different vantage point", language: l)
        case "recollection": return ViewerText.text("jobchoice.recollection", "Difference in recollection", language: l)
        case "statement": return ViewerText.text("jobchoice.statement", "Bank statement", language: l)
        case "ledger": return ViewerText.text("jobchoice.ledger", "Ledger", language: l)
        case "invoice": return ViewerText.text("jobchoice.invoice", "Invoice", language: l)
        case "contract": return ViewerText.text("jobchoice.contract", "Contract", language: l)
        case "other": return ViewerText.text("jobchoice.other", "Other", language: l)
        case "debit": return ViewerText.text("jobchoice.debit", "Debit (money out)", language: l)
        case "credit": return ViewerText.text("jobchoice.credit", "Credit (money in)", language: l)
        case "brokenChain": return ViewerText.text("jobchoice.brokenChain", "Broken chain", language: l)
        case "unmatchedTotal": return ViewerText.text("jobchoice.unmatchedTotal", "Unmatched total", language: l)
        case "duplicateInvoice": return ViewerText.text("jobchoice.duplicateInvoice", "Duplicate invoice", language: l)
        case "duplicatePayment": return ViewerText.text("jobchoice.duplicatePayment", "Duplicate payment", language: l)
        case "missingStatement": return ViewerText.text("jobchoice.missingStatement", "Missing statement", language: l)
        case "exact": return ViewerText.text("jobchoice.exact", "Exact", language: l)
        case "approximate": return ViewerText.text("jobchoice.approximate", "Approximate", language: l)
        case "uncertain": return ViewerText.text("jobchoice.uncertain", "Uncertain", language: l)
        case "affectsClaim": return ViewerText.text("jobchoice.affectsClaim", "Affects the claim", language: l)
        case "innocentInconsistency": return ViewerText.text("jobchoice.innocentInconsistency", "Innocent inconsistency", language: l)
        case "unclear": return ViewerText.text("jobchoice.unclear", "Not yet clear", language: l)
        case "localRecords": return ViewerText.text("jobchoice.localRecords", "Search of local claim records", language: l)
        case "suppliedExternalReport": return ViewerText.text("jobchoice.suppliedExternalReport", "Supplied external match report (not searched here)", language: l)
        case "authorizedExternalSearch": return ViewerText.text("jobchoice.authorizedExternalSearch", "Authorised external search", language: l)
        case "tentative": return ViewerText.text("jobchoice.tentative", "Tentative — similar name, not confirmed", language: l)
        case "confirmed": return ViewerText.text("jobchoice.confirmed", "Confirmed by a reviewer's decision", language: l)
        case "returnToClaims": return ViewerText.text("jobchoice.returnToClaims", "Returned to the claims handler", language: l)
        case "referDOI": return ViewerText.text("jobchoice.referDOI", "Referred to the insurance regulator", language: l)
        case "referNICB": return ViewerText.text("jobchoice.referNICB", "Referred to the industry fraud bureau", language: l)
        case "referLawEnforcement": return ViewerText.text("jobchoice.referLawEnforcement", "Referred to law enforcement", language: l)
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
        case "hr.reviewerIsReporter": return ViewerText.text("jobrule.hr.reviewerIsReporter", "The reviewer must not be the person who reported.", language: l)
        case "hr.periodOrder": return ViewerText.text("jobrule.hr.periodOrder", "The period ends before it starts.", language: l)
        case "hr.responseFirst": return ViewerText.text("jobrule.hr.responseFirst", "Put the allegation to the respondent before deciding it.", language: l)
        case "hr.materialNeedsAllegation": return ViewerText.text("jobrule.hr.materialNeedsAllegation", "Link the allegation a material disagreement affects.", language: l)
        case "hr.allegationUndecided": return ViewerText.text("jobrule.hr.allegationUndecided", "An allegation in the memo has no outcome yet.", language: l)
        case "fa.currencyMismatch": return ViewerText.text("jobrule.fa.currencyMismatch", "Amounts compared here must be in one currency.", language: l)
        case "fa.duplicatePaymentNeedsTwoDebits": return ViewerText.text("jobrule.fa.duplicatePaymentNeedsTwoDebits", "A duplicate payment needs two debits in the schedule that are not reversed; a duplicate invoice is not a duplicate payment.", language: l)
        case "fa.reversal.selfReference": return ViewerText.text("jobrule.fa.reversal.selfReference", "A movement cannot reverse itself.", language: l)
        case "fa.reversal.originalMissing": return ViewerText.text("jobrule.fa.reversal.originalMissing", "The movement it reverses is not in the schedule.", language: l)
        case "fa.reversal.reversalNotReadable": return ViewerText.text("jobrule.fa.reversal.reversalNotReadable", "The reversal needs a readable amount and a stated currency first.", language: l)
        case "fa.reversal.originalNotEligible": return ViewerText.text("jobrule.fa.reversal.originalNotEligible", "The movement it reverses has no readable amount in a stated currency.", language: l)
        case "fa.reversal.chained": return ViewerText.text("jobrule.fa.reversal.chained", "A reversal cannot reverse another reversal, or be reversed itself.", language: l)
        case "fa.reversal.alsoPaired": return ViewerText.text("jobrule.fa.reversal.alsoPaired", "This row is already paired with another; it would be counted twice.", language: l)
        case "fa.reversal.crossCurrency": return ViewerText.text("jobrule.fa.reversal.crossCurrency", "The reversal is in another currency — record how the difference is treated first.", language: l)
        case "fa.reversal.sameDirection": return ViewerText.text("jobrule.fa.reversal.sameDirection", "The reversal must run in the opposite direction to the movement it reverses.", language: l)
        case "fa.reversal.exceedsOutstanding": return ViewerText.text("jobrule.fa.reversal.exceedsOutstanding", "The reversal is larger than what remains of the movement it reverses.", language: l)
        case "siu.exactNeedsDay": return ViewerText.text("jobrule.siu.exactNeedsDay", "An exact time needs its date.", language: l)
        case "siu.authorityRequired": return ViewerText.text("jobrule.siu.authorityRequired", "An external search needs the authority it is made under.", language: l)
        case "siu.identityNotDecided": return ViewerText.text("jobrule.siu.identityNotDecided", "No reviewer has decided that these are the same person; keep the identity tentative.", language: l)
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
