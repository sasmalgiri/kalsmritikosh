//
//  CaseFoundAmounts.swift
//  Kalsmritikosh
//
//  Make it easy A2/A3 (owner 2026-12-06) — the amounts the app has already found in a case's documents, brought into the
//  case's Money records in one step, and the amounts that repeat. Works for any case of any type: nothing here knows what
//  the case is about; it reads only what the documents say.
//
//  Two finders, both already run by the app: the AI's money records (payer, payee, amount, date, reference and the quote,
//  checked against the document) when AI read the case, and the app's own rules (an amount and the passage it stands in)
//  with or without AI. Each found amount comes in UNCLASSIFIED — it counts in no figure until the person chooses its kind —
//  and says who found it. An amount already recorded (same amount written the same way, from the same quote) is not offered
//  again.
//

import Foundation

/// One amount found in a case document, ready to become a money record.
public nonisolated struct CaseFoundAmount: Sendable, Hashable, Identifiable {
    public enum Finder: String, Sendable { case ai, rules
        public var label: String { self == .ai ? "found by AI, quote checked" : "found by the app's rules" }
    }
    public var id: String { [amountText, quote ?? "", sourceVersionID?.uuidString ?? ""].joined(separator: "|") }
    public let amountText: String
    public let date: String?          // yyyy-MM-dd when the document gives a full day
    public let dateText: String?
    public let payer: String?
    public let payee: String?
    public let reference: String?
    public let quote: String?
    public let sourceVersionID: UUID?
    public let sourceName: String?
    public let finder: Finder

    /// The money record it becomes: unclassified, its source and quote kept, who found it said in the description.
    public var input: CaseMoneyRecordInput {
        var i = CaseMoneyRecordInput(kind: .unclassified, amountText: amountText)
        i.date = date; i.dateText = dateText; i.payerName = payer; i.payeeName = payee; i.reference = reference
        i.quote = quote; i.sourceVersionID = sourceVersionID; i.sourceName = sourceName
        i.description = "Brought in from the documents (\(finder.label))"
        return i
    }
}

/// A group of money records of the same kind with the same amount and currency, to the same party or under the same reference, on more
/// than one day — a payment that may have been made (or recorded) more than once.
public nonisolated struct CaseMoneyRepeat: Sendable, Hashable, Identifiable {
    public var id: String { key }
    public let key: String
    public let amountText: String
    public let basis: String          // "the same reference INV-77" / "the same payee Acme Ltd"
    public let records: [UUID]
    public let days: [String]
}

public nonisolated enum CaseFoundAmounts {

    /// The AI's money records as found amounts. `versionOf` maps a document to the source version the case cites.
    public static func fromAI(_ records: [CaseAIRecord], versionOf: [UUID: UUID], names: [UUID: String] = [:]) -> [CaseFoundAmount] {
        records.filter { $0.kind == .fact && $0.entityType == CaseAIRecord.moneyType }.compactMap { r in
            guard let written = r.relation?.trimmingCharacters(in: .whitespacesAndNewlines), !written.isEmpty else { return nil }
            // D10 (nine-persona run 2026-12-19) — "₹3,50,000 plus GST" is the amount ₹3,50,000 and words about it: the record
            // takes the figure as written, so it is readable (the quote keeps the words).
            let amount = amountToken(written)
            return CaseFoundAmount(amountText: amount, date: r.dateText.flatMap(isoDay), dateText: r.dateText,
                                   payer: clean(r.from), payee: clean(r.to), reference: CaseAIUnderstanding.reference(of: r),
                                   quote: clean(r.quote), sourceVersionID: r.document.flatMap { versionOf[$0] },
                                   sourceName: r.document.flatMap { names[$0] }, finder: .ai)
        }
    }

    /// The amounts the app's rules found (an amount and the passage it stands in).
    /// `versionNames` names a document by the source version the case cites (a rule's passage knows its version, not
    /// always its document), so a found amount names its document instead of a version number.
    public static func fromRules(_ values: [StudioCaseValue], names: [UUID: String] = [:], versionNames: [UUID: String] = [:]) -> [CaseFoundAmount] {
        values.compactMap { v in
            let amount = amountToken(v.value.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !amount.isEmpty else { return nil }
            let ref = v.refs.first
            return CaseFoundAmount(amountText: amount, date: nil, dateText: nil, payer: nil, payee: nil, reference: nil,
                                   quote: clean(ref?.quote), sourceVersionID: ref?.sourceVersionID,
                                   sourceName: ref?.objectID.flatMap { names[$0] } ?? ref?.sourceVersionID.flatMap { versionNames[$0] },
                                   finder: .rules)
        }
    }

    /// What to offer: the AI's amounts first (they name payer and payee), then the rules' amounts the AI did not already
    /// give from the same passage; none already recorded; each offered once.
    /// D10 (nine-persona run 2026-12-19) — amounts are compared as READ (value and currency), not as written: the AI's
    /// "S$2,000" and the rules' "$2,000" from the same document are one amount (a "$" that states no country is the same
    /// dollar amount, never a second record with "currency not stated"); two AI records of one figure in one quote on one
    /// day are one record. Two payments of the same figure on different days stay two.
    public static func offered(ai: [CaseFoundAmount], rules: [CaseFoundAmount], existing: [CaseMoneyRecord]) -> [CaseFoundAmount] {
        // The day is part of the key: one quote can state the same figure paid on two days (two payments, two records).
        func key(_ amount: String, _ quote: String?, _ day: String?) -> String { norm(amount) + "|" + norm(quote ?? "") + "|" + norm(day ?? "") }
        let recorded = Set(existing.map { key($0.amountText, $0.quote, $0.dateText ?? $0.date) })
        let held: [ReadAmount] = existing.compactMap { r in
            r.amount.map { ReadAmount(value: $0, currency: r.currency == FAMoney.ambiguousDollar ? "" : r.currency,
                                      dollar: r.currency == FAMoney.ambiguousDollar || r.amountText.contains("$"),
                                      version: r.sourceVersionID, quote: norm(r.quote ?? ""), day: norm(r.dateText ?? r.date ?? "")) }
        }
        var kept: [ReadAmount] = []
        var seen = Set<String>(), out: [CaseFoundAmount] = []
        for f in ai + rules {
            let k = key(f.amountText, f.quote, f.dateText ?? f.date)
            guard !recorded.contains(k), seen.insert(k).inserted else { continue }
            if let read = ReadAmount(f) {
                // A rule's amount is the AI's (or a record's) when the same document holds the same amount; an AI's amount
                // repeats another only from the same quote on the same day.
                func repeats(_ other: ReadAmount) -> Bool {
                    guard other.sameAmount(as: read), other.version == read.version else { return false }
                    return f.finder == .rules || (other.quote == read.quote && other.day == read.day)
                }
                if held.contains(where: repeats) || kept.contains(where: repeats) { continue }
                kept.append(read)
            }
            out.append(f)
        }
        return out
    }

    /// A found amount as read: its value, the currency it names ("" when none), whether it is written with a dollar sign,
    /// and where it is (document version, quote, day).
    struct ReadAmount {
        let value: Decimal
        let currency: String
        let dollar: Bool
        let version: UUID?
        let quote: String
        let day: String

        init(value: Decimal, currency: String, dollar: Bool, version: UUID?, quote: String, day: String) {
            self.value = value; self.currency = currency; self.dollar = dollar; self.version = version; self.quote = quote; self.day = day
        }

        init?(_ f: CaseFoundAmount) {
            guard let r = FAMoney.read(f.amountText) else { return nil }
            self.init(value: r.value, currency: r.currency, dollar: f.amountText.contains("$"), version: f.sourceVersionID,
                      quote: CaseFoundAmounts.norm(f.quote ?? ""), day: CaseFoundAmounts.norm(f.dateText ?? f.date ?? ""))
        }

        static let dollarCurrencies: Set<String> = ["USD", "CAD", "AUD", "NZD", "HKD", "SGD", "MXN", "BRL"]

        /// The same value, and currencies that do not differ: equal, or one unstated — a bare "$" only against a dollar.
        func sameAmount(as o: ReadAmount) -> Bool {
            guard value == o.value else { return false }
            if currency == o.currency { return true }
            func fits(_ unstated: ReadAmount, _ named: ReadAmount) -> Bool {
                unstated.currency.isEmpty && (!unstated.dollar || Self.dollarCurrencies.contains(named.currency))
            }
            return fits(self, o) || fits(o, self)
        }
    }

    /// D10 — the figure of a written amount: the text itself when it reads as one amount, else its leading amount with its
    /// currency when only words follow it ("₹3,50,000 plus GST" → "₹3,50,000", "S$3,150 per forklift" → "S$3,150").
    /// Unchanged when the leading part names no currency or does not read as an amount.
    static func amountToken(_ text: String) -> String {
        guard FAMoney.read(text) == nil,
              let r = text.range(of: #"^\s*(?:[A-Za-z]{0,3}\$|₹|€|£|¥|\b(?:Rs\.?|INR|USD|SGD|EUR|GBP|AUD|CAD|NZD|HKD)\s?)\s?\d[\d,]*(?:\.\d+)?(?:\s?(?:INR|USD|SGD|EUR|GBP|AUD|CAD|NZD|HKD)\b)?(?=\s+[A-Za-z(])"#,
                                 options: .regularExpression) else { return text }
        let token = text[r].trimmingCharacters(in: .whitespaces)
        // Never cut off a scale word: "₹2.5 lakh" and "$1 million" read whole above, or are left as written.
        let rest = text[r.upperBound...].trimmingCharacters(in: .whitespaces).lowercased()
        let scales = ["lakh", "lac", "crore", "cr", "million", "mn", "billion", "bn", "thousand", "k ", "hundred"]
        guard !scales.contains(where: { rest.hasPrefix($0) }), FAMoney.read(token) != nil else { return text }
        return token
    }

    /// Amounts that repeat: the same kind, amount and currency to the same payee, or under the same reference, on different
    /// days. Copies of one line (same document and quote) are one record, not a repeat.
    public static func repeats(_ records: [CaseMoneyRecord]) -> [CaseMoneyRepeat] {
        var groups: [String: (amount: String, basis: String, records: [CaseMoneyRecord])] = [:]
        for r in records {
            guard let value = r.amount, value != 0 else { continue }
            // The same kind only: an invoice and the payment that settles it are not a repeat.
            let amount = "\(r.kind.rawValue)|\(r.currency) \(NSDecimalNumber(decimal: value).stringValue)"
            if let ref = r.reference.map(norm), !ref.isEmpty {
                let k = "ref|\(amount)|\(ref)"
                groups[k, default: (r.amountText, "the same reference \(r.reference ?? "")", [])].records.append(r)
            }
            if let payee = r.payeeName.map(norm), !payee.isEmpty {
                let k = "payee|\(amount)|\(payee)"
                groups[k, default: (r.amountText, "the same payee \(r.payeeName ?? "")", [])].records.append(r)
            }
        }
        return groups.compactMap { key, g -> CaseMoneyRepeat? in
            // One line copied (same document and quote) counts once.
            var lines: [String: CaseMoneyRecord] = [:]
            for r in g.records { lines[(r.sourceVersionID?.uuidString ?? r.id.uuidString) + "|" + norm(r.quote ?? r.id.uuidString)] = r }
            let distinct = Array(lines.values)
            // Different days: one payment shown in two documents on its day (an invoice e-mail and the bank line) is not a repeat.
            let days = Set(distinct.compactMap(\.date))
            guard distinct.count >= 2, days.count >= 2 else { return nil }
            return CaseMoneyRepeat(key: key, amountText: g.amount, basis: g.basis, records: distinct.map(\.id).sorted { $0.uuidString < $1.uuidString },
                                   days: days.sorted())
        }
        .sorted { $0.records.count != $1.records.count ? $0.records.count > $1.records.count : $0.key < $1.key }
    }

    // MARK: helpers

    static func norm(_ s: String) -> String {
        s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// yyyy-MM-dd when the text names exactly one full calendar day; else nil (the written date is kept as text).
    static func isoDay(_ text: String) -> String? {
        let days = VerifiedAnswerComposer.values(in: text).dates.filter { $0.year != nil && $0.day != nil && !$0.swappable }
        guard days.count == 1, let d = days.first, let y = d.year, let day = d.day else { return nil }
        return String(format: "%04d-%02d-%02d", y, d.month, day)
    }
}
