//
//  CaseJobExpansionCompliance.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the HR / compliance investigator's ten expansion jobs, in professional order, with the Mac's completion
//  rule (WCJobDefinitionsData; hr.disclosure-review at its corrected revision 2). An endorsement review records what was
//  shown and refers the policy or legal question to the responsible reviewer: the app decides no compliance question.
//

import Foundation

extension CaseJobCatalog {

    static let complianceExpansion: [CaseJobDefinition] = [
        // Who each person is, their reporting line, and what they could personally know (and from whom, if told).
        CaseJobDefinition("hr.parties", .compliance, order: 4, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true),
            CaseJobField("partyRole", .choice, required: true, choices: ["complainant", "respondent", "witness", "manager", "other"]),
            CaseJobField("reportsTo", .text), CaseJobField("couldKnow", .longText, required: true),
            CaseJobField("knowledgeBasis", .choice, required: true, choices: knowledgeBasis),
            CaseJobField("toldBy", .text, when: CaseJobCondition("knowledgeBasis", ["toldBySomeone"])),
        ], citations: .optional, title: "name"),
        // Names, usernames and organisational changes resolved before conduct is attributed to a person.
        identity("hr.name-resolution", .compliance, order: 5, [CaseJobField("organisationalChange", .longText)]),
        // Policies, rosters, messages and reports indexed; requests tracked; missing periods written down.
        CaseJobDefinition("hr.evidence-register", .compliance, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("document", .text, required: true),
            CaseJobField("docKind", .choice, required: true, choices: ["policy", "roster", "message", "reportingRecord", "businessDocument", "other"]),
            CaseJobField("requestStatus", .choice, required: true, choices: ["held", "requested", "refused", "notAvailable"]),
            CaseJobField("item", .evidence, when: CaseJobCondition("requestStatus", ["held"])), CaseJobField("periodCovered", .text),
            CaseJobField("requestedFrom", .text, when: CaseJobCondition("requestStatus", ["requested", "refused"])),
            CaseJobField("missingPeriods", .longText),
        ], citations: .none, title: "document", open: CaseJobCondition("requestStatus", ["requested"])),
        // Complaints, management responses and later events; a reconstructed date says how it was reconstructed.
        chronology("hr.incident-timeline", .compliance, order: 8, [
            CaseJobField("eventKind", .choice, required: true, choices: ["incident", "complaint", "managementResponse", "laterEvent"]),
            CaseJobField("reconstructed", .yesNo, required: true),
            CaseJobField("reconstructionBasis", .longText, when: CaseJobCondition("reconstructed", ["yes"])),
        ]),
        // Neutral questions; parties interviewed separately (or why not); responses and corrections kept.
        interview("hr.interview-prep", .compliance, order: 9, doc: "INT", [
            CaseJobField("interviewedSeparately", .yesNo, required: true),
            CaseJobField("reasons", .longText, when: CaseJobCondition("interviewedSeparately", ["no"])),
        ]),
        // Each material assertion against opportunity to observe, consistency and independent records.
        CaseJobDefinition("hr.credibility", .compliance, order: 11, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("assertion", .text, required: true), CaseJobField("speaker", .text, required: true),
            CaseJobField("opportunityToObserve", .longText, required: true), CaseJobField("consistency", .longText, required: true),
            CaseJobField("independentRecords", .evidence),
            CaseJobField("credibilityAssessment", .choice, required: true, choices: ["supported", "partlySupported", "notSupported", "unableToAssess"]),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .required, title: "assertion"),
        CaseJobDefinition("hr.disclosure-review", .compliance, order: 12, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("shownOn", .day, required: true),
            CaseJobField("whereShown", .text, required: true), CaseJobField("sponsorshipTerms", .evidence),
            CaseJobField("connection", .longText, required: true),
            CaseJobField("disclosureFound", .choice, required: true, choices: ["disclosed", "notDisclosed", "unclear"]),
            CaseJobField("disclosureWhereWhen", .text, when: CaseJobCondition("disclosureFound", ["disclosed"])),
            CaseJobField("questionReferred", .longText, required: true), CaseJobField("referredTo", .member, required: true),
            CaseJobField("reviewerResponse", .longText),
        ], citations: .optional, title: "whereShown", open: CaseJobCondition("reviewerResponse", [""])),
        // Only where a breach is supported (a substantiated or partly substantiated allegation).
        causal("hr.root-cause", .compliance, order: 13, [
            CaseJobField("breach", .records, required: true, recordsOf: ["hr.allegations"]),
            CaseJobField("factor", .choice, required: true, choices: ["supervision", "incentives", "reportingChannels", "processDesign", "other"]),
        ]),
        actions("hr.corrective-actions", .compliance, order: 15, [CaseJobField("approvedBy", .member, required: true)]),
        review("hr.action-review", .compliance, order: 16, of: "hr.corrective-actions", [CaseJobField("followUpConcerns", .longText)]),
    ]
}
