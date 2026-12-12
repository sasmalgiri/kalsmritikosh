//
//  ProcedurePack.swift
//  Kalsmritikosh
//
//  CS4 (owner instructions 2026-12-10: Deep Engineering §4 and §9 row 4; Language and Country §3; Professional Workspace
//  "Engineering details") — the format of a country / procedure pack, the bundled library, the loader and the one statement
//  every surface uses (the case's context line, the live gate, the SOP handbook, the case report and the certificate).
//
//  A pack is versioned data embedded in the app (no network, nothing downloaded): its stable id and version, its scope
//  (countries, the subdivisions it covers, the professions and assignments it supports), its effective period, sources,
//  review date and responsible maintainer, and per assignment the local terms (translation keys + the official term kept
//  literal), the primary work screen, typed fields and identifiers with validation, date and number conventions, status
//  transitions, permitted decision-makers, handoffs, required documents, output templates and test cases. Every rule has an
//  id, scope, source, version, authority, exception policy and effect and is an official requirement, an office convention
//  or an optional convenience. Older versions stay in the library so a case keeps the version it pinned.
//
//  The loader: an explicit country is required; a subdivision, forum, regulator or institution is asked only when the
//  pack needs it; a cross-border file's overlaps wait for a person's decision; the nearest country's rules or deadlines are
//  never borrowed; a missing, out-of-scope or outdated pack gives the GENERAL workflow, and the reason is disclosed before
//  any action that would have used the pack.
//

import Foundation

// MARK: - Text

/// A pack's words: a stable translation key in the `CaseContext` table with its English default. `l10n.py sources` collects
/// every PackText literal (a key and its English words). The stored value is always the id, never these words.
public nonisolated struct PackText: Sendable, Equatable, Hashable {
    public let key: String
    public let english: String
    public init(_ key: String, _ english: String) { self.key = key; self.english = english }
    /// In the interface language (an untranslated key shows its English default).
    public var text: String { L10n.table(CaseContextText.table, key, english) }
}

// MARK: - Format

/// How binding a rule is. Shown separately everywhere a rule is shown.
public nonisolated enum ProcedureRuleClass: String, Sendable, CaseIterable, Codable {
    /// Set by law, a court, a regulator or another official authority.
    case officialRequirement
    /// How an office or team usually works; it can be changed by that office.
    case officeConvention
    /// A help the app offers; nobody requires it.
    case optionalConvenience

    public var label: String {
        switch self {
        case .officialRequirement: return CaseContextText.text("procedure.class.official", "Official requirement")
        case .officeConvention: return CaseContextText.text("procedure.class.office", "Office convention")
        case .optionalConvenience: return CaseContextText.text("procedure.class.optional", "Optional convenience")
        }
    }
}

/// Whether a practitioner has reviewed the pack.
public nonisolated enum ProcedurePackStatus: String, Sendable, CaseIterable, Codable {
    case pilot, validated
    public var label: String {
        switch self {
        case .pilot: return CaseContextText.text("procedure.status.pilot", "Pilot — not yet reviewed by a practitioner")
        case .validated: return CaseContextText.text("procedure.status.validated", "Validated by a practitioner")
        }
    }
}

/// A public source a pack rests on. The title is the source's own (kept literal); no form is invented.
public nonisolated struct ProcedureSource: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let url: String?
    public let note: PackText?
}

/// Where a pack applies.
public nonisolated struct ProcedureScope: Sendable, Equatable, Hashable {
    /// ISO 3166-1 codes.
    public let countries: [String]
    /// ISO 3166-2 codes the pack covers inside those countries; empty: the whole country.
    public let subdivisions: [String]
    /// The jurisdiction kind the person must give before the pack applies (asked only then), with the choices offered.
    public let requires: String?
    public let offered: [String]
    /// Assignment type ids (`CaseAssignmentCatalog`).
    public let assignments: [String]
    public var personas: [String] { Array(Set(assignments.compactMap { CaseAssignmentCatalog.type($0)?.personaID })).sorted() }
}

/// One procedural rule.
public nonisolated struct ProcedureRule: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    /// The assignments it applies to.
    public let scope: [String]
    public let sourceIDs: [String]
    public let version: String
    public let ruleClass: ProcedureRuleClass
    /// Who sets it (a statute, the court, the office…).
    public let authority: PackText
    public let text: PackText
    /// What the app does because of it.
    public let effect: PackText
    /// What happens when it does not fit the matter.
    public let exceptionPolicy: PackText
}

public nonisolated enum ProcedureFieldType: String, Sendable, Codable {
    case text, identifier, date, partyName, person
}

/// A validation of a field. A format hint never refuses a value: it says what was expected and keeps what was typed.
public nonisolated struct ProcedureValidation: Sendable, Equatable, Hashable {
    public let pattern: String
    public let formatHintOnly: Bool
    public let message: PackText

    /// The value with spaces and dashes removed and upper-cased (identifiers only), then matched.
    public func check(_ value: String) -> Bool {
        let v = value.uppercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
        return v.range(of: pattern, options: .regularExpression) != nil
    }
}

/// A typed field or identifier the assignment shows.
public nonisolated struct ProcedureField: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: PackText
    public let type: ProcedureFieldType
    public let required: Bool
    public let repeatable: Bool
    /// The official term kept literal in every interface language ("CNR").
    public let officialTerm: String?
    public let validation: ProcedureValidation?
}

/// A local term: the explanation in the interface language beside the official term (literal) and accepted aliases.
public nonisolated struct ProcedureTerm: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: PackText
    public let official: String
    public let aliases: [String]
}

public nonisolated struct ProcedureRole: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: PackText
}

public nonisolated struct ProcedureTransition: Sendable, Equatable, Hashable {
    public let record: String
    public let from: String
    public let to: String
    /// The roles that may make this change.
    public let by: [String]
}

public nonisolated struct ProcedureHandoff: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let from: String
    public let to: String
    public let what: PackText
}

public nonisolated struct ProcedureDocument: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: PackText
    public let ruleID: String?
}

public nonisolated struct ProcedureOutputTemplate: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let label: PackText
    public let version: String
}

/// A date the assignment knows: supplied by a source, calculated by the app (a reminder with its basis) or confirmed by a
/// person. Never a mix.
public nonisolated struct ProcedureDateRule: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let kind: CaseProcedureDateKind
    public let label: PackText
    public let basis: PackText
    public let ruleID: String
}

public nonisolated struct ProcedureConventions: Sendable, Equatable, Hashable {
    /// How dates are written in the source documents (kept as written; display follows the interface).
    public let dates: PackText
    public let numbers: PackText
    public let timeZone: String
}

/// A test case the pack declares (the suite that exercises it is named).
public nonisolated struct ProcedureTestCase: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let suite: String
}

/// What a pack adds for one assignment.
public nonisolated struct ProcedureAssignmentSpec: Sendable, Equatable, Hashable {
    public let assignmentID: String
    /// The primary work screen's stable id and its name.
    public let primaryScreen: String
    public let primaryScreenLabel: PackText
    public let terms: [ProcedureTerm]
    public let fields: [ProcedureField]
    public let conventions: ProcedureConventions
    public let transitions: [ProcedureTransition]
    public let decisionMakers: [ProcedureRole]
    public let handoffs: [ProcedureHandoff]
    public let requiredDocuments: [ProcedureDocument]
    public let outputs: [ProcedureOutputTemplate]
    public let dateRules: [ProcedureDateRule]
    public let testCases: [ProcedureTestCase]
    public func field(_ id: String) -> ProcedureField? { fields.first { $0.id == id } }
}

/// One version of a country / procedure pack.
public nonisolated struct ProcedurePack: Sendable, Equatable, Hashable, Identifiable {
    public let packID: String
    public let version: String
    public let name: PackText
    public let status: ProcedurePackStatus
    public let scope: ProcedureScope
    public let effectiveFrom: Date
    public let effectiveUntil: Date?
    public let reviewDue: Date
    public let maintainer: String
    public let sources: [ProcedureSource]
    public let rules: [ProcedureRule]
    public let assignments: [ProcedureAssignmentSpec]
    /// How the pack differs from the general workflow, in words.
    public let deviations: [PackText]
    public var id: String { "\(packID)@\(version)" }

    public func spec(_ assignmentID: String?) -> ProcedureAssignmentSpec? { assignments.first { $0.assignmentID == assignmentID } }
    public func rules(for assignmentID: String?) -> [ProcedureRule] { rules.filter { r in assignmentID.map { r.scope.contains($0) } ?? false } }

    /// Why the pack may not be used on `now` (nil: current).
    public func outdated(at now: Date) -> ProcedureOutdated? {
        if now < effectiveFrom { return .notYetEffective(effectiveFrom) }
        if let until = effectiveUntil, now > until { return .expired(until) }
        if now > reviewDue { return .reviewOverdue(reviewDue) }
        return nil
    }

    /// A calendar day at noon UTC (pack dates are days).
    public static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d; c.hour = 12
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return cal.date(from: c) ?? Date(timeIntervalSince1970: 0)
    }
}

public nonisolated enum ProcedureOutdated: Sendable, Equatable, Hashable {
    case notYetEffective(Date), expired(Date), reviewOverdue(Date)
}

// MARK: - Library

/// The packs bundled with this build, every version kept (a case keeps the version it pinned).
public nonisolated struct ProcedurePackLibrary: Sendable {
    public let packs: [ProcedurePack]
    public init(packs: [ProcedurePack]) { self.packs = packs }

    public static let bundled = ProcedurePackLibrary(packs: ProcedurePacksBundled.all)

    public func pack(_ id: String, version: String) -> ProcedurePack? { packs.first { $0.packID == id && $0.version == version } }
    public func versions(_ id: String) -> [ProcedurePack] { packs.filter { $0.packID == id }.sorted { $0.effectiveFrom > $1.effectiveFrom } }

    /// Packs whose scope names this country and assignment, newest first.
    public func candidates(country: String, assignmentID: String?) -> [ProcedurePack] {
        guard let a = assignmentID else { return [] }
        return packs.filter { $0.scope.countries.contains(country) && $0.scope.assignments.contains(a) }
            .sorted { $0.effectiveFrom > $1.effectiveFrom }
    }
}

// MARK: - Resolution

/// A secondary obligation of a cross-border case that the primary pack does not cover.
public nonisolated struct ProcedureOverlap: Sendable, Equatable, Hashable {
    public let jurisdiction: String
    public let country: String?
    /// A pack this build has for that country and assignment (never applied by itself).
    public let otherPack: String?
}

/// The person's decision on a cross-border case's overlaps (a `overlapDecision` procedure record).
public nonisolated enum ProcedureOverlapChoice: String, Sendable, CaseIterable, Codable {
    /// Follow the primary jurisdiction's pack; the secondary obligations are handled by hand (shown as deviations).
    case followPrimaryPack
    /// Use the general workflow for the whole case.
    case generalWorkflow
    public var label: String {
        switch self {
        case .followPrimaryPack: return CaseContextText.text("procedure.overlap.choice.primary", "Follow the primary jurisdiction's procedure and handle the other obligations by hand")
        case .generalWorkflow: return CaseContextText.text("procedure.overlap.choice.general", "Use the general workflow for this case")
        }
    }
}

/// Why a case runs the general workflow.
public nonisolated enum ProcedureGeneralReason: Sendable, Equatable, Hashable {
    case countryNotStated
    case assignmentNotStated
    case noPack(country: String, assignmentID: String?)
    case international
    case jurisdictionNeeded(packID: String, kind: String, offered: [String])
    case outOfScope(packID: String, given: String)
    case outdated(packID: String, version: String, ProcedureOutdated)
    case pinnedMissing(packID: String, version: String)
    case overlapUndecided(packID: String, [ProcedureOverlap])
    case overlapDecidedGeneral(packID: String)
    /// A pack exists for the combination, but the case's context was recorded without it (before packs existed, or by a
    /// path that does not pin): it is adopted only by a recorded, previewed change.
    case packAvailable(packID: String, version: String)
}

public nonisolated enum ProcedureResolution: Sendable, Equatable, Hashable {
    case pack(ProcedurePack, ProcedureAssignmentSpec, overlaps: [ProcedureOverlap])
    case general(ProcedureGeneralReason)

    public var pack: ProcedurePack? { if case .pack(let p, _, _) = self { return p } else { return nil } }
    public var spec: ProcedureAssignmentSpec? { if case .pack(_, let s, _) = self { return s } else { return nil } }
    public var isGeneral: Bool { pack == nil }
    public var generalReason: ProcedureGeneralReason? { if case .general(let r) = self { return r } else { return nil } }
    /// Overlaps waiting for a person's decision.
    public var undecidedOverlaps: [ProcedureOverlap] {
        if case .general(.overlapUndecided(_, let o)) = self { return o } else { return [] }
    }
}

public nonisolated enum ProcedureLoader {

    /// The country a jurisdiction id points at ("iso3166-2:IN-DL" → IN; "text:FR" → FR), when it does.
    static func country(of j: CaseJurisdictionRef) -> String? {
        let raw = j.id.hasPrefix("iso3166-2:") ? String(j.id.dropFirst("iso3166-2:".count)) : j.id.hasPrefix("text:") ? String(j.id.dropFirst(5)) : j.id
        let head = raw.split(separator: "-").first.map(String.init)?.uppercased() ?? ""
        return CaseCountry.isISOCode(head) ? head : nil
    }

    static func subdivision(of j: CaseJurisdictionRef) -> String? {
        j.id.hasPrefix("iso3166-2:") ? String(j.id.dropFirst("iso3166-2:".count)).uppercased() : nil
    }

    /// The pack (id and version) a new or changed context should pin: the newest current pack whose scope matches the
    /// country, assignment and required jurisdiction — nil for the general workflow. Overlaps do not stop the pin (they stop
    /// its use until decided).
    public static func pin(for p: CaseContextProposal, at now: Date = Date(), library: ProcedurePackLibrary = .bundled) -> (packID: String, version: String)? {
        var q = p; q.packID = nil; q.packVersion = nil
        switch candidate(q, overlapDecision: .followPrimaryPack, at: now, library: library) {
        case .pack(let pack, _, _): return (pack.packID, pack.version)
        case .general: return nil
        }
    }

    /// The proposal with the pin applied (the pack and version, or none).
    public static func pinned(_ p: CaseContextProposal, at now: Date = Date(), library: ProcedurePackLibrary = .bundled) -> CaseContextProposal {
        var q = p
        let pin = pin(for: p, at: now, library: library)
        q.packID = pin?.packID; q.packVersion = pin?.version
        return q
    }

    /// Resolve a case's context to its procedure. A pinned version is used as pinned (an older version stays the case's);
    /// nothing is borrowed from another country; whatever does not fit gives the general workflow with its reason.
    public static func resolve(_ p: CaseContextProposal, overlapDecision: ProcedureOverlapChoice?, at now: Date = Date(),
                               library: ProcedurePackLibrary = .bundled) -> ProcedureResolution {
        let r = candidate(p, overlapDecision: overlapDecision, at: now, library: library)
        // A case follows only the pack it pinned: an unpinned context that a pack would fit stays general until a recorded change.
        if p.packID == nil, let pack = r.pack { return .general(.packAvailable(packID: pack.packID, version: pack.version)) }
        if p.packID == nil, case .general(.overlapUndecided(let id, _)) = r,
           let pack = library.candidates(country: p.country, assignmentID: p.assignmentID).first(where: { $0.packID == id }) {
            return .general(.packAvailable(packID: pack.packID, version: pack.version))
        }
        return r
    }

    /// The pack a context would follow (pinned, or the newest current candidate when nothing is pinned).
    static func candidate(_ p: CaseContextProposal, overlapDecision: ProcedureOverlapChoice?, at now: Date = Date(),
                          library: ProcedurePackLibrary = .bundled) -> ProcedureResolution {
        guard p.country != CaseCountry.unspecified else { return .general(.countryNotStated) }
        guard let assignment = p.assignmentID else { return .general(.assignmentNotStated) }
        let pack: ProcedurePack
        if let id = p.packID, let v = p.packVersion {
            guard let pinned = library.pack(id, version: v) else { return .general(.pinnedMissing(packID: id, version: v)) }
            pack = pinned
        } else {
            guard p.country != CaseCountry.international else { return .general(.international) }
            guard let newest = library.candidates(country: p.country, assignmentID: assignment).first(where: { $0.outdated(at: now) == nil })
                    ?? library.candidates(country: p.country, assignmentID: assignment).first else {
                return .general(.noPack(country: p.country, assignmentID: assignment))
            }
            pack = newest
        }
        // The pack's own scope, checked again (a pinned pack never follows the case into another country or assignment).
        guard pack.scope.countries.contains(p.country), pack.scope.assignments.contains(assignment),
              let spec = pack.spec(assignment) else {
            return .general(.noPack(country: p.country, assignmentID: assignment))
        }
        if let o = pack.outdated(at: now) { return .general(.outdated(packID: pack.packID, version: pack.version, o)) }
        let primary = p.jurisdictions.filter { !$0.secondary }
        if !pack.scope.subdivisions.isEmpty {
            let given = primary.compactMap(subdivision(of:))
            guard let sub = given.first else {
                return .general(.jurisdictionNeeded(packID: pack.packID, kind: pack.scope.requires ?? "subdivision", offered: pack.scope.offered))
            }
            guard pack.scope.subdivisions.contains(sub) else { return .general(.outOfScope(packID: pack.packID, given: sub)) }
        }
        // Cross-border: every secondary obligation is an overlap the pack does not cover — a person decides.
        let overlaps: [ProcedureOverlap] = p.jurisdictions.filter(\.secondary).map { j in
            let c = country(of: j)
            let other = c.flatMap { library.candidates(country: $0, assignmentID: assignment).first.map { "\($0.packID) \($0.version)" } }
            return ProcedureOverlap(jurisdiction: j.display, country: c, otherPack: other)
        }
        if !overlaps.isEmpty {
            switch overlapDecision {
            case nil: return .general(.overlapUndecided(packID: pack.packID, overlaps))
            case .generalWorkflow?: return .general(.overlapDecidedGeneral(packID: pack.packID))
            case .followPrimaryPack?: break
            }
        }
        return .pack(pack, spec, overlaps: overlaps)
    }
}

// MARK: - The one statement

/// What the case's context line, the live gate, the SOP handbook, the case report and the certificate say about the case's
/// procedure — the same words everywhere (Deep Engineering §4: "audit consistency").
public nonisolated enum CaseProcedureStatement {

    /// The general workflow's line for a country and assignment.
    public static func general(country: String, assignmentID: String?) -> String {
        CaseContextText.text("procedure.general.line", "General workflow — no country-specific procedure for %1$@ / %2$@.")
            .replacingOccurrences(of: "%1$@", with: CaseCountry.label(country))
            .replacingOccurrences(of: "%2$@", with: CaseAssignmentCatalog.label(assignmentID))
    }

    /// Why the general workflow applies, in one sentence (nil when nothing more needs saying).
    public static func reason(_ r: ProcedureGeneralReason) -> String? {
        switch r {
        case .countryNotStated:
            return CaseContextText.text("procedure.reason.country", "Choose the case's country: no procedure is applied until it is stated.")
        case .assignmentNotStated:
            return CaseContextText.text("procedure.reason.assignment", "Choose the case's assignment to see whether a country procedure exists.")
        case .noPack:
            return CaseContextText.text("procedure.reason.noPack", "No procedure pack exists for this combination. The general steps, forms and outputs are used; no other country's rules or deadlines are applied.")
        case .international:
            return CaseContextText.text("procedure.reason.international", "An international case follows no single country's procedure.")
        case .jurisdictionNeeded(let id, let kind, let offered):
            return CaseContextText.text("procedure.reason.jurisdiction", "The procedure %1$@ applies only once you choose the %2$@ (%3$@).")
                .replacingOccurrences(of: "%1$@", with: packName(id))
                .replacingOccurrences(of: "%2$@", with: CaseJurisdictionRef.kindLabel(kind).lowercased())
                .replacingOccurrences(of: "%3$@", with: offered.joined(separator: ", "))
        case .outOfScope(let id, let given):
            return CaseContextText.text("procedure.reason.outOfScope", "%1$@ does not cover %2$@, so its rules are not applied there.")
                .replacingOccurrences(of: "%1$@", with: packName(id)).replacingOccurrences(of: "%2$@", with: given)
        case .outdated(let id, let version, let o):
            let when: String
            switch o {
            case .notYetEffective(let d): when = CaseContextText.text("procedure.reason.notYet", "it takes effect on %@").replacingOccurrences(of: "%@", with: day(d))
            case .expired(let d): when = CaseContextText.text("procedure.reason.expired", "it stopped applying on %@").replacingOccurrences(of: "%@", with: day(d))
            case .reviewOverdue(let d): when = CaseContextText.text("procedure.reason.review", "its review was due on %@ and has not been done").replacingOccurrences(of: "%@", with: day(d))
            }
            return CaseContextText.text("procedure.reason.outdated", "The procedure %1$@ (edition %2$@) is not used: %3$@. The general workflow is used instead, without its forms, rules or calculated dates.")
                .replacingOccurrences(of: "%1$@", with: packName(id)).replacingOccurrences(of: "%2$@", with: version).replacingOccurrences(of: "%3$@", with: when)
        case .pinnedMissing(let id, let version):
            return CaseContextText.text("procedure.reason.pinnedMissing", "This case was recorded under %1$@ edition %2$@, which this version of the app does not carry. The edition stays recorded; the general workflow is used until it is available.")
                .replacingOccurrences(of: "%1$@", with: id).replacingOccurrences(of: "%2$@", with: version)
        case .overlapUndecided(let id, let o):
            return CaseContextText.text("procedure.reason.overlap", "This case also has obligations in %1$@, which %2$@ does not cover. Decide how to proceed; until then the general workflow is used.")
                .replacingOccurrences(of: "%1$@", with: o.map(\.jurisdiction).joined(separator: ", ")).replacingOccurrences(of: "%2$@", with: packName(id))
        case .overlapDecidedGeneral:
            return CaseContextText.text("procedure.reason.overlapGeneral", "For the obligations in several places, the general workflow was chosen.")
        case .packAvailable(let id, let version):
            return CaseContextText.text("procedure.reason.available", "%1$@ (edition %2$@) exists for this combination, but this case was recorded without it. To use it, change the case's context: the change is previewed first.")
                .replacingOccurrences(of: "%1$@", with: packName(id)).replacingOccurrences(of: "%2$@", with: version)
        }
    }

    static func packName(_ id: String) -> String {
        ProcedurePackLibrary.bundled.versions(id).first?.name.text ?? id
    }

    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = L10n.locale; f.timeZone = TimeZone(identifier: "UTC"); f.dateStyle = .medium
        return f.string(from: d)
    }

    /// The pack's own line: name, edition, status, scope, sources and how it differs from the general workflow.
    public static func pack(_ p: ProcedurePack, assignmentID: String?, overlaps: [ProcedureOverlap] = []) -> String {
        var scope = p.scope.countries.map { CaseCountry.label($0) }.joined(separator: ", ")
        if !p.scope.subdivisions.isEmpty { scope += " (" + p.scope.subdivisions.joined(separator: ", ") + ")" }
        var out = CaseContextText.text("procedure.pack.line", "%1$@, edition %2$@ — %3$@. Covers %4$@, %5$@.")
            .replacingOccurrences(of: "%1$@", with: p.name.text).replacingOccurrences(of: "%2$@", with: p.version)
            .replacingOccurrences(of: "%3$@", with: p.status.label).replacingOccurrences(of: "%4$@", with: scope)
            .replacingOccurrences(of: "%5$@", with: CaseAssignmentCatalog.label(assignmentID))
        if !p.deviations.isEmpty {
            out += " " + CaseContextText.text("procedure.pack.deviations", "Differs from the general workflow: %@.")
                .replacingOccurrences(of: "%@", with: p.deviations.map(\.text).joined(separator: "; "))
        }
        if !overlaps.isEmpty {
            out += " " + CaseContextText.text("procedure.pack.overlaps", "Not covered, handled by hand: %@.")
                .replacingOccurrences(of: "%@", with: overlaps.map(\.jurisdiction).joined(separator: ", "))
        }
        out += " " + CaseContextText.text("procedure.pack.sources", "Sources: %@.")
            .replacingOccurrences(of: "%@", with: p.sources.map(\.title).joined(separator: "; "))
        return out
    }

    /// The statement for a case's context and resolution.
    public static func line(_ p: CaseContextProposal, _ r: ProcedureResolution) -> String {
        switch r {
        case .pack(let pk, _, let overlaps): return Self.pack(pk, assignmentID: p.assignmentID, overlaps: overlaps)
        case .general(let why):
            let base = general(country: p.country, assignmentID: p.assignmentID)
            return reason(why).map { base + " " + $0 } ?? base
        }
    }

    /// The same statement in English (documents keep English until CS5 freezes an export language).
    public static func englishLine(_ p: CaseContextProposal, _ r: ProcedureResolution) -> String {
        L10n.withLanguage(.en) { line(p, r) }
    }
}

// MARK: - Coverage (the published list)

/// CS4 (Language and Country §3, §5.7) — the published country-workflow coverage, by country × jurisdiction × profession ×
/// assignment with its status (general / pilot / validated). Generated from the bundled packs and the assignment catalogue;
/// separate from the interface-language list. `ProcedurePackTests.coverageDocMatches` keeps the file in step.
public nonisolated enum ProcedureCoverage {

    public struct Row: Sendable, Equatable {
        public let country: String
        public let jurisdiction: String
        public let personaID: String
        public let assignmentID: String
        public let status: String
        public let pack: String
    }

    /// The rows a pack declares (one per country, covered subdivision and assignment), plus the explicitly general rows for
    /// the subdivisions a pack asks about but does not cover.
    public static func rows(_ library: ProcedurePackLibrary = .bundled) -> [Row] {
        var out: [Row] = []
        for p in library.packs.sorted(by: { ($0.packID, $0.version) < ($1.packID, $1.version) }) {
            for c in p.scope.countries {
                let subs = p.scope.subdivisions.isEmpty ? ["(whole country)"] : p.scope.subdivisions
                for a in p.scope.assignments {
                    let persona = CaseAssignmentCatalog.type(a)?.personaID ?? "?"
                    for s in subs { out.append(Row(country: c, jurisdiction: s, personaID: persona, assignmentID: a, status: p.status.rawValue, pack: "\(p.packID) \(p.version)")) }
                    for s in p.scope.offered where !p.scope.subdivisions.contains(s) {
                        out.append(Row(country: c, jurisdiction: s, personaID: persona, assignmentID: a, status: "general", pack: "— (not covered by \(p.packID))"))
                    }
                }
            }
        }
        return out
    }

    public static func markdown(_ library: ProcedurePackLibrary = .bundled) -> String {
        L10n.withLanguage(.en) {
            var o = "# Country workflow coverage\n\n"
            o += "Generated from the procedure packs bundled with the app (`Kalsmritikosh/Investigate/CaseFile/ProcedurePacksBundled.swift`) by "
                + "`ProcedurePackTests.coverageDocMatches`. Do not edit by hand.\n\n"
            o += "This list is separate from the interface-language list (`docs/localization/COVERAGE.md`, `LANGUAGE_SUPPORT.md`): a case's "
                + "interface language never changes its procedure.\n\n"
            o += "Status words: **general** — the general workflow (no country-specific steps, forms, rules or deadlines); **pilot** — a pack built "
                + "from public sources, not yet reviewed by a practitioner; **validated** — reviewed by a practitioner familiar with the "
                + "jurisdiction and assignment. No combination is validated yet.\n\n"
            o += "## Combinations with a procedure pack\n\n| Country | Jurisdiction | Profession | Assignment | Status | Pack and edition |\n|---|---|---|---|---|---|\n"
            for r in rows(library) {
                o += "| \(r.country) \(CaseCountry.label(r.country)) | \(r.jurisdiction) | \(r.personaID) | `\(r.assignmentID)` \(CaseAssignmentCatalog.label(r.assignmentID)) | \(r.status) | \(r.pack) |\n"
            }
            o += "\n## Everything else: general\n\nEvery other country (the full ISO 3166-1 list, \(CaseCountry.allCodes(locale: Locale(identifier: "en")).count) "
                + "countries and territories), \"International or several countries\", and every jurisdiction below is **general** for each "
                + "profession and assignment listed here. A case shows \"General workflow — no country-specific procedure for <country> / "
                + "<assignment>\" on its context line and at creation.\n\n| Profession | Assignment | Countries with a pack | All other countries |\n|---|---|---|---|\n"
            for a in CaseAssignmentCatalog.all {
                let packs = library.packs.filter { $0.scope.assignments.contains(a.id) }
                let where_ = packs.isEmpty ? "—" : packs.map { p in
                    p.scope.countries.joined(separator: ", ") + (p.scope.subdivisions.isEmpty ? "" : " (" + p.scope.subdivisions.joined(separator: ", ") + ")")
                        + " — \(p.status.rawValue)"
                }.joined(separator: "; ")
                o += "| \(a.personaID) | `\(a.id)` \(a.english) | \(where_) | general |\n"
            }
            o += "\n## Packs\n\n"
            for p in library.packs.sorted(by: { ($0.packID, $0.version) < ($1.packID, $1.version) }) {
                o += "### \(p.name.english) — `\(p.packID)` edition \(p.version)\n\n"
                o += "- Status: \(p.status.rawValue) (\(p.status.label))\n"
                o += "- Effective from \(CaseProcedureStatement.day(p.effectiveFrom)); review due \(CaseProcedureStatement.day(p.reviewDue)); maintainer: \(p.maintainer)\n"
                o += "- Rules: " + ProcedureRuleClass.allCases.map { c in "\(p.rules.filter { $0.ruleClass == c }.count) \(c.label.lowercased())" }.joined(separator: ", ") + "\n"
                o += "- Sources:\n" + p.sources.map { "  - \($0.title)" + ($0.url.map { " — <\($0)>" } ?? "") }.joined(separator: "\n") + "\n\n"
            }
            return o
        }
    }
}
