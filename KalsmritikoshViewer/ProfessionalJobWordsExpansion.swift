//
//  ProfessionalJobWordsExpansion.swift
//  KalsmritikoshViewer
//
//  The words of the expansion jobs (SyncCore CaseJobExpansion*): titles (Appendix A's mobile titles), field labels by
//  stable field ID, choices by stable value and rule messages by stable rule ID — asked by ProfessionalJobWords when its
//  own tables have no entry. Every literal is in the Viewer catalogue (ten machine-draft translations, needs_review).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum ExpansionJobWords {

    static func title(_ jobID: String, _ l: String) -> String? {
        switch jobID {
        case "inv.analysis": return ViewerText.text("job.inv.analysis", "Investigation plan", language: l)
        case "inv.subject-dossier": return ViewerText.text("job.inv.subject-dossier", "People and organisations", language: l)
        case "inv.identity-resolution": return ViewerText.text("job.inv.identity-resolution", "Resolve a possible identity match", language: l)
        case "inv.data-lab": return ViewerText.text("job.inv.data-lab", "Evidence schedules", language: l)
        case "inv.linkage": return ViewerText.text("job.inv.linkage", "Chronology and links", language: l)
        case "inv.source-reliability": return ViewerText.text("job.inv.source-reliability", "Assess a source", language: l)
        case "inv.methods": return ViewerText.text("job.inv.methods", "Test an explanation", language: l)
        case "inv.causal-analysis": return ViewerText.text("job.inv.causal-analysis", "Assess contributing factors", language: l)
        case "inv.capa-register": return ViewerText.text("job.inv.capa-register", "Corrective actions", language: l)
        case "inv.effectiveness-review": return ViewerText.text("job.inv.effectiveness-review", "Review action outcomes", language: l)
        default: return nil
        }
    }

    static func field(_ id: String, _ l: String) -> String? {
        switch id {
        case "passages": return ViewerText.text("jobfield.passages", "Linked passages", language: l)
        // Shared by several professions
        case "workingAssumptions": return ViewerText.text("jobfield.workingAssumptions", "Assumptions", language: l)
        case "name": return ViewerText.text("jobfield.name", "Name", language: l)
        case "role": return ViewerText.text("jobfield.role", "Role", language: l)
        case "identifiersCompared": return ViewerText.text("jobfield.identifiersCompared", "Identifiers compared", language: l)
        case "independentIdentifier": return ViewerText.text("jobfield.independentIdentifier", "Independent identifier that matches", language: l)
        case "proposedCause": return ViewerText.text("jobfield.proposedCause", "Proposed cause", language: l)
        case "mechanism": return ViewerText.text("jobfield.mechanism", "Mechanism", language: l)
        case "sequence": return ViewerText.text("jobfield.sequence", "Sequence checked", language: l)
        case "alternatives": return ViewerText.text("jobfield.alternatives", "Alternatives tested", language: l)
        case "unresolvedLinks": return ViewerText.text("jobfield.unresolvedLinks", "Unresolved links", language: l)
        case "determination": return ViewerText.text("jobfield.determination", "Determination", language: l)
        case "whereEvidenceRunsOut": return ViewerText.text("jobfield.whereEvidenceRunsOut", "Where the evidence runs out", language: l)
        case "task": return ViewerText.text("jobfield.task", "Action", language: l)
        case "expectedEvidence": return ViewerText.text("jobfield.expectedEvidence", "Evidence that will show completion", language: l)
        case "completionEvidence": return ViewerText.text("jobfield.completionEvidence", "Completion evidence", language: l)
        case "actionReviewed": return ViewerText.text("jobfield.actionReviewed", "Action reviewed", language: l)
        case "reviewDay": return ViewerText.text("jobfield.reviewDay", "Reviewed on", language: l)
        case "reviewedBy": return ViewerText.text("jobfield.reviewedBy", "Reviewed by", language: l)
        case "evidenceInspected": return ViewerText.text("jobfield.evidenceInspected", "Evidence inspected", language: l)
        case "freshEvidence": return ViewerText.text("jobfield.freshEvidence", "Fresh evidence", language: l)
        case "assessment": return ViewerText.text("jobfield.assessment", "Assessment", language: l)
        case "recurrence": return ViewerText.text("jobfield.recurrence", "Recurrence", language: l)
        case "furtherAction": return ViewerText.text("jobfield.furtherAction", "Further action", language: l)
        case "method": return ViewerText.text("jobfield.method", "Method", language: l)
        case "whyThisMethod": return ViewerText.text("jobfield.whyThisMethod", "Why this method fits", language: l)
        case "evidenceConsidered": return ViewerText.text("jobfield.evidenceConsidered", "Evidence considered", language: l)
        case "authorship": return ViewerText.text("jobfield.authorship", "Author", language: l)
        case "completeness": return ViewerText.text("jobfield.completeness", "Completeness", language: l)
        case "interviewee": return ViewerText.text("jobfield.interviewee", "Interviewee", language: l)
        case "topics": return ViewerText.text("jobfield.topics", "Topics", language: l)
        case "questions": return ViewerText.text("jobfield.questions", "Neutral questions", language: l)
        case "interviewStatus": return ViewerText.text("jobfield.interviewStatus", "Interview status", language: l)
        case "conductedOn": return ViewerText.text("jobfield.conductedOn", "Conducted on", language: l)
        case "responses": return ViewerText.text("jobfield.responses", "Responses", language: l)
        case "corrections": return ViewerText.text("jobfield.corrections", "Corrections made by the interviewee", language: l)
        // Investigator
        case "explanation": return ViewerText.text("jobfield.explanation", "Explanation", language: l)
        case "wouldSupport": return ViewerText.text("jobfield.wouldSupport", "What would support it", language: l)
        case "couldDisprove": return ViewerText.text("jobfield.couldDisprove", "What could disprove it", language: l)
        case "seekFirst": return ViewerText.text("jobfield.seekFirst", "Record or witness to seek first", language: l)
        case "subjectKind": return ViewerText.text("jobfield.subjectKind", "Person or organisation", language: l)
        case "roleDates": return ViewerText.text("jobfield.roleDates", "Dates of the role", language: l)
        case "reportedActions": return ViewerText.text("jobfield.reportedActions", "Reported actions", language: l)
        case "scheduleName": return ViewerText.text("jobfield.scheduleName", "Schedule", language: l)
        case "rowRef": return ViewerText.text("jobfield.rowRef", "Row", language: l)
        case "value": return ViewerText.text("jobfield.value", "Value", language: l)
        case "unit": return ViewerText.text("jobfield.unit", "Unit", language: l)
        case "quality": return ViewerText.text("jobfield.quality", "Row check", language: l)
        case "duplicateOf": return ViewerText.text("jobfield.duplicateOf", "Duplicate of row", language: l)
        case "linkKind": return ViewerText.text("jobfield.linkKind", "Kind of link", language: l)
        case "who": return ViewerText.text("jobfield.who", "Who", language: l)
        case "counterpart": return ViewerText.text("jobfield.counterpart", "With whom", language: l)
        case "relationshipStatus": return ViewerText.text("jobfield.relationshipStatus", "Relationship", language: l)
        case "accessToEvent": return ViewerText.text("jobfield.accessToEvent", "Access to the event", language: l)
        case "dependence": return ViewerText.text("jobfield.dependence", "Possible dependence on another account", language: l)
        case "reliability": return ViewerText.text("jobfield.reliability", "Source reliability (A–F)", language: l)
        case "credibility": return ViewerText.text("jobfield.credibility", "Information credibility (1–6)", language: l)
        case "corroboratedBy": return ViewerText.text("jobfield.corroboratedBy", "Confirmed by (other sources)", language: l)
        case "hypotheses": return ViewerText.text("jobfield.hypotheses", "Hypotheses (one per line)", language: l)
        case "ranking": return ViewerText.text("jobfield.ranking", "Ranking", language: l)
        case "whatWouldChange": return ViewerText.text("jobfield.whatWouldChange", "What would change the ranking", language: l)
        case "causeLevel": return ViewerText.text("jobfield.causeLevel", "Immediate or underlying", language: l)
        case "measureKind": return ViewerText.text("jobfield.measureKind", "Corrective or preventive", language: l)
        case "successTest": return ViewerText.text("jobfield.successTest", "Measurable test of success", language: l)
        default: return nil
        }
    }

    static func choice(_ v: String, _ l: String) -> String? {
        switch v {
        case "mergeProposed": return ViewerText.text("jobchoice.mergeProposed", "Possible match — kept separate until decided", language: l)
        case "mergeConfirmed": return ViewerText.text("jobchoice.mergeConfirmed", "The same person or entity (reviewed match)", language: l)
        case "mergeRejected": return ViewerText.text("jobchoice.mergeRejected", "Not the same — kept separate", language: l)
        case "mergeReversed": return ViewerText.text("jobchoice.mergeReversed", "Match reversed — separated again", language: l)
        case "established": return ViewerText.text("jobchoice.established", "Established", language: l)
        case "notEstablished": return ViewerText.text("jobchoice.notEstablished", "Not established", language: l)
        case "effective": return ViewerText.text("jobchoice.effective", "Effective", language: l)
        case "partiallyEffective": return ViewerText.text("jobchoice.partiallyEffective", "Partly effective", language: l)
        case "ineffective": return ViewerText.text("jobchoice.ineffective", "Not effective", language: l)
        case "noRecurrence": return ViewerText.text("jobchoice.noRecurrence", "No recurrence found", language: l)
        case "recurred": return ViewerText.text("jobchoice.recurred", "Recurred", language: l)
        case "notYetKnown": return ViewerText.text("jobchoice.notYetKnown", "Not yet known", language: l)
        case "planned": return ViewerText.text("jobchoice.planned", "Planned", language: l)
        case "conducted": return ViewerText.text("jobchoice.conducted", "Conducted", language: l)
        case "person": return ViewerText.text("jobchoice.person", "Person", language: l)
        case "organisation": return ViewerText.text("jobchoice.organisation", "Organisation", language: l)
        case "complete": return ViewerText.text("jobchoice.complete", "Complete", language: l)
        case "missingDate": return ViewerText.text("jobchoice.missingDate", "Date missing", language: l)
        case "missingUnit": return ViewerText.text("jobchoice.missingUnit", "Unit missing", language: l)
        case "duplicate": return ViewerText.text("jobchoice.duplicate", "Duplicate row", language: l)
        case "event": return ViewerText.text("jobchoice.event", "Event", language: l)
        case "transfer": return ViewerText.text("jobchoice.transfer", "Transfer", language: l)
        case "communication": return ViewerText.text("jobchoice.communication", "Communication", language: l)
        case "relationship": return ViewerText.text("jobchoice.relationship", "Relationship", language: l)
        case "suggested": return ViewerText.text("jobchoice.suggested", "Suggested — needs review", language: l)
        case "a": return ViewerText.text("jobchoice.admiralty.a", "A — Completely reliable", language: l)
        case "b": return ViewerText.text("jobchoice.admiralty.b", "B — Usually reliable", language: l)
        case "c": return ViewerText.text("jobchoice.admiralty.c", "C — Fairly reliable", language: l)
        case "d": return ViewerText.text("jobchoice.admiralty.d", "D — Not usually reliable", language: l)
        case "e": return ViewerText.text("jobchoice.admiralty.e", "E — Unreliable", language: l)
        case "f": return ViewerText.text("jobchoice.admiralty.f", "F — Reliability cannot be judged", language: l)
        case "one": return ViewerText.text("jobchoice.admiralty.1", "1 — Confirmed by other sources", language: l)
        case "two": return ViewerText.text("jobchoice.admiralty.2", "2 — Probably true", language: l)
        case "three": return ViewerText.text("jobchoice.admiralty.3", "3 — Possibly true", language: l)
        case "four": return ViewerText.text("jobchoice.admiralty.4", "4 — Doubtful", language: l)
        case "five": return ViewerText.text("jobchoice.admiralty.5", "5 — Improbable", language: l)
        case "six": return ViewerText.text("jobchoice.admiralty.6", "6 — Truth cannot be judged", language: l)
        case "competingHypotheses": return ViewerText.text("jobchoice.competingHypotheses", "Compare competing hypotheses", language: l)
        case "sequenceTest": return ViewerText.text("jobchoice.sequenceTest", "Test against the sequence of events", language: l)
        case "comparison": return ViewerText.text("jobchoice.comparison", "Structured comparison", language: l)
        case "immediate": return ViewerText.text("jobchoice.immediate", "Immediate cause", language: l)
        case "underlying": return ViewerText.text("jobchoice.underlying", "Underlying cause", language: l)
        case "corrective": return ViewerText.text("jobchoice.corrective", "Corrective", language: l)
        case "preventive": return ViewerText.text("jobchoice.preventive", "Preventive", language: l)
        default: return nil
        }
    }

    static func rule(_ r: String, _ l: String) -> String? {
        switch r {
        case "bothRecords": return ViewerText.text("jobrule.bothRecords", "Link a passage of each record (first and second account) so both are shown.", language: l)
        case "chron.reconstructedNotExact": return ViewerText.text("jobrule.chron.reconstructedNotExact", "A reconstructed date cannot be exact.", language: l)
        case "chron.describedBeforeEvent": return ViewerText.text("jobrule.chron.describedBeforeEvent", "It cannot have been described before the event.", language: l)
        case "identity.independentIdentifierRequired": return ViewerText.text("jobrule.identity.independentIdentifierRequired", "A match needs an independent identifier (not a name).", language: l)
        case "identity.nameIsNotIdentifier": return ViewerText.text("jobrule.identity.nameIsNotIdentifier", "A name is not an independent identifier.", language: l)
        case "causal.unresolvedLinks": return ViewerText.text("jobrule.causal.unresolvedLinks", "A cause is not established while a link is unresolved.", language: l)
        case "methods.reproducedBySamePerson": return ViewerText.text("jobrule.methods.reproducedBySamePerson", "The sample must be reproduced by someone other than the person who prepared it.", language: l)
        case "methods.twoHypotheses": return ViewerText.text("jobrule.methods.twoHypotheses", "Compare at least two hypotheses (one per line).", language: l)
        case "source.corroborationNotIndependent": return ViewerText.text("jobrule.source.corroborationNotIndependent", "A source cannot confirm itself; choose other sources.", language: l)
        case "dossier.attributionRequired": return ViewerText.text("jobrule.dossier.attributionRequired", "Say who described these actions.", language: l)
        case "datalab.missingDate": return ViewerText.text("jobrule.datalab.missingDate", "A row marked complete needs its date.", language: l)
        case "datalab.missingUnit": return ViewerText.text("jobrule.datalab.missingUnit", "A row with a value needs its unit.", language: l)
        case "review.notIndependent": return ViewerText.text("jobrule.review.notIndependent", "The review must be made by someone other than the action's owner.", language: l)
        case "review.beforeDueDate": return ViewerText.text("jobrule.review.beforeDueDate", "The review is dated before the action's due date.", language: l)
        default: return nil
        }
    }
}
