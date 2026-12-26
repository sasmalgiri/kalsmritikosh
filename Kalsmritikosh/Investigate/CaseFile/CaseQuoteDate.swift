//
//  CaseQuoteDate.swift
//  Kalsmritikosh
//
//  Nine-persona run 2026-12-19, defect D3 (owner approved 2026-12-20) — 103 of 125 auto-filled chronology rows had no date
//  although their quotes stated one ("05/03/2026 Mandate agreed…", "Date of loss (per caller): 02/03/2026"). Auto-fill read
//  the AI's date wording through DateGrammar, which knows month names and ISO dates only: every numeric date, every
//  year-only date and every month-and-year date was dropped.
//
//  This reads the date a QUOTE states, and only that:
//  • day, month and year in any of the forms the answer check reads (VerifiedAnswerComposer.values): 05/03/2026,
//    05.03.2026, 2026-03-05, "12 March 2026", "March 11, 2019", "Tue, 03 Mar 2026 10:12:00 +0800";
//  • a numeric date whose two parts can both be a month (05/03/2026) is read in the order the quote itself, then its
//    document, then the case's country establishes; with none of them it is ambiguous and left undated;
//  • an e-mail header date keeps its sender's offset (the calendar day and time the sender wrote, never the Mac's);
//  • a month and year, or a year alone (only when the AI's date wording is that year and the quote holds it), at that
//    precision;
//  • the AI's date wording (always words of the quote) chooses among several dates of one quote; it never adds one.
//  Nothing is invented: no year is supplied for "February 3", no order is assumed for an ambiguous date, no day for a month.
//  Pure value code; no I/O.
//

import Foundation

public nonisolated enum CaseQuoteDate {

    /// The order of a numeric date's first two parts.
    public enum NumericOrder: String, Sendable, Equatable {
        case dayFirst, monthFirst
    }

    /// The date a quote states.
    public struct Stated: Sendable, Equatable {
        public var date: Date
        public var precision: DatePrecision
        /// The sender's own zone (an e-mail header's offset), when the quote states one.
        public var timeZoneID: String?
        public var qualifier: CaseTimeQualifier?
    }

    // MARK: Numeric order

    /// The numeric date order of a country's own convention (ISO code): day first in India, Singapore, the UK, Germany,
    /// Australia; month first in the United States and the Philippines; nil where the convention is year first or mixed
    /// (Canada, Japan, China) or the case names no country.
    public static func numericOrder(country: String?) -> NumericOrder? {
        guard let country, CaseCountry.isISOCode(country) else { return nil }
        let pattern = DateFormatter.dateFormat(fromTemplate: "ddMMyyyy", options: 0, locale: Locale(identifier: "en_" + country)) ?? ""
        guard let d = pattern.firstIndex(of: "d"), let m = pattern.firstIndex(of: "M") else { return nil }
        if let y = pattern.firstIndex(of: "y"), y < d, y < m { return nil }
        return d < m ? .dayFirst : .monthFirst
    }

    private static let numericRx = try? NSRegularExpression(pattern: #"(?<![\d./-])(\d{1,2})([/.-])(\d{1,2})\2(\d{4}|\d{2})(?![\d])"#)

    /// The order a text's own numeric dates establish: a first part over 12 is a day (day first), a second part over 12 is a
    /// day (month first). Nil when it has neither, or both.
    public static func numericOrder(evidence text: String) -> NumericOrder? {
        guard let rx = numericRx, text.contains(where: \.isNumber) else { return nil }
        let ns = text as NSString
        var dayFirst = false, monthFirst = false
        for m in rx.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let a = Int(ns.substring(with: m.range(at: 1))), let b = Int(ns.substring(with: m.range(at: 3))) else { continue }
            if (13...31).contains(a), (1...12).contains(b) { dayFirst = true }
            if (13...31).contains(b), (1...12).contains(a) { monthFirst = true }
        }
        if dayFirst == monthFirst { return nil }
        return dayFirst ? .dayFirst : .monthFirst
    }

    // MARK: The quote's date

    /// The one date `quote` states (see the file comment). `hint` is the AI's date wording (words of the quote); `order`
    /// the numeric order of the quote's document or the case's country (the quote's own evidence comes first);
    /// `timeZone` the zone a calendar day is placed in.
    public static func stated(quote: String, hint: String? = nil, order: NumericOrder? = nil,
                              timeZone: TimeZone = .current) -> Stated? {
        let quote = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty else { return nil }
        let hint = hint?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        let order = numericOrder(evidence: quote) ?? hint.flatMap { numericOrder(evidence: $0) } ?? order
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone

        let quoteDays = VerifiedAnswerComposer.values(in: quote).dates
        let quoteFull = Set(quoteDays.flatMap { readings($0, order) }.filter(\.isFull))

        // 1. An e-mail header date with its sender's offset ("Thu, 12 Feb 2026 14:30:00 -0500"): that instant, in that zone,
        //    when it is the date meant (the only full date of the quote, or the one the AI's wording names).
        if let header = headerDate(in: quote) {
            let wanted: Set<Reading>
            if let hint { wanted = Set(VerifiedAnswerComposer.values(in: hint).dates.flatMap { readings($0, order) }.filter(\.isFull)) } else { wanted = [] }
            let others = quoteFull.subtracting([header.day])
            if wanted.isEmpty ? others.isEmpty : wanted == [header.day] {
                return Stated(date: header.date, precision: .minute, timeZoneID: header.zone, qualifier: nil)
            }
        }

        let approximate = hint.map(isApproximate) ?? false
        func stated(_ r: Reading) -> Stated? {
            guard let y = r.year else { return nil }
            var c = DateComponents(); c.year = y; c.month = r.month ?? 1; c.day = r.day ?? 1
            guard let date = cal.date(from: c) else { return nil }
            // A day that does not exist (30 February) is not a date.
            let back = cal.dateComponents([.year, .month, .day], from: date)
            guard back.year == y, back.month == c.month, back.day == c.day else { return nil }
            let precision: DatePrecision = r.day != nil ? .day : (r.month != nil ? .month : .year)
            return Stated(date: date, precision: precision, timeZoneID: nil, qualifier: approximate ? .approximate : nil)
        }

        // 2. The AI's wording chooses among the quote's dates (never adds one).
        if let hint {
            let hintDays = VerifiedAnswerComposer.values(in: hint).dates
            let hintFull = Set(hintDays.flatMap { readings($0, order) }.filter(\.isFull))
            if !hintFull.isEmpty {
                let chosen = hintFull.intersection(quoteFull)
                return chosen.count == 1 ? chosen.first.flatMap(stated) : nil
            }
            let hintMonths = Set(hintDays.flatMap { readings($0, order) }.filter(\.isMonth))
            if !hintMonths.isEmpty {
                let quoteMonths = Set(quoteDays.flatMap { readings($0, order) }.filter(\.isMonth))
                let chosen = hintMonths.intersection(quoteMonths)
                return chosen.count == 1 ? chosen.first.flatMap(stated) : nil
            }
            if hintDays.isEmpty, let year = onlyYear(in: hint), years(in: quote).contains(year) {
                return stated(Reading(year: year, month: nil, day: nil))
            }
            if !hintDays.isEmpty { return nil }   // a day without a year ("February 3"): its year is never supplied
        }

        // 3. Otherwise the quote's own date, when it states exactly one.
        if !quoteFull.isEmpty {
            // Every date of the quote must be that one day (a partial date beside it, or a second reading, makes it ambiguous).
            let ambiguous = quoteDays.contains { d in
                let rs = readings(d, order)
                return rs.count != 1 || !rs[0].isFull
            }
            return quoteFull.count == 1 && !ambiguous ? quoteFull.first.flatMap(stated) : nil
        }
        let months = quoteDays.flatMap { readings($0, order) }
        if quoteDays.count == 1, months.count == 1, months[0].isMonth { return stated(months[0]) }
        return nil
    }

    // MARK: - Helpers

    struct Reading: Hashable {
        var year: Int?
        var month: Int?
        var day: Int?
        var isFull: Bool { year != nil && month != nil && day != nil }
        var isMonth: Bool { year != nil && month != nil && day == nil }
    }

    /// The readings of a parsed date in `order` (two for a swappable numeric date in no known order).
    static func readings(_ d: VerifiedAnswerComposer.Day, _ order: NumericOrder?) -> [Reading] {
        let asParsed = Reading(year: d.year, month: d.month, day: d.day)
        guard d.swappable, let day = d.day, (1...12).contains(day), day != d.month else { return [asParsed] }
        let swapped = Reading(year: d.year, month: day, day: d.month)
        // The parser reads a swappable date month first ("05/03/2026" → month 5, day 3).
        switch order {
        case .monthFirst: return [asParsed]
        case .dayFirst: return [swapped]
        case nil: return [asParsed, swapped]
        }
    }

    private static let headerRx = try? NSRegularExpression(
        pattern: #"(?:\b(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*,?\s+)?\b(\d{1,2})\s+(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(?:([+-])(\d{2}):?(\d{2})|\b(gmt|utc|ut|z)\b)"#,
        options: [.caseInsensitive])

    /// An RFC 2822 date with its offset, as an e-mail header writes it: the instant, the sender's zone and the sender's day.
    static func headerDate(in text: String) -> (date: Date, zone: String, day: Reading)? {
        guard let rx = headerRx else { return nil }
        let ns = text as NSString
        guard let m = rx.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
        guard let day = Int(g(1) ?? ""), let month = VerifiedAnswerComposer.monthNumbers[String((g(2) ?? "").lowercased().prefix(3))],
              let year = Int(g(3) ?? ""), let hour = Int(g(4) ?? ""), let minute = Int(g(5) ?? "") else { return nil }
        var offset = 0
        if let sign = g(7), let h = Int(g(8) ?? ""), let mm = Int(g(9) ?? "") {
            guard h <= 14, mm < 60 else { return nil }
            offset = (h * 3600 + mm * 60) * (sign == "-" ? -1 : 1)
        }
        // The zone is stored by its identifier ("GMT-0500"), which must read back as the same zone.
        guard let zone = TimeZone(secondsFromGMT: offset), TimeZone(identifier: zone.identifier)?.secondsFromGMT() == offset else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        var c = DateComponents(); c.year = year; c.month = month; c.day = day; c.hour = hour; c.minute = minute
        c.second = Int(g(6) ?? "") ?? 0
        guard let date = cal.date(from: c), cal.component(.day, from: date) == day else { return nil }
        return (date, zone.identifier, Reading(year: year, month: month, day: day))
    }

    private static let yearRx = try? NSRegularExpression(pattern: #"(?<![\d.,:/$£€₹-])(1[0-9]{3}|20[0-9]{2})(?![\d.,:/%-]\d|\d)"#)

    /// The standalone four-digit years (1000–2099) a text writes.
    static func years(in text: String) -> [Int] {
        guard let rx = yearRx else { return [] }
        let ns = text as NSString
        return rx.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { Int(ns.substring(with: $0.range(at: 1))) }
    }

    /// The year a date wording is, when it is a year alone ("1891", "c. 1891", "in 1891") and names no other number.
    static func onlyYear(in hint: String) -> Int? {
        let ys = years(in: hint)
        guard ys.count == 1 else { return nil }
        let digits = hint.filter(\.isNumber)
        return digits.count == 4 ? ys[0] : nil
    }

    static func isApproximate(_ hint: String) -> Bool {
        hint.range(of: #"(?<![\p{L}])(c\.|ca\.|circa|about|around|approx(?:\.|imately)?|some time|sometime)(?![\p{L}])"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
