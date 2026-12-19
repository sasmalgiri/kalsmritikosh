//
//  CaseConventions.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner request 2026-12-18 ("each country should have its own local idioms and naming so they feel it's their regular
//  environment"; the owner chose: every country gets its local date, number, currency and paper conventions) — the
//  formatting conventions of a CASE, from its recorded country (Language and Country instructions 2026-12-10: the country
//  is chosen per case, independent of the display language, never inferred from IP, GPS or currency).
//
//  • The formatting locale of a case = the display language with the case's country as its region ("en" + India →
//    en_IN: 18/12/2026, 1,00,000.00; "fr" + Canada → fr_CA; "en" + US → en_US). A case with no country (international,
//    unspecified, legacy) keeps the person's own device locale, unchanged.
//  • Paper: US Letter where it is the norm, A4 everywhere else. Foundation has no paper API (Locale.Region and the
//    measurement system say nothing about paper), so the Letter countries are listed here.
//  • Measurement system: the locale's own.
//
//  Display only. A stored value is never changed: an amount keeps its own currency (an INR amount in a US case shows ₹ in
//  US grouping, never converted), its exact digits (nothing is rounded away) and Latin digits; a date keeps its stored
//  instant and time zone. Pure value code; no I/O.
//

import Foundation

public nonisolated enum CaseConventions {

    // MARK: Locale

    /// The formatting locale of a case: `language` (the display language identifier: "en", "fr", "pt-BR", "zh-Hans" …)
    /// with the case's country as its region, in the Gregorian calendar (the calendar the evidence is dated in). A case
    /// with no ISO country ("international", "unspecified", empty, legacy) gives nil.
    public static func caseLocale(language: String, country: String?) -> Locale? {
        guard let country, CaseCountry.isISOCode(country) else { return nil }
        let lang = language.trimmingCharacters(in: .whitespacesAndNewlines)
        var c = Locale.Components(identifier: lang.isEmpty ? "en" : lang)
        // The language's own region (en_IN, fr_CA, pt_BR), not a region override (en@rg=inzzzz): the same formatting, and
        // the identifier a person and a log can read.
        c.languageComponents.region = Locale.Region(country)
        c.calendar = .gregorian
        return Locale(components: c)
    }

    /// The formatting locale of a case; the person's own device locale, unchanged, when the case names no country.
    public static func locale(language: String, country: String?, device: Locale = .autoupdatingCurrent) -> Locale {
        caseLocale(language: language, country: country) ?? device
    }

    // MARK: Paper and measurement

    /// The paper a document is laid out on.
    public enum Paper: String, Sendable, CaseIterable {
        case letter, a4
    }

    /// The countries and territories where US Letter is the norm (ISO 3166-1 alpha-2). Foundation has no paper API, so this
    /// is hard-coded. Source: the Unicode CLDR supplemental data, `paperSize type="US-Letter"` (BZ CA CL CO CR GT MX NI PA
    /// PH PR SV US VE), plus the Dominican Republic, which the app listed before (love programme L3) and where Letter is in
    /// common use. Everywhere else, India included, uses A4.
    public static let letterPaperCountries: Set<String> = ["US", "PR", "CA", "MX", "PH", "CL", "CO", "VE", "GT", "CR", "PA", "SV", "DO", "NI", "BZ"]

    /// The paper of a country (ISO code); nil for "international", "unspecified" or anything that is not a code.
    public static func paper(country: String?) -> Paper? {
        guard let country, CaseCountry.isISOCode(country) else { return nil }
        return letterPaperCountries.contains(country) ? .letter : .a4
    }

    /// The measurement system of a locale (metric, US, UK).
    public static func measurementSystem(_ locale: Locale) -> Locale.MeasurementSystem {
        locale.measurementSystem
    }

    // MARK: Dates

    /// A date in `locale`'s conventions (order, separators, month names), in `timeZone` (the reader's by default, as
    /// the screens already show it). The stored instant is never changed.
    public static func date(_ d: Date, date: Date.FormatStyle.DateStyle = .abbreviated, time: Date.FormatStyle.TimeStyle = .omitted,
                            locale: Locale, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        d.formatted(Date.FormatStyle(date: date, time: time, locale: locale, calendar: locale.calendar, timeZone: timeZone))
    }

    // MARK: Numbers and money

    /// How `locale` writes a number: grouping separator, decimal mark, the first group's size, the later groups' size
    /// (2 for the Indian lakh/crore grouping) and whether a four-digit number is grouped at all (Spanish writes "1000").
    struct NumberShape: Equatable {
        var grouping: String
        var decimal: String
        var primary: Int
        var secondary: Int
        var groupsFourDigits: Bool
    }

    static func numberShape(_ locale: Locale) -> NumberShape {
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .decimal; f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        let sep = f.groupingSeparator ?? ","
        let dec = f.decimalSeparator ?? "."
        var primary = 3, secondary = 3
        // The group sizes as the locale actually writes a ten-digit number ("1,23,45,67,890" → 3, then 2).
        if !sep.isEmpty, let sample = f.string(from: 1_234_567_890) {
            let groups = sample.components(separatedBy: sep).map { $0.filter(\.isNumber).count }
            if groups.count >= 2, let last = groups.last, last > 0 { primary = last }
            if groups.count >= 3, groups[groups.count - 2] > 0 { secondary = groups[groups.count - 2] }
            else { secondary = primary }
        }
        let four = f.string(from: 1000).map { sep.isEmpty ? false : $0.contains(sep) } ?? true
        return NumberShape(grouping: sep, decimal: dec, primary: primary, secondary: secondary, groupsFourDigits: four)
    }

    /// An exact amount in `locale`'s grouping and decimal mark, at its currency's own precision (FAMoney.minorUnits:
    /// JPY 0, INR 2, KWD 3) and with MORE digits only when the stored amount has them — built from the Decimal's own
    /// digits (no Double, no formatter rounding). Latin digits. No currency sign (callers name the currency).
    public static func number(_ d: Decimal, currency: String, locale: Locale) -> String {
        let plain = NSDecimalNumber(decimal: d).stringValue.replacingOccurrences(of: "-", with: "")
        let parts = plain.split(separator: ".", omittingEmptySubsequences: false)
        let whole = String(parts.first ?? "0")
        var fraction = parts.count > 1 ? String(parts[1]) : ""
        let digits = FAMoney.minorUnits(currency) ?? 0
        if fraction.count < digits { fraction += String(repeating: "0", count: digits - fraction.count) }
        let shape = numberShape(locale)
        let body = group(whole, shape) + (fraction.isEmpty ? "" : shape.decimal + fraction)
        return (d < 0 ? "-" : "") + body
    }

    static func group(_ whole: String, _ shape: NumberShape) -> String {
        guard !shape.grouping.isEmpty, whole.count > shape.primary, shape.primary > 0 else { return whole }
        if whole.count == 4 && !shape.groupsFourDigits { return whole }
        var chars = Array(whole)
        var out: [String] = []
        let head = chars.suffix(shape.primary)
        out.append(String(head))
        chars.removeLast(shape.primary)
        let size = max(1, shape.secondary)
        while !chars.isEmpty {
            let take = min(size, chars.count)
            out.append(String(chars.suffix(take)))
            chars.removeLast(take)
        }
        return out.reversed().joined(separator: shape.grouping)
    }

    /// An exact amount with its OWN currency's sign, placed as `locale` places it ("₹1,00,000.00" in an Indian case,
    /// "₹100,000.00" in a US case, "1.000,00 €" in a German one). Never converted. An amount whose currency is not stated
    /// (or is not an ISO code, such as a bare "$") gets no sign: the number alone.
    public static func money(_ d: Decimal, currency: String, locale: Locale) -> String {
        let n = number(d.magnitude, currency: currency, locale: locale)
        let minus = d < 0 ? "-" : ""
        guard currency.count == 3, currency.unicodeScalars.allSatisfy({ $0.isASCII && CharacterSet.uppercaseLetters.contains($0) }) else {
            return minus + n
        }
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .currency; f.currencyCode = currency
        f.minimumFractionDigits = 0; f.maximumFractionDigits = 0
        // The sign's place: the locale's pattern for "1" in this currency, with the exact figure put in place of the 1.
        guard let template = f.string(from: 1), template.filter({ $0 == "1" }).count == 1, let one = template.firstIndex(of: "1") else {
            return minus + currency + " " + n
        }
        return minus + template.replacingCharacters(in: one...one, with: n)
    }
}
