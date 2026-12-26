//
//  ViewerTerms.swift
//  KalsmritikoshViewer
//
//  Owner request 2026-12-18 ("each country should have its own local idioms and naming") — the phone's way to the shared
//  CaseTerminology glossary (SyncCore): a label in the interface language (or a report's output language) with the case's
//  local official term, from the case's own recorded country. A case with no country, "international", "unspecified" or
//  a country the glossary does not cover keeps the neutral label. The glossary is a machine draft, not reviewed by a
//  local professional, and the case's Context section says so.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum ViewerTerms {

    /// "%1$@ (%2$@)" in `language`: the translated word, then the official term (full-width brackets in Chinese/Japanese).
    static func pattern(_ language: String) -> String {
        ViewerText.text("terms.withOfficial", "%1$@ (%2$@)", language: language)
    }

    static func label(_ concept: CaseTerminology.Concept, generic: String, country: String?,
                      language: String = ProfessionalJobWords.ui) -> String {
        CaseTerminology.label(concept, generic: generic, country: country, language: language, pattern: pattern(language))
    }

    /// The profession's name in the case's country ("Advocate or litigation support" in an Indian case).
    static func profession(_ personaID: String, country: String?) -> String {
        let generic = ViewerCaseWords.profession(personaID)
        return personaID == WorkPersona.lawyer.rawValue ? label(.lawyer, generic: generic, country: country) : generic
    }

    /// The professional jobs' fields that name a glossary concept (stable field ids of CaseJobCatalog).
    static func fieldConcept(_ fieldID: String) -> CaseTerminology.Concept? {
        switch fieldID {
        case "accountIdentifier": return .bankAccount
        case "registration": return .companyNumber
        case "forum": return .court
        default: return nil
        }
    }

    /// The professional jobs' choices that name a glossary concept (stable choice values).
    static func choiceConcept(_ value: String) -> CaseTerminology.Concept? {
        value == "statement" ? .bankStatement : nil
    }

    /// A job field's label with the case's local term.
    static func field(_ id: String, country: String?, language: String = ProfessionalJobWords.ui) -> String {
        let generic = ProfessionalJobWords.field(id, language: language)
        guard let c = fieldConcept(id) else { return generic }
        return label(c, generic: generic, country: country, language: language)
    }

    /// A job choice with the case's local term ("Bank statement or passbook" in an Indian case).
    static func choice(_ value: String, country: String?, language: String = ProfessionalJobWords.ui) -> String {
        let generic = ProfessionalJobWords.choice(value, language: language)
        guard let c = choiceConcept(value) else { return generic }
        return label(c, generic: generic, country: country, language: language)
    }

    /// Whether the case's country has local terms in the glossary (the disclosure row is shown only then).
    static func covers(country: String?) -> Bool {
        guard let country, CaseCountry.isISOCode(country) else { return false }
        return CaseTerminology.countries.contains(country)
    }

    /// The disclosure row of the case's Context section (CaseTerminology.status: machine-drafted).
    static var statusLabel: String { ViewerText.text("terms.status.label", "Local terms") }
    static var statusValue: String { ViewerText.text("terms.status.value", "Machine draft — not reviewed by a local professional") }
}
