//
//  CaseJobExpansion.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 Appendix A, phase "expansion" — the professions' further jobs on the same engine
//  as the pilot jobs (CaseJobRules): stable job and field IDs, the Mac's completion rule (WCJobDefinitionsData), and the
//  field-level checks. The rule types the Mac already had are moved here without change of behaviour (the Mac keeps what
//  depends on its ledger): the Admiralty source and information grades (AdmiraltyCode.swift), the effectiveness
//  vocabulary (EffectivenessReviewStepExecutor.swift) and the identity-decision lifecycle (InvestigationSubject.swift).
//  A general workflow: nothing here claims a statutory deadline, an official form number or a practitioner's approval;
//  no rule decides a legal question — it records who was asked and what they said.
//

import Foundation

// MARK: - Moved from the Mac

/// Reliability of the source (Admiralty letter grade). From Kalsmritikosh/Core/Models/AdmiraltyCode.swift.
public nonisolated enum SourceReliabilityGrade: String, Codable, Sendable, CaseIterable, Equatable {
    case a, b, c, d, e, f

    public var letter: String { rawValue.uppercased() }
    public var label: String {
        switch self {
        case .a: return "Completely reliable"
        case .b: return "Usually reliable"
        case .c: return "Fairly reliable"
        case .d: return "Not usually reliable"
        case .e: return "Unreliable"
        case .f: return "Reliability cannot be judged"
        }
    }
}

/// Credibility of the information (Admiralty numeric grade). From AdmiraltyCode.swift.
public nonisolated enum InformationCredibilityGrade: String, Codable, Sendable, CaseIterable, Equatable {
    case one, two, three, four, five, six

    public var number: Int {
        switch self {
        case .one: return 1; case .two: return 2; case .three: return 3
        case .four: return 4; case .five: return 5; case .six: return 6
        }
    }
    public var label: String {
        switch self {
        case .one:   return "Confirmed by other sources"
        case .two:   return "Probably true"
        case .three: return "Possibly true"
        case .four:  return "Doubtful"
        case .five:  return "Improbable"
        case .six:   return "Truth cannot be judged"
        }
    }
}

/// Workflow-review vocabulary (never a confirmed claim, a CAPA closure or a legal conclusion). From
/// EffectivenessReviewStepExecutor.swift.
public nonisolated enum WorkflowEffectivenessAssessment: String, Codable, CaseIterable, Sendable {
    case effective
    case partiallyEffective
    case ineffective
    case inconclusive

    /// Anything short of effective needs the further action decided (the review never closes a failed remedy silently).
    public var needsFurtherAction: Bool { self != .effective }
}

/// The recorded lifecycle of a proposed identity merge. Append-only: every step is a new row, so the decision history is
/// fully auditable and a reversal never erases the confirmation it undoes. From InvestigationSubject.swift.
public nonisolated enum IdentityDecisionKind: String, Codable, Sendable, Equatable, CaseIterable {
    case mergeProposed
    case mergeConfirmed
    case mergeRejected
    case mergeReversed

    /// Until a decision is made the two records stay separate (a possible match is never a link).
    public var keepsSeparate: Bool { self != .mergeConfirmed }
}

// MARK: - Expansion catalogue (one list per profession, in Appendix A's professional order)

extension CaseJobCatalog {

    /// Every expansion job the phone runs.
    public static var expansion: [CaseJobDefinition] { investigatorExpansion + lawyerExpansion + complianceExpansion + forensicExpansion + siuExpansion
        + journalistExpansion + researcherExpansion + genealogistExpansion + individualExpansion }

    static let certainty = ["exact", "approximate", "uncertain"]
    static let actionStatus = ["open", "acknowledged", "resolved"]
    static let determination = ["established", "notEstablished", "inconclusive"]
    static let recurrence = ["noRecurrence", "recurred", "notYetKnown"]

    /// A test of a proposed cause (immediate and underlying causes against sequence, mechanism and alternatives); an
    /// inconclusive result says where the evidence runs out, and nothing is established while a link is unresolved.
    static func causal(_ id: String, _ p: WorkPersona, order: Int, _ extra: [CaseJobField]) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: extra + [
            CaseJobField("proposedCause", .longText, required: true), CaseJobField("mechanism", .longText, required: true),
            CaseJobField("sequence", .longText, required: true), CaseJobField("alternatives", .longText, required: true),
            CaseJobField("unresolvedLinks", .longText), CaseJobField("workingAssumptions", .longText),
            CaseJobField("determination", .choice, choices: determination),
            CaseJobField("whereEvidenceRunsOut", .longText, when: CaseJobCondition("determination", ["inconclusive"])),
        ], citations: .optional, title: "proposedCause", open: CaseJobCondition("determination", [""]))
    }

    /// Two records that may concern the same person or entity, both shown; a match needs an independent identifier and
    /// a reviewer; a possible match stays separate; a reversal is a new revision that keeps the match it undoes.
    static func identity(_ id: String, _ p: WorkPersona, order: Int, _ extra: [CaseJobField] = []) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: "RPT", op: "record", kind: .register, fields: [
            CaseJobField("candidateA", .text, required: true), CaseJobField("candidateB", .text, required: true),
            CaseJobField("identifiersCompared", .longText, required: true), CaseJobField("independentIdentifier", .text),
            CaseJobField("decision", .choice, required: true, choices: IdentityDecisionKind.allCases.map(\.rawValue)),
            CaseJobField("reasons", .longText, required: true),
        ] + extra, citations: .required, title: "candidateA", open: CaseJobCondition("decision", ["mergeProposed"]))
    }

    /// An action with its owner, due date, status, basis and the evidence that will show completion; a resolved action
    /// carries that evidence (acknowledgement, resolution and the independent review are kept apart).
    static func actions(_ id: String, _ p: WorkPersona, order: Int, _ extra: [CaseJobField] = []) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("task", .text, required: true), CaseJobField("owner", .member, required: true),
            CaseJobField("dueDay", .day, required: true), CaseJobField("status", .choice, required: true, choices: actionStatus),
            CaseJobField("basis", .longText, required: true), CaseJobField("expectedEvidence", .longText, required: true),
            CaseJobField("completionEvidence", .evidence, when: CaseJobCondition("status", ["resolved"])),
        ] + extra, citations: .optional, title: "task", open: CaseJobCondition("status", ["open", "acknowledged"]))
    }

    /// The independent review of an action after its due date: the evidence inspected, the assessment (a failed outcome
    /// is recorded as such), recurrence, and the further action when it was not effective.
    static func review(_ id: String, _ p: WorkPersona, order: Int, of register: String, _ extra: [CaseJobField] = []) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("actionReviewed", .records, required: true, recordsOf: [register]), CaseJobField("reviewDay", .day, required: true),
            CaseJobField("reviewedBy", .member, required: true), CaseJobField("evidenceInspected", .longText, required: true),
            CaseJobField("freshEvidence", .evidence),
            CaseJobField("assessment", .choice, required: true, choices: WorkflowEffectivenessAssessment.allCases.map(\.rawValue)),
            CaseJobField("recurrence", .choice, required: true, choices: recurrence),
            CaseJobField("furtherAction", .longText, when: CaseJobCondition("assessment", ["partiallyEffective", "ineffective", "inconclusive"])),
        ] + extra, citations: .optional, title: "evidenceInspected", open: CaseJobCondition("recurrence", ["notYetKnown"]))
    }

    /// A dated event as the source states it: the date as written beside the normalised day, its certainty and zone.
    static func chronology(_ id: String, _ p: WorkPersona, order: Int, _ extra: [CaseJobField], open: CaseJobCondition? = nil) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: "RPT", op: "produce", kind: .register, fields: [
            CaseJobField("event", .longText, required: true), CaseJobField("dateAsWritten", .text, required: true), CaseJobField("day", .day),
            CaseJobField("certainty", .choice, required: true, choices: certainty), CaseJobField("timeZone", .text, required: true),
        ] + extra, citations: .required, title: "event", open: open)
    }

    /// An interview, examination or deposition plan: topics and neutral questions, exhibits; once conducted, the date,
    /// the responses and corrections.
    static func interview(_ id: String, _ p: WorkPersona, order: Int, doc: String, _ extra: [CaseJobField]) -> CaseJobDefinition {
        CaseJobDefinition(id, p, order: order, pilot: 0, doc: doc, op: "produce", kind: .register, fields: [
            CaseJobField("interviewee", .text, required: true), CaseJobField("topics", .longText, required: true),
            CaseJobField("questions", .longText, required: true), CaseJobField("exhibits", .evidence),
            CaseJobField("interviewStatus", .choice, required: true, choices: ["planned", "conducted"]),
            CaseJobField("conductedOn", .day, when: CaseJobCondition("interviewStatus", ["conducted"])),
            CaseJobField("responses", .longText, when: CaseJobCondition("interviewStatus", ["conducted"])),
            CaseJobField("corrections", .longText),
        ] + extra, citations: .optional, title: "interviewee", open: CaseJobCondition("interviewStatus", ["planned"]))
    }

    /// A profession's jobs as the phone lists them: the pilot jobs in the §8 order, then the expansion jobs in Appendix
    /// A's professional order.
    public static func jobs(forPersona personaID: String) -> [CaseJobDefinition] {
        pilot(forPersona: personaID) + expansion.filter { $0.personaID == personaID }.sorted { $0.order < $1.order }
    }
}

// MARK: - Rules

public nonisolated enum CaseExpansionRules {

    static func blank(_ v: [String: String], _ k: String) -> Bool { CaseProfessionRules.blank(v, k) }
    static func day(_ v: [String: String], _ k: String) -> String? { v[k].flatMap { CaseJobRules.isDay($0) ? $0 : nil } }
    static func lines(_ s: String?) -> [String] {
        (s ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The checks every expansion job gets from the meaning of its fields, then the job's own.
    public static func check(_ d: CaseJobDefinition, _ v: [String: String]) -> [CaseJobProblem] {
        fieldRules(d, v) + jobRules(d.id, v)
    }

    /// Rules tied to a field's meaning (the same field ID means the same thing in every job that has it).
    static func fieldRules(_ d: CaseJobDefinition, _ v: [String: String]) -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        if let a = day(v, "periodFrom"), let b = day(v, "periodTo"), b < a { out.append(CaseJobProblem("periodTo", "hr.periodOrder")) }
        if d.field("certainty") != nil, v["certainty"] == "exact", blank(v, "day") { out.append(CaseJobProblem("day", "siu.exactNeedsDay")) }
        if v["reconstructed"] == "yes", v["certainty"] == "exact" { out.append(CaseJobProblem("certainty", "chron.reconstructedNotExact")) }
        if let e = day(v, "day"), let later = day(v, "describedOn"), later < e { out.append(CaseJobProblem("describedOn", "chron.describedBeforeEvent")) }
        // A match needs an independent identifier — a name is not one.
        if v["decision"] == IdentityDecisionKind.mergeConfirmed.rawValue, d.field("independentIdentifier") != nil {
            if blank(v, "independentIdentifier") { out.append(CaseJobProblem("independentIdentifier", "identity.independentIdentifierRequired")) }
            let names = [v["candidateA"], v["candidateB"]].compactMap { $0?.lowercased().trimmingCharacters(in: .whitespaces) }
            if let i = v["independentIdentifier"]?.lowercased().trimmingCharacters(in: .whitespaces), names.contains(i) {
                out.append(CaseJobProblem("independentIdentifier", "identity.nameIsNotIdentifier"))
            }
        }
        if let e = day(v, "day"), let knew = day(v, "couldHaveKnownOn"), knew < e { out.append(CaseJobProblem("couldHaveKnownOn", "jrn.knewBeforeEvent")) }
        // A correction changes something (the wording before it is kept beside it, never overwritten).
        if d.field("before") != nil, !blank(v, "after"), same(v["before"], v["after"]) { out.append(CaseJobProblem("after", "correction.unchanged")) }
        if v["determination"] == "established", !blank(v, "unresolvedLinks") { out.append(CaseJobProblem("determination", "causal.unresolvedLinks")) }
        if !blank(v, "reproducedBy"), v["reproducedBy"] == v["preparedBy"] { out.append(CaseJobProblem("reproducedBy", "methods.reproducedBySamePerson")) }
        if !blank(v, "corroboratedBy"), CaseJobRules.ids(v["corroboratedBy"]).contains(where: { CaseJobRules.ids(v["item"]).contains($0) }) {
            out.append(CaseJobProblem("corroboratedBy", "source.corroborationNotIndependent"))
        }
        if let k = SIUSearchKind(rawValue: v["searchKind"] ?? ""), k.authorityMissing(v["authority"]) { out.append(CaseJobProblem("authority", "siu.authorityRequired")) }
        // Amounts compared or added in one record are in one currency (no silent conversion).
        let money = d.fields.filter { $0.type == .money }.map(\.id)
        let given = money.filter { !blank(v, $0) }
        if given.count > 1, let p = CaseProfessionRules.sameCurrency(v, given, report: given[given.count - 1]).first { out.append(p) }
        return out
    }

    /// A job's own rules.
    static func jobRules(_ jobID: String, _ v: [String: String]) -> [CaseJobProblem] {
        switch jobID {
        case "inv.methods":
            // Rival hypotheses are compared against the same evidence: at least two of them.
            return v["method"] == "competingHypotheses" && lines(v["hypotheses"]).count < 2 ? [CaseJobProblem("hypotheses", "methods.twoHypotheses")] : []
        case "inv.subject-dossier":
            // A reported action stays attributable to whoever described it.
            return !blank(v, "reportedActions") && blank(v, "reportedBy") ? [CaseJobProblem("reportedBy", "dossier.attributionRequired")] : []
        case "inv.data-lab":
            // A row marked complete has its date, and its unit when it has a value.
            guard v["quality"] == "complete" else { return [] }
            if blank(v, "day") { return [CaseJobProblem("quality", "datalab.missingDate")] }
            return !blank(v, "value") && blank(v, "unit") ? [CaseJobProblem("quality", "datalab.missingUnit")] : []
        case "law.fact-evidence":
            // A proposition is either supported by an exhibit or its gap is written down.
            return blank(v, "supportingExhibits") && blank(v, "gaps") ? [CaseJobProblem("gaps", "law.propositionNeedsSupportOrGap")] : []
        case "law.damages": return damages(v)
        case "fa.doc-reliability": return statement(v)
        case "siu.source-vetting":
            // A record that is not independent is confirmed with whoever made it (or the attempt is recorded).
            return v["independent"] == "no" && v["confirmationStatus"] == "notSought" ? [CaseJobProblem("confirmationStatus", "siu.confirmationNeeded")] : []
        case "hr.credibility":
            // An assertion is "supported" only by an independent record.
            return v["credibilityAssessment"] == "supported" && blank(v, "independentRecords") ? [CaseJobProblem("independentRecords", "hr.supportNeedsRecord")] : []
        case "law.exhibit-binder": return binder(v)
        default:
            if jobID.hasPrefix("jrn.") { return journalistRules(jobID, v) }
            if jobID.hasPrefix("gen.") { return genealogistRules(jobID, v) }
            if jobID.hasPrefix("ind.") { return individualRules(jobID, v) }
            return researcherRules(jobID, v)
        }
    }

    /// Open for a reason no single field value states (an unreconciled statement, a disputed amount …).
    public static func stillOpen(_ jobID: String, _ v: [String: String]) -> Bool {
        switch jobID {
        case "law.damages": return v["disputed"] == "yes"
        case "fa.doc-reliability": return (statementDifference(v).map { $0.value != 0 } ?? false) || controlDiffers(v)
        case "jrn.interview-plan": return !blank(v, "unansweredPoints") && blank(v, "disposition")
        case "jrn.data-desk": return statedShareDiffers(v)
        case "gen.to-do-review": return v["answerStatus"] == "unresolved"
        default: return false
        }
    }

    /// A head of loss: offsets and the disputed part never exceed the amount (one currency: the field rule).
    static func damages(_ v: [String: String]) -> [CaseJobProblem] {
        guard let a = CaseJobRules.money(v["amount"] ?? "") else { return [] }
        var out: [CaseJobProblem] = []
        if let o = CaseJobRules.money(v["offsets"] ?? ""), o.currency == a.currency, o.value > a.value { out.append(CaseJobProblem("offsets", "law.offsetsExceedAmount")) }
        if let d = CaseJobRules.money(v["disputedAmount"] ?? ""), d.currency == a.currency, d.value > a.value {
            out.append(CaseJobProblem("disputedAmount", "law.disputedExceedsAmount"))
        }
        return out
    }

    /// An exhibit index: one distinct identifier per exhibit, every reference checked against its intended version.
    static func binder(_ v: [String: String]) -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        let numbers = lines(v["exhibitNumbers"])
        if !blank(v, "exhibits"), numbers.count != CaseJobRules.ids(v["exhibits"]).count { out.append(CaseJobProblem("exhibitNumbers", "law.exhibitNumbersCount")) }
        if Set(numbers).count != numbers.count { out.append(CaseJobProblem("exhibitNumbers", "law.exhibitNumbersDuplicate")) }
        if v["versionsChecked"] == "no" { out.append(CaseJobProblem("versionsChecked", "law.versionsNotChecked")) }
        return out
    }

    /// Records that show two source records side by side (one passage for each): identity matches, and an individual's
    /// discrepancy between two papers.
    public static func needsBothRecords(_ jobID: String, _ v: [String: String] = [:]) -> Bool {
        if jobID == "ind.conflicts-gaps" { return v["issueKind"] == "discrepancy" }
        return CaseJobCatalog.definition(jobID).map { $0.field("independentIdentifier") != nil } ?? false
    }
}
