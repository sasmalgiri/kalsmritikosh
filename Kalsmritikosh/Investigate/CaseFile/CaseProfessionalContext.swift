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
// The stored forms (normalized, isISOCode, international, unspecified) live in SyncCore/CaseDomain/CaseIdentity.swift.
nonisolated extension CaseCountry {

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
// CaseJurisdictionRef's stored form lives in SyncCore/CaseDomain/CaseIdentity.swift; its labels stay here.
nonisolated extension CaseJurisdictionRef {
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
}

// MARK: - Assignment types

/// One assignment type of a profession, with a stable id and its English label behind a translation key. Derived from
/// the owner's Professional Workspace Specification ("Nine working environments") and the Deep Engineering brief.
// The assignment types (ids, professions, English, what each asks for) live in SyncCore/CaseDomain/CaseIdentity.swift;
// their labels in the interface language stay here.
nonisolated extension CaseAssignmentType {
    public var label: String { CaseContextText.text(labelKey, english) }
}

nonisolated extension CaseAssignmentCatalog {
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
        var who = persona?.title ?? personaID ?? CaseContextText.text("context.persona.none", "Profession not stated")
        // Owner 2026-12-18: the profession in the country's own word ("Advocate or litigation support" in an Indian case).
        if persona == .lawyer { who = CaseTermText.label(.lawyer, generic: who, country: country) }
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

// MARK: - The case's display conventions (owner 2026-12-18)

/// The Mac's way to the shared CaseConventions: the case's recorded country (from the ledger, through CaseContextBook) with
/// the language the text is shown in. A case with no recorded country keeps today's behaviour (`L10n.locale`).
nonisolated extension CaseConventions {
    /// The case's recorded country, when its context has been resolved (nil: legacy, not yet loaded, or none).
    public static func country(caseID: UUID?) -> String? {
        caseID.flatMap { CaseContextBook.shared.resolution(for: $0)?.context?.country }
    }

    /// The locale a screen formats a case's dates, numbers and money in: the interface language with the case's country.
    public static func locale(caseID: UUID?) -> Locale {
        locale(language: (L10n.overrideLanguage ?? InterfaceLanguage.running).rawValue, country: country(caseID: caseID), device: L10n.locale)
    }

    /// For an export rendered in its own language (CaseReportText.language): the case's conventions, or nil when the case
    /// names no country (the export's fixed form is kept).
    public static func exportLocale(caseID: UUID?, language: AppLanguage) -> Locale? {
        caseLocale(language: language.rawValue, country: country(caseID: caseID))
    }
}

// MARK: - The case's local professional terms (owner 2026-12-18)

/// The Mac's way to the shared CaseTerminology glossary: a label in the interface language with the case's local official
/// term ("Attorney or litigation support" in a US case; "Avocat ou soutien au contentieux (advocate)" in French on an
/// Indian case). A case with no recorded country, or one the glossary does not cover, keeps the neutral label.
public nonisolated enum CaseTermText {
    /// The interface language the words are shown in (a render's or test's override first).
    public static var language: String { (L10n.overrideLanguage ?? InterfaceLanguage.running).rawValue }

    /// "%1$@ (%2$@)": the translated word, then the official term (full-width brackets in Chinese and Japanese).
    public static var pattern: String { CaseContextText.text("terms.withOfficial", "%1$@ (%2$@)") }

    public static func label(_ concept: CaseTerminology.Concept, generic: String, country: String?) -> String {
        CaseTerminology.label(concept, generic: generic, country: country, language: language, pattern: pattern)
    }

    public static func label(_ concept: CaseTerminology.Concept, generic: String, caseID: UUID?) -> String {
        label(concept, generic: generic, country: CaseConventions.country(caseID: caseID))
    }

    /// Whether the case's country has local terms in the glossary (the disclosure is shown only then).
    public static func covers(country: String?) -> Bool {
        guard let country, CaseCountry.isISOCode(country) else { return false }
        return CaseTerminology.countries.contains(country)
    }

    /// The disclosure beside the case's context: the terms are a machine draft (CaseTerminology.status), never hidden.
    public static var statusShort: String {
        CaseContextText.text("terms.status.short", "Local terms: machine draft")
    }

    public static func statusHelp(country: String) -> String {
        String(format: CaseContextText.text("terms.status.help",
                                            "The local professional terms shown for %1$@ are machine-drafted and have not been reviewed by a local professional."),
               CaseCountry.label(country))
    }

    /// Generic words the converted screens show that had no translation before (their English is the enum's label).
    public static var identifierWord: String { CaseContextText.text("terms.generic.identifier", "Identifier") }
    public static var accountNumberWord: String { CaseContextText.text("terms.generic.accountNumber", "Account number") }

    /// Work Center job fields that name a glossary concept, by persona job id, step key and field key.
    static let workCenterFields: [String: CaseTerminology.Concept] = [
        "fa.payee-workup.registration#registration": .companyNumber,
        "inv.identity-resolution.gather#identifiers": .personalID,
        "siu.identity.gather#identifiers": .personalID,
    ]

    /// A Work Center field's label with the case's local term (the label unchanged for any other field or no case).
    /// `defID` is the run's definition id ("job.fa.payee-workup").
    public static func workCenterField(_ label: String, defID: String?, stepKey: String, fieldKey: String, caseID: UUID?) -> String {
        guard let job = defID.flatMap(WCJobWorkflowFactory.jobID(forDefID:)),
              let concept = workCenterFields["\(job).\(stepKey)#\(fieldKey)"] else { return label }
        return Self.label(concept, generic: label, caseID: caseID)
    }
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
