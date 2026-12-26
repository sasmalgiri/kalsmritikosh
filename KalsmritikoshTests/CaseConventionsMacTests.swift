//
//  CaseConventionsMacTests.swift
//  KalsmritikoshTests
//
//  Owner request 2026-12-18 — the Mac call sites of the shared CaseConventions: the report paper reads the one shared
//  Letter list; a case map amount in a case's conventions keeps its own ISO code; a case with no recorded country keeps
//  today's fixed form.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Case conventions on the Mac (owner 2026-12-18)")
struct CaseConventionsMacTests {

    @Test("The report paper follows the shared Letter list")
    func paper() {
        for c in CaseConventions.letterPaperCountries { #expect(CaseReportPaper.forRegion(c) == .letter, "\(c)") }
        #expect(CaseReportPaper.forRegion("IN") == .a4 && CaseReportPaper.forRegion("DE") == .a4 && CaseReportPaper.forRegion("JP") == .a4)
        #expect(CaseReportPaper.forRegion(nil) == .a4 && CaseReportPaper.forRegion(CaseCountry.international) == .a4)
        #expect(CaseIssuanceDefaults.paper(country: "US") == .letter && CaseIssuanceDefaults.paper(country: "IN") == .a4)
        #expect(CaseIssuanceDefaults.paper(country: CaseCountry.unspecified) == nil)
    }

    @Test("A case map amount keeps its own currency code; only the grouping follows the case")
    func mapMoney() {
        let m = CaseMapMoney(amount: 100_000, currency: "INR")
        #expect(m.display == "INR 100,000.00", "the fixed form is unchanged")
        #expect(m.display(locale: CaseConventions.locale(language: "en", country: "IN")) == "INR 1,00,000.00")
        #expect(m.display(locale: CaseConventions.locale(language: "en", country: "US")) == "INR 100,000.00")
        #expect(m.display(locale: CaseConventions.locale(language: "de", country: "DE")) == "INR 100.000,00")
    }

    @Test("A case with no recorded context keeps the interface locale (today's behaviour)")
    func unrecordedCase() {
        #expect(CaseConventions.country(caseID: UUID()) == nil)
        #expect(CaseConventions.locale(caseID: UUID()) == L10n.locale)
        #expect(CaseConventions.exportLocale(caseID: UUID(), language: .en) == nil)
    }
}
