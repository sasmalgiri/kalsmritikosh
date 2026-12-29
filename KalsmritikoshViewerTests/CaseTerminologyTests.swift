//
//  CaseTerminologyTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Owner request 2026-12-18 — each country's own professional terms: the shared glossary (SyncCore CaseTerminology)
//  resolves by the case's country with a neutral fallback, covers every concept in all twelve countries, is marked a
//  machine draft, and the phone's converted labels show the local term (Indian, UK, US and Brazilian cases), the neutral
//  word for an unspecified case, and "translated (official)" in another interface language.
//

import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Case terminology (owner 2026-12-18)")
struct CaseTerminologyTests {

    @Test("Every concept has a term in each of the twelve countries; the glossary is marked a machine draft")
    func complete() {
        #expect(CaseTerminology.countries == ["IN", "GB", "US", "CA", "AU", "IE", "SG", "AE", "DE", "FR", "ES", "BR"])
        #expect(CaseTerminology.status == .machineDrafted, "not reviewed by a local professional — disclosed")
        #expect(CaseTerminology.Concept.allCases.count >= 10)
        for concept in CaseTerminology.Concept.allCases {
            for country in CaseTerminology.countries {
                let t = CaseTerminology.term(concept, country: country)
                #expect(t != nil && !(t?.term.isEmpty ?? true), "\(concept) × \(country)")
            }
            #expect(CaseTerminology.glossary[concept]?.count == 12, "\(concept): no stray country")
        }
    }

    @Test("Resolves per country; no country, international, unspecified or an uncovered country gives none")
    func resolves() {
        #expect(CaseTerminology.term(.policeReport, country: "IN")?.term == "FIR")
        #expect(CaseTerminology.term(.policeReport, country: "BR")?.term == "boletim de ocorrência")
        #expect(CaseTerminology.term(.companyRegistry, country: "GB")?.term == "Companies House")
        #expect(CaseTerminology.term(.companyNumber, country: "BR")?.term == "CNPJ")
        #expect(CaseTerminology.term(.personalID, country: "US")?.term == "SSN")
        #expect(CaseTerminology.term(.personalID, country: "US")?.aliases.contains("Social Security number") == true)
        #expect(CaseTerminology.term(.lawyer, country: "GB")?.aliases.contains("barrister") == true)
        for none in [nil, CaseCountry.unspecified, CaseCountry.international, "", "JP", "NP", "in"] as [String?] {
            #expect(CaseTerminology.term(.lawyer, country: none) == nil, "\(String(describing: none))")
            #expect(CaseTerminology.label(.lawyer, generic: "Lawyer or litigation support", country: none, language: "en")
                    == "Lawyer or litigation support")
        }
    }

    @Test("English labels: the local term takes the neutral word's place; a scheme or a non-English term follows in brackets")
    func english() {
        let lawyer = "Lawyer or litigation support"
        #expect(CaseTerminology.label(.lawyer, generic: lawyer, country: "IN", language: "en") == "Advocate or litigation support")
        #expect(CaseTerminology.label(.lawyer, generic: lawyer, country: "GB", language: "en") == "Solicitor or litigation support")
        #expect(CaseTerminology.label(.lawyer, generic: lawyer, country: "US", language: "en") == "Attorney or litigation support")
        #expect(CaseTerminology.label(.lawyer, generic: lawyer, country: "BR", language: "en") == "Lawyer or litigation support (advogado)")
        #expect(CaseTerminology.label(.lawyer, generic: lawyer, country: "CA", language: "en") == lawyer, "the same word: unchanged")
        #expect(CaseTerminology.label(.lineOfEnquiry, generic: "Lines of enquiry", country: "US", language: "en") == "Investigative leads")
        #expect(CaseTerminology.label(.lineOfEnquiry, generic: "Lines of enquiry", country: "GB", language: "en") == "Lines of enquiry")
        #expect(CaseTerminology.label(.bankStatement, generic: "Import bank statement…", country: "IN", language: "en")
                == "Import bank statement or passbook…")
        #expect(CaseTerminology.label(.bankStatement, generic: "Import bank statement…", country: "BR", language: "en")
                == "Import bank statement (extrato bancário)…", "the ellipsis stays last")
        #expect(CaseTerminology.label(.bankAccount, generic: "Account number", country: "GB", language: "en") == "Account number and sort code")
        #expect(CaseTerminology.label(.personalID, generic: "Identifier", country: "IN", language: "en") == "Identifier (Aadhaar / PAN)")
        #expect(CaseTerminology.label(.companyNumber, generic: "Registration", country: "GB", language: "en") == "Registration (company number)")
        #expect(CaseTerminology.label(.companyNumber, generic: "Registration", country: CaseCountry.unspecified, language: "en") == "Registration")
    }

    @Test("Another interface language: the translated word, then the official term in its original form")
    func otherLanguage() {
        #expect(CaseTerminology.label(.personalID, generic: "Numéro d’identification", country: "IN", language: "fr")
                == "Numéro d’identification (Aadhaar / PAN)")
        #expect(CaseTerminology.label(.lawyer, generic: "Avocat ou soutien au contentieux", country: "US", language: "fr")
                == "Avocat ou soutien au contentieux (attorney)", "never replaced inside a translation")
        #expect(CaseTerminology.label(.lawyer, generic: "Avocat ou soutien au contentieux", country: "FR", language: "fr")
                == "Avocat ou soutien au contentieux", "already the local word: unchanged")
        #expect(CaseTerminology.label(.bankStatement, generic: "银行对账单", country: "DE", language: "zh-Hans", pattern: "%1$@（%2$@）")
                == "银行对账单（Kontoauszug）")
        #expect(CaseTerminology.label(.bankStatement, generic: "Extrato bancário", country: "BR", language: "pt-BR") == "Extrato bancário")
        #expect(CaseTerminology.label(.personalID, generic: "Número de identificação", country: CaseCountry.international, language: "pt-BR")
                == "Número de identificação")
        #expect(CaseTerminology.baseLanguage("pt-BR") == "pt" && CaseTerminology.baseLanguage("zh_Hans") == "zh")
    }

    @Test("The phone's converted labels: profession, job fields and choices follow the case's country")
    func phoneLabels() {
        let lawyer = ViewerCaseWords.profession("lawyer")
        #expect(ViewerTerms.profession("lawyer", country: CaseCountry.unspecified) == lawyer)
        #expect(ViewerTerms.profession("investigator", country: "US") == ViewerCaseWords.profession("investigator"))
        let en = "en"
        #expect(ViewerTerms.field("accountIdentifier", country: CaseCountry.unspecified, language: en) == ProfessionalJobWords.field("accountIdentifier", language: en))
        for (country, term) in [("IN", "account number and IFSC"), ("GB", "account number and sort code"),
                                ("US", "account and routing number"), ("BR", "agência e conta")] {
            #expect(ViewerTerms.field("accountIdentifier", country: country, language: en).hasSuffix("(\(term))"), "\(country)")
        }
        #expect(ViewerTerms.field("registration", country: "IN", language: en).hasSuffix("(CIN)"))
        #expect(ViewerTerms.field("forum", country: "GB", language: en).hasSuffix("(Crown Court / County Court / tribunal)"))
        #expect(ViewerTerms.field("question", country: "IN", language: en) == ProfessionalJobWords.field("question", language: en), "not a concept")
        #expect(ViewerTerms.choice("statement", country: "BR", language: en).hasSuffix("(extrato bancário)"))
        #expect(ViewerTerms.choice("ledger", country: "BR", language: en) == ProfessionalJobWords.choice("ledger", language: en))
        // Another output language: that language's word first, then the official term unchanged.
        let fr = ProfessionalJobWords.field("registration", language: "fr")
        #expect(ViewerTerms.field("registration", country: "BR", language: "fr") == fr + " (CNPJ)")
        #expect(ViewerTerms.covers(country: "IN") && !ViewerTerms.covers(country: CaseCountry.unspecified) && !ViewerTerms.covers(country: "JP"))
    }
}
