//
//  DifferenceClassifier.swift
//  Kalsmritikosh
//
//  Difference classifier (FAIR6 design gap behind most reader errors, owner 2026-11-26). For any comparison the agent
//  makes — the compare tool, the conflicts and cross-document discrepancies of the case picture, the statements of an
//  answer that differ — the app states, exactly and mechanically, which KIND of difference two statements show:
//    (a) rounding — they differ only within the precision each is stated to (or one is a bound the other satisfies);
//    (b) scope — a different period, date range, set of items, currency or units, per-unit vs total, cumulative vs
//        per-period, or each as of its own document's date;
//    (c) corrected / superseded — a later document from the same source restates it and says it corrects it;
//    (d) otherwise a genuine difference — the AI judges.
//  Nothing here understands the case: each kind rests on exact figures, dates, years and fixed marker words, and the
//  reason names them. The AI says which kind each difference is; the app never decides what a difference means.
//

import Foundation

public nonisolated enum DifferenceClassifier {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        case rounding, scope, corrected, wording, genuine

        public var label: String {
            switch self {
            case .rounding: return "rounding"
            case .scope: return "scope"
            case .corrected: return "corrected or superseded"
            case .wording: return "wording"
            case .genuine: return "a genuine difference"
            }
        }
    }

    /// One statement: its text (a quote or a figure as written), and — when known — its document's number, text and file
    /// name (for the document's own date and its source).
    public struct Statement: Sendable, Equatable {
        public let text: String
        public let document: Int?
        public let documentText: String?
        public let fileName: String?
        /// The figure compared, when the statement is the line around one figure (the compare tool): rounding, currency and
        /// units are read from it alone, the period and marker words from the whole line.
        public var figure: String? = nil
        public init(text: String, document: Int? = nil, documentText: String? = nil, fileName: String? = nil, figure: String? = nil) {
            self.text = text; self.document = document; self.documentText = documentText; self.fileName = fileName; self.figure = figure
        }
        var values: String { figure ?? text }
    }

    public struct Result: Sendable, Equatable {
        public let kind: Kind
        public let reason: String
        /// "kind of difference (app, mechanical): scope — different periods (2018; 2019)".
        public var line: String { Self.lead + " " + kind.label + " — " + reason }
        public static let lead = "kind of difference (app, mechanical):"
    }

    /// The instruction the question task and the second look carry.
    public static let instruction = "For each difference between statements or documents, say which kind it is — rounding (only within the "
        + "stated precision), scope (a different period, date range, set of items, currency or units, per-unit vs total, cumulative vs "
        + "per-period, each as of its own date, tax years vs the filing years one later, or more detail in one document — a name where the "
        + "other says only \u{201C}another individual\u{201D}), corrected or superseded (a later document from the same source restates it), "
        + "wording (no figure, date or name differs — the words differ: one charge, one event or one person written two ways is the same "
        + "thing, not a difference), or a genuine difference; the app's compare tool and the \u{201C}kind of difference\u{201D} notes give "
        + "the kind mechanically. Never call a rounding, scope or wording difference a conflict."

    // MARK: - Classifying

    public static func classify(_ a: Statement, _ b: Statement) -> Result {
        if let r = rounding(a.values, b.values) { return r }
        if let r = scope(a, b) { return r }
        let restated = laterRestatement(a, b)
        if let r = corrected(a, b, restated: restated) { return r }
        let what = differingValues(a.values, b.values)
        var notes: [String] = []
        if let partly = partlyRounding(a.values, b.values) { notes.append("partly rounding: " + partly) }
        if let bound = farInsideBound(a.values, b.values) { notes.append(bound) }
        if let restated { notes.append("the later document" + restated.tag + " (" + restated.date + "), from the same source, gives the other "
                                       + "statement; it does not say it corrects the earlier one") }
        // Accuracy E17 (FAIR9 new9-counterfeit q1, new8-campaign q4, 2026-11-29): when NO figure, date or name differs, the
        // app cannot read a difference at all — only the words differ. That is said as such ("wording"), never as "a genuine
        // difference": readers took the old label as a verdict and called one charge written three ways "not established".
        // Two statements naming different people (each a name the other lacks) stay a genuine difference.
        if what.isEmpty, notes.isEmpty {
            let na = distinctNames(VerifiedAnswerComposer.names(in: a.text)), nb = distinctNames(VerifiedAnswerComposer.names(in: b.text))
            let onlyA = na.filter { n in !nb.contains { NameParts.same($0, n) } }, onlyB = nb.filter { n in !na.contains { NameParts.same($0, n) } }
            if !onlyA.isEmpty, !onlyB.isEmpty {
                return Result(kind: .genuine, reason: "different names (" + onlyA.prefix(2).joined(separator: ", ") + " vs " + onlyB.prefix(2).joined(separator: ", ")
                              + "); no rounding, scope or correction explains it mechanically — judge what each document says")
            }
            return Result(kind: .wording, reason: "no figure, date or name differs; the words differ — judge whether both describe one thing "
                          + "(one charge, one event, one person written two ways), which is not a difference")
        }
        return Result(kind: .genuine, reason: (what.isEmpty ? "the wording differs" : what)
                      + (notes.isEmpty ? "" : " (" + notes.joined(separator: "; ") + ")")
                      + "; no rounding, scope or correction explains it mechanically — judge what each document says")
    }

    // MARK: (a) rounding

    /// Every figure of one statement that the other does not state exactly is within rounding of one of the other's (or
    /// within the other's bound), and no date differs.
    static func rounding(_ a: String, _ b: String) -> Result? {
        let xs = CaseAgent.figures(in: a), ys = CaseAgent.figures(in: b)
        guard !xs.isEmpty, !ys.isEmpty else { return nil }
        let xv = Set(xs.map(\.value)), yv = Set(ys.map(\.value))
        let dx = xs.filter { !yv.contains($0.value) }, dy = ys.filter { !xv.contains($0.value) }
        guard !dx.isEmpty || !dy.isEmpty, !datesDiffer(a, b) else { return nil }
        var notes: [String] = []
        func explained(_ f: CaseAgent.StatedFigure, by others: [CaseAgent.StatedFigure]) -> Bool {
            for o in others {
                if let note = sameAmountRounding(f, o) { notes.append("\u{201C}\(f.text)\u{201D} vs \u{201C}\(o.text)\u{201D}: " + note); return true }
                if let note = withinBound(f, o) ?? withinBound(o, f) { notes.append(note); return true }
            }
            return false
        }
        guard dx.allSatisfy({ explained($0, by: dy.isEmpty ? ys : dy) }), dy.allSatisfy({ explained($0, by: dx.isEmpty ? xs : dx) }) else { return nil }
        var seen = Set<String>()
        let shown = notes.filter { seen.insert($0).inserted }
        return Result(kind: .rounding, reason: shown.first ?? "")
    }

    /// G5's rounding note, only for two figures that could be one amount written twice (D10: within a tenth of the larger) —
    /// "approximately $400,000" vs "$350,000" is inside the coarse band but 12.5 % apart: not rounding. Accuracy E1 (FAIR7):
    /// a hedged figure and an exact one within 5 % ("approximately $2.8 million" vs $2,745,226) are rounding too — the hedge
    /// word is looser than the digits' band (`CaseAgent.approximationNote`).
    static func sameAmountRounding(_ x: CaseAgent.StatedFigure, _ y: CaseAgent.StatedFigure) -> String? {
        guard let note = CaseAgent.roundingNote(x, y) else { return nil }
        let larger = max(abs(x.value), abs(y.value)), diff = abs(x.value - y.value)
        return larger > 0 && diff * 10 <= larger ? note : nil
    }

    /// The figure pairs that differ only by rounding when the statements as a whole do not ("“$2 million” vs “$1,985,754”").
    static func partlyRounding(_ a: String, _ b: String) -> String? {
        let xs = CaseAgent.figures(in: a), ys = CaseAgent.figures(in: b)
        let pairs = xs.flatMap { x in ys.compactMap { y in x.value != y.value && sameAmountRounding(x, y) != nil ? "\u{201C}\(x.text)\u{201D} vs \u{201C}\(y.text)\u{201D}" : nil } }
        return pairs.isEmpty ? nil : pairs.prefix(2).joined(separator: ", ")
    }

    /// "“more than £70,000” is a bound and “£123,000” is inside it (consistent with the bound, a different amount)".
    static func farInsideBound(_ a: String, _ b: String) -> String? {
        for x in CaseAgent.figures(in: a) { for y in CaseAgent.figures(in: b) {
            for (bound, other) in [(x, y), (y, x)] {
                guard let kind = bound.bound, other.bound == nil, !CaseAgent.differentCurrencies(bound, other),
                      !CaseAgent.incomparableMeasures(bound, other) else { continue }
                if (kind == "more" && other.value > bound.value) || (kind == "less" && other.value < bound.value) {
                    return "\u{201C}\(bound.text)\u{201D} is a bound and \u{201C}\(other.text)\u{201D} is inside it: consistent with the bound, not the same amount"
                }
            }
        } }
        return nil
    }

    /// "“more than $35,000” is a bound and “$35,170.60” is within it" — `bound` a bound, `other` an exact figure inside it.
    static func withinBound(_ bound: CaseAgent.StatedFigure, _ other: CaseAgent.StatedFigure) -> String? {
        // Two bounds ("more than $100 million", "more than $120 million") are two different statements, never rounding.
        guard let kind = bound.bound, other.bound == nil, !CaseAgent.differentCurrencies(bound, other),
              !CaseAgent.incomparableMeasures(bound, other) else { return nil }
        let inside = (kind == "more" && other.value > bound.value) || (kind == "less" && other.value < bound.value)
        // Inside the bound and close to it (within a tenth): one amount stated as a bound and exactly. Far inside ("more
        // than £70,000" vs £123,000) is consistent but not the same amount — named under a genuine difference instead.
        let larger = max(abs(bound.value), abs(other.value))
        guard inside, larger > 0, abs(bound.value - other.value) * 10 <= larger else { return nil }
        return "\u{201C}\(bound.text)\u{201D} is a bound and \u{201C}\(other.text)\u{201D} is within it"
    }

    // MARK: (b) scope

    static func scope(_ a: Statement, _ b: Statement) -> Result? {
        let xs = CaseAgent.figures(in: a.values), ys = CaseAgent.figures(in: b.values)
        // Currency and units: every pair of figures that differ is in different currencies / units.
        if !xs.isEmpty, !ys.isEmpty {
            let pairs = xs.flatMap { x in ys.compactMap { y in x.value == y.value ? nil : (x, y) } }
            if !pairs.isEmpty, pairs.allSatisfy({ CaseAgent.differentCurrencies($0.0, $0.1) }) {
                return Result(kind: .scope, reason: "different currencies (" + CaseAgent.currencyText(xs[0]) + "; " + CaseAgent.currencyText(ys[0])
                              + "), never compared as one amount")
            }
            if !pairs.isEmpty, pairs.allSatisfy({ CaseAgent.incomparableMeasures($0.0, $0.1) || differentMeasures($0.0, $0.1) }) {
                return Result(kind: .scope, reason: "different units (" + (xs[0].measure ?? "a number") + "; " + (ys[0].measure ?? "a number") + ")")
            }
        }
        // Accuracy E17 (FAIR9 us7-primetime q2): tax years and the filing years one later are one period — a return for tax
        // year N is filed in N+1. Only when one statement says "tax year(s)" and the other speaks of filing.
        let pa = periods(a.text), pb = periods(b.text)
        if !pa.isEmpty, !pb.isEmpty, pa.count == pb.count {
            let shiftedA = Set(pa.map { $0 + 1 }), shiftedB = Set(pb.map { $0 + 1 })
            let taxA = matches(taxYear, a.text), taxB = matches(taxYear, b.text), fileA = matches(filing, a.text), fileB = matches(filing, b.text)
            if (shiftedA == pb && taxA && fileB && !taxB) || (shiftedB == pa && taxB && fileA && !taxA) {
                let (tax, filed) = taxA ? (pa, pb) : (pb, pa)
                return Result(kind: .scope, reason: "tax years vs filing years (tax years " + yearsText(tax) + " are filed in " + yearsText(filed)
                              + " — the same returns, a return for a tax year being filed the next year)")
            }
        }
        // Accuracy E17 (FAIR9 new8-campaign q4): more detail in one statement — a generic placeholder ("another individual",
        // "a co-conspirator", "Individual-1") where the other names the person or the relation ("Fruman's brother").
        if !differ(a.values, b.values) {
            let placeA = marker(placeholder, a.text), placeB = marker(placeholder, b.text)
            if (placeA == nil) != (placeB == nil) {
                let (vague, specific, place) = placeA != nil ? (a, b, placeA ?? "") : (b, a, placeB ?? "")
                let named = distinctNames(VerifiedAnswerComposer.names(in: specific.text)).filter { n in !distinctNames(VerifiedAnswerComposer.names(in: vague.text)).contains { NameParts.same($0, n) } }
                let relation = marker(namedRelation, specific.text)
                if let detail = relation ?? named.first {
                    return Result(kind: .scope, reason: "more detail in one document — \u{201C}" + place + "\u{201D} in one, \u{201C}" + detail
                                  + "\u{201D} in the other: a name or relation where the other says only who in general, not a different person")
                }
            }
        }
        // A period or date range each states, with no year in common.
        if !pa.isEmpty, !pb.isEmpty, pa.isDisjoint(with: pb) {
            return Result(kind: .scope, reason: "different periods (" + yearsText(pa) + "; " + yearsText(pb) + ")")
        }
        if let ra = range(a.text), let rb = range(b.text), ra != rb {
            return Result(kind: .scope, reason: "different date ranges (\u{201C}\(ra)\u{201D}; \u{201C}\(rb)\u{201D})")
        }
        // Per-unit vs total; cumulative vs per-period.
        let perA = matches(perUnit, a.text), perB = matches(perUnit, b.text)
        if perA != perB {
            return Result(kind: .scope, reason: "per-unit vs total (" + (perA ? "the first" : "the second") + " is per unit or per period: \u{201C}"
                          + (marker(perUnit, perA ? a.text : b.text) ?? "") + "\u{201D})")
        }
        let cumA = matches(cumulative, a.text), cumB = matches(cumulative, b.text)
        if cumA != cumB {
            return Result(kind: .scope, reason: "cumulative vs per-period (" + (cumA ? "the first" : "the second") + " is a running total: \u{201C}"
                          + (marker(cumulative, cumA ? a.text : b.text) ?? "") + "\u{201D})")
        }
        // Different sets of named people or companies (each statement names two or more): one list inside the other.
        // Names with particles, honorifics and company suffixes (FAIR6 §9): one person or company per name, matched by
        // NameParts.same ("Carmen Lourdes del Cueto" = "Dr. del Cueto"; "Brock Taylor" ≠ "Jonathan Taylor").
        let na = distinctNames(VerifiedAnswerComposer.names(in: a.text)), nb = distinctNames(VerifiedAnswerComposer.names(in: b.text))
        if na.count >= 2, nb.count >= 2 {
            let extraB = nb.filter { n in !na.contains { NameParts.same($0, n) } }
            let extraA = na.filter { n in !nb.contains { NameParts.same($0, n) } }
            if extraA.isEmpty != extraB.isEmpty {
                let (second, shown) = extraA.isEmpty ? (true, extraB) : (false, extraA)
                return Result(kind: .scope, reason: "different sets of items — " + (second ? "the second" : "the first")
                              + " also names " + shown.prefix(4).joined(separator: ", "))
            }
        }
        // Each as of its own document's date: the documents are dated differently and one speaks of "today", "to date" ….
        // Two running totals ("since 2007", "to date") in documents of different dates are each as of their own date too.
        let bothRunning = cumA && cumB
        if let da = ownDate(a), let db = ownDate(b), da != db, matches(asOf, a.text) || matches(asOf, b.text) || bothRunning {
            return Result(kind: .scope, reason: "each as of its own document's date (" + da + "; " + db + "; \u{201C}"
                          + (marker(asOf, a.text) ?? marker(asOf, b.text) ?? marker(cumulative, a.text) ?? "") + "\u{201D})")
        }
        return nil
    }

    /// Two figures that name different unit words ("knots", "boxes").
    static func differentMeasures(_ x: CaseAgent.StatedFigure, _ y: CaseAgent.StatedFigure) -> Bool {
        guard let a = x.measure, let b = y.measure else { return false }
        return a != b
    }

    static let perUnit = #"(?i)(?<![\p{L}])(?:per\s+(?:unit|item|piece|month|year|annum|day|week|share|person|head|kit|claim|victim|patient|employee|hour)|a\s+(?:month|year|week|day)|monthly|annual(?:ly)?|weekly|daily|hourly)(?![\p{L}])|\d(?:[\d,.]*\d)?(?:\s*(?:million|thousand|lakh|crore|bn|m|k))?\s+(?:each|apiece)(?![\p{L}])|/(?:month|year|day|week|unit|hour)\b"#
    static let cumulative = #"(?i)(?<![\p{L}])(?:to date|so far|thus far|cumulative(?:ly)?|running total|in total|all told|altogether|overall|since\s+(?:\p{L}+\s+){0,4}?(?:(?:19|20)\d{2}|began|begun|started|commenced|inception|start|beginning)|in all)(?![\p{L}])"#
    static let asOf = #"(?i)(?<![\p{L}])(?:today|yesterday|to date|so far|currently|now|as of|this week|this month|this year|at present|to this point)(?![\p{L}])"#
    static let correction = #"(?i)(?<![\p{L}])(?:correct(?:s|ed|ion|ing)?|amend(?:s|ed|ment)?|revis(?:e|es|ed|ion)|updat(?:e|es|ed)|restat(?:e|es|ed|ement)|supersed(?:e|es|ed)|replac(?:e|es|ed)|erratum|errata|previously (?:reported|stated|announced)|earlier (?:reported|stated|release)|instead of)(?![\p{L}])"#
    /// Accuracy E17 — "tax year(s)" and the words of filing a return.
    static let taxYear = #"(?i)(?<![\p{L}])tax\s+years?(?![\p{L}])"#
    static let filing = #"(?i)(?<![\p{L}])(?:fil(?:e|ed|es|ing)s?|submitted|prepared and filed)(?![\p{L}])"#
    /// Accuracy E17 — a generic placeholder for a person or company: "another individual", "an unnamed co-conspirator",
    /// "Individual-1", "Contractor No. 1", "Company A".
    static let placeholder = #"(?i)(?<![\p{L}])(?:(?:another|an|a|one|some|the)\s+(?:(?:unnamed|unidentified|other|second|third|certain)\s+)?(?:individual|person|co-?conspirator|associate|relative|family member|accomplice|intermediary|nominee|third party)s?|(?:another|an|a|one|some|the)\s+(?:unnamed|unidentified|other|certain)\s+(?:company|entity|business|employee|official|firm)|(?:individual|person|company|entity|contractor|co-?conspirator|employee|official|cc)[- ]?(?:no\.?\s*)?(?:\d{1,3}|[A-Z])(?![\p{L}\d]))(?![\p{L}])"#
    /// Accuracy E17 — a named relation: "Fruman's brother", "Parnas's business partner".
    static let namedRelation = #"(?-i:\p{Lu}\p{L}+)(?:['’]s)\s+(?:(?:older|younger|elder|business|former|ex-)\s+)?(?:brother|sister|wife|husband|spouse|son|daughter|father|mother|partner|associate|cousin|nephew|niece|uncle|aunt|friend|girlfriend|boyfriend|fianc[ée]e?|relative|accountant|lawyer|attorney|assistant|driver|employee)(?![\p{L}])"#

    static func matches(_ pattern: String, _ text: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
    static func marker(_ pattern: String, _ text: String) -> String? { text.range(of: pattern, options: .regularExpression).map { String(text[$0]) } }

    /// The years a statement's own period names: years written alone or in its dates, a range's years in full ("2016–2018",
    /// "between 2016 and 2018", "from March 2016 to May 2018").
    static func periods(_ text: String) -> Set<Int> {
        var out = Set<Int>()
        for d in VerifiedAnswerComposer.values(in: text).dates { if let y = d.year { out.insert(y) } }
        let ns = text as NSString
        if let re = try? NSRegularExpression(pattern: #"(?<![\d.,$€£₹])((?:19|20)\d{2})(?![\d,.]\d|\d)"#) {
            for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) { if let y = Int(ns.substring(with: m.range(at: 1))) { out.insert(y) } }
        }
        if let r = range(text), let years = VerifiedAnswerComposer.labelYears(r), years.count == 2, let lo = years.first, let hi = years.last, hi - lo <= 30 {
            for y in lo...hi { out.insert(y) }
        }
        return out
    }

    /// A date range the statement writes ("between 2016 and 2018", "from March 2016 to May 2018", "2016–2018"), or nil.
    static func range(_ text: String) -> String? {
        let month = VerifiedAnswerComposer.monthAlternation
        let point = #"(?:(?:\d{1,2}\s+)?(?:"# + month + #"\s+)?(?:\d{1,2},?\s+)?(?:19|20)\d{2})"#
        let pattern = #"(?i)(?:between\s+"# + point + #"\s+and\s+"# + point + #"|from\s+"# + point + #"\s+(?:to|until|through|till)\s+"# + point
            + #"|(?<!\d)(?:19|20)\d{2}\s*[-–—]\s*(?:(?:19|20)\d{2}|\d{2})(?!\d))"#
        return text.range(of: pattern, options: .regularExpression).map { String(text[$0]) }
    }

    static func yearsText(_ years: Set<Int>) -> String {
        let s = years.sorted()
        guard let lo = s.first, let hi = s.last else { return "" }
        return s.count > 2 && hi - lo + 1 == s.count ? "\(lo)–\(hi)" : s.map(String.init).joined(separator: ", ")
    }

    /// The surname of a name, particles included and joined ("Juan del Cueto" → "delcueto"); honorifics, generational
    /// suffixes and legal forms aside (`NameParts`).
    static func surnameKey(_ name: String) -> String { NameParts.parse(name).surnameKey }

    /// The names of a statement, one per person or company (`NameParts.same`), in first-seen order.
    static func distinctNames(_ names: [String]) -> [String] {
        var out: [String] = []
        for n in names where !out.contains(where: { NameParts.same($0, n) }) { out.append(n) }
        return out
    }

    // MARK: (c) corrected / superseded

    /// A later document from the same source restating something that differs: its tag, date and statement; nil otherwise.
    static func laterRestatement(_ a: Statement, _ b: Statement) -> (tag: String, date: String, later: Statement)? {
        guard differ(a.values, b.values) || differ(a.text, b.text), let da = ownDay(a), let db = ownDay(b), da != db, sameSource(a, b) else { return nil }
        let (later, laterDate) = before(da, db) ? (b, db) : (a, da)
        return (later.document.map { " [D\($0)]" } ?? "", show(laterDate), later)
    }

    /// (c) corrected or superseded: the later document from the same source restates it AND says it corrects, amends,
    /// revises, updates or replaces it (its statement, or its text). A later restatement without such a word is not taken as a
    /// correction (an allegation and a later court finding differ for a reason the documents give); the genuine-difference
    /// reason names it.
    static func corrected(_ a: Statement, _ b: Statement, restated: (tag: String, date: String, later: Statement)?) -> Result? {
        guard let restated else { return nil }
        let laterText = restated.later.text + "\n" + (restated.later.documentText ?? "")
        guard let word = marker(correction, laterText) else { return nil }
        return Result(kind: .corrected, reason: "the later document\(restated.tag) (\(restated.date)), from the same source, restates it and says \u{201C}\(word)\u{201D}")
    }

    typealias Day = VerifiedAnswerComposer.Day

    static func ownDay(_ s: Statement) -> Day? {
        guard s.documentText != nil || s.fileName != nil else { return nil }
        let own = VerifiedAnswerComposer.documentDates(passage: s.documentText ?? "", fileName: s.fileName)
        return own.dates.first { $0.year != nil }
    }
    static func ownDate(_ s: Statement) -> String? { ownDay(s).map(show) }
    static func show(_ d: Day) -> String { DateOrder.show(d) }
    static func before(_ a: Day, _ b: Day) -> Bool {
        (a.year ?? 0, a.month, a.day ?? 0) < (b.year ?? 0, b.month, b.day ?? 0)
    }

    /// The same source: the documents' file names name the same issuer (their letter words, dates, numbers and document
    /// nouns aside), or their first header lines are the same.
    static func sameSource(_ a: Statement, _ b: Statement) -> Bool {
        func words(_ name: String?) -> Set<String> {
            guard let name else { return [] }
            let stem = (name as NSString).deletingPathExtension.lowercased()
            let generic: Set<String> = ["release", "releases", "press", "news", "media", "statement", "doc", "document", "update", "final",
                                        "the", "and", "of", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
                                        "january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december",
                                        "txt", "pdf", "copy", "page"]
            return Set(stem.split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 2 && !generic.contains($0) })
        }
        let wa = words(a.fileName), wb = words(b.fileName)
        if !wa.isEmpty, wa == wb { return true }
        func head(_ t: String?) -> String {
            let first = (t ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
            return first.lowercased().filter { $0.isLetter || $0 == " " }.trimmingCharacters(in: .whitespaces)
        }
        let ha = head(a.documentText), hb = head(b.documentText)
        return ha.count >= 8 && ha == hb
    }

    // MARK: - What differs

    static func datesDiffer(_ a: String, _ b: String) -> Bool {
        let da = VerifiedAnswerComposer.values(in: a).dates.filter { $0.day != nil }
        let db = VerifiedAnswerComposer.values(in: b).dates.filter { $0.day != nil }
        guard !da.isEmpty, !db.isEmpty else { return false }
        return !da.contains { x in db.contains { y in DateOrder.sameDay(x, y) } }
    }

    /// "“$100 million” vs “$120 million”" — the first figures (or dates) of each that the other does not state.
    static func differingValues(_ a: String, _ b: String) -> String {
        if datesDiffer(a, b), let x = VerifiedAnswerComposer.values(in: a).dates.first(where: { $0.day != nil }),
           let y = VerifiedAnswerComposer.values(in: b).dates.first(where: { $0.day != nil }) {
            return show(x) + " vs " + show(y)
        }
        let xs = CaseAgent.figures(in: a), ys = CaseAgent.figures(in: b)
        let xv = Set(xs.map(\.value)), yv = Set(ys.map(\.value))
        if let x = xs.first(where: { !yv.contains($0.value) }), let y = ys.first(where: { !xv.contains($0.value) }) {
            return "\u{201C}\(x.text)\u{201D} vs \u{201C}\(y.text)\u{201D}"
        }
        return ""
    }

    /// Two statements state something different: a figure or a full date of each that the other does not state.
    public static func differ(_ a: String, _ b: String) -> Bool {
        let xs = CaseAgent.figures(in: a), ys = CaseAgent.figures(in: b)
        if !xs.isEmpty, !ys.isEmpty {
            let xv = Set(xs.map(\.value)), yv = Set(ys.map(\.value))
            if xs.contains(where: { !yv.contains($0.value) }) && ys.contains(where: { !xv.contains($0.value) }) { return true }
        }
        return datesDiffer(a, b)
    }
}
