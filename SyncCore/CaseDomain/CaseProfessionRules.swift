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

// MARK: - Forensic accountant (from ForensicSchedule.swift — form standards §A3)

/// Why a line cannot reverse the line it names.
public nonisolated enum FAReversalProblem: String, Codable, Sendable, Equatable {
    case selfReference, originalMissing, reversalNotReadable, originalNotEligible, chained, alsoPaired, crossCurrency, sameDirection, exceedsOutstanding
}

/// A schedule line as the reversal rule reads it: its exact signed value (nil: not readable), stated currency, the line
/// it reverses, the line it is paired with, and a recorded treatment of a currency difference.
public nonisolated struct FAReversalLine: Sendable, Equatable {
    public let id: UUID
    public let value: Decimal?
    public let currency: String
    public let reversalOf: UUID?
    public let pairedWith: UUID?
    public let treatment: String?
    public init(id: UUID, value: Decimal?, currency: String, reversalOf: UUID?, pairedWith: UUID?, treatment: String?) {
        self.id = id; self.value = value; self.currency = currency; self.reversalOf = reversalOf; self.pairedWith = pairedWith; self.treatment = treatment
    }
}

public nonisolated enum FAReversalRule {

    /// Why each line's `reversalOf` does not reconcile (absent: it does, or the line reverses nothing). A full or partial
    /// reversal must name a distinct, readable original in a stated currency that is not itself a reversal; run in the
    /// opposite direction; stay within what earlier valid reversals (in schedule order) left outstanding; never also be
    /// paired; and be in the same currency unless a treatment of the difference is recorded.
    public static func problems(_ lines: [FAReversalLine]) -> [UUID: FAReversalProblem] {
        var out: [UUID: FAReversalProblem] = [:]
        var used: [UUID: Decimal] = [:]
        for l in lines {
            guard let oid = l.reversalOf else { continue }
            if let p = problem(l, original: oid, used: used[oid] ?? 0, lines) { out[l.id] = p; continue }
            if let o = lines.first(where: { $0.id == oid }), o.currency == l.currency, let r = l.value { used[oid, default: 0] += magnitude(r) }
        }
        return out
    }

    static func problem(_ l: FAReversalLine, original oid: UUID, used: Decimal, _ lines: [FAReversalLine]) -> FAReversalProblem? {
        if oid == l.id { return .selfReference }
        guard let o = lines.first(where: { $0.id == oid }) else { return .originalMissing }
        guard let r = l.value, !l.currency.isEmpty else { return .reversalNotReadable }
        guard let v = o.value, !o.currency.isEmpty, v != 0 else { return .originalNotEligible }
        if o.reversalOf != nil || lines.contains(where: { $0.reversalOf == l.id }) { return .chained }
        if l.pairedWith != nil { return .alsoPaired }
        if o.currency != l.currency {
            let treatment = l.treatment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return treatment.isEmpty ? .crossCurrency : nil
        }
        if r == 0 || (r < 0) == (v < 0) { return .sameDirection }
        if used + magnitude(r) > magnitude(v) { return .exceedsOutstanding }
        return nil
    }

    public static func magnitude(_ d: Decimal) -> Decimal { d < 0 ? -d : d }

    /// The valid same-currency reversals of a line (each nets against it).
    public static func validReversals(of id: UUID, _ lines: [FAReversalLine], problems: [UUID: FAReversalProblem]) -> [FAReversalLine] {
        guard let o = lines.first(where: { $0.id == id }) else { return [] }
        return lines.filter { $0.reversalOf == id && problems[$0.id] == nil && $0.currency == o.currency }
    }

    /// What remains of a movement after its valid reversals (signed, in its currency); nil when it is not readable.
    public static func outstanding(_ id: UUID, _ lines: [FAReversalLine]) -> Decimal? {
        guard let v = lines.first(where: { $0.id == id })?.value else { return nil }
        return validReversals(of: id, lines, problems: problems(lines)).reduce(v) { $0 + ($1.value ?? 0) }
    }
}

// MARK: - Insurance SIU (from SIUReferral.swift, SIUReferralRecord.swift)

public nonisolated enum SIUSearchKind: String, Codable, Sendable, CaseIterable {
    /// The insurer's own claim records, searched here.
    case localRecords
    /// A match report someone supplied (the app did not search; it records what was supplied).
    case suppliedExternalReport
    /// A search of an outside database made under a named authority.
    case authorizedExternalSearch
    /// An external search needs the authority it is made under.
    public func authorityMissing(_ authority: String?) -> Bool {
        self == .authorizedExternalSearch && (authority ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    }
}

public nonisolated enum SIUDisposition: String, Codable, Sendable, CaseIterable, Equatable {
    case returnToClaims, referDOI, referNICB, referLawEnforcement
    public var label: String {
        switch self {
        case .returnToClaims: return "Return to claims — suspicion not substantiated"
        case .referDOI: return "Refer to the DOI fraud bureau"
        case .referNICB: return "Refer to NICB"
        case .referLawEnforcement: return "Refer to law enforcement"
        }
    }
    /// External referrals demand the reasonable-suspicion threshold; returning
    /// to claims does not (the file just has to show the work).
    public var isExternalReferral: Bool { self != .returnToClaims }
}

/// The disposition wording of a scheme (the US referral bodies, or the general words that name none).
public nonisolated enum SIUDispositionScheme: String, Codable, Sendable {
    case us, general
    public static func forCountry(_ c: String?) -> SIUDispositionScheme { c == "US" ? .us : .general }
}

// MARK: - Journalist (from FactCheckMemo.swift, FactCheckStory.swift)

public nonisolated enum ClaimVerification: String, Codable, Sendable, CaseIterable, Equatable {
    case verified, partiallyVerified, unverified, disputed
    public var label: String {
        switch self {
        case .verified: return "Verified"
        case .partiallyVerified: return "Partially verified"
        case .unverified: return "Unverified"
        case .disputed: return "Disputed"
        }
    }
    /// Anything short of verified must be framed as alleged/unconfirmed in copy.
    public var mustBeLabelledAlleged: Bool { self != .verified }
}

public nonisolated enum SourcePermission: String, Codable, Sendable, CaseIterable {
    case onRecord, background, confidential
    /// Only a source on the record may be named in anything that leaves the newsroom (FactCheckStory.privateIdentities).
    public var mayBeNamed: Bool { self == .onRecord }
}

// MARK: - Researcher (from ResearchRoutes.swift, ResearchReporting.swift)

public nonisolated enum ResearchRoute: String, Codable, Sendable, CaseIterable {
    case systematicReview, archival
    /// The obligations the route creates. Only a systematic review has screening (PRISMA) and certainty (GRADE) duties.
    public var obligations: [String] {
        switch self {
        case .systematicReview: return ["protocol", "screening", "prismaFlow", "gradeByOutcome"]
        case .archival: return ["shelfMark", "folio", "transcription", "citation"]
        }
    }
}

public nonisolated enum EditorialInterventionKind: String, Codable, Sendable, CaseIterable {
    case expansion, supplied, sic, omission, normalisation, conjecture
    /// An intervention names a passage exactly as it stands in the transcription — the transcription is never altered to
    /// fit the editor's reading (ArchivalItem.interventionProblems).
    public static func fits(_ asInSource: String, _ transcription: String) -> Bool { transcription.contains(asInSource) }
}

// MARK: - Genealogist (from GenealogyProofStandard.swift)

public nonisolated enum GNSearchOutcome: String, Codable, Sendable, CaseIterable {
    /// Searched and found what is recorded.
    case found
    /// Searched the stated coverage and found nothing (a negative search — it counts).
    case negative
    /// Part of the collection could not be searched (damaged, missing years, closed).
    case partial
    /// A negative or partial search counts only with the coverage that was searched.
    public func coverageMissing(_ coverage: String?) -> Bool {
        self != .found && (coverage ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Individual / family (from ResearchRoutes.swift, PersonaSliceStanding.swift)

/// The other side's process state, as they state it.
public nonisolated enum DisputeExternalState: String, Codable, Sendable, CaseIterable {
    case notSent, waitingForReply, replied, closedByThem
    /// Their closing the matter does not settle it for the person until what they asked for was received.
    public static func closureLeavesOpen(_ e: DisputeExternalState, _ p: DisputePersonalOutcome) -> Bool {
        e == .closedByThem && p != .remedyReceived
    }
}

/// What actually happened for the person — recorded independently of the other side's status.
public nonisolated enum DisputePersonalOutcome: String, Codable, Sendable, CaseIterable {
    case pending, remedyReceived, partlyReceived, notReceived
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
        case "fa.engagement":
            if let a = v["periodFrom"], let b = v["periodTo"], CaseJobRules.isDay(a), CaseJobRules.isDay(b), b < a { return [CaseJobProblem("periodTo", "hr.periodOrder")] }
            return []
        case "fa.tracing-schedule": return sameCurrency(v, ["amount", "openingBalance"], report: "openingBalance")
        case "fa.expert-report": return sameCurrency(v, ["grossFlow", "estimatedLoss", "offsets", "recoveries"], report: "estimatedLoss")
        case "siu.claim-intake": return []
        case "siu.loss-chronology":
            return v["certainty"] == "exact" && blank(v, "day") ? [CaseJobProblem("day", "siu.exactNeedsDay")] : []
        case "siu.referral-report":
            var out: [CaseJobProblem] = []
            if let k = SIUSearchKind(rawValue: v["searchKind"] ?? ""), k.authorityMissing(v["authority"]) { out.append(CaseJobProblem("authority", "siu.authorityRequired")) }
            if v["identityStatus"] == "confirmed", blank(v, "identityBasis") { out.append(CaseJobProblem("identityBasis", "required")) }
            return out
        case "jrn.claim-board", "jrn.fact-verification":
            // A claim that is not verified is framed as alleged in copy (ClaimVerification.mustBeLabelledAlleged).
            guard let st = ClaimVerification(rawValue: v["verification"] ?? ""), st.mustBeLabelledAlleged, v["framedAsAlleged"] == "no" else { return [] }
            return [CaseJobProblem("framedAsAlleged", "jrn.mustBeAlleged")]
        case "jrn.source-vault":
            // A protected source has a public attribution that does not name them.
            guard let p = SourcePermission(rawValue: v["permission"] ?? ""), !p.mayBeNamed else { return [] }
            if blank(v, "publicAttribution") { return [CaseJobProblem("publicAttribution", "required")] }
            let id = (v["identity"] ?? "").lowercased()
            return !id.isEmpty && (v["publicAttribution"] ?? "").lowercased().contains(id) ? [CaseJobProblem("publicAttribution", "jrn.attributionNamesSource")] : []
        case "jrn.right-of-reply":
            if v["outcome"] == "replied", blank(v, "reply") { return [CaseJobProblem("reply", "required")] }
            return []
        case "res.transcription":
            guard !blank(v, "interventionAsInSource") else { return [] }
            return EditorialInterventionKind.fits(v["interventionAsInSource"] ?? "", v["transcription"] ?? "") ? []
                : [CaseJobProblem("interventionAsInSource", "res.interventionNotInTranscription")]
        case "res.bibliography":
            return v["checkResult"] == "discrepanciesFound" && blank(v, "discrepancies") ? [CaseJobProblem("discrepancies", "required")] : []
        case "gen.research-log":
            guard let o = GNSearchOutcome(rawValue: v["outcome"] ?? ""), o.coverageMissing(v["coverage"]) else { return [] }
            return [CaseJobProblem("coverage", "gen.coverageRequired")]
        case "ind.fix-it":
            // An acknowledgement is not a refund: "received" needs the amount received to cover what was asked for.
            var out = sameCurrency(v, ["amountRequested", "amountReceived"], report: "amountReceived")
            if v["myOutcome"] == DisputePersonalOutcome.remedyReceived.rawValue, let asked = CaseJobRules.money(v["amountRequested"] ?? "") {
                let got = CaseJobRules.money(v["amountReceived"] ?? "")
                if got == nil || (got!.currency == asked.currency && got!.value < asked.value) { out.append(CaseJobProblem("myOutcome", "ind.remedyNotReceived")) }
            }
            return out
        case "ind.secure-share":
            return v["inspected"] == "no" ? [CaseJobProblem("inspected", "ind.inspectFirst")] : []
        default:
            // The expansion jobs (CaseJobExpansion.swift): rules by field meaning, then the job's own.
            guard let d = CaseJobCatalog.expansion.first(where: { $0.id == jobID }) else { return [] }
            return CaseExpansionRules.check(d, v)
        }
    }

    /// Amounts that are compared or added are in one currency (no silent conversion).
    static func sameCurrency(_ v: [String: String], _ keys: [String], report: String) -> [CaseJobProblem] {
        let currencies = Set(keys.compactMap { v[$0] }.compactMap { CaseJobRules.money($0)?.currency })
        return currencies.count > 1 ? [CaseJobProblem(report, "fa.currencyMismatch")] : []
    }

    /// The signed value of a schedule row: a debit leaves the account (negative), a credit arrives (positive).
    public static func signedAmount(_ v: [String: String]) -> (value: Decimal, currency: String)? {
        guard let m = CaseJobRules.money(v["amount"] ?? "") else { return nil }
        let mag = FAReversalRule.magnitude(m.value)
        return (v["direction"] == "debit" ? -mag : mag, m.currency)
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
