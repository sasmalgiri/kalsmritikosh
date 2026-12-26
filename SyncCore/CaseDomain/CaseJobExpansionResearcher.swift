//
//  CaseJobExpansionResearcher.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the researcher / historian's twelve expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). The transcription stays exactly as the source reads (the pilot's rule); corrections are logged
//  against the issued version beside the reading they replace, never written over it.
//

import Foundation

extension CaseJobCatalog {

    static let researcherExpansion: [CaseJobDefinition] = [
        // The agreed inclusion rules applied item by item; an exclusion or inaccessible item says why.
        CaseJobDefinition("res.screening", .researcher, order: 4, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("screenedItem", .text, required: true), CaseJobField("catalogue", .records, recordsOf: ["res.corpus-catalogue"]),
            CaseJobField("item", .evidence), CaseJobField("inclusionRule", .text, required: true),
            CaseJobField("screeningDecision", .choice, required: true, choices: ["included", "excluded", "inaccessible", "pendingScreening"]),
            CaseJobField("reasons", .longText, when: CaseJobCondition("screeningDecision", ["excluded", "inaccessible"])),
            CaseJobField("accessAttempt", .longText, when: CaseJobCondition("screeningDecision", ["inaccessible"])),
        ], citations: .optional, title: "screenedItem", open: CaseJobCondition("screeningDecision", ["pendingScreening"])),
        // Who produced the source, for whom, when and why; copied accounts and later revisions identified.
        CaseJobDefinition("res.source-criticism", .researcher, order: 5, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("producedBy", .text, required: true),
            CaseJobField("producedFor", .text, required: true), CaseJobField("producedWhen", .text, required: true),
            CaseJobField("sourcePurpose", .longText, required: true), CaseJobField("copiedFrom", .evidence),
            CaseJobField("laterRevision", .yesNo, required: true),
            CaseJobField("revisionNote", .longText, when: CaseJobCondition("laterRevision", ["yes"])),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .optional, title: "producedBy"),
        // Name variants, changed place names and ambiguous identities: a reviewed, reversible authority record.
        identity("res.authority-control", .researcher, order: 7, [
            CaseJobField("authorityKind", .choice, required: true, choices: ["personName", "placeName", "organisationName"]),
            CaseJobField("preferredForm", .text, required: true), CaseJobField("variantForms", .longText),
            CaseJobField("periodOfUse", .text),
        ]),
        // One coded observation; a reported result is linked to the data that should support it (or the gap is open).
        CaseJobDefinition("res.extraction", .researcher, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("codingTable", .text, required: true), CaseJobField("code", .text, required: true),
            CaseJobField("observation", .longText, required: true), CaseJobField("sourceTranscription", .records, recordsOf: ["res.transcription"]),
            CaseJobField("reportedResult", .text),
            CaseJobField("linkStatus", .choice, required: true, choices: ["linkedToData", "dataNotFound", "noReportedResult"]),
            CaseJobField("supportingData", .evidence, when: CaseJobCondition("linkStatus", ["linkedToData"])),
            CaseJobField("workingAssumptions", .longText),
        ], citations: .required, title: "code", open: CaseJobCondition("linkStatus", ["dataNotFound"])),
        // A method fitted to the question; a rerun only where inputs and permissions allow, discrepancies recorded.
        CaseJobDefinition("res.methods", .researcher, order: 10, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true),
            CaseJobField("method", .choice, required: true, choices: ["closeReading", "comparativeMethod", "quantitativeAnalysis", "reproduction", "other"]),
            CaseJobField("whyThisMethod", .longText, required: true),
            CaseJobField("inputs", .records, required: true, recordsOf: ["res.extraction", "res.transcription"]),
            CaseJobField("permissionsChecked", .yesNo, required: true),
            CaseJobField("rerunResult", .choice, choices: ["matched", "differed", "notRerun"], when: CaseJobCondition("method", ["reproduction"])),
            CaseJobField("discrepancies", .longText, when: CaseJobCondition("rerunResult", ["differed"])),
            CaseJobField("workingAssumptions", .longText), CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        // Event dates apart from later descriptions; a proposed period boundary is justified.
        chronology("res.chronology", .researcher, order: 11, [
            CaseJobField("describedOn", .day), CaseJobField("describedBy", .text),
            CaseJobField("periodBoundary", .yesNo, required: true),
            CaseJobField("boundaryJustification", .longText, when: CaseJobCondition("periodBoundary", ["yes"])),
        ]),
        // Comparable biographies across a group; a suggested relationship waits for review; selection bias written down.
        CaseJobDefinition("res.prosopography", .researcher, order: 12, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true), CaseJobField("group", .text, required: true), CaseJobField("role", .text, required: true),
            CaseJobField("comparableAttributes", .longText, required: true), CaseJobField("relationships", .longText),
            CaseJobField("relationshipStatus", .choice, required: true, choices: ["established", "suggested"]),
            CaseJobField("gaps", .longText), CaseJobField("selectionBias", .longText, required: true),
        ], citations: .required, title: "name", open: CaseJobCondition("relationshipStatus", ["suggested"])),
        CaseJobDefinition("res.alternative", .researcher, order: 14, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .text, required: true), CaseJobField("reconstruction", .longText, required: true),
            CaseJobField("distinguishingEvidence", .longText, required: true),
            CaseJobField("testResult", .choice, required: true, choices: ["notYetTested", "supported", "weakened", "ruledOut"]),
            CaseJobField("reasons", .longText, when: CaseJobCondition("testResult", ["supported", "weakened", "ruledOut"])),
            CaseJobField("nextAction", .longText),
        ], citations: .required, title: "reconstruction", open: CaseJobCondition("testResult", ["notYetTested"])),
        causal("res.causal", .researcher, order: 15, [
            CaseJobField("contextualConditions", .longText, required: true), CaseJobField("confounders", .longText, required: true),
            CaseJobField("limitsOfInference", .longText, required: true),
        ]),
        // The annotated edition, scholarly account or integrity report, issued as a checked output.
        CaseJobDefinition("res.edition", .researcher, order: 17, pilot: 0, doc: "EDN", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true),
            CaseJobField("editionKind", .choice, required: true, choices: ["annotatedEdition", "scholarlyAccount", "integrityReport"]),
            CaseJobField("methods", .longText, required: true),
            CaseJobField("editedTranscriptions", .records, required: true, recordsOf: ["res.transcription"]),
            CaseJobField("sourceNotes", .longText, required: true), CaseJobField("counterevidence", .longText, required: true),
            CaseJobField("openQuestions", .longText, required: true),
        ], citations: .none, title: "recipient"),
        // A correction logged against the issued version, the reading as issued kept beside the corrected one.
        actions("res.errata", .researcher, order: 18, [
            CaseJobField("edition", .records, required: true, recordsOf: ["res.edition"]), CaseJobField("issuedVersion", .text, required: true),
            CaseJobField("correctionKind", .choice, required: true, choices: ["correctedReading", "changedData", "otherCorrection"]),
            CaseJobField("before", .longText, required: true), CaseJobField("after", .longText, required: true),
        ]),
        review("res.errata-review", .researcher, order: 19, of: "res.errata", [
            CaseJobField("affects", .choice, required: true, choices: ["argument", "tables", "chronology", "annotations", "nothingElse"]),
            CaseJobField("linkedPassagesUpdated", .yesNo, required: true),
            CaseJobField("updateNote", .longText, when: CaseJobCondition("linkedPassagesUpdated", ["yes"])),
        ]),
    ]
}

extension CaseExpansionRules {

    static func researcherRules(_ jobID: String, _ v: [String: String]) -> [CaseJobProblem] {
        switch jobID {
        case "res.source-criticism":
            // A copy is copied from another source, not from itself.
            let item = Set(CaseJobRules.ids(v["item"]))
            return CaseJobRules.ids(v["copiedFrom"]).contains(where: item.contains) ? [CaseJobProblem("copiedFrom", "res.copiedFromItself")] : []
        case "res.extraction":
            return !blank(v, "reportedResult") && v["linkStatus"] == "noReportedResult" ? [CaseJobProblem("linkStatus", "res.resultNeedsLink")] : []
        case "res.methods":
            // A rerun is reported only where the permissions were checked.
            let rerun = ["matched", "differed"].contains(v["rerunResult"] ?? "")
            return v["method"] == "reproduction" && rerun && v["permissionsChecked"] == "no" ? [CaseJobProblem("permissionsChecked", "res.rerunWithoutPermission")] : []
        case "res.errata-review":
            // A correction that changes the argument, tables, chronology or annotations is effective only once they are updated.
            let affects = !blank(v, "affects") && v["affects"] != "nothingElse"
            let effective = v["assessment"] == WorkflowEffectivenessAssessment.effective.rawValue
            return affects && effective && v["linkedPassagesUpdated"] == "no" ? [CaseJobProblem("linkedPassagesUpdated", "res.passagesNotUpdated")] : []
        default: return []
        }
    }
}
