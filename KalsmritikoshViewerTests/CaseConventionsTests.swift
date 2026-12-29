//
//  CaseConventionsTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  Owner request 2026-12-18 — every country gets its local date, number, currency and paper conventions: the formatting
//  locale of a case is the display language with the case's country (none: the device's, unchanged); paper is Letter or
//  A4 by country; an amount keeps its own currency and exact digits, only its grouping and decimal mark follow the case.
//

import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("Case conventions (owner 2026-12-18)")
struct CaseConventionsTests {

    /// 18 December 2026, noon UTC (day and month both two digits, so the order is unambiguous).
    private let day: Date = {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 18; c.hour = 12
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: c)!
    }()
    private let utc = TimeZone(identifier: "UTC")!

    @Test("India: English + IN → en_IN, lakh grouping, day before month, A4")
    func india() {
        let l = CaseConventions.locale(language: "en", country: "IN")
        #expect(l.language.languageCode?.identifier == "en" && l.region?.identifier == "IN")
        #expect(CaseConventions.number(100_000, currency: "INR", locale: l) == "1,00,000.00")
        #expect(CaseConventions.number(Decimal(string: "1234567.125")!, currency: "INR", locale: l) == "12,34,567.125", "never rounded")
        #expect(CaseConventions.money(100_000, currency: "INR", locale: l) == "₹1,00,000.00")
        let d = CaseConventions.date(day, date: .numeric, locale: l, timeZone: utc)
        #expect(d.hasPrefix("18") && d.contains("12") && d.contains("2026"), "dd/MM/yyyy: \(d)")
        #expect(CaseConventions.paper(country: "IN") == .a4)
        #expect(CaseConventions.measurementSystem(l) == .metric)
    }

    @Test("United States: month before day, Letter, US measurement")
    func unitedStates() {
        let l = CaseConventions.locale(language: "en", country: "US")
        #expect(l.region?.identifier == "US")
        let d = CaseConventions.date(day, date: .numeric, locale: l, timeZone: utc)
        #expect(d.hasPrefix("12") && d.contains("18"), "MM/dd/yyyy: \(d)")
        #expect(CaseConventions.number(1_234_567, currency: "USD", locale: l) == "1,234,567.00")
        #expect(CaseConventions.number(-1500, currency: "USD", locale: l) == "-1,500.00")
        #expect(CaseConventions.paper(country: "US") == .letter)
        #expect(CaseConventions.paper(country: "CA") == .letter && CaseConventions.paper(country: "MX") == .letter
                && CaseConventions.paper(country: "PH") == .letter && CaseConventions.paper(country: "PR") == .letter)
        #expect(CaseConventions.measurementSystem(l) == .us)
    }

    @Test("Germany: 1.000,00 and A4")
    func germany() {
        let l = CaseConventions.locale(language: "de", country: "DE")
        #expect(CaseConventions.number(1000, currency: "EUR", locale: l) == "1.000,00")
        #expect(CaseConventions.number(Decimal(string: "1.5")!, currency: "KWD", locale: l) == "1,500", "the currency's own three decimals")
        #expect(CaseConventions.money(1000, currency: "EUR", locale: l).contains("1.000,00"))
        #expect(CaseConventions.money(1000, currency: "EUR", locale: l).contains("€"))
        #expect(CaseConventions.paper(country: "DE") == .a4)
        let d = CaseConventions.date(day, date: .numeric, locale: l, timeZone: utc)
        #expect(d.hasPrefix("18"), "day first: \(d)")
    }

    @Test("Japan: year first, yen with no decimals")
    func japan() {
        let l = CaseConventions.locale(language: "ja", country: "JP")
        #expect(l.region?.identifier == "JP")
        #expect(CaseConventions.number(1_234_567, currency: "JPY", locale: l) == "1,234,567")
        let d = CaseConventions.date(day, date: .numeric, locale: l, timeZone: utc)
        #expect(d.hasPrefix("2026"), "year first: \(d)")
        #expect(CaseConventions.paper(country: "JP") == .a4)
        #expect(l.calendar.identifier == .gregorian)
    }

    @Test("Brazil: Portuguese (Brazil) + BR → 1.234,50, A4")
    func brazil() {
        let l = CaseConventions.locale(language: "pt-BR", country: "BR")
        #expect(l.region?.identifier == "BR" && l.language.languageCode?.identifier == "pt")
        #expect(CaseConventions.number(Decimal(string: "1234.5")!, currency: "BRL", locale: l) == "1.234,50")
        #expect(CaseConventions.paper(country: "BR") == .a4)
        let d = CaseConventions.date(day, date: .numeric, locale: l, timeZone: utc)
        #expect(d.hasPrefix("18"), "day first: \(d)")
    }

    @Test("The display language keeps its own language; only the region is the case's (French + Canada → fr_CA)")
    func languageIndependentOfCountry() {
        let l = CaseConventions.locale(language: "fr", country: "CA")
        #expect(l.language.languageCode?.identifier == "fr" && l.region?.identifier == "CA")
        let zh = CaseConventions.locale(language: "zh-Hant", country: "TW")
        #expect(zh.language.script?.identifier == "Hant" && zh.region?.identifier == "TW")
    }

    @Test("A case with no country keeps the device's locale, unchanged; paper is not decided")
    func unspecifiedKeepsDevice() {
        let device = Locale(identifier: "en_GB")
        let values: [String?] = [CaseCountry.unspecified, CaseCountry.international, "", "not a code", "in", nil]
        for c in values {
            #expect(CaseConventions.locale(language: "fr", country: c, device: device) == device)
            #expect(CaseConventions.caseLocale(language: "fr", country: c) == nil)
            #expect(CaseConventions.paper(country: c) == nil)
        }
    }

    @Test("An amount keeps its own currency: INR in a US case shows ₹ in US grouping, never converted")
    func ownCurrencyKept() {
        let us = CaseConventions.locale(language: "en", country: "US")
        let s = CaseConventions.money(100_000, currency: "INR", locale: us)
        #expect(s == "₹100,000.00")
        #expect(!s.contains("$") && !s.contains("1,00,000"))
        // No currency stated (or a bare "$"): no sign is invented.
        #expect(CaseConventions.money(1000, currency: "", locale: us) == "1,000", "no stated currency: the digits stored, no assumed decimals")
        #expect(CaseConventions.money(1000, currency: "$", locale: us) == "1,000")
    }

    @Test("FAMoney: nil locale is the fixed form, unchanged; a locale gives the case's grouping")
    func faMoneyOverload() {
        #expect(FAMoney.format(100_000, currency: "INR", locale: nil) == FAMoney.format(100_000, currency: "INR"))
        #expect(FAMoney.format(100_000, currency: "INR", locale: nil) == "100,000.00")
        #expect(FAMoney.format(100_000, currency: "INR", locale: CaseConventions.locale(language: "en", country: "IN")) == "1,00,000.00")
    }
}
