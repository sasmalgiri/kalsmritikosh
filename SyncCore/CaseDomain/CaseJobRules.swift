//
//  CaseJobRules.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 "Professional forms, jurisdiction and language" and Appendix A — the
//  professional jobs as stable definitions: job ID (Appendix A / WCJobDefinitionsData), the Mac's completion rule (document
//  type and posting operation), stable field IDs with a type, required conditions, restricted fields, linked sources, and
//  the field-level checks. One version of each rule: the phone's store and screens and the Mac read these; the
//  profession-specific rules call the Mac's own (moved) rule types in CaseProfessionRules.swift. Pure value code: no I/O,
//  no words (each app labels the stable IDs in its own catalogue).
//

import Foundation

/// What a job finishes with (Appendix A's acceptance check, by shape).
public nonisolated enum CaseJobKind: String, Sendable, Codable, Equatable {
    /// Opens the case: reopened later with the same role, scope and assignment.
    case intake
    /// A register, worksheet or log of records (each record revised, never overwritten, and decided by a reviewer).
    case register
    /// A lookup: a scoped answer or a documented no-result search (no document required).
    case lookup
    /// An output that leaves the case: reviewed records issued to a recipient as a checked PDF with a receipt.
    case report
    /// Closing (and reopening) with the reason, unresolved items and the reopening history.
    case closure
}

public nonisolated enum CaseJobFieldType: String, Sendable, Codable, Equatable {
    case text, longText
    /// yyyy-MM-dd (a calendar day; the time zone is the record's).
    case day
    /// One exact amount with an explicitly stated currency ("600000.00 EUR"), read by FAMoney.
    case money
    case choice
    /// A member of the case (checked by the store).
    case member
    /// Evidence items of the same case, comma-separated IDs (checked by the store).
    case evidence
    /// Other records of the same case, comma-separated IDs (checked by the store; `recordsOf` names their jobs).
    case records
    case yesNo
}

/// "Required when field X has one of these values" / "the record is open while field X has one of these values".
public nonisolated struct CaseJobCondition: Sendable, Equatable, Hashable {
    public let field: String
    public let values: [String]
    public init(_ field: String, _ values: [String]) { self.field = field; self.values = values }
    public func holds(_ v: [String: String]) -> Bool { values.contains(v[field] ?? "") }
}

public nonisolated struct CaseJobField: Sendable, Equatable, Hashable {
    public let id: String
    public let type: CaseJobFieldType
    public let required: Bool
    public let choices: [String]
    public let requiredWhen: CaseJobCondition?
    /// Kept out of every output to a recipient and from people without work or review rights in the case.
    public let restricted: Bool
    /// For `.records`: the jobs the linked records belong to.
    public let recordsOf: [String]

    public init(_ id: String, _ type: CaseJobFieldType, required: Bool = false, choices: [String] = [], when: CaseJobCondition? = nil,
                restricted: Bool = false, recordsOf: [String] = []) {
        self.id = id; self.type = type; self.required = required; self.choices = choices; self.requiredWhen = when
        self.restricted = restricted; self.recordsOf = recordsOf
    }
}

public nonisolated enum CaseJobCitationNeed: String, Sendable, Codable, Equatable { case none, optional, required }

public nonisolated struct CaseJobDefinition: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let personaID: String
    /// Professional order (Appendix A) and the pilot order (§8) — the order the phone shows them in.
    public let order: Int
    public let pilotOrder: Int
    /// The Mac's completion rule: work product `<id>.<docType>` posted by `<operation>`.
    public let docType: String
    public let operation: String
    public let kind: CaseJobKind
    public let fields: [CaseJobField]
    public let citations: CaseJobCitationNeed
    /// The field naming a record in lists and outputs.
    public let titleField: String
    /// While this holds, the record is still open (listed on closing and as a reminder).
    public let openWhen: CaseJobCondition?

    public var workProductID: String { id + "." + docType }
    public func field(_ id: String) -> CaseJobField? { fields.first { $0.id == id } }

    public init(_ id: String, _ persona: WorkPersona, order: Int, pilot: Int, doc: String, op: String, kind: CaseJobKind,
                fields: [CaseJobField] = [], citations: CaseJobCitationNeed = .optional, title: String = "", open: CaseJobCondition? = nil) {
        self.id = id; self.personaID = persona.rawValue; self.order = order; self.pilotOrder = pilot; self.docType = doc
        self.operation = id + "." + op; self.kind = kind; self.fields = fields; self.citations = citations
        self.titleField = title.isEmpty ? (fields.first?.id ?? "") : title; self.openWhen = open
    }

    public static func == (a: CaseJobDefinition, b: CaseJobDefinition) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

/// One field-level problem: the field and the rule it breaks (a stable rule ID the screens word).
public nonisolated struct CaseJobProblem: Sendable, Equatable, Hashable {
    public let field: String
    public let rule: String
    public init(_ field: String, _ rule: String) { self.field = field; self.rule = rule }
}

// MARK: - Checks

public nonisolated enum CaseJobRules {

    public static func isDay(_ s: String) -> Bool {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        guard s.count == 10, let d = f.date(from: s) else { return false }
        return f.string(from: d) == s
    }

    /// An amount the shared money rule reads as ONE exact value in an explicitly stated currency (never a guessed one).
    public static func money(_ s: String) -> (value: Decimal, currency: String)? {
        let cur = FAMoney.currency(of: s)
        guard !cur.isEmpty, !FAMoney.currencyIsAmbiguous(s), let v = FAMoney.value(of: s, currency: cur) else { return nil }
        return (v, cur)
    }

    /// The choices a field offers in a case's context (some follow the case's explicitly stated country).
    public static func choices(_ d: CaseJobDefinition, _ field: CaseJobField, country: String) -> [String] {
        if d.id == "law.privilege", field.id == "classification" { return PrivilegeReviewScheme.forNewMatter(country: country).classificationIDs }
        return field.choices
    }

    /// Every problem with a record's values: required fields (also conditionally required ones), types and choices,
    /// then the profession's own rules. An empty list means the record may be saved.
    public static func check(_ d: CaseJobDefinition, _ values: [String: String], country: String) -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        for f in d.fields {
            let v = (values[f.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let needed = f.required || (f.requiredWhen?.holds(values) ?? false)
            if v.isEmpty { if needed { out.append(CaseJobProblem(f.id, "required")) }; continue }
            switch f.type {
            case .day: if !isDay(v) { out.append(CaseJobProblem(f.id, "day")) }
            case .money: if money(v) == nil { out.append(CaseJobProblem(f.id, "money")) }
            case .choice: if !choices(d, f, country: country).contains(v) { out.append(CaseJobProblem(f.id, "choice")) }
            case .yesNo: if v != "yes" && v != "no" { out.append(CaseJobProblem(f.id, "choice")) }
            default: break
            }
        }
        return out + CaseProfessionRules.check(d.id, values, country: country)
    }

    /// Whether a saved record is still open (a deadline not resolved, a claim not verified, a reminder not done).
    public static func isOpen(_ d: CaseJobDefinition, _ values: [String: String]) -> Bool {
        (d.openWhen?.holds(values) ?? false) || CaseExpansionRules.stillOpen(d.id, values)
    }

    /// A list field's IDs ("a, b, c").
    public static func ids(_ s: String?) -> [String] {
        (s ?? "").split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

// MARK: - Procedure coverage (pilot packs only where the case's explicit jurisdiction matches)

/// Where a bundled pilot pack applies (the Mac's ProcedurePacksBundled scopes read these; one version of each scope).
public nonisolated struct CaseProcedurePilotScope: Sendable, Equatable {
    public let packID: String
    public let version: String
    public let countries: [String]
    public let subdivisions: [String]
    public let requires: String?
    public let offered: [String]
    public let assignments: [String]

    public static let indiaCourtLinked = CaseProcedurePilotScope(packID: "in.court-linked-matter", version: "2026.12-pilot.1", countries: ["IN"],
        subdivisions: [], requires: nil, offered: [], assignments: ["lawyer.litigation"])
    public static let englandWalesInvestigation = CaseProcedurePilotScope(packID: "gb-ew.investigation", version: "2026.12-pilot.1",
        countries: ["GB"], subdivisions: ["GB-ENG", "GB-WLS"], requires: "subdivision", offered: ["GB-ENG", "GB-WLS", "GB-SCT", "GB-NIR"],
        assignments: ["investigator.policing", "investigator.internal"])
    public static let bundled = [indiaCourtLinked, englandWalesInvestigation]
}

/// How a case's procedure is covered: a pilot pack (never validated by a practitioner yet) or the general workflow, with why.
public nonisolated enum CaseProcedureCoverage: Sendable, Equatable {
    case pilot(packID: String, version: String)
    case general(reason: String)

    public var isPilot: Bool { if case .pilot = self { return true }; return false }
}

public nonisolated enum CaseProcedureScopeRule {

    /// The country a jurisdiction id points at ("iso3166-2:IN-DL" → IN; "text:FR" → FR), when it does.
    public static func country(of j: CaseJurisdictionRef) -> String? {
        let raw = j.id.hasPrefix("iso3166-2:") ? String(j.id.dropFirst("iso3166-2:".count)) : j.id.hasPrefix("text:") ? String(j.id.dropFirst(5)) : j.id
        let head = raw.split(separator: "-").first.map(String.init)?.uppercased() ?? ""
        return CaseCountry.isISOCode(head) ? head : nil
    }

    public static func subdivision(of j: CaseJurisdictionRef) -> String? {
        j.id.hasPrefix("iso3166-2:") ? String(j.id.dropFirst("iso3166-2:".count)).uppercased() : nil
    }

    /// nil when the scope fits the case's explicitly stated country, assignment and primary jurisdiction; otherwise the
    /// general-workflow reason ("countryNotStated", "assignmentNotStated", "international", "noPack",
    /// "jurisdictionNeeded", "outOfScope"). Nothing is inferred from the device's region or language.
    public static func misfit(_ s: CaseProcedurePilotScope, country: String, assignmentID: String?, jurisdictions: [CaseJurisdictionRef]) -> String? {
        guard country != CaseCountry.unspecified else { return "countryNotStated" }
        guard let assignment = assignmentID else { return "assignmentNotStated" }
        guard country != CaseCountry.international else { return "international" }
        guard s.countries.contains(country), s.assignments.contains(assignment) else { return "noPack" }
        guard !s.subdivisions.isEmpty else { return nil }
        guard let sub = jurisdictions.filter({ !$0.secondary }).compactMap(subdivision(of:)).first else { return "jurisdictionNeeded" }
        return s.subdivisions.contains(sub) ? nil : "outOfScope"
    }

    /// The case's coverage: the first bundled pilot pack that fits, or the general workflow with the reason.
    public static func coverage(country: String, assignmentID: String?, jurisdictions: [CaseJurisdictionRef]) -> CaseProcedureCoverage {
        var reason = "noPack"
        for s in CaseProcedurePilotScope.bundled {
            guard let r = misfit(s, country: country, assignmentID: assignmentID, jurisdictions: jurisdictions) else {
                return .pilot(packID: s.packID, version: s.version)
            }
            if r != "noPack" { reason = r }
        }
        return .general(reason: reason)
    }
}
