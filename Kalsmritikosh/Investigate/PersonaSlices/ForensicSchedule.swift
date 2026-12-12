//
//  ForensicSchedule.swift
//  Kalsmritikosh
//
//  CS5 slice 4 (Deep Engineering §5, Forensic Accountant) — a schedule of movements read with FAMoney's exact Decimal
//  reader (Indian grouping and the decimal comma kept as written; currencies kept separate). The display locale only
//  formats values already interpreted. A bare dollar, an unstated currency or an ambiguous amount stays a reviewable
//  exception, never guessed. From an exception row the source is opened, the pairing or reversal is resolved, the totals
//  are recalculated, and any review of the earlier figures is invalidated. The schedule prints totals per currency.
//  Form standards §A2/§A3 (2026-12-12): one classification (`statuses`) decides for every line whether it is in the
//  selected totals and why; the banner, the selected totals, the separate unresolved subtotal and their reconciliation
//  all read it. A reversal is accepted only when it reconciles with a distinct original (opposite sign, same currency
//  unless a treatment is recorded, within what is outstanding, counted once); a partial reversal leaves the balance.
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
    /// Form standards §A3 — how a reversal in another currency than its original is treated (nil: none recorded; such a
    /// reversal then does not reconcile).
    public var reversalTreatment: String?
    // Form standards §B4 (2026-12-12) — the workpaper's columns (optional: older schedules read unchanged): the row's
    // stable id (kept once assigned, so a matching or reversal reference never shifts), the account and the
    // counter-account, and the page of the source.
    public var rowID: String?
    public var account: String?
    public var counterAccount: String?
    public var sourcePage: String?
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
    /// Form standards §A3 — a line marked as reversing another that does not reconcile with it (see the problem).
    case invalidReversal(UUID, FAReversalProblem)
    public var lineID: UUID {
        switch self {
        case .unreadable(let i), .unstatedCurrency(let i), .ambiguousDollar(let i), .unpaired(let i): return i
        case .invalidReversal(let i, _): return i
        }
    }
    /// True for the exceptions a stated currency resolves (the amount itself cannot be totalled).
    public var isCurrencyProblem: Bool {
        switch self {
        case .unreadable, .unstatedCurrency, .ambiguousDollar: return true
        case .unpaired, .invalidReversal: return false
        }
    }
    public var label: String {
        switch self {
        case .unreadable: return CaseContextText.text("slice.fa.unreadable", "Amount not readable exactly — review the source")
        case .unstatedCurrency: return CaseContextText.text("slice.fa.unstated", "Unstated currency — kept out of every total")
        case .ambiguousDollar: return CaseContextText.text("slice.fa.dollar", "Bare dollar sign — which dollar is not said")
        case .unpaired: return CaseContextText.text("slice.fa.unpaired", "Unpaired movement — no matching receipt or reversal")
        case .invalidReversal(_, let p): return p.label
        }
    }
}

/// Form standards §A3 — why a line cannot reverse the line it names.
public nonisolated enum FAReversalProblem: String, Codable, Sendable, Equatable {
    case selfReference, originalMissing, reversalNotReadable, originalNotEligible, chained, alsoPaired, crossCurrency, sameDirection, exceedsOutstanding
    public var label: String {
        switch self {
        case .selfReference: return CaseContextText.text("slice.fa.rev.self", "A movement cannot reverse itself")
        case .originalMissing: return CaseContextText.text("slice.fa.rev.missing", "The movement it reverses is not in the schedule")
        case .reversalNotReadable: return CaseContextText.text("slice.fa.rev.unreadable", "The reversal needs a readable amount and a stated currency first")
        case .originalNotEligible: return CaseContextText.text("slice.fa.rev.ineligible", "The movement it reverses has no readable amount in a stated currency")
        case .chained: return CaseContextText.text("slice.fa.rev.chained", "A reversal cannot reverse another reversal, or be reversed itself")
        case .alsoPaired: return CaseContextText.text("slice.fa.rev.paired", "This line is already paired with another line; it would be counted twice")
        case .crossCurrency: return CaseContextText.text("slice.fa.rev.currency", "The reversal is in another currency — record how the difference is treated before it can cancel anything")
        case .sameDirection: return CaseContextText.text("slice.fa.rev.direction", "The reversal must run in the opposite direction (opposite sign) to the movement it reverses")
        case .exceedsOutstanding: return CaseContextText.text("slice.fa.rev.exceeds", "The reversal is larger than what remains of the movement it reverses")
        }
    }
}

/// Form standards §A2 — whether a line is in the selected totals, and why.
public nonisolated enum FALineInclusion: String, Sendable, Equatable {
    /// In the selected totals (its own value, in its own currency).
    case included
    /// A movement and its full reversal: they net to zero and are left out together.
    case reversedOut
    /// Readable in a stated currency but not reconciled (unpaired, or an invalid reversal): kept out of the selected totals and
    /// shown in the separate unresolved subtotal.
    case unresolved
    /// Cannot be totalled at all (unreadable, unstated or ambiguous currency).
    case excluded
}

public nonisolated struct FALineStatus: Sendable, Equatable {
    public let lineID: UUID
    public let inclusion: FALineInclusion
    /// The explanation printed beside the line.
    public let reason: String
    public var inSelectedTotal: Bool { inclusion == .included }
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
    // Form standards §B4 — the workpaper (ForensicScheduleWorkpaper.swift): schedule number, sign convention, control
    // totals from the source, preparer and reviewer sign-off (a typed name kept apart from the signature), the reviews a
    // change invalidated, conclusions tied to their exhibits, and — only when commissioned — the expert engagement.
    public var scheduleNumber: String?
    public var signConvention: FASignConvention?
    public var controlTotals: [String: FAControlTotal]?
    public var preparedBy: FASignOff?
    public var reviewSignOff: FASignOff?
    public var invalidatedReviews: [FASignOff]?
    public var opinions: [FAOpinion]?
    public var expertEngagement: FAExpertEngagement?

    public init(caseID: UUID, title: String, lines: [FAScheduleLine], expectsPairing: Set<UUID> = []) {
        self.caseID = caseID; self.title = title; self.lines = lines; self.expectsPairing = expectsPairing; self.decisions = []
    }

    private func line(_ id: UUID) -> FAScheduleLine? { lines.first { $0.id == id } }

    /// Form standards §A6 — each line's source: the case document it is linked to with the reference as written, or the
    /// reference alone (manual) when it is not linked.
    public var sourceReferences: [CaseOutputSourceReference] {
        lines.map { CaseOutputSourceReference(sourceVersionID: $0.sourceVersionID, locator: $0.sourceRef) }
    }

    /// Form standards §A3 — why each line's `reversalOf` does not reconcile (absent: it does, or the line reverses nothing).
    /// A full or partial reversal must name a distinct, readable original in a stated currency that is not itself a
    /// reversal; run in the opposite direction; stay within what earlier valid reversals (in schedule order) left
    /// outstanding; never also be paired; and be in the same currency unless a treatment of the difference is recorded.
    public var reversalProblems: [UUID: FAReversalProblem] {
        var out: [UUID: FAReversalProblem] = [:]
        var used: [UUID: Decimal] = [:]
        for l in lines {
            guard let oid = l.reversalOf else { continue }
            if let p = problem(l, original: oid, used: used[oid] ?? 0) { out[l.id] = p; continue }
            if let o = line(oid), o.currency == l.currency, let r = l.reading?.value { used[oid, default: 0] += Self.magnitude(r) }
        }
        return out
    }

    public func reversalProblem(_ l: FAScheduleLine) -> FAReversalProblem? { reversalProblems[l.id] }

    private func problem(_ l: FAScheduleLine, original oid: UUID, used: Decimal) -> FAReversalProblem? {
        if oid == l.id { return .selfReference }
        guard let o = line(oid) else { return .originalMissing }
        guard let r = l.reading?.value, !l.currency.isEmpty else { return .reversalNotReadable }
        guard let v = o.reading?.value, !o.currency.isEmpty, v != 0 else { return .originalNotEligible }
        if o.reversalOf != nil || lines.contains(where: { $0.reversalOf == l.id }) { return .chained }
        if l.pairedWith != nil { return .alsoPaired }
        if o.currency != l.currency {
            let treatment = l.reversalTreatment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return treatment.isEmpty ? .crossCurrency : nil
        }
        if r == 0 || (r < 0) == (v < 0) { return .sameDirection }
        if used + Self.magnitude(r) > Self.magnitude(v) { return .exceedsOutstanding }
        return nil
    }

    private static func magnitude(_ d: Decimal) -> Decimal { d < 0 ? -d : d }

    /// The valid same-currency reversals of a line (each nets against it).
    private func validReversals(of id: UUID, problems: [UUID: FAReversalProblem]) -> [FAScheduleLine] {
        guard let o = line(id) else { return [] }
        return lines.filter { $0.reversalOf == id && problems[$0.id] == nil && $0.currency == o.currency }
    }

    /// What remains of a movement after its valid reversals (signed, in its currency); nil when it is not readable.
    public func outstanding(_ id: UUID) -> Decimal? { outstanding(id, problems: reversalProblems) }

    private func outstanding(_ id: UUID, problems: [UUID: FAReversalProblem]) -> Decimal? {
        guard let v = line(id)?.reading?.value else { return nil }
        return validReversals(of: id, problems: problems).reduce(v) { $0 + ($1.reading?.value ?? 0) }
    }

    public var exceptions: [FAScheduleException] {
        var out: [FAScheduleException] = []
        let problems = reversalProblems
        for l in lines {
            if l.reading == nil { out.append(.unreadable(l.id)); continue }
            if l.statedCurrency == nil, FAMoney.currencyIsAmbiguous(l.amountAsWritten) { out.append(.ambiguousDollar(l.id)); continue }
            if l.currency.isEmpty { out.append(.unstatedCurrency(l.id)); continue }
            if let p = problems[l.id] { out.append(.invalidReversal(l.id, p)) }
        }
        let validReversalTargets = lines.filter { $0.reversalOf != nil && problems[$0.id] == nil }.compactMap(\.reversalOf)
        let paired = Set(lines.compactMap(\.pairedWith) + validReversalTargets)
        for id in expectsPairing where !paired.contains(id) && line(id)?.pairedWith == nil { out.append(.unpaired(id)) }
        return out
    }

    /// Form standards §A2 — one classification drives the banner, each line's inclusion and both subtotals.
    public var statuses: [FALineStatus] {
        let ex = exceptions, problems = reversalProblems
        return lines.map { status(of: $0, exceptions: ex, problems: problems) }
    }

    /// The line's status as the schedule holds it now (looked up by id, so a stale copy of the line reads the current state).
    public func status(of l: FAScheduleLine) -> FALineStatus {
        status(of: line(l.id) ?? l, exceptions: exceptions, problems: reversalProblems)
    }

    private func status(of l: FAScheduleLine, exceptions ex: [FAScheduleException], problems: [UUID: FAReversalProblem]) -> FALineStatus {
        let mine = ex.filter { $0.lineID == l.id }
        if let e = mine.first(where: \.isCurrencyProblem) { return FALineStatus(lineID: l.id, inclusion: .excluded, reason: e.label) }
        if let e = mine.first { return FALineStatus(lineID: l.id, inclusion: .unresolved, reason: e.label) }
        if let oid = l.reversalOf, let o = line(oid) {
            let name = "\(o.date) \(o.payee)"
            if o.currency != l.currency {
                let t = l.reversalTreatment ?? ""
                return FALineStatus(lineID: l.id, inclusion: .included, reason: String(format: CaseContextText.text("slice.fa.why.crossCurrency",
                    "Reverses %1$@ in another currency; treatment recorded: %2$@. Each is counted in its own currency."), name, t))
            }
            if outstanding(oid, problems: problems) == 0 {
                return FALineStatus(lineID: l.id, inclusion: .reversedOut, reason: String(format: CaseContextText.text("slice.fa.why.fullReversal",
                    "Full reversal of %@ — the two net to zero and are left out together."), name))
            }
            return FALineStatus(lineID: l.id, inclusion: .included, reason: String(format: CaseContextText.text("slice.fa.why.partialReversal",
                "Partial reversal of %@ — counted against it."), name))
        }
        if !validReversals(of: l.id, problems: problems).isEmpty, let rest = outstanding(l.id, problems: problems) {
            if rest == 0 {
                return FALineStatus(lineID: l.id, inclusion: .reversedOut, reason: CaseContextText.text("slice.fa.why.fullyReversed",
                    "Fully reversed — it and its reversal net to zero and are left out together."))
            }
            return FALineStatus(lineID: l.id, inclusion: .included, reason: String(format: CaseContextText.text("slice.fa.why.partlyReversed",
                "Partly reversed; outstanding %@."), "\(l.currency) " + FAMoney.format(rest, currency: l.currency)))
        }
        if let p = l.pairedWith, let o = line(p) {
            return FALineStatus(lineID: l.id, inclusion: .included, reason: String(format: CaseContextText.text("slice.fa.why.paired",
                "Paired with %@."), "\(o.date) \(o.payee)"))
        }
        return FALineStatus(lineID: l.id, inclusion: .included, reason: CaseContextText.text("slice.fa.why.included", "Readable in a stated currency."))
    }

    private func sum(_ which: FALineInclusion) -> [String: Decimal] {
        var t: [String: Decimal] = [:]
        for (l, s) in zip(lines, statuses) where s.inclusion == which {
            guard let v = l.reading?.value, !l.currency.isEmpty else { continue }
            t[l.currency, default: 0] += v
        }
        return t
    }

    /// The selected totals per currency: the included lines only (a partial reversal counts against its original; a
    /// full reversal and its original are left out together). Exact Decimal.
    public var totals: [String: Decimal] { sum(.included) }

    /// Form standards §A2 — the unresolved subtotal per currency (unpaired movements, reversals that do not reconcile):
    /// readable, but never in the selected totals.
    public var unresolvedTotals: [String: Decimal] { sum(.unresolved) }

    /// The banner over the schedule, from the same classification as the totals (nil: every line is in the totals).
    public var banner: String? {
        let st = statuses
        let out = st.filter { $0.inclusion == .excluded || $0.inclusion == .unresolved }.count
        guard out > 0 else { return nil }
        var b = String(format: CaseContextText.text("slice.fa.banner", "%lld line(s) are not in the selected totals; each line says why."), out)
        if st.contains(where: { $0.inclusion == .unresolved }) {
            b += " " + CaseContextText.text("slice.fa.bannerUnresolved", "Unpaired or unreconciled movements are shown in a separate unresolved subtotal.")
        }
        return b
    }

    /// Resolve an exception row: pair it with another line, or mark it as reversing another. The totals change, so any
    /// review of the earlier figures is invalidated. Form standards §A3 — a reversal is accepted only when it reconciles
    /// with its original (`reversalProblems`); a reversal in another currency needs `crossCurrencyTreatment` (how the
    /// difference is treated), and then cancels nothing (each line stays in its own currency). A line that already reverses
    /// one movement cannot be used for a second, and a reversal is never also paired.
    public mutating func resolve(lineID: UUID, pairWith other: UUID? = nil, reversalOf original: UUID? = nil, statedCurrency: String? = nil,
                                 crossCurrencyTreatment: String? = nil) throws {
        guard let i = lines.firstIndex(where: { $0.id == lineID }) else { throw PersonaWorkError.notFound }
        var next = self
        if let c = statedCurrency { next.lines[i].statedCurrency = c }
        if let other {
            guard let j = lines.firstIndex(where: { $0.id == other }) else { throw PersonaWorkError.notFound }
            guard other != lineID else { throw PersonaWorkError.invalid(FAReversalProblem.selfReference.label) }
            guard lines[i].reversalOf == nil, lines[j].reversalOf == nil else { throw PersonaWorkError.invalid(FAReversalProblem.alsoPaired.label) }
            next.lines[i].pairedWith = other
            next.lines[j].pairedWith = lineID
        }
        if let original {
            guard lines.contains(where: { $0.id == original }) else { throw PersonaWorkError.notFound }
            if let current = lines[i].reversalOf, current != original {
                throw PersonaWorkError.invalid(CaseContextText.text("slice.fa.rev.already", "This line already reverses another movement; one reversal is counted once."))
            }
            next.lines[i].reversalOf = original
            let t = crossCurrencyTreatment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            next.lines[i].reversalTreatment = t.isEmpty ? nil : t
            if let p = next.reversalProblems[lineID] { throw PersonaWorkError.invalid(p.label) }
        }
        lines = next.lines
        reviewedTotals = nil
        // Form standards §B4 — correcting a pairing or a reversal invalidates the reviewer's sign-off (kept as invalidated).
        if let r = reviewSignOff { invalidatedReviews = (invalidatedReviews ?? []) + [r]; reviewSignOff = nil }
        assignRowIDs()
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

    /// The schedule in the export language: exact values as interpreted, per currency; each line says whether it is in
    /// the selected totals and why; the selected totals, the unresolved subtotal and their reconciliation come from the
    /// same classification as the banner. `locale` formats interpreted values only.
    public func markdown(locale: Locale) -> String {
        var o = "# " + CaseContextText.text("slice.fa.title", "Schedule of movements") + " — \(title)\n\n"
        let ex = exceptions
        let st = statuses
        o += FAWorkpaperText.header(self)
        if let b = banner { o += "_" + b + "_\n\n" }
        o += FAWorkpaperText.tableHead()
        for (l, s) in zip(lines, st) {
            let value: String
            if let r = l.reading, !l.currency.isEmpty { value = "\(l.currency) " + Self.format(r.value, currency: l.currency, locale: locale) }
            else { value = ex.first { $0.lineID == l.id }?.label ?? "—" }
            o += FAWorkpaperText.row(l, value: value, inclusion: Self.inclusionCell(s), in: self)
        }
        let selected = totals, unresolved = unresolvedTotals
        o += "\n## " + CaseContextText.text("slice.fa.totals", "Totals by currency") + "\n"
        o += "_" + CaseContextText.text("slice.fa.totalsBasis", "Selected totals: the lines marked as in the selected total only.") + "_\n"
        for (c, v) in selected.sorted(by: { $0.key < $1.key }) { o += "- \(c): " + Self.format(v, currency: c, locale: locale) + "\n" }
        if !unresolved.isEmpty {
            o += "\n## " + CaseContextText.text("slice.fa.unresolvedTotals", "Unresolved subtotal (not in the selected totals)") + "\n"
            for (c, v) in unresolved.sorted(by: { $0.key < $1.key }) { o += "- \(c): " + Self.format(v, currency: c, locale: locale) + "\n" }
            o += "\n## " + CaseContextText.text("slice.fa.reconciliation", "Reconciliation") + "\n"
            for c in Set(selected.keys).union(unresolved.keys).sorted() {
                let a = selected[c] ?? 0, b = unresolved[c] ?? 0
                let line = String(format: CaseContextText.text("slice.fa.reconcileLine", "%1$@: selected %2$@ + unresolved %3$@ = %4$@"),
                                  c, Self.format(a, currency: c, locale: locale), Self.format(b, currency: c, locale: locale),
                                  Self.format(a + b, currency: c, locale: locale))
                o += "- " + line + "\n"
            }
        }
        o += FAWorkpaperText.controlDifferences(self, selected: selected, locale: locale)
        o += "\n_" + CaseContextText.text("slice.fa.rounding", "Amounts are shown at each currency's own decimal places (ISO 4217: JPY 0, INR 2, KWD 3) and never rounded — an amount with more digits shows them all; a currency with no known precision shows exactly the digits interpreted. Each amount as written is kept beside its value.") + "_\n"
        if !ex.isEmpty {
            o += "\n## " + CaseContextText.text("slice.fa.exceptions", "Exceptions to review") + "\n"
            for e in ex { o += "- " + (lines.first { $0.id == e.lineID }.map { "\($0.date) \($0.payee) “\($0.amountAsWritten)”" } ?? "") + " — \(e.label)\n" }
        }
        o += FAWorkpaperText.conclusions(self)
        o += FAWorkpaperText.signOffs(self)
        return o + PersonaSliceText.decisions(decisions)
    }

    /// "Yes — why" / "No — why" for a line's inclusion.
    static func inclusionCell(_ s: FALineStatus) -> String {
        let word = s.inSelectedTotal ? CaseContextText.text("slice.fa.in.yes", "Yes") : CaseContextText.text("slice.fa.in.no", "No")
        return word + " — " + s.reason
    }

    /// Form standards §A4 — an interpreted exact value in its currency's own precision (the shared money reader's ISO 4217
    /// minor units, FAMoney.minorUnits: JPY 0, INR 2, KWD 3), in the grouping and decimal mark of `locale`. Never rounded:
    /// an amount with more digits than its currency's minor units shows them all; a currency with no known precision shows
    /// exactly the digits interpreted. Never re-parsed.
    public static func format(_ v: Decimal, currency: String, locale: Locale) -> String {
        let plain = NSDecimalNumber(decimal: v).stringValue
        let exact = plain.split(separator: ".").dropFirst().first?.count ?? 0
        let minimum = FAMoney.minorUnits(currency) ?? 0
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .decimal
        f.minimumFractionDigits = minimum; f.maximumFractionDigits = max(minimum, exact)
        f.generatesDecimalNumbers = true
        return f.string(from: NSDecimalNumber(decimal: v)) ?? plain
    }

    /// An interpreted exact value at two decimals (kept for callers without a currency; a schedule uses `format(_:currency:locale:)`).
    public static func format(_ v: Decimal, locale: Locale) -> String {
        let f = NumberFormatter(); f.locale = locale; f.numberStyle = .decimal; f.minimumFractionDigits = 2; f.maximumFractionDigits = 2
        return f.string(from: v as NSDecimalNumber) ?? "\(v)"
    }
}
