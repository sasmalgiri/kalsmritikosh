//
//  CaseProfessionalContext.swift
//  Kalsmritikosh
//
//  CS2 (owner instructions 2026-12-10, Deep Engineering §2; Language and Country §2–§3; Professional Workspace "Persist
//  professional context"): the professional context of a case — who it is worked as (the profession), the assignment, the
//  primary country, the jurisdictions (with secondary obligations marked), the procedure pack and its version (none = the
//  general workflow) and the terminology — lives in the ledger, per case, as append-only numbered revisions
//  (`case_context_revisions`, v234). The current context is the newest revision.
//
//  Who owns what:
//    • the person (preferences): display language and the default working country — used only to PRE-FILL new work;
//    • the case (this file): profession, assignment, country, jurisdictions, pack and version;
//    • a particular export (CS5): its language, paper and template version (`CaseExportContextHook`).
//
//  Every value is stored as a stable id. An id this build does not know (a later assignment, a pack, a jurisdiction kind,
//  an extra field in a jurisdiction) is kept exactly as stored and written back unchanged — never dropped or rewritten.
//  Jurisdiction is never inferred from an IP address, GPS, language, currency or nationality; the device's region setting
//  is only ever a SUGGESTION for the person's default working country, which the person confirms.
//

import Foundation
import Observation
import os

// MARK: - Display text (translation keys with English defaults)

/// The case-context string table (`Localization/CaseContext.xcstrings`, CS3). A key without a translation falls back to
/// its English default, as the Work Center's `WorkCenterJobs` table does.
public nonisolated enum CaseContextText {
    public static let table = "CaseContext"
    public static func text(_ key: String, _ english: String) -> String {
        L10n.table(table, key, english)
    }
}

// MARK: - Country

/// The stored value of a case's primary country: an ISO 3166-1 alpha-2 code, or one of two explicit words.
public nonisolated enum CaseCountry {
    /// A file that spans several countries: its primary context plus separately identified secondary obligations.
    public static let international = "international"
    /// Not stated (a legacy file, or a person who has not said).
    public static let unspecified = "unspecified"

    /// The stored form: a two-letter code upper-cased, the two words lower-cased, anything else kept exactly as given.
    public static func normalized(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return unspecified }
        if t.lowercased() == international || t.lowercased() == unspecified { return t.lowercased() }
        if t.count == 2, t.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) && $0.isASCII }) { return t.uppercased() }
        return t
    }

    public static func isISOCode(_ v: String) -> Bool {
        v.count == 2 && v.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.uppercaseLetters.contains($0) }
    }

    /// The country's name in the interface language ("India", "Royaume-Uni"…); an unknown stored value is shown as stored.
    public static func label(_ v: String, locale: Locale = L10n.locale) -> String {
        switch v {
        case international: return CaseContextText.text("context.country.international", "International or several countries")
        case unspecified: return CaseContextText.text("context.country.unspecified", "Country not stated")
        default: return locale.localizedString(forRegionCode: v) ?? v
        }
    }

    /// The full selector: every ISO 3166-1 country or territory (two-letter codes), by name. Works offline.
    public static func allCodes(locale: Locale = L10n.locale) -> [String] {
        Locale.Region.isoRegions.map(\.identifier).filter(isISOCode)
            .sorted { label($0, locale: locale).localizedStandardCompare(label($1, locale: locale)) == .orderedAscending }
    }
}

// MARK: - Jurisdictions

/// One applicable jurisdiction of a case, by stable id: a subdivision (an ISO 3166-2 code), a court or forum, a regulator,
/// an institution or an office protocol. A secondary obligation is marked as such. Fields this build does not know are
/// kept (`extra`) and written back unchanged.
public nonisolated struct CaseJurisdictionRef: Sendable, Equatable, Hashable, Codable {
    public static let kinds = ["subdivision", "forum", "regulator", "institution", "office"]

    /// "iso3166-2:IN-MH", "text:High Court of Delhi", or an id a procedure pack supplies (CS4).
    public var id: String
    /// subdivision / forum / regulator / institution / office — or a kind this build does not know (kept).
    public var kind: String
    /// A secondary obligation of an international or multi-jurisdiction file (the primary context is the case's country).
    public var secondary: Bool
    /// The words the person typed or a pack gave (display only; never used for routing).
    public var label: String?
    /// Fields this build does not know, kept exactly.
    public var extra: [String: String] = [:]

    public init(id: String, kind: String, secondary: Bool = false, label: String? = nil, extra: [String: String] = [:]) {
        self.id = id; self.kind = kind; self.secondary = secondary; self.label = label; self.extra = extra
    }

    /// A jurisdiction typed by the person (CS2's simple optional field; CS4 makes it pack-driven): an ISO 3166-2 code
    /// ("IN-MH", "GB-ENG") becomes its code id; anything else is kept as typed text with a "text:" id.
    public static func typed(_ text: String, kind: String, secondary: Bool = false) -> CaseJurisdictionRef? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.range(of: #"^[A-Za-z]{2}-[A-Za-z0-9]{1,3}$"#, options: .regularExpression) != nil {
            return CaseJurisdictionRef(id: "iso3166-2:" + t.uppercased(), kind: kind, secondary: secondary, label: t.uppercased())
        }
        return CaseJurisdictionRef(id: "text:" + t, kind: kind, secondary: secondary, label: t)
    }

    public var display: String {
        if let label, !label.isEmpty { return label }
        if id.hasPrefix("iso3166-2:") { return String(id.dropFirst("iso3166-2:".count)) }
        if id.hasPrefix("text:") { return String(id.dropFirst("text:".count)) }
        return id
    }

    public static func kindLabel(_ kind: String) -> String {
        switch kind {
        case "subdivision": return CaseContextText.text("context.jurisdiction.subdivision", "State, province or territory")
        case "forum": return CaseContextText.text("context.jurisdiction.forum", "Court or forum")
        case "regulator": return CaseContextText.text("context.jurisdiction.regulator", "Regulator")
        case "institution": return CaseContextText.text("context.jurisdiction.institution", "Institution")
        case "office": return CaseContextText.text("context.jurisdiction.office", "Office protocol")
        default: return kind
        }
    }

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ s: String) { stringValue = s }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    static let known: Set<String> = ["id", "kind", "secondary", "label"]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: Key("id"))
        kind = (try? c.decode(String.self, forKey: Key("kind"))) ?? "other"
        secondary = (try? c.decode(Bool.self, forKey: Key("secondary"))) ?? false
        label = try? c.decode(String.self, forKey: Key("label"))
        var rest: [String: String] = [:]
        for k in c.allKeys where !Self.known.contains(k.stringValue) {
            if let s = try? c.decode(String.self, forKey: k) { rest[k.stringValue] = s }
            else if let n = try? c.decode(Double.self, forKey: k) { rest[k.stringValue] = "\(n)" }
            else if let b = try? c.decode(Bool.self, forKey: k) { rest[k.stringValue] = b ? "true" : "false" }
        }
        extra = rest
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: Key("id"))
        try c.encode(kind, forKey: Key("kind"))
        try c.encode(secondary, forKey: Key("secondary"))
        if let label { try c.encode(label, forKey: Key("label")) }
        for (k, v) in extra where !Self.known.contains(k) { try c.encode(v, forKey: Key(k)) }
    }

    /// The stored JSON (keys sorted, so the same jurisdictions always store the same bytes).
    static func encodeList(_ list: [CaseJurisdictionRef]) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        guard let data = try? enc.encode(list) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The stored list. A value that cannot be read at all is kept as one entry holding the raw text, never dropped.
    static func decodeList(_ json: String?) -> [CaseJurisdictionRef] {
        guard let json, !json.isEmpty, json != "[]" else { return [] }
        if let list = try? JSONDecoder().decode([CaseJurisdictionRef].self, from: Data(json.utf8)) { return list }
        KalsmritikoshLog.storage.error("Case context: a stored jurisdiction list could not be read; kept as stored")
        return [CaseJurisdictionRef(id: "unreadable", kind: "other", label: nil, extra: ["raw": json])]
    }
}

// MARK: - Assignment types

/// One assignment type of a profession, with a stable id and its English label behind a translation key. Derived from
/// the owner's Professional Workspace Specification ("Nine working environments") and the Deep Engineering brief.
public nonisolated struct CaseAssignmentType: Sendable, Equatable, Identifiable {
    public let id: String
    /// The profession (`WorkPersona.rawValue`).
    public let personaID: String
    public let english: String
    /// The jurisdiction the assignment needs asked at creation (nil: none — the general question is not asked).
    public let asksFor: String?
    public var labelKey: String { "context.assignment.\(id)" }
    public var label: String { CaseContextText.text(labelKey, english) }
}

public nonisolated enum CaseAssignmentCatalog {
    static func a(_ persona: WorkPersona, _ key: String, _ english: String, asks: String? = nil) -> CaseAssignmentType {
        CaseAssignmentType(id: "\(persona.rawValue).\(key)", personaID: persona.rawValue, english: english, asksFor: asks)
    }

    /// Every assignment type, per profession, in the order offered (the first is the profession's default).
    public static let all: [CaseAssignmentType] = [
        // Investigator — internal investigation by default; policing language only after an explicit policing choice.
        a(.investigator, "internal", "Internal investigation"),
        a(.investigator, "incident", "Internal incident with remediation"),
        a(.investigator, "policing", "Policing investigation", asks: "forum"),
        // Lawyer / litigation support — litigation, contract review or advice; jurisdiction and forum before procedure terms.
        a(.lawyer, "litigation", "Litigation", asks: "forum"),
        a(.lawyer, "documentReview", "Document review"),
        a(.lawyer, "contractReview", "Contract review"),
        a(.lawyer, "advisory", "Advice"),
        // HR / Compliance — complaint investigation, then hearing and appeal with their own owners; a separate conditional
        // route for specialist compliance and endorsement review.
        a(.compliance, "complaintInvestigation", "Complaint or grievance investigation"),
        a(.compliance, "disciplinary", "Disciplinary investigation"),
        a(.compliance, "policyBreach", "Policy breach"),
        a(.compliance, "hearing", "Hearing"),
        a(.compliance, "appeal", "Appeal"),
        a(.compliance, "complianceReview", "Specialist compliance review", asks: "regulator"),
        a(.compliance, "endorsementReview", "Endorsement and disclosure review", asks: "regulator"),
        // Forensic accountant.
        a(.forensicAccountant, "investigativeAccounting", "Investigative accounting"),
        a(.forensicAccountant, "damagesAnalysis", "Damages analysis"),
        a(.forensicAccountant, "expertEngagement", "Expert engagement", asks: "forum"),
        // Insurance SIU — the claims handler owns the claim; formal examination terms depend on jurisdiction and policy.
        a(.siu, "referralTriage", "Referral triage"),
        a(.siu, "investigation", "SIU investigation"),
        a(.siu, "formalExamination", "Formal examination", asks: "subdivision"),
        // Journalist.
        a(.journalist, "investigativeReporting", "Investigative reporting"),
        a(.journalist, "factChecking", "Fact-checking"),
        a(.journalist, "dataReporting", "Data reporting"),
        // Researcher / historian — historical scholarship and a formal inquiry have different authorities and outputs.
        a(.researcher, "archival", "Archival or historical research"),
        a(.researcher, "reproducibility", "Reproducibility study"),
        a(.researcher, "researchIntegrity", "Research integrity proceeding", asks: "institution"),
        // Genealogist — a question of identity, relationship or event.
        a(.genealogist, "identity", "Identity question"),
        a(.genealogist, "relationship", "Relationship question"),
        a(.genealogist, "event", "Event question"),
        // Individual / family — outcomes.
        a(.individual, "dispute", "My own dispute"),
        a(.individual, "refund", "Get a refund"),
        a(.individual, "application", "Track an application"),
        a(.individual, "propertyPapers", "Organise property papers"),
        a(.individual, "emergencyBinder", "Prepare an emergency binder"),
        // Writer / content creator (an optional module).
        a(.contentCreator, "researchPiece", "Research for a piece"),
        a(.contentCreator, "factCheck", "Fact-check a piece"),
    ]

    public static func types(forPersona personaID: String?) -> [CaseAssignmentType] {
        guard let personaID else { return [] }
        return all.filter { $0.personaID == personaID }
    }

    public static func type(_ id: String?) -> CaseAssignmentType? { id.flatMap { i in all.first { $0.id == i } } }

    public static func defaultID(forPersona personaID: String?) -> String? { types(forPersona: personaID).first?.id }

    /// The label of a stored assignment; an id this build does not know is shown as stored (it is kept, never dropped).
    public static func label(_ id: String?) -> String {
        guard let id else { return CaseContextText.text("context.assignment.none", "Assignment not stated") }
        return type(id)?.label ?? id
    }
}

// MARK: - Revisions, proposals, resolution

/// Where a context revision came from.
public nonisolated enum CaseContextOrigin: String, Sendable, CaseIterable {
    /// Written with the case, in the same transaction as its header and opening event.
    case created
    /// An explicit, previewed change with a reason.
    case changed
    /// The one confirmation of a case recorded before contexts were kept.
    case legacyConfirmed
    /// Taken from the team folder the case is linked to (a recorded decision of the person, never automatic).
    case team
    /// Recorded for a case brought in from elsewhere.
    case imported
}

/// One recorded revision of a case's professional context.
public nonisolated struct CaseProfessionalContext: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let caseID: UUID
    public let revision: Int
    /// The stored origin (an origin this build does not know is kept as stored).
    public let origin: String
    public let personaID: String?
    public let assignmentID: String?
    public let country: String
    public let jurisdictions: [CaseJurisdictionRef]
    public let packID: String?
    public let packVersion: String?
    public let terminologyID: String?
    /// What suggested it ("from your earlier choice for this case"); nil when the person chose it outright.
    public let provenance: String?
    /// The reason; nil once a person erasure cleared it (its digest stays sealed).
    public let reason: String?
    public let actor: String
    public let recordedAt: Date

    /// The profession, when this build knows the stored id.
    public var persona: WorkPersona? { personaID.flatMap(WorkPersona.init(rawValue:)) }
    /// No procedure pack: the general workflow.
    public var isGeneralWorkflow: Bool { packID == nil }
    public var primaryJurisdictions: [CaseJurisdictionRef] { jurisdictions.filter { !$0.secondary } }
    public var secondaryObligations: [CaseJurisdictionRef] { jurisdictions.filter(\.secondary) }

    /// The same context as a proposal — the starting point of a change, so every stored id (known or not) is carried over.
    public var proposal: CaseContextProposal {
        CaseContextProposal(personaID: personaID, assignmentID: assignmentID, country: country, jurisdictions: jurisdictions,
                            packID: packID, packVersion: packVersion, terminologyID: terminologyID, provenance: nil)
    }

    /// "Lawyer or litigation support · Litigation · India, Delhi · General workflow"
    public var summary: String { proposal.summary }
}

/// A context to record: at creation, as a change, or as a legacy confirmation.
public nonisolated struct CaseContextProposal: Sendable, Equatable {
    public var personaID: String?
    public var assignmentID: String?
    public var country: String
    public var jurisdictions: [CaseJurisdictionRef]
    public var packID: String?
    public var packVersion: String?
    public var terminologyID: String?
    public var provenance: String?

    public init(personaID: String?, assignmentID: String?, country: String, jurisdictions: [CaseJurisdictionRef] = [],
                packID: String? = nil, packVersion: String? = nil, terminologyID: String? = nil, provenance: String? = nil) {
        self.personaID = personaID; self.assignmentID = assignmentID; self.country = CaseCountry.normalized(country)
        self.jurisdictions = jurisdictions; self.packID = packID; self.packVersion = packVersion
        self.terminologyID = terminologyID; self.provenance = provenance
    }

    /// The fields that make a context (provenance is about where it came from, not what it is).
    public func sameContext(as other: CaseContextProposal) -> Bool {
        personaID == other.personaID && assignmentID == other.assignmentID && country == other.country
            && jurisdictions == other.jurisdictions && packID == other.packID && packVersion == other.packVersion && terminologyID == other.terminologyID
    }

    public var persona: WorkPersona? { personaID.flatMap(WorkPersona.init(rawValue:)) }

    public var packText: String {
        guard let packID else { return CaseContextText.text("context.pack.general", "General workflow") }
        // CS4: the pack's name and edition when this build carries it; an id it does not know is shown as stored.
        if let v = packVersion, let pack = ProcedurePackLibrary.bundled.pack(packID, version: v) {
            return "\(pack.name.text) \(v) · \(pack.status == .pilot ? CaseContextText.text("context.pack.pilot", "Pilot") : pack.status.label)"
        }
        return packVersion.map { "\(packID) \($0)" } ?? packID
    }

    public var summary: String {
        var place = CaseCountry.label(country)
        let primary = jurisdictions.filter { !$0.secondary }.map(\.display)
        if !primary.isEmpty { place += ", " + primary.joined(separator: ", ") }
        let secondary = jurisdictions.filter(\.secondary).map(\.display)
        if !secondary.isEmpty { place += " " + CaseContextText.text("context.secondary.also", "(also: %@)").replacingOccurrences(of: "%@", with: secondary.joined(separator: ", ")) }
        let who = persona?.title ?? personaID ?? CaseContextText.text("context.persona.none", "Profession not stated")
        return [who, CaseAssignmentCatalog.label(assignmentID), place, packText].joined(separator: " · ")
    }

    /// The proposal for new work, pre-filled from the person's preferences and recent work only: their profession, their
    /// last assignment of that profession (else its first), their CONFIRMED default working country (else "not stated" —
    /// never the device's region unconfirmed), no jurisdiction and the general workflow.
    public static func forNewWork(persona: WorkPersona?, _ d: UserDefaults = AppDefaults.store) -> CaseContextProposal {
        let p = persona ?? WorkProfile.persona(d)
        let recent = p.flatMap { d.string(forKey: CaseContextPreferences.lastAssignmentKey($0.rawValue)) }
            .flatMap { id in CaseAssignmentCatalog.type(id) != nil ? id : nil }
        // CS4: with the pack that applies to it pinned (none: the general workflow).
        return ProcedureLoader.pinned(CaseContextProposal(personaID: p?.rawValue, assignmentID: recent ?? CaseAssignmentCatalog.defaultID(forPersona: p?.rawValue),
                                                          country: WorkingCountry.confirmed(d) ?? CaseCountry.unspecified))
    }
}

/// What may suggest the profession of a case recorded before contexts were kept — with where it came from.
public nonisolated struct CaseContextSuggestion: Sendable, Equatable {
    public let personaID: String
    public let provenance: String
    public var persona: WorkPersona? { WorkPersona(rawValue: personaID) }

    public static var fromEarlierChoice: String { CaseContextText.text("context.provenance.earlierChoice", "from your earlier choice for this case") }
    public static var fromJobsRun: String { CaseContextText.text("context.provenance.jobs", "from the professional jobs already done in this case") }
}

/// A case's context as the app resolves it, by case id, from the ledger.
public nonisolated enum CaseContextResolution: Sendable, Equatable {
    /// The newest recorded revision.
    case recorded(CaseProfessionalContext)
    /// A case recorded before contexts were kept and not yet confirmed: neutral, with a suggestion when one reliable
    /// case-specific record exists (contradictory or missing inputs give none). Never the device's country.
    case legacy(suggestion: CaseContextSuggestion?, contradictory: Bool)

    public var context: CaseProfessionalContext? { if case .recorded(let c) = self { return c } else { return nil } }
    /// 0 for a case with no recorded revision.
    public var revision: Int { context?.revision ?? 0 }
    public var isLegacy: Bool { context == nil }

    /// The profession the case's words follow: its recorded one; for a legacy case the documented suggestion (existing
    /// behaviour kept), else none (neutral words).
    public var persona: WorkPersona? {
        switch self {
        case .recorded(let c): return c.persona
        case .legacy(let s, _): return s?.persona
        }
    }

    public var summary: String {
        switch self {
        case .recorded(let c): return c.summary
        case .legacy(let s, _):
            let base = CaseContextText.text("context.legacy.summary", "Professional context not confirmed yet · General workflow")
            guard let s, let p = s.persona else { return base }
            // CS3c: one complete phrase (profession, where the suggestion comes from, then the neutral summary).
            let format = CaseContextText.text("context.legacy.summarySuggested",
                                              "%1$@ (%2$@) · Professional context not confirmed yet · General workflow")
            return String(format: format, p.title, s.provenance)
        }
    }
}

public nonisolated enum CaseContextError: Error, LocalizedError, Equatable {
    /// Another change was recorded first: `current` is the context now in force (re-read it, then decide again).
    case conflict(expected: Int, current: CaseProfessionalContext?)
    case caseNotFound
    case blankReason
    case blankActor
    /// The proposal is the context already in force.
    case unchanged

    public var errorDescription: String? {
        switch self {
        case .conflict(_, let current):
            // CS3c: complete sentences, each from the table; the current context's own words are filled in, never glued.
            let first = CaseContextText.text("context.error.conflict", "Someone else changed this case's professional context first, so your change was not recorded.")
            let next = CaseContextText.text("context.error.conflict.next", "Look at it again, then make your change if it is still needed.")
            guard let c = current else { return first + " " + next }
            let nowFormat = CaseContextText.text("context.error.conflict.now", "It is now: %1$@ (change %2$lld, by %3$@).")
            let now = String(format: nowFormat, c.summary, Int64(c.revision), c.actor)
            return first + " " + now + " " + next
        case .caseNotFound: return CaseContextText.text("context.error.case", "That case is not in this library.")
        case .blankReason: return CaseContextText.text("context.error.reason", "Say why the context changes.")
        case .blankActor: return CaseContextText.text("context.error.actor", "A change needs the name of the person making it.")
        case .unchanged: return CaseContextText.text("context.error.unchanged", "That is the context the case already has.")
        }
    }
}

/// CS5 hook: a particular export owns its language, paper and template version. Recorded with the output when CS5 freezes
/// outputs; CS2 only names the case context revision it was produced under.
public nonisolated struct CaseExportContextHook: Sendable, Equatable {
    public var caseContextRevision: Int
    public var language: String?
    public var paper: String?
    public var templateVersion: String?
}

// MARK: - The person's own preferences (pre-fill only)

public nonisolated enum CaseContextPreferences {
    /// The assignment last used for a profession (recent work — pre-fills the next new case of that profession).
    public static func lastAssignmentKey(_ personaID: String) -> String { "kalsmritikosh.context.lastAssignment.\(personaID)" }
    public static func rememberRecent(_ p: CaseContextProposal, _ d: UserDefaults = AppDefaults.store) {
        if let persona = p.personaID, let a = p.assignmentID { d.set(a, forKey: lastAssignmentKey(persona)) }
    }
}

/// The person's default working country (user level, offline): suggested from this Mac's region setting, confirmed by the
/// person, editable. Applies to FUTURE files only; never assigned to an existing file.
public nonisolated enum WorkingCountry {
    public static let key = "kalsmritikosh.profile.workingCountry"

    /// This Mac's region setting as a suggestion (not a decision; not language, currency, IP or location).
    public static func suggestion(_ locale: Locale = .current) -> String? {
        locale.region.map(\.identifier).flatMap { CaseCountry.isISOCode($0) ? $0 : nil }
    }

    /// The country the person confirmed (nil until they do).
    public static func confirmed(_ d: UserDefaults = AppDefaults.store) -> String? {
        d.string(forKey: key).map(CaseCountry.normalized)
    }

    public static func confirm(_ code: String, _ d: UserDefaults = AppDefaults.store) {
        d.set(CaseCountry.normalized(code), forKey: key)
    }
}

// MARK: - The resolved contexts the screens read

/// The contexts resolved from the ledger, by case id, for the screens that read synchronously (words, outputs, auto-fill).
/// Filled by CaseContextService (every case on the case list, a case when it opens, a deep link, after every write).
/// Observable, so a window redraws when its case's context arrives or changes. It is a cache of the ledger, never an
/// authority: an entry is only ever written from what the ledger returned.
public nonisolated final class CaseContextBook: Observable, @unchecked Sendable {
    public static let shared = CaseContextBook()

    private let entries = OSAllocatedUnfairLock<[UUID: CaseContextResolution]>(initialState: [:])
    private let registrar = ObservationRegistrar()
    private let marker = 0

    public init() {}

    public func resolution(for caseID: UUID) -> CaseContextResolution? {
        registrar.access(self, keyPath: \.marker)
        return entries.withLock { $0[caseID] }
    }

    func record(_ r: CaseContextResolution, for caseID: UUID) {
        let same = entries.withLock { $0[caseID] == r }
        guard !same else { return }
        registrar.withMutation(of: self, keyPath: \.marker) { entries.withLock { $0[caseID] = r } }
    }

    /// Forget every entry (a test that reopens a ledger with a fresh app state; the next read resolves from the ledger).
    public func forgetAll() {
        registrar.withMutation(of: self, keyPath: \.marker) { entries.withLock { $0.removeAll() } }
    }

    public func forget(_ caseID: UUID) {
        registrar.withMutation(of: self, keyPath: \.marker) { _ = entries.withLock { $0.removeValue(forKey: caseID) } }
    }
}
