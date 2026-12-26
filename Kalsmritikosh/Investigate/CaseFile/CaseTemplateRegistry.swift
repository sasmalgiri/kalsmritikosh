//
//  CaseTemplateRegistry.swift
//  Kalsmritikosh
//
//  Form standards §C (owner instructions 2026-12-12) — form identity. Every output the app issues has a registry entry:
//  a stable ID, its purpose, the recipient types it is for, its edition, the country and subdivision it applies to, the
//  authority it rests on, its effective period, its review status and the link to the controlling source, and its kind —
//  a HOUSE FORMAT (the app's own layout), a PILOT TEMPLATE (a country procedure pack, not yet validated) or a worksheet
//  based on a PRESCRIBED EXTERNAL FORM (the official form governs). Nothing here is practitioner-reviewed; every entry says
//  so. The issue block and the manifest carry the stamp of the entry used; the scorecard (docs/owner-instructions-
//  2026-12-12/FORM_SCORECARD.md) is generated from this list.
//

import Foundation

public nonisolated enum CaseTemplateKind: String, Codable, Sendable, CaseIterable {
    case houseFormat, pilotTemplate, prescribedExternalForm
    public var label: String {
        switch self {
        case .houseFormat: return CaseContextText.text("form.kind.house", "House format")
        case .pilotTemplate: return CaseContextText.text("form.kind.pilot", "Pilot template")
        case .prescribedExternalForm: return CaseContextText.text("form.kind.prescribed", "Worksheet based on a prescribed external form")
        }
    }
}

public nonisolated enum CaseTemplateReview: String, Codable, Sendable {
    case notReviewed
    public var label: String { CaseContextText.text("form.review.none", "Not reviewed by a practitioner") }
}

/// One version of a template's issued layout (follow-up 5): the version number an issue records (`templateVersion`), when
/// it took effect and what changed. Earlier versions stay listed, so an output issued under one still names a version the
/// registry knows; its bytes keep verifying against its receipt (verification never re-renders).
public nonisolated struct CaseTemplateVersion: Sendable, Equatable {
    public let version: String
    public let since: String?
    public let change: String
}

public nonisolated struct CaseTemplateEntry: Sendable, Equatable {
    public let id: String
    public let purpose: String
    public let recipients: [CaseOutputRecipientKind]
    public let edition: String
    /// ISO country code; nil: any country.
    public let country: String?
    /// ISO 3166-2 subdivision or a named legal area ("England and Wales"); nil: the whole country.
    public let subdivision: String?
    public let authority: String?
    public let effectiveFrom: String?
    public let effectiveTo: String?
    public let review: CaseTemplateReview
    public let controllingSource: String?
    public let kind: CaseTemplateKind
    /// The automated tests that cover its fields and behaviour.
    public let tests: String
    /// How its output is read back (output fidelity).
    public let fidelity: String
    /// The versions of its issued layout, oldest first; the last is current (follow-up 5).
    public var versions: [CaseTemplateVersion] = [CaseTemplateRegistry.first]

    public var currentVersion: String { versions.last?.version ?? "1" }

    /// The entry with a new version of its issued layout.
    func revised(_ v: CaseTemplateVersion) -> CaseTemplateEntry {
        var e = self
        e.versions.append(v)
        return e
    }

    public var jurisdiction: String {
        guard let c = country else { return "Any" }
        return c + (subdivision.map { " — \($0)" } ?? "")
    }

    /// The stamp an issue records.
    public var stamp: CaseTemplateStamp {
        var s = CaseTemplateStamp(id: id, edition: edition, kind: kind, review: review, jurisdiction: jurisdiction, authority: authority,
                                  controllingSource: controllingSource)
        s.version = currentVersion
        return s
    }
}

/// What an issued output records of the registry entry it was issued under (in its manifest, with the issuance).
public nonisolated struct CaseTemplateStamp: Codable, Sendable, Equatable {
    public let id: String
    public let edition: String
    public let kind: CaseTemplateKind
    public let review: CaseTemplateReview
    public let jurisdiction: String
    public let authority: String?
    public let controllingSource: String?
    /// The template version it was issued at (follow-up 5); nil on a stamp recorded before versions were kept.
    public var version: String? = nil
}

public nonisolated enum CaseTemplateRegistry {
    static let first = CaseTemplateVersion(version: "1", since: nil, change: "First issued layout")
    /// Follow-up 5 — the issue details every authored document carries gained the form, the roles (author, reviewer,
    /// recorder, signer) and the reading lines (form standards §C, c09713b2), and are kept whole on one page.
    static let issueBlockV2 = CaseTemplateVersion(version: "2", since: "2026-12-13",
                                                  change: "Issue details gained the form, roles and reading lines and are kept whole on one page")

    static let frozen = "Frozen issue path: Markdown, PDF and Word read back (FormStandardsCTests.pageDesign)"
    static let ownWriter = "Own writer; prepared, authorised and recorded by CaseOutputService (OUTPUT-01)"

    private static func house(_ id: String, _ purpose: String, _ r: [CaseOutputRecipientKind], tests: String, fidelity: String = frozen) -> CaseTemplateEntry {
        CaseTemplateEntry(id: id, purpose: purpose, recipients: r, edition: "1", country: nil, subdivision: nil, authority: nil, effectiveFrom: nil,
                          effectiveTo: nil, review: .notReviewed, controllingSource: nil, kind: .houseFormat, tests: tests, fidelity: fidelity)
    }

    private static func pilot(_ id: String, _ purpose: String, _ r: [CaseOutputRecipientKind], country: String, subdivision: String?, pack: String,
                              tests: String) -> CaseTemplateEntry {
        CaseTemplateEntry(id: id, purpose: purpose, recipients: r, edition: "1", country: country, subdivision: subdivision,
                          authority: "Pilot procedure pack \(pack) (not validated by a practitioner)", effectiveFrom: nil, effectiveTo: nil,
                          review: .notReviewed, controllingSource: nil, kind: .pilotTemplate, tests: tests, fidelity: frozen)
    }

    /// Every output the app issues. One entry per template and jurisdiction.
    public static let entries: [CaseTemplateEntry] = (slices + prescribed + packs).map { $0.revised(issueBlockV2) } + caseOutputs + studios + kinds

    static let slices: [CaseTemplateEntry] = [
        house("law.privilegeReview", "Privilege log of withheld documents", [.court, .client, .other], tests: "FormStandardsBTests.b2; PersonaSliceTests.lawyer"),
        house("hr.outcome", "Workplace investigation outcome (short)", [.employer, .internalFile], tests: "FormStandardsBTests.b3; PersonaSliceTests.hr"),
        house("hr.report", "Complete workplace investigation report", [.employer, .internalFile], tests: "FormStandardsBTests.b3Appeal"),
        house("hr.summary", "Outcome summary for one person", [.employer, .other], tests: "FormStandardsBTests.b3Appeal"),
        house("hr.process", "Restricted hearing and appeal record", [.employer, .internalFile], tests: "FormStandardsBTests.b3Appeal"),
        house("fa.schedule", "Schedule of movements (reconciled workpaper)", [.reviewer, .client, .internalFile], tests: "FormStandardsATests.a2–a4; FormStandardsBTests.b4Workpaper"),
        house("fa.expertReport", "Expert report (forum other than England and Wales)", [.court, .client], tests: "FormStandardsBTests.b4Workpaper"),
        house("siu.referral", "SIU referral report", [.insurer, .internalFile], tests: "FormStandardsBTests.b5; PersonaSliceTests.siu"),
        house("siu.return", "Return to the claims handler", [.insurer], tests: "FormStandardsBTests.b5"),
        house("siu.submission", "Referral submission worksheet (generic structure)", [.regulator, .insurer], tests: "FormStandardsBTests.b5"),
        house("jrn.memo", "Fact-check memo (internal)", [.internalFile, .reviewer], tests: "PersonaSliceTests.journalist"),
        house("jrn.public", "Approved public copy", [.publicAudience], tests: "FormStandardsB6B9Tests.b6; PersonaSliceTests.journalist"),
        house("jrn.correction", "Public corrections and clarifications notice", [.publicAudience], tests: "FormStandardsB6B9Tests.b6"),
        house("jrn.history", "Publication history (internal)", [.internalFile], tests: "FormStandardsB6B9Tests.b6"),
        house("res.archival", "Archival transcription, locator and interpretation", [.reviewer, .publicAudience, .other], tests: "FormStandardsB6B9Tests.b7; PersonaSliceTests.researcher"),
        house("gen.proof", "Proof argument or progress report", [.client, .family, .reviewer], tests: "FormStandardsB6B9Tests.b8; PersonaSliceTests.genealogist"),
        house("ind.packet", "Packet to share", [.other, .family], tests: "PersonaSliceTests.individual"),
        house("ind.letter", "Complaint letter ready to send", [.other], tests: "FormStandardsB6B9Tests.b9"),
        house("ind.tracking", "Private tracking record", [.internalFile], tests: "FormStandardsB6B9Tests.b9"),
        house("ind.binder", "Family binder", [.family], tests: "FormStandardsB6B9Tests.b9")
    ]

    static let prescribed: [CaseTemplateEntry] = [
        CaseTemplateEntry(id: "law.bsa63", purpose: "Electronic record certificate worksheet (Part A and Part B)", recipients: [.court],
                          edition: "1 (structure only; the Schedule's text could not be read)", country: "IN", subdivision: nil,
                          authority: "Bharatiya Sakshya Adhiniyam 2023, section 63 and Schedule", effectiveFrom: "2024-07-01", effectiveTo: nil,
                          review: .notReviewed, controllingSource: "https://www.indiacode.nic.in/indiacode/bitstream/123456789/20063/1/aa202347.pdf#page=52",
                          kind: .prescribedExternalForm, tests: "FormStandardsBTests.b2Certificate", fidelity: frozen),
        CaseTemplateEntry(id: "fa.expertReport", purpose: "Expert report under CPR Part 35", recipients: [.court],
                          edition: "PD 35 as read 2026-12-13 (page last updated 2023-10-01)", country: "GB", subdivision: "England and Wales",
                          authority: "Civil Procedure Rules Part 35; Practice Direction 35 paras 3.1–3.3", effectiveFrom: "2023-10-01", effectiveTo: nil,
                          review: .notReviewed, controllingSource: "https://www.justice.gov.uk/courts/procedure-rules/civil/rules/part35/pd_part35",
                          kind: .prescribedExternalForm, tests: "FormStandardsBTests.b4Workpaper", fidelity: frozen),
        CaseTemplateEntry(id: "siu.submission", purpose: "eFD-1 suspected fraudulent claim referral worksheet", recipients: [.regulator],
                          edition: "eFD-1 portal questions as read 2026-12-13", country: "US", subdivision: "US-CA",
                          authority: "10 CCR §2698.38(d)(9) as quoted by the CDI eFD-1 portal", effectiveFrom: nil, effectiveTo: nil,
                          review: .notReviewed, controllingSource: "https://cdiapps.insurance.ca.gov/crims",
                          kind: .prescribedExternalForm, tests: "FormStandardsBTests.b5", fidelity: frozen)
    ]

    static let packs: [CaseTemplateEntry] = [
        pilot("in.cl.chronology", "Hearings and orders chronology", [.court, .client, .internalFile], country: "IN", subdivision: nil, pack: "in.court-linked-matter 2026.12-pilot.1",
              tests: "ProcedureOutputTests.indiaOutputs"),
        pilot("in.cl.dates", "Dates schedule (supplied, calculated, confirmed)", [.client, .internalFile], country: "IN", subdivision: nil, pack: "in.court-linked-matter 2026.12-pilot.1",
              tests: "ProcedureOutputTests.indiaOutputs"),
        pilot("gb-ew.register", "Enquiry and action register with the action-return annex", [.reviewer, .internalFile], country: "GB",
              subdivision: "England and Wales", pack: "gb-ew.investigation 2026.12-pilot.1", tests: "FormStandardsBTests.b1; FormStandardsBTests.b1Internal"),
        pilot("gb-ew.decisionLog", "Decision log", [.reviewer, .internalFile], country: "GB", subdivision: "England and Wales",
              pack: "gb-ew.investigation 2026.12-pilot.1", tests: "ProcedureOutputTests (decision log PDF)")
    ]

    static let caseOutputs: [CaseTemplateEntry] = [
        house("caseFileReport", "Case file report", [.internalFile, .reviewer, .client, .court, .regulator, .employer, .insurer],
              tests: "CaseOutputServiceTests; LovableReportTests").revised(issueBlockV2),
        house("caseMap", "Case map with its relationship and evidence table", [.internalFile, .reviewer, .client], tests: "ExportLanguageTests", fidelity: ownWriter),
        house("claimTable", "Claim table (fact-check record)", [.internalFile, .reviewer], tests: "ExportLanguageTests", fidelity: ownWriter),
        house("integrityReport", "Data integrity report", [.internalFile, .reviewer], tests: "ALCOAGroup4Tests", fidelity: ownWriter)
    ]

    /// Follow-up 5 — the older studios' exports, one entry per studio (each exports one report, as Markdown, PDF, the
    /// clipboard or print, through the case output door: prepared, protected and recorded by CaseOutputService). The
    /// StudioStorage key is the entry's suffix.
    static let studioFidelity = "Studio export: frozen revision, read back against its SHA-256 (StudioStorage.exported)"
    static let studios: [CaseTemplateEntry] = [
        house("studio.siu", "SIU referral studio report", [.insurer, .internalFile], tests: "SIUReferralTests; FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.forensic", "Forensic engagement studio report", [.client, .internalFile], tests: "ForensicEngagementTests; FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.journalist", "Fact-check memo studio report", [.internalFile, .reviewer], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.workplace", "Workplace investigation studio report", [.employer, .internalFile], tests: "WorkplaceInvestigationTests; FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.privilegeLog", "Privilege log studio report", [.court, .client, .internalFile], tests: "PrivilegeLogTests; FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.reasoning", "Causal analysis studio report", [.internalFile, .reviewer], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.rs", "Research protocol studio report", [.reviewer, .internalFile], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.gn", "Genealogy proof studio report", [.client, .family], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.in", "Emergency pack studio report", [.family], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.ds", "Applications tracker studio report", [.internalFile], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity),
        house("studio.cc", "Content research studio report", [.internalFile, .reviewer], tests: "FormStandardsCFollowUpTests.studiosAndVersions", fidelity: studioFidelity)
    ]

    /// Every other output kind the case output door records (its own writer), one entry each.
    static let kinds: [CaseTemplateEntry] = CaseOutputKind.allCases.filter { $0 != .caseFileReport && $0 != .caseMap }.map {
        house("kind." + $0.rawValue, "Case output of kind “\($0.rawValue)”", [.internalFile, .reviewer], tests: "CaseOutputServiceTests", fidelity: ownWriter)
    }

    /// Legal areas named by an entry and the ISO 3166-2 subdivisions they cover (follow-up 1).
    static let legalAreas: [String: Set<String>] = ["England and Wales": ["GB-ENG", "GB-WLS"]]

    /// The entry's subdivision covers `code` (an ISO 3166-2 code, or the area's own name).
    static func covers(_ entrySubdivision: String, _ code: String) -> Bool {
        entrySubdivision.uppercased() == code.uppercased() || legalAreas[entrySubdivision]?.contains(code.uppercased()) == true
    }

    /// The entry an issue of `id` uses in `country` (and `subdivision`): the jurisdiction's own entry, else the general one.
    public static func entry(_ id: String, country: String?, subdivision: String? = nil) -> CaseTemplateEntry? {
        entry(id, country: country, subdivisions: subdivision.map { [$0] } ?? [])
    }

    /// Follow-up 1 — the entry for a case whose context names `country` and, explicitly, the subdivisions `subdivisions`
    /// (ISO 3166-2 codes the person chose; never inferred): the subdivision's own entry, else the whole country's, else the
    /// general one. No subdivision stated: never a subdivision's entry.
    public static func entry(_ id: String, country: String?, subdivisions: [String]) -> CaseTemplateEntry? {
        let all = entries.filter { $0.id == id }
        if let c = country {
            let exact = all.first { e in e.country == c && e.subdivision.map { s in subdivisions.contains { covers(s, $0) } } == true }
            if let exact { return exact }
            if let whole = all.first(where: { $0.country == c && $0.subdivision == nil }) { return whole }
        }
        if let general = all.first(where: { $0.country == nil }) { return general }
        // A template that exists only for one jurisdiction (a pack's output) is that jurisdiction's.
        return all.first { $0.country == country }
    }

    /// The current version of a registered template (nil: not registered — the deliverable's own version stands).
    public static func currentVersion(_ id: String) -> String? { entries.first { $0.id == id }?.currentVersion }

    /// The registry knows `version` of `id` (current or earlier): an output issued under it names a known version.
    public static func knows(_ id: String, version: String) -> Bool {
        entries.contains { $0.id == id && $0.versions.contains { $0.version == version } }
    }

    /// The scorecard: one row per template × jurisdiction × edition × audience.
    public static func scorecardMarkdown() -> String {
        var o = "# Form scorecard\n\n"
        o += "Generated from `CaseTemplateRegistry.entries` (Kalsmritikosh/Investigate/CaseFile/CaseTemplateRegistry.swift); checked by "
        o += "`FormStandardsCTests.scorecardIsCurrent` — do not edit by hand. One row per template × jurisdiction × edition × audience "
        o += "(Form Standards Gap Audit 2026-12-12, §D coverage judgment). Signed-build evidence and professional acceptance are not done: "
        o += "no signed build was walked and no practitioner has reviewed any template (the owner waived checking on 2026-12-12).\n\n"
        o += "| Template | Kind | Jurisdiction | Edition | Version | Audience | Fields | Behaviour | Output fidelity | Signed-build evidence | Professional acceptance |\n"
        o += "|---|---|---|---|---|---|---|---|---|---|---|\n"
        for e in entries {
            for r in e.recipients {
                o += "| \(e.id) | \(e.kind.rawValue) | \(e.jurisdiction) | \(e.edition) | \(e.currentVersion) | \(r.rawValue) | \(e.tests) | \(e.tests) | \(e.fidelity) | not done | not done |\n"
            }
        }
        o += "\n## Template versions\n\nEarlier versions stay listed: an output issued under one names a version the registry knows, and its bytes keep "
        o += "verifying against its receipt (verification never re-renders).\n\n| Template | Version | Since | Change |\n|---|---|---|---|\n"
        var listed = Set<String>()
        for e in entries where e.versions.count > 1 && listed.insert(e.id).inserted {
            for v in e.versions { o += "| \(e.id) | \(v.version) | \(v.since ?? "—") | \(v.change) |\n" }
        }
        let rows = entries.reduce(0) { $0 + $1.recipients.count }
        o += "\n_\(entries.count) registry entries, \(rows) rows; \(entries.filter { $0.kind == .prescribedExternalForm }.count) worksheets based on a prescribed "
        o += "external form, \(entries.filter { $0.kind == .pilotTemplate }.count) pilot templates, the rest house formats. Every entry: not reviewed by a practitioner._\n"
        return o
    }
}

// MARK: - The region a prescribed form needs (owner 2026-12-13, B6_B9_C follow-ups item 1)

/// When a person picks a prescribed external form (the CPR Part 35 expert report, the California eFD-1 referral) in a case
/// whose recorded region is not that form's jurisdiction, the screen says so plainly and offers to open the case's context.
/// The region is never set automatically: the case's recorded context, chosen by the person, establishes the jurisdiction.
/// The test is the same one the issue stamp uses (`CaseIssuanceDefaults.form`), so the prompt disappears exactly when an
/// issue would be stamped with the prescribed entry.
public nonisolated enum PrescribedFormRegion {
    /// The prompt to show, or nil when the work does not follow a prescribed form or the case's region already matches.
    public static func prompt(templateID: String, followsPrescribed: Bool?, context: CaseProfessionalContext?) -> String? {
        guard followsPrescribed == true, let message = message(templateID) else { return nil }
        let subs = context?.primaryJurisdictions.compactMap(ProcedureLoader.subdivision(of:)) ?? []
        let stamp = CaseIssuanceDefaults.form(templateID, country: context?.country, subdivisions: subs, followsPrescribed: true)
        return stamp?.kind == .prescribedExternalForm ? nil : message
    }

    /// The sentence for each prescribed form (complete sentences, so each language can word them whole).
    static func message(_ templateID: String) -> String? {
        switch templateID {
        case "fa.expertReport":
            return CaseContextText.text("form.region.part35", "To use the CPR Part 35 expert report form, set this case's region to England and Wales.")
        case "siu.submission":
            return CaseContextText.text("form.region.efd1", "To use the California eFD-1 referral form, set this case's region to California.")
        default:
            return nil
        }
    }

    /// The button that opens the case's context (the region is chosen there, explicitly).
    public static var actionLabel: String { CaseContextText.text("form.region.action", "Set the case's region…") }

    /// What the person enters there, so the prompt is followed without guessing.
    public static func hint(_ templateID: String) -> String? {
        switch templateID {
        case "fa.expertReport":
            return CaseContextText.text("form.region.part35.hint", "Choose the country United Kingdom and enter GB-ENG (England) or GB-WLS (Wales).")
        case "siu.submission":
            return CaseContextText.text("form.region.efd1.hint", "Choose the country United States and enter US-CA (California).")
        default:
            return nil
        }
    }
}
