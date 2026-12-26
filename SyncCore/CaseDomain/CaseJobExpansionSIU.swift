//
//  CaseJobExpansionSIU.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the insurance SIU's nine expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData; siu.red-flags posts an ALG by siu.red-flags.weigh). Searches outside the insurer's own records
//  name their authority (the shared SIUSearchKind rule); an examination under oath goes through an authorised professional.
//

import Foundation

extension CaseJobCatalog {

    static let siuExpansion: [CaseJobDefinition] = [
        // Each indicator beside its ordinary explanations and the evidence that would tell them apart.
        CaseJobDefinition("siu.red-flags", .siu, order: 3, pilot: 0, doc: "ALG", op: "weigh", kind: .register, fields: [
            CaseJobField("indicator", .text, required: true), CaseJobField("ordinaryExplanations", .longText, required: true),
            CaseJobField("distinguishingEvidence", .longText, required: true),
            CaseJobField("weight", .choice, required: true, choices: ["notYetTested", "explained", "stillUnexplained"]),
            CaseJobField("reasons", .longText, when: CaseJobCondition("weight", ["explained", "stillUnexplained"])),
        ], citations: .required, title: "indicator", open: CaseJobCondition("weight", ["notYetTested"])),
        CaseJobDefinition("siu.claimant-workup", .siu, order: 4, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true),
            CaseJobField("partyRole", .choice, required: true, choices: ["claimant", "insured", "provider", "witness", "other"]),
            CaseJobField("connectionToLoss", .longText, required: true), CaseJobField("insuredProperty", .text),
            CaseJobField("recordBasis", .text, required: true),
        ], citations: .required, title: "name"),
        // Identities and aliases verified on independent identifiers before people, addresses or prior claims are linked.
        identity("siu.identity", .siu, order: 5, [CaseJobField("linksTo", .longText)]),
        CaseJobDefinition("siu.prior-claims", .siu, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("priorClaim", .text, required: true), CaseJobField("lossDay", .day), CaseJobField("property", .text, required: true),
            CaseJobField("overlap", .choice, required: true, choices: ["sameProperty", "overlappingDates", "both", "noOverlap"]),
            CaseJobField("relevance", .longText, required: true),
            CaseJobField("searchKind", .choice, required: true, choices: SIUSearchKind.allCases.map(\.rawValue)),
            CaseJobField("authority", .text),
        ], citations: .optional, title: "priorClaim"),
        // Original, contemporary, independent; material records confirmed with whoever made them.
        CaseJobDefinition("siu.source-vetting", .siu, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true),
            CaseJobField("originality", .choice, required: true, choices: ["original", "copy", "unknown"]),
            CaseJobField("contemporary", .yesNo, required: true), CaseJobField("independent", .yesNo, required: true),
            CaseJobField("confirmationSought", .longText),
            CaseJobField("confirmationStatus", .choice, required: true, choices: ["confirmedBySource", "notConfirmed", "confirmationPending", "notSought"]),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .optional, title: "reasons", open: CaseJobCondition("confirmationStatus", ["confirmationPending"])),
        interview("siu.euo-prep", .siu, order: 11, doc: "INT", [
            CaseJobField("underOath", .yesNo, required: true),
            CaseJobField("authorisedProfessional", .text, when: CaseJobCondition("underOath", ["yes"])),
        ]),
        causal("siu.causation", .siu, order: 12, [
            CaseJobField("extentOfLoss", .longText, required: true), CaseJobField("specialistEvidence", .longText, required: true),
        ]),
        actions("siu.recovery-actions", .siu, order: 14, [
            CaseJobField("actionKind", .choice, required: true, choices: ["referral", "recoveryRequest"]),
            CaseJobField("sentTo", .text, required: true), CaseJobField("approvedBy", .member, required: true),
            CaseJobField("acknowledgedOn", .day, when: CaseJobCondition("status", ["acknowledged", "resolved"])),
            CaseJobField("expectedAmount", .money),
        ]),
        review("siu.action-review", .siu, order: 15, of: "siu.recovery-actions", [
            CaseJobField("referralResponse", .longText, required: true), CaseJobField("amountReceived", .money),
            CaseJobField("assessmentChanged", .yesNo, required: true),
            CaseJobField("fileUpdate", .longText, when: CaseJobCondition("assessmentChanged", ["yes"])),
        ]),
    ]
}
