//
//  ForensicSchedule.swift
//  Kalsmritikosh
//
//  CS5 slice 4 (Deep Engineering §5, Forensic Accountant) — a schedule of movements read with FAMoney's exact Decimal
//  reader (Indian grouping and the decimal comma kept as written; currencies kept separate). The display locale only
//  formats values already interpreted. A bare dollar, an unstated currency or an ambiguous amount stays a reviewable
//  exception, never guessed. From an exception row the source is opened, the pairing or reversal is resolved, the totals
//  are recalculated, and any review of the earlier figures is invalidated. The schedule prints totals per currency.
//

import Foundation

public nonisolated struct FAScheduleLine: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var date: String
    public var payee: String
    /// The amount exactly as the source wrote it.
    public var amountAsWritten: String
    /// The currency the source states beside the amount (nil: none).
    public var statedCurrency: String?
    public var sourceVersionID: UUID?
    public var sourceRef: String
    /// Paired with another line (a receipt matched to a payment), or marked as a reversal of one.
    public var pairedWith: UUID?
    public var reversalOf: UUID?
    public init(date: String, payee: String, amountAsWritten: String, statedCurrency: String? = nil, sourceVersionID: UUID? = nil, sourceRef: String) {
        self.date = date; self.payee = payee; self.amountAsWritten = amountAsWritten; self.statedCurrency = statedCurrency
        self.sourceVersionID = sourceVersionID; self.sourceRef = sourceRef
    }

    /// The exact reading (nil: unreadable).
    public var reading: FAMoney.Reading? { FAMoney.read(amountAsWritten, currency: statedCurrency) }
    /// The currency: stated, else the amount's own symbol/code; "" when neither says (or a bare "$" / "¥").
    public var currency: String {
        if let s = statedCurrency?.trimmingCharacters(in: .whitespaces), !s.isEmpty { return s.uppercased() }
        return FAMoney.currencyIsAmbiguous(amountAsWritten) ? "" : FAMoney.currency(of: amountAsWritten)
    }
}

public nonisolated enum FAScheduleException: Equatable, Sendable {
    case unreadable(UUID), unstatedCurrency(UUID), ambiguousDollar(UUID), unpaired(UUID)
    public var lineID: UUID {
        switch self { case .unreadable(let i), .unstatedCurrency(let i), .ambiguousDollar(let i), .unpaired(let i): return i }
    }
    public var label: String {
        switch self {
        case .unreadable: return CaseContextText.text("slice.fa.unreadable", "Amount not readable exactly — review the source")
        case .unstatedCurrency: return CaseContextText.text("slice.fa.unstated", "Unstated currency — kept out of every total")
        case .ambiguousDollar: return CaseContextText.text("slice.fa.dollar", "Bare dollar sign — which dollar is not said")
        case .unpaired: return CaseContextText.text("slice.fa.unpaired", "Unpaired movement — no matching receipt or reversal")
        }
    }
}

public nonisolated struct ForensicScheduleRecord: PersonaCaseWork, Equatable {
    public static let studio = "cs5.fa.schedule"
    public static let personaID = "com.kalsmritikosh.persona.forensicaccountant"
    public static let jobID = "fa.tracing-schedule"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var lines: [FAScheduleLine]
    /// Lines that are payments expecting a pairing (a receipt or a reversal).
    public var expectsPairing: Set<UUID>
    public var decisions: [PersonaDecision]
    /// The figures a review approved (invalidated when they change).
    public var reviewedTotals: [String: Decimal]?

    public init(caseID: UUID, title: String, lines: [FAScheduleLine], expectsPairing: Set<UUID> = []) {
        self.caseID = caseID; self.title = title; self.lines = lines; self.expectsPairing = expectsPairing; self.decisions = []
    }

    public var exceptions: [FAScheduleException] {
        var out: [FAScheduleException] = []
        for l in lines {
            if l.reading == nil { out.append(.unreadable(l.id)); continue }
            if l.statedCurrency == nil, FAMoney.currencyIsAmbiguous(l.amountAsWritten) { out.append(.ambiguousDollar(l.id)); continue }
            if l.currency.isEmpty { out.append(.unstatedCurrency(l.id)); continue }
        }
        let paired = Set(lines.compactMap(\.pairedWith) + lines.compactMap(\.reversalOf))
        for id in expectsPairing where !paired.contains(id) && lines.first(where: { $0.id == id })?.pairedWith == nil { out.append(.unpaired(id)) }
        return out
    }

    /// Totals per currency over readable lines with a stated currency; a reversal nets its original out. Exact Decimal.
    public var totals: [String: Decimal] {
        var t: [String: Decimal] = [:]
        let reversed = Set(lines.compactMap(\.reversalOf))
        for l in lines {
            guard let v = l.reading?.value, !l.currency.isEmpty, !exceptions.contains(where: { $0.lineID == l.id && $0 != .unpaired(l.id) }) else { continue }
            if l.reversalOf != nil || reversed.contains(l.id) { continue }   // a reversal and its original cancel out
            t[l.currency, default: 0] += v
        }
        return t
    }

    /// Resolve an exception row: pair it with another line, or mark it as reversing another. The totals change, so any
    /// review of the earlier figures is invalidated.
    public mutating func resolve(lineID: UUID, pairWith other: UUID? = nil, reversalOf original: UUID? = nil, statedCurrency: String? = nil) throws {
        guard let i = lines.firstIndex(where: { $0.id == lineID }) else { throw PersonaWorkError.notFound }
        if let other { guard lines.contains(where: { $0.id == other }) else { throw PersonaWorkError.notFound }; lines[i].pairedWith = other
            if let j = lines.firstIndex(where: { $0.id == other }) { lines[j].pairedWith = lineID } }
        if let original { guard lines.contains(where: { $0.id == original }) else { throw PersonaWorkError.notFound }; lines[i].reversalOf = original }
        if let c = statedCurrency { lines[i].statedCurrency = c }
        reviewedTotals = nil
        if isApproved { decisions.append(PersonaDecision(kind: .returnedForRevision, decidedBy: "—", recordedBy: "—",
                                                         reason: CaseContextText.text("slice.fa.invalidated", "Figures changed after the review; the review no longer applies."))) }
    }

    /// CS5 follow-up — tie a line to a document of the case so "Open source" opens it there. The source as written
    /// (`sourceRef`) and the figures stay; only a current document of this case (`caseDocuments`) may be named.
    public mutating func linkSource(lineID: UUID, sourceVersionID: UUID, caseDocuments: Set<UUID>) throws {
        guard let i = lines.firstIndex(where: { $0.id == lineID }) else { throw PersonaWorkError.notFound }
        guard caseDocuments.contains(sourceVersionID) else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.fa.notCaseDocument", "That document is not in this case; link the line to one of the case's documents."))
        }
        lines[i].sourceVersionID = sourceVersionID
    }

    /// The schedule in the export language: exact values as interpreted, per currency; exceptions listed, never totalled.
    /// `locale` formats interpreted values only.
    public func markdown(locale: Locale) -> String {
        var o = "# " + CaseContextText.text("slice.fa.title", "Schedule of movements") + " — \(title)\n\n"
        let ex = exceptions
        if !ex.isEmpty { o += "_" + String(format: CaseContextText.text("slice.fa.openExceptions", "%lld exception(s) open — totals exclude them."), ex.count) + "_\n\n" }
        o += "| " + CaseContextText.text("slice.fa.col.date", "Date") + " | " + CaseContextText.text("slice.fa.col.payee", "Payee") + " | "
            + CaseContextText.text("slice.fa.col.written", "As written") + " | " + CaseContextText.text("slice.fa.col.value", "Value") + " | "
            + CaseContextText.text("slice.fa.col.source", "Source") + " |\n|---|---|---|---|---|\n"
        for l in lines {
            let value: String
            if let r = l.reading, !l.currency.isEmpty { value = "\(l.currency) " + Self.format(r.value, locale: locale) }
            else { value = ex.first { $0.lineID == l.id }?.label ?? "—" }
            o += "| \(l.date) | \(l.payee) | \(l.amountAsWritten) | \(value) | \(l.sourceRef) |\n"
        }
        o += "\n## " + CaseContextText.text("slice.fa.totals", "Totals by currency") + "\n"
        for (c, v) in totals.sorted(by: { $0.key < $1.key }) { o += "- \(c): " + Self.format(v, locale: locale) + "\n" }
        if !ex.isEmpty {
            o += "\n## " + CaseContextText.text("slice.fa.exceptions", "Exceptions to review") + "\n"
            for e in ex { o += "- " + (lines.first { $0.id == e.lineID }.map { "\($0.date) \($0.payee) “\($0.amountAsWritten)”" } ?? "") + " — \(e.label)\n" }
        }
        return o + PersonaSliceText.decisions(decisions)
    }

    /// An interpreted exact value formatted for display (grouping and decimal mark of `locale`); never re-parsed.
    public static func format(_ v: Decimal, locale: Locale) -> String {
        let f = NumberFormatter(); f.locale = locale; f.numberStyle = .decimal; f.minimumFractionDigits = 2; f.maximumFractionDigits = 2
        return f.string(from: v as NSDecimalNumber) ?? "\(v)"
    }
}
