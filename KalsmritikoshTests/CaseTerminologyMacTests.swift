//
//  CaseTerminologyMacTests.swift
//  KalsmritikoshTests
//
//  Owner request 2026-12-18 — the Mac's converted labels follow the case's recorded country (CaseContextBook): the
//  context line's profession, a person's identifier line, the account-number identifier, the bank-statement import and
//  the Work Center fields that name a local identifier. Indian, UK, US and Brazilian cases show the local term; a case
//  with no country shows the neutral word; another interface language shows "translated (official)".
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Case terminology on the Mac (owner 2026-12-18)", .serialized)
struct CaseTerminologyMacTests {

    private static func context(_ caseID: UUID, country: String, persona: String? = "lawyer") -> CaseProfessionalContext {
        CaseProfessionalContext(id: UUID(), caseID: caseID, revision: 1, origin: "created", personaID: persona,
                                assignmentID: persona == "lawyer" ? "lawyer.litigation" : nil, country: country,
                                jurisdictions: [], packID: nil, packVersion: nil, terminologyID: nil, provenance: nil, reason: nil,
                                actor: "Ada", recordedAt: Date())
    }

    /// Runs `body` with a case whose recorded country is `country` in the context book, then forgets it.
    private static func withCase<T>(country: String, _ body: (UUID) -> T) -> T {
        let id = UUID()
        CaseContextBook.shared.record(.recorded(context(id, country: country)), for: id)
        defer { CaseContextBook.shared.forget(id) }
        return body(id)
    }

    @Test("The case's context line names the profession in the country's own word")
    func contextLine() {
        L10n.withLanguage(.en) {
            let title = WorkPersona.lawyer.title
            func line(_ c: String) -> String { CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: c).summary }
            #expect(line("IN").hasPrefix("Advocate or litigation support · "), "\(line("IN"))")
            #expect(line("GB").hasPrefix("Solicitor or litigation support · "), "\(line("GB"))")
            #expect(line("US").hasPrefix("Attorney or litigation support · "), "\(line("US"))")
            #expect(line("BR").hasPrefix(title + " (advogado) · "), "\(line("BR"))")
            #expect(line(CaseCountry.unspecified).hasPrefix(title + " · "), "neutral: \(line(CaseCountry.unspecified))")
            #expect(line(CaseCountry.international).hasPrefix(title + " · "))
            // Another profession is never touched.
            #expect(CaseContextProposal(personaID: "investigator", assignmentID: nil, country: "US").summary.hasPrefix(WorkPersona.investigator.title))
        }
        L10n.withLanguage(.fr) {
            let fr = WorkPersona.lawyer.title
            let pattern = CaseTermText.pattern
            let expected = pattern.replacingOccurrences(of: "%1$@", with: fr).replacingOccurrences(of: "%2$@", with: "advocate")
            #expect(CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "IN").summary.hasPrefix(expected + " · "),
                    "French on an Indian case: translated (official)")
        }
    }

    @Test("Case-bound labels read the case's recorded country; no recorded country keeps the neutral word")
    func caseBound() {
        L10n.withLanguage(.en) {
            let identifier = CaseTermText.identifierWord, account = CaseTermText.accountNumberWord
            let neutral = UUID()
            #expect(CaseTermText.label(.personalID, generic: identifier, caseID: neutral) == identifier, "not in the book: neutral")
            #expect(CaseTermText.label(.personalID, generic: identifier, caseID: nil) == identifier)
            #expect(Self.withCase(country: "IN") { CaseTermText.label(.personalID, generic: identifier, caseID: $0) } == "Identifier (Aadhaar / PAN)")
            #expect(Self.withCase(country: "GB") { CaseTermText.label(.bankAccount, generic: account, caseID: $0) } == "Account number and sort code")
            #expect(Self.withCase(country: "US") { CaseTermText.label(.personalID, generic: identifier, caseID: $0) } == "Identifier (SSN)")
            #expect(Self.withCase(country: "BR") { CaseTermText.label(.personalID, generic: identifier, caseID: $0) } == "Identifier (CPF)")
            #expect(Self.withCase(country: CaseCountry.unspecified) { CaseTermText.label(.personalID, generic: identifier, caseID: $0) } == identifier)
            let importLabel = "Import bank statement…"
            #expect(Self.withCase(country: "IN") { CaseTermText.label(.bankStatement, generic: importLabel, caseID: $0) } == "Import bank statement or passbook…")
            #expect(Self.withCase(country: "US") { CaseTermText.label(.bankStatement, generic: importLabel, caseID: $0) } == importLabel)
        }
    }

    @Test("Work Center fields that name a local identifier carry the case's term; other fields are unchanged")
    func workCenter() {
        L10n.withLanguage(.en) {
            let def = WCJobWorkflowFactory.defID(forJobKey: "fa.payee-workup")
            #expect(Self.withCase(country: "IN") {
                CaseTermText.workCenterField("Registration", defID: def, stepKey: "registration", fieldKey: "registration", caseID: $0)
            } == "Registration (CIN)")
            #expect(Self.withCase(country: "GB") {
                CaseTermText.workCenterField("Candidate identifiers", defID: WCJobWorkflowFactory.defID(forJobKey: "inv.identity-resolution"),
                                             stepKey: "gather", fieldKey: "identifiers", caseID: $0)
            } == "Candidate identifiers (National Insurance number)")
            #expect(Self.withCase(country: "IN") {
                CaseTermText.workCenterField("Relationships", defID: def, stepKey: "relationships", fieldKey: "relationships", caseID: $0)
            } == "Relationships")
            #expect(CaseTermText.workCenterField("Registration", defID: def, stepKey: "registration", fieldKey: "registration", caseID: nil) == "Registration")
            // Every mapped field exists in the bundled job definitions (no stale key).
            for key in CaseTermText.workCenterFields.keys {
                let parts = key.split(separator: "#").map(String.init)
                let step = parts[0].split(separator: ".").last.map(String.init) ?? ""
                let job = String(parts[0].dropLast(step.count + 1))
                let ops = WCCatalog.definition(WCJobWorkflowFactory.defID(forJobKey: job))?.operations ?? []
                #expect(ops.contains { $0.key == step && $0.fields.contains { $0.key == parts[1] } }, "\(key)")
            }
        }
    }

    @Test("The disclosure: covered countries only, in plain words, naming the country")
    func disclosure() {
        L10n.withLanguage(.en) {
            #expect(CaseTermText.covers(country: "IN") && CaseTermText.covers(country: "AE"))
            #expect(!CaseTermText.covers(country: "JP") && !CaseTermText.covers(country: CaseCountry.unspecified) && !CaseTermText.covers(country: nil))
            #expect(CaseTermText.statusShort == "Local terms: machine draft")
            #expect(CaseTermText.statusHelp(country: "IN").contains("India") && CaseTermText.statusHelp(country: "IN").contains("not been reviewed by a local professional"))
        }
    }
}
