//
//  BalanceShortfallCheck.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E04 (P0) — show the calculation behind a consequential money answer. When a question asks how much
//  is missing / short from an account and the AI's conclusion states a shortfall, the app reads the account's own balance
//  lines by date from the case's statements and does the arithmetic itself:
//    * a shortfall figure is tied to a balance line only when it is EXACTLY a figure of the conclusion minus that line's
//      balance (the comparison basis), and that basis is written in the case's documents;
//    * the comparison date is the date the question names (the last balance on or before it), else the account's last
//      balance — never an earlier period chosen by the reader;
//    * a definitive shortfall needs an account, a currency, the basis, the date and the statement lines behind it;
//    * a shortfall the conclusion states WITHOUT its own date that differs from the arithmetic at the comparison date is a
//      conflict: the conclusion is withheld, and the periods are shown with every line's source so the person can check them;
//    * an undated question over periods that differ shows each period separately.
//  Money that came in later stays a separate matter (its source and purpose need their own check); a balance difference
//  alone does not establish a loss or who is responsible. Mechanical: no case-specific words, figures or files.
//

import Foundation

nonisolated enum BalanceShortfallCheck {
    typealias Passage = VerifiedAnswerComposer.Passage

    /// A calendar day, ordered.
    struct Day: Hashable, Comparable {
        let year: Int, month: Int, day: Int
        static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
        var text: String { String(format: "%02d/%02d/%04d", day, month, year) }
    }

    /// One balance line of a statement.
    struct Row: Equatable {
        let day: Day
        let balance: Decimal
        /// The line as the document writes it (the citation's snippet).
        let line: String
        let passage: Int
    }

    /// One account's balances by date, from one statement.
    struct Series: Equatable {
        let account: String?
        let currency: String?
        let fileName: String?
        let rows: [Row]
    }

    struct Result: Equatable {
        /// Why the conclusion is withheld (nil: no conflict).
        var conflict: String?
        /// The calculation, period by period, each line with its source (empty: nothing to show).
        var lines: [String]
        /// The statement lines shown, to cite.
        var cited: [Row]
    }

    static let label = "The app's balance check (each balance from the account's statement line, computed on this Mac):"

    /// The question asks how much is missing or short.
    static func asksShortfall(_ question: String) -> Bool {
        question.range(of: #"\b(missing|shortfall|short\s+(?:of|by)|deficit|gap|unaccounted|how\s+much\s+(?:is|was)\s+short)\b"#,
                       options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Reading statements

    static let datePrefix = try? NSRegularExpression(
        pattern: #"^\s*(\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\d{4}-\d{2}-\d{2}|\d{1,2}\s+[A-Za-z]{3,9}\.?,?\s+\d{4})"#)

    /// The day a cell or a line starts with, in its document's date order.
    static func leadingDay(_ s: String, dayFirst: Bool?) -> (day: Day, length: Int)? {
        guard let re = datePrefix else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let token = ns.substring(with: m.range(at: 1))
        guard let d = VerifiedAnswerComposer.values(in: token).dates.first else { return nil }
        let r = DateOrder.resolved(d, dayFirst: dayFirst)
        guard let y = r.year, let day = r.day else { return nil }
        return (Day(year: y < 100 ? 2000 + y : y, month: r.month, day: day), m.range.location + m.range.length)
    }

    static func number(_ s: String) -> Decimal? {
        let t = s.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"^[^\d\-(]+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[^\d)]+$"#, with: "", options: .regularExpression)
        guard t.range(of: #"\d"#, options: .regularExpression) != nil else { return nil }
        let negative = t.hasPrefix("-") || t.hasPrefix("(")
        let digits = t.replacingOccurrences(of: #"[()\-]"#, with: "", options: .regularExpression)
        guard let v = CaseAgent.parseNumber(digits) else { return nil }
        return negative ? -v : v
    }

    static func statedAccount(_ text: String) -> String? {
        let pattern = #"(?im)^\s*(?:account(?:\s+(?:name|number|no\.?|holder|title))?|iban|a/c(?:\s*no\.?)?)\s*[:#]\s*(.+?)\s*$"#
        guard let r = text.range(of: pattern, options: .regularExpression) else { return nil }
        let line = String(text[r])
        guard let colon = line.firstIndex(where: { $0 == ":" || $0 == "#" }) else { return nil }
        let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? nil : v
    }

    static func statedCurrency(header: String, text: String) -> String? {
        let codes = #"\b([A-Z]{3})\b"#
        if let r = header.range(of: #"(?i)balance[^\n,|]*?\(?\b([A-Z]{3})\b\)?"#, options: .regularExpression),
           let c = String(header[r]).range(of: codes, options: .regularExpression),
           CaseAgent.isoCodes.contains(String(String(header[r])[c])) {
            return String(String(header[r])[c])
        }
        if let r = text.range(of: #"(?im)^\s*currency\s*:\s*([A-Z]{3})\b"#, options: .regularExpression),
           let c = String(text[r]).range(of: codes, options: [.regularExpression, .backwards]) {
            return String(String(text[r])[c])
        }
        return nil
    }

    /// The balance series of one passage: a header naming a balance column, then dated lines whose balance sits under it
    /// (fixed columns) or in its cell (comma-separated). A line whose last figure ends before the balance column is not a
    /// balance (a debit or credit only). Several lines on one day: the day's last balance.
    static func series(_ p: Passage, index: Int) -> Series? {
        let lines = p.text.components(separatedBy: .newlines)
        guard let h = lines.firstIndex(where: { isHeader($0) }) else { return nil }
        let header = lines[h]
        let dayFirst = DateOrder.dayFirst(p.text)
        var rows: [Row] = []
        if header.contains(",") {
            let cells = header.components(separatedBy: ",")
            guard let b = cells.firstIndex(where: { $0.range(of: "balance", options: .caseInsensitive) != nil }) else { return nil }
            for line in lines[(h + 1)...] {
                let c = line.components(separatedBy: ",")
                guard c.count == cells.count, let dayCell = c.firstIndex(where: { leadingDay($0, dayFirst: dayFirst) != nil }),
                      let day = leadingDay(c[dayCell], dayFirst: dayFirst)?.day, let v = number(c[b]) else { continue }
                rows.append(Row(day: day, balance: v, line: line.trimmingCharacters(in: .whitespaces), passage: index))
            }
        } else {
            guard let col = header.range(of: "balance", options: .caseInsensitive) else { return nil }
            let start = header.distance(from: header.startIndex, to: col.lowerBound)
            // Columns kept (two or more spaces between headings): a figure ending under the balance heading is a balance.
            let aligned = header.range(of: #"\S {2,}\S"#, options: .regularExpression) != nil
            var previous: Decimal?
            for line in lines[(h + 1)...] {
                guard let lead = leadingDay(line, dayFirst: dayFirst) else { continue }
                let rest = String(line.dropFirst(lead.length))
                let figures = amounts(rest)
                guard let last = figures.last else { continue }
                let underHeading = aligned && last.end + lead.length > start
                // Spacing lost (one space everywhere): the last figure is the balance when the line is a balance line, or
                // when the line's other figure moves the previous balance to it exactly (the running balance agrees).
                let balanceLine = figures.count == 1 && rest.range(of: Self.balanceWords, options: [.regularExpression, .caseInsensitive]) != nil
                let runs = previous.map { p in figures.dropLast().contains { p - $0.value == last.value || p + $0.value == last.value } } ?? (figures.count >= 2)
                guard underHeading || balanceLine || runs else { continue }
                previous = last.value
                rows.append(Row(day: lead.day, balance: last.value, line: line.trimmingCharacters(in: .whitespaces), passage: index))
            }
        }
        var byDay: [Day: Row] = [:]
        for r in rows { byDay[r.day] = r }
        let ordered = byDay.values.sorted { $0.day < $1.day }
        guard !ordered.isEmpty else { return nil }
        return Series(account: statedAccount(p.text), currency: statedCurrency(header: header, text: p.text),
                      fileName: p.fileName, rows: ordered)
    }

    static let balanceWords = #"\b(balance|brought forward|carried forward|b/f|c/f|opening|closing)\b"#

    /// The figures of a line (after its date), each with where it ends: digits with their grouping and decimals, a sign or
    /// brackets; a reference code ("VQ-REL-01") or a date is not a figure.
    static func amounts(_ s: String) -> [(value: Decimal, end: Int)] {
        guard let re = try? NSRegularExpression(pattern: #"(?<![\w/.-])[-(]?\d{1,3}(?:[,.']\d{3})*(?:[.,]\d{1,2})?\)?(?![\w/-])|(?<![\w/.-])[-(]?\d+(?:[.,]\d{1,2})?\)?(?![\w/-])"#)
        else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            number(ns.substring(with: m.range)).map { ($0, m.range.location + m.range.length) }
        }
    }

    static func isHeader(_ line: String) -> Bool {
        guard line.range(of: #"(?i)\bbalance\b"#, options: .regularExpression) != nil else { return false }
        return line.range(of: #"(?i)\b(date|debit|credit|amount|narrative|description|details|receipt|payment|paid|withdrawals?|deposits?|money)\b"#,
                          options: .regularExpression) != nil
    }

    // MARK: The check

    /// Every figure the case's documents write (bare numbers and amounts with a scale), to support a comparison basis.
    static func writtenFigures(_ passages: [Passage]) -> Set<Decimal> {
        var out = Set<Decimal>()
        for p in passages {
            for a in CaseAgent.amounts(in: p.text) { out.insert(a.value) }
            let ns = p.text as NSString
            guard let re = try? NSRegularExpression(pattern: #"\d[\d,.']*\d|\d"#) else { continue }
            for m in re.matches(in: p.text, range: NSRange(location: 0, length: ns.length)) {
                if let v = CaseAgent.parseNumber(ns.substring(with: m.range)) { out.insert(v) }
            }
        }
        return out
    }

    /// Whether the clause of `conclusion` holding `range` names a date of its own (the figure is a dated period).
    static func dated(_ conclusion: String, _ range: Range<String.Index>) -> Bool {
        let stops = CharacterSet(charactersIn: ".;:!?\n")
        var lo = range.lowerBound, hi = range.upperBound
        while lo > conclusion.startIndex {
            let prev = conclusion.index(before: lo)
            let ch = conclusion[prev]
            let next = lo < conclusion.endIndex ? conclusion[lo] : " "
            if ch.unicodeScalars.allSatisfy(stops.contains) && (next == " " || next == "\n") { break }
            lo = prev
        }
        while hi < conclusion.endIndex {
            let ch = conclusion[hi]
            let after = conclusion.index(after: hi)
            let next = after < conclusion.endIndex ? conclusion[after] : " "
            if ch.unicodeScalars.allSatisfy(stops.contains) && (next == " " || next == "\n") { break }
            hi = after
        }
        let clause = String(conclusion[lo..<hi])
        if !VerifiedAnswerComposer.values(in: clause).dates.isEmpty { return true }
        return clause.range(of: #"(?i)\b(?:end of|month[- ]end|as at|as of)\b"#, options: .regularExpression) != nil
    }

    /// The question's own date (nil: none).
    static func questionDay(_ question: String, near rows: [Row]) -> (month: Int, day: Int?, year: Int?)? {
        guard let d = VerifiedAnswerComposer.values(in: question).dates.first else { return nil }
        let r = DateOrder.resolved(d, dayFirst: DateOrder.dayFirst(question) ?? true)
        return (r.month, r.day, r.year ?? rows.last?.day.year)
    }

    static func check(question: String, conclusion: String, passages: [Passage]) -> Result? {
        guard asksShortfall(question), !conclusion.isEmpty else { return nil }
        let figures = CaseAgent.amounts(in: conclusion)
        guard figures.count >= 2 else { return nil }
        let written = writtenFigures(passages)
        let all = passages.enumerated().compactMap { series($0.element, index: $0.offset) }
        // Links: a conclusion figure S that is exactly another conclusion figure X (written in the documents) minus a balance.
        struct Link { let series: Int; let basis: Decimal; let shortfall: CaseAgent.Amount; let rows: [Row] }
        var links: [Link] = []
        for (si, s) in all.enumerated() {
            for x in figures where written.contains(x.value) {
                for f in figures where f.value > 0 && f.value != x.value {
                    let rows = s.rows.filter { x.value - $0.balance == f.value }
                    if !rows.isEmpty { links.append(Link(series: si, basis: x.value, shortfall: f, rows: rows)) }
                }
            }
        }
        guard !links.isEmpty else { return nil }
        // The account: one with its name and currency stated wins over an unlabelled ledger of the same figures; then the one
        // whose balances give more of the conclusion's figures (an unrelated account matching one figure by chance loses).
        var reach: [Int: Int] = [:]
        for l in links { reach[l.series, default: 0] += 1 }
        func labelled(_ i: Int) -> Int { all[i].account != nil && all[i].currency != nil ? 0 : 1 }
        let ranked = links.sorted { a, b in
            (labelled(a.series), -(reach[a.series] ?? 0), a.series) < (labelled(b.series), -(reach[b.series] ?? 0), b.series)
        }
        let best = ranked[0]
        let s = all[best.series], basis = best.basis
        let mine = links.filter { $0.series == best.series && $0.basis == basis }
        // The comparison date: the question's own (the last balance on or before it), else the account's last balance.
        var compare = s.rows[s.rows.count - 1]
        let asked = questionDay(question, near: s.rows)
        if let q = asked {
            let limit = Day(year: q.year ?? compare.day.year, month: q.month, day: q.day ?? 31)
            guard let r = s.rows.last(where: { $0.day <= limit }) else { return nil }
            compare = r
        }
        let gap = basis - compare.balance
        // A shortfall stated without its own date that is not the arithmetic at the comparison date: a conflict.
        var conflicting: [Link] = []
        for l in mine where l.shortfall.value != gap {
            guard let r = conclusion.range(of: l.shortfall.text) else { continue }
            if !dated(conclusion, r) { conflicting.append(l) }
        }
        let periodsDiffer = Set(s.rows.filter { $0.day >= (mine.flatMap(\.rows).map(\.day).min() ?? compare.day) }
            .map { basis - $0.balance }).count > 1
        let unlabelled = s.account == nil || s.currency == nil
        guard !conflicting.isEmpty || (asked == nil && periodsDiffer) || unlabelled else { return nil }
        let cur = s.currency
        func money(_ v: Decimal) -> String { CaseAgent.format(v, cur) }
        let source = s.fileName.map { " — " + $0 } ?? ""
        var lines: [String] = []
        let account = s.account ?? "the account (its name is not stated in the statement)"
        lines.append("Account: \(account)" + (cur.map { " (\($0))" } ?? " (currency not stated)") + source
                     + "; compared with \(money(basis)), the figure the conclusion compares with.")
        for r in s.rows {
            let d = basis - r.balance
            let rel = d > 0 ? "\(money(d)) below" : d < 0 ? "\(money(-d)) above" : "equal to"
            lines.append("\(r.day.text): balance \(money(r.balance)) — \(rel) \(money(basis)). “\(r.line.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression))”")
        }
        let atCompare = gap > 0 ? "\(money(gap)) below" : gap < 0 ? "\(money(-gap)) above" : "equal to"
        var summary = "At \(compare.day.text) the account was \(atCompare) \(money(basis))."
        let earlier = mine.flatMap(\.rows).filter { $0.day < compare.day && basis - $0.balance != gap }.max { $0.day < $1.day }
        if let e = earlier {
            summary += " At \(e.day.text) it was \(money(basis - e.balance)) below."
            let rises = s.rows.enumerated().filter { i, r in
                i > 0 && r.day > e.day && r.day <= compare.day && r.balance > s.rows[i - 1].balance
            }.map { i, r in "\(r.day.text) (+\(money(r.balance - s.rows[i - 1].balance)))" }
            if !rises.isEmpty {
                summary += " Money received after \(e.day.text) — " + rises.joined(separator: ", ")
                    + " — needs separate verification of where it came from and what it was for."
            }
        }
        lines.append(summary)
        lines.append("A balance difference alone does not establish a loss, or who is responsible for it.")
        var missing: [String] = []
        if s.account == nil { missing.append("the account") }
        if cur == nil { missing.append("the currency") }
        if !missing.isEmpty {
            lines.append("Not a definitive shortfall: the statement does not state " + missing.joined(separator: " or ") + ".")
        }
        var why: String?
        if let c = conflicting.first {
            why = "its shortfall figure \(c.shortfall.text) is the difference at an earlier date, not the account's balance at "
                + "\(compare.day.text) (\(money(gap)) below \(money(basis))); the calculation and the statement lines are shown below"
        } else if !missing.isEmpty, mine.contains(where: { l in conclusion.range(of: l.shortfall.text).map { !dated(conclusion, $0) } ?? false }) {
            why = "it states a shortfall without " + missing.joined(separator: " or ") + " in the statement it is computed from"
        }
        return Result(conflict: why, lines: lines, cited: s.rows)
    }
}
