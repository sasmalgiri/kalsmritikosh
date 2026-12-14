//
//  CaseJobExpansionIndividual.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the individual / family's sixteen expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). Plain words for a person sorting their own papers. Health papers and sensitive family papers
//  are restricted (only people who work on or review the case see them; never in an output) and a selected health paper
//  goes into a shared copy only when the person says so and the recipient is one they allowed. Dates come from the
//  papers; nothing here calculates a legal deadline or names an official form.
//

import Foundation

extension CaseJobCatalog {

    static let individualExpansion: [CaseJobDefinition] = [
        // Current, superseded and corrected versions of one official document; the one in force on the disputed day.
        CaseJobDefinition("ind.document-versions", .individual, order: 3, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("document", .text, required: true), CaseJobField("item", .evidence, required: true),
            CaseJobField("versionLabel", .text, required: true), CaseJobField("issuedBy", .text, required: true),
            CaseJobField("periodFrom", .day, required: true),
            CaseJobField("periodTo", .day, when: CaseJobCondition("versionState", ["supersededVersion"])),
            CaseJobField("versionState", .choice, required: true, choices: ["currentVersion", "supersededVersion", "correctedVersion"]),
            CaseJobField("correctionNote", .longText, when: CaseJobCondition("versionState", ["correctedVersion"])),
            CaseJobField("disputedEventDay", .day),
        ], citations: .optional, title: "versionLabel"),
        // Work or education papers grouped by employer or institution, each a dated record with its source.
        CaseJobDefinition("ind.career-education", .individual, order: 4, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("organisation", .text, required: true),
            CaseJobField("recordKind", .choice, required: true, choices: ["appointmentLetter", "payslip", "qualification", "correspondence", "other"]),
            CaseJobField("item", .evidence, required: true), CaseJobField("day", .day, required: true),
            CaseJobField("whatItShows", .longText, required: true), CaseJobField("amount", .money),
        ], citations: .required, title: "whatItShows"),
        // Family papers grouped by person and relationship; sensitive papers say who may receive them (and stay restricted).
        CaseJobDefinition("ind.family-records", .individual, order: 5, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("person", .text, required: true), CaseJobField("relationship", .text, required: true),
            CaseJobField("item", .evidence, required: true),
            CaseJobField("recordKind", .choice, required: true, choices: ["birthRecord", "marriageRecord", "deathRecord", "identityDocument", "schoolRecord", "other"]),
            CaseJobField("sensitive", .yesNo, required: true),
            CaseJobField("authorisedRecipients", .longText, when: CaseJobCondition("sensitive", ["yes"])),
            CaseJobField("authorityBasis", .longText, when: CaseJobCondition("sensitive", ["yes"])),
        ], citations: .optional, title: "person"),
        // Property papers tied to the right property; a photograph says where its date comes from.
        CaseJobDefinition("ind.property", .individual, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("property", .text, required: true),
            CaseJobField("recordKind", .choice, required: true, choices: ["agreement", "receipt", "notice", "inspection", "photograph", "other"]),
            CaseJobField("item", .evidence, required: true), CaseJobField("day", .day, required: true),
            CaseJobField("dateSource", .choice, choices: ["takenOnCamera", "writtenOnIt", "myRecollection"], when: CaseJobCondition("recordKind", ["photograph"])),
            CaseJobField("whatItShows", .longText, required: true),
            CaseJobField("amount", .money, when: CaseJobCondition("recordKind", ["receipt"])),
        ], citations: .optional, title: "whatItShows"),
        // The policy version, the claim, what was sent, the insurer's replies and the payments, row by row.
        CaseJobDefinition("ind.insurance", .individual, order: 7, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("policyNumber", .text, required: true), CaseJobField("policyVersion", .text, required: true),
            CaseJobField("claimNumber", .text, when: CaseJobCondition("entryKind", ["claimSubmitted", "insurerReply", "payment"])),
            CaseJobField("entryKind", .choice, required: true, choices: ["policyDocument", "claimSubmitted", "documentSubmitted", "insurerReply", "payment"]),
            CaseJobField("item", .evidence, required: true), CaseJobField("day", .day, required: true),
            CaseJobField("whatItShows", .longText, required: true),
            CaseJobField("amount", .money, when: CaseJobCondition("entryKind", ["claimSubmitted", "payment"])),
        ], citations: .optional, title: "whatItShows"),
        // Health papers: whose, why, which dates and documents, who may see them. Always restricted.
        CaseJobDefinition("ind.health-scope", .individual, order: 8, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("person", .text, required: true), CaseJobField("whyNeeded", .longText, required: true),
            CaseJobField("periodFrom", .day, required: true), CaseJobField("periodTo", .day, required: true),
            CaseJobField("healthDocuments", .evidence, required: true), CaseJobField("leftOut", .longText),
            CaseJobField("whoMaySee", .longText, required: true), CaseJobField("accessAuthority", .longText, required: true),
        ], citations: .optional, title: "person"),
        // Each application, claim or complaint: reference, recipient, when and how it went, acknowledgement and status.
        CaseJobDefinition("ind.applications", .individual, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("application", .text, required: true),
            CaseJobField("applicationKind", .choice, required: true, choices: ["application", "claim", "complaint"]),
            CaseJobField("referenceNumber", .text), CaseJobField("recipient", .text, required: true),
            CaseJobField("submittedDay", .day, required: true), CaseJobField("submittedHow", .text, required: true),
            CaseJobField("submissionProof", .evidence),
            CaseJobField("applicationStatus", .choice, required: true, choices: ["submitted", "acknowledged", "underReview", "decided", "withdrawn"]),
            CaseJobField("acknowledgedDay", .day, when: CaseJobCondition("applicationStatus", ["acknowledged"])),
            CaseJobField("decisionReceived", .longText, when: CaseJobCondition("applicationStatus", ["decided"])),
        ], citations: .optional, title: "application", open: CaseJobCondition("applicationStatus", ["submitted", "acknowledged", "underReview"])),
        // Spellings, former names and identifiers: both papers shown, a reviewed, reversible match.
        identity("ind.name-resolution", .individual, order: 11, [
            CaseJobField("nameKind", .choice, required: true, choices: ["spellingVariant", "formerName", "initialsOnly", "other"]),
        ]),
        // Sender, date and version checked before relying on a scan, forward or unofficial copy.
        CaseJobDefinition("ind.doc-reliability", .individual, order: 12, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true),
            CaseJobField("copyKind", .choice, required: true, choices: ["original", "scan", "forwardedMessage", "unofficialCopy"]),
            CaseJobField("sender", .text, required: true), CaseJobField("senderVerifiedHow", .longText),
            CaseJobField("dateOnDocument", .text, required: true), CaseJobField("versionChecked", .yesNo, required: true),
            CaseJobField("reliance", .choice, required: true, choices: ["relyOnIt", "needsOriginal", "doNotRely"]),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .required, title: "sender", open: CaseJobCondition("reliance", ["needsOriginal"])),
        // What was asked for, what was sent, what came back — each event with its paper.
        chronology("ind.personal-chronology", .individual, order: 13, [
            CaseJobField("exchange", .choice, required: true, choices: ["requested", "sent", "responseReceived", "other"]),
            CaseJobField("who", .text, required: true),
        ]),
        // A discrepancy (both statements shown) or a missing paper, what to ask for and from whom.
        CaseJobDefinition("ind.conflicts-gaps", .individual, order: 15, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("concern", .text, required: true),
            CaseJobField("issueKind", .choice, required: true, choices: ["discrepancy", "somethingMissing"]),
            CaseJobField("statementA", .longText, when: CaseJobCondition("issueKind", ["discrepancy"])),
            CaseJobField("statementB", .longText, when: CaseJobCondition("issueKind", ["discrepancy"])),
            CaseJobField("whatIsMissing", .longText, when: CaseJobCondition("issueKind", ["somethingMissing"])),
            CaseJobField("askFor", .choice, required: true, choices: askFor + ["noRequest"]),
            CaseJobField("requestedFrom", .text, when: CaseJobCondition("askFor", askFor)),
            CaseJobField("nextAction", .longText, required: true), CaseJobField("disposition", .longText),
        ], citations: .optional, title: "concern", open: CaseJobCondition("disposition", [""])),
        // One row of a checklist: what the office asked for against what was sent.
        CaseJobDefinition("ind.methods", .individual, order: 16, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("requirement", .text, required: true), CaseJobField("requirementSource", .evidence, required: true),
            CaseJobField("whatWasSent", .text), CaseJobField("sentItem", .evidence),
            CaseJobField("requirementMet", .choice, required: true, choices: ["metInFull", "metInPart", "notSent"]),
            CaseJobField("gapNote", .longText, when: CaseJobCondition("requirementMet", ["metInPart", "notSent"])),
            CaseJobField("workingAssumptions", .longText),
        ], citations: .optional, title: "requirement", open: CaseJobCondition("requirementMet", ["metInPart", "notSent"])),
        // The reason they gave against other possible reasons; what still needs confirming.
        causal("ind.why", .individual, order: 17, [
            CaseJobField("documentedReason", .longText, required: true), CaseJobField("reasonSource", .evidence),
            CaseJobField("stillToConfirm", .longText),
        ]),
        // Did the fix work? The actual result, not the acknowledgement.
        review("ind.fix-review", .individual, order: 20, of: "ind.fix-it", [
            CaseJobField("resultSeen", .choice, required: true, choices: ["remedyReceived", "partlyReceived", "acknowledgementOnly", "nothingYet"]),
            CaseJobField("amountReceived", .money),
            CaseJobField("followUp", .longText, when: CaseJobCondition("resultSeen", ["partlyReceived", "acknowledgementOnly", "nothingYet"])),
        ]),
        // An emergency binder for a trusted person: contacts, essential papers, where things are and who can open them.
        CaseJobDefinition("ind.emergency-pack", .individual, order: 21, pilot: 0, doc: "ARC", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("contacts", .longText, required: true),
            CaseJobField("essentials", .evidence, required: true), CaseJobField("whereKept", .longText, required: true),
            CaseJobField("checkedOn", .day, required: true), CaseJobField("healthRecordsIncluded", .yesNo),
        ], citations: .none, title: "recipient"),
        // A family handover binder: key papers, where they are, when last updated and who should receive what.
        CaseJobDefinition("ind.legacy-archive", .individual, order: 22, pilot: 0, doc: "ARC", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("keyRecords", .evidence, required: true),
            CaseJobField("locations", .longText, required: true), CaseJobField("intendedRecipients", .longText, required: true),
            CaseJobField("updatedOn", .day, required: true), CaseJobField("healthRecordsIncluded", .yesNo),
        ], citations: .none, title: "recipient"),
    ]

    static let askFor = ["duplicateReceipt", "writtenExplanation", "correctedCertificate", "otherRequest"]
}

/// Why an evidence item is restricted (CaseExpansionRules.evidenceRestriction).
public nonisolated enum CaseEvidenceRestrictionKind: String, Sendable, Codable, Equatable {
    /// Health papers and sensitive family papers: only the people the record names, and the case owner. Out of the case
    /// (an output, a colleague's copy) only when included on purpose for one of those people.
    case allowList
    /// The evidence of a record the person kept restricted (a privileged document, an HR witness note …): people with
    /// work or review rights in the case, and the owner. Never in an output.
    case restrictedRecord
    /// A protected journalist source's material: people with work or review rights, and the owner. Quoted in a story only
    /// with the source's identity withheld (the journalist's existing rule).
    case protectedSource
}

extension CaseExpansionRules {

    /// Records kept restricted whatever the person chose: health papers always, family papers marked sensitive.
    public static func alwaysRestricted(_ jobID: String, _ v: [String: String]) -> Bool {
        jobID == "ind.health-scope" || (jobID == "ind.family-records" && v["sensitive"] == "yes")
    }

    /// What keeps the evidence a record names (in its evidence fields) restricted with it — the item itself and everything
    /// made from it (page text, passages, previews, search hits, copies for colleagues). An output (a production set, a
    /// binder) never restricts what it lists. nil: the item follows the case's ordinary access.
    public static func evidenceRestriction(_ jobID: String, _ v: [String: String], restricted: Bool) -> CaseEvidenceRestrictionKind? {
        guard let d = CaseJobCatalog.definition(jobID), d.kind != .report, d.fields.contains(where: { $0.type == .evidence }) else { return nil }
        if alwaysRestricted(jobID, v) { return .allowList }
        if restricted { return .restrictedRecord }
        if jobID == "jrn.source-vault", SourcePermission(rawValue: v["permission"] ?? "")?.mayBeNamed != true { return .protectedSource }
        return nil
    }

    /// The people an allow-list record names (one per line): who may see its papers besides the case owner.
    public static func evidenceAllowList(_ jobID: String, _ v: [String: String]) -> [String] {
        switch jobID {
        case "ind.health-scope": return lines(v["whoMaySee"])
        case "ind.family-records": return lines(v["authorisedRecipients"])
        default: return []
        }
    }

    /// The same person on a list and as an actor or recipient (spacing and letter case ignored).
    public static func sameName(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).lowercased() == b.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The individual's outputs and the evidence fields that carry papers out of the case.
    public static let outputPapers: [String: [String]] = ["ind.secure-share": ["documents"], "ind.emergency-pack": ["essentials"],
                                                          "ind.legacy-archive": ["keyRecords"]]

    static func individualRules(_ jobID: String, _ v: [String: String]) -> [CaseJobProblem] {
        switch jobID {
        case "ind.applications":
            // Acknowledged on or after the day it was sent.
            guard let sent = day(v, "submittedDay"), let ack = day(v, "acknowledgedDay"), ack < sent else { return [] }
            return [CaseJobProblem("acknowledgedDay", "ind.acknowledgedBeforeSent")]
        case "ind.doc-reliability":
            // Before relying on a copy: who sent it is checked, and the version.
            guard v["reliance"] == "relyOnIt" else { return [] }
            if v["copyKind"] != "original", blank(v, "senderVerifiedHow") { return [CaseJobProblem("senderVerifiedHow", "ind.verifySenderFirst")] }
            return v["versionChecked"] == "no" ? [CaseJobProblem("versionChecked", "ind.checkVersionFirst")] : []
        case "ind.methods":
            return v["requirementMet"] == "metInFull" && blank(v, "sentItem") ? [CaseJobProblem("sentItem", "ind.metNeedsWhatWasSent")] : []
        case "ind.why":
            return v["determination"] == "established" && !blank(v, "stillToConfirm") ? [CaseJobProblem("determination", "ind.confirmFirst")] : []
        case "ind.fix-review":
            // An acknowledgement alone is not a fix.
            let effective = v["assessment"] == WorkflowEffectivenessAssessment.effective.rawValue
            return effective && v["resultSeen"] != "remedyReceived" ? [CaseJobProblem("assessment", "ind.acknowledgementIsNotFix")] : []
        default: return []
        }
    }
}
