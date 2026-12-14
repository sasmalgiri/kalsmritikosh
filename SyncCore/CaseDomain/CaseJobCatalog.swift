//
//  CaseJobCatalog.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §8 and Appendix A — the pilot jobs of each profession in the §8 order, with the
//  Mac's completion rule (WCJobDefinitionsData: work product `<job>.<docType>` posted by `<job>.<operation>`) and the
//  mobile fields. Field IDs are stable (stored with each record); the words are each app's. A general workflow: no
//  field here claims a statutory deadline, an official form number or a practitioner's approval.
//

import Foundation

public nonisolated enum CaseJobCatalog {

    /// Every pilot job the phone runs as a professional job (the investigator pilot has its own screens; listed for the
    /// work-product register only).
    public static var pilot: [CaseJobDefinition] { investigator + lawyer + hr + forensic + siu + journalist + researcher + genealogist + individual }

    /// The pilot jobs and the expansion jobs (CaseJobExpansion.swift).
    public static var all: [CaseJobDefinition] { pilot + expansion }

    public static func definition(_ id: String) -> CaseJobDefinition? { pilot.first { $0.id == id } ?? expansion.first { $0.id == id } }

    /// A profession's pilot jobs in the §8 order.
    public static func pilot(forPersona personaID: String) -> [CaseJobDefinition] {
        pilot.filter { $0.personaID == personaID }.sorted { $0.pilotOrder < $1.pilotOrder }
    }

    // MARK: Investigator (own screens: S1–S6)

    static let investigator: [CaseJobDefinition] = [
        CaseJobDefinition("inv.case-intake", .investigator, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake),
        CaseJobDefinition("inv.evidence-custody", .investigator, order: 2, pilot: 2, doc: "PRS", op: "seal", kind: .register),
        CaseJobDefinition("inv.ask", .investigator, order: 4, pilot: 3, doc: "RPT", op: "record", kind: .lookup),
        CaseJobDefinition("inv.contradiction-gap", .investigator, order: 11, pilot: 4, doc: "RPT", op: "produce", kind: .register),
        CaseJobDefinition("inv.findings", .investigator, order: 13, pilot: 5, doc: "RPT", op: "produce", kind: .report),
        CaseJobDefinition("inv.closure", .investigator, order: 16, pilot: 6, doc: "EXP", op: "produce", kind: .closure),
    ]

    /// The search jobs keep the scoped answer or the no-result record as their record (fields filled by the store).
    static func ask(_ id: String, _ p: WorkPersona, order: Int, pilot: Int) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: pilot, doc: "RPT", op: "record", kind: .lookup,
                          fields: [CaseJobField("question", .longText, required: true), CaseJobField("words", .text, required: true),
                                   CaseJobField("answer", .choice, required: true, choices: ["found", "noneWithinLimits", "confirmedNone"]),
                                   CaseJobField("notSearched", .longText), CaseJobField("coverageRevision", .text),
                                   CaseJobField("unanswered", .longText)],
                          citations: .optional, title: "question")
    }

    // MARK: Lawyer / litigation support

    static let lawyer: [CaseJobDefinition] = [
        CaseJobDefinition("law.matter-intake", .lawyer, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("clientInstructions", .longText, required: true), CaseJobField("forum", .text, required: true),
            CaseJobField("workRequested", .longText, required: true), CaseJobField("custodians", .longText, required: true),
            CaseJobField("handlingRestrictions", .longText), CaseJobField("preservation", .longText, required: true),
        ], citations: .none, title: "forum"),
        // Dates are typed from the order or agreement; the app calculates nothing and claims no statutory period.
        CaseJobDefinition("law.deadlines", .lawyer, order: 10, pilot: 2, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("trigger", .text, required: true), CaseJobField("dueDay", .day, required: true),
            CaseJobField("owner", .member, required: true),
            CaseJobField("status", .choice, required: true, choices: ["open", "acknowledged", "resolved"]),
            CaseJobField("basis", .longText, required: true), CaseJobField("calculation", .longText),
        ], citations: .optional, title: "trigger", open: CaseJobCondition("status", ["open", "acknowledged"])),
        CaseJobDefinition("law.privilege", .lawyer, order: 7, pilot: 3, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("document", .text, required: true), CaseJobField("item", .evidence),
            CaseJobField("partOf", .records, recordsOf: ["law.privilege"]),
            CaseJobField("classification", .choice, required: true), CaseJobField("basis", .longText),
            CaseJobField("disposition", .choice, required: true, choices: PrivilegeDisposition.allCases.map(\.rawValue)),
            CaseJobField("description", .longText, required: true),
        ], citations: .required, title: "document"),
        ask("law.ask", .lawyer, order: 15, pilot: 4),
        CaseJobDefinition("law.redaction", .lawyer, order: 14, pilot: 5, doc: "RPT", op: "produce", kind: .report, fields: [
            CaseJobField("copyOf", .evidence, required: true), CaseJobField("recipient", .text, required: true),
            CaseJobField("terms", .longText, required: true), CaseJobField("reason", .longText, required: true),
        ], citations: .optional, title: "recipient"),
        CaseJobDefinition("law.production", .lawyer, order: 13, pilot: 6, doc: "PRD", op: "produce", kind: .report, fields: [
            CaseJobField("setName", .text, required: true), CaseJobField("recipient", .text, required: true),
            CaseJobField("items", .evidence, required: true), CaseJobField("privilegeChecked", .yesNo, required: true),
        ], citations: .none, title: "setName"),
        CaseJobDefinition("law.matter-closure", .lawyer, order: 22, pilot: 7, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("finalFile", .longText, required: true), CaseJobField("remainingDates", .longText),
            CaseJobField("handlingInstructions", .longText, required: true), CaseJobField("reopenTrigger", .longText, required: true),
        ], citations: .none, title: "finalFile"),
    ]

    // MARK: HR / compliance

    static let hr: [CaseJobDefinition] = [
        CaseJobDefinition("hr.complaint-intake", .compliance, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("reportedBy", .text, required: true), CaseJobField("reporterAccount", .longText, required: true),
            CaseJobField("supportNeeds", .longText), CaseJobField("conflicts", .longText, required: true),
            CaseJobField("impartialReviewer", .member, required: true),
        ], citations: .none, title: "reportedBy"),
        CaseJobDefinition("hr.allegations", .compliance, order: 2, pilot: 2, doc: "ALG", op: "status", kind: .register, fields: [
            CaseJobField("allegation", .text, required: true), CaseJobField("conduct", .longText, required: true),
            CaseJobField("policyVersion", .text, required: true), CaseJobField("periodFrom", .day, required: true),
            CaseJobField("periodTo", .day, required: true), CaseJobField("question", .longText, required: true),
            CaseJobField("response", .choice, required: true, choices: WIResponseState.allCases.map(\.rawValue)),
            CaseJobField("outcome", .choice, choices: WIAllegationOutcome.allCases.map(\.rawValue)),
            CaseJobField("standard", .choice, choices: WIStandard.allCases.map(\.rawValue), when: CaseJobCondition("outcome", WIAllegationOutcome.allCases.map(\.rawValue))),
            CaseJobField("reasoning", .longText, when: CaseJobCondition("outcome", WIAllegationOutcome.allCases.map(\.rawValue))),
        ], citations: .optional, title: "allegation", open: CaseJobCondition("outcome", [""])),
        CaseJobDefinition("hr.evidence-custody", .compliance, order: 3, pilot: 3, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("source", .text, required: true),
            CaseJobField("receivedDay", .day, required: true), CaseJobField("access", .longText, required: true),
            CaseJobField("transfers", .longText),
        ], citations: .none, title: "source"),
        ask("hr.ask", .compliance, order: 7, pilot: 4),
        CaseJobDefinition("hr.statements", .compliance, order: 10, pilot: 5, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("point", .text, required: true), CaseJobField("speakerA", .text, required: true),
            CaseJobField("speakerB", .text, required: true),
            CaseJobField("difference", .choice, required: true, choices: ["material", "vantagePoint", "recollection"]),
            CaseJobField("allegation", .records, recordsOf: ["hr.allegations"]), CaseJobField("nextAction", .longText, required: true),
            CaseJobField("disposition", .longText),
        ], citations: .required, title: "point", open: CaseJobCondition("disposition", [""])),
        CaseJobDefinition("hr.findings-memo", .compliance, order: 14, pilot: 6, doc: "RPT", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("allegations", .records, required: true, recordsOf: ["hr.allegations"]),
            CaseJobField("standard", .choice, required: true, choices: WIStandard.allCases.map(\.rawValue)),
            CaseJobField("respondentAccount", .longText, required: true), CaseJobField("uncertainty", .longText, required: true),
        ], citations: .optional, title: "recipient"),
        CaseJobDefinition("hr.closure", .compliance, order: 17, pilot: 7, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("authorisedBy", .member, required: true), CaseJobField("permittedCommunications", .longText, required: true),
            CaseJobField("reopenCriteria", .longText, required: true), CaseJobField("retention", .longText, required: true),
        ], citations: .none, title: "authorisedBy"),
    ]

    // MARK: Forensic accountant

    static let forensic: [CaseJobDefinition] = [
        CaseJobDefinition("fa.engagement", .forensicAccountant, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("entities", .longText, required: true),
            CaseJobField("periodFrom", .day, required: true), CaseJobField("periodTo", .day, required: true),
            CaseJobField("permittedRecords", .longText, required: true), CaseJobField("intendedUsers", .text, required: true),
            CaseJobField("assumptions", .longText, required: true),
        ], citations: .none, title: "question"),
        CaseJobDefinition("fa.workpapers", .forensicAccountant, order: 2, pilot: 2, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("index", .text, required: true), CaseJobField("item", .evidence, required: true),
            CaseJobField("kind", .choice, required: true, choices: ["statement", "ledger", "invoice", "contract", "other"]),
            CaseJobField("periodCovered", .text), CaseJobField("preparedBy", .member, required: true),
            CaseJobField("derivedFrom", .records, recordsOf: ["fa.workpapers"]),
        ], citations: .none, title: "index"),
        ask("fa.ask", .forensicAccountant, order: 6, pilot: 3),
        // One row per bank movement: exact amount, stated currency, the account, the bank row it rests on; a credit may
        // (partly) reverse an earlier debit under the Mac's reversal rule. The purpose stays open until established.
        CaseJobDefinition("fa.tracing-schedule", .forensicAccountant, order: 7, pilot: 4, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("rowID", .text, required: true), CaseJobField("day", .day, required: true), CaseJobField("account", .text, required: true),
            CaseJobField("direction", .choice, required: true, choices: ["debit", "credit"]), CaseJobField("amount", .money, required: true),
            CaseJobField("reference", .text, required: true), CaseJobField("openingBalance", .money),
            CaseJobField("reversalOf", .records, recordsOf: ["fa.tracing-schedule"]), CaseJobField("treatment", .longText),
            CaseJobField("purpose", .longText),
        ], citations: .required, title: "rowID", open: CaseJobCondition("purpose", [""])),
        CaseJobDefinition("fa.discrepancies", .forensicAccountant, order: 9, pilot: 5, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("exception", .choice, required: true,
                         choices: ["brokenChain", "unmatchedTotal", "duplicateInvoice", "duplicatePayment", "missingStatement"]),
            CaseJobField("description", .longText, required: true), CaseJobField("rows", .records, recordsOf: ["fa.tracing-schedule"]),
            CaseJobField("request", .longText), CaseJobField("requestedFrom", .text), CaseJobField("dueDay", .day),
            CaseJobField("disposition", .longText),
        ], citations: .optional, title: "description", open: CaseJobCondition("disposition", [""])),
        CaseJobDefinition("fa.expert-report", .forensicAccountant, order: 13, pilot: 6, doc: "RPT", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("schedules", .records, required: true, recordsOf: ["fa.tracing-schedule"]),
            CaseJobField("exceptions", .records, recordsOf: ["fa.discrepancies"]),
            CaseJobField("grossFlow", .money), CaseJobField("estimatedLoss", .money), CaseJobField("offsets", .money),
            CaseJobField("recoveries", .money), CaseJobField("limitations", .longText, required: true),
        ], citations: .none, title: "recipient"),
        CaseJobDefinition("fa.closure", .forensicAccountant, order: 16, pilot: 7, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("signedOffBy", .member, required: true), CaseJobField("handedOver", .longText, required: true),
            CaseJobField("outstandingBalances", .longText), CaseJobField("outstandingDocuments", .longText),
            CaseJobField("reopenTrigger", .longText, required: true),
        ], citations: .none, title: "signedOffBy"),
    ]

    // MARK: Insurance SIU

    static let siu: [CaseJobDefinition] = [
        CaseJobDefinition("siu.claim-intake", .siu, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("referredBy", .text, required: true), CaseJobField("policyNumber", .text, required: true),
            CaseJobField("claimNumber", .text, required: true), CaseJobField("allegedLoss", .longText, required: true),
            CaseJobField("lossAmount", .money), CaseJobField("referralReason", .longText, required: true),
            CaseJobField("authorisedScope", .longText, required: true),
        ], citations: .none, title: "claimNumber"),
        CaseJobDefinition("siu.custody", .siu, order: 2, pilot: 2, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("source", .text, required: true),
            CaseJobField("receivedDay", .day, required: true), CaseJobField("receiptDetails", .text, required: true),
            CaseJobField("access", .longText),
        ], citations: .none, title: "source"),
        ask("siu.ask", .siu, order: 7, pilot: 3),
        // The date as written is kept beside the normalised day, with its certainty and zone; only an independent record
        // is marked independent.
        CaseJobDefinition("siu.loss-chronology", .siu, order: 8, pilot: 4, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("event", .longText, required: true), CaseJobField("dateAsWritten", .text, required: true),
            CaseJobField("day", .day), CaseJobField("time", .text), CaseJobField("timeZone", .text, required: true),
            CaseJobField("certainty", .choice, required: true, choices: ["exact", "approximate", "uncertain"]),
            CaseJobField("independent", .yesNo, required: true),
        ], citations: .required, title: "event"),
        CaseJobDefinition("siu.statements", .siu, order: 10, pilot: 5, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("point", .text, required: true), CaseJobField("speakerA", .text, required: true),
            CaseJobField("speakerB", .text, required: true),
            CaseJobField("difference", .choice, required: true, choices: ["affectsClaim", "innocentInconsistency", "unclear"]),
            CaseJobField("nextAction", .longText, required: true), CaseJobField("disposition", .longText),
        ], citations: .required, title: "point", open: CaseJobCondition("disposition", [""])),
        CaseJobDefinition("siu.referral-report", .siu, order: 13, pilot: 6, doc: "RPT", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true),
            CaseJobField("searchKind", .choice, required: true, choices: SIUSearchKind.allCases.map(\.rawValue)),
            CaseJobField("searchSource", .text, required: true), CaseJobField("authority", .text),
            CaseJobField("searchResult", .longText, required: true), CaseJobField("establishedFacts", .longText, required: true),
            CaseJobField("unresolvedIndicators", .longText, required: true), CaseJobField("alternativeExplanations", .longText, required: true),
            CaseJobField("identityStatus", .choice, required: true, choices: ["tentative", "confirmed"]), CaseJobField("identityBasis", .longText),
            CaseJobField("disposition", .choice, required: true, choices: SIUDisposition.allCases.map(\.rawValue)),
            CaseJobField("chronology", .records, recordsOf: ["siu.loss-chronology"]),
        ], citations: .optional, title: "recipient"),
        CaseJobDefinition("siu.closure", .siu, order: 16, pilot: 7, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("disposition", .choice, required: true, choices: SIUDisposition.allCases.map(\.rawValue)),
            CaseJobField("authorisedBy", .member, required: true), CaseJobField("outstandingIssues", .longText),
            CaseJobField("retention", .longText, required: true), CaseJobField("reopenTrigger", .longText, required: true),
        ], citations: .none, title: "disposition"),
    ]

    // MARK: Journalist

    static let unverifiedStates = ClaimVerification.allCases.filter(\.mustBeLabelledAlleged).map(\.rawValue)
    static let journalist: [CaseJobDefinition] = [
        CaseJobDefinition("jrn.story-intake", .journalist, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("reportingScope", .longText, required: true),
            CaseJobField("editor", .member, required: true), CaseJobField("affected", .longText, required: true),
        ], citations: .none, title: "question"),
        CaseJobDefinition("jrn.claim-board", .journalist, order: 2, pilot: 2, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("claim", .longText, required: true),
            CaseJobField("verification", .choice, required: true, choices: ClaimVerification.allCases.map(\.rawValue)),
            CaseJobField("owner", .member, required: true), CaseJobField("framedAsAlleged", .yesNo, required: true),
            CaseJobField("adverseTo", .text),
        ], citations: .optional, title: "claim", open: CaseJobCondition("verification", unverifiedStates)),
        // The identity is restricted: never in an output and hidden from anyone without work or review rights.
        CaseJobDefinition("jrn.source-vault", .journalist, order: 4, pilot: 3, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("identity", .text, required: true, restricted: true),
            CaseJobField("permission", .choice, required: true, choices: SourcePermission.allCases.map(\.rawValue)),
            CaseJobField("publicAttribution", .text), CaseJobField("attributionAgreement", .longText, required: true),
            CaseJobField("access", .longText),
        ], citations: .none, title: "publicAttribution"),
        ask("jrn.ask", .journalist, order: 7, pilot: 4),
        CaseJobDefinition("jrn.quote-book", .journalist, order: 10, pilot: 5, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("quote", .longText, required: true), CaseJobField("attribution", .text, required: true),
            CaseJobField("context", .longText, required: true), CaseJobField("source", .records, recordsOf: ["jrn.source-vault"]),
            CaseJobField("claims", .records, recordsOf: ["jrn.claim-board"]),
            CaseJobField("translated", .yesNo, required: true), CaseJobField("checkedAgainstRecording", .yesNo, required: true),
        ], citations: .required, title: "attribution"),
        CaseJobDefinition("jrn.fact-verification", .journalist, order: 15, pilot: 6, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("paragraph", .text, required: true), CaseJobField("sentence", .longText, required: true),
            CaseJobField("verification", .choice, required: true, choices: ClaimVerification.allCases.map(\.rawValue)),
            CaseJobField("framedAsAlleged", .yesNo, required: true), CaseJobField("claims", .records, recordsOf: ["jrn.claim-board"]),
            CaseJobField("quotes", .records, recordsOf: ["jrn.quote-book"]), CaseJobField("nextAction", .longText),
        ], citations: .optional, title: "paragraph", open: CaseJobCondition("verification", unverifiedStates)),
        CaseJobDefinition("jrn.right-of-reply", .journalist, order: 17, pilot: 7, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("party", .text, required: true), CaseJobField("allegationsPut", .longText, required: true),
            CaseJobField("claims", .records, required: true, recordsOf: ["jrn.claim-board"]),
            CaseJobField("sentDay", .day, required: true), CaseJobField("replyBy", .day, required: true),
            CaseJobField("contactAttempts", .longText, required: true),
            CaseJobField("outcome", .choice, required: true, choices: ["awaiting", "replied", "declined", "noResponse"]),
            CaseJobField("reply", .longText), CaseJobField("replyDay", .day),
        ], citations: .optional, title: "party", open: CaseJobCondition("outcome", ["awaiting"])),
        CaseJobDefinition("jrn.publication-package", .journalist, order: 18, pilot: 8, doc: "PUB", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("draft", .longText, required: true),
            CaseJobField("attributionNotes", .longText, required: true),
            CaseJobField("paragraphs", .records, required: true, recordsOf: ["jrn.fact-verification"]),
            CaseJobField("replies", .records, recordsOf: ["jrn.right-of-reply"]), CaseJobField("exhibits", .evidence),
        ], citations: .none, title: "recipient"),
    ]

    // MARK: Researcher / historian

    static let researcher: [CaseJobDefinition] = [
        CaseJobDefinition("res.protocol", .researcher, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("unitOfAnalysis", .text, required: true),
            CaseJobField("period", .text, required: true),
            CaseJobField("route", .choice, required: true, choices: ResearchRoute.allCases.map(\.rawValue)),
            CaseJobField("searchStrategy", .longText, required: true), CaseJobField("inclusionRules", .longText, required: true),
            CaseJobField("intendedOutput", .text, required: true),
        ], citations: .none, title: "question"),
        CaseJobDefinition("res.corpus-catalogue", .researcher, order: 2, pilot: 2, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("collection", .text, required: true), CaseJobField("repository", .text, required: true),
            CaseJobField("kind", .choice, required: true, choices: ["archive", "edition", "dataset", "studyRecord"]),
            CaseJobField("accessLimits", .longText, required: true), CaseJobField("knownGaps", .longText), CaseJobField("item", .evidence),
        ], citations: .optional, title: "collection"),
        // Archival references: what another researcher needs to find the item again (the archival route's shelf mark and folio).
        CaseJobDefinition("res.metadata", .researcher, order: 3, pilot: 3, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("creator", .text, required: true),
            CaseJobField("repository", .text, required: true), CaseJobField("shelfMark", .text, required: true),
            CaseJobField("folio", .text, required: true), CaseJobField("dateAsWritten", .text, required: true),
            CaseJobField("language", .text, required: true), CaseJobField("version", .text), CaseJobField("provenance", .longText, required: true),
        ], citations: .none, title: "shelfMark"),
        // The transcription exactly as the source reads; the editor's interventions and readings beside it, never in it;
        // interpretation belongs to res.interpretation.
        CaseJobDefinition("res.transcription", .researcher, order: 6, pilot: 4, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("reference", .records, required: true, recordsOf: ["res.metadata"]), CaseJobField("folio", .text, required: true),
            CaseJobField("transcription", .longText, required: true), CaseJobField("uncertainReading", .text),
            CaseJobField("interventionKind", .choice, choices: EditorialInterventionKind.allCases.map(\.rawValue)),
            CaseJobField("interventionAsInSource", .text, when: CaseJobCondition("interventionKind", EditorialInterventionKind.allCases.map(\.rawValue))),
            CaseJobField("interventionReading", .text), CaseJobField("translation", .longText), CaseJobField("annotation", .longText),
        ], citations: .required, title: "folio"),
        ask("res.ask", .researcher, order: 8, pilot: 5),
        CaseJobDefinition("res.interpretation", .researcher, order: 13, pilot: 6, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .text, required: true), CaseJobField("interpretationA", .longText, required: true),
            CaseJobField("explainsPoorlyA", .longText, required: true), CaseJobField("interpretationB", .longText, required: true),
            CaseJobField("explainsPoorlyB", .longText, required: true),
            CaseJobField("transcriptions", .records, required: true, recordsOf: ["res.transcription"]),
            CaseJobField("conclusion", .longText), CaseJobField("nextAction", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        CaseJobDefinition("res.bibliography", .researcher, order: 16, pilot: 7, doc: "PRS", op: "seal", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("entries", .records, required: true, recordsOf: ["res.metadata"]),
            CaseJobField("quotations", .records, recordsOf: ["res.transcription"]),
            CaseJobField("checkResult", .choice, required: true, choices: ["allMatch", "discrepanciesFound"]),
            CaseJobField("discrepancies", .longText),
        ], citations: .none, title: "recipient"),
        CaseJobDefinition("res.matter-closure", .researcher, order: 20, pilot: 8, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("corpusDescription", .longText, required: true), CaseJobField("permittedMaterials", .longText, required: true),
            CaseJobField("searchLog", .longText, required: true), CaseJobField("issuedWork", .longText, required: true),
            CaseJobField("reopenTrigger", .longText, required: true),
        ], citations: .none, title: "corpusDescription"),
    ]

    // MARK: Genealogist

    static let genealogist: [CaseJobDefinition] = [
        CaseJobDefinition("gen.research-plan", .genealogist, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("person", .text, required: true),
            CaseJobField("relationship", .text), CaseJobField("place", .text, required: true), CaseJobField("period", .text, required: true),
            CaseJobField("jurisdictionsToSearch", .longText, required: true), CaseJobField("recordTypes", .longText, required: true),
        ], citations: .none, title: "question"),
        // Every search, including the ones that found nothing, with the coverage it had (the Mac's structured outcome).
        CaseJobDefinition("gen.research-log", .genealogist, order: 2, pilot: 2, doc: "LOG", op: "produce", kind: .register, fields: [
            CaseJobField("repository", .text, required: true), CaseJobField("collection", .text, required: true),
            CaseJobField("searchVariants", .text, required: true),
            CaseJobField("outcome", .choice, required: true, choices: GNSearchOutcome.allCases.map(\.rawValue)),
            CaseJobField("coverage", .longText), CaseJobField("result", .longText), CaseJobField("item", .evidence),
        ], citations: .optional, title: "collection"),
        CaseJobDefinition("gen.originals", .genealogist, order: 3, pilot: 3, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("fullCitation", .longText, required: true),
            CaseJobField("collectionContext", .text, required: true), CaseJobField("page", .text, required: true),
            CaseJobField("entryNumber", .text), CaseJobField("imageReference", .text),
        ], citations: .optional, title: "fullCitation"),
        ask("gen.ask", .genealogist, order: 4, pilot: 4),
        // Same-name candidates stay distinct until evidence resolves identity; a match is a reviewed, revisable decision.
        CaseJobDefinition("gen.same-person", .genealogist, order: 7, pilot: 5, doc: "RPT", op: "record", kind: .register, fields: [
            CaseJobField("candidateA", .text, required: true), CaseJobField("candidateB", .text, required: true),
            CaseJobField("comparison", .longText, required: true),
            CaseJobField("decision", .choice, required: true, choices: ["keptDistinct", "samePerson"]),
            CaseJobField("reasons", .longText, required: true), CaseJobField("sources", .records, recordsOf: ["gen.originals"]),
        ], citations: .optional, title: "candidateA"),
        CaseJobDefinition("gen.conflicts", .genealogist, order: 10, pilot: 6, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("point", .text, required: true), CaseJobField("evidenceA", .longText, required: true),
            CaseJobField("evidenceB", .longText, required: true), CaseJobField("informantKnowledge", .longText, required: true),
            CaseJobField("sources", .records, recordsOf: ["gen.originals"]), CaseJobField("resolution", .longText),
            CaseJobField("nextAction", .longText),
        ], citations: .optional, title: "point", open: CaseJobCondition("resolution", [""])),
        CaseJobDefinition("gen.proof-argument", .genealogist, order: 14, pilot: 7, doc: "RPT", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("conclusion", .longText, required: true),
            CaseJobField("searches", .records, required: true, recordsOf: ["gen.research-log"]),
            CaseJobField("sources", .records, required: true, recordsOf: ["gen.originals"]),
            CaseJobField("candidates", .records, recordsOf: ["gen.same-person"]), CaseJobField("conflicts", .records, recordsOf: ["gen.conflicts"]),
            CaseJobField("correlation", .longText, required: true),
        ], citations: .optional, title: "conclusion"),
        CaseJobDefinition("gen.close-question", .genealogist, order: 16, pilot: 8, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("conclusion", .longText, required: true), CaseJobField("remainingLeads", .longText),
            CaseJobField("revisionTrigger", .longText, required: true),
        ], citations: .none, title: "conclusion"),
    ]

    // MARK: Individual / family

    static let individual: [CaseJobDefinition] = [
        CaseJobDefinition("ind.personal-records", .individual, order: 1, pilot: 1, doc: "IMP", op: "open", kind: .intake, fields: [
            CaseJobField("problem", .longText, required: true), CaseJobField("counterparty", .text, required: true),
            CaseJobField("remedyWanted", .text, required: true), CaseJobField("recordsHeld", .longText, required: true),
        ], citations: .none, title: "problem"),
        CaseJobDefinition("ind.document-vault", .individual, order: 22, pilot: 2, doc: "PRS", op: "seal", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("sentBy", .text, required: true),
            CaseJobField("receivedDay", .day, required: true),
            CaseJobField("kind", .choice, required: true, choices: ["receipt", "complaint", "acknowledgement", "refundNotice", "letter", "other"]),
            CaseJobField("originalKeptAt", .text),
        ], citations: .none, title: "sentBy"),
        // Dates come from the papers (the person types them); nothing is calculated from a rule.
        CaseJobDefinition("ind.reminders", .individual, order: 9, pilot: 3, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("what", .text, required: true), CaseJobField("dueDay", .day, required: true),
            CaseJobField("kind", .choice, required: true, choices: ["deadline", "appointment", "renewal", "promisedReply"]),
            CaseJobField("basis", .longText, required: true), CaseJobField("owner", .member, required: true),
            CaseJobField("status", .choice, required: true, choices: ["open", "done"]),
        ], citations: .optional, title: "what", open: CaseJobCondition("status", ["open"])),
        ask("ind.ask", .individual, order: 14, pilot: 4),
        CaseJobDefinition("ind.fix-it", .individual, order: 20, pilot: 5, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("action", .text, required: true), CaseJobField("recipient", .text, required: true),
            CaseJobField("dueDay", .day, required: true), CaseJobField("owner", .member, required: true),
            CaseJobField("expectedProof", .text, required: true),
            CaseJobField("theirState", .choice, required: true, choices: DisputeExternalState.allCases.map(\.rawValue)),
            CaseJobField("myOutcome", .choice, required: true, choices: DisputePersonalOutcome.allCases.map(\.rawValue)),
            CaseJobField("amountRequested", .money), CaseJobField("amountReceived", .money),
        ], citations: .optional, title: "action", open: CaseJobCondition("myOutcome", ["pending", "partlyReceived", "notReceived"])),
        CaseJobDefinition("ind.secure-share", .individual, order: 19, pilot: 6, doc: "EXP", op: "produce", kind: .report, fields: [
            CaseJobField("recipient", .text, required: true), CaseJobField("documents", .evidence, required: true),
            CaseJobField("purpose", .longText, required: true), CaseJobField("terms", .longText),
            CaseJobField("inspected", .yesNo, required: true),
            // A paper selected as a health paper (ind.health-scope) goes out only when the person says so.
            CaseJobField("healthRecordsIncluded", .yesNo),
        ], citations: .none, title: "recipient"),
        CaseJobDefinition("ind.close-matter", .individual, order: 23, pilot: 7, doc: "EXP", op: "produce", kind: .closure, fields: [
            CaseJobField("finalResponse", .longText, required: true),
            CaseJobField("outcome", .choice, required: true, choices: DisputePersonalOutcome.allCases.map(\.rawValue)),
            CaseJobField("packetKept", .text, required: true), CaseJobField("futureReminders", .longText),
        ], citations: .none, title: "finalResponse"),
    ]
}
