//
//  CaseSettlementRule.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §6.2 — the settlement/source rule. ONE resolver for every consumer (the phone's
//  board, the map, the inspector, generated outputs), keeping three things apart:
//    • ledger observations — what a statement line or record says (a debit, a credit, its amount, currency, account,
//      source-native transaction ID, invoice reference) and where it was read (its source lineage and source check);
//    • evidence checks — whether the citation behind a claimed link is authorised, versioned, current and names the
//      original transaction;
//    • investigator conclusions — never made here: the resolver returns a typed state, the original transaction ID ONLY
//      when an authorised, versioned, current citation explicitly names it, the basis IDs, a reason and the rule version.
//
//  Money is exact (Decimal, checked against the currency's minor units, FAMoney). Gross debit, credits, linked credits and
//  net movement are computed per account and currency independently of any settlement reading, with the covered
//  population, its dates and its completeness; net movement exists only for a complete, unblocked population. A matching
//  name, date, reference or amount supports a lead only. Repeated imports of one line (same source lineage and transaction
//  identity) count once. A credit is allocated to at most one original, and an original is never over-allocated.
//  Ambiguous matches, duplicate identifiers, conflicting classifications and excess allocations go to review.
//  Pure value code; no I/O.
//

import Foundation

/// Which way money moved on the account the line belongs to (`unknown`: the line is not classified yet).
public nonisolated enum CaseMoneyDirection: String, Sendable, Codable, Equatable {
    case debit, credit, unknown

    /// The direction a classified kind implies (an invoice, claim or estimate is no movement: nil).
    public static func of(_ kind: FAKind) -> CaseMoneyDirection? {
        switch kind {
        case .payment, .fee, .transfer: return .debit
        case .reversal, .refund, .receipt: return .credit
        case .unclassified: return .unknown
        default: return nil
        }
    }
}

/// The state of the source a line or a citation was read from.
public nonisolated enum CaseSourceCheck: String, Sendable, Codable, Equatable {
    /// The cited version is the current one and its check passed.
    case current
    /// Not checked yet.
    case pending
    /// The check failed (the bytes are not the expected ones — an altered copy).
    case failed
    /// A newer version replaced the cited part.
    case stale
    /// The source is not available.
    case missing
}

/// A source's explicit statement of the original transaction a credit returns ("Reverses P-42"), with the citation that
/// states it.
public nonisolated struct CaseOriginalClaim: Sendable, Equatable {
    /// The original's source-native transaction ID as the source writes it.
    public let transactionID: String
    public let citationID: String
    /// The cited source version (nil: the citation is not versioned).
    public let evidenceVersion: Int?
    /// The person asking may open the cited source.
    public let authorised: Bool
    public let check: CaseSourceCheck
    /// The cited words; they must name `transactionID`.
    public let quote: String

    public init(transactionID: String, citationID: String, evidenceVersion: Int?, authorised: Bool, check: CaseSourceCheck, quote: String) {
        self.transactionID = transactionID; self.citationID = citationID; self.evidenceVersion = evidenceVersion
        self.authorised = authorised; self.check = check; self.quote = quote
    }
}

/// One ledger observation: a line as a source records it.
public nonisolated struct CaseLedgerObservation: Sendable, Equatable, Identifiable {
    public let id: String
    /// The source lineage it was read from (source, part, line); "" when none. Same lineage + same transaction identity = one
    /// line imported twice.
    public let lineage: String
    /// The account the line belongs to ("" not stated).
    public let account: String
    /// The statement or statement set ("" none).
    public let statement: String
    /// The source-native transaction ID within the account and statement ("" none).
    public let transactionID: String
    public let day: String
    public let kind: FAKind
    /// The exact amount (a magnitude; the direction comes from the kind); nil when unreadable.
    public let amount: Decimal?
    public let currency: String
    /// The invoice (or other) reference the line carries.
    public let reference: String
    /// The state of the source the line was read from.
    public let check: CaseSourceCheck
    /// A credit's explicit original, as its source states it.
    public let original: CaseOriginalClaim?

    public init(id: String, lineage: String = "", account: String = "", statement: String = "", transactionID: String = "", day: String,
                kind: FAKind, amount: Decimal?, currency: String, reference: String = "", check: CaseSourceCheck = .current,
                original: CaseOriginalClaim? = nil) {
        self.id = id; self.lineage = lineage; self.account = account; self.statement = statement; self.transactionID = transactionID
        self.day = day; self.kind = kind; self.amount = amount; self.currency = currency; self.reference = reference
        self.check = check; self.original = original
    }

    public var direction: CaseMoneyDirection { CaseMoneyDirection.of(kind) ?? .unknown }
}

/// Why a population's totals cannot support a net figure.
public nonisolated enum CaseMoneyBlocker: Sendable, Equatable, Hashable {
    /// A known missing part (a statement page) — its label.
    case missingPart(String)
    /// A part present but not read.
    case unreadPart(String)
    /// A line whose source check is not current (failed, stale, pending, missing) — the line's ID.
    case sourceNotCurrent(String)
    /// A line recorded with conflicting classifications — the line's ID.
    case conflictingLine(String)
    /// A movement not yet classified (its direction is unknown) — the line's ID.
    case unclassifiedLine(String)
    /// An amount that cannot be read exactly in its currency — the line's ID.
    case unreadableAmount(String)
}

/// What a credit is, as far as the evidence supports.
public nonisolated enum CaseCreditState: String, Sendable, Codable, Equatable {
    case fullReversal, partialReversal, refund, receipt, unclassified, unresolved
}

public nonisolated enum CaseCreditReason: String, Sendable, Codable, Equatable {
    /// An authorised, versioned, current citation names the original; account, currency, class and amount fit.
    case explicitOriginal
    /// A reversal or refund whose sources name no original transaction.
    case noExplicitOriginal
    case citationNotAuthorised, citationNotVersioned, citationNotCurrent, citationDoesNotNameOriginal
    case originalNotFound, originalInOtherAccount, accountNotStated, duplicateOriginalID
    case currencyDiffers, amountUnreadable, exceedsOriginal
    /// The same line recorded with conflicting classifications or originals.
    case conflictingRecords
    /// The line's own source is not current (an altered, replaced or missing copy): reliance withdrawn.
    case sourceNotCurrent
    case ordinaryReceipt, notClassified
}

/// The resolver's answer for one credit.
public nonisolated struct CaseCreditResolution: Sendable, Equatable {
    public let creditID: String
    public let state: CaseCreditState
    /// Only when an authorised, versioned, current citation explicitly names it.
    public let originalTransactionID: String?
    public let originalObservationID: String?
    /// The credit, its duplicate imports, the identifying citation and the original — what the answer rests on.
    public let basisIDs: [String]
    public let reason: CaseCreditReason
    public let ruleVersion: Int
    public var needsReview: Bool {
        if reason == .explicitOriginal || reason == .ordinaryReceipt { return false }
        // An ordinary refund naming no original is a refund, not a question; a reversal naming none is.
        return !(reason == .noExplicitOriginal && state == .refund)
    }
    /// The credit is linked to an original (counted as a linked credit).
    public var isLinked: Bool { originalObservationID != nil }
}

/// Gross debit, credits, linked credits and net movement for one account and currency, independent of settlement.
public nonisolated struct CaseMoneyMovement: Sendable, Equatable {
    public let account: String
    public let currency: String
    public let grossDebit: Decimal
    public let credits: Decimal
    public let linkedCredits: Decimal
    /// Gross debit − credits; nil while the population is incomplete or blocked.
    public let netDebit: Decimal?
    /// The lines counted (one per real line; duplicate imports counted once).
    public let population: [String]
    public let from: String?
    public let to: String?
    public let blockers: [CaseMoneyBlocker]
    public var complete: Bool { netDebit != nil }
}

/// "Was it paid twice?" for one reference — a lead built from the observations, never a finding.
public nonisolated enum CaseDuplicatePaymentConclusion: String, Sendable, Equatable {
    /// Complete statements: one debit stands; further invoice copies are not further payments.
    case settledOnce
    /// Statements incomplete and one debit found: a second payment is unconfirmed.
    case secondPaymentUnconfirmed
    /// Complete statements: further debits are each fully reversed by an explicitly linked credit.
    case secondDebitReversed
    /// Complete statements: more than one debit stands and no credit of the reference is unresolved.
    case secondPaymentMade
    /// Complete statements: more than one debit stands and a credit of the reference is unresolved (no explicit original,
    /// unclassified, or sent to review).
    case creditUnresolved
    /// Complete statements: no debit.
    case unpaid
    /// Statements incomplete with no debit or several: whether, and how often, it was paid is unresolved.
    case incomplete
}

public nonisolated struct CaseDuplicatePaymentCheck: Sendable, Equatable {
    public let reference: String
    public let currency: String
    public let amount: Decimal
    public let invoiceCopies: Int
    public let debitIDs: [String]
    /// Debits fully reversed by an explicitly linked credit.
    public let reversedDebitIDs: [String]
    /// Credits of the reference with no supported original (or in review).
    public let unresolvedCreditIDs: [String]
    public let conclusion: CaseDuplicatePaymentConclusion
    public let ruleVersion: Int
}

public nonisolated struct CaseSettlementResult: Sendable, Equatable {
    public let credits: [CaseCreditResolution]
    public let movements: [CaseMoneyMovement]
    /// Lines that are repeated imports of another (the kept line's ID → the repeats).
    public let duplicateImports: [String: [String]]
    public let ruleVersion: Int
    public func credit(_ id: String) -> CaseCreditResolution? { credits.first { $0.creditID == id } }
    public func movement(account: String, currency: String) -> CaseMoneyMovement? {
        movements.first { $0.account == account && $0.currency == currency }
    }
}

public nonisolated enum CaseSettlementRule {

    /// Bumped whenever what the rule concludes changes.
    public static let version = 1

    // MARK: Lines (duplicate imports)

    /// One real line, with its repeated imports and whether they disagree.
    struct Line {
        var kept: CaseLedgerObservation
        var repeats: [String] = []
        var kinds: Set<FAKind> = []
        var originals: Set<String> = []
        var conflicting: Bool { kinds.count > 1 || originals.count > 1 }
    }

    static func identity(_ o: CaseLedgerObservation) -> String {
        if !o.transactionID.isEmpty { return "\(o.account)|\(o.statement)|\(o.transactionID)" }
        let amount = o.amount.map { NSDecimalNumber(decimal: $0).stringValue } ?? "?"
        return "\(o.account)|\(o.day)|\(amount)|\(o.currency)"
    }

    static func compatible(_ a: CaseMoneyDirection, _ b: CaseMoneyDirection) -> Bool {
        a == b || a == .unknown || b == .unknown
    }

    /// Repeated imports collapse by source lineage and transaction identity. "Not classified" is the absence of a
    /// classification, so a later classification of the same line refines it; two different classifications conflict.
    static func lines(_ observations: [CaseLedgerObservation]) -> [Line] {
        let sorted = observations.sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        var out: [Line] = []
        for o in sorted {
            let key = identity(o)
            let match = o.lineage.isEmpty ? nil : out.firstIndex { l in
                l.kept.lineage == o.lineage && identity(l.kept) == key && compatible(l.kept.direction, o.direction)
            }
            guard let i = match else {
                var l = Line(kept: o)
                if o.kind != .unclassified { l.kinds.insert(o.kind) }
                if let t = o.original?.transactionID { l.originals.insert(t) }
                out.append(l)
                continue
            }
            out[i].repeats.append(o.id)
            if o.kind != .unclassified { out[i].kinds.insert(o.kind) }
            if let t = o.original?.transactionID { out[i].originals.insert(t) }
            // The classified record speaks for the line (a refinement of "not classified").
            if out[i].kept.kind == .unclassified && o.kind != .unclassified { out[i].kept = o.replacingID(out[i].kept.id) }
            else if out[i].kept.original == nil, o.original != nil { out[i].kept = o.replacingID(out[i].kept.id) }
        }
        return out
    }

    // MARK: Resolution

    public static func resolve(_ observations: [CaseLedgerObservation], statementComplete: Bool,
                               gaps: [CaseMoneyBlocker] = []) -> CaseSettlementResult {
        let all = lines(observations)
        let debits = all.filter { $0.kept.direction == .debit && !$0.conflicting && $0.kept.check == .current }
        var allocated: [String: Decimal] = [:]
        var credits: [CaseCreditResolution] = []
        for l in all where l.kept.direction != .debit {
            let r = resolveCredit(l, debits: debits, allocated: &allocated)
            credits.append(r)
        }
        let movements = movementsOf(all, credits: credits, statementComplete: statementComplete, gaps: gaps)
        var dups: [String: [String]] = [:]
        for l in all where !l.repeats.isEmpty { dups[l.kept.id] = l.repeats }
        return CaseSettlementResult(credits: credits, movements: movements, duplicateImports: dups, ruleVersion: version)
    }

    static func answer(_ l: Line, _ state: CaseCreditState, _ reason: CaseCreditReason, original: CaseLedgerObservation? = nil) -> CaseCreditResolution {
        var basis = [l.kept.id] + l.repeats
        if let c = l.kept.original?.citationID, !c.isEmpty { basis.append(c) }
        if let o = original { basis.append(o.id) }
        return CaseCreditResolution(creditID: l.kept.id, state: state, originalTransactionID: original?.transactionID,
                                    originalObservationID: original?.id, basisIDs: basis, reason: reason, ruleVersion: version)
    }

    static func resolveCredit(_ l: Line, debits: [Line], allocated: inout [String: Decimal]) -> CaseCreditResolution {
        let c = l.kept
        if l.conflicting { return answer(l, .unresolved, .conflictingRecords) }
        if c.check != .current { return answer(l, .unresolved, .sourceNotCurrent) }
        switch c.kind {
        case .receipt: return answer(l, .receipt, .ordinaryReceipt)
        case .unclassified: return answer(l, .unclassified, .notClassified)
        case .refund, .reversal: break
        default: return answer(l, .unclassified, .notClassified)
        }
        let unlinked: CaseCreditState = c.kind == .refund ? .refund : .unresolved
        guard let claim = c.original else { return answer(l, unlinked, .noExplicitOriginal) }
        if let problem = citationProblem(claim) { return answer(l, .unresolved, problem) }
        let (target, problem) = original(of: c, claim: claim, debits: debits)
        guard let o = target else { return answer(l, .unresolved, problem ?? .originalNotFound) }
        guard o.currency == c.currency else { return answer(l, .unresolved, .currencyDiffers) }
        guard let r = c.amount, let v = o.amount, valid(r, c.currency), valid(v, o.currency) else {
            return answer(l, .unresolved, .amountUnreadable)
        }
        let used = allocated[o.id] ?? 0
        guard fits(r, used: used, within: v) else { return answer(l, .unresolved, .exceedsOriginal, original: nil) }
        allocated[o.id] = used + r
        if c.kind == .refund { return answer(l, .refund, .explicitOriginal, original: o) }
        let full = used == 0 && r == v
        return answer(l, full ? .fullReversal : .partialReversal, .explicitOriginal, original: o)
    }

    static func citationProblem(_ claim: CaseOriginalClaim) -> CaseCreditReason? {
        if !claim.authorised { return .citationNotAuthorised }
        if claim.evidenceVersion == nil { return .citationNotVersioned }
        if claim.check != .current { return .citationNotCurrent }
        if !names(claim.quote, claim.transactionID) { return .citationDoesNotNameOriginal }
        return nil
    }

    /// The quote names the ID as a whole token ("Reverses P-42" names P-42, not P-4 or P-421).
    public static func names(_ quote: String, _ id: String) -> Bool {
        let t = id.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return false }
        let escaped = NSRegularExpression.escapedPattern(for: t)
        let pattern = "(?<![\\p{L}\\p{N}])" + escaped + "(?![\\p{L}\\p{N}])"
        return quote.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The unique debit in the credit's account with the named ID.
    static func original(of c: CaseLedgerObservation, claim: CaseOriginalClaim,
                         debits: [Line]) -> (CaseLedgerObservation?, CaseCreditReason?) {
        guard !c.account.isEmpty else { return (nil, .accountNotStated) }
        let named = debits.map(\.kept).filter { $0.transactionID == claim.transactionID }
        let mine = named.filter { sameAccount($0.account, c.account) }
        if mine.count > 1 { return (nil, .duplicateOriginalID) }
        if let o = mine.first { return (o, nil) }
        return (nil, named.isEmpty ? .originalNotFound : .originalInOtherAccount)
    }

    /// The amount is exact at the currency's precision (an unknown precision is taken as stated).
    static func valid(_ d: Decimal, _ currency: String) -> Bool {
        guard d > 0, !currency.isEmpty, currency != FAMoney.ambiguousDollar else { return false }
        guard let digits = FAMoney.minorUnits(currency) else { return true }
        var scaled = d * pow(10, digits), rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return rounded == scaled
    }

    // MARK: Shared checks (the source-claim path above and the recorded schedule links below)

    /// A return lands on the account it left. "" is "not stated": the source-claim path refuses it before asking
    /// (accountNotStated); a schedule line without an account is not compared.
    static func sameAccount(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }

    /// A credit fits an original only within what earlier allocations left of it (magnitudes; never allocated twice).
    static func fits(_ amount: Decimal, used: Decimal, within original: Decimal) -> Bool {
        used + magnitude(amount) <= magnitude(original)
    }

    public static func magnitude(_ d: Decimal) -> Decimal { d < 0 ? -d : d }

    // MARK: Recorded schedule links (a forensic tracing schedule's "reverses row …")

    /// Why each schedule line's recorded `reversalOf` does not reconcile (absent: it does, or the line reverses nothing).
    /// The link is a person's recorded, reviewable assertion on the schedule (not a source's statement); the rule applies
    /// the same checks as for a source-named original: a distinct, readable original in a stated currency that is not
    /// itself a reversal; the opposite direction; the same account when both state one; within what earlier valid
    /// reversals (in schedule order) left outstanding; never also paired; the same currency unless a treatment of the
    /// difference is recorded (then it cancels nothing).
    public static func scheduleProblems(_ lines: [FAReversalLine]) -> [UUID: FAReversalProblem] {
        var out: [UUID: FAReversalProblem] = [:]
        var used: [UUID: Decimal] = [:]
        for l in lines {
            guard let oid = l.reversalOf else { continue }
            if let p = scheduleProblem(l, original: oid, used: used[oid] ?? 0, lines) { out[l.id] = p; continue }
            if let o = lines.first(where: { $0.id == oid }), o.currency == l.currency, let r = l.value { used[oid, default: 0] += magnitude(r) }
        }
        return out
    }

    static func scheduleProblem(_ l: FAReversalLine, original oid: UUID, used: Decimal, _ lines: [FAReversalLine]) -> FAReversalProblem? {
        if oid == l.id { return .selfReference }
        guard let o = lines.first(where: { $0.id == oid }) else { return .originalMissing }
        guard let r = l.value, !l.currency.isEmpty else { return .reversalNotReadable }
        guard let v = o.value, !o.currency.isEmpty, v != 0 else { return .originalNotEligible }
        if o.reversalOf != nil || lines.contains(where: { $0.reversalOf == l.id }) { return .chained }
        if l.pairedWith != nil { return .alsoPaired }
        if !l.account.isEmpty, !o.account.isEmpty, !sameAccount(l.account, o.account) { return .otherAccount }
        if o.currency != l.currency {
            let treatment = l.treatment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return treatment.isEmpty ? .crossCurrency : nil
        }
        if r == 0 || (r < 0) == (v < 0) { return .sameDirection }
        if !fits(r, used: used, within: v) { return .exceedsOutstanding }
        return nil
    }

    /// The valid same-currency reversals of a line (each nets against it).
    public static func scheduleReversals(of id: UUID, _ lines: [FAReversalLine], problems: [UUID: FAReversalProblem]) -> [FAReversalLine] {
        guard let o = lines.first(where: { $0.id == id }) else { return [] }
        return lines.filter { $0.reversalOf == id && problems[$0.id] == nil && $0.currency == o.currency }
    }

    /// What remains of a movement after its valid reversals (signed, in its currency); nil when it is not readable.
    public static func scheduleOutstanding(_ id: UUID, _ lines: [FAReversalLine]) -> Decimal? {
        guard let v = lines.first(where: { $0.id == id })?.value else { return nil }
        return scheduleReversals(of: id, lines, problems: scheduleProblems(lines)).reduce(v) { $0 + ($1.value ?? 0) }
    }

    // MARK: Movements (independent of settlement)

    static func movementsOf(_ all: [Line], credits: [CaseCreditResolution], statementComplete: Bool,
                            gaps: [CaseMoneyBlocker]) -> [CaseMoneyMovement] {
        let linked = Set(credits.filter(\.isLinked).map(\.creditID))
        let groups = Dictionary(grouping: all) { "\($0.kept.account)\u{1F}\($0.kept.currency)" }
        return groups.keys.sorted().compactMap { key in
            guard let ls = groups[key], let first = ls.first else { return nil }
            return movement(ls, account: first.kept.account, currency: first.kept.currency, linked: linked,
                            statementComplete: statementComplete, gaps: gaps)
        }
    }

    static func movement(_ ls: [Line], account: String, currency: String, linked: Set<String>, statementComplete: Bool,
                         gaps: [CaseMoneyBlocker]) -> CaseMoneyMovement {
        var gross = Decimal(0), credit = Decimal(0), linkedSum = Decimal(0)
        var population: [String] = [], blockers = gaps
        for l in ls {
            let o = l.kept
            if l.conflicting { blockers.append(.conflictingLine(o.id)); continue }
            if o.check != .current { blockers.append(.sourceNotCurrent(o.id)); continue }
            guard let v = o.amount, valid(v, currency) else { blockers.append(.unreadableAmount(o.id)); continue }
            switch o.direction {
            case .debit: gross += v
            case .credit: credit += v; if linked.contains(o.id) { linkedSum += v }
            case .unknown: blockers.append(.unclassifiedLine(o.id)); continue
            }
            population.append(o.id)
        }
        let days = ls.map(\.kept.day).filter { !$0.isEmpty }.sorted()
        let net: Decimal? = statementComplete && blockers.isEmpty ? gross - credit : nil
        return CaseMoneyMovement(account: account, currency: currency, grossDebit: gross, credits: credit, linkedCredits: linkedSum,
                                 netDebit: net, population: population, from: days.first, to: days.last, blockers: blockers)
    }

    // MARK: Duplicate payment (a lead per reference)

    /// Invoices (copies of the same reference) and the resolved lines: per reference and currency, how many debits stand.
    /// No "paid twice" and no "settled once" while the statements are incomplete.
    public static func duplicatePayments(invoices: [(reference: String, amount: Decimal, currency: String)],
                                         observations: [CaseLedgerObservation], result: CaseSettlementResult,
                                         statementComplete: Bool) -> [CaseDuplicatePaymentCheck] {
        let all = lines(observations)
        var keys: [(String, String, Decimal)] = []
        func add(_ r: String, _ c: String, _ a: Decimal) {
            if !r.isEmpty, !keys.contains(where: { $0.0 == r && $0.1 == c }) { keys.append((r, c, a)) }
        }
        for i in invoices { add(i.reference, i.currency, i.amount) }
        for l in all where l.kept.direction == .debit { if let a = l.kept.amount { add(l.kept.reference, l.kept.currency, a) } }
        keys.sort { ($0.0, $0.1) < ($1.0, $1.1) }
        return keys.map { key in
            check(key, invoices: invoices, lines: all, result: result, statementComplete: statementComplete)
        }
    }

    static func check(_ key: (String, String, Decimal), invoices: [(reference: String, amount: Decimal, currency: String)],
                      lines all: [Line], result: CaseSettlementResult, statementComplete: Bool) -> CaseDuplicatePaymentCheck {
        let (ref, cur, amount) = key
        // Typed predicate: the one-line form took > 1 s to type-check (hosted CI fails such expressions).
        let sameInvoice: ((reference: String, amount: Decimal, currency: String)) -> Bool = { i in
            guard i.reference == ref, i.currency == cur else { return false }
            return i.amount == amount
        }
        let copies = invoices.filter(sameInvoice).count
        let debits = all.map(\.kept).filter { o in
            guard o.direction == .debit, o.reference == ref, o.currency == cur else { return false }
            return o.amount == amount
        }
        let debitIDs = debits.map(\.id)
        let full = result.credits.filter { $0.state == .fullReversal }
        let reversed = debitIDs.filter { id in full.contains { $0.originalObservationID == id } }
        let creditLines = all.map(\.kept).filter { $0.direction != .debit && $0.reference == ref && $0.currency == cur }
        let unresolved = creditLines.map(\.id).filter { id in
            guard let r = result.credit(id) else { return false }
            return r.state == .unresolved || r.state == .unclassified
        }
        let standing = debits.count - reversed.count
        let c: CaseDuplicatePaymentConclusion
        if !statementComplete {
            c = debits.count == 1 ? .secondPaymentUnconfirmed : .incomplete
        } else if debits.isEmpty {
            c = .unpaid
        } else if standing > 1 {
            c = unresolved.isEmpty ? .secondPaymentMade : .creditUnresolved
        } else {
            c = debits.count > 1 ? .secondDebitReversed : .settledOnce
        }
        return CaseDuplicatePaymentCheck(reference: ref, currency: cur, amount: amount, invoiceCopies: copies, debitIDs: debitIDs,
                                         reversedDebitIDs: reversed, unresolvedCreditIDs: unresolved, conclusion: c, ruleVersion: version)
    }

    // MARK: Invoice settlement (the Mac's settlesRecordID)

    /// A movement recorded as settling an invoice or claim reduces what is outstanding only when it is a settling movement
    /// (a payment, receipt or transfer). A refund or reversal returns money from an earlier movement; linked to the invoice
    /// it names no original transaction, so it is not subtracted and goes to review.
    public static func settlesReceivable(_ kind: FAKind) -> Bool { [.payment, .receipt, .transfer].contains(kind) }
}

extension CaseLedgerObservation {
    nonisolated func replacingID(_ id: String) -> CaseLedgerObservation {
        CaseLedgerObservation(id: id, lineage: lineage, account: account, statement: statement, transactionID: transactionID, day: day,
                              kind: kind, amount: amount, currency: currency, reference: reference, check: check, original: original)
    }
}
