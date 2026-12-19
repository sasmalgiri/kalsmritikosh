//
//  CaseJobExpansionInvestigator.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the investigator's ten expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). The six pilot jobs keep their own screens (S1–S6); these run on the professional-job engine.
//

import Foundation

extension CaseJobCatalog {

    static let investigatorExpansion: [CaseJobDefinition] = [
        // One record per competing explanation: what would support it, what could disprove it, what to seek first.
        CaseJobDefinition("inv.analysis", .investigator, order: 3, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("explanation", .text, required: true),
            CaseJobField("wouldSupport", .longText, required: true), CaseJobField("couldDisprove", .longText, required: true),
            CaseJobField("seekFirst", .text, required: true), CaseJobField("workingAssumptions", .longText), CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "explanation", open: CaseJobCondition("conclusion", [""])),
        // Roles, dates and reported actions kept apart; a reported action stays attributed to whoever described it.
        CaseJobDefinition("inv.subject-dossier", .investigator, order: 5, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true), CaseJobField("subjectKind", .choice, required: true, choices: ["person", "organisation"]),
            CaseJobField("role", .text, required: true), CaseJobField("roleDates", .text), CaseJobField("reportedActions", .longText),
            CaseJobField("reportedBy", .text),
        ], citations: .required, title: "name"),
        identity("inv.identity-resolution", .investigator, order: 6),
        // A named schedule's rows, each resting on its source; missing dates, units and duplicates flagged.
        CaseJobDefinition("inv.data-lab", .investigator, order: 7, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("scheduleName", .text, required: true), CaseJobField("rowRef", .text, required: true),
            CaseJobField("item", .evidence, required: true), CaseJobField("day", .day), CaseJobField("value", .text), CaseJobField("unit", .text),
            CaseJobField("quality", .choice, required: true, choices: ["complete", "missingDate", "missingUnit", "duplicate"]),
            CaseJobField("duplicateOf", .records, when: CaseJobCondition("quality", ["duplicate"]), recordsOf: ["inv.data-lab"]),
        ], citations: .required, title: "rowRef"),
        // Who did what, when and where; estimated times and disputed or suggested relationships marked.
        chronology("inv.linkage", .investigator, order: 8, [
            CaseJobField("linkKind", .choice, required: true, choices: ["event", "transfer", "communication", "relationship"]),
            CaseJobField("who", .text, required: true),
            CaseJobField("counterpart", .text, when: CaseJobCondition("linkKind", ["transfer", "communication", "relationship"])),
            CaseJobField("place", .text),
            CaseJobField("relationshipStatus", .choice, required: true, choices: ["established", "disputed", "suggested"]),
        ], open: CaseJobCondition("relationshipStatus", ["disputed", "suggested"])),
        // The Admiralty grades: the source's reliability and the information's credibility, rated apart.
        CaseJobDefinition("inv.source-reliability", .investigator, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("authorship", .text, required: true),
            CaseJobField("accessToEvent", .longText, required: true), CaseJobField("completeness", .longText, required: true),
            CaseJobField("dependence", .longText, required: true),
            CaseJobField("reliability", .choice, required: true, choices: SourceReliabilityGrade.allCases.map(\.rawValue)),
            CaseJobField("credibility", .choice, required: true, choices: InformationCredibilityGrade.allCases.map(\.rawValue)),
            CaseJobField("corroboratedBy", .evidence, when: CaseJobCondition("credibility", [InformationCredibilityGrade.one.rawValue])),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .optional, title: "authorship"),
        CaseJobDefinition("inv.methods", .investigator, order: 10, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true),
            CaseJobField("method", .choice, required: true, choices: ["competingHypotheses", "sequenceTest", "comparison", "other"]),
            CaseJobField("whyThisMethod", .longText, required: true), CaseJobField("hypotheses", .longText, required: true),
            CaseJobField("evidenceConsidered", .evidence, required: true), CaseJobField("ranking", .longText),
            CaseJobField("whatWouldChange", .longText, required: true), CaseJobField("workingAssumptions", .longText),
            CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        causal("inv.causal-analysis", .investigator, order: 12, [
            CaseJobField("problem", .longText, required: true),
            CaseJobField("causeLevel", .choice, required: true, choices: ["immediate", "underlying"]),
        ]),
        actions("inv.capa-register", .investigator, order: 14, [
            CaseJobField("measureKind", .choice, required: true, choices: ["corrective", "preventive"]),
            CaseJobField("successTest", .longText, required: true),
        ]),
        review("inv.effectiveness-review", .investigator, order: 15, of: "inv.capa-register"),
    ]
}
