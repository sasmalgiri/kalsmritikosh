//
//  CaseJobExpansionForensic.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the forensic accountant's nine expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). Amounts are exact with a stated currency (FAMoney); nothing is converted between currencies;
//  tracing reads the tracing schedule's rows and the Mac's reversal rule (FAReversalRule) so nothing is counted twice.
//

import Foundation

extension CaseJobCatalog {

    static let forensicExpansion: [CaseJobDefinition] = [
        // A statement's continuity and provenance; opening − debits + credits reconciled to the closing balance and the
        // control total before any transaction is traced (an unexplained difference stays open).
        CaseJobDefinition("fa.doc-reliability", .forensicAccountant, order: 3, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("item", .evidence, required: true), CaseJobField("account", .text, required: true),
            CaseJobField("periodFrom", .day, required: true), CaseJobField("periodTo", .day, required: true),
            CaseJobField("openingBalance", .money, required: true), CaseJobField("totalDebits", .money, required: true),
            CaseJobField("totalCredits", .money, required: true), CaseJobField("closingBalance", .money, required: true),
            CaseJobField("controlTotal", .money), CaseJobField("continuity", .longText, required: true),
            CaseJobField("provenance", .longText, required: true), CaseJobField("differenceExplanation", .longText),
        ], citations: .optional, title: "account"),
        CaseJobDefinition("fa.payee-workup", .forensicAccountant, order: 4, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true),
            CaseJobField("partyKind", .choice, required: true, choices: ["accountHolder", "counterparty", "signatory", "beneficiary"]),
            CaseJobField("accountIdentifier", .text), CaseJobField("registration", .text), CaseJobField("relationships", .longText),
            CaseJobField("supportingRecords", .evidence, required: true),
        ], citations: .required, title: "name"),
        identity("fa.entity-resolution", .forensicAccountant, order: 5, [CaseJobField("ownershipChange", .longText)]),
        // One hop: the outgoing schedule row paired with the incoming row in the next account; reversed rows and rows
        // already traced are not counted again.
        CaseJobDefinition("fa.funds-tracing", .forensicAccountant, order: 8, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("fromAccount", .text, required: true), CaseJobField("toAccount", .text, required: true),
            CaseJobField("outRow", .records, required: true, recordsOf: ["fa.tracing-schedule"]),
            CaseJobField("inRow", .records, recordsOf: ["fa.tracing-schedule"]),
            CaseJobField("tracingMethod", .choice, required: true, choices: ["specificIdentification", "fifo", "proRata", "lowestIntermediateBalance"]),
            CaseJobField("lastEvidenced", .yesNo, required: true), CaseJobField("gaps", .longText),
        ], citations: .optional, title: "toAccount"),
        // Alternative explanations of an exception: timing, refund, posting error, diversion.
        CaseJobDefinition("fa.analysis", .forensicAccountant, order: 10, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("exceptionRecord", .records, required: true, recordsOf: ["fa.discrepancies"]),
            CaseJobField("explanationKind", .choice, required: true, choices: ["timingDifference", "genuineRefund", "postingError", "diversion", "other"]),
            CaseJobField("test", .longText, required: true),
            CaseJobField("result", .choice, choices: ["supported", "notSupported", "inconclusive"]),
            CaseJobField("reasons", .longText, when: CaseJobCondition("result", ["supported", "notSupported", "inconclusive"])),
        ], citations: .optional, title: "test", open: CaseJobCondition("result", [""])),
        // Why the method fits; another person reproduces a sample.
        CaseJobDefinition("fa.methods", .forensicAccountant, order: 11, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true),
            CaseJobField("method", .choice, required: true, choices: ["fullTrace", "sampleTest", "periodComparison", "other"]),
            CaseJobField("whyThisMethod", .longText, required: true),
            CaseJobField("inputs", .records, required: true, recordsOf: ["fa.tracing-schedule", "fa.workpapers"]),
            CaseJobField("sample", .text, required: true), CaseJobField("preparedBy", .member, required: true),
            CaseJobField("reproduction", .choice, choices: ["matched", "differed"]),
            CaseJobField("reproducedBy", .member, when: CaseJobCondition("reproduction", ["matched", "differed"])),
            CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("reproduction", [""])),
        causal("fa.root-cause", .forensicAccountant, order: 12, [
            CaseJobField("controlWeakness", .text, required: true),
            CaseJobField("movements", .records, required: true, recordsOf: ["fa.tracing-schedule"]),
            CaseJobField("assumptionSensitivity", .longText, required: true),
        ]),
        actions("fa.recovery", .forensicAccountant, order: 14, [
            CaseJobField("responsibleParty", .text, required: true), CaseJobField("expectedAmount", .money, required: true),
        ]),
        review("fa.recovery-review", .forensicAccountant, order: 15, of: "fa.recovery", [CaseJobField("amountReceived", .money, required: true)]),
    ]
}

extension CaseExpansionRules {

    /// Opening − debits + credits − closing, in one currency (nil when not computable).
    public static func statementDifference(_ v: [String: String]) -> (value: Decimal, currency: String)? {
        let keys = ["openingBalance", "totalDebits", "totalCredits", "closingBalance"]
        let m = keys.compactMap { CaseJobRules.money(v[$0] ?? "") }
        guard m.count == 4, Set(m.map(\.currency)).count == 1 else { return nil }
        return (m[0].value - FAReversalRule.magnitude(m[1].value) + FAReversalRule.magnitude(m[2].value) - m[3].value, m[0].currency)
    }

    /// The closing balance differs from the stated control total (same currency).
    static func controlDiffers(_ v: [String: String]) -> Bool {
        guard let c = CaseJobRules.money(v["closingBalance"] ?? ""), let t = CaseJobRules.money(v["controlTotal"] ?? "") else { return false }
        return c.currency == t.currency && c.value != t.value
    }

    static func statement(_ v: [String: String]) -> [CaseJobProblem] {
        let off = (statementDifference(v).map { $0.value != 0 } ?? false) || controlDiffers(v)
        return off && blank(v, "differenceExplanation") ? [CaseJobProblem("differenceExplanation", "fa.differenceNeedsExplanation")] : []
    }
}
