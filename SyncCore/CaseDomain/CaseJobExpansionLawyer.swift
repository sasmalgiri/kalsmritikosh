//
//  CaseJobExpansionLawyer.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the lawyer / litigation support's fifteen expansion jobs, in professional order, with the Mac's completion
//  rule (WCJobDefinitionsData). Nothing here calculates a limitation period, names a court form or decides a legal
//  question: dates and amounts are typed from the records, and counsel's questions stay open until counsel answers.
//

import Foundation

extension CaseJobCatalog {

    static let knowledgeBasis = ["sawOrHeard", "toldBySomeone", "documentsOnly"]

    static let lawyerExpansion: [CaseJobDefinition] = [
        // Each issue: the parties, what must be established, and whether it is disputed; an unclear issue has a follow-up.
        CaseJobDefinition("law.parties-issues", .lawyer, order: 3, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("issue", .text, required: true), CaseJobField("parties", .longText, required: true), CaseJobField("claim", .text),
            CaseJobField("mustEstablish", .longText, required: true),
            CaseJobField("issueStatus", .choice, required: true, choices: ["disputed", "agreed", "unclear"]),
            CaseJobField("followUp", .longText, when: CaseJobCondition("issueStatus", ["disputed", "unclear"])),
        ], citations: .optional, title: "issue", open: CaseJobCondition("issueStatus", ["unclear"])),
        identity("law.party-resolution", .lawyer, order: 4, [CaseJobField("relatedEntity", .text)]),
        // The operative version and clause; performance needs its evidence; a disputed or not-yet-due obligation stays open.
        CaseJobDefinition("law.obligations", .lawyer, order: 5, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("agreement", .text, required: true), CaseJobField("operativeVersion", .text, required: true),
            CaseJobField("clause", .text, required: true), CaseJobField("obligation", .longText, required: true),
            CaseJobField("obligationTrigger", .text, required: true), CaseJobField("exception", .longText),
            CaseJobField("performance", .choice, required: true, choices: ["performed", "notPerformed", "disputed", "notYetDue"]),
            CaseJobField("performanceEvidence", .evidence, when: CaseJobCondition("performance", ["performed"])),
        ], citations: .required, title: "clause", open: CaseJobCondition("performance", ["disputed", "notYetDue"])),
        // Coding by issue, custodian, date, responsiveness and sensitivity; attachments stay with their family.
        CaseJobDefinition("law.document-coding", .lawyer, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("document", .text, required: true), CaseJobField("item", .evidence, required: true),
            CaseJobField("custodian", .text, required: true), CaseJobField("documentDay", .day),
            CaseJobField("issues", .records, recordsOf: ["law.parties-issues"]),
            CaseJobField("responsiveness", .choice, required: true, choices: ["responsive", "notResponsive", "needsSecondLook"]),
            CaseJobField("sensitivity", .choice, required: true, choices: ["noSensitivity", "confidentialBusiness", "personalData", "privilegeReview"]),
            CaseJobField("familyOf", .records, recordsOf: ["law.document-coding"]), CaseJobField("reasons", .longText),
        ], citations: .none, title: "document", open: CaseJobCondition("responsiveness", ["needsSecondLook"])),
        CaseJobDefinition("law.source-desk", .lawyer, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("authorship", .text, required: true),
            CaseJobField("firsthand", .choice, required: true, choices: ["firsthand", "secondhand", "unknown"]),
            CaseJobField("consistency", .longText, required: true),
            CaseJobField("needsConfirmation", .choice, required: true, choices: ["nothingToConfirm", "authenticity", "completeness", "context"]),
            CaseJobField("reasons", .longText, required: true), CaseJobField("confirmationResult", .longText),
        ], citations: .optional, title: "authorship", open: CaseJobCondition("needsConfirmation", ["authenticity", "completeness", "context"])),
        // The event date apart from the date somebody later described it.
        chronology("law.fact-chronology", .lawyer, order: 10, [CaseJobField("describedOn", .day), CaseJobField("describedBy", .text)]),
        CaseJobDefinition("law.fact-evidence", .lawyer, order: 11, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("proposition", .longText, required: true), CaseJobField("issues", .records, recordsOf: ["law.parties-issues"]),
            CaseJobField("supportingExhibits", .evidence), CaseJobField("contrary", .longText), CaseJobField("witnessLeads", .longText),
            CaseJobField("gaps", .longText), CaseJobField("nextAction", .longText, required: true), CaseJobField("disposition", .longText),
        ], citations: .optional, title: "proposition", open: CaseJobCondition("disposition", [""])),
        CaseJobDefinition("law.witness-profiles", .lawyer, order: 12, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true), CaseJobField("personalKnowledge", .longText, required: true),
            CaseJobField("knowledgeBasis", .choice, required: true, choices: knowledgeBasis),
            CaseJobField("toldBy", .text, when: CaseJobCondition("knowledgeBasis", ["toldBySomeone"])),
            CaseJobField("earlierStatements", .evidence), CaseJobField("issues", .records, recordsOf: ["law.parties-issues"]),
        ], citations: .required, title: "name"),
        // The client's account against the strongest competing account; counsel gets the unresolved questions.
        CaseJobDefinition("law.methods", .lawyer, order: 13, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("clientAccount", .longText, required: true),
            CaseJobField("competingAccount", .longText, required: true), CaseJobField("evidenceConsidered", .evidence),
            CaseJobField("unresolvedQuestions", .longText, required: true), CaseJobField("workingAssumptions", .longText),
            CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        causal("law.causation", .lawyer, order: 14, [
            CaseJobField("allegedAct", .text, required: true), CaseJobField("claimedConsequence", .text, required: true),
            CaseJobField("interveningEvents", .longText, required: true),
        ]),
        // Each head of loss from cited records: period, amount, offsets, disputed part, assumptions and workings.
        CaseJobDefinition("law.damages", .lawyer, order: 15, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("component", .text, required: true), CaseJobField("periodFrom", .day), CaseJobField("periodTo", .day),
            CaseJobField("amount", .money, required: true), CaseJobField("offsets", .money),
            CaseJobField("disputed", .yesNo, required: true),
            CaseJobField("disputedAmount", .money, when: CaseJobCondition("disputed", ["yes"])),
            CaseJobField("workingAssumptions", .longText, required: true), CaseJobField("workings", .longText, required: true),
        ], citations: .required, title: "component"),
        interview("law.deposition", .lawyer, order: 16, doc: "RPT", [
            CaseJobField("conductedBy", .text, required: true),
            CaseJobField("matrix", .records, when: CaseJobCondition("interviewStatus", ["conducted"]), recordsOf: ["law.fact-evidence"]),
            CaseJobField("followUps", .longText),
        ]),
        // An indexed bundle: one identifier per exhibit, each checked against its intended version, issued as an output.
        CaseJobDefinition("law.exhibit-binder", .lawyer, order: 17, pilot: 0, doc: "PRS", op: "seal", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("exhibits", .evidence, required: true),
            CaseJobField("exhibitNumbers", .longText, required: true), CaseJobField("versionsChecked", .yesNo, required: true),
            CaseJobField("objections", .longText),
        ], citations: .none, title: "recipient"),
        actions("law.remediation", .lawyer, order: 20),
        review("law.remediation-review", .lawyer, order: 21, of: "law.remediation", [
            CaseJobField("shortfall", .longText, when: CaseJobCondition("assessment", ["partiallyEffective", "ineffective"])),
            CaseJobField("reportedTo", .text, when: CaseJobCondition("assessment", ["partiallyEffective", "ineffective"])),
        ]),
    ]
}
