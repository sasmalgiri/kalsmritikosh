//
//  CaseJobExpansionJournalist.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Appendix A — the journalist's fourteen expansion jobs, in professional order, with the Mac's completion rule
//  (WCJobDefinitionsData). A protected source is never named where a record could leave the newsroom (the pilot's
//  SourcePermission rule); the editor decides publication — the app records the decision and what it weighed.
//

import Foundation

extension CaseJobCatalog {

    static let journalistExpansion: [CaseJobDefinition] = [
        // Firsthand sources, experts, affected people and the parties whose conduct is questioned; a suggested
        // relationship stays open until someone has reviewed it.
        CaseJobDefinition("jrn.source-map", .journalist, order: 3, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("name", .text, required: true),
            CaseJobField("sourceRole", .choice, required: true, choices: ["firsthandSource", "subjectExpert", "affectedPerson", "questionedParty"]),
            CaseJobField("relationship", .longText, required: true), CaseJobField("connectedTo", .text),
            CaseJobField("relationshipStatus", .choice, required: true, choices: ["established", "suggested"]),
            CaseJobField("source", .records, recordsOf: ["jrn.source-vault"]),
        ], citations: .required, title: "name", open: CaseJobCondition("relationshipStatus", ["suggested"])),
        // Identity and affiliation verified before a statement is attributed or a person linked to an organisation.
        identity("jrn.whos-who", .journalist, order: 5, [
            CaseJobField("affiliation", .text, required: true), CaseJobField("affiliationSource", .text, required: true),
        ]),
        // How the source knows, what incentives are present, and whether apparently independent accounts share an origin.
        CaseJobDefinition("jrn.source-reliability", .journalist, order: 6, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("source", .records, required: true, recordsOf: ["jrn.source-vault"]), CaseJobField("fact", .longText, required: true),
            CaseJobField("knowledgeBasis", .choice, required: true, choices: knowledgeBasis),
            CaseJobField("toldBy", .text, when: CaseJobCondition("knowledgeBasis", ["toldBySomeone"])),
            CaseJobField("incentives", .longText, required: true),
            CaseJobField("sharedOrigin", .choice, required: true, choices: ["independentOrigin", "sharedOrigin", "originUnknown"]),
            CaseJobField("originNote", .longText, when: CaseJobCondition("sharedOrigin", ["sharedOrigin"])),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .required, title: "fact", open: CaseJobCondition("sharedOrigin", ["originUnknown"])),
        // Agreed terms, open questions and follow-ups; unanswered points get a next action and stay open until disposed of.
        interview("jrn.interview-plan", .journalist, order: 8, doc: "INT", [
            CaseJobField("agreedTerms", .choice, required: true, choices: SourcePermission.allCases.map(\.rawValue)),
            CaseJobField("followUps", .longText), CaseJobField("unansweredPoints", .longText),
            CaseJobField("nextAction", .longText), CaseJobField("disposition", .longText),
        ]),
        // The transcript as it was beside the correction; the original wording is never overwritten.
        CaseJobDefinition("jrn.transcript", .journalist, order: 9, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("recording", .evidence, required: true), CaseJobField("timecode", .text, required: true),
            CaseJobField("speakerAttribution", .text, required: true),
            CaseJobField("before", .longText, required: true), CaseJobField("after", .longText, required: true),
            CaseJobField("correctionKind", .choice, required: true, choices: ["nameCorrection", "numberCorrection", "speakerCorrection", "wordingCorrection"]),
            CaseJobField("checkedAgainstRecording", .yesNo, required: true), CaseJobField("reasons", .longText, required: true),
        ], citations: .required, title: "timecode", open: CaseJobCondition("checkedAgainstRecording", ["no"])),
        // A figure for the story: definition, numerator, denominator and exclusions, worked out again on the device.
        CaseJobDefinition("jrn.data-desk", .journalist, order: 11, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("figure", .text, required: true), CaseJobField("dataset", .text, required: true),
            CaseJobField("item", .evidence, required: true), CaseJobField("definition", .longText, required: true),
            CaseJobField("numerator", .text, required: true), CaseJobField("denominator", .text, required: true),
            CaseJobField("exclusions", .longText, required: true), CaseJobField("statedPercent", .text),
            CaseJobField("workings", .longText, required: true), CaseJobField("workingAssumptions", .longText),
        ], citations: .optional, title: "figure"),
        // The tick-tock: disputed times marked, and when each actor could first have known.
        chronology("jrn.chronology", .journalist, order: 12, [
            CaseJobField("actor", .text, required: true), CaseJobField("couldHaveKnownOn", .day),
            CaseJobField("timeDisputed", .yesNo, required: true),
            CaseJobField("disputedBy", .text, when: CaseJobCondition("timeDisputed", ["yes"])),
        ], open: CaseJobCondition("timeDisputed", ["yes"])),
        // Alternate accounts of the pivotal event; a conclusion rests on evidence outside the original chain, or says
        // where that evidence is missing.
        CaseJobDefinition("jrn.methods", .journalist, order: 13, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true),
            CaseJobField("method", .choice, required: true, choices: ["alternateAccounts", "outsideRecords", "other"]),
            CaseJobField("whyThisMethod", .longText, required: true), CaseJobField("accounts", .longText, required: true),
            CaseJobField("outsideEvidence", .evidence), CaseJobField("limits", .longText),
            CaseJobField("workingAssumptions", .longText), CaseJobField("conclusion", .longText),
        ], citations: .optional, title: "question", open: CaseJobCondition("conclusion", [""])),
        // A causal sentence in the draft tested; when only timing is established the wording is narrowed.
        causal("jrn.causal", .journalist, order: 14, [
            CaseJobField("draftWording", .longText, required: true), CaseJobField("onlyTiming", .yesNo, required: true),
            CaseJobField("narrowedWording", .longText, when: CaseJobCondition("onlyTiming", ["yes"])),
        ]),
        CaseJobDefinition("jrn.reporting-gap", .journalist, order: 16, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("question", .longText, required: true), CaseJobField("claims", .records, recordsOf: ["jrn.claim-board"]),
            CaseJobField("owner", .member, required: true), CaseJobField("dueDay", .day, required: true),
            CaseJobField("opposingOrMissing", .longText, required: true), CaseJobField("nextAction", .longText, required: true),
            CaseJobField("gapOutcome", .choice, required: true, choices: ["stillOpen", "supported", "qualified", "removed"]),
            CaseJobField("qualifiedWording", .longText, when: CaseJobCondition("gapOutcome", ["qualified"])),
        ], citations: .optional, title: "question", open: CaseJobCondition("gapOutcome", ["stillOpen"])),
        // The editor's decision on a filed package, with what was weighed; held or revised stays open.
        CaseJobDefinition("jrn.publication", .journalist, order: 19, pilot: 0, doc: "EXP", op: "produce", kind: .register, fields: [
            CaseJobField("story", .text, required: true),
            CaseJobField("package", .records, required: true, recordsOf: ["jrn.publication-package"]),
            CaseJobField("editor", .member, required: true), CaseJobField("verificationWeighed", .longText, required: true),
            CaseJobField("publicInterest", .longText, required: true), CaseJobField("sourceSafety", .longText, required: true),
            CaseJobField("outstandingConcerns", .longText),
            CaseJobField("publicationDecision", .choice, required: true, choices: ["publish", "hold", "revise"]),
            CaseJobField("reasons", .longText, required: true),
            CaseJobField("publishedVersion", .text, when: CaseJobCondition("publicationDecision", ["publish"])),
            CaseJobField("reopenTrigger", .longText, when: CaseJobCondition("publicationDecision", ["hold"])),
        ], citations: .none, title: "story", open: CaseJobCondition("publicationDecision", ["hold", "revise"])),
        // A challenge logged against the exact published version.
        CaseJobDefinition("jrn.correction-history", .journalist, order: 20, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("publication", .records, required: true, recordsOf: ["jrn.publication"]),
            CaseJobField("challenge", .longText, required: true), CaseJobField("raisedBy", .text, required: true),
            CaseJobField("raisedOn", .day, required: true),
            CaseJobField("errorStatus", .choice, required: true, choices: ["verifiedError", "notAnError", "underInvestigation"]),
            CaseJobField("material", .yesNo, when: CaseJobCondition("errorStatus", ["verifiedError"])),
            CaseJobField("reasons", .longText, required: true),
        ], citations: .optional, title: "challenge", open: CaseJobCondition("errorStatus", ["underInvestigation"])),
        actions("jrn.correction-actions", .journalist, order: 21, [
            CaseJobField("error", .records, required: true, recordsOf: ["jrn.correction-history"]),
            CaseJobField("correctionText", .longText, required: true), CaseJobField("affectedVersions", .longText, required: true),
            CaseJobField("readersTold", .longText, when: CaseJobCondition("status", ["resolved"])),
        ]),
        review("jrn.correction-review", .journalist, order: 22, of: "jrn.correction-actions", [
            CaseJobField("channelsChecked", .longText, required: true),
            CaseJobField("missedChannels", .longText, when: CaseJobCondition("assessment", ["partiallyEffective", "ineffective"])),
            CaseJobField("issueOutcome", .choice, required: true, choices: ["closeIssue", "reopenIssue"]),
        ]),
    ]
}

extension CaseExpansionRules {

    /// A plain decimal count or amount as typed ("296", "37.5"), never read with the device's locale.
    public static func plainNumber(_ s: String?) -> Decimal? {
        let t = (s ?? "").trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, t.allSatisfy({ $0.isNumber || $0 == "." }), t.filter({ $0 == "." }).count <= 1 else { return nil }
        return Decimal(string: t, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Numerator ÷ denominator as a percentage (nil when either is not a number or the denominator is zero).
    public static func share(_ v: [String: String]) -> Decimal? {
        guard let n = plainNumber(v["numerator"]), let d = plainNumber(v["denominator"]), d != 0 else { return nil }
        return n * 100 / d
    }

    public static func rounded(_ x: Decimal, _ places: Int) -> Decimal {
        var a = x, r = Decimal()
        NSDecimalRound(&r, &a, places, .plain)
        return r
    }

    /// The stated percentage differs from the worked-out one at the precision it was stated with.
    public static func statedShareDiffers(_ v: [String: String]) -> Bool {
        guard let s = v["statedPercent"], let stated = plainNumber(s), let worked = share(v) else { return false }
        let places = s.split(separator: ".").dropFirst().first?.count ?? 0
        return rounded(worked, places) != stated
    }

    static func dataDesk(_ v: [String: String]) -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        for k in ["numerator", "denominator", "statedPercent"] where !blank(v, k) && plainNumber(v[k]) == nil {
            out.append(CaseJobProblem(k, "jrn.notANumber"))
        }
        if plainNumber(v["denominator"]) == 0 { out.append(CaseJobProblem("denominator", "jrn.denominatorZero")) }
        return out
    }

    static func journalistRules(_ jobID: String, _ v: [String: String]) -> [CaseJobProblem] {
        switch jobID {
        case "jrn.interview-plan":
            return !blank(v, "unansweredPoints") && blank(v, "nextAction") ? [CaseJobProblem("nextAction", "jrn.unansweredNeedsNextAction")] : []
        case "jrn.data-desk": return dataDesk(v)
        case "jrn.methods":
            // A conclusion rests on evidence outside the original source chain, or says why there is none.
            return !blank(v, "conclusion") && blank(v, "outsideEvidence") && blank(v, "limits") ? [CaseJobProblem("outsideEvidence", "jrn.outsideChainOrLimits")] : []
        case "jrn.causal":
            var out: [CaseJobProblem] = []
            if v["onlyTiming"] == "yes", v["determination"] == "established" { out.append(CaseJobProblem("determination", "jrn.timingNotCause")) }
            if !blank(v, "narrowedWording"), same(v["narrowedWording"], v["draftWording"]) { out.append(CaseJobProblem("narrowedWording", "jrn.wordingNotNarrowed")) }
            return out
        case "jrn.correction-review":
            return v["issueOutcome"] == "closeIssue" && v["assessment"] != WorkflowEffectivenessAssessment.effective.rawValue
                ? [CaseJobProblem("issueOutcome", "jrn.closeNeedsEffective")] : []
        default: return []
        }
    }

    static func same(_ a: String?, _ b: String?) -> Bool {
        (a ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == (b ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
