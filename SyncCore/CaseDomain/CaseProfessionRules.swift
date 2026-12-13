//
//  CaseProfessionRules.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 reuse strategy ("avoid separate versions of the same rule") — the professions'
//  rule types moved from the Mac's persona slices (Kalsmritikosh/Investigate/PersonaSlices/*) without change of behaviour:
//  the cases, the stable IDs and the checks live here; each app keeps its own words (the Mac's `label` extensions stay in
//  the slice files). `CaseProfessionRules.check` applies them to a phone job record (CaseJobRules).
//

import Foundation

// MARK: - Lawyer (from PrivilegeLog.swift, LawyerPrivilegeReview.swift, LawyerPrivilegeLogTable.swift)

public nonisolated enum PrivilegeBasis: String, Codable, Sendable, CaseIterable, Equatable {
    case attorneyClient, workProduct, both, other
    public var label: String {
        switch self {
        case .attorneyClient: return "Attorney–Client (AC)"
        case .workProduct: return "Work Product (WP)"
        case .both: return "AC + WP"
        case .other: return "Other (state in description)"
        }
    }
    public var code: String {
        switch self {
        case .attorneyClient: return "AC"
        case .workProduct: return "WP"
        case .both: return "AC/WP"
        case .other: return "Other"
        }
    }
}

public nonisolated enum PrivilegeReviewScheme: String, Codable, Sendable, CaseIterable {
    /// The historical scheme of the existing privilege log (US, FRCP 26(b)(5)): AC / WP / AC-WP / Other.
    case usFRCP
    /// India pilot: lawyer–client professional communications and material prepared for the litigation (not validated).
    case indiaPilot
    /// No country's rule claimed: confidential, withheld for legal advice, not privileged.
    case general

    /// The scheme a NEW matter uses, from its country (never from the device's region).
    public static func forNewMatter(country: String?) -> PrivilegeReviewScheme {
        switch country {
        case "US": return .usFRCP
        case "IN": return .indiaPilot
        default: return .general
        }
    }

    /// The stable classification ids this scheme offers (stored).
    public var classificationIDs: [String] {
        switch self {
        case .usFRCP: return PrivilegeBasis.allCases.map(\.code)
        case .indiaPilot: return ["in.professional", "in.litigation", "in.settlement", "none"]
        case .general: return ["gen.legalAdvice", "gen.confidential", "none"]
        }
    }

    public func isWithheld(_ classification: String) -> Bool { classification != "none" }

    /// A withheld document (or attachment) needs the reason it is withheld.
    public func reasonMissing(classification: String, reason: String) -> Bool {
        isWithheld(classification) && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// What happens to the document.
public nonisolated enum PrivilegeDisposition: String, Codable, Sendable, CaseIterable {
    case withheldInFull, producedRedacted, produced
}

// MARK: - HR / workplace (from WorkplaceInvestigation.swift, WorkplaceProcess.swift)

public nonisolated enum WIResponseState: String, Codable, Sendable, CaseIterable {
    case notYetPut, awaitingResponse, responded, declined
    public var label: String {
        switch self {
        case .notYetPut: return "Not yet put to the respondent"
        case .awaitingResponse: return "Put to them — awaiting a response"
        case .responded: return "Responded"
        case .declined: return "Given the chance; declined to respond"
        }
    }
    /// An allegation is decided only after it was put to the respondent (WorkplaceProcessRecord.decide).
    public var allowsDecision: Bool { self != .notYetPut }
}

/// The standard of proof the findings apply.
public nonisolated enum WIStandard: String, Codable, Sendable, CaseIterable {
    case balanceOfProbabilities, preponderance, clearAndConvincing, beyondReasonableDoubt
    public var label: String {
        switch self {
        case .balanceOfProbabilities: return "Balance of probabilities"
        case .preponderance: return "Preponderance of the evidence"
        case .clearAndConvincing: return "Clear and convincing evidence"
        case .beyondReasonableDoubt: return "Beyond reasonable doubt"
        }
    }
}

public nonisolated enum WIAllegationOutcome: String, Codable, Sendable, CaseIterable {
    case substantiated, notSubstantiated, partlySubstantiated, inconclusive
}

// MARK: - Applying the rules to a job record

public nonisolated enum CaseProfessionRules {

    /// The profession's own rules for one record of a job (field values by stable field ID).
    public static func check(_ jobID: String, _ v: [String: String], country: String) -> [CaseJobProblem] {
        switch jobID {
        case "law.privilege": return privilege(v, country: country)
        // A production set is released only after its privilege dispositions were checked.
        case "law.production": return v["privilegeChecked"] == "no" ? [CaseJobProblem("privilegeChecked", "production.privilegeNotChecked")] : []
        case "hr.complaint-intake":
            let same = !blank(v, "impartialReviewer") && v["impartialReviewer"]?.lowercased() == v["reportedBy"]?.lowercased()
            return same ? [CaseJobProblem("impartialReviewer", "hr.reviewerIsReporter")] : []
        case "hr.allegations": return allegation(v)
        case "hr.statements":
            return v["difference"] == "material" && blank(v, "allegation") ? [CaseJobProblem("allegation", "hr.materialNeedsAllegation")] : []
        default: return []
        }
    }

    /// The period runs forwards; an outcome only after the allegation was put to the respondent (the Mac's decide rule).
    static func allegation(_ v: [String: String]) -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        if let a = v["periodFrom"], let b = v["periodTo"], CaseJobRules.isDay(a), CaseJobRules.isDay(b), b < a { out.append(CaseJobProblem("periodTo", "hr.periodOrder")) }
        if !blank(v, "outcome"), let r = WIResponseState(rawValue: v["response"] ?? ""), !r.allowsDecision { out.append(CaseJobProblem("outcome", "hr.responseFirst")) }
        return out
    }

    static func blank(_ v: [String: String], _ k: String) -> Bool { (v[k] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// law.privilege — the matter's scheme (from its stated country) decides the classifications; a withheld document
    /// needs its basis; the disposition must agree with the claim (a claimed document is not produced unredacted, a
    /// document nobody claims is not withheld in full).
    static func privilege(_ v: [String: String], country: String) -> [CaseJobProblem] {
        let scheme = PrivilegeReviewScheme.forNewMatter(country: country)
        guard let c = v["classification"], !c.isEmpty else { return [] }
        var out: [CaseJobProblem] = []
        if scheme.reasonMissing(classification: c, reason: v["basis"] ?? "") { out.append(CaseJobProblem("basis", "privilege.basisRequired")) }
        let d = PrivilegeDisposition(rawValue: v["disposition"] ?? "")
        if scheme.isWithheld(c), d == .produced { out.append(CaseJobProblem("disposition", "privilege.withheldButProduced")) }
        if !scheme.isWithheld(c), d == .withheldInFull { out.append(CaseJobProblem("disposition", "privilege.withheldWithoutClaim")) }
        return out
    }
}
